import {
  BadRequestException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { UpdateEmployerProfileDto } from './dto/update-employer-profile.dto.js';
import { SubmitVerificationDto } from './dto/submit-verification.dto.js';
import { LookupTaxCodeDto } from './dto/lookup-tax-code.dto.js';
import { TaxRegistryAdapter } from './tax-registry.adapter.js';
import { IdentityVerificationAdapter } from './identity-verification.adapter.js';
import { VerifyPhoneOtpDto } from './dto/verify-phone-otp.dto.js';
import { SearchAvailableWorkersDto } from './dto/search-available-workers.dto.js';
import { InviteWorkerDto } from './dto/invite-worker.dto.js';
import { ListEmployersDto } from './dto/list-employers.dto.js';
import { CreateEmployerReviewDto } from './dto/create-employer-review.dto.js';
import { unlink } from 'fs/promises';
import { join } from 'path';

@Injectable()
export class EmployersService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly taxRegistryAdapter: TaxRegistryAdapter,
    private readonly identityVerificationAdapter: IdentityVerificationAdapter,
    @Optional()
    private readonly notificationsService?: NotificationsService,
  ) {}

  private async safeNotify(data: {
    userId: string;
    title: string;
    content: string;
    type: string;
    referenceType?: string;
    referenceId?: string;
  }) {
    if (!this.notificationsService) {
      return;
    }
    try {
      await this.notificationsService.create(data);
    } catch (error) {
      console.error('Employer notification failed:', error);
    }
  }

  private calculateDistanceKm(
    lat1: number,
    lon1: number,
    lat2: number,
    lon2: number,
  ): number {
    const earthRadiusKm = 6371;
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);

    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRad(lat1)) *
        Math.cos(toRad(lat2)) *
        Math.sin(dLon / 2) ** 2;

    const km = earthRadiusKm * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return Math.round(km * 10) / 10;
  }

  private buildRatingSummary(
    reviews: Array<{ rating: number; tags: string[] }>,
  ) {
    const totalReviews = reviews.length;
    const distribution: Record<1 | 2 | 3 | 4 | 5, number> = {
      5: 0,
      4: 0,
      3: 0,
      2: 0,
      1: 0,
    };
    const tagCounts = new Map<string, number>();

    let sum = 0;
    for (const item of reviews) {
      sum += item.rating;
      const star = Math.min(5, Math.max(1, item.rating)) as 1 | 2 | 3 | 4 | 5;
      distribution[star] += 1;
      for (const tag of item.tags ?? []) {
        const clean = tag.trim();
        if (clean) {
          tagCounts.set(clean, (tagCounts.get(clean) ?? 0) + 1);
        }
      }
    }

    const averageRating =
      totalReviews > 0 ? Math.round((sum / totalReviews) * 10) / 10 : null;

    const topTags = [...tagCounts.entries()]
      .sort((a, b) => b[1] - a[1])
      .slice(0, 6)
      .map(([tag, count]) => ({ tag, count }));

    return {
      averageRating,
      totalReviews,
      distribution,
      topTags,
    };
  }

  // =====================================================
  // PUBLIC EMPLOYER DIRECTORY, DETAIL & REVIEWS
  // =====================================================

  async listEmployers(query: ListEmployersDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const search = query.q?.trim();
    const industry = query.industry?.trim();
    const verifiedOnly = query.verifiedOnly === 'true';
    const minRating = query.minRating;

    const employers = await this.prisma.employerProfile.findMany({
      where: {
        user: {
          status: 'ACTIVE',
        },
        ...(query.employerType && {
          employerType: query.employerType,
        }),
        ...(verifiedOnly && {
          verificationStatus: 'VERIFIED',
        }),
        ...(industry && {
          industry: {
            contains: industry,
            mode: 'insensitive',
          },
        }),
        ...(search && {
          OR: [
            { companyName: { contains: search, mode: 'insensitive' } },
            { description: { contains: search, mode: 'insensitive' } },
            { address: { contains: search, mode: 'insensitive' } },
            { industry: { contains: search, mode: 'insensitive' } },
          ],
        }),
      },
      include: {
        jobs: {
          where: { status: 'PUBLISHED' },
          select: {
            id: true,
            title: true,
            salary: true,
            salaryType: true,
            location: true,
          },
          orderBy: { createdAt: 'desc' },
          take: 3,
        },
        _count: {
          select: {
            jobs: {
              where: { status: 'PUBLISHED' },
            },
          },
        },
        reviews: {
          select: {
            rating: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });

    const mapped = employers.map((emp) => {
      const reviewCount = emp.reviews.length;
      const averageRating =
        reviewCount > 0
          ? Math.round(
              (emp.reviews.reduce((acc, r) => acc + r.rating, 0) /
                reviewCount) *
                10,
            ) / 10
          : null;

      return {
        id: emp.id,
        userId: emp.userId,
        employerType: emp.employerType,
        companyName: emp.companyName,
        description: emp.description,
        address: emp.address,
        logoUrl: emp.avatarUrl,
        avatarUrl: emp.avatarUrl,
        industry: emp.industry,
        companySize: emp.companySize,
        website: emp.website,
        verificationStatus: emp.verificationStatus,
        responseRate: Number(emp.responseRate ?? 100),
        avgResponseMinutes: emp.avgResponseMinutes,
        activeJobsCount: emp._count.jobs,
        featuredJobs: emp.jobs.map((job) => ({
          ...job,
          salary: job.salary === null ? null : Number(job.salary),
        })),
        averageRating,
        reviewCount,
        createdAt: emp.createdAt,
      };
    });

    const filtered =
      minRating !== undefined
        ? mapped.filter(
            (emp) =>
              emp.averageRating !== null && emp.averageRating >= minRating,
          )
        : mapped;

    const sortBy = query.sort ?? 'rating';
    filtered.sort((a, b) => {
      if (sortBy === 'jobs') {
        if (b.activeJobsCount !== a.activeJobsCount) {
          return b.activeJobsCount - a.activeJobsCount;
        }
        return (b.averageRating ?? 0) - (a.averageRating ?? 0);
      }
      if (sortBy === 'newest') {
        return b.createdAt.getTime() - a.createdAt.getTime();
      }
      // sortBy === 'rating'
      const ratingA = a.averageRating ?? -1;
      const ratingB = b.averageRating ?? -1;
      if (ratingB !== ratingA) {
        return ratingB - ratingA;
      }
      if (b.reviewCount !== a.reviewCount) {
        return b.reviewCount - a.reviewCount;
      }
      return b.activeJobsCount - a.activeJobsCount;
    });

    const total = filtered.length;
    const skip = (page - 1) * limit;
    const items = filtered.slice(skip, skip + limit);

    return {
      items,
      pagination: {
        page,
        limit,
        total,
        totalPages: Math.ceil(total / limit),
      },
    };
  }

  async getPublicEmployerDetail(employerId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { id: employerId },
      include: {
        user: {
          select: {
            id: true,
            status: true,
            createdAt: true,
          },
        },
        jobs: {
          where: { status: 'PUBLISHED' },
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
          orderBy: { createdAt: 'desc' },
        },
        reviews: {
          include: {
            worker: {
              select: {
                id: true,
                fullName: true,
                avatarUrl: true,
              },
            },
          },
          orderBy: {
            updatedAt: 'desc',
          },
        },
      },
    });

    if (!employer || employer.user.status !== 'ACTIVE') {
      throw new NotFoundException('Không tìm thấy nhà tuyển dụng');
    }

    const ratingSummary = this.buildRatingSummary(employer.reviews);

    return {
      id: employer.id,
      userId: employer.userId,
      employerType: employer.employerType,
      companyName: employer.companyName,
      contactName: employer.contactName,
      description: employer.description,
      address: employer.address,
      logoUrl: employer.avatarUrl,
      avatarUrl: employer.avatarUrl,
      industry: employer.industry,
      companySize: employer.companySize,
      website: employer.website,
      verificationStatus: employer.verificationStatus,
      phoneVerified: Boolean(employer.phoneVerifiedAt),
      identityVerified: Boolean(employer.identityVerifiedAt),
      taxVerified: Boolean(employer.taxVerifiedAt),
      responseRate: Number(employer.responseRate ?? 100),
      avgResponseMinutes: employer.avgResponseMinutes,
      joinedAt: employer.user.createdAt,
      activeJobsCount: employer.jobs.length,
      jobs: employer.jobs.map((job) => ({
        ...job,
        salary: job.salary === null ? null : Number(job.salary),
        latitude: job.latitude === null ? null : Number(job.latitude),
        longitude: job.longitude === null ? null : Number(job.longitude),
      })),
      ratingSummary,
      reviews: employer.reviews.map((r) => ({
        id: r.id,
        rating: r.rating,
        comment: r.comment,
        tags: r.tags,
        createdAt: r.createdAt,
        updatedAt: r.updatedAt,
        reviewer: {
          workerId: r.worker.id,
          fullName: r.worker.fullName || 'Ứng viên JobLink',
          avatarUrl: r.worker.avatarUrl,
        },
      })),
    };
  }

  private async checkWorkerEmployerInteraction(
    workerId: string,
    workerUserId: string,
    employerId: string,
    employerUserId: string,
  ) {
    const application = await this.prisma.application.findFirst({
      where: {
        workerId,
        job: {
          employerId,
        },
      },
      select: { id: true },
    });

    if (application) {
      return true;
    }

    const sharedConversation = await this.prisma.conversation.findFirst({
      where: {
        AND: [
          { members: { some: { userId: workerUserId } } },
          { members: { some: { userId: employerUserId } } },
        ],
      },
      select: { id: true },
    });

    return Boolean(sharedConversation);
  }

  async getMyReviewEligibility(workerUserId: string, employerId: string) {
    const [worker, employer] = await Promise.all([
      this.prisma.workerProfile.findUnique({
        where: { userId: workerUserId },
      }),
      this.prisma.employerProfile.findUnique({
        where: { id: employerId },
      }),
    ]);

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ ứng viên');
    }

    if (!employer) {
      throw new NotFoundException('Không tìm thấy nhà tuyển dụng');
    }

    const [hasInteracted, myReview] = await Promise.all([
      this.checkWorkerEmployerInteraction(
        worker.id,
        workerUserId,
        employer.id,
        employer.userId,
      ),
      this.prisma.employerReview.findUnique({
        where: {
          employerId_workerId: {
            employerId: employer.id,
            workerId: worker.id,
          },
        },
      }),
    ]);

    return {
      canReview: hasInteracted,
      reason: hasInteracted
        ? null
        : 'Bạn cần ứng tuyển hoặc trao đổi với nhà tuyển dụng này trước khi gửi đánh giá',
      myReview,
    };
  }

  async submitEmployerReview(
    workerUserId: string,
    employerId: string,
    dto: CreateEmployerReviewDto,
  ) {
    const [worker, employer] = await Promise.all([
      this.prisma.workerProfile.findUnique({
        where: { userId: workerUserId },
      }),
      this.prisma.employerProfile.findUnique({
        where: { id: employerId },
      }),
    ]);

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ ứng viên');
    }

    if (!employer) {
      throw new NotFoundException('Không tìm thấy nhà tuyển dụng');
    }

    const hasInteracted = await this.checkWorkerEmployerInteraction(
      worker.id,
      workerUserId,
      employer.id,
      employer.userId,
    );

    if (!hasInteracted) {
      throw new ForbiddenException(
        'Bạn cần ứng tuyển hoặc trao đổi với nhà tuyển dụng này trước khi gửi đánh giá',
      );
    }

    const cleanTags = (dto.tags ?? [])
      .map((t) => t.trim())
      .filter((t) => t.length > 0);

    const review = await this.prisma.employerReview.upsert({
      where: {
        employerId_workerId: {
          employerId: employer.id,
          workerId: worker.id,
        },
      },
      update: {
        rating: dto.rating,
        comment: dto.comment?.trim() || null,
        tags: cleanTags,
      },
      create: {
        employerId: employer.id,
        workerId: worker.id,
        rating: dto.rating,
        comment: dto.comment?.trim() || null,
        tags: cleanTags,
      },
    });

    const allReviews = await this.prisma.employerReview.findMany({
      where: { employerId: employer.id },
      select: { rating: true, tags: true },
    });

    await this.safeNotify({
      userId: employer.userId,
      title: `Bạn nhận được đánh giá ${dto.rating}★ mới`,
      content: `${worker.fullName || 'Một ứng viên'} vừa đánh giá trang tuyển dụng ${employer.companyName}.`,
      type: 'EMPLOYER_REVIEW_RECEIVED',
      referenceType: 'EMPLOYER_PROFILE',
      referenceId: employer.id,
    });

    return {
      review,
      ratingSummary: this.buildRatingSummary(allReviews),
    };
  }

  // =====================================================
  // EMPLOYER SELF PROFILE
  // =====================================================

  async getMyProfile(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
      include: {
        user: {
          select: {
            id: true,
            email: true,
            role: true,
            status: true,
            createdAt: true,
          },
        },
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  // =====================================================
  // FIND AVAILABLE WORKERS & 1-TAP INVITATION
  // =====================================================

  async findAvailableWorkers(
    userId: string,
    query: SearchAvailableWorkersDto,
  ) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    const now = new Date();
    let referenceJob: {
      id: string;
      latitude: any;
      longitude: any;
      categoryId: string;
      jobSkills: Array<{ skillId: string }>;
    } | null = null;

    if (query.jobId) {
      const job = await this.prisma.job.findFirst({
        where: {
          id: query.jobId,
          employerId: employer.id,
        },
        select: {
          id: true,
          latitude: true,
          longitude: true,
          categoryId: true,
          jobSkills: {
            select: { skillId: true },
          },
        },
      });

      if (!job) {
        throw new NotFoundException('Không tìm thấy tin tuyển dụng');
      }

      referenceJob = job;
    }

    const onlyAvailableNow = query.onlyAvailableNow === 'true';

    const workers = await this.prisma.workerProfile.findMany({
      where: {
        user: {
          status: 'ACTIVE',
        },
        ...(onlyAvailableNow && {
          isAvailableNow: true,
          OR: [{ availableUntil: null }, { availableUntil: { gt: now } }],
        }),
        ...(query.skillId && {
          workerSkills: {
            some: { skillId: query.skillId },
          },
        }),
        ...(query.categoryId && {
          workerCategories: {
            some: { categoryId: query.categoryId },
          },
        }),
      },
      include: {
        user: {
          select: {
            id: true,
            email: true,
          },
        },
        workerSkills: {
          include: {
            skill: true,
          },
        },
        workerCategories: {
          include: {
            category: true,
          },
        },
        ...(referenceJob && {
          applications: {
            where: { jobId: referenceJob.id },
            select: { id: true, status: true },
          },
          receivedInvitations: {
            where: { jobId: referenceJob.id },
            select: { id: true, status: true, expiresAt: true },
          },
        }),
      },
      take: 100,
    });

    const jobLat =
      referenceJob?.latitude !== null && referenceJob?.latitude !== undefined
        ? Number(referenceJob.latitude)
        : null;
    const jobLon =
      referenceJob?.longitude !== null &&
      referenceJob?.longitude !== undefined
        ? Number(referenceJob.longitude)
        : null;
    const requiredSkillIds = new Set(
      referenceJob?.jobSkills.map((js) => js.skillId) ?? [],
    );

    const formatted = workers
      .map((w) => {
        const isExpired =
          Boolean(w.isAvailableNow) &&
          w.availableUntil !== null &&
          w.availableUntil.getTime() <= now.getTime();
        const effectiveAvailableNow = Boolean(w.isAvailableNow) && !isExpired;

        const wLat = w.latitude !== null ? Number(w.latitude) : null;
        const wLon = w.longitude !== null ? Number(w.longitude) : null;

        const distanceKm =
          jobLat !== null &&
          jobLon !== null &&
          wLat !== null &&
          wLon !== null
            ? this.calculateDistanceKm(jobLat, jobLon, wLat, wLon)
            : null;

        const matchedSkillsCount =
          requiredSkillIds.size > 0
            ? w.workerSkills.filter((ws) => requiredSkillIds.has(ws.skillId))
                .length
            : 0;

        const existingApp = (w as any).applications?.[0] ?? null;
        const existingInv = (w as any).receivedInvitations?.[0] ?? null;
        const effectiveInvitationStatus =
          existingInv &&
          existingInv.status === 'PENDING' &&
          new Date(existingInv.expiresAt).getTime() <= now.getTime()
            ? 'EXPIRED'
            : (existingInv?.status ?? null);

        return {
          workerId: w.id,
          userId: w.userId,
          fullName: w.fullName || 'Ứng viên JobLink',
          avatarUrl: w.avatarUrl ?? null,
          bio: w.bio ?? null,
          searchArea: w.searchArea ?? null,
          distanceKm,
          isAvailableNow: effectiveAvailableNow,
          availableUntil: effectiveAvailableNow ? w.availableUntil : null,
          reliabilityScore: Number(w.reliabilityScore ?? 100),
          completedAppointments: w.completedAppointments ?? 0,
          isPhoneVerified: Boolean(w.isPhoneVerified),
          matchedSkillsCount,
          skills: w.workerSkills.map((ws) => ({
            id: ws.skill.id,
            name: ws.skill.name,
          })),
          categories: w.workerCategories.map((wc) => ({
            id: wc.category.id,
            name: wc.category.name,
          })),
          applicationStatus: existingApp?.status ?? null,
          invitationStatus: effectiveInvitationStatus,
        };
      })
      .filter((item) => {
        if (
          query.maxDistanceKm !== undefined &&
          item.distanceKm !== null &&
          item.distanceKm > query.maxDistanceKm
        ) {
          return false;
        }
        return true;
      });

    formatted.sort((a, b) => {
      if (a.isAvailableNow !== b.isAvailableNow) {
        return a.isAvailableNow ? -1 : 1;
      }
      if (a.matchedSkillsCount !== b.matchedSkillsCount) {
        return b.matchedSkillsCount - a.matchedSkillsCount;
      }
      if (a.distanceKm !== null && b.distanceKm !== null) {
        return a.distanceKm - b.distanceKm;
      }
      if (a.distanceKm !== null) return -1;
      if (b.distanceKm !== null) return 1;
      return b.reliabilityScore - a.reliabilityScore;
    });

    return formatted;
  }

  async inviteWorkerToJob(
    userId: string,
    jobId: string,
    dto: InviteWorkerDto,
  ) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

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
      throw new BadRequestException(
        'Chỉ có thể gửi lời mời cho tin tuyển dụng đang PUBLISHED',
      );
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: { id: dto.workerId },
      include: {
        user: { select: { status: true } },
      },
    });

    if (!worker || worker.user.status !== 'ACTIVE') {
      throw new NotFoundException('Không tìm thấy ứng viên hợp lệ');
    }

    const existingApplication = await this.prisma.application.findUnique({
      where: {
        jobId_workerId: {
          jobId: job.id,
          workerId: worker.id,
        },
      },
    });

    if (
      existingApplication &&
      existingApplication.status !== 'WITHDRAWN' &&
      existingApplication.status !== 'REJECTED'
    ) {
      throw new BadRequestException(
        'Ứng viên này đã ứng tuyển công việc này rồi',
      );
    }

    const now = new Date();
    const existingInvitation = await this.prisma.jobInvitation.findUnique({
      where: {
        jobId_workerId: {
          jobId: job.id,
          workerId: worker.id,
        },
      },
    });

    if (
      existingInvitation &&
      existingInvitation.status === 'PENDING' &&
      existingInvitation.expiresAt.getTime() > now.getTime()
    ) {
      throw new BadRequestException(
        'Bạn đã gửi lời mời cho ứng viên này và đang chờ phản hồi',
      );
    }

    const hours = dto.expiresInHours ?? 24;
    const expiresAt = new Date(now.getTime() + hours * 60 * 60 * 1000);
    const customMessage =
      dto.message?.trim() ||
      `${employer.companyName} mời bạn nhận việc "${job.title}" tại ${job.location}.`;

    const invitation = await this.prisma.jobInvitation.upsert({
      where: {
        jobId_workerId: {
          jobId: job.id,
          workerId: worker.id,
        },
      },
      update: {
        message: customMessage,
        status: 'PENDING',
        expiresAt,
        respondedAt: null,
      },
      create: {
        jobId: job.id,
        employerId: employer.id,
        workerId: worker.id,
        message: customMessage,
        status: 'PENDING',
        expiresAt,
      },
    });

    await this.safeNotify({
      userId: worker.userId,
      title: `Lời mời nhận việc từ ${employer.companyName} ⚡`,
      content: customMessage,
      type: 'JOB_INVITATION_RECEIVED',
      referenceType: 'JOB_INVITATION',
      referenceId: invitation.id,
    });

    return invitation;
  }

  async getJobInvitations(userId: string, jobId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        employerId: employer.id,
      },
      select: { id: true },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    const now = new Date();
    await this.prisma.jobInvitation.updateMany({
      where: {
        jobId: job.id,
        status: 'PENDING',
        expiresAt: { lte: now },
      },
      data: {
        status: 'EXPIRED',
      },
    });

    return this.prisma.jobInvitation.findMany({
      where: {
        jobId: job.id,
      },
      include: {
        worker: {
          select: {
            id: true,
            userId: true,
            fullName: true,
            avatarUrl: true,
            reliabilityScore: true,
            completedAppointments: true,
            isAvailableNow: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });
  }

  // =====================================================
  // UPDATE PROFILE & VERIFICATION (EXISTING)
  // =====================================================

  async updateMyProfile(userId: string, dto: UpdateEmployerProfileDto) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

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

    if (
      employer.verificationStatus === 'PENDING' &&
      (dto.companyName !== undefined ||
        dto.contactName !== undefined ||
        dto.phone !== undefined ||
        dto.address !== undefined ||
        dto.taxCode !== undefined)
    ) {
      throw new BadRequestException(
        'Hồ sơ đang chờ Admin xác minh. Không thể chỉnh sửa thông tin xác minh.',
      );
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
        ? (newContactName ?? newCompanyName)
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
        ...(dto.employerType !== undefined && {
          employerType: dto.employerType,
        }),
        ...(!employer.employerType &&
          dto.employerType === 'INDIVIDUAL' &&
          employer.verificationStatus === 'PENDING' && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),
        ...((dto.companyName !== undefined ||
          (employerType === 'INDIVIDUAL' && dto.contactName !== undefined)) && {
          companyName: displayName,
        }),
        ...(dto.contactName !== undefined && {
          contactName: newContactName,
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
          avatarUrl: this.normalizeNullableText(dto.logoUrl),
        }),
        ...(dto.taxCode !== undefined && {
          taxCode: newTaxCode,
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

    return this.getMyProfile(userId);
  }

  async updateAvatar(userId: string, avatarUrl: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (employer.avatarUrl?.startsWith('uploads/avatars/')) {
      try {
        await unlink(join(process.cwd(), employer.avatarUrl));
      } catch {
        // Bỏ qua nếu file không tồn tại
      }
    }

    return this.prisma.employerProfile.update({
      where: {
        id: employer.id,
      },
      data: {
        avatarUrl,
      },
    });
  }

  private normalizeNullableText(value: string | null | undefined) {
    const normalized = value?.trim();
    return normalized ? normalized : null;
  }

  async getVerification(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
      select: {
        id: true,
        companyName: true,
        taxCode: true,
        employerType: true,
        phone: true,
        phoneVerifiedAt: true,
        phoneOtpRequestedAt: true,
        identityVerificationSessionId: true,
        identityVerifiedAt: true,
        taxVerifiedAt: true,
        businessLicense: true,
        verificationStatus: true,
        rejectionReason: true,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  async lookupTaxCode(userId: string, dto: LookupTaxCodeDto) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (employer.employerType !== 'COMPANY') {
      throw new BadRequestException(
        'Tra cứu MST chỉ áp dụng cho tài khoản doanh nghiệp',
      );
    }

    const taxCode = dto.taxCode.trim();
    const registryRecord = await this.taxRegistryAdapter.lookup(taxCode);
    const taxIdentityChanged =
      employer.taxCode !== taxCode ||
      (registryRecord.active &&
        employer.companyName !== registryRecord.companyName);

    const updated = await this.prisma.employerProfile.update({
      where: { id: employer.id },
      data: {
        taxCode,
        ...(registryRecord.active
          ? {
              companyName: registryRecord.companyName,
              ...(registryRecord.registeredAddress
                ? { address: registryRecord.registeredAddress }
                : {}),
              taxVerifiedAt: new Date(),
            }
          : {
              taxVerifiedAt: null,
            }),
        ...(taxIdentityChanged &&
          employer.verificationStatus === 'VERIFIED' && {
            verificationStatus: 'UNVERIFIED',
            rejectionReason: null,
          }),
      },
      select: {
        companyName: true,
        address: true,
        taxCode: true,
        taxVerifiedAt: true,
        verificationStatus: true,
      },
    });

    return {
      ...updated,
      active: registryRecord.active,
      message: registryRecord.active
        ? 'Mã số thuế đang hoạt động và đã được đối chiếu.'
        : 'Mã số thuế được tìm thấy nhưng doanh nghiệp không ở trạng thái hoạt động.',
    };
  }

  async requestPhoneOtp(userId: string) {
    const employer = await this.getIndividualEmployer(userId);
    if (!employer.phone?.trim()) {
      throw new BadRequestException(
        'Vui lòng cập nhật số điện thoại trước khi xác minh',
      );
    }

    const now = new Date();
    const cooldownUntil = new Date(now.getTime() - 60_000);
    const claim = await this.prisma.employerProfile.updateMany({
      where: {
        id: employer.id,
        phone: employer.phone,
        OR: [
          { phoneOtpRequestedAt: null },
          { phoneOtpRequestedAt: { lte: cooldownUntil } },
        ],
      },
      data: {
        phoneOtpRequestedAt: now,
        phoneOtpRequestedFor: employer.phone,
      },
    });

    if (claim.count !== 1) {
      throw new HttpException(
        'Vui lòng đợi ít nhất 60 giây trước khi yêu cầu mã OTP tiếp theo.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    try {
      await this.identityVerificationAdapter.requestPhoneOtp(employer.phone);
    } catch (error) {
      await this.prisma.employerProfile.updateMany({
        where: {
          id: employer.id,
          phoneOtpRequestedAt: now,
        },
        data: {
          phoneOtpRequestedAt: null,
          phoneOtpRequestedFor: null,
        },
      });
      throw error;
    }

    return {
      message: 'Đã yêu cầu gửi mã OTP.',
      expiresInSeconds: 300,
      retryAfterSeconds: 60,
    };
  }

  async verifyPhoneOtp(userId: string, dto: VerifyPhoneOtpDto) {
    const employer = await this.getIndividualEmployer(userId);
    const requestedAt = employer.phoneOtpRequestedAt;

    if (
      !employer.phone ||
      employer.phoneOtpRequestedFor !== employer.phone ||
      !requestedAt ||
      Date.now() - requestedAt.getTime() > 5 * 60_000
    ) {
      throw new BadRequestException(
        'Mã OTP đã hết hạn hoặc chưa được yêu cầu cho số điện thoại này.',
      );
    }

    const verified = await this.identityVerificationAdapter.verifyPhoneOtp(
      employer.phone,
      dto.code,
    );

    if (!verified) {
      throw new BadRequestException('Mã OTP không đúng hoặc đã hết hạn.');
    }

    await this.prisma.employerProfile.update({
      where: { id: employer.id },
      data: {
        phoneVerifiedAt: new Date(),
        phoneOtpRequestedAt: null,
        phoneOtpRequestedFor: null,
      },
    });

    return { phoneVerified: true };
  }

  async startIdentityVerification(userId: string) {
    const employer = await this.getIndividualEmployer(userId);
    if (!employer.phone || !employer.phoneVerifiedAt) {
      throw new BadRequestException(
        'Hãy xác minh số điện thoại trước khi xác minh danh tính.',
      );
    }

    const session = await this.identityVerificationAdapter.startIdentitySession(
      userId,
      employer.phone,
    );
    await this.prisma.employerProfile.update({
      where: { id: employer.id },
      data: {
        identityVerificationSessionId: session.sessionId,
        identityVerifiedAt: null,
      },
    });

    return {
      redirectUrl: session.redirectUrl,
      message: 'Hoàn tất eKYC tại trang đối tác, sau đó kiểm tra trạng thái.',
    };
  }

  async refreshIdentityVerification(userId: string) {
    const employer = await this.getIndividualEmployer(userId);
    if (!employer.identityVerificationSessionId || !employer.phoneVerifiedAt) {
      throw new BadRequestException('Chưa có phiên eKYC hợp lệ để kiểm tra.');
    }

    const status =
      await this.identityVerificationAdapter.getIdentitySessionStatus(
        employer.identityVerificationSessionId,
      );
    if (status === 'VERIFIED') {
      await this.prisma.employerProfile.update({
        where: { id: employer.id },
        data: { identityVerifiedAt: new Date() },
      });
    } else if (status === 'REJECTED') {
      await this.prisma.employerProfile.update({
        where: { id: employer.id },
        data: { identityVerifiedAt: null },
      });
    }

    return {
      status,
      verified: status === 'VERIFIED',
      message:
        status === 'VERIFIED'
          ? 'Danh tính đã được xác minh.'
          : status === 'REJECTED'
            ? 'Xác minh chưa thành công. Bạn có thể bắt đầu phiên eKYC mới.'
            : 'Phiên eKYC vẫn đang được xử lý.',
    };
  }

  private async getIndividualEmployer(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }
    if (employer.employerType !== 'INDIVIDUAL') {
      throw new BadRequestException(
        'Xác minh cá nhân chỉ áp dụng cho tài khoản Cá nhân / Hộ gia đình',
      );
    }

    return employer;
  }

  async submitVerification(
    userId: string,
    dto: SubmitVerificationDto,
    businessLicense: string,
  ) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (employer.employerType !== 'COMPANY') {
      throw new BadRequestException(
        'Xác minh giấy phép kinh doanh chỉ áp dụng cho tài khoản doanh nghiệp',
      );
    }

    if (employer.verificationStatus === 'PENDING') {
      throw new BadRequestException('Yêu cầu xác minh đang chờ Admin xử lý');
    }

    if (employer.verificationStatus === 'VERIFIED') {
      throw new BadRequestException('Employer đã được xác minh');
    }

    if (!employer.companyName || !employer.address) {
      throw new BadRequestException(
        'Vui lòng hoàn thiện tên doanh nghiệp và địa chỉ trước khi gửi xác minh',
      );
    }

    return this.prisma.employerProfile.update({
      where: {
        id: employer.id,
      },
      data: {
        taxCode: dto.taxCode,
        businessLicense,
        verificationStatus: 'PENDING',
        rejectionReason: null,
      },
      select: {
        id: true,
        companyName: true,
        taxCode: true,
        businessLicense: true,
        verificationStatus: true,
        rejectionReason: true,
      },
    });
  }

  async getVerificationFile(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId,
      },
      select: {
        businessLicense: true,
      },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    if (!employer.businessLicense) {
      throw new NotFoundException('Employer chưa có giấy phép kinh doanh');
    }

    return employer.businessLicense;
  }
}