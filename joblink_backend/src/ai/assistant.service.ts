import { Injectable, Logger } from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { JobsService } from '../jobs/jobs.service.js';
import { JobSortDto, SearchJobsDto } from '../jobs/dto/search-jobs.dto.js';

export type AssistantIntent =
  | 'SEARCH_JOBS'
  | 'CAREER_ADVICE'
  | 'OUT_OF_SCOPE';

export type LlmProviderName = 'gemini' | 'cloudflare' | 'custom';

export interface AssistantFilters {
  keyword?: string;
  location?: string;
  categoryId?: string;
  categoryName?: string;
  employerType?: 'COMPANY' | 'INDIVIDUAL';
  shiftType?: 'MORNING' | 'AFTERNOON' | 'EVENING' | 'NIGHT' | 'FLEXIBLE';
  salaryType?: 'HOURLY' | 'DAILY' | 'SHIFT' | 'MONTHLY' | 'FIXED';
  minSalary?: number;
  maxSalary?: number;
  workDays?: string[];
  cvRequired?: boolean;
  maxDistanceKm?: number;
  sort?: 'NEWEST' | 'SALARY_ASC' | 'SALARY_DESC' | 'DISTANCE';
}

export interface AssistantChatDto {
  message: string;
  history?: Array<{ role: 'user' | 'assistant'; content: string }>;
  currentFilters?: AssistantFilters;
  latitude?: number;
  longitude?: number;
}

interface LlmDecision {
  intent: AssistantIntent;
  filters?: AssistantFilters;
  reply?: string;
}

interface LlmResult {
  provider: LlmProviderName;
  decision: LlmDecision;
}

interface LlmProviderConfig {
  name: LlmProviderName;
  apiKey: string;
  model: string;
  baseUrl?: string;
  timeoutMs: number;
}

interface SafeHistoryMessage {
  role: 'user' | 'assistant';
  content: string;
}

const VALID_INTENTS = new Set<AssistantIntent>([
  'SEARCH_JOBS',
  'CAREER_ADVICE',
  'OUT_OF_SCOPE',
]);

const VALID_DAYS = new Set([
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
  'SUNDAY',
]);

const VALID_EMPLOYER_TYPES = new Set(['COMPANY', 'INDIVIDUAL']);
const VALID_SHIFT_TYPES = new Set([
  'MORNING',
  'AFTERNOON',
  'EVENING',
  'NIGHT',
  'FLEXIBLE',
]);
const VALID_SALARY_TYPES = new Set([
  'HOURLY',
  'DAILY',
  'SHIFT',
  'MONTHLY',
  'FIXED',
]);
const VALID_SORTS = new Set([
  'NEWEST',
  'SALARY_ASC',
  'SALARY_DESC',
  'DISTANCE',
]);

// Giữ nguyên dấu tiếng Việt khi tìm bằng LIKE/ILIKE ở fallback local
const FALLBACK_ROLE_KEYWORDS: Array<{ folded: string; label: string }> = [
  { folded: 'cham soc khach hang', label: 'chăm sóc khách hàng' },
  { folded: 'nhan vien kho', label: 'nhân viên kho' },
  { folded: 'buong phong', label: 'buồng phòng' },
  { folded: 'ban hang', label: 'bán hàng' },
  { folded: 'phuc vu', label: 'phục vụ' },
  { folded: 'chay ban', label: 'chạy bàn' },
  { folded: 'pha che', label: 'pha chế' },
  { folded: 'barista', label: 'barista' },
  { folded: 'thu ngan', label: 'thu ngân' },
  { folded: 'giao hang', label: 'giao hàng' },
  { folded: 'shipper', label: 'shipper' },
  { folded: 'phu bep', label: 'phụ bếp' },
  { folded: 'dau bep', label: 'đầu bếp' },
  { folded: 'rua chen', label: 'rửa chén' },
  { folded: 'boc xep', label: 'bốc xếp' },
  { folded: 'nhap lieu', label: 'nhập liệu' },
  { folded: 'truc page', label: 'trực page' },
  { folded: 'bao ve', label: 'bảo vệ' },
  { folded: 'giu xe', label: 'giữ xe' },
  { folded: 'gia su', label: 'gia sư' },
  { folded: 'tap vu', label: 'tạp vụ' },
  { folded: 'don dep', label: 'dọn dẹp' },
  { folded: 'le tan', label: 'lễ tân' },
  { folded: 'su kien', label: 'sự kiện' },
  { folded: 'tu van', label: 'tư vấn' },
  { folded: 'thiet ke', label: 'thiết kế' },
  { folded: 'content', label: 'content' },
  { folded: 'cskh', label: 'CSKH' },
  { folded: 'kho', label: 'kho' },
  { folded: 'pg', label: 'PG' },
  { folded: 'pb', label: 'PB' },
];

@Injectable()
export class AssistantService {
  private readonly logger = new Logger(AssistantService.name);
  private readonly providerCooldownUntil = new Map<LlmProviderName, number>();

  constructor(
    private readonly prisma: PrismaService,
    private readonly jobsService: JobsService,
  ) {
    const configured = this.getConfiguredProviders().map(
      (p) => `${p.name}(${p.model})`,
    );
    this.logger.log(
      configured.length > 0
        ? `Chớp LLM chain: ${configured.join(' -> ')} -> fallback`
        : 'Chưa cấu hình GEMINI_API_KEY / CLOUDFLARE_ACCOUNT_ID+CLOUDFLARE_API_TOKEN / LLM_API_KEY — Chớp sẽ chạy fallback local.',
    );
  }

  async chat(dto: AssistantChatDto, userId?: string) {
    const emptyResult = {
      page: 1,
      limit: 30,
      total: 0,
      totalPages: 0,
      items: [] as any[],
    };

    const message = (dto.message ?? '').trim();
    if (!message) {
      return {
        intent: 'OUT_OF_SCOPE' as AssistantIntent,
        answer: 'Bạn nhập nhu cầu tìm việc để Chớp hỗ trợ nhé.',
        appliedFilters: {},
        relaxedSearch: false,
        usedLlm: false,
        llmProvider: 'none',
        result: emptyResult,
      };
    }

    const [categories, workerCoords] = await Promise.all([
      this.prisma.category.findMany({
        where: { status: true },
        select: { id: true, name: true },
      }),
      userId
        ? this.prisma.workerProfile.findUnique({
            where: { userId },
            select: { latitude: true, longitude: true },
          })
        : Promise.resolve(null),
    ]);

    const currentFilters = this.cleanFilters(dto.currentFilters);

    const llmResult = await this.decideWithLlm(
      message,
      dto.history ?? [],
      currentFilters,
      categories.map((c) => c.name),
    );

    let usedLlm = false;
    let llmProvider: LlmProviderName | 'fallback' = 'fallback';
    let decision: LlmDecision;

    if (llmResult) {
      usedLlm = true;
      llmProvider = llmResult.provider;
      decision = llmResult.decision;
    } else {
      decision = this.decideWithFallback(message, currentFilters, categories);
    }

    if (decision.intent === 'OUT_OF_SCOPE') {
      return {
        intent: decision.intent,
        answer:
          decision.reply?.trim() ||
          'Chớp chỉ hỗ trợ tìm việc và tư vấn hồ sơ/phỏng vấn trên JobLink. Bạn thử hỏi về vị trí, khu vực, ca làm hoặc mức lương nhé!',
        appliedFilters: currentFilters,
        relaxedSearch: false,
        usedLlm,
        llmProvider,
        result: emptyResult,
      };
    }

    if (decision.intent === 'CAREER_ADVICE') {
      return {
        intent: decision.intent,
        answer:
          decision.reply?.trim() ||
          'Khi ứng tuyển việc bán thời gian, bạn nên hoàn thiện mục kỹ năng, ca rảnh và số điện thoại xác thực trong hồ sơ để nhà tuyển dụng dễ duyệt hơn.',
        appliedFilters: currentFilters,
        relaxedSearch: false,
        usedLlm,
        llmProvider,
        result: emptyResult,
      };
    }

    const rawFilters = this.cleanFilters(decision.filters);
    const matchedCategory = this.findCategory(rawFilters, categories);
    const appliedFilters: AssistantFilters = { ...rawFilters };
    if (matchedCategory) {
      appliedFilters.categoryId = matchedCategory.id;
      appliedFilters.categoryName = matchedCategory.name;
    } else {
      delete appliedFilters.categoryId;
      delete appliedFilters.categoryName;
    }

    const hasRequestCoords =
      typeof dto.latitude === 'number' &&
      Number.isFinite(dto.latitude) &&
      typeof dto.longitude === 'number' &&
      Number.isFinite(dto.longitude);
    const latitude = hasRequestCoords ? dto.latitude : undefined;
    const longitude = hasRequestCoords ? dto.longitude : undefined;

    const hasAnyCoords =
      hasRequestCoords ||
      (workerCoords?.latitude != null && workerCoords?.longitude != null);

    const requestedDistanceWithoutCoords =
      !hasAnyCoords &&
      (appliedFilters.maxDistanceKm != null ||
        appliedFilters.sort === 'DISTANCE');

    if (!hasAnyCoords) {
      delete appliedFilters.maxDistanceKm;
      if (appliedFilters.sort === 'DISTANCE') {
        appliedFilters.sort = 'NEWEST';
      }
    }

    let searchResult = await this.runJobSearch(
      userId,
      appliedFilters,
      latitude,
      longitude,
    );
    let relaxedSearch = false;

    // Nới lỏng dần điều kiện để tránh ra 0 kết quả khi người dùng mô tả quá chi tiết
    if (searchResult.total === 0 && appliedFilters.keyword) {
      const withoutKeyword: AssistantFilters = { ...appliedFilters };
      delete withoutKeyword.keyword;
      const retry = await this.runJobSearch(
        userId,
        withoutKeyword,
        latitude,
        longitude,
      );
      if (retry.total > 0) {
        searchResult = retry;
        relaxedSearch = true;
      }
    }

    if (
      searchResult.total === 0 &&
      (appliedFilters.minSalary != null ||
        appliedFilters.maxSalary != null ||
        appliedFilters.salaryType != null)
    ) {
      const withoutSalary: AssistantFilters = { ...appliedFilters };
      delete withoutSalary.minSalary;
      delete withoutSalary.maxSalary;
      delete withoutSalary.salaryType;
      delete withoutSalary.keyword;
      const retry = await this.runJobSearch(
        userId,
        withoutSalary,
        latitude,
        longitude,
      );
      if (retry.total > 0) {
        searchResult = retry;
        relaxedSearch = true;
      }
    }

    if (
      searchResult.total === 0 &&
      (appliedFilters.shiftType != null ||
        appliedFilters.workDays != null ||
        appliedFilters.cvRequired != null)
    ) {
      const relaxedMore: AssistantFilters = { ...appliedFilters };
      delete relaxedMore.shiftType;
      delete relaxedMore.workDays;
      delete relaxedMore.cvRequired;
      delete relaxedMore.minSalary;
      delete relaxedMore.maxSalary;
      delete relaxedMore.salaryType;
      delete relaxedMore.keyword;
      const retry = await this.runJobSearch(
        userId,
        relaxedMore,
        latitude,
        longitude,
      );
      if (retry.total > 0) {
        searchResult = retry;
        relaxedSearch = true;
      }
    }

    const summary = this.buildFilterSummary(appliedFilters);
    const gpsNote = requestedDistanceWithoutCoords
      ? ' (Chưa có vị trí GPS nên Chớp tạm xếp theo mới nhất.)'
      : '';

    let answer: string;
    if (searchResult.total === 0) {
      answer = `Chớp chưa tìm thấy việc nào khớp với${summary ? ` ${summary}` : ' yêu cầu này'}. Bạn thử đổi khu vực hoặc nới điều kiện lương/ca làm nhé.${gpsNote}`;
    } else if (relaxedSearch) {
      answer = `Chưa có việc khớp hoàn toàn${summary ? ` (${summary})` : ''}, nhưng Chớp tìm thấy ${searchResult.total} công việc gần nhất để bạn tham khảo:${gpsNote}`;
    } else {
      const baseIntro =
        decision.reply?.trim() ||
        `Chớp tìm thấy ${searchResult.total} công việc phù hợp${summary ? ` (${summary})` : ''}:`;
      answer = baseIntro.includes(String(searchResult.total))
        ? `${baseIntro}${gpsNote}`
        : `${baseIntro} (${searchResult.total} kết quả)${gpsNote}`;
    }

    return {
      intent: 'SEARCH_JOBS' as AssistantIntent,
      answer,
      appliedFilters,
      relaxedSearch,
      usedLlm,
      llmProvider,
      result: searchResult,
    };
  }

  private isPlaceholder(value: string): boolean {
    return value.startsWith('<') && value.endsWith('>');
  }

  private getConfiguredProviders(): LlmProviderConfig[] {
    const providers: LlmProviderConfig[] = [];

    const geminiKey = process.env.GEMINI_API_KEY?.trim();
    if (geminiKey && !this.isPlaceholder(geminiKey)) {
      providers.push({
        name: 'gemini',
        apiKey: geminiKey,
        model: process.env.GEMINI_MODEL?.trim() || 'gemini-3.5-flash-lite',
        timeoutMs: 10000,
      });
    }

    const cfAccountId = process.env.CLOUDFLARE_ACCOUNT_ID?.trim();
    const cfApiToken = process.env.CLOUDFLARE_API_TOKEN?.trim();
    if (
      cfAccountId &&
      cfApiToken &&
      !this.isPlaceholder(cfAccountId) &&
      !this.isPlaceholder(cfApiToken)
    ) {
      const cfModel =
        process.env.CLOUDFLARE_AI_MODEL?.trim() ||
        '@cf/meta/llama-3.1-8b-instruct-awq';
      providers.push({
        name: 'cloudflare',
        apiKey: cfApiToken,
        baseUrl: `https://api.cloudflare.com/client/v4/accounts/${encodeURIComponent(cfAccountId)}/ai/v1`,
        model: cfModel,
        timeoutMs: 12000,
      });
    }

    const customKey = process.env.LLM_API_KEY?.trim();
    const customBaseUrl = process.env.LLM_BASE_URL?.trim().replace(/\/+$/, '');
    const customModel = process.env.LLM_MODEL?.trim();
    if (
      customKey &&
      customBaseUrl &&
      customModel &&
      !this.isPlaceholder(customKey) &&
      !this.isPlaceholder(customModel) &&
      /^https?:\/\//i.test(customBaseUrl)
    ) {
      providers.push({
        name: 'custom',
        apiKey: customKey,
        baseUrl: customBaseUrl,
        model: customModel,
        timeoutMs: 10000,
      });
    }

    return providers;
  }

  private setCooldown(name: LlmProviderName, status?: number) {
    let durationMs = 10_000;
    if (status === 429) durationMs = 60_000;
    else if (status === 401 || status === 403 || status === 404) {
      durationMs = 600_000;
    } else if (
      status === 500 ||
      status === 502 ||
      status === 503 ||
      status === 504
    ) {
      durationMs = 15_000;
    }
    this.providerCooldownUntil.set(name, Date.now() + durationMs);
  }

  private mapSort(sort?: AssistantFilters['sort']): JobSortDto {
    switch (sort) {
      case 'SALARY_ASC':
        return JobSortDto.SALARY_ASC;
      case 'SALARY_DESC':
        return JobSortDto.SALARY_DESC;
      case 'DISTANCE':
        return JobSortDto.DISTANCE;
      case 'NEWEST':
      default:
        return JobSortDto.NEWEST;
    }
  }

  private async runJobSearch(
    userId: string | undefined,
    filters: AssistantFilters,
    latitude?: number,
    longitude?: number,
  ): Promise<{
    page: number;
    limit: number;
    total: number;
    totalPages: number;
    items: any[];
  }> {
    const searchDto: SearchJobsDto = {
      page: 1,
      limit: 30,
      sort: this.mapSort(filters.sort),
      ...(filters.keyword !== undefined ? { keyword: filters.keyword } : {}),
      ...(filters.categoryId !== undefined
        ? { categoryId: filters.categoryId }
        : {}),
      ...(filters.employerType !== undefined
        ? {
            employerType:
              filters.employerType as unknown as SearchJobsDto['employerType'],
          }
        : {}),
      ...(filters.location !== undefined ? { location: filters.location } : {}),
      ...(filters.minSalary !== undefined
        ? { minSalary: filters.minSalary }
        : {}),
      ...(filters.maxSalary !== undefined
        ? { maxSalary: filters.maxSalary }
        : {}),
      ...(filters.salaryType !== undefined
        ? {
            salaryType:
              filters.salaryType as unknown as SearchJobsDto['salaryType'],
          }
        : {}),
      ...(filters.shiftType !== undefined
        ? {
            shiftType:
              filters.shiftType as unknown as SearchJobsDto['shiftType'],
          }
        : {}),
      ...(filters.workDays !== undefined
        ? {
            workDays: filters.workDays as unknown as SearchJobsDto['workDays'],
          }
        : {}),
      ...(filters.cvRequired !== undefined
        ? { cvRequired: filters.cvRequired }
        : {}),
      ...(latitude !== undefined && longitude !== undefined
        ? { latitude, longitude }
        : {}),
      ...(filters.maxDistanceKm !== undefined
        ? { maxDistanceKm: filters.maxDistanceKm }
        : {}),
    };

    const result = await this.jobsService.searchJobs(userId, searchDto);

    const items = Array.isArray(result.items) ? result.items : [];
    const total = typeof result.total === 'number' ? result.total : items.length;
    const page = typeof result.page === 'number' ? result.page : 1;
    const limit = typeof result.limit === 'number' ? result.limit : 30;
    const totalPages =
      typeof result.totalPages === 'number'
        ? result.totalPages
        : total === 0
          ? 0
          : Math.ceil(total / limit);

    return { page, limit, total, totalPages, items };
  }

  private buildSystemPrompt(
    currentFilters: AssistantFilters,
    categoryNames: string[],
  ): string {
    const todayVn = new Intl.DateTimeFormat('vi-VN', {
      timeZone: 'Asia/Ho_Chi_Minh',
      weekday: 'long',
      day: '2-digit',
      month: '2-digit',
      year: 'numeric',
    }).format(new Date());

    return [
      'Bạn là Chớp — trợ lý tìm việc bán thời gian thông minh của ứng dụng JobLink tại Việt Nam.',
      `Thời điểm hiện tại (Việt Nam): ${todayVn}.`,
      'Nhiệm vụ: hiểu tiếng Việt tự nhiên (kể cả viết tắt, không dấu, tiếng lóng) và CHỈ trả về đúng 1 JSON object hợp lệ (không markdown, không giải thích ngoài JSON):',
      '{',
      '  "intent": "SEARCH_JOBS" | "CAREER_ADVICE" | "OUT_OF_SCOPE",',
      '  "filters": {',
      '    "keyword": string | null,',
      '    "location": string | null,',
      '    "categoryName": string | null,',
      '    "employerType": "COMPANY" | "INDIVIDUAL" | null,',
      '    "shiftType": "MORNING" | "AFTERNOON" | "EVENING" | "NIGHT" | "FLEXIBLE" | null,',
      '    "salaryType": "HOURLY" | "DAILY" | "SHIFT" | "MONTHLY" | "FIXED" | null,',
      '    "minSalary": number | null,',
      '    "maxSalary": number | null,',
      '    "workDays": string[] | null,',
      '    "cvRequired": boolean | null,',
      '    "maxDistanceKm": number | null,',
      '    "sort": "NEWEST" | "SALARY_ASC" | "SALARY_DESC" | "DISTANCE" | null',
      '  },',
      '  "reply": string',
      '}',
      'Quy tắc bắt buộc:',
      '- keyword: CHỈ giữ danh từ vị trí/nghề lõi có dấu tiếng Việt (vd "phục vụ", "pha chế", "thu ngân", "bán hàng"). KHÔNG nhét "việc làm", "công việc", "bán thời gian", "part time", "cho sinh viên", "không cần kinh nghiệm", "theo ca", địa điểm, ca, mức lương vào keyword.',
      '- Nếu câu chung chung ("việc làm bán thời gian", "tìm việc cho sinh viên", "có việc nào lương cao không"): đặt intent="SEARCH_JOBS", keyword=null.',
      '- location: giữ tên địa điểm rõ ràng (quận, phường, thành phố, đường). Bỏ "ở", "tại", "quanh", "khu vực".',
      '- categoryName: CHỈ chọn đúng tên từ danh sách ngành bên dưới; không khớp thì null.',
      '- minSalary/maxSalary: quy đổi sang VND số nguyên (30k -> 30000, 1.5tr -> 1500000, 500k/ngày -> 500000).',
      '- workDays: chỉ dùng MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY, SUNDAY. Quy đổi "hôm nay", "ngày mai", "cuối tuần" (SATURDAY, SUNDAY), "ngày thường" (MONDAY..FRIDAY) dựa trên thời điểm hiện tại.',
      '- cvRequired: "không cần cv" / "ko cv" / "miễn cv" -> false; "yêu cầu cv" -> true.',
      '- "gần tôi" / "quanh đây" -> sort="DISTANCE" (kèm maxDistanceKm nếu người dùng nói số km).',
      '- Hội thoại nối tiếp: nếu người dùng điều chỉnh lượt trước ("đổi sang ca tối", "bỏ điều kiện lương", "thêm cuối tuần"), giữ lại trường phù hợp trong currentFilters và cập nhật/đặt null trường cần xóa.',
      '- intent="CAREER_ADVICE": hỏi mẹo viết CV, phỏng vấn, quyền lợi đi làm, cách thương lượng lương. Tư vấn ngắn gọn, thiết thực, KHÔNG bịa tin tuyển dụng.',
      '- intent="OUT_OF_SCOPE": hỏi chuyện hoàn toàn ngoài việc làm (thời tiết, giải toán, code, tán gẫu).',
      '- reply: tối đa 1-2 câu tiếng Việt thân thiện, tự nhiên. Với SEARCH_JOBS KHÔNG tự bịa số lượng kết quả.',
      'Ví dụ nhanh:',
      '- "tìm việc phục vụ ca tối ở thủ dầu một trên 25k/h ko cần cv" -> {"intent":"SEARCH_JOBS","filters":{"keyword":"phục vụ","location":"Thủ Dầu Một","categoryName":null,"employerType":null,"shiftType":"EVENING","salaryType":"HOURLY","minSalary":25000,"maxSalary":null,"workDays":null,"cvRequired":false,"maxDistanceKm":null,"sort":null},"reply":"Mình lọc việc phục vụ ca tối tại Thủ Dầu Một, từ 25k/giờ và không cần CV nhé."}',
      '- "bỏ cuối tuần đi, xếp lương cao nhất" (khi currentFilters có location="Thủ Dầu Một", workDays=["SATURDAY","SUNDAY"]) -> giữ location="Thủ Dầu Một", đặt workDays=null, sort="SALARY_DESC".',
      `Danh sách ngành JobLink hiện có: ${categoryNames.join(', ') || '(trống)'}.`,
      `currentFilters: ${JSON.stringify(currentFilters)}`,
    ].join('\n');
  }

  private async decideWithLlm(
    message: string,
    history: Array<{ role: 'user' | 'assistant'; content: string }>,
    currentFilters: AssistantFilters,
    categoryNames: string[],
  ): Promise<LlmResult | null> {
    const providers = this.getConfiguredProviders();
    if (providers.length === 0) {
      return null;
    }

    const safeMessage = message.slice(0, 600);
    const safeHistory = this.sanitizeHistory(history, safeMessage);
    const systemPrompt = this.buildSystemPrompt(currentFilters, categoryNames);
    const now = Date.now();

    for (const provider of providers) {
      const cooldownUntil = this.providerCooldownUntil.get(provider.name) ?? 0;
      if (cooldownUntil > now) {
        this.logger.debug(
          `Bỏ qua ${provider.name} (cooldown còn ${Math.ceil((cooldownUntil - now) / 1000)}s).`,
        );
        continue;
      }

      const rawText =
        provider.name === 'gemini'
          ? await this.callGemini(
              provider,
              systemPrompt,
              safeHistory,
              safeMessage,
            )
          : await this.callOpenAiCompatible(
              provider,
              systemPrompt,
              safeHistory,
              safeMessage,
            );

      if (!rawText) {
        continue;
      }

      const decision = this.parseLlmDecision(rawText);
      if (decision) {
        return { provider: provider.name, decision };
      }

      this.logger.warn(
        `${provider.name} trả JSON không hợp lệ, thử provider tiếp theo.`,
      );
    }

    return null;
  }

  private sanitizeHistory(
    history: Array<{ role: 'user' | 'assistant'; content: string }>,
    currentMessage: string,
  ): SafeHistoryMessage[] {
    if (!Array.isArray(history)) {
      return [];
    }

    const trimmed = history
      .slice(-6)
      .filter((h) => h && (h.role === 'user' || h.role === 'assistant'))
      .map((h) => ({
        role: h.role,
        content: String(h.content ?? '').trim().slice(0, 400),
      }))
      .filter((h) => h.content.length > 0);

    // Tránh nhân đôi nếu client đã nhét tin nhắn hiện tại vào cuối history
    if (
      trimmed.length > 0 &&
      trimmed[trimmed.length - 1].role === 'user' &&
      trimmed[trimmed.length - 1].content === currentMessage
    ) {
      trimmed.pop();
    }

    return trimmed;
  }

  private buildGeminiContents(
    history: SafeHistoryMessage[],
    currentMessage: string,
  ): Array<{ role: 'user' | 'model'; parts: Array<{ text: string }> }> {
    const contents: Array<{
      role: 'user' | 'model';
      parts: Array<{ text: string }>;
    }> = [];

    for (const item of history) {
      const role: 'user' | 'model' =
        item.role === 'assistant' ? 'model' : 'user';
      if (contents.length === 0 && role === 'model') continue;

      const prev = contents[contents.length - 1];
      if (prev && prev.role === role) {
        prev.parts[0].text = `${prev.parts[0].text}\n${item.content}`;
      } else {
        contents.push({ role, parts: [{ text: item.content }] });
      }
    }

    const prev = contents[contents.length - 1];
    if (prev && prev.role === 'user') {
      prev.parts[0].text = `${prev.parts[0].text}\n${currentMessage}`;
    } else {
      contents.push({ role: 'user', parts: [{ text: currentMessage }] });
    }

    return contents;
  }

  private async callGemini(
    provider: LlmProviderConfig,
    systemPrompt: string,
    history: SafeHistoryMessage[],
    message: string,
  ): Promise<string | null> {
    const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(
      provider.model,
    )}:generateContent`;

    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': provider.apiKey,
        },
        body: JSON.stringify({
          systemInstruction: {
            parts: [{ text: systemPrompt }],
          },
          contents: this.buildGeminiContents(history, message),
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
        signal: AbortSignal.timeout(provider.timeoutMs),
      });

      if (!response.ok) {
        const errBody = await response.text().catch(() => '');
        this.logger.warn(
          `Gemini HTTP ${response.status}: ${errBody.slice(0, 180)}`,
        );
        this.setCooldown(provider.name, response.status);
        return null;
      }

      const payload = (await response.json()) as {
        candidates?: Array<{
          content?: {
            parts?: Array<{ text?: string; thought?: boolean }>;
          };
        }>;
      };

      const parts = payload.candidates?.[0]?.content?.parts ?? [];
      const text = parts
        .filter((p) => !p.thought && typeof p.text === 'string')
        .map((p) => p.text ?? '')
        .join('')
        .trim();

      return text || null;
    } catch (error) {
      this.logger.warn(`Lỗi gọi Gemini: ${error}`);
      this.setCooldown(provider.name);
      return null;
    }
  }

  private async callOpenAiCompatible(
    provider: LlmProviderConfig,
    systemPrompt: string,
    history: SafeHistoryMessage[],
    message: string,
  ): Promise<string | null> {
    try {
      const response = await fetch(`${provider.baseUrl}/chat/completions`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${provider.apiKey}`,
        },
        body: JSON.stringify({
          model: provider.model,
          temperature: 0.1,
          max_tokens: 512,
          messages: [
            { role: 'system', content: systemPrompt },
            ...history,
            { role: 'user', content: message },
          ],
        }),
        signal: AbortSignal.timeout(provider.timeoutMs),
      });

      if (!response.ok) {
        const errBody = await response.text().catch(() => '');
        this.logger.warn(
          `${provider.name} HTTP ${response.status}: ${errBody.slice(0, 180)}`,
        );
        this.setCooldown(provider.name, response.status);
        return null;
      }

      const payload = (await response.json()) as {
        choices?: Array<{ message?: { content?: unknown } }>;
      };
      const content = payload.choices?.[0]?.message?.content;
      const rawContent = typeof content === 'string' ? content.trim() : '';
      return rawContent || null;
    } catch (error) {
      this.logger.warn(`Lỗi gọi ${provider.name}: ${error}`);
      this.setCooldown(provider.name);
      return null;
    }
  }

  private parseLlmDecision(rawContent: string): LlmDecision | null {
    const cleaned = rawContent
      .replace(/<think>[\s\S]*?<\/think>/gi, '')
      .replace(/^```(?:json)?\s*/i, '')
      .replace(/\s*```$/i, '')
      .trim();

    const start = cleaned.indexOf('{');
    const end = cleaned.lastIndexOf('}');
    if (start === -1 || end === -1 || end <= start) {
      return null;
    }

    try {
      const parsed = JSON.parse(
        cleaned.slice(start, end + 1),
      ) as Partial<LlmDecision>;
      if (!parsed.intent || !VALID_INTENTS.has(parsed.intent)) {
        return null;
      }
      return {
        intent: parsed.intent,
        filters:
          parsed.filters && typeof parsed.filters === 'object'
            ? parsed.filters
            : {},
        reply: typeof parsed.reply === 'string' ? parsed.reply : undefined,
      };
    } catch {
      return null;
    }
  }

  private decideWithFallback(
    message: string,
    currentFilters: AssistantFilters,
    categories: Array<{ id: string; name: string }>,
  ): LlmDecision {
    const folded = this.foldVi(message);
    const hasExistingFilters = Object.keys(currentFilters).length > 0;

    // 1. Phân biệt hỏi mẹo CV/kinh nghiệm vs điều kiện lọc "không cần CV / không cần kinh nghiệm"
    const mentionsNoCvOrExpFilter =
      /(?:khong|ko|k|chua)\s*(?:can|co|yeu cau)\s*(?:cv|kinh nghiem)|mien\s*cv|yeu cau\s*cv|\bcan\s*cv\b/.test(
        folded,
      );
    const asksCareerAdvice =
      /(?:^|\s)(?:phong van|xin viec|meo|cach viet cv|sua cv|tao cv|mau cv|ho so)(?=\s|$)|(?:viet|sua|tao|mau)\s*cv/.test(
        folded,
      ) || (!mentionsNoCvOrExpFilter && /(?:^|\s)cv(?=\s|$)/.test(folded));

    if (
      asksCareerAdvice &&
      !/(?:^|\s)(?:tim|loc|viec lam)(?=\s|$)/.test(folded)
    ) {
      return {
        intent: 'CAREER_ADVICE',
        reply:
          'Mẹo nhanh cho việc bán thời gian: hoàn thiện kỹ năng nổi bật, bật khung giờ rảnh chính xác và xác thực SĐT trong hồ sơ. Khi nhắn nhà tuyển dụng, nêu rõ ca bạn đi làm được và ngày có thể bắt đầu.',
      };
    }

    // 2. Bóc tách bộ lọc từ câu tự nhiên
    const extracted: AssistantFilters = {};
    const clearedKeys = new Set<keyof AssistantFilters>();

    if (/bo\s*(?:dieu kien\s*)?(?:luong|muc luong)/.test(folded)) {
      clearedKeys.add('minSalary');
      clearedKeys.add('maxSalary');
      clearedKeys.add('salaryType');
    }
    if (/bo\s*(?:dieu kien\s*)?ca(?=\s|$)/.test(folded)) {
      clearedKeys.add('shiftType');
    }
    if (/bo\s*(?:dieu kien\s*)?(?:cuoi tuan|ngay)/.test(folded)) {
      clearedKeys.add('workDays');
    }
    if (/bo\s*(?:dieu kien\s*)?(?:dia diem|khu vuc|vi tri)/.test(folded)) {
      clearedKeys.add('location');
    }
    if (/bo\s*(?:dieu kien\s*)?cv/.test(folded)) {
      clearedKeys.add('cvRequired');
    }

    const locMatch = message.match(
      /(?:^|\s)(?:ở|tại|khu vực|quanh)\s+([^,!?\n.]+)/i,
    );
    if (locMatch && !/^(đây|đó|gần đây|gần tôi)$/i.test(locMatch[1].trim())) {
      const cleanedLoc = locMatch[1]
        .split(
          /\s+(?:ca\s|lương|luong|mức\s*lương|từ\s|trên\s|dưới\s|không\s*cần|ko\s*cần|k\s*cần|chưa\s*có|bán\s*kính|trong\s+\d+|giúp|nhé|nha|với|được\s*không|tìm\s|\d+(?:[.,]\d+)?\s*(?:k|nghìn|triệu|tr|đ|km))/i,
        )[0]
        .trim();
      if (cleanedLoc.length >= 2) {
        extracted.location = cleanedLoc;
      }
    }

    if (/\bca\s*sang\b/.test(folded)) extracted.shiftType = 'MORNING';
    else if (/\bca\s*chieu\b/.test(folded)) extracted.shiftType = 'AFTERNOON';
    else if (/\bca\s*toi\b/.test(folded)) extracted.shiftType = 'EVENING';
    else if (/\bca\s*(?:dem|khuya)\b/.test(folded))
      extracted.shiftType = 'NIGHT';
    else if (/\b(?:linh hoat|theo ca)\b/.test(folded))
      extracted.shiftType = 'FLEXIBLE';

    if (/\b(?:khong can cv|ko can cv|k can cv|mien cv|ko cv)\b/.test(folded)) {
      extracted.cvRequired = false;
    } else if (/\b(?:yeu cau cv|can cv|co cv)\b/.test(folded)) {
      extracted.cvRequired = true;
    }

    if (/\b(?:cong ty|doanh nghiep|cua hang)\b/.test(folded)) {
      extracted.employerType = 'COMPANY';
    } else if (/\b(?:ca nhan|ho gia dinh)\b/.test(folded)) {
      extracted.employerType = 'INDIVIDUAL';
    }

    const workDays = this.extractWorkDaysFallback(folded);
    if (workDays.length > 0) {
      extracted.workDays = workDays;
    }

    const distMatch = folded.match(
      /(?:duoi|trong|ban kinh|toi da|cach|<=?)\s*(\d+(?:[.,]\d+)?)\s*km\b/,
    );
    if (distMatch) {
      const km = Number(distMatch[1].replace(',', '.'));
      if (Number.isFinite(km) && km > 0) {
        extracted.maxDistanceKm = km;
      }
    }

    const rangeMatch = folded.match(
      /(\d+(?:[.,]\d+)?)\s*(k|nghin|trieu|tr)?\s*(?:-|den|toi)\s*(\d+(?:[.,]\d+)?)\s*(k|nghin|trieu|tr)\s*(?:\/\s*1?\s*(h|gio|ca|ngay|thang))?/,
    );
    if (rangeMatch) {
      const unit2 = rangeMatch[4];
      const unit1 = rangeMatch[2] || unit2;
      const period = rangeMatch[5];
      extracted.minSalary = this.toVnd(rangeMatch[1], unit1);
      extracted.maxSalary = this.toVnd(rangeMatch[3], unit2);
      extracted.salaryType = this.inferSalaryType(period, unit2);
    } else {
      const salMatch = folded.match(
        /(duoi|khong qua|<=?|tren|tu|>=?)?\s*(\d+(?:[.,]\d+)?)\s*(k|nghin|trieu|tr)\s*(?:\/\s*1?\s*(h|gio|ca|ngay|thang))?/,
      );
      if (salMatch) {
        const op = salMatch[1] ?? '';
        const amount = this.toVnd(salMatch[2], salMatch[3]);
        if (op === 'duoi' || op === 'khong qua' || op === '<' || op === '<=') {
          extracted.maxSalary = amount;
        } else {
          extracted.minSalary = amount;
        }
        extracted.salaryType = this.inferSalaryType(salMatch[4], salMatch[3]);
      }
    }

    if (/\b(?:luong cao|cao nhat)\b/.test(folded)) {
      extracted.sort = 'SALARY_DESC';
    } else if (/\b(?:luong thap|thap nhat)\b/.test(folded)) {
      extracted.sort = 'SALARY_ASC';
    } else if (/\b(?:gan nhat|gan toi|gan day|quanh day)\b/.test(folded)) {
      extracted.sort = 'DISTANCE';
    } else if (/\bmoi nhat\b/.test(folded)) {
      extracted.sort = 'NEWEST';
    }

    for (const cat of categories) {
      if (folded.includes(this.foldVi(cat.name))) {
        extracted.categoryId = cat.id;
        extracted.categoryName = cat.name;
        break;
      }
    }

    // Giữ keyword có dấu để tương thích LIKE/ILIKE trên PostgreSQL
    let matchedKeyword: string | undefined;
    for (const role of FALLBACK_ROLE_KEYWORDS) {
      const rolePattern = new RegExp(`(?:^|\\s)${role.folded}(?=\\s|$)`);
      if (rolePattern.test(folded)) {
        matchedKeyword = role.label;
        break;
      }
    }

    const isJobRelated =
      Boolean(matchedKeyword) ||
      /\b(viec|cong viec|tuyen|luong|ca|ung tuyen|part|full|job|nhan vien|sinh vien)\b/.test(
        folded,
      ) ||
      Object.keys(extracted).length > 0 ||
      clearedKeys.size > 0;

    if (!isJobRelated && !hasExistingFilters) {
      return { intent: 'OUT_OF_SCOPE' };
    }

    const looksLikeFollowUp =
      hasExistingFilters &&
      (clearedKeys.size > 0 ||
        /\b(doi|loc|chi|bo|them|ca|luong|cv|gan|thoi|xep|sap xep)\b/.test(
          folded,
        ));

    const merged: AssistantFilters = looksLikeFollowUp
      ? { ...currentFilters, ...extracted }
      : extracted;

    for (const key of clearedKeys) {
      delete merged[key];
    }

    if (matchedKeyword) {
      merged.keyword = matchedKeyword;
    } else if (!looksLikeFollowUp) {
      delete merged.keyword;
    }

    return { intent: 'SEARCH_JOBS', filters: merged };
  }

  private extractWorkDaysFallback(folded: string): string[] {
    if (/\bca tuan\b/.test(folded)) {
      return [
        'MONDAY',
        'TUESDAY',
        'WEDNESDAY',
        'THURSDAY',
        'FRIDAY',
        'SATURDAY',
        'SUNDAY',
      ];
    }
    if (/\bngay thuong\b/.test(folded)) {
      return ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY'];
    }
    const days = new Set<string>();
    if (/\bcuoi tuan\b/.test(folded)) {
      days.add('SATURDAY');
      days.add('SUNDAY');
    }
    if (/\b(?:thu 2|t2)\b/.test(folded)) days.add('MONDAY');
    if (/\b(?:thu 3|t3)\b/.test(folded)) days.add('TUESDAY');
    if (/\b(?:thu 4|t4)\b/.test(folded)) days.add('WEDNESDAY');
    if (/\b(?:thu 5|t5)\b/.test(folded)) days.add('THURSDAY');
    if (/\b(?:thu 6|t6)\b/.test(folded)) days.add('FRIDAY');
    if (/\b(?:thu 7|t7)\b/.test(folded)) days.add('SATURDAY');
    if (/\b(?:chu nhat|cn)\b/.test(folded)) days.add('SUNDAY');
    return Array.from(days);
  }

  private toVnd(rawNumber: string, unit: string): number {
    const value = Number(rawNumber.replace(',', '.'));
    return unit === 'trieu' || unit === 'tr'
      ? Math.round(value * 1_000_000)
      : Math.round(value * 1_000);
  }

  private inferSalaryType(
    period: string | undefined,
    unit: string,
  ): AssistantFilters['salaryType'] {
    if (period === 'ca') return 'SHIFT';
    if (period === 'ngay') return 'DAILY';
    if (period === 'thang' || unit === 'trieu' || unit === 'tr') {
      return 'MONTHLY';
    }
    return 'HOURLY';
  }

  private toCleanString(value: unknown, minLen = 1): string | undefined {
    if (typeof value !== 'string') return undefined;
    const trimmed = value.trim();
    if (
      trimmed.length < minLen ||
      trimmed.toLowerCase() === 'null' ||
      trimmed.toLowerCase() === 'undefined'
    ) {
      return undefined;
    }
    return trimmed;
  }

  private toPositiveNumber(value: unknown): number | undefined {
    const num =
      typeof value === 'number'
        ? value
        : typeof value === 'string' && value.trim() !== ''
          ? Number(value.trim())
          : NaN;
    if (!Number.isFinite(num) || num <= 0) return undefined;
    return num;
  }

  private cleanFilters(input: unknown): AssistantFilters {
    if (!input || typeof input !== 'object') {
      return {};
    }

    const raw = input as Record<string, unknown>;
    const out: AssistantFilters = {};

    const keyword = this.toCleanString(raw.keyword, 2);
    if (keyword) out.keyword = keyword;

    const location = this.toCleanString(raw.location, 2);
    if (location) out.location = location;

    const categoryId = this.toCleanString(raw.categoryId);
    if (categoryId) out.categoryId = categoryId;

    const categoryName = this.toCleanString(raw.categoryName);
    if (categoryName) out.categoryName = categoryName;

    const employerType = this.toCleanString(raw.employerType)?.toUpperCase();
    if (employerType && VALID_EMPLOYER_TYPES.has(employerType)) {
      out.employerType = employerType as AssistantFilters['employerType'];
    }

    const shiftType = this.toCleanString(raw.shiftType)?.toUpperCase();
    if (shiftType && VALID_SHIFT_TYPES.has(shiftType)) {
      out.shiftType = shiftType as AssistantFilters['shiftType'];
    }

    const salaryType = this.toCleanString(raw.salaryType)?.toUpperCase();
    if (salaryType && VALID_SALARY_TYPES.has(salaryType)) {
      out.salaryType = salaryType as AssistantFilters['salaryType'];
    }

    const minSalary = this.toPositiveNumber(raw.minSalary);
    if (minSalary !== undefined) out.minSalary = minSalary;

    const maxSalary = this.toPositiveNumber(raw.maxSalary);
    if (maxSalary !== undefined) out.maxSalary = maxSalary;

    if (
      out.minSalary !== undefined &&
      out.maxSalary !== undefined &&
      out.minSalary > out.maxSalary
    ) {
      const temp = out.minSalary;
      out.minSalary = out.maxSalary;
      out.maxSalary = temp;
    }

    if (Array.isArray(raw.workDays) && raw.workDays.length > 0) {
      const normalizedDays = raw.workDays
        .map((d) => String(d).trim().toUpperCase())
        .filter((d) => VALID_DAYS.has(d));
      if (normalizedDays.length > 0) {
        out.workDays = Array.from(new Set(normalizedDays));
      }
    }

    if (typeof raw.cvRequired === 'boolean') {
      out.cvRequired = raw.cvRequired;
    }

    const maxDistanceKm = this.toPositiveNumber(raw.maxDistanceKm);
    if (maxDistanceKm !== undefined) out.maxDistanceKm = maxDistanceKm;

    const sort = this.toCleanString(raw.sort)?.toUpperCase();
    if (sort && VALID_SORTS.has(sort)) {
      out.sort = sort as AssistantFilters['sort'];
    }

    return out;
  }

  private findCategory(
    filters: AssistantFilters,
    categories: Array<{ id: string; name: string }>,
  ) {
    if (filters.categoryId) {
      return categories.find((c) => c.id === filters.categoryId);
    }
    if (filters.categoryName) {
      const target = this.foldVi(filters.categoryName);
      const exact = categories.find((c) => this.foldVi(c.name) === target);
      if (exact) return exact;

      if (target.length >= 2) {
        const partials = categories.filter((c) => {
          const name = this.foldVi(c.name);
          return name.includes(target) || target.includes(name);
        });
        if (partials.length === 1) return partials[0];
      }
    }
    return undefined;
  }

  private buildFilterSummary(f: AssistantFilters): string {
    const parts: string[] = [];
    if (f.keyword) parts.push(`từ khóa "${f.keyword}"`);
    if (f.categoryName) parts.push(`ngành ${f.categoryName}`);
    if (f.location) parts.push(`tại ${f.location}`);
    if (f.employerType) {
      parts.push(
        f.employerType === 'COMPANY' ? 'doanh nghiệp/cửa hàng' : 'cá nhân',
      );
    }
    if (f.shiftType) {
      const shiftLabel: Record<string, string> = {
        MORNING: 'ca sáng',
        AFTERNOON: 'ca chiều',
        EVENING: 'ca tối',
        NIGHT: 'ca đêm',
        FLEXIBLE: 'giờ linh hoạt',
      };
      parts.push(shiftLabel[f.shiftType]);
    }
    if (f.workDays && f.workDays.length > 0) {
      const dayLabel: Record<string, string> = {
        MONDAY: 'T2',
        TUESDAY: 'T3',
        WEDNESDAY: 'T4',
        THURSDAY: 'T5',
        FRIDAY: 'T6',
        SATURDAY: 'T7',
        SUNDAY: 'CN',
      };
      parts.push(f.workDays.map((d) => dayLabel[d] ?? d).join(', '));
    }
    const unitSuffix: Record<string, string> = {
      HOURLY: '/giờ',
      DAILY: '/ngày',
      SHIFT: '/ca',
      MONTHLY: '/tháng',
      FIXED: ' trọn việc',
    };
    const suffix = f.salaryType ? (unitSuffix[f.salaryType] ?? '') : '';
    if (f.minSalary && f.maxSalary) {
      parts.push(
        `lương ${f.minSalary.toLocaleString('vi-VN')}–${f.maxSalary.toLocaleString('vi-VN')}đ${suffix}`,
      );
    } else if (f.minSalary) {
      parts.push(`từ ${f.minSalary.toLocaleString('vi-VN')}đ${suffix}`);
    } else if (f.maxSalary) {
      parts.push(`dưới ${f.maxSalary.toLocaleString('vi-VN')}đ${suffix}`);
    }
    if (f.maxDistanceKm) parts.push(`trong ${f.maxDistanceKm} km`);
    if (f.cvRequired === false) parts.push('không cần CV');
    else if (f.cvRequired === true) parts.push('yêu cầu CV');
    return parts.join(', ');
  }

  private foldVi(value: string): string {
    return value
      .toLowerCase()
      .replace(/đ/g, 'd')
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .trim();
  }
}