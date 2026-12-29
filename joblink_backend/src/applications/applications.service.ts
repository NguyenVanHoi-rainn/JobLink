import {
  BadRequestException,
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

import { ApplyJobDto } from './dto/apply-job.dto.js';
import { UpdateApplicationStatusDto } from './dto/update-application-status.dto.js';
import { CandidateMatchingService } from '../ai/candidate-matching.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { RecordAttendanceDto } from './dto/record-attendance.dto.js';

export interface JobApplicationsFilterDto {
  status?: string;
  branchId?: string;
  minShiftMatch?: number;
  maxDistanceKm?: number;
  keyword?: string;
  sortBy?: string;
}

export interface BulkUpdateApplicationsDto {
  applicationIds: string[];
  action: 'ACCEPTED' | 'SHORTLISTED' | 'WAITLIST' | 'REJECTED';
  assignedBranchId?: string;
}

const VALID_APPLICATION_STATUSES = new Set([
  'APPLIED',
  'REVIEWING',
  'SHORTLISTED',
  'ACCEPTED',
  'WAITLIST',
  'REJECTED',
  'WITHDRAWN',
  'AUTO_RELEASED',
  'NO_SHOW',
  'COMPLETED',
]);

type ActiveApplicationStatus =
  | 'APPLIED'
  | 'REVIEWING'
  | 'SHORTLISTED'
  | 'WAITLIST';

const TERMINAL_APPLICATION_STATUSES = new Set([
  'WITHDRAWN',
  'REJECTED',
  'AUTO_RELEASED',
  'NO_SHOW',
  'COMPLETED',
]);

const ACCEPTABLE_QUICK_FROM_STATUSES: ActiveApplicationStatus[] = [
  'APPLIED',
  'REVIEWING',
  'SHORTLISTED',
  'WAITLIST',
];

const ACCEPTABLE_REVIEW_FROM_STATUSES: ActiveApplicationStatus[] = [
  'REVIEWING',
  'SHORTLISTED',
  'WAITLIST',
];

const ACTIVE_STATUS_SET = new Set<string>(ACCEPTABLE_QUICK_FROM_STATUSES);

@Injectable()
export class ApplicationsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly candidateMatchingService: CandidateMatchingService,
    private readonly notificationsService: NotificationsService,
  ) {}

  private async getWorker(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, role: true },
    });

    if (!user || user.role !== 'WORKER') {
      throw new NotFoundException('Không tìm thấy tài khoản Worker');
    }

    return this.prisma.workerProfile.upsert({
      where: { userId },
      update: {},
      create: { userId },
    });
  }

  private async validateCv(workerId: string, cvId?: string) {
    if (!cvId) {
      return null;
    }

    const cv = await this.prisma.cV.findFirst({
      where: {
        id: cvId,
        workerId,
      },
    });

    if (!cv) {
      throw new NotFoundException(
        'CV không tồn tại hoặc không thuộc Worker hiện tại',
      );
    }

    return cv;
  }

  private async getEmployer(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Employer');
    }

    return employer;
  }

  private async safeNotify(data: {
    userId: string;
    title: string;
    content: string;
    type: string;
    referenceType?: string;
    referenceId?: string;
  }) {
    try {
      await this.notificationsService.create(data);
    } catch (error) {
      console.error('Notification failed:', error);
    }
  }

  private calculateDistanceKm(
    lat1: number,
    lon1: number,
    lat2: number,
    lon2: number,
  ): number {
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const earthRadiusKm = 6371;
    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);
    const a =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(toRad(lat1)) *
        Math.cos(toRad(lat2)) *
        Math.sin(dLon / 2) *
        Math.sin(dLon / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return Math.round(earthRadiusKm * c * 100) / 100;
  }

  private async acceptApplicationsAtomic(
    tx: any,
    jobId: string,
    items: Array<{
      id: string;
      allowedFrom: readonly ActiveApplicationStatus[];
      assignedBranchId?: string | null;
    }>,
    options: {
      markReconfirmedNow?: boolean;
      overrideAssignedBranchId?: string;
    } = {},
  ) {
    if (items.length === 0) {
      throw new BadRequestException(
        'Không có đơn ứng tuyển hợp lệ để chấp nhận',
      );
    }

    const job = await tx.job.findUnique({
      where: { id: jobId },
      select: {
        id: true,
        status: true,
        headcount: true,
        acceptedCount: true,
        autoCloseWhenFull: true,
        requireReconfirm: true,
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    if (job.status !== 'PUBLISHED') {
      throw new BadRequestException(
        job.status === 'FULL'
          ? 'Công việc đã tuyển đủ số lượng'
          : 'Tin tuyển dụng hiện không còn mở để chấp nhận ứng viên',
      );
    }

    const remaining = Math.max(0, job.headcount - job.acceptedCount);
    if (items.length > remaining) {
      throw new BadRequestException(
        remaining === 0
          ? 'Công việc đã tuyển đủ số lượng'
          : `Số lượng chấp nhận vượt quá chỉ tiêu tuyển dụng còn lại (${remaining} vị trí)`,
      );
    }

    // Chiếm slot nguyên tử; transaction chạy đồng thời sẽ chờ row lock rồi đánh giá lại WHERE
    const claimedJob = await tx.job.updateMany({
      where: {
        id: jobId,
        status: 'PUBLISHED',
        acceptedCount: { lte: job.headcount - items.length },
      },
      data: {
        acceptedCount: { increment: items.length },
      },
    });

    if (claimedJob.count === 0) {
      throw new BadRequestException(
        'Công việc vừa tuyển đủ số lượng hoặc đã ngừng mở, vui lòng tải lại trang',
      );
    }

    // Đọc lại bản ghi đang giữ row lock để chặn trường hợp updateJob hạ headcount đồng thời
    const lockedJob = await tx.job.findUnique({
      where: { id: jobId },
      select: {
        status: true,
        headcount: true,
        acceptedCount: true,
        autoCloseWhenFull: true,
        requireReconfirm: true,
      },
    });

    if (!lockedJob || lockedJob.acceptedCount > lockedJob.headcount) {
      throw new BadRequestException(
        'Chỉ tiêu tuyển dụng vừa thay đổi và không còn đủ chỗ trống',
      );
    }

    const now = new Date();
    const offerExpiresAt =
      !options.markReconfirmedNow && lockedJob.requireReconfirm
        ? new Date(now.getTime() + 2 * 60 * 60 * 1000)
        : null;

    const branchIncrements = new Map<string, number>();

    for (const item of items) {
      const finalBranchId =
        options.overrideAssignedBranchId ?? item.assignedBranchId ?? undefined;

      const updatedApp = await tx.application.updateMany({
        where: {
          id: item.id,
          jobId,
          status: { in: [...item.allowedFrom] },
        },
        data: {
          status: 'ACCEPTED',
          waitlistRank: null,
          offerExpiresAt,
          reconfirmedAt: options.markReconfirmedNow ? now : null,
          ...(options.overrideAssignedBranchId
            ? { assignedBranchId: options.overrideAssignedBranchId }
            : {}),
        },
      });

      if (updatedApp.count === 0) {
        // Throw để rollback luôn bước cộng acceptedCount ở trên
        throw new BadRequestException(
          'Trạng thái đơn ứng tuyển đã thay đổi, vui lòng tải lại trang',
        );
      }

      if (finalBranchId) {
        branchIncrements.set(
          finalBranchId,
          (branchIncrements.get(finalBranchId) ?? 0) + 1,
        );
      }
    }

    for (const [branchId, count] of branchIncrements.entries()) {
      await tx.jobBranch.updateMany({
        where: { id: branchId, jobId },
        data: { acceptedCount: { increment: count } },
      });
    }

    if (
      lockedJob.autoCloseWhenFull &&
      lockedJob.acceptedCount >= lockedJob.headcount &&
      lockedJob.status === 'PUBLISHED'
    ) {
      await tx.job.update({
        where: { id: jobId },
        data: { status: 'FULL' },
      });
    }
  }

  // =====================================================
  // WORKER
  // =====================================================

  async applyJob(userId: string, jobId: string, dto: ApplyJobDto) {
    const worker = await this.getWorker(userId);

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        status: 'PUBLISHED',
      },
      include: {
        employer: true,
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng đang mở');
    }

    if (job.deadline && job.deadline <= new Date()) {
      throw new BadRequestException('Tin tuyển dụng đã hết hạn ứng tuyển');
    }

    if (job.cvRequired && !dto.cvId) {
      throw new BadRequestException('Tin tuyển dụng này yêu cầu CV');
    }

    await this.validateCv(worker.id, dto.cvId);

    const existing = await this.prisma.application.findFirst({
      where: {
        jobId,
        workerId: worker.id,
      },
    });

    if (existing && existing.status !== 'WITHDRAWN') {
      throw new BadRequestException('Bạn đã ứng tuyển công việc này');
    }

    const createdApplication = await this.prisma.$transaction(async (tx) => {
      let application;

      if (existing && existing.status === 'WITHDRAWN') {
        application = await tx.application.update({
          where: { id: existing.id },
          data: {
            cvId: dto.cvId ?? null,
            note: dto.note ?? null,
            status: 'APPLIED',
            appliedAt: new Date(),
          },
        });
      } else {
        application = await tx.application.create({
          data: {
            jobId,
            workerId: worker.id,
            cvId: dto.cvId ?? null,
            note: dto.note ?? null,
            status: 'APPLIED',
          },
        });
      }

      let applicantGroup = await tx.conversation.findFirst({
        where: {
          jobId,
          type: 'APPLICANT_GROUP',
        },
      });

      if (!applicantGroup) {
        applicantGroup = await tx.conversation.create({
          data: {
            jobId,
            createdBy: job.employer.userId,
            type: 'APPLICANT_GROUP',
            name: `Ứng viên - ${job.title}`,
          },
        });

        await tx.conversationMember.create({
          data: {
            conversationId: applicantGroup.id,
            userId: job.employer.userId,
            memberRole: 'OWNER',
          },
        });
      }

      await tx.conversationMember.createMany({
        data: [
          {
            conversationId: applicantGroup.id,
            userId,
            memberRole: 'MEMBER',
          },
        ],
        skipDuplicates: true,
      });

      return tx.application.findUnique({
        where: { id: application.id },
        include: {
          cv: true,
          job: {
            include: {
              category: true,
              employer: {
                select: {
                  id: true,
                  companyName: true,
                  avatarUrl: true,
                  address: true,
                },
              },
            },
          },
        },
      });
    });

    if (!createdApplication) {
      throw new InternalServerErrorException('Không thể tạo đơn ứng tuyển');
    }

    try {
      await this.candidateMatchingService.calculateForApplication(
        createdApplication.id,
      );
    } catch (error) {
      console.error('Candidate Matching failed:', error);
    }

    const employer = await this.prisma.employerProfile.findUnique({
      where: { id: job.employerId },
      select: { userId: true },
    });

    if (employer) {
      await this.safeNotify({
        userId: employer.userId,
        title: 'Có ứng viên mới',
        content: `Có Worker vừa ứng tuyển vào "${job.title}".`,
        type: 'APPLICATION_CREATED',
        referenceType: 'APPLICATION',
        referenceId: createdApplication.id,
      });
    }

    return createdApplication;
  }

  async quickApplyJob(userId: string, jobId: string, note?: string) {
    const worker = await this.getWorker(userId);

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        status: 'PUBLISHED',
      },
      select: {
        id: true,
        cvRequired: true,
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng đang mở');
    }

    const latestCv = await this.prisma.cV.findFirst({
      where: { workerId: worker.id },
      orderBy: { uploadedAt: 'desc' },
    });

    if (job.cvRequired && !latestCv) {
      throw new BadRequestException(
        'Tin tuyển dụng này yêu cầu CV. Vui lòng tải lên ít nhất 1 CV trước khi ứng tuyển nhanh.',
      );
    }

    const cleanNote =
      note?.trim() ||
      'Ứng tuyển nhanh qua JobLink — Sẵn sàng trao đổi và đi làm ngay.';

    return this.applyJob(userId, jobId, {
      cvId: latestCv?.id,
      note: cleanNote,
    });
  }

  async getMyApplications(userId: string) {
    const worker = await this.getWorker(userId);

    return this.prisma.application.findMany({
      where: { workerId: worker.id },
      include: {
        cv: true,
        assignedBranch: true,
        job: {
          include: {
            category: true,
            employer: {
              select: {
                id: true,
                companyName: true,
                avatarUrl: true,
                address: true,
              },
            },
          },
        },
      },
      orderBy: { appliedAt: 'desc' },
    });
  }

  async getMyApplicationById(userId: string, applicationId: string) {
    const worker = await this.getWorker(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        workerId: worker.id,
      },
      include: {
        cv: true,
        assignedBranch: true,
        workAppointment: true,
        job: {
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
                verificationStatus: true,
              },
            },
            jobSkills: {
              include: { skill: true },
            },
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    return application;
  }

  async withdrawApplication(userId: string, applicationId: string) {
    const worker = await this.getWorker(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        workerId: worker.id,
      },
      include: { job: true },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (!ACTIVE_STATUS_SET.has(application.status)) {
      throw new BadRequestException(
        'Chỉ có thể rút đơn khi chưa chốt nhận việc chính thức',
      );
    }

    const updated = await this.prisma.$transaction(async (tx) => {
      const withdrawResult = await tx.application.updateMany({
        where: {
          id: applicationId,
          workerId: worker.id,
          status: { in: ACCEPTABLE_QUICK_FROM_STATUSES },
        },
        data: {
          status: 'WITHDRAWN',
          waitlistRank: null,
          offerExpiresAt: null,
        },
      });

      if (withdrawResult.count === 0) {
        throw new BadRequestException(
          'Trạng thái đơn ứng tuyển đã thay đổi, không thể rút đơn',
        );
      }

      const applicantGroup = await tx.conversation.findFirst({
        where: {
          jobId: application.jobId,
          type: 'APPLICANT_GROUP',
        },
      });

      if (applicantGroup) {
        await tx.conversationMember.deleteMany({
          where: {
            conversationId: applicantGroup.id,
            userId,
          },
        });
      }

      return tx.application.findUnique({ where: { id: applicationId } });
    });

    const employer = await this.prisma.employerProfile.findUnique({
      where: { id: application.job.employerId },
      select: { userId: true },
    });

    if (employer) {
      await this.safeNotify({
        userId: employer.userId,
        title: 'Ứng viên đã rút hồ sơ',
        content: `Một Worker đã rút ứng tuyển khỏi "${application.job.title}".`,
        type: 'APPLICATION_WITHDRAWN',
        referenceType: 'APPLICATION',
        referenceId: application.id,
      });
    }

    return updated;
  }

  async reconfirmApplication(userId: string, applicationId: string) {
    const worker = await this.getWorker(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        workerId: worker.id,
      },
      include: {
        job: {
          include: {
            employer: { select: { userId: true } },
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (
      application.status !== 'ACCEPTED' &&
      application.status !== 'SHORTLISTED'
    ) {
      throw new BadRequestException(
        'Chỉ có thể xác nhận lại lịch làm việc khi đơn đã được chấp nhận',
      );
    }

    if (
      application.offerExpiresAt &&
      application.offerExpiresAt <= new Date() &&
      !application.reconfirmedAt
    ) {
      throw new BadRequestException('Thời hạn xác nhận lịch làm việc đã hết');
    }

    if (application.reconfirmedAt) {
      return application;
    }

    const updated = await this.prisma.application.update({
      where: { id: application.id },
      data: {
        reconfirmedAt: new Date(),
        offerExpiresAt: null,
      },
    });

    await this.safeNotify({
      userId: application.job.employer.userId,
      title: 'Ứng viên đã xác nhận đi làm',
      content: `${worker.fullName || 'Ứng viên'} đã xác nhận lại lịch làm việc cho "${application.job.title}".`,
      type: 'APPLICATION_RECONFIRMED',
      referenceType: 'APPLICATION',
      referenceId: application.id,
    });

    return updated;
  }

  async claimWaitlistOffer(userId: string, applicationId: string) {
    const worker = await this.getWorker(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        workerId: worker.id,
      },
      include: {
        job: {
          include: {
            employer: { select: { userId: true } },
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (application.status !== 'WAITLIST') {
      throw new BadRequestException(
        'Đơn ứng tuyển không nằm trong danh sách chờ (WAITLIST)',
      );
    }

    if (
      application.offerExpiresAt &&
      application.offerExpiresAt <= new Date()
    ) {
      throw new BadRequestException('Suất ưu tiên từ danh sách chờ đã hết hạn');
    }

    const updated = await this.prisma.$transaction(async (tx) => {
      await this.acceptApplicationsAtomic(
        tx,
        application.jobId,
        [
          {
            id: application.id,
            allowedFrom: ['WAITLIST'],
            assignedBranchId: application.assignedBranchId,
          },
        ],
        { markReconfirmedNow: true },
      );

      return tx.application.findUnique({ where: { id: application.id } });
    });

    await this.safeNotify({
      userId: application.job.employer.userId,
      title: 'Ứng viên danh sách chờ đã nhận suất',
      content: `${worker.fullName || 'Ứng viên'} đã xác nhận nhận suất làm việc cho "${application.job.title}".`,
      type: 'WAITLIST_CLAIMED',
      referenceType: 'APPLICATION',
      referenceId: application.id,
    });

    return updated;
  }

  async confirmArrivalCheckIn(
    userId: string,
    applicationId: string,
    lat: number,
    lng: number,
  ) {
    if (
      !Number.isFinite(lat) ||
      !Number.isFinite(lng) ||
      lat < -90 ||
      lat > 90 ||
      lng < -180 ||
      lng > 180
    ) {
      throw new BadRequestException('Tọa độ GPS không hợp lệ');
    }

    const worker = await this.getWorker(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        workerId: worker.id,
      },
      include: {
        assignedBranch: true,
        job: {
          include: {
            employer: { select: { userId: true } },
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (application.status !== 'ACCEPTED') {
      throw new BadRequestException(
        'Chỉ có thể check-in khi đơn đã được chấp nhận (ACCEPTED)',
      );
    }

    const targetLat =
      application.assignedBranch?.latitude ?? application.job.latitude;
    const targetLng =
      application.assignedBranch?.longitude ?? application.job.longitude;

    let distanceKm: number | null = null;
    if (targetLat !== null && targetLng !== null) {
      distanceKm = this.calculateDistanceKm(
        lat,
        lng,
        Number(targetLat),
        Number(targetLng),
      );
      if (distanceKm > 5) {
        throw new BadRequestException(
          `Bạn đang cách địa điểm làm việc ${distanceKm} km (vượt quá bán kính 5 km cho phép check-in)`,
        );
      }
    }

    const arrivedAt = application.arrivedAt ?? new Date();
    const updated = await this.prisma.application.update({
      where: { id: application.id },
      data: { arrivedAt },
    });

    await this.safeNotify({
      userId: application.job.employer.userId,
      title: 'Ứng viên đã có mặt tại điểm làm việc',
      content: `${worker.fullName || 'Ứng viên'} đã check-in cho công việc "${application.job.title}".`,
      type: 'WORKER_ARRIVED',
      referenceType: 'APPLICATION',
      referenceId: application.id,
    });

    return {
      application: updated,
      arrivedAt,
      distanceKm,
    };
  }

  // =====================================================
  // EMPLOYER
  // =====================================================

  async getEmployerJobs(userId: string) {
    const employer = await this.getEmployer(userId);

    return this.prisma.job.findMany({
      where: { employerId: employer.id },
      include: {
        category: true,
        branches: true,
        shifts: true,
      },
      orderBy: { createdAt: 'desc' },
    });
  }

  async getJobApplications(
    userId: string,
    jobId: string,
    filters?: JobApplicationsFilterDto,
  ) {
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

    const where: Record<string, unknown> = { jobId };

    if (
      filters?.status &&
      filters.status !== 'ALL' &&
      VALID_APPLICATION_STATUSES.has(filters.status)
    ) {
      where.status = filters.status;
    }

    if (filters?.branchId) {
      where.OR = [
        { assignedBranchId: filters.branchId },
        { selectedBranchIds: { has: filters.branchId } },
      ];
    }

    if (
      filters?.minShiftMatch !== undefined &&
      Number.isFinite(filters.minShiftMatch)
    ) {
      where.shiftMatchRate = { gte: filters.minShiftMatch };
    }

    if (
      filters?.maxDistanceKm !== undefined &&
      Number.isFinite(filters.maxDistanceKm)
    ) {
      where.distanceKm = { lte: filters.maxDistanceKm };
    }

    if (filters?.keyword && filters.keyword.trim()) {
      const kw = filters.keyword.trim();
      where.worker = {
        OR: [
          { fullName: { contains: kw, mode: 'insensitive' } },
          { phone: { contains: kw } },
          { user: { email: { contains: kw, mode: 'insensitive' } } },
        ],
      };
    }

    const applications = await this.prisma.application.findMany({
      where,
      include: {
        cv: true,
        candidateMatch: true,
        workAppointment: true,
        assignedBranch: true,
        worker: {
          include: {
            user: {
              select: {
                id: true,
                email: true,
                status: true,
              },
            },
            workerSkills: {
              include: { skill: true },
            },
            workerCategories: {
              include: { category: true },
            },
          },
        },
      },
      orderBy: { appliedAt: 'desc' },
    });

    return applications.sort((a, b) => {
      if (filters?.sortBy === 'SHIFT_MATCH') {
        return Number(b.shiftMatchRate) - Number(a.shiftMatchRate);
      }
      if (filters?.sortBy === 'DISTANCE') {
        const distA =
          a.distanceKm !== null ? Number(a.distanceKm) : Number.MAX_SAFE_INTEGER;
        const distB =
          b.distanceKm !== null ? Number(b.distanceKm) : Number.MAX_SAFE_INTEGER;
        return distA - distB;
      }
      if (filters?.sortBy === 'RELIABILITY') {
        return (
          Number(b.worker?.reliabilityScore ?? 0) -
          Number(a.worker?.reliabilityScore ?? 0)
        );
      }
      if (filters?.sortBy === 'APPLIED_AT') {
        return b.appliedAt.getTime() - a.appliedAt.getTime();
      }

      const availDiff =
        Number(Boolean(b.worker?.isAvailableNow)) -
        Number(Boolean(a.worker?.isAvailableNow));
      if (availDiff !== 0) return availDiff;

      const scoreA = a.candidateMatch
        ? Number(a.candidateMatch.matchingScore)
        : -1;
      const scoreB = b.candidateMatch
        ? Number(b.candidateMatch.matchingScore)
        : -1;
      if (scoreB !== scoreA) return scoreB - scoreA;

      return b.appliedAt.getTime() - a.appliedAt.getTime();
    });
  }

  async bulkUpdateApplications(
    userId: string,
    jobId: string,
    dto: BulkUpdateApplicationsDto,
  ) {
    const employer = await this.getEmployer(userId);

    const job = await this.prisma.job.findFirst({
      where: {
        id: jobId,
        employerId: employer.id,
      },
      include: { branches: true },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    if (job.status === 'DRAFT' || job.status === 'HIDDEN') {
      throw new BadRequestException(
        'Không thể xử lý hồ sơ cho tin nháp hoặc tin đang bị ẩn',
      );
    }

    if (
      dto.assignedBranchId &&
      !job.branches.some((b) => b.id === dto.assignedBranchId)
    ) {
      throw new BadRequestException(
        'Chi nhánh được phân công không thuộc tin tuyển dụng này',
      );
    }

    const applications = await this.prisma.application.findMany({
      where: {
        id: { in: dto.applicationIds },
        jobId,
      },
      include: {
        worker: { select: { userId: true } },
      },
    });

    // Chỉ thao tác trên đơn đang hoạt động (không ghi đè ACCEPTED / REJECTED / terminal)
    const eligible = applications.filter(
      (app) => ACTIVE_STATUS_SET.has(app.status) && app.status !== dto.action,
    );

    if (eligible.length === 0) {
      return {
        updatedCount: 0,
        action: dto.action,
        applicationIds: [],
      };
    }

    let updatedApps: typeof eligible = [];

    if (dto.action === 'ACCEPTED') {
      await this.prisma.$transaction(async (tx) => {
        await this.acceptApplicationsAtomic(
          tx,
          jobId,
          eligible.map((app) => ({
            id: app.id,
            allowedFrom: ACCEPTABLE_QUICK_FROM_STATUSES,
            assignedBranchId: app.assignedBranchId,
          })),
          { overrideAssignedBranchId: dto.assignedBranchId },
        );
      });
      updatedApps = eligible;
    } else {
      const allowedFrom = ACCEPTABLE_QUICK_FROM_STATUSES.filter(
        (status) => status !== dto.action,
      );

      updatedApps = await this.prisma.$transaction(async (tx) => {
        let nextRank = 1;
        if (dto.action === 'WAITLIST') {
          const maxRank = await tx.application.aggregate({
            _max: { waitlistRank: true },
            where: { jobId, status: 'WAITLIST' },
          });
          nextRank = (maxRank._max.waitlistRank ?? 0) + 1;
        }

        const changed: typeof eligible = [];
        for (const app of eligible) {
          const result = await tx.application.updateMany({
            where: {
              id: app.id,
              jobId,
              status: { in: allowedFrom },
            },
            data: {
              status: dto.action,
              ...(dto.assignedBranchId
                ? { assignedBranchId: dto.assignedBranchId }
                : {}),
              ...(dto.action === 'WAITLIST'
                ? {
                    waitlistRank: nextRank++,
                    offerExpiresAt: new Date(Date.now() + 2 * 60 * 60 * 1000),
                  }
                : {
                    waitlistRank: null,
                    offerExpiresAt: null,
                  }),
            },
          });

          if (result.count > 0) {
            changed.push(app);
          }
        }

        return changed;
      });
    }

    const actionNotifyMap: Record<
      BulkUpdateApplicationsDto['action'],
      { title: string; content: string }
    > = {
      ACCEPTED: {
        title: 'Bạn đã được nhận việc!',
        content: `Nhà tuyển dụng đã chấp nhận hồ sơ của bạn cho "${job.title}".`,
      },
      SHORTLISTED: {
        title: 'Hồ sơ vào danh sách tiềm năng',
        content: `Hồ sơ của bạn cho "${job.title}" đã được đưa vào danh sách ưu tiên.`,
      },
      WAITLIST: {
        title: 'Bạn đang ở danh sách chờ ưu tiên',
        content: `Bạn được xếp vào danh sách chờ cho "${job.title}". Hãy xác nhận nếu có suất trống.`,
      },
      REJECTED: {
        title: 'Kết quả ứng tuyển',
        content: `Ứng tuyển của bạn cho "${job.title}" chưa phù hợp lần này.`,
      },
    };

    const notify = actionNotifyMap[dto.action];
    for (const app of updatedApps) {
      await this.safeNotify({
        userId: app.worker.userId,
        title: notify.title,
        content: notify.content,
        type: `APPLICATION_${dto.action}`,
        referenceType: 'APPLICATION',
        referenceId: app.id,
      });
    }

    return {
      updatedCount: updatedApps.length,
      action: dto.action,
      applicationIds: updatedApps.map((a) => a.id),
    };
  }

  async getApplicationForEmployer(userId: string, applicationId: string) {
    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: {
        cv: true,
        candidateMatch: true,
        workAppointment: true,
        assignedBranch: true,
        job: {
          include: {
            category: true,
            branches: true,
            shifts: true,
            jobSkills: {
              include: { skill: true },
            },
          },
        },
        worker: {
          include: {
            user: {
              select: {
                id: true,
                email: true,
                status: true,
              },
            },
            workerSkills: {
              include: { skill: true },
            },
            workerCategories: {
              include: { category: true },
            },
            workExperiences: true,
            availabilities: true,
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    return application;
  }

  async getApplicationCv(userId: string, applicationId: string) {
    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: { cv: true },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (!application.cv) {
      throw new NotFoundException('Ứng viên không gửi CV');
    }

    if (!application.cv.fileUrl.startsWith('uploads/cvs/')) {
      throw new BadRequestException(
        'CV hiện tại không phải file được lưu trên hệ thống',
      );
    }

    return application.cv;
  }

  async updateApplicationStatus(
    userId: string,
    applicationId: string,
    dto: UpdateApplicationStatusDto,
  ) {
    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: { job: true },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (application.status === 'WITHDRAWN') {
      throw new BadRequestException('Ứng viên đã rút đơn');
    }

    if (
      TERMINAL_APPLICATION_STATUSES.has(application.status) ||
      application.status === 'ACCEPTED'
    ) {
      throw new BadRequestException('Đơn ứng tuyển đã có kết quả cuối cùng');
    }

    const targetStatus = dto.status as string;
    let updated: Awaited<ReturnType<typeof this.prisma.application.findUnique>>;

    if (targetStatus === 'ACCEPTED') {
      if (
        !ACCEPTABLE_REVIEW_FROM_STATUSES.includes(
          application.status as ActiveApplicationStatus,
        )
      ) {
        throw new BadRequestException(
          'Phải chuyển đơn sang REVIEWING, SHORTLISTED hoặc WAITLIST trước khi chấp nhận',
        );
      }

      updated = await this.prisma.$transaction(async (tx) => {
        await this.acceptApplicationsAtomic(tx, application.jobId, [
          {
            id: application.id,
            allowedFrom: ACCEPTABLE_REVIEW_FROM_STATUSES,
            assignedBranchId: application.assignedBranchId,
          },
        ]);
        return tx.application.findUnique({ where: { id: applicationId } });
      });
    } else if (targetStatus === 'REJECTED') {
      if (
        !ACCEPTABLE_REVIEW_FROM_STATUSES.includes(
          application.status as ActiveApplicationStatus,
        )
      ) {
        throw new BadRequestException(
          'Phải chuyển đơn sang REVIEWING, SHORTLISTED hoặc WAITLIST trước khi từ chối',
        );
      }

      updated = await this.prisma.$transaction(async (tx) => {
        const res = await tx.application.updateMany({
          where: {
            id: applicationId,
            status: { in: ACCEPTABLE_REVIEW_FROM_STATUSES },
          },
          data: {
            status: 'REJECTED',
            waitlistRank: null,
            offerExpiresAt: null,
          },
        });
        if (res.count === 0) {
          throw new BadRequestException(
            'Trạng thái đơn ứng tuyển đã thay đổi, vui lòng tải lại trang',
          );
        }
        return tx.application.findUnique({ where: { id: applicationId } });
      });
    } else if (targetStatus === 'REVIEWING') {
      if (application.status !== 'APPLIED') {
        throw new BadRequestException(
          'Chỉ đơn APPLIED mới chuyển sang REVIEWING',
        );
      }

      updated = await this.prisma.$transaction(async (tx) => {
        const res = await tx.application.updateMany({
          where: { id: applicationId, status: 'APPLIED' },
          data: { status: 'REVIEWING' },
        });
        if (res.count === 0) {
          throw new BadRequestException(
            'Trạng thái đơn ứng tuyển đã thay đổi, vui lòng tải lại trang',
          );
        }
        return tx.application.findUnique({ where: { id: applicationId } });
      });
    } else if (targetStatus === 'SHORTLISTED') {
      const allowed: ActiveApplicationStatus[] = [
        'APPLIED',
        'REVIEWING',
        'WAITLIST',
      ];
      if (!allowed.includes(application.status as ActiveApplicationStatus)) {
        throw new BadRequestException(
          'Không thể chuyển đơn hiện tại sang SHORTLISTED',
        );
      }

      updated = await this.prisma.$transaction(async (tx) => {
        const res = await tx.application.updateMany({
          where: { id: applicationId, status: { in: allowed } },
          data: {
            status: 'SHORTLISTED',
            waitlistRank: null,
            offerExpiresAt: null,
          },
        });
        if (res.count === 0) {
          throw new BadRequestException(
            'Trạng thái đơn ứng tuyển đã thay đổi, vui lòng tải lại trang',
          );
        }
        return tx.application.findUnique({ where: { id: applicationId } });
      });
    } else if (targetStatus === 'WAITLIST') {
      const allowed: ActiveApplicationStatus[] = [
        'APPLIED',
        'REVIEWING',
        'SHORTLISTED',
      ];
      if (!allowed.includes(application.status as ActiveApplicationStatus)) {
        throw new BadRequestException(
          'Không thể chuyển đơn hiện tại sang WAITLIST',
        );
      }

      updated = await this.prisma.$transaction(async (tx) => {
        const maxRank = await tx.application.aggregate({
          _max: { waitlistRank: true },
          where: { jobId: application.jobId, status: 'WAITLIST' },
        });
        const nextRank = (maxRank._max.waitlistRank ?? 0) + 1;

        const res = await tx.application.updateMany({
          where: { id: applicationId, status: { in: allowed } },
          data: {
            status: 'WAITLIST',
            waitlistRank: nextRank,
            offerExpiresAt: new Date(Date.now() + 2 * 60 * 60 * 1000),
          },
        });
        if (res.count === 0) {
          throw new BadRequestException(
            'Trạng thái đơn ứng tuyển đã thay đổi, vui lòng tải lại trang',
          );
        }
        return tx.application.findUnique({ where: { id: applicationId } });
      });
    } else {
      throw new BadRequestException('Trạng thái cập nhật không hợp lệ');
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: { id: application.workerId },
      select: { userId: true },
    });

    const statusMessages: Record<string, { title: string; content: string }> = {
      REVIEWING: {
        title: 'Hồ sơ đang được xem xét',
        content: `Nhà tuyển dụng đang xem xét hồ sơ của bạn cho "${application.job.title}".`,
      },
      SHORTLISTED: {
        title: 'Hồ sơ vào danh sách tiềm năng',
        content: `Hồ sơ của bạn cho "${application.job.title}" đã được đưa vào danh sách ưu tiên.`,
      },
      WAITLIST: {
        title: 'Bạn đang ở danh sách chờ ưu tiên',
        content: `Bạn được xếp vào danh sách chờ cho "${application.job.title}". Hãy xác nhận nếu có suất trống.`,
      },
      ACCEPTED: {
        title: 'Bạn đã được chấp nhận',
        content: `Bạn đã được chấp nhận cho công việc "${application.job.title}".`,
      },
      REJECTED: {
        title: 'Kết quả ứng tuyển',
        content: `Ứng tuyển của bạn cho "${application.job.title}" chưa được chấp nhận.`,
      },
    };

    const notification = statusMessages[targetStatus];

    if (worker && notification) {
      await this.safeNotify({
        userId: worker.userId,
        title: notification.title,
        content: notification.content,
        type: `APPLICATION_${targetStatus}`,
        referenceType: 'APPLICATION',
        referenceId: application.id,
      });
    }

    return updated;
  }

  async quickDecideApplication(
    userId: string,
    applicationId: string,
    decision: 'ACCEPTED' | 'REJECTED',
  ) {
    if (decision !== 'ACCEPTED' && decision !== 'REJECTED') {
      throw new BadRequestException(
        'Quyết định nhanh chỉ chấp nhận ACCEPTED hoặc REJECTED',
      );
    }

    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: { job: true },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (application.status === 'WITHDRAWN') {
      throw new BadRequestException('Ứng viên đã rút đơn');
    }

    if (
      TERMINAL_APPLICATION_STATUSES.has(application.status) ||
      application.status === 'ACCEPTED'
    ) {
      throw new BadRequestException('Đơn ứng tuyển đã có kết quả cuối cùng');
    }

    const updated = await this.prisma.$transaction(async (tx) => {
      if (decision === 'ACCEPTED') {
        await this.acceptApplicationsAtomic(tx, application.jobId, [
          {
            id: application.id,
            allowedFrom: ACCEPTABLE_QUICK_FROM_STATUSES,
            assignedBranchId: application.assignedBranchId,
          },
        ]);
      } else {
        const res = await tx.application.updateMany({
          where: {
            id: applicationId,
            status: { in: ACCEPTABLE_QUICK_FROM_STATUSES },
          },
          data: {
            status: 'REJECTED',
            waitlistRank: null,
            offerExpiresAt: null,
          },
        });

        if (res.count === 0) {
          throw new BadRequestException(
            'Trạng thái đơn ứng tuyển đã thay đổi, vui lòng tải lại trang',
          );
        }
      }

      return tx.application.findUnique({ where: { id: applicationId } });
    });

    const worker = await this.prisma.workerProfile.findUnique({
      where: { id: application.workerId },
      select: { userId: true },
    });

    if (worker) {
      await this.safeNotify({
        userId: worker.userId,
        title:
          decision === 'ACCEPTED'
            ? 'Bạn đã được nhận việc!'
            : 'Kết quả ứng tuyển',
        content:
          decision === 'ACCEPTED'
            ? `Chúc mừng! Nhà tuyển dụng đã chấp nhận hồ sơ của bạn cho "${application.job.title}".`
            : `Ứng tuyển của bạn cho "${application.job.title}" chưa phù hợp lần này.`,
        type: `APPLICATION_${decision}`,
        referenceType: 'APPLICATION',
        referenceId: application.id,
      });
    }

    return updated;
  }

  async markShiftOutcome(
    userId: string,
    applicationId: string,
    outcome: 'COMPLETED' | 'NO_SHOW',
  ) {
    if (outcome !== 'COMPLETED' && outcome !== 'NO_SHOW') {
      throw new BadRequestException(
        'Kết quả ca làm việc chỉ chấp nhận COMPLETED hoặc NO_SHOW',
      );
    }

    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: {
        job: true,
        worker: true,
        workAppointment: {
          include: { chatMessage: true },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (
      application.status === 'COMPLETED' ||
      application.status === 'NO_SHOW'
    ) {
      throw new BadRequestException(
        'Đơn ứng tuyển này đã được chốt kết quả ca làm việc trước đó',
      );
    }

    if (
      application.status === 'WITHDRAWN' ||
      application.status === 'REJECTED' ||
      application.status === 'AUTO_RELEASED'
    ) {
      throw new BadRequestException(
        'Không thể chốt kết quả ca làm việc cho đơn ở trạng thái hiện tại',
      );
    }

    const currentScore = Number(application.worker.reliabilityScore);
    const delta = outcome === 'COMPLETED' ? 5 : -15;
    const nextCompleted =
      application.worker.completedAppointments + (outcome === 'COMPLETED' ? 1 : 0);
    const nextNoShow =
      application.worker.noShowCount + (outcome === 'NO_SHOW' ? 1 : 0);
    const nextScore = Math.min(
      100,
      Math.max(0, Math.round((currentScore + delta) * 100) / 100),
    );

    const updatedApplication = await this.prisma.$transaction(async (tx) => {
      const updated = await tx.application.update({
        where: { id: application.id },
        data: { status: outcome },
      });

      await tx.workerProfile.update({
        where: { id: application.workerId },
        data: {
          completedAppointments: nextCompleted,
          noShowCount: nextNoShow,
          reliabilityScore: nextScore,
          ...(nextScore < 40
            ? {
                restrictedUntil: new Date(
                  Date.now() + 7 * 24 * 60 * 60 * 1000,
                ),
              }
            : {}),
        },
      });

      await tx.reliabilityLog.create({
        data: {
          workerId: application.workerId,
          jobId: application.jobId,
          applicationId: application.id,
          delta,
          reason: outcome,
          note:
            outcome === 'COMPLETED'
              ? `Hoàn thành ca làm việc "${application.job.title}"`
              : `Vắng mặt không lý do (No-show) tại "${application.job.title}"`,
        },
      });

      if (
        application.workAppointment &&
        (application.workAppointment.status === 'PENDING' ||
          application.workAppointment.status === 'CONFIRMED')
      ) {
        const updatedAppointment = await tx.workAppointment.update({
          where: { id: application.workAppointment.id },
          data: { status: outcome },
        });

        if (application.workAppointment.chatMessage) {
          await tx.message.update({
            where: { id: application.workAppointment.chatMessage.id },
            data: {
              metadata: {
                appointmentId: updatedAppointment.id,
                applicationId: application.id,
                jobTitle: application.job.title,
                appointmentDate: updatedAppointment.appointmentDate.toISOString(),
                location: updatedAppointment.location,
                instruction: updatedAppointment.instruction,
                status: updatedAppointment.status,
              },
            },
          });
        }
      }

      if (outcome === 'NO_SHOW' && application.status === 'ACCEPTED') {
        const nextJobAccepted = Math.max(0, application.job.acceptedCount - 1);
        await tx.job.update({
          where: { id: application.jobId },
          data: {
            acceptedCount: nextJobAccepted,
            ...(application.job.status === 'FULL'
              ? { status: 'PUBLISHED' }
              : {}),
          },
        });

        if (application.assignedBranchId) {
          const branch = await tx.jobBranch.findUnique({
            where: { id: application.assignedBranchId },
            select: { acceptedCount: true },
          });
          if (branch) {
            await tx.jobBranch.update({
              where: { id: application.assignedBranchId },
              data: {
                acceptedCount: Math.max(0, branch.acceptedCount - 1),
              },
            });
          }
        }
      }

      return updated;
    });

    await this.safeNotify({
      userId: application.worker.userId,
      title:
        outcome === 'COMPLETED'
          ? 'Hoàn thành ca làm việc (+5 điểm uy tín)'
          : 'Ghi nhận vắng mặt không lý do (-15 điểm uy tín)',
      content:
        outcome === 'COMPLETED'
          ? `Nhà tuyển dụng xác nhận bạn đã hoàn thành ca làm việc cho "${application.job.title}". Điểm uy tín hiện tại: ${nextScore}%.`
          : `Bạn bị ghi nhận vắng mặt (No-Show) tại "${application.job.title}". Điểm uy tín hiện tại: ${nextScore}%.`,
      type: `SHIFT_${outcome}`,
      referenceType: 'APPLICATION',
      referenceId: application.id,
    });

    return {
      application: updatedApplication,
      workerStats: {
        completedAppointments: nextCompleted,
        noShowCount: nextNoShow,
        reliabilityScore: nextScore,
      },
    };
  }

  async getCandidateMatch(userId: string, applicationId: string) {
    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: { candidateMatch: true },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (!application.candidateMatch) {
      throw new NotFoundException(
        'Chưa có kết quả AI Matching cho ứng viên này',
      );
    }

    let reasons: string[] = [];

    try {
      reasons = application.candidateMatch.reasons
        ? JSON.parse(application.candidateMatch.reasons)
        : [];
    } catch {
      reasons = application.candidateMatch.reasons
        ? [application.candidateMatch.reasons]
        : [];
    }

    return {
      ...application.candidateMatch,
      reasons,
    };
  }

  async recordAttendance(
    userId: string,
    applicationId: string,
    dto: RecordAttendanceDto,
  ) {
    const employer = await this.getEmployer(userId);

    const application = await this.prisma.application.findFirst({
      where: {
        id: applicationId,
        job: { employerId: employer.id },
      },
      include: {
        job: true,
        worker: true,
        workAppointment: {
          include: { chatMessage: true },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    const appointment = application.workAppointment;
    if (!appointment) {
      throw new BadRequestException('Ứng viên này chưa được gửi thẻ lịch hẹn');
    }

    if (
      appointment.status === 'COMPLETED' ||
      appointment.status === 'NO_SHOW'
    ) {
      throw new BadRequestException(
        'Lịch hẹn này đã được chốt kết quả điểm danh trước đó',
      );
    }

    if (dto.status !== 'CANCELLED' && appointment.status === 'CANCELLED') {
      throw new BadRequestException('Lịch hẹn này đã bị hủy');
    }

    const currentScore = Number(application.worker.reliabilityScore);
    let nextCompleted = application.worker.completedAppointments;
    let nextNoShow = application.worker.noShowCount;
    let nextScore = currentScore;

    if (dto.status === 'COMPLETED') {
      nextCompleted += 1;
      nextScore = Math.min(100, Math.round((currentScore + 5) * 100) / 100);
    } else if (dto.status === 'NO_SHOW') {
      nextNoShow += 1;
      nextScore = Math.max(0, Math.round((currentScore - 15) * 100) / 100);
    }

    const result = await this.prisma.$transaction(async (tx) => {
      const updatedAppointment = await tx.workAppointment.update({
        where: { id: appointment.id },
        data: { status: dto.status },
      });

      if (appointment.chatMessage) {
        await tx.message.update({
          where: { id: appointment.chatMessage.id },
          data: {
            metadata: {
              appointmentId: updatedAppointment.id,
              applicationId: application.id,
              jobTitle: application.job.title,
              appointmentDate: updatedAppointment.appointmentDate.toISOString(),
              location: updatedAppointment.location,
              instruction: updatedAppointment.instruction,
              status: updatedAppointment.status,
            },
          },
        });
      }

      if (dto.status === 'COMPLETED' || dto.status === 'NO_SHOW') {
        await tx.workerProfile.update({
          where: { id: application.workerId },
          data: {
            completedAppointments: nextCompleted,
            noShowCount: nextNoShow,
            reliabilityScore: nextScore,
          },
        });
      }

      if (
        dto.status === 'COMPLETED' &&
        (application.status === 'APPLIED' ||
          application.status === 'REVIEWING')
      ) {
        await tx.application.update({
          where: { id: application.id },
          data: { status: 'ACCEPTED' },
        });
      }

      return updatedAppointment;
    });

    const notifyMap: Record<string, { title: string; content: string }> = {
      COMPLETED: {
        title: 'Hoàn thành ca làm việc (+5 điểm uy tín)',
        content: `Nhà tuyển dụng xác nhận bạn đã hoàn thành lịch hẹn cho "${application.job.title}". Điểm uy tín hiện tại: ${nextScore}%.`,
      },
      NO_SHOW: {
        title: 'Cảnh báo vắng mặt không báo trước (-15 điểm uy tín)',
        content: `Bạn bị ghi nhận vắng mặt (No-Show) tại lịch hẹn "${application.job.title}". Điểm uy tín hiện tại: ${nextScore}%.`,
      },
      CANCELLED: {
        title: 'Lịch hẹn đã được hủy',
        content: `Nhà tuyển dụng đã hủy lịch hẹn cho "${application.job.title}". Điểm uy tín của bạn không bị ảnh hưởng.`,
      },
    };

    const msg = notifyMap[dto.status];
    if (msg) {
      await this.safeNotify({
        userId: application.worker.userId,
        title: msg.title,
        content: msg.content,
        type: `APPOINTMENT_${dto.status}`,
        referenceType: 'APPLICATION',
        referenceId: application.id,
      });
    }

    return {
      appointment: result,
      workerStats: {
        completedAppointments: nextCompleted,
        noShowCount: nextNoShow,
        reliabilityScore: nextScore,
      },
    };
  }

  // =====================================================
  // ADMIN / MAINTENANCE
  // =====================================================

  async releaseUnconfirmedApplications() {
    const now = new Date();

    const expiredApplications = await this.prisma.application.findMany({
      where: {
        OR: [
          {
            status: 'WAITLIST',
            offerExpiresAt: { lte: now },
          },
          {
            status: 'ACCEPTED',
            reconfirmedAt: null,
            offerExpiresAt: { lte: now },
            job: { requireReconfirm: true },
          },
        ],
      },
      include: {
        job: true,
        worker: { select: { userId: true } },
      },
    });

    if (expiredApplications.length === 0) {
      return {
        releasedCount: 0,
        releasedIds: [],
      };
    }

    await this.prisma.$transaction(async (tx) => {
      for (const app of expiredApplications) {
        await tx.application.update({
          where: { id: app.id },
          data: {
            status: 'AUTO_RELEASED',
            offerExpiresAt: null,
            waitlistRank: null,
          },
        });

        if (app.status === 'ACCEPTED') {
          const currentJob = await tx.job.findUnique({
            where: { id: app.jobId },
            select: { acceptedCount: true, status: true },
          });

          if (currentJob) {
            await tx.job.update({
              where: { id: app.jobId },
              data: {
                acceptedCount: Math.max(0, currentJob.acceptedCount - 1),
                ...(currentJob.status === 'FULL'
                  ? { status: 'PUBLISHED' }
                  : {}),
              },
            });
          }

          if (app.assignedBranchId) {
            const branch = await tx.jobBranch.findUnique({
              where: { id: app.assignedBranchId },
              select: { acceptedCount: true },
            });
            if (branch) {
              await tx.jobBranch.update({
                where: { id: app.assignedBranchId },
                data: {
                  acceptedCount: Math.max(0, branch.acceptedCount - 1),
                },
              });
            }
          }
        }
      }
    });

    for (const app of expiredApplications) {
      await this.safeNotify({
        userId: app.worker.userId,
        title: 'Suất làm việc đã tự động giải phóng',
        content: `Do quá thời hạn xác nhận, vị trí của bạn tại "${app.job.title}" đã được hệ thống giải phóng tự động.`,
        type: 'APPLICATION_AUTO_RELEASED',
        referenceType: 'APPLICATION',
        referenceId: app.id,
      });
    }

    return {
      releasedCount: expiredApplications.length,
      releasedIds: expiredApplications.map((a) => a.id),
    };
  }
}