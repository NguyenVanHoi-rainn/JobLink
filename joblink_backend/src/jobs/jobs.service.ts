import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

import { CreateJobDto } from './dto/create-job.dto.js';
import { UpdateJobDto } from './dto/update-job.dto.js';
import { UpdateEmployerProfileDto } from './dto/update-employer-profile.dto.js';

import { JobSortDto, SearchJobsDto } from './dto/search-jobs.dto.js';

type HighVolumeJobBranchInput = {
  branchName: string;
  address: string;
  latitude: number;
  longitude: number;
  headcount?: number;
};

type HighVolumeJobShiftInput = {
  label: string;
  dayOfWeek?: string | null;
  shiftDate?: string | null;
  startMinute: number;
  endMinute: number;
  headcount?: number;
};

type HighVolumeJobExtension = {
  hireMode?: 'MANUAL' | 'INSTANT_BOOK';
  shiftSelectionMode?: 'FLEXIBLE_SHIFT' | 'FIXED_PACKAGE';
  minShiftsPerWeek?: number;
  autoCloseWhenFull?: boolean;
  maxRadiusKm?: number | null;
  minReliabilityScore?: number;
  requireReconfirm?: boolean;
  branches?: HighVolumeJobBranchInput[];
  shifts?: HighVolumeJobShiftInput[];
};

@Injectable()
export class JobsService {
  constructor(private readonly prisma: PrismaService) {}

  // =====================================================
  // EMPLOYER HELPER
  // =====================================================

  private async getEmployer(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  private getPublicEmployerTrustInfo(employer: {
    employerType: string | null;
    verificationStatus: string;
    phoneVerifiedAt: Date | null;
    identityVerifiedAt: Date | null;
    taxVerifiedAt: Date | null;
  }) {
    const isVerifiedCompany =
      employer.employerType === 'COMPANY' &&
      employer.verificationStatus === 'VERIFIED';
    const individualVerified =
      employer.employerType === 'INDIVIDUAL' &&
      Boolean(employer.phoneVerifiedAt) &&
      Boolean(employer.identityVerifiedAt);

    return {
      isVip: isVerifiedCompany,
      verificationLabel: isVerifiedCompany
        ? 'Doanh nghiệp uy tín'
        : individualVerified
          ? 'Cá nhân đã xác thực'
          : employer.taxVerifiedAt
            ? 'Doanh nghiệp đã tra MST'
            : null,
    };
  }

  private normalizeNullableText(value: string) {
    const trimmed = value.trim();

    return trimmed.length > 0 ? trimmed : null;
  }

  private timeStringToMinutes(value: string): number {
    const [hStr, mStr] = value.split(':');
    const h = Number(hStr ?? 0);
    const m = Number(mStr ?? 0);
    return h * 60 + m;
  }

  private detectUnsafeJobContent(
    ...fields: Array<string | null | undefined>
  ): string | null {
    const combined = fields
      .filter((f): f is string => Boolean(f && f.trim()))
      .join(' ')
      .toLowerCase();

    const blockedPatterns: Array<{ pattern: RegExp; label: string }> = [
      {
        pattern:
          /(đặt\s*cọc|nạp\s*tiền|chuyển\s*khoản\s*trước|thu\s*phí\s*hồ\s*sơ|đóng\s*phí)/i,
        label: 'nghi ngờ lừa đảo - yêu cầu đặt cọc hoặc thu phí ứng viên',
      },
      {
        pattern:
          /(việc\s*nhẹ\s*lương\s*cao|thu\s*nhập\s*khủng\s*tại\s*nhà|cộng\s*tác\s*viên\s*chốt\s*đơn)/i,
        label: 'nghi ngờ lừa đảo - nội dung quảng cáo việc nhẹ lương cao',
      },
      {
        pattern:
          /(cá\s*độ|tài\s*xỉu|lô\s*đề|xóc\s*đĩa|nổ\s*hũ|gái\s*gọi|kích\s*dục)/i,
        label: 'nội dung vi phạm pháp luật hoặc thuần phong mỹ tục',
      },
    ];

    for (const item of blockedPatterns) {
      if (item.pattern.test(combined)) {
        return item.label;
      }
    }

    return null;
  }

  // =====================================================
  // EMPLOYER PROFILE
  // =====================================================

  async getMyEmployerProfile(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
      include: {
        user: {
          select: {
            email: true,
            status: true,
          },
        },
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  async updateMyEmployerProfile(userId: string, dto: UpdateEmployerProfileDto) {
    const employer = await this.getEmployer(userId);

    const employerType = dto.employerType ?? employer.employerType;
    if (!employerType) {
      throw new BadRequestException(
        'Vui lòng chọn loại nhà tuyển dụng trước khi cập nhật hồ sơ',
      );
    }

    if (
      employer.employerType &&
      dto.employerType &&
      employer.employerType !== dto.employerType
    ) {
      throw new BadRequestException(
        'Không thể đổi loại nhà tuyển dụng sau khi đã chọn',
      );
    }

    if (employer.verificationStatus === 'PENDING') {
      const changesVerificationData =
        dto.companyName !== undefined ||
        dto.contactName !== undefined ||
        dto.phone !== undefined ||
        dto.address !== undefined ||
        dto.taxCode !== undefined;
      if (changesVerificationData) {
        throw new BadRequestException(
          'Hồ sơ đang chờ Admin xác minh. Không thể chỉnh sửa thông tin xác minh.',
        );
      }
    }

    const newCompanyName =
      dto.companyName !== undefined
        ? dto.companyName.trim()
        : employer.companyName;
    const newContactName =
      dto.contactName !== undefined
        ? this.normalizeNullableText(dto.contactName)
        : employer.contactName;
    const displayName =
      employerType === 'INDIVIDUAL'
        ? newContactName ?? newCompanyName
        : newCompanyName;

    const newTaxCode =
      dto.taxCode !== undefined
        ? this.normalizeNullableText(dto.taxCode)
        : employer.taxCode;

    const newPhone =
      dto.phone !== undefined
        ? this.normalizeNullableText(dto.phone)
        : employer.phone;
    const phoneChanged = newPhone !== employer.phone;

    const identityChanged =
      displayName !== employer.companyName ||
      newContactName !== employer.contactName ||
      newTaxCode !== employer.taxCode;
    const taxIdentityChanged =
      newCompanyName !== employer.companyName ||
      newTaxCode !== employer.taxCode;

    await this.prisma.employerProfile.update({
      where: {
        id: employer.id,
      },
      data: {
        ...((dto.companyName !== undefined ||
          (employerType === 'INDIVIDUAL' && dto.contactName !== undefined)) && {
          companyName: displayName,
        }),

        ...(dto.contactName !== undefined && {
          contactName: newContactName,
        }),

        ...(dto.employerType !== undefined && {
          employerType: dto.employerType,
        }),
        ...(!employer.employerType &&
          dto.employerType === 'INDIVIDUAL' &&
          employer.verificationStatus === 'PENDING' && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),

        ...(dto.phone !== undefined && {
          phone: newPhone,
        }),

        ...(phoneChanged && {
          phoneVerifiedAt: null,
          phoneOtpRequestedAt: null,
          phoneOtpRequestedFor: null,
          identityVerifiedAt: null,
          identityVerificationSessionId: null,
        }),

        ...(dto.description !== undefined && {
          description: this.normalizeNullableText(dto.description),
        }),

        ...(dto.address !== undefined && {
          address: this.normalizeNullableText(dto.address),
        }),

        ...(dto.avatarUrl !== undefined && {
          avatarUrl: this.normalizeNullableText(dto.avatarUrl),
        }),

        ...(dto.taxCode !== undefined && {
          taxCode: this.normalizeNullableText(dto.taxCode),
        }),

        ...(dto.industry !== undefined && {
          industry: this.normalizeNullableText(dto.industry),
        }),

        ...(dto.companySize !== undefined && {
          companySize: this.normalizeNullableText(dto.companySize),
        }),

        ...(dto.website !== undefined && {
          website: this.normalizeNullableText(dto.website),
        }),

        ...(employer.verificationStatus === 'VERIFIED' &&
          identityChanged && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),

        ...(employer.taxVerifiedAt &&
          taxIdentityChanged && {
            taxVerifiedAt: null,
          }),
      },
    });

    return this.getMyEmployerProfile(userId);
  }

  async submitEmployerVerification(userId: string) {
    const employer = await this.getEmployer(userId);

    if (employer.employerType !== 'COMPANY') {
      throw new BadRequestException(
        'Hồ sơ pháp lý doanh nghiệp chỉ áp dụng cho tài khoản COMPANY',
      );
    }

    if (employer.verificationStatus === 'VERIFIED') {
      throw new BadRequestException('Employer đã được xác minh');
    }

    if (employer.verificationStatus === 'PENDING') {
      throw new BadRequestException('Yêu cầu xác minh đang chờ Admin xử lý');
    }

    if (!employer.companyName?.trim()) {
      throw new BadRequestException('Vui lòng cập nhật tên doanh nghiệp');
    }

    if (!employer.contactName?.trim()) {
      throw new BadRequestException('Vui lòng cập nhật người liên hệ');
    }

    if (!employer.phone?.trim()) {
      throw new BadRequestException('Vui lòng cập nhật số điện thoại');
    }

    if (!employer.address?.trim()) {
      throw new BadRequestException('Vui lòng cập nhật địa chỉ doanh nghiệp');
    }

    if (!employer.taxCode?.trim()) {
      throw new BadRequestException('Vui lòng cập nhật mã số thuế');
    }

    if (!employer.businessLicense?.trim()) {
      throw new BadRequestException(
        'Vui lòng cập nhật thông tin giấy phép kinh doanh',
      );
    }

    await this.prisma.employerProfile.update({
      where: {
        id: employer.id,
      },
      data: {
        verificationStatus: 'PENDING',
        rejectionReason: null,
      },
    });

    return this.getMyEmployerProfile(userId);
  }

  // =====================================================
  // CATEGORY
  // =====================================================

  private async validateCategory(categoryId: string) {
    const category = await this.prisma.category.findFirst({
      where: {
        id: categoryId,
        status: true,
      },
    });

    if (!category) {
      throw new NotFoundException(
        'Ngành nghề không tồn tại hoặc đã bị vô hiệu hóa',
      );
    }
  }

  // =====================================================
  // SKILL
  // =====================================================

  private async validateSkills(skillIds: string[]) {
    if (skillIds.length === 0) {
      return;
    }

    const skills = await this.prisma.skill.findMany({
      where: {
        id: {
          in: skillIds,
        },
        status: true,
      },
    });

    if (skills.length !== skillIds.length) {
      throw new NotFoundException(
        'Có kỹ năng không tồn tại hoặc đã bị vô hiệu hóa',
      );
    }
  }

  private async resolveSkillIds(
    tx: any,
    skillIds: string[] = [],
    customSkills: string[] = [],
    categoryId?: string,
  ): Promise<string[]> {
    const finalIds = new Set<string>(skillIds);

    for (const rawName of customSkills) {
      const cleanName = rawName.trim();
      if (!cleanName) continue;

      const existing = await tx.skill.findFirst({
        where: { name: { equals: cleanName, mode: 'insensitive' } },
      });

      if (existing) {
        finalIds.add(existing.id);
      } else {
        const created = await tx.skill.create({
          data: {
            name: cleanName,
            categoryId: categoryId ?? null,
            status: true,
          },
        });
        finalIds.add(created.id);
      }
    }

    return Array.from(finalIds);
  }

  // =====================================================
  // DISTANCE
  // =====================================================

  private calculateDistanceKm(
    lat1: number,
    lon1: number,
    lat2: number,
    lon2: number,
  ) {
    const earthRadius = 6371;
    const toRad = (value: number) => (value * Math.PI) / 180;

    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);

    const a =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(toRad(lat1)) *
        Math.cos(toRad(lat2)) *
        Math.sin(dLon / 2) *
        Math.sin(dLon / 2);

    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

    return earthRadius * c;
  }

  private timeStringToDate(value: string) {
    return new Date(`1970-01-01T${value}:00.000Z`);
  }

  private validateJobSchedule(
    startTime: string,
    endTime: string,
    workDays: string[],
  ) {
    if (startTime === endTime) {
      throw new BadRequestException(
        'Giờ bắt đầu và giờ kết thúc không được giống nhau',
      );
    }

    if (workDays.length === 0) {
      throw new BadRequestException('Phải chọn ít nhất một ngày làm việc');
    }
  }

  private formatTimeValue(value: Date) {
    const hours = value.getUTCHours().toString().padStart(2, '0');
    const minutes = value.getUTCMinutes().toString().padStart(2, '0');

    return `${hours}:${minutes}`;
  }

  private getNormalizedHourlySalary(job: {
    salary: any;
    salaryType: string;
    startTime: Date | null;
    endTime: Date | null;
    workDays: string[];
  }): number | null {
    if (job.salary === null || job.salary === undefined) return null;
    const amount = Number(job.salary);
    if (Number.isNaN(amount)) return null;

    let shiftHours = 0;
    if (job.startTime && job.endTime) {
      const startMins =
        job.startTime.getUTCHours() * 60 + job.startTime.getUTCMinutes();
      let endMins =
        job.endTime.getUTCHours() * 60 + job.endTime.getUTCMinutes();
      if (endMins <= startMins) endMins += 24 * 60;
      shiftHours = (endMins - startMins) / 60;
    }

    switch (job.salaryType) {
      case 'HOURLY':
        return amount;

      case 'SHIFT': {
        const hours = shiftHours > 0 ? shiftHours : 4;
        return amount / hours;
      }

      case 'DAILY': {
        const hours = shiftHours > 0 ? shiftHours : 8;
        return amount / hours;
      }

      case 'MONTHLY': {
        const hoursPerDay = shiftHours > 0 ? shiftHours : 8;
        const daysPerWeek = job.workDays?.length > 0 ? job.workDays.length : 6;
        const monthlyHours = hoursPerDay * daysPerWeek * 4.33;
        return amount / monthlyHours;
      }

      case 'FIXED':
      default:
        return -1;
    }
  }

  private getDayLabelVi(day: string): string {
    const map: Record<string, string> = {
      MONDAY: 'Thứ 2',
      TUESDAY: 'Thứ 3',
      WEDNESDAY: 'Thứ 4',
      THURSDAY: 'Thứ 5',
      FRIDAY: 'Thứ 6',
      SATURDAY: 'Thứ 7',
      SUNDAY: 'Chủ nhật',
    };
    return map[day] ?? day;
  }

  // =====================================================
  // CREATE JOB
  // =====================================================

  async createJob(userId: string, dto: CreateJobDto) {
    const employer = await this.getEmployer(userId);
    const ext = dto as CreateJobDto & HighVolumeJobExtension;

    await this.validateCategory(dto.categoryId);

    const skillIds = dto.skillIds ?? [];
    await this.validateSkills(skillIds);

    if ((dto.latitude === undefined) !== (dto.longitude === undefined)) {
      throw new BadRequestException(
        'Phải cung cấp đầy đủ latitude và longitude',
      );
    }

    this.validateJobSchedule(dto.startTime, dto.endTime, dto.workDays);

    if (dto.deadline && new Date(dto.deadline) <= new Date()) {
      throw new BadRequestException(
        'Hạn ứng tuyển phải lớn hơn thời điểm hiện tại',
      );
    }

    const totalHeadcount = dto.headcount ?? 1;

    return this.prisma.$transaction(async (tx) => {
      const job = await tx.job.create({
        data: {
          employerId: employer.id,
          categoryId: dto.categoryId,
          title: dto.title.trim(),
          description: dto.description.trim(),
          requirements: this.normalizeNullableText(dto.requirements ?? ''),

          // SALARY
          salary: dto.salary,
          salaryType: dto.salaryType,

          // LOCATION
          location: dto.location.trim(),
          latitude: dto.latitude ?? null,
          longitude: dto.longitude ?? null,

          // SCHEDULE
          shiftType: dto.shiftType,
          startTime: this.timeStringToDate(dto.startTime),
          endTime: this.timeStringToDate(dto.endTime),
          workDays: dto.workDays,

          // CV (Mặc định false cho mô hình No-CV Part-time)
          cvRequired: dto.cvRequired ?? false,

          // DEADLINE
          deadline: dto.deadline ? new Date(dto.deadline) : null,

          workType: dto.workType ?? 'PART_TIME',
          flexibleSchedule: dto.flexibleSchedule ?? false,
          payoutFrequency: dto.payoutFrequency ?? 'AFTER_SHIFT',
          contactPerson: dto.contactPerson ?? employer.contactName ?? null,
          contactPhone: dto.contactPhone ?? employer.phone ?? null,
          experienceLevel: dto.experienceLevel ?? 'NO_EXPERIENCE',
          benefits: dto.benefits ?? null,
          headcount: totalHeadcount,
          acceptedCount: 0,

          // HIGH-VOLUME PART-TIME CONFIG
          hireMode: ext.hireMode ?? 'MANUAL',
          shiftSelectionMode: ext.shiftSelectionMode ?? 'FLEXIBLE_SHIFT',
          minShiftsPerWeek: Math.max(1, ext.minShiftsPerWeek ?? 1),
          autoCloseWhenFull: ext.autoCloseWhenFull ?? true,
          maxRadiusKm: ext.maxRadiusKm ?? null,
          minReliabilityScore: ext.minReliabilityScore ?? 70,
          requireReconfirm: ext.requireReconfirm ?? true,

          status: 'DRAFT',
        },
      });

      // 1. Tạo danh sách chi nhánh (JobBranch)
      if (ext.branches && ext.branches.length > 0) {
        await tx.jobBranch.createMany({
          data: ext.branches.map((b) => ({
            jobId: job.id,
            branchName: b.branchName.trim(),
            address: b.address.trim(),
            latitude: b.latitude,
            longitude: b.longitude,
            headcount: b.headcount ?? totalHeadcount,
          })),
        });
      } else if (dto.latitude !== undefined && dto.longitude !== undefined) {
        await tx.jobBranch.create({
          data: {
            jobId: job.id,
            branchName: employer.companyName || 'Cơ sở chính',
            address: dto.location.trim(),
            latitude: dto.latitude,
            longitude: dto.longitude,
            headcount: totalHeadcount,
          },
        });
      }

      // 2. Tạo danh sách ca làm việc (JobShift)
      if (ext.shifts && ext.shifts.length > 0) {
        await tx.jobShift.createMany({
          data: ext.shifts.map((s) => ({
            jobId: job.id,
            label: s.label.trim(),
            dayOfWeek: (s.dayOfWeek as any) ?? null,
            shiftDate: s.shiftDate ? new Date(s.shiftDate) : null,
            startMinute: s.startMinute,
            endMinute: s.endMinute,
            headcount: s.headcount ?? totalHeadcount,
          })),
        });
      } else {
        const startMin = this.timeStringToMinutes(dto.startTime);
        let endMin = this.timeStringToMinutes(dto.endTime);
        if (endMin <= startMin) endMin += 24 * 60;

        await tx.jobShift.createMany({
          data: dto.workDays.map((day) => ({
            jobId: job.id,
            label: `${this.getDayLabelVi(day)} (${dto.startTime} - ${dto.endTime})`,
            dayOfWeek: day,
            startMinute: startMin,
            endMinute: endMin,
            headcount: totalHeadcount,
          })),
        });
      }

      const allSkillIds = await this.resolveSkillIds(
        tx,
        skillIds,
        dto.customSkills ?? [],
        dto.categoryId,
      );

      if (allSkillIds.length > 0) {
        await tx.jobSkill.createMany({
          data: allSkillIds.map((skillId) => ({
            jobId: job.id,
            skillId,
          })),
        });
      }

      return tx.job.findUnique({
        where: {
          id: job.id,
        },
        include: {
          category: true,
          branches: true,
          shifts: true,
          jobSkills: {
            include: {
              skill: true,
            },
          },
        },
      });
    });
  }

  // =====================================================
  // EMPLOYER JOB LIST
  // =====================================================

  async getMyJobs(userId: string) {
    const employer = await this.getEmployer(userId);

    return this.prisma.job.findMany({
      where: {
        employerId: employer.id,
      },
      include: {
        category: true,
        branches: true,
        shifts: true,
        jobSkills: {
          include: {
            skill: true,
          },
        },
        _count: {
          select: {
            applications: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });
  }

  // =====================================================
  // EMPLOYER JOB DETAIL
  // =====================================================

  async getMyJobById(userId: string, jobId: string) {
    const employer = await this.getEmployer(userId);

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        employerId: employer.id,
      },
      include: {
        category: true,
        branches: true,
        shifts: true,
        jobSkills: {
          include: {
            skill: true,
          },
        },
        _count: {
          select: {
            applications: true,
          },
        },
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    return job;
  }

  // =====================================================
  // UPDATE JOB
  // =====================================================

  async updateJob(userId: string, jobId: string, dto: UpdateJobDto) {
    const employer = await this.getEmployer(userId);
    const ext = dto as UpdateJobDto & HighVolumeJobExtension;

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        employerId: employer.id,
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    if (job.status === 'HIDDEN') {
      throw new BadRequestException('Tin tuyển dụng đang bị Admin ẩn');
    }

    if (dto.headcount !== undefined && dto.headcount < 1) {
      throw new BadRequestException(
        'Số lượng cần tuyển phải lớn hơn hoặc bằng 1',
      );
    }

    const unsafeReason = this.detectUnsafeJobContent(
      dto.title ?? job.title,
      dto.description ?? job.description,
      dto.requirements !== undefined ? dto.requirements : job.requirements,
      dto.benefits !== undefined ? dto.benefits : job.benefits,
    );
    if (unsafeReason) {
      throw new BadRequestException(
        `Nội dung tin tuyển dụng không hợp lệ do ${unsafeReason}.`,
      );
    }

    if (dto.categoryId !== undefined) {
      await this.validateCategory(dto.categoryId);
    }

    if (dto.skillIds !== undefined) {
      await this.validateSkills(dto.skillIds);
    }

    const nextLatitude =
      dto.latitude !== undefined
        ? dto.latitude
        : job.latitude === null
          ? null
          : Number(job.latitude);

    const nextLongitude =
      dto.longitude !== undefined
        ? dto.longitude
        : job.longitude === null
          ? null
          : Number(job.longitude);

    if ((nextLatitude === null) !== (nextLongitude === null)) {
      throw new BadRequestException(
        'Latitude và longitude phải được cập nhật cùng nhau',
      );
    }

    const nextStartTime =
      dto.startTime ??
      (job.startTime ? this.formatTimeValue(job.startTime) : null);

    const nextEndTime =
      dto.endTime ?? (job.endTime ? this.formatTimeValue(job.endTime) : null);

    const nextWorkDays = dto.workDays ?? job.workDays;

    if (
      dto.startTime !== undefined ||
      dto.endTime !== undefined ||
      dto.workDays !== undefined
    ) {
      if (!nextStartTime || !nextEndTime) {
        throw new BadRequestException(
          'Phải có đầy đủ giờ bắt đầu và giờ kết thúc',
        );
      }

      if (nextStartTime === nextEndTime) {
        throw new BadRequestException(
          'Giờ bắt đầu và giờ kết thúc không được giống nhau',
        );
      }

      if (nextWorkDays.length === 0) {
        throw new BadRequestException('Phải chọn ít nhất một ngày làm việc');
      }
    }

    if (
      dto.deadline !== undefined &&
      dto.deadline !== null &&
      new Date(dto.deadline) <= new Date()
    ) {
      throw new BadRequestException(
        'Hạn ứng tuyển phải lớn hơn thời điểm hiện tại',
      );
    }

    const parseDateKey = (value?: Date | string | null) => {
      if (!value) return null;
      const d = new Date(value);
      return Number.isNaN(d.getTime())
        ? String(value)
        : d.toISOString().slice(0, 10);
    };

    return this.prisma.$transaction(async (tx) => {
      // Update trước để giữ row lock trên jobs trong transaction, chống race với thao tác duyệt đơn
      const updatedJob = await tx.job.update({
        where: {
          id: jobId,
        },
        data: {
          ...(dto.title !== undefined && {
            title: dto.title.trim(),
          }),
          ...(dto.description !== undefined && {
            description: dto.description.trim(),
          }),
          ...(dto.requirements !== undefined && {
            requirements:
              dto.requirements === null
                ? null
                : this.normalizeNullableText(dto.requirements),
          }),
          ...(dto.categoryId !== undefined && {
            categoryId: dto.categoryId,
          }),
          ...(dto.salary !== undefined && {
            salary: dto.salary,
          }),
          ...(dto.salaryType !== undefined && {
            salaryType: dto.salaryType,
          }),
          ...(dto.location !== undefined && {
            location: dto.location.trim(),
          }),
          ...(dto.latitude !== undefined && {
            latitude: dto.latitude,
          }),
          ...(dto.longitude !== undefined && {
            longitude: dto.longitude,
          }),
          ...(dto.shiftType !== undefined && {
            shiftType: dto.shiftType,
          }),
          ...(dto.startTime !== undefined && {
            startTime: this.timeStringToDate(dto.startTime),
          }),
          ...(dto.endTime !== undefined && {
            endTime: this.timeStringToDate(dto.endTime),
          }),
          ...(dto.workDays !== undefined && {
            workDays: dto.workDays,
          }),
          ...(dto.cvRequired !== undefined && {
            cvRequired: dto.cvRequired,
          }),
          ...(dto.deadline !== undefined && {
            deadline: dto.deadline === null ? null : new Date(dto.deadline),
          }),
          ...(dto.workType !== undefined && { workType: dto.workType }),
          ...(dto.flexibleSchedule !== undefined && {
            flexibleSchedule: dto.flexibleSchedule,
          }),
          ...(dto.payoutFrequency !== undefined && {
            payoutFrequency: dto.payoutFrequency,
          }),
          ...(dto.contactPerson !== undefined && {
            contactPerson: dto.contactPerson,
          }),
          ...(dto.contactPhone !== undefined && {
            contactPhone: dto.contactPhone,
          }),
          ...(dto.experienceLevel !== undefined && {
            experienceLevel: dto.experienceLevel,
          }),
          ...(dto.benefits !== undefined && { benefits: dto.benefits }),
          ...(dto.headcount !== undefined && { headcount: dto.headcount }),
          ...(ext.hireMode !== undefined && { hireMode: ext.hireMode }),
          ...(ext.shiftSelectionMode !== undefined && {
            shiftSelectionMode: ext.shiftSelectionMode,
          }),
          ...(ext.minShiftsPerWeek !== undefined && {
            minShiftsPerWeek: Math.max(1, ext.minShiftsPerWeek),
          }),
          ...(ext.autoCloseWhenFull !== undefined && {
            autoCloseWhenFull: ext.autoCloseWhenFull,
          }),
          ...(ext.maxRadiusKm !== undefined && {
            maxRadiusKm: ext.maxRadiusKm,
          }),
          ...(ext.minReliabilityScore !== undefined && {
            minReliabilityScore: ext.minReliabilityScore,
          }),
          ...(ext.requireReconfirm !== undefined && {
            requireReconfirm: ext.requireReconfirm,
          }),
        },
      });

      if (updatedJob.headcount < updatedJob.acceptedCount) {
        throw new BadRequestException(
          `Không thể giảm số lượng cần tuyển xuống thấp hơn số ứng viên đã nhận (${updatedJob.acceptedCount})`,
        );
      }

      if (
        updatedJob.status === 'FULL' &&
        updatedJob.headcount > updatedJob.acceptedCount &&
        (!updatedJob.deadline || updatedJob.deadline > new Date())
      ) {
        await tx.job.update({
          where: { id: jobId },
          data: { status: 'PUBLISHED' },
        });
      } else if (
        updatedJob.status === 'PUBLISHED' &&
        updatedJob.autoCloseWhenFull &&
        updatedJob.acceptedCount >= updatedJob.headcount
      ) {
        await tx.job.update({
          where: { id: jobId },
          data: { status: 'FULL' },
        });
      }

      const applicationCount = await tx.application.count({
        where: { jobId },
      });

      // Cập nhật chi nhánh an toàn (không xóa trắng nếu đã có đơn ứng tuyển)
      if (ext.branches !== undefined) {
        if (applicationCount === 0) {
          await tx.jobBranch.deleteMany({ where: { jobId } });
          if (ext.branches.length > 0) {
            await tx.jobBranch.createMany({
              data: ext.branches.map((b) => ({
                jobId,
                branchName: b.branchName.trim(),
                address: b.address.trim(),
                latitude: b.latitude,
                longitude: b.longitude,
                headcount: b.headcount ?? updatedJob.headcount,
              })),
            });
          }
        } else {
          const existingBranches = await tx.jobBranch.findMany({
            where: { jobId },
          });
          // Fallback về job.headcount cũ để không báo lỗi giả khi tăng headcount tin mà không sửa chi nhánh
          const normalizeBranch = (b: {
            branchName: string;
            address: string;
            latitude: any;
            longitude: any;
            headcount?: number;
          }) =>
            JSON.stringify([
              b.branchName.trim(),
              b.address.trim(),
              Number(b.latitude).toFixed(6),
              Number(b.longitude).toFixed(6),
              b.headcount ?? job.headcount,
            ]);

          const oldSig = existingBranches.map(normalizeBranch).sort().join('|');
          const newSig = ext.branches.map(normalizeBranch).sort().join('|');
          if (oldSig !== newSig) {
            throw new BadRequestException(
              'Tin đã có ứng viên ứng tuyển, không thể xóa hoặc thay đổi danh sách chi nhánh.',
            );
          }
        }
      }

      // Cập nhật ca làm việc an toàn (không xóa trắng nếu đã có đơn ứng tuyển)
      if (ext.shifts !== undefined) {
        if (applicationCount === 0) {
          await tx.jobShift.deleteMany({ where: { jobId } });
          if (ext.shifts.length > 0) {
            await tx.jobShift.createMany({
              data: ext.shifts.map((s) => ({
                jobId,
                label: s.label.trim(),
                dayOfWeek: (s.dayOfWeek as any) ?? null,
                shiftDate: s.shiftDate ? new Date(s.shiftDate) : null,
                startMinute: s.startMinute,
                endMinute: s.endMinute,
                headcount: s.headcount ?? updatedJob.headcount,
              })),
            });
          }
        } else {
          const existingShifts = await tx.jobShift.findMany({
            where: { jobId },
          });
          // Fallback về job.headcount cũ để không báo lỗi giả khi tăng headcount tin mà không sửa ca
          const normalizeShift = (s: {
            label: string;
            dayOfWeek?: string | null;
            shiftDate?: Date | string | null;
            startMinute: number;
            endMinute: number;
            headcount?: number;
          }) =>
            JSON.stringify([
              s.label.trim(),
              s.dayOfWeek ?? null,
              parseDateKey(s.shiftDate),
              Number(s.startMinute),
              Number(s.endMinute),
              s.headcount ?? job.headcount,
            ]);

          const oldSig = existingShifts.map(normalizeShift).sort().join('|');
          const newSig = ext.shifts.map(normalizeShift).sort().join('|');
          if (oldSig !== newSig) {
            throw new BadRequestException(
              'Tin đã có ứng viên ứng tuyển, không thể xóa hoặc thay đổi danh sách ca làm.',
            );
          }
        }
      }

      // Giữ lại kỹ năng cũ nếu client chỉ gửi thêm customSkills mà không gửi skillIds
      if (dto.skillIds !== undefined || dto.customSkills !== undefined) {
        const baseSkillIds =
          dto.skillIds !== undefined
            ? dto.skillIds
            : (
                await tx.jobSkill.findMany({
                  where: { jobId },
                  select: { skillId: true },
                })
              ).map((js) => js.skillId);

        const allSkillIds = await this.resolveSkillIds(
          tx,
          baseSkillIds,
          dto.customSkills ?? [],
          dto.categoryId ?? job.categoryId,
        );

        await tx.jobSkill.deleteMany({
          where: {
            jobId,
          },
        });

        if (allSkillIds.length > 0) {
          await tx.jobSkill.createMany({
            data: allSkillIds.map((skillId) => ({
              jobId,
              skillId,
            })),
          });
        }
      }

      // Gửi thông báo cho ứng viên đang liên quan nếu thay đổi thông tin cốt lõi
      if (applicationCount > 0) {
        const changedFields: string[] = [];
        const prevSalary = job.salary === null ? null : Number(job.salary);
        const nextSalary =
          dto.salary === undefined || dto.salary === null
            ? null
            : Number(dto.salary);
        if (dto.salary !== undefined && nextSalary !== prevSalary) {
          changedFields.push('mức lương');
        }
        if (dto.salaryType !== undefined && dto.salaryType !== job.salaryType) {
          changedFields.push('đơn vị tính lương');
        }
        if (dto.location !== undefined && dto.location.trim() !== job.location) {
          changedFields.push('địa điểm làm việc');
        }
        const prevStart = job.startTime
          ? this.formatTimeValue(job.startTime)
          : null;
        const prevEnd = job.endTime ? this.formatTimeValue(job.endTime) : null;
        if (
          (dto.startTime !== undefined && dto.startTime !== prevStart) ||
          (dto.endTime !== undefined && dto.endTime !== prevEnd)
        ) {
          changedFields.push('khung giờ làm việc');
        }
        if (
          dto.workDays !== undefined &&
          [...dto.workDays].sort().join(',') !==
            [...job.workDays].sort().join(',')
        ) {
          changedFields.push('ngày làm việc');
        }

        if (changedFields.length > 0) {
          const activeApps = await tx.application.findMany({
            where: {
              jobId,
              status: {
                in: [
                  'APPLIED',
                  'REVIEWING',
                  'SHORTLISTED',
                  'WAITLIST',
                  'ACCEPTED',
                ],
              },
            },
            select: {
              worker: { select: { userId: true } },
            },
          });

          if (activeApps.length > 0) {
            await tx.notification.createMany({
              data: activeApps.map((app) => ({
                userId: app.worker.userId,
                title: 'Tin tuyển dụng có cập nhật mới',
                content: `Công việc "${updatedJob.title}" vừa thay đổi: ${changedFields.join(', ')}. Vui lòng kiểm tra lại nếu cần.`,
                type: 'JOB_UPDATED',
                referenceType: 'JOB',
                referenceId: jobId,
              })),
            });
          }
        }
      }

      return tx.job.findUnique({
        where: {
          id: jobId,
        },
        include: {
          category: true,
          branches: true,
          shifts: true,
          jobSkills: {
            include: {
              skill: true,
            },
          },
          _count: {
            select: {
              applications: true,
            },
          },
        },
      });
    });
  }

  // =====================================================
  // PUBLISH JOB
  // =====================================================

  async publishJob(userId: string, jobId: string) {
    const employer = await this.getEmployer(userId);

    return this.publishJobWithTierLimit(employer, jobId, 'DRAFT');
  }

  // =====================================================
  // CLOSE JOB
  // =====================================================

  async closeJob(userId: string, jobId: string) {
    const employer = await this.getEmployer(userId);

    return this.prisma.$transaction(async (tx) => {
      const job = await tx.job.findFirst({
        where: {
          id: jobId,
          employerId: employer.id,
        },
      });

      if (!job) {
        throw new NotFoundException('Không tìm thấy tin tuyển dụng');
      }

      if (job.status !== 'PUBLISHED' && job.status !== 'FULL') {
        throw new BadRequestException(
          'Chỉ tin đang PUBLISHED hoặc FULL mới có thể đóng',
        );
      }

      const closedResult = await tx.job.updateMany({
        where: {
          id: jobId,
          status: { in: ['PUBLISHED', 'FULL'] },
        },
        data: {
          status: 'CLOSED',
        },
      });

      if (closedResult.count === 0) {
        throw new BadRequestException(
          'Tin tuyển dụng đã được đóng hoặc thay đổi trạng thái',
        );
      }

      const closedJob = await tx.job.findUnique({ where: { id: jobId } });

      const pendingApplications = await tx.application.findMany({
        where: {
          jobId,
          status: {
            in: ['APPLIED', 'REVIEWING', 'SHORTLISTED', 'WAITLIST'],
          },
        },
        select: {
          id: true,
          worker: {
            select: { userId: true },
          },
        },
      });

      if (pendingApplications.length > 0) {
        await tx.application.updateMany({
          where: {
            id: { in: pendingApplications.map((a) => a.id) },
            status: {
              in: ['APPLIED', 'REVIEWING', 'SHORTLISTED', 'WAITLIST'],
            },
          },
          data: {
            status: 'REJECTED',
            waitlistRank: null,
            offerExpiresAt: null,
          },
        });

        await tx.notification.createMany({
          data: pendingApplications.map((app) => ({
            userId: app.worker.userId,
            title: 'Tin tuyển dụng đã đóng',
            content: `Tin tuyển dụng "${job.title}" đã ngừng nhận hồ sơ hoặc đã tuyển đủ nhân sự. Hồ sơ của bạn đã được đóng lại.`,
            type: 'APPLICATION_REJECTED',
            referenceType: 'APPLICATION',
            referenceId: app.id,
          })),
        });
      }

      return {
        ...closedJob,
        closedPendingApplicationsCount: pendingApplications.length,
      };
    });
  }

  // =====================================================
  // REPUBLISH JOB
  // =====================================================

  async republishJob(userId: string, jobId: string) {
    const employer = await this.getEmployer(userId);

    return this.publishJobWithTierLimit(employer, jobId, 'CLOSED');
  }

  private getActiveJobLimit(employer: {
    employerType: string | null;
    verificationStatus: string;
    phoneVerifiedAt: Date | null;
    identityVerifiedAt: Date | null;
    taxVerifiedAt: Date | null;
  }) {
    if (
      employer.employerType === 'COMPANY' &&
      employer.verificationStatus === 'VERIFIED'
    ) {
      return 10;
    }

    if (
      employer.employerType === 'INDIVIDUAL' &&
      employer.phoneVerifiedAt &&
      employer.identityVerifiedAt
    ) {
      return 2;
    }

    if (employer.employerType === 'COMPANY' && employer.taxVerifiedAt) {
      return 2;
    }

    return 1;
  }

  private async publishJobWithTierLimit(
    employer: Awaited<ReturnType<JobsService['getEmployer']>>,
    jobId: string,
    requiredStatus: 'DRAFT' | 'CLOSED',
  ) {
    const baseActiveJobLimit = this.getActiveJobLimit(employer);

    try {
      return await this.prisma.$transaction(
        async (tx) => {
          const job = await tx.job.findFirst({
            where: {
              id: jobId,
              employerId: employer.id,
            },
          });

          if (!job) {
            throw new NotFoundException('Không tìm thấy tin tuyển dụng');
          }

          if (job.status !== requiredStatus) {
            throw new BadRequestException(
              requiredStatus === 'DRAFT'
                ? 'Chỉ tin DRAFT mới có thể được đăng'
                : 'Chỉ tin CLOSED mới có thể đăng lại',
            );
          }

          if (job.deadline && job.deadline <= new Date()) {
            throw new BadRequestException(
              requiredStatus === 'DRAFT'
                ? 'Hạn ứng tuyển đã hết'
                : 'Hãy cập nhật hạn ứng tuyển mới trước khi đăng lại',
            );
          }

          const unsafeReason = this.detectUnsafeJobContent(
            job.title,
            job.description,
            job.requirements,
            job.benefits,
          );
          if (unsafeReason) {
            throw new BadRequestException(
              `Không thể đăng tin do phát hiện ${unsafeReason}. Vui lòng chỉnh sửa nội dung trước khi đăng.`,
            );
          }

          if (job.acceptedCount >= job.headcount) {
            throw new BadRequestException(
              'Tin tuyển dụng đã tuyển đủ chỉ tiêu. Vui lòng tăng số lượng cần tuyển trước khi đăng lại.',
            );
          }

          const activeJobCount = await tx.job.count({
            where: {
              employerId: employer.id,
              status: { in: ['PUBLISHED', 'FULL'] },
            },
          });

          if (activeJobCount >= baseActiveJobLimit) {
            throw new BadRequestException({
              code: 'EMPLOYER_ACTIVE_JOB_LIMIT',
              message:
                'Bạn đã đạt giới hạn tin đang hiển thị. Hãy hoàn tất xác minh tài khoản để đăng thêm tin.',
              activeJobLimit: baseActiveJobLimit,
              verificationRequired: true,
            });
          }

          return tx.job.update({
            where: { id: jobId },
            data: { status: 'PUBLISHED' },
          });
        },
        { isolationLevel: 'Serializable' },
      );
    } catch (error: any) {
      if (error?.code === 'P2034') {
        throw new BadRequestException(
          'Hệ thống đang xử lý đồng thời yêu cầu đăng tin khác, vui lòng thử lại',
        );
      }
      throw error;
    }
  }

  // =====================================================
  // ACTIVE CATEGORIES
  // =====================================================

  async getActiveCategories() {
    return this.prisma.category.findMany({
      where: {
        status: true,
      },
      include: {
        _count: {
          select: { skills: true },
        },
      },
      orderBy: {
        name: 'asc',
      },
    });
  }

  // =====================================================
  // ACTIVE SKILLS (Hỗ trợ lọc theo ngành + kỹ năng mềm dùng chung)
  // =====================================================

  async getActiveSkills(categoryId?: string) {
    return this.prisma.skill.findMany({
      where: {
        status: true,
        ...(categoryId
          ? {
              OR: [{ categoryId }, { categoryId: null }],
            }
          : {}),
      },
      include: {
        category: {
          select: { id: true, name: true },
        },
      },
      orderBy: {
        name: 'asc',
      },
    });
  }

  // =====================================================
  // WORKER SEARCH JOBS
  // =====================================================

  async searchJobs(userId: string | undefined, dto: SearchJobsDto) {
    const worker = userId
      ? await this.prisma.workerProfile.findUnique({
          where: {
            userId,
          },
        })
      : null;

    if (
      dto.minSalary !== undefined &&
      dto.maxSalary !== undefined &&
      dto.minSalary > dto.maxSalary
    ) {
      throw new BadRequestException(
        'Mức lương tối thiểu không được lớn hơn mức lương tối đa',
      );
    }

    if ((dto.latitude === undefined) !== (dto.longitude === undefined)) {
      throw new BadRequestException(
        'Phải cung cấp đầy đủ latitude và longitude',
      );
    }

    const workerLatitude =
      worker?.latitude != null ? Number(worker.latitude) : undefined;

    const workerLongitude =
      worker?.longitude != null ? Number(worker.longitude) : undefined;

    const latitude = dto.latitude ?? workerLatitude;
    const longitude = dto.longitude ?? workerLongitude;

    if (
      dto.maxDistanceKm !== undefined &&
      (latitude === undefined || longitude === undefined)
    ) {
      throw new BadRequestException('Cần có vị trí để lọc theo khoảng cách');
    }

    const andConditions: any[] = [
      {
        OR: [
          {
            deadline: null,
          },
          {
            deadline: {
              gt: new Date(),
            },
          },
        ],
      },
    ];

    const keyword = dto.keyword?.trim();

    if (keyword && keyword.length > 0) {
      andConditions.push({
        OR: [
          {
            title: {
              contains: keyword,
              mode: 'insensitive',
            },
          },
          {
            description: {
              contains: keyword,
              mode: 'insensitive',
            },
          },
          {
            location: {
              contains: keyword,
              mode: 'insensitive',
            },
          },
          {
            branches: {
              some: {
                OR: [
                  { branchName: { contains: keyword, mode: 'insensitive' } },
                  { address: { contains: keyword, mode: 'insensitive' } },
                ],
              },
            },
          },
          {
            category: {
              name: {
                contains: keyword,
                mode: 'insensitive',
              },
            },
          },
        ],
      });
    }

    const locationText = dto.location?.trim();

    if (locationText && locationText.length > 0) {
      andConditions.push({
        OR: [
          {
            location: {
              contains: locationText,
              mode: 'insensitive',
            },
          },
          {
            branches: {
              some: {
                address: {
                  contains: locationText,
                  mode: 'insensitive',
                },
              },
            },
          },
        ],
      });
    }

    if (dto.salaryType !== undefined) {
      andConditions.push({
        salaryType: dto.salaryType,
      });
    }

    if (dto.shiftType !== undefined) {
      andConditions.push({
        shiftType: dto.shiftType,
      });
    }

    if (dto.workDays !== undefined && dto.workDays.length > 0) {
      andConditions.push({
        workDays: {
          hasSome: dto.workDays,
        },
      });
    }

    if (dto.skillIds !== undefined && dto.skillIds.length > 0) {
      andConditions.push({
        jobSkills: {
          some: {
            skillId: {
              in: dto.skillIds,
            },
          },
        },
      });
    }

    const employerWhere: Record<string, any> = {
      user: { status: 'ACTIVE' },
    };
    if (dto.employerType) {
      employerWhere.employerType = dto.employerType;
    }

    const jobs = await this.prisma.job.findMany({
      where: {
        status: { in: ['PUBLISHED', 'FULL'] },
        employer: employerWhere,

        ...(dto.categoryId
          ? {
              categoryId: dto.categoryId,
            }
          : {}),

        ...(dto.cvRequired !== undefined
          ? {
              cvRequired: dto.cvRequired,
            }
          : {}),

        ...(dto.minSalary !== undefined || dto.maxSalary !== undefined
          ? {
              salary: {
                ...(dto.minSalary !== undefined
                  ? {
                      gte: dto.minSalary,
                    }
                  : {}),
                ...(dto.maxSalary !== undefined
                  ? {
                      lte: dto.maxSalary,
                    }
                  : {}),
              },
            }
          : {}),

        AND: andConditions,
      },

      include: {
        category: true,
        branches: true,
        shifts: true,
        employer: {
          select: {
            id: true,
            companyName: true,
            avatarUrl: true,
            address: true,
            employerType: true,
            phoneVerifiedAt: true,
            identityVerifiedAt: true,
            taxVerifiedAt: true,
            verificationStatus: true,
            responseRate: true,
            avgResponseMinutes: true,
          },
        },
        jobSkills: {
          include: {
            skill: true,
          },
        },
        _count: {
          select: {
            applications: true,
          },
        },
      },

      orderBy: {
        createdAt: 'desc',
      },
    });

    let result = jobs.map((job) => {
      let distanceKm: number | null = null;

      if (latitude !== undefined && longitude !== undefined) {
        if (job.branches.length > 0) {
          const branchDistances = job.branches.map((b) =>
            this.calculateDistanceKm(
              latitude,
              longitude,
              Number(b.latitude),
              Number(b.longitude),
            ),
          );
          distanceKm = Math.min(...branchDistances);
          distanceKm = Math.round(distanceKm * 10) / 10;
        } else if (job.latitude !== null && job.longitude !== null) {
          distanceKm = this.calculateDistanceKm(
            latitude,
            longitude,
            Number(job.latitude),
            Number(job.longitude),
          );
          distanceKm = Math.round(distanceKm * 10) / 10;
        }
      }

      const remainingSlots = Math.max(0, job.headcount - job.acceptedCount);
      const outOfJobRadius =
        job.maxRadiusKm != null &&
        distanceKm != null &&
        distanceKm > Number(job.maxRadiusKm);

      return {
        ...job,
        employer: {
          ...job.employer,
          ...this.getPublicEmployerTrustInfo(job.employer),
        },
        distanceKm,
        remainingSlots,
        outOfJobRadius,
      };
    });

    if (dto.maxDistanceKm !== undefined) {
      result = result.filter(
        (job) =>
          job.distanceKm !== null && job.distanceKm <= dto.maxDistanceKm!,
      );
    }

    result.sort((a, b) => {
      const priorityDifference =
        Number(this.getPublicEmployerTrustInfo(b.employer).isVip) -
        Number(this.getPublicEmployerTrustInfo(a.employer).isVip);
      if (priorityDifference !== 0) return priorityDifference;

      return b.createdAt.getTime() - a.createdAt.getTime();
    });

    switch (dto.sort) {
      case JobSortDto.SALARY_ASC:
        result.sort((a, b) => {
          const salA = this.getNormalizedHourlySalary(a);
          const salB = this.getNormalizedHourlySalary(b);

          if (salA === null && salB === null) return 0;
          if (salA === null || salA < 0) return 1;
          if (salB === null || salB < 0) return -1;

          return salA - salB;
        });
        break;

      case JobSortDto.SALARY_DESC:
        result.sort((a, b) => {
          const salA = this.getNormalizedHourlySalary(a);
          const salB = this.getNormalizedHourlySalary(b);

          if (salA === null && salB === null) return 0;
          if (salA === null || salA < 0) return 1;
          if (salB === null || salB < 0) return -1;

          return salB - salA;
        });
        break;

      case JobSortDto.DISTANCE:
        result.sort((a, b) => {
          if (a.distanceKm === null && b.distanceKm === null) return 0;
          if (a.distanceKm === null) return 1;
          if (b.distanceKm === null) return -1;

          return a.distanceKm - b.distanceKm;
        });
        break;

      case JobSortDto.NEWEST:
      default:
        break;
    }

    const page = dto.page ?? 1;
    const limit = dto.limit ?? 20;
    const total = result.length;
    const totalPages = total === 0 ? 0 : Math.ceil(total / limit);
    const start = (page - 1) * limit;
    const items = result.slice(start, start + limit);

    return {
      page,
      limit,
      total,
      totalPages,
      items,
    };
  }

  // =====================================================
  // WORKER JOB DETAIL
  // =====================================================

  async getPublishedJobById(jobId: string) {
    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        status: { in: ['PUBLISHED', 'FULL'] },
        employer: {
          user: { status: 'ACTIVE' },
        },
        OR: [
          {
            deadline: null,
          },
          {
            deadline: {
              gt: new Date(),
            },
          },
        ],
      },
      include: {
        category: true,
        branches: true,
        shifts: true,
        employer: {
          select: {
            id: true,
            companyName: true,
            description: true,
            avatarUrl: true,
            address: true,
            employerType: true,
            phoneVerifiedAt: true,
            identityVerifiedAt: true,
            taxVerifiedAt: true,
            verificationStatus: true,
            responseRate: true,
            avgResponseMinutes: true,
          },
        },
        jobSkills: {
          include: {
            skill: true,
          },
        },
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy việc làm hoặc tin đã đóng');
    }

    return {
      ...job,
      remainingSlots: Math.max(0, job.headcount - job.acceptedCount),
      employer: {
        ...job.employer,
        ...this.getPublicEmployerTrustInfo(job.employer),
      },
    };
  }

  // =====================================================
  // REPORT JOB (AUTO-HIDE ON MULTIPLE REPORTS)
  // =====================================================

  async reportJob(
    userId: string,
    jobId: string,
    reason: string,
    description?: string,
  ) {
    const cleanReason = typeof reason === 'string' ? reason.trim() : '';
    if (!cleanReason) {
      throw new BadRequestException(
        'Vui lòng chọn lý do báo cáo tin tuyển dụng',
      );
    }

    const cleanDescription =
      typeof description === 'string' && description.trim()
        ? description.trim()
        : null;

    const job = await this.prisma.job.findUnique({
      where: { id: jobId },
      select: {
        id: true,
        status: true,
        employer: { select: { userId: true } },
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    if (job.employer.userId === userId) {
      throw new BadRequestException(
        'Bạn không thể tự báo cáo tin của chính mình',
      );
    }

    const existingReport = await this.prisma.report.findFirst({
      where: {
        reporterId: userId,
        targetType: 'JOB',
        targetId: jobId,
        status: { in: ['OPEN', 'REVIEWING'] },
      },
    });

    if (existingReport) {
      throw new BadRequestException(
        'Bạn đã gửi báo cáo cho tin tuyển dụng này trước đó',
      );
    }

    return this.prisma.$transaction(async (tx) => {
      const report = await tx.report.create({
        data: {
          reporterId: userId,
          targetType: 'JOB',
          targetId: jobId,
          reason: cleanReason,
          description: cleanDescription,
        },
      });

      const activeReportsCount = await tx.report.count({
        where: {
          targetType: 'JOB',
          targetId: jobId,
          status: { in: ['OPEN', 'REVIEWING'] },
        },
      });

      let autoHidden = false;
      if (
        activeReportsCount >= 3 &&
        (job.status === 'PUBLISHED' || job.status === 'FULL')
      ) {
        const hiddenResult = await tx.job.updateMany({
          where: {
            id: jobId,
            status: { in: ['PUBLISHED', 'FULL'] },
          },
          data: {
            status: 'HIDDEN',
            moderationReason:
              'Tự động tạm ẩn do nhận nhiều báo cáo vi phạm từ người lao động',
          },
        });
        autoHidden = hiddenResult.count > 0;
      }

      return {
        reportId: report.id,
        autoHidden,
        message: autoHidden
          ? 'Cảm ơn bạn. Tin tuyển dụng đã được tạm ẩn để quản trị viên kiểm tra.'
          : 'Đã ghi nhận báo cáo của bạn.',
      };
    });
  }

  // =====================================================
  // 10-SECOND AI QUICK PARSE
  // =====================================================

  async parseQuickJobPrompt(userId: string, prompt: string) {
    const employer = await this.getEmployer(userId);

    if (typeof prompt !== 'string' || prompt.trim().length < 5) {
      throw new BadRequestException(
        'Vui lòng nhập mô tả công việc ngắn gọn (ít nhất 5 ký tự)',
      );
    }

    const [categories, skills] = await Promise.all([
      this.prisma.category.findMany({ where: { status: true } }),
      this.prisma.skill.findMany({ where: { status: true } }),
    ]);

    const aiBaseUrl =
      process.env.AI_SERVICE_URL || 'http://joblink_ai_service:8000';

    try {
      const response = await fetch(`${aiBaseUrl}/parse-quick-job`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          prompt: prompt.trim(),
          availableCategories: categories.map((c) => c.name),
          availableSkills: skills.map((s) => s.name),
        }),
        signal: AbortSignal.timeout(8000),
      });

      if (!response.ok) {
        throw new Error(`AI service returned ${response.status}`);
      }

      const parsed = await response.json();

      const matchedCategory =
        categories.find(
          (c) =>
            c.name.toLowerCase() ===
            parsed.suggestedCategoryName?.toLowerCase(),
        ) ??
        categories[0] ??
        null;

      const matchedSkillIds = skills
        .filter((s) =>
          (parsed.suggestedSkillNames ?? []).some(
            (name: string) => name.toLowerCase() === s.name.toLowerCase(),
          ),
        )
        .map((s) => s.id);

      const existingSkillNamesLower = new Set(
        skills.map((s) => s.name.toLowerCase()),
      );
      const unmatchedSkillNames = (parsed.suggestedSkillNames ?? []).filter(
        (name: string) => !existingSkillNamesLower.has(name.toLowerCase()),
      );

      return {
        ...parsed,
        benefits: parsed.benefits ?? null,
        categoryId: matchedCategory?.id ?? null,
        skillIds: matchedSkillIds,
        customSkills: unmatchedSkillNames,
        location: parsed.locationHint || employer.address || '',
        contactPerson: employer.contactName ?? null,
        contactPhone: employer.phone ?? null,
      };
    } catch {
      return {
        title: prompt.trim().slice(0, 80),
        headcount: 1,
        salary: null,
        salaryType: 'HOURLY',
        shiftType: 'FLEXIBLE',
        startTime: '08:00',
        endTime: '17:00',
        workDays: [
          'MONDAY',
          'TUESDAY',
          'WEDNESDAY',
          'THURSDAY',
          'FRIDAY',
          'SATURDAY',
        ],
        workType: 'PART_TIME',
        payoutFrequency: 'AFTER_SHIFT',
        experienceLevel: 'NO_EXPERIENCE',
        benefits: null,
        categoryId: categories[0]?.id ?? null,
        skillIds: [],
        customSkills: [],
        location: employer.address || '',
        contactPerson: employer.contactName ?? null,
        contactPhone: employer.phone ?? null,
        description: prompt.trim(),
        requirements: 'Nhanh nhẹn, đi làm đúng giờ.',
      };
    }
  }

  async quickParseJob(userId: string, prompt: string) {
    return this.parseQuickJobPrompt(userId, prompt);
  }

  // =====================================================
  // DUPLICATE JOB
  // =====================================================

  async duplicateJob(userId: string, jobId: string) {
    const employer = await this.getEmployer(userId);

    const sourceJob = await this.prisma.job.findFirst({
      where: { id: jobId, employerId: employer.id },
      include: { jobSkills: true, branches: true, shifts: true },
    });

    if (!sourceJob) {
      throw new NotFoundException(
        'Không tìm thấy tin tuyển dụng gốc để nhân bản',
      );
    }

    return this.prisma.$transaction(async (tx) => {
      const cloned = await tx.job.create({
        data: {
          employerId: employer.id,
          categoryId: sourceJob.categoryId,
          title: `${sourceJob.title} (Bản sao)`,
          description: sourceJob.description,
          requirements: sourceJob.requirements,
          salary: sourceJob.salary,
          salaryType: sourceJob.salaryType,
          location: sourceJob.location,
          latitude: sourceJob.latitude,
          longitude: sourceJob.longitude,
          shiftType: sourceJob.shiftType,
          startTime: sourceJob.startTime,
          endTime: sourceJob.endTime,
          workDays: sourceJob.workDays,
          cvRequired: sourceJob.cvRequired,
          workType: sourceJob.workType,
          flexibleSchedule: sourceJob.flexibleSchedule,
          payoutFrequency: sourceJob.payoutFrequency,
          contactPerson: sourceJob.contactPerson,
          contactPhone: sourceJob.contactPhone,
          experienceLevel: sourceJob.experienceLevel,
          benefits: sourceJob.benefits,
          headcount: sourceJob.headcount ?? 1,
          acceptedCount: 0,
          hireMode: sourceJob.hireMode,
          shiftSelectionMode: sourceJob.shiftSelectionMode,
          minShiftsPerWeek: sourceJob.minShiftsPerWeek,
          autoCloseWhenFull: sourceJob.autoCloseWhenFull,
          maxRadiusKm: sourceJob.maxRadiusKm,
          minReliabilityScore: sourceJob.minReliabilityScore,
          requireReconfirm: sourceJob.requireReconfirm,
          status: 'DRAFT',
        },
      });

      if (sourceJob.branches.length > 0) {
        await tx.jobBranch.createMany({
          data: sourceJob.branches.map((b) => ({
            jobId: cloned.id,
            branchName: b.branchName,
            address: b.address,
            latitude: b.latitude,
            longitude: b.longitude,
            headcount: b.headcount,
            acceptedCount: 0,
          })),
        });
      }

      if (sourceJob.shifts.length > 0) {
        await tx.jobShift.createMany({
          data: sourceJob.shifts.map((s) => ({
            jobId: cloned.id,
            label: s.label,
            dayOfWeek: s.dayOfWeek,
            shiftDate: s.shiftDate,
            startMinute: s.startMinute,
            endMinute: s.endMinute,
            headcount: s.headcount,
            acceptedCount: 0,
          })),
        });
      }

      if (sourceJob.jobSkills.length > 0) {
        await tx.jobSkill.createMany({
          data: sourceJob.jobSkills.map((js) => ({
            jobId: cloned.id,
            skillId: js.skillId,
          })),
        });
      }

      return tx.job.findUnique({
        where: { id: cloned.id },
        include: {
          category: true,
          branches: true,
          shifts: true,
          jobSkills: { include: { skill: true } },
        },
      });
    });
  }
}