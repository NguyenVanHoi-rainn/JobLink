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
import { ACTIVE_JOB_SLOTS_ENTITLEMENT } from '../service-commerce/service-commerce.constants.js';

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
    const isVip =
      employer.employerType === 'COMPANY' &&
      employer.verificationStatus === 'VERIFIED';
    const individualVerified =
      employer.employerType === 'INDIVIDUAL' &&
      Boolean(employer.phoneVerifiedAt) &&
      Boolean(employer.identityVerifiedAt);

    return {
      isVip,
      verificationLabel: isVip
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

        ...(dto.logoUrl !== undefined && {
          logoUrl: this.normalizeNullableText(dto.logoUrl),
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

        // Nếu Employer đã VERIFIED nhưng thay đổi
        // thông tin pháp lý thì yêu cầu xác minh lại.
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

  // =====================================================
  // CREATE JOB
  // =====================================================

  async createJob(userId: string, dto: CreateJobDto) {
    const employer = await this.getEmployer(userId);

    // =====================================================
    // CATEGORY
    // =====================================================

    await this.validateCategory(dto.categoryId);

    // =====================================================
    // SKILLS
    // =====================================================

    const skillIds = dto.skillIds ?? [];

    await this.validateSkills(skillIds);

    // =====================================================
    // LOCATION
    // =====================================================

    if ((dto.latitude === undefined) !== (dto.longitude === undefined)) {
      throw new BadRequestException(
        'Phải cung cấp đầy đủ latitude và longitude',
      );
    }

    // =====================================================
    // SCHEDULE
    // =====================================================

    this.validateJobSchedule(dto.startTime, dto.endTime, dto.workDays);

    // =====================================================
    // DEADLINE
    // =====================================================

    if (dto.deadline && new Date(dto.deadline) <= new Date()) {
      throw new BadRequestException(
        'Hạn ứng tuyển phải lớn hơn thời điểm hiện tại',
      );
    }

    // =====================================================
    // URGENT
    // =====================================================

    const urgent = dto.urgent ?? false;

    if (urgent && !dto.urgentUntil) {
      throw new BadRequestException(
        'Tin tuyển gấp phải có thời gian kết thúc tuyển gấp',
      );
    }

    if (dto.urgentUntil && new Date(dto.urgentUntil) <= new Date()) {
      throw new BadRequestException(
        'Thời gian tuyển gấp phải lớn hơn thời điểm hiện tại',
      );
    }

    // =====================================================
    // CREATE
    // =====================================================

    return this.prisma.$transaction(async (tx) => {
      const job = await tx.job.create({
        data: {
          employerId: employer.id,

          categoryId: dto.categoryId,

          title: dto.title.trim(),

          description: dto.description.trim(),

          requirements: this.normalizeNullableText(dto.requirements ?? ''),

          // ===========================================
          // SALARY
          // ===========================================

          salary: dto.salary,

          salaryType: dto.salaryType,

          // ===========================================
          // LOCATION
          // ===========================================

          location: dto.location.trim(),

          latitude: dto.latitude ?? null,

          longitude: dto.longitude ?? null,

          // ===========================================
          // SCHEDULE
          // ===========================================

          shiftType: dto.shiftType,

          startTime: this.timeStringToDate(dto.startTime),

          endTime: this.timeStringToDate(dto.endTime),

          workDays: dto.workDays,

          // ===========================================
          // URGENT
          // ===========================================

          urgent,

          urgentUntil:
            urgent && dto.urgentUntil ? new Date(dto.urgentUntil) : null,

          // ===========================================
          // CV
          // ===========================================

          cvRequired: dto.cvRequired ?? false,

          // ===========================================
          // DEADLINE
          // ===========================================

          deadline: dto.deadline ? new Date(dto.deadline) : null,

          workType: dto.workType ?? null,
          flexibleSchedule: dto.flexibleSchedule ?? false,
          payoutFrequency: dto.payoutFrequency ?? null,
          contactPerson: dto.contactPerson ?? null,
          contactPhone: dto.contactPhone ?? null,
          experienceLevel: dto.experienceLevel ?? null,
          benefits: dto.benefits ?? null,

          status: 'DRAFT',
        },
      });

      // =================================================
      // SKILLS
      // =================================================

      if (skillIds.length > 0) {
        await tx.jobSkill.createMany({
          data: skillIds.map((skillId) => ({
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

    // =====================================================
    // CATEGORY
    // =====================================================

    if (dto.categoryId !== undefined) {
      await this.validateCategory(dto.categoryId);
    }

    // =====================================================
    // SKILLS
    // =====================================================

    if (dto.skillIds !== undefined) {
      await this.validateSkills(dto.skillIds);
    }

    // =====================================================
    // LOCATION
    // =====================================================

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

    // =====================================================
    // SCHEDULE
    // Dùng dữ liệu mới nếu có,
    // nếu không thì lấy dữ liệu hiện tại.
    // =====================================================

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

    // =====================================================
    // DEADLINE
    // =====================================================

    if (
      dto.deadline !== undefined &&
      dto.deadline !== null &&
      new Date(dto.deadline) <= new Date()
    ) {
      throw new BadRequestException(
        'Hạn ứng tuyển phải lớn hơn thời điểm hiện tại',
      );
    }

    // =====================================================
    // URGENT
    // =====================================================

    const nextUrgent = dto.urgent ?? job.urgent;

    let nextUrgentUntil: Date | null = job.urgentUntil;

    if (dto.urgentUntil !== undefined) {
      nextUrgentUntil =
        dto.urgentUntil === null ? null : new Date(dto.urgentUntil);
    }

    if (!nextUrgent) {
      nextUrgentUntil = null;
    }

    if (nextUrgent && nextUrgentUntil === null) {
      throw new BadRequestException(
        'Tin tuyển gấp phải có thời gian kết thúc tuyển gấp',
      );
    }

    if (nextUrgentUntil && nextUrgentUntil <= new Date()) {
      throw new BadRequestException(
        'Thời gian tuyển gấp phải lớn hơn thời điểm hiện tại',
      );
    }

    // =====================================================
    // UPDATE
    // =====================================================

    return this.prisma.$transaction(async (tx) => {
      await tx.job.update({
        where: {
          id: jobId,
        },

        data: {
          // =============================================
          // BASIC
          // =============================================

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

          // =============================================
          // SALARY
          // =============================================

          ...(dto.salary !== undefined && {
            salary: dto.salary,
          }),

          ...(dto.salaryType !== undefined && {
            salaryType: dto.salaryType,
          }),

          // =============================================
          // LOCATION
          // =============================================

          ...(dto.location !== undefined && {
            location: dto.location.trim(),
          }),

          ...(dto.latitude !== undefined && {
            latitude: dto.latitude,
          }),

          ...(dto.longitude !== undefined && {
            longitude: dto.longitude,
          }),

          // =============================================
          // SCHEDULE
          // =============================================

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

          // =============================================
          // URGENT
          // =============================================

          ...(dto.urgent !== undefined && {
            urgent: dto.urgent,
          }),

          ...((dto.urgent !== undefined || dto.urgentUntil !== undefined) && {
            urgentUntil: nextUrgentUntil,
          }),

          // =============================================
          // CV
          // =============================================

          ...(dto.cvRequired !== undefined && {
            cvRequired: dto.cvRequired,
          }),

          // =============================================
          // DEADLINE
          // =============================================

          ...(dto.deadline !== undefined && {
            deadline: dto.deadline === null ? null : new Date(dto.deadline),
          }),

          ...(dto.workType !== undefined && { workType: dto.workType }),
          ...(dto.flexibleSchedule !== undefined && { flexibleSchedule: dto.flexibleSchedule }),
          ...(dto.payoutFrequency !== undefined && { payoutFrequency: dto.payoutFrequency }),
          ...(dto.contactPerson !== undefined && { contactPerson: dto.contactPerson }),
          ...(dto.contactPhone !== undefined && { contactPhone: dto.contactPhone }),
          ...(dto.experienceLevel !== undefined && { experienceLevel: dto.experienceLevel }),
          ...(dto.benefits !== undefined && { benefits: dto.benefits }),
        },
      });

      // =================================================
      // REPLACE SKILLS
      // =================================================

      if (dto.skillIds !== undefined) {
        await tx.jobSkill.deleteMany({
          where: {
            jobId,
          },
        });

        if (dto.skillIds.length > 0) {
          await tx.jobSkill.createMany({
            data: dto.skillIds.map((skillId) => ({
              jobId,
              skillId,
            })),
          });
        }
      }

      // =================================================
      // RESULT
      // =================================================

      return tx.job.findUnique({
        where: {
          id: jobId,
        },

        include: {
          category: true,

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

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,

        employerId: employer.id,
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    if (job.status !== 'PUBLISHED') {
      throw new BadRequestException('Chỉ tin đang PUBLISHED mới có thể đóng');
    }

    return this.prisma.job.update({
      where: {
        id: jobId,
      },

      data: {
        status: 'CLOSED',
      },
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

    return this.prisma.$transaction(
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

        const activeJobCount = await tx.job.count({
          where: {
            employerId: employer.id,
            status: 'PUBLISHED',
          },
        });

        const now = new Date();
        const paidJobSlots = await tx.employerEntitlement.aggregate({
          where: {
            employerProfileId: employer.id,
            key: ACTIVE_JOB_SLOTS_ENTITLEMENT,
            status: 'ACTIVE',
            startsAt: { lte: now },
            OR: [{ expiresAt: null }, { expiresAt: { gt: now } }],
          },
          _sum: { grantedQuantity: true },
        });
        const activeJobLimit =
          baseActiveJobLimit + (paidJobSlots._sum.grantedQuantity ?? 0);

        if (activeJobCount >= activeJobLimit) {
          throw new BadRequestException({
            code: 'EMPLOYER_ACTIVE_JOB_LIMIT',
            message:
              'Bạn đã đạt giới hạn tin đang hiển thị. Hãy hoàn tất xác minh hoặc sử dụng gói dịch vụ phù hợp.',
            activeJobLimit,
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
  }

  // =====================================================
  // ACTIVE CATEGORIES
  // =====================================================

  async getActiveCategories() {
    return this.prisma.category.findMany({
      where: {
        status: true,
      },

      orderBy: {
        name: 'asc',
      },
    });
  }

  // =====================================================
  // ACTIVE SKILLS
  // =====================================================

  async getActiveSkills() {
    return this.prisma.skill.findMany({
      where: {
        status: true,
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
    // =====================================================
    // WORKER PROFILE
    //
    // WorkerProfile KHÔNG bắt buộc để xem / tìm Job.
    // Nếu có profile thì dùng vị trí đã lưu làm fallback
    // cho filter khoảng cách.
    // =====================================================

    const worker = userId
      ? await this.prisma.workerProfile.findUnique({
          where: {
            userId,
          },
        })
      : null;

    // =====================================================
    // VALIDATION - SALARY
    // =====================================================

    if (
      dto.minSalary !== undefined &&
      dto.maxSalary !== undefined &&
      dto.minSalary > dto.maxSalary
    ) {
      throw new BadRequestException(
        'Mức lương tối thiểu không được lớn hơn mức lương tối đa',
      );
    }

    // =====================================================
    // VALIDATION - LOCATION
    //
    // Nếu client tự truyền tọa độ thì phải có đủ cả 2.
    // =====================================================

    if ((dto.latitude === undefined) !== (dto.longitude === undefined)) {
      throw new BadRequestException(
        'Phải cung cấp đầy đủ latitude và longitude',
      );
    }

    // =====================================================
    // LOCATION ORIGIN
    //
    // Thứ tự ưu tiên:
    // 1. Tọa độ Flutter truyền lên
    // 2. Tọa độ lưu trong WorkerProfile
    // 3. undefined nếu chưa có vị trí
    // =====================================================

    const workerLatitude =
      worker?.latitude != null ? Number(worker.latitude) : undefined;

    const workerLongitude =
      worker?.longitude != null ? Number(worker.longitude) : undefined;

    const latitude = dto.latitude ?? workerLatitude;

    const longitude = dto.longitude ?? workerLongitude;

    // Chỉ khi Worker thực sự lọc theo khoảng cách
    // mới bắt buộc phải có vị trí.
    if (
      dto.maxDistanceKm !== undefined &&
      (latitude === undefined || longitude === undefined)
    ) {
      throw new BadRequestException('Cần có vị trí để lọc theo khoảng cách');
    }

    // =====================================================
    // BASE CONDITIONS
    // =====================================================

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

    // =====================================================
    // KEYWORD
    //
    // Tìm trong:
    // - tên Job
    // - mô tả
    // - địa điểm
    // - tên lĩnh vực
    // =====================================================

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

    // =====================================================
    // LOCATION TEXT
    // =====================================================

    const locationText = dto.location?.trim();

    if (locationText && locationText.length > 0) {
      andConditions.push({
        location: {
          contains: locationText,
          mode: 'insensitive',
        },
      });
    }

    // =====================================================
    // SALARY TYPE
    //
    // HOURLY
    // DAILY
    // SHIFT
    // MONTHLY
    // FIXED
    // =====================================================

    if (dto.salaryType !== undefined) {
      andConditions.push({
        salaryType: dto.salaryType,
      });
    }

    // =====================================================
    // SHIFT TYPE
    //
    // MORNING
    // AFTERNOON
    // EVENING
    // NIGHT
    // FLEXIBLE
    // =====================================================

    if (dto.shiftType !== undefined) {
      andConditions.push({
        shiftType: dto.shiftType,
      });
    }

    // =====================================================
    // WORK DAYS
    //
    // Chỉ cần Job chứa ÍT NHẤT 1 ngày Worker chọn.
    //
    // Ví dụ Worker chọn:
    // SATURDAY, SUNDAY
    //
    // Job làm:
    // FRIDAY, SATURDAY
    //
    // => vẫn match vì có SATURDAY.
    // =====================================================

    if (dto.workDays !== undefined && dto.workDays.length > 0) {
      andConditions.push({
        workDays: {
          hasSome: dto.workDays,
        },
      });
    }

    // =====================================================
    // SKILLS
    //
    // Job có ít nhất một skill nằm trong danh sách lọc.
    // =====================================================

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

    // =====================================================
    // QUERY DATABASE
    //
    // Chỉ lấy:
    // - PUBLISHED
    // - chưa hết deadline
    // =====================================================

    const jobs = await this.prisma.job.findMany({
      where: {
        status: 'PUBLISHED',

        // ===============================================
        // CATEGORY
        // ===============================================

        ...(dto.categoryId
          ? {
              categoryId: dto.categoryId,
            }
          : {}),

        ...(dto.employerType
          ? {
              employer: {
                employerType: dto.employerType,
              },
            }
          : {}),

        // ===============================================
        // CV
        // ===============================================

        ...(dto.cvRequired !== undefined
          ? {
              cvRequired: dto.cvRequired,
            }
          : {}),

        // ===============================================
        // SALARY RANGE
        // ===============================================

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
        // ===============================================
        // CATEGORY
        // ===============================================

        category: true,

        // ===============================================
        // EMPLOYER
        // ===============================================

        employer: {
          select: {
            id: true,

            companyName: true,

            logoUrl: true,

            address: true,

            employerType: true,

            phoneVerifiedAt: true,

            identityVerifiedAt: true,

            taxVerifiedAt: true,

            verificationStatus: true,
          },
        },

        // ===============================================
        // SKILLS
        // ===============================================

        jobSkills: {
          include: {
            skill: true,
          },
        },

        // ===============================================
        // APPLICATION COUNT
        // ===============================================

        _count: {
          select: {
            applications: true,
          },
        },
      },

      // Mặc định newest trước.
      orderBy: {
        createdAt: 'desc',
      },
    });

    // =====================================================
    // CALCULATE EXTRA VALUES
    // =====================================================

    const now = new Date();

    let result = jobs.map((job) => {
      // ===============================================
      // DISTANCE
      // ===============================================

      let distanceKm: number | null = null;

      if (
        latitude !== undefined &&
        longitude !== undefined &&
        job.latitude !== null &&
        job.longitude !== null
      ) {
        distanceKm = this.calculateDistanceKm(
          latitude,
          longitude,
          Number(job.latitude),
          Number(job.longitude),
        );

        distanceKm = Math.round(distanceKm * 10) / 10;
      }

      // ===============================================
      // EFFECTIVE URGENT
      //
      // urgent=true nhưng urgentUntil đã qua
      // thì Worker không còn thấy là tuyển gấp.
      // ===============================================

      const isUrgent =
        job.urgent && (job.urgentUntil === null || job.urgentUntil > now);

      return {
        ...job,

        employer: {
          ...job.employer,
          ...this.getPublicEmployerTrustInfo(job.employer),
        },

        distanceKm,

        isUrgent,
      };
    });

    // =====================================================
    // DISTANCE FILTER
    // =====================================================

    if (dto.maxDistanceKm !== undefined) {
      result = result.filter(
        (job) =>
          job.distanceKm !== null && job.distanceKm <= dto.maxDistanceKm!,
      );
    }

    // =====================================================
    // URGENT FILTER
    // =====================================================

    if (dto.urgent !== undefined) {
      result = result.filter((job) => job.isUrgent === dto.urgent);
    }

    // =====================================================
    // SORT
    // =====================================================

    result.sort((a, b) => {
      const priorityDifference =
        Number(this.getPublicEmployerTrustInfo(b.employer).isVip) -
        Number(this.getPublicEmployerTrustInfo(a.employer).isVip);
      if (priorityDifference !== 0) return priorityDifference;
      return b.createdAt.getTime() - a.createdAt.getTime();
    });

    switch (dto.sort) {
      // ===================================================
      // SALARY LOW -> HIGH
      // ===================================================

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

      // ===================================================
      // SALARY HIGH -> LOW
      // ===================================================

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

      // ===================================================
      // DISTANCE
      // ===================================================

      case JobSortDto.DISTANCE:
        result.sort((a, b) => {
          if (a.distanceKm === null && b.distanceKm === null) {
            return 0;
          }

          if (a.distanceKm === null) {
            return 1;
          }

          if (b.distanceKm === null) {
            return -1;
          }

          return a.distanceKm - b.distanceKm;
        });

        break;

      // ===================================================
      // NEWEST
      // ===================================================

      case JobSortDto.NEWEST:
      default:
        // Prisma đã orderBy createdAt DESC.
        break;
    }

    // =====================================================
    // PAGINATION
    // =====================================================

    const page = dto.page ?? 1;

    const limit = dto.limit ?? 20;

    const total = result.length;

    const totalPages = total === 0 ? 0 : Math.ceil(total / limit);

    const start = (page - 1) * limit;

    const items = result.slice(start, start + limit);

    // =====================================================
    // RESPONSE
    // =====================================================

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

        status: 'PUBLISHED',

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

        employer: {
          select: {
            id: true,

            companyName: true,

            description: true,

            logoUrl: true,

            address: true,

            employerType: true,

            phoneVerifiedAt: true,

            identityVerifiedAt: true,

            taxVerifiedAt: true,

            verificationStatus: true,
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
      employer: {
        ...job.employer,
        ...this.getPublicEmployerTrustInfo(job.employer),
      },
    };
  }
}
