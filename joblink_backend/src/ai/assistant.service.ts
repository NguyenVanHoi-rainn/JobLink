import { Injectable, Logger } from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { JobsService } from '../jobs/jobs.service.js';
import { JobSortDto, SearchJobsDto } from '../jobs/dto/search-jobs.dto.js';

export type AssistantIntent =
  | 'SEARCH_JOBS'
  | 'CAREER_ADVICE'
  | 'OUT_OF_SCOPE';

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

const VALID_DAYS = new Set([
  'MONDAY',
  'TUESDAY',
  'WEDNESDAY',
  'THURSDAY',
  'FRIDAY',
  'SATURDAY',
  'SUNDAY',
]);

@Injectable()
export class AssistantService {
  private readonly logger = new Logger(AssistantService.name);

  constructor(
    private readonly prisma: PrismaService,
    private readonly jobsService: JobsService,
  ) {}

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

    let usedLlm = false;
    let decision = await this.decideWithLlm(
      message,
      dto.history ?? [],
      dto.currentFilters ?? {},
      categories.map((c) => c.name),
    );

    if (decision) {
      usedLlm = true;
    } else {
      decision = this.decideWithFallback(
        message,
        dto.currentFilters ?? {},
        categories,
      );
    }

    if (decision.intent === 'OUT_OF_SCOPE') {
      return {
        intent: decision.intent,
        answer:
          decision.reply?.trim() ||
          'Chớp chỉ hỗ trợ tìm việc và tư vấn hồ sơ/phỏng vấn trên JobLink. Bạn thử hỏi về vị trí, khu vực, ca làm hoặc mức lương nhé!',
        appliedFilters: dto.currentFilters ?? {},
        relaxedSearch: false,
        usedLlm,
        result: emptyResult,
      };
    }

    if (decision.intent === 'CAREER_ADVICE') {
      return {
        intent: decision.intent,
        answer:
          decision.reply?.trim() ||
          'Khi ứng tuyển việc bán thời gian, bạn nên hoàn thiện mục kỹ năng, ca rảnh và số điện thoại xác thực trong hồ sơ để nhà tuyển dụng dễ duyệt hơn.',
        appliedFilters: dto.currentFilters ?? {},
        relaxedSearch: false,
        usedLlm,
        result: emptyResult,
      };
    }

    const rawFilters = this.cleanFilters(decision.filters ?? {});
    const matchedCategory = this.findCategory(rawFilters, categories);
    const appliedFilters: AssistantFilters = {
      ...rawFilters,
      ...(matchedCategory
        ? { categoryId: matchedCategory.id, categoryName: matchedCategory.name }
        : {}),
    };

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

    // Nếu điều kiện chặt quá ra 0 kết quả -> tự nới lỏng dần để tránh cụt luồng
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
      (appliedFilters.minSalary != null || appliedFilters.maxSalary != null)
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

    const summary = this.buildFilterSummary(appliedFilters);
    let answer: string;
    if (searchResult.total === 0) {
      answer = `Chớp chưa tìm thấy việc nào khớp với${summary ? ` ${summary}` : ' yêu cầu này'}. Bạn thử đổi khu vực hoặc nới điều kiện lương/ca làm nhé.`;
    } else if (relaxedSearch) {
      answer = `Chưa có việc khớp hoàn toàn${summary ? ` (${summary})` : ''}, nhưng Chớp tìm thấy ${searchResult.total} công việc gần nhất để bạn tham khảo:`;
    } else {
      const baseIntro =
        decision.reply?.trim() ||
        `Chớp tìm thấy ${searchResult.total} công việc phù hợp${summary ? ` (${summary})` : ''}:`;
      answer = baseIntro.includes(String(searchResult.total))
        ? baseIntro
        : `${baseIntro} (${searchResult.total} kết quả)`;
    }

    return {
      intent: 'SEARCH_JOBS' as AssistantIntent,
      answer,
      appliedFilters,
      relaxedSearch,
      usedLlm,
      result: searchResult,
    };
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

  private async decideWithLlm(
    message: string,
    history: Array<{ role: 'user' | 'assistant'; content: string }>,
    currentFilters: AssistantFilters,
    categoryNames: string[],
  ): Promise<LlmDecision | null> {
    const apiKey = process.env.LLM_API_KEY?.trim();
    const baseUrl = process.env.LLM_BASE_URL?.trim().replace(/\/+$/, '');
    const model = process.env.LLM_MODEL?.trim();

    if (!apiKey || !baseUrl || !model) {
      return null;
    }

    const systemPrompt = [
      'Bạn là Chớp — trợ lý tìm việc bán thời gian của ứng dụng JobLink tại Việt Nam.',
      'Nhiệm vụ: phân tích tin nhắn của người tìm việc (kèm bộ lọc hiện tại nếu họ hỏi nối tiếp) và CHỈ trả về JSON hợp lệ theo cấu trúc:',
      '{',
      '  "intent": "SEARCH_JOBS" | "CAREER_ADVICE" | "OUT_OF_SCOPE",',
      '  "filters": {',
      '    "keyword": string | null, // CHỈ giữ danh từ vị trí/ngành lõi như "phục vụ", "pha chế", "thu ngân". KHÔNG nhét "việc làm", "công việc", "bán thời gian", "cho sinh viên", "theo ca", địa điểm, ca, lương vào keyword!',
      '    "location": string | null, // quận/huyện/tỉnh thành/đường nếu có',
      '    "categoryName": string | null, // chỉ chọn từ danh sách ngành bên dưới nếu khớp',
      '    "employerType": "COMPANY" | "INDIVIDUAL" | null,',
      '    "shiftType": "MORNING" | "AFTERNOON" | "EVENING" | "NIGHT" | "FLEXIBLE" | null,',
      '    "salaryType": "HOURLY" | "DAILY" | "SHIFT" | "MONTHLY" | "FIXED" | null,',
      '    "minSalary": number | null, // VND (30k -> 30000, 5tr -> 5000000)',
      '    "maxSalary": number | null,',
      '    "workDays": string[] | null, // MONDAY..SUNDAY',
      '    "cvRequired": boolean | null, // "không cần CV" -> false',
      '    "maxDistanceKm": number | null,',
      '    "sort": "NEWEST" | "SALARY_ASC" | "SALARY_DESC" | "DISTANCE" | null',
      '  },',
      '  "reply": string // Ngắn gọn bằng tiếng Việt. Nếu CAREER_ADVICE thì tư vấn súc tích, không bịa tin tuyển dụng.',
      '}',
      'Quy tắc:',
      '- Nếu người dùng hỏi điều chỉnh bộ lọc lượt trước (vd "đổi sang ca tối", "lọc trên 30k", "bỏ điều kiện lương"), hãy giữ lại các trường cũ phù hợp từ currentFilters rồi cập nhật/xóa trường tương ứng.',
      '- Nếu câu chung chung như "việc làm bán thời gian", "công việc cho sinh viên", "việc làm theo ca": đặt intent="SEARCH_JOBS", keyword=null (đừng để từ chung chung làm tìm ra 0 kết quả).',
      '- Nếu hỏi mẹo viết CV, phỏng vấn, quyền lợi ca làm: intent="CAREER_ADVICE".',
      '- Nếu hoàn toàn ngoài việc làm (thời tiết, toán, code, tán gẫu): intent="OUT_OF_SCOPE".',
      `Danh sách ngành JobLink hiện có: ${categoryNames.join(', ') || '(trống)'}.`,
      `currentFilters: ${JSON.stringify(currentFilters)}`,
    ].join('\n');

    const safeHistory = history
      .slice(-6)
      .filter((h) => h && (h.role === 'user' || h.role === 'assistant'))
      .map((h) => ({
        role: h.role,
        content: String(h.content ?? '').slice(0, 400),
      }));

    try {
      const response = await fetch(`${baseUrl}/chat/completions`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          Authorization: `Bearer ${apiKey}`,
        },
        body: JSON.stringify({
          model,
          temperature: 0.2,
          messages: [
            { role: 'system', content: systemPrompt },
            ...safeHistory,
            { role: 'user', content: message.slice(0, 600) },
          ],
        }),
        signal: AbortSignal.timeout(12000),
      });

      if (!response.ok) {
        this.logger.warn(`LLM HTTP ${response.status}, chuyển sang fallback.`);
        return null;
      }

      const payload = (await response.json()) as {
        choices?: Array<{ message?: { content?: string } }>;
      };
      const rawContent = payload.choices?.[0]?.message?.content?.trim();
      if (!rawContent) return null;

      const jsonText = rawContent
        .replace(/^```(?:json)?\s*/i, '')
        .replace(/\s*```$/, '')
        .trim();
      const match = jsonText.match(/\{[\s\S]*\}/);
      if (!match) return null;

      const parsed = JSON.parse(match[0]) as LlmDecision;
      if (
        !parsed.intent ||
        !['SEARCH_JOBS', 'CAREER_ADVICE', 'OUT_OF_SCOPE'].includes(
          parsed.intent,
        )
      ) {
        return null;
      }
      return parsed;
    } catch (error) {
      this.logger.warn(`Lỗi gọi LLM, chuyển sang fallback: ${error}`);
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

    // 1. Nhóm câu hỏi tư vấn CV / phỏng vấn
    if (/\b(cv|phong van|xin viec|meo|kinh nghiem|ho so)\b/.test(folded)) {
      return {
        intent: 'CAREER_ADVICE',
        reply:
          'Mẹo nhanh cho việc bán thời gian: hoàn thiện kỹ năng nổi bật, bật khung giờ rảnh chính xác và xác thực SĐT trong hồ sơ. Khi nhắn nhà tuyển dụng, nêu rõ ca bạn đi làm được và ngày có thể bắt đầu.',
      };
    }

    // 2. Bóc tách bộ lọc từ câu tự nhiên
    const extracted: AssistantFilters = {};

    const locMatch = message.match(
      /(?:^|\s)(?:ở|tại|khu vực|quanh)\s+([^,!?\n.]+)/i,
    );
    if (locMatch) {
      const cleanedLoc = locMatch[1]
        .split(
          /\s+(?:ca\s|lương|luong|mức\s*lương|từ\s|trên\s|dưới\s|không\s*cần|giúp|nhé|nha|với|được\s*không|\d+(?:[.,]\d+)?\s*(?:k|nghìn|triệu|tr|đ))/i,
        )[0]
        .trim();
      if (cleanedLoc) extracted.location = cleanedLoc;
    }

    if (/\bca\s*sang\b/.test(folded)) extracted.shiftType = 'MORNING';
    else if (/\bca\s*chieu\b/.test(folded)) extracted.shiftType = 'AFTERNOON';
    else if (/\bca\s*toi\b/.test(folded)) extracted.shiftType = 'EVENING';
    else if (/\bca\s*(?:dem|khuya)\b/.test(folded))
      extracted.shiftType = 'NIGHT';
    else if (/\b(?:linh hoat|theo ca)\b/.test(folded))
      extracted.shiftType = 'FLEXIBLE';

    if (/\b(?:khong can cv|ko can cv|k can cv|mien cv)\b/.test(folded)) {
      extracted.cvRequired = false;
    } else if (/\b(?:yeu cau cv|can cv|co cv)\b/.test(folded)) {
      extracted.cvRequired = true;
    }

    if (/\bcuoi tuan\b/.test(folded)) {
      extracted.workDays = ['SATURDAY', 'SUNDAY'];
    } else if (/\bca tuan\b/.test(folded)) {
      extracted.workDays = [
        'MONDAY',
        'TUESDAY',
        'WEDNESDAY',
        'THURSDAY',
        'FRIDAY',
        'SATURDAY',
        'SUNDAY',
      ];
    }

    const salMatch = folded.match(
      /(\d+(?:[.,]\d+)?)\s*(k|nghin|trieu|tr)\s*(?:\/\s*1?\s*(h|gio|ca|ngay|thang))?/,
    );
    if (salMatch) {
      const value = Number(salMatch[1].replace(',', '.'));
      const unit = salMatch[2];
      const period = salMatch[3];
      extracted.minSalary =
        unit === 'trieu' || unit === 'tr' ? value * 1_000_000 : value * 1_000;
      extracted.salaryType =
        period === 'ca'
          ? 'SHIFT'
          : period === 'ngay'
            ? 'DAILY'
            : period === 'thang' || unit === 'trieu' || unit === 'tr'
              ? 'MONTHLY'
              : 'HOURLY';
    }

    if (/\b(?:luong cao|cao nhat)\b/.test(folded))
      extracted.sort = 'SALARY_DESC';
    else if (/\b(?:gan nhat|gan toi|gan day)\b/.test(folded))
      extracted.sort = 'DISTANCE';
    else if (/\bmoi nhat\b/.test(folded)) extracted.sort = 'NEWEST';

    for (const cat of categories) {
      if (folded.includes(this.foldVi(cat.name))) {
        extracted.categoryId = cat.id;
        extracted.categoryName = cat.name;
        break;
      }
    }

    const isJobRelated =
      /\b(viec|cong viec|tuyen|luong|ca|ung tuyen|part|full|job|phuc vu|pha che|barista|ban hang|thu ngan|giao hang|shipper|nhan vien|kho|boc xep|bao ve|gia su|tap vu|phu bep|dau bep|buong phong|le tan|su kien|pg|pb|cskh|nhap lieu|sinh vien)\b/.test(
        folded,
      ) || Object.keys(extracted).length > 0;

    if (!isJobRelated && !hasExistingFilters) {
      return { intent: 'OUT_OF_SCOPE' };
    }

    // Gỡ toàn bộ từ đệm/cụm điều kiện để lấy keyword lõi
    let kw = folded;
    if (extracted.location) {
      kw = kw.replace(this.foldVi(extracted.location), ' ');
    }
    kw = kw
      .replace(
        /(\d+(?:[.,]\d+)?)\s*(k|nghin|trieu|tr)\s*(?:\/\s*1?\s*(h|gio|ca|ngay|thang))?/g,
        ' ',
      )
      .replace(
        /\b(cho toi hoi|cho minh hoi|minh muon|toi muon|giup toi|giup minh|hay|tim kiem|tim|viec lam|cong viec|viec|ban thoi gian|toan thoi gian|part time|full time|cho sinh vien|sinh vien|theo ca|ca sang|ca chieu|ca toi|ca dem|ca khuya|linh hoat|khong can cv|ko can cv|k can cv|yeu cau cv|can cv|cuoi tuan|ca tuan|luong cao|cao nhat|gan nhat|gan toi|gan day|moi nhat|luong|muc luong|tu|tren|duoi|khu vuc|quanh|tai|o|chi|loc|doi sang|thoi|nhe|nha|voi|duoc khong|di)\b/g,
        ' ',
      )
      .replace(/[^a-z0-9\s]/g, ' ')
      .replace(/\s+/g, ' ')
      .trim();

    const looksLikeFollowUp =
      hasExistingFilters &&
      /\b(doi|loc|chi|bo|them|ca|luong|cv|o |tai |gan|thoi)\b/.test(folded);

    const merged: AssistantFilters = looksLikeFollowUp
      ? { ...currentFilters, ...extracted }
      : extracted;

    if (kw.length >= 2) {
      merged.keyword = kw;
    } else if (!looksLikeFollowUp) {
      delete merged.keyword;
    }

    return { intent: 'SEARCH_JOBS', filters: merged };
  }

  private cleanFilters(input: AssistantFilters): AssistantFilters {
    const out: AssistantFilters = {};
    if (input.keyword && String(input.keyword).trim().length >= 2) {
      out.keyword = String(input.keyword).trim();
    }
    if (input.location && String(input.location).trim().length >= 2) {
      out.location = String(input.location).trim();
    }
    if (input.categoryId) out.categoryId = input.categoryId;
    if (input.categoryName) out.categoryName = input.categoryName;
    if (
      input.employerType === 'COMPANY' ||
      input.employerType === 'INDIVIDUAL'
    ) {
      out.employerType = input.employerType;
    }
    if (
      input.shiftType &&
      ['MORNING', 'AFTERNOON', 'EVENING', 'NIGHT', 'FLEXIBLE'].includes(
        input.shiftType,
      )
    ) {
      out.shiftType = input.shiftType;
    }
    if (
      input.salaryType &&
      ['HOURLY', 'DAILY', 'SHIFT', 'MONTHLY', 'FIXED'].includes(
        input.salaryType,
      )
    ) {
      out.salaryType = input.salaryType;
    }
    if (
      typeof input.minSalary === 'number' &&
      Number.isFinite(input.minSalary) &&
      input.minSalary > 0
    ) {
      out.minSalary = input.minSalary;
    }
    if (
      typeof input.maxSalary === 'number' &&
      Number.isFinite(input.maxSalary) &&
      input.maxSalary > 0
    ) {
      out.maxSalary = input.maxSalary;
    }
    if (
      out.minSalary !== undefined &&
      out.maxSalary !== undefined &&
      out.minSalary > out.maxSalary
    ) {
      const temp = out.minSalary;
      out.minSalary = out.maxSalary;
      out.maxSalary = temp;
    }
    if (Array.isArray(input.workDays) && input.workDays.length > 0) {
      const normalizedDays = input.workDays
        .map((d) => String(d).trim().toUpperCase())
        .filter((d) => VALID_DAYS.has(d));
      if (normalizedDays.length > 0) {
        out.workDays = Array.from(new Set(normalizedDays));
      }
    }
    if (typeof input.cvRequired === 'boolean') {
      out.cvRequired = input.cvRequired;
    }
    if (
      typeof input.maxDistanceKm === 'number' &&
      Number.isFinite(input.maxDistanceKm) &&
      input.maxDistanceKm > 0
    ) {
      out.maxDistanceKm = input.maxDistanceKm;
    }
    if (
      input.sort &&
      ['NEWEST', 'SALARY_ASC', 'SALARY_DESC', 'DISTANCE'].includes(input.sort)
    ) {
      out.sort = input.sort;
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
      return categories.find((c) => this.foldVi(c.name) === target);
    }
    return undefined;
  }

  private buildFilterSummary(f: AssistantFilters): string {
    const parts: string[] = [];
    if (f.keyword) parts.push(`từ khóa "${f.keyword}"`);
    if (f.categoryName) parts.push(`ngành ${f.categoryName}`);
    if (f.location) parts.push(`tại ${f.location}`);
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
    if (f.minSalary) {
      parts.push(`từ ${f.minSalary.toLocaleString('vi-VN')}đ`);
    }
    if (f.cvRequired === false) parts.push('không cần CV');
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