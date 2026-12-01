import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { InvitationStatus } from '../generated/prisma/enums.js';

export interface NearbyTalentFilters {
  maxDistanceKm?: number;
  minReliability?: number;
  onlyMatchingSchedule?: boolean;
  onlyAvailableNow?: boolean;
  page?: number;
  limit?: number;
}

function haversineKm(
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
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) *
      Math.cos(toRad(lat2)) *
      Math.sin(dLon / 2) ** 2;
  return earthRadiusKm * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

@Injectable()
export class TalentInviteService {
  constructor(private readonly prisma: PrismaService) {}

  async findNearbyTalentsForJob(
    employerUserId: string,
    jobId: string,
    filters: NearbyTalentFilters,
  ) {
    const {
      maxDistanceKm,
      minReliability,
      onlyMatchingSchedule,
      onlyAvailableNow,
      page = 1,
      limit = 20,
    } = filters;

    const job = await this.prisma.job.findUnique({
      where: { id: jobId },
      include: { employer: true },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy công việc');
    }

    if (job.employer.userId !== employerUserId) {
      throw new ForbiddenException('Bạn không phải chủ sở hữu công việc này');
    }

    const now = new Date();

    const existingApplications = await this.prisma.application.findMany({
      where: { jobId },
      select: { workerId: true },
    });
    const appliedWorkerIds = existingApplications.map((app) => app.workerId);

    const where: Record<string, unknown> = {
      user: {
        id: { not: employerUserId },
        role: 'WORKER',
        status: 'ACTIVE',
      },
      isAvailableNow: true,
      OR: [
        { availableUntil: null },
        { availableUntil: { gt: now } },
      ],
      receivedInvitations: {
        none: {
          jobId,
        },
      },
      ...(appliedWorkerIds.length > 0 && {
        id: {
          notIn: appliedWorkerIds,
        },
      }),
    };

    if (minReliability !== undefined && Number.isFinite(minReliability)) {
      where.reliabilityScore = {
        gte: minReliability,
      };
    }

    const workers = await this.prisma.workerProfile.findMany({
      where: where as never,
      include: {
        user: {
          select: {
            id: true,
            email: true,
            role: true,
            status: true,
          },
        },
        workerSkills: {
          include: {
            skill: true,
          },
        },
        availabilities: true,
        receivedInvitations: {
          where: { jobId },
          select: {
            id: true,
            status: true,
            createdAt: true,
          },
        },
      },
      orderBy: [
        { isAvailableNow: 'desc' },
        { reliabilityScore: 'desc' },
      ],
    });

    const jobLat = job.latitude !== null ? Number(job.latitude) : null;
    const jobLon = job.longitude !== null ? Number(job.longitude) : null;
    const jobDays = new Set(
      (job.workDays ?? []).map((d) => String(d).trim().toUpperCase()),
    );

    const enriched = workers
      .map((worker) => {
        const isExpired =
          Boolean(worker.isAvailableNow) &&
          worker.availableUntil !== null &&
          worker.availableUntil.getTime() <= now.getTime();
        const effectiveAvailableNow =
          Boolean(worker.isAvailableNow) && !isExpired;

        const workerLat =
          worker.latitude !== null ? Number(worker.latitude) : null;
        const workerLon =
          worker.longitude !== null ? Number(worker.longitude) : null;

        let distanceKm: number | null = null;
        if (
          jobLat !== null &&
          jobLon !== null &&
          workerLat !== null &&
          workerLon !== null
        ) {
          distanceKm = Number(
            haversineKm(jobLat, jobLon, workerLat, workerLon).toFixed(1),
          );
        }

        const workerDays = new Set(
          worker.availabilities.map((a) =>
            String(a.dayOfWeek).trim().toUpperCase(),
          ),
        );
        const scheduleMatched =
          job.flexibleSchedule ||
          jobDays.size === 0 ||
          [...jobDays].some((day) => workerDays.has(day));

        return {
          id: worker.id,
          fullName: worker.fullName,
          phone: worker.phone,
          bio: worker.bio,
          avatarUrl: worker.avatarUrl,
          isAvailableNow: effectiveAvailableNow,
          availableUntil: effectiveAvailableNow ? worker.availableUntil : null,
          reliabilityScore: worker.reliabilityScore.toNumber(),
          noShowCount: worker.noShowCount,
          distanceKm,
          scheduleMatched,
          user: worker.user,
          workerSkills: worker.workerSkills.map((ws) => ws.skill),
          availabilities: worker.availabilities,
          receivedInvitations: worker.receivedInvitations,
        };
      })
      .filter((item) => {
        if (
          maxDistanceKm !== undefined &&
          Number.isFinite(maxDistanceKm) &&
          maxDistanceKm > 0 &&
          item.distanceKm !== null &&
          item.distanceKm > maxDistanceKm
        ) {
          return false;
        }
        if (onlyMatchingSchedule && !item.scheduleMatched) {
          return false;
        }
        return true;
      });

    enriched.sort((a, b) => {
      const availableDiff = Number(b.isAvailableNow) - Number(a.isAvailableNow);
      if (availableDiff !== 0) return availableDiff;

      if (a.distanceKm !== null && b.distanceKm !== null) {
        if (a.distanceKm !== b.distanceKm) return a.distanceKm - b.distanceKm;
      } else if (a.distanceKm !== null) {
        return -1;
      } else if (b.distanceKm !== null) {
        return 1;
      }
      return b.reliabilityScore - a.reliabilityScore;
    });

    const total = enriched.length;
    const safePage = Math.max(1, page);
    const safeLimit = Math.max(1, limit);
    const pagedData = enriched.slice(
      (safePage - 1) * safeLimit,
      safePage * safeLimit,
    );

    return {
      data: pagedData,
      meta: {
        page: safePage,
        limit: safeLimit,
        total,
        totalPages: Math.ceil(total / safeLimit),
      },
    };
  }

  async inviteWorkerToJob(
    employerUserId: string,
    jobId: string,
    workerId: string,
    message?: string,
  ) {
    const job = await this.prisma.job.findUnique({
      where: { id: jobId },
      include: { employer: true },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy công việc');
    }

    if (job.employer.userId !== employerUserId) {
      throw new ForbiddenException('Bạn không phải chủ sở hữu công việc này');
    }

    if (job.status !== 'PUBLISHED') {
      throw new BadRequestException(
        'Chỉ có thể gửi lời mời nhận việc cho tin đang tuyển dụng',
      );
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: { id: workerId },
      include: {
        user: {
          select: {
            id: true,
            role: true,
            status: true,
          },
        },
      },
    });

    if (
      !worker ||
      worker.user.role !== 'WORKER' ||
      worker.user.status !== 'ACTIVE'
    ) {
      throw new NotFoundException('Không tìm thấy worker');
    }

    const [existingInvitation, existingApplication] = await Promise.all([
      this.prisma.jobInvitation.findFirst({
        where: {
          jobId,
          workerId,
        },
      }),
      this.prisma.application.findFirst({
        where: {
          jobId,
          workerId,
        },
      }),
    ]);

    if (existingInvitation) {
      throw new BadRequestException(
        'Worker đã nhận lời mời cho công việc này rồi',
      );
    }

    if (existingApplication) {
      throw new BadRequestException(
        'Worker này đã ứng tuyển vào công việc của bạn rồi',
      );
    }

    const finalMessage =
      message?.trim() ||
      `Chào ${worker.fullName || 'bạn'}, ${job.employer.companyName} mời bạn nhận việc "${job.title}" tại ${job.location}. Phản hồi sớm nhé!`;

    const invitation = await this.prisma.jobInvitation.create({
      data: {
        jobId,
        employerId: job.employer.id,
        workerId,
        message: finalMessage,
        status: InvitationStatus.PENDING,
        expiresAt: new Date(Date.now() + 48 * 60 * 60 * 1000),
      },
      include: {
        job: {
          select: {
            id: true,
            title: true,
            location: true,
            salary: true,
          },
        },
        employer: {
          select: {
            id: true,
            companyName: true,
            avatarUrl: true,
          },
        },
        worker: {
          select: {
            id: true,
            fullName: true,
            avatarUrl: true,
          },
        },
      },
    });

    return invitation;
  }

  async getMyInvitations(workerUserId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId: workerUserId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.jobInvitation.findMany({
      where: {
        workerId: worker.id,
      },
      include: {
        job: {
          select: {
            id: true,
            title: true,
            description: true,
            location: true,
            salary: true,
            salaryType: true,
            status: true,
            createdAt: true,
          },
        },
        employer: {
          select: {
            id: true,
            companyName: true,
            contactName: true,
            avatarUrl: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });
  }

  async respondToInvitation(
    workerUserId: string,
    invitationId: string,
    accept: boolean,
  ) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId: workerUserId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const invitation = await this.prisma.jobInvitation.findUnique({
      where: { id: invitationId },
      include: {
        job: {
          include: {
            employer: true,
          },
        },
        worker: true,
      },
    });

    if (!invitation) {
      throw new NotFoundException('Không tìm thấy lời mời');
    }

    if (invitation.workerId !== worker.id) {
      throw new ForbiddenException(
        'Lời mời này không thuộc về tài khoản của bạn',
      );
    }

    if (invitation.status !== InvitationStatus.PENDING) {
      throw new BadRequestException(
        `Lời mời này đã được ${invitation.status.toLowerCase()} rồi`,
      );
    }

    if (invitation.expiresAt && invitation.expiresAt < new Date()) {
      await this.prisma.jobInvitation.update({
        where: { id: invitationId },
        data: { status: InvitationStatus.EXPIRED },
      });
      throw new BadRequestException('Lời mời nhận việc này đã hết hạn');
    }

    if (accept && invitation.job.status !== 'PUBLISHED') {
      throw new BadRequestException(
        'Tin tuyển dụng này đã đóng hoặc không còn nhận người',
      );
    }

    if (!accept) {
      const declined = await this.prisma.jobInvitation.update({
        where: { id: invitationId },
        data: {
          status: InvitationStatus.DECLINED,
          respondedAt: new Date(),
        },
        include: {
          job: {
            select: {
              id: true,
              title: true,
              location: true,
            },
          },
          employer: {
            select: {
              id: true,
              companyName: true,
              avatarUrl: true,
            },
          },
        },
      });

      return {
        ...declined,
        applicationId: null,
        conversationId: null,
      };
    }

    return this.prisma.$transaction(async (tx) => {
      const updatedInvitation = await tx.jobInvitation.update({
        where: { id: invitationId },
        data: {
          status: InvitationStatus.ACCEPTED,
          respondedAt: new Date(),
        },
        include: {
          job: {
            select: {
              id: true,
              title: true,
              location: true,
            },
          },
          employer: {
            select: {
              id: true,
              companyName: true,
              avatarUrl: true,
            },
          },
        },
      });

      const existingApplication = await tx.application.findFirst({
        where: {
          jobId: invitation.jobId,
          workerId: worker.id,
        },
      });

      const application = existingApplication
        ? await tx.application.update({
            where: { id: existingApplication.id },
            data: {
              status:
                existingApplication.status === 'WITHDRAWN'
                  ? 'ACCEPTED'
                  : existingApplication.status,
            },
          })
        : await tx.application.create({
            data: {
              jobId: invitation.jobId,
              workerId: worker.id,
              status: 'ACCEPTED',
              note: 'Nhận việc qua lời mời trực tiếp từ nhà tuyển dụng',
            },
          });

      const conversation = await tx.conversation.upsert({
        where: {
          applicationId: application.id,
        },
        update: {},
        create: {
          applicationId: application.id,
          jobId: invitation.jobId,
          createdBy: invitation.job.employer.userId,
          type: 'PRIVATE',
          name: invitation.job.title,
        },
      });

      await tx.conversationMember.createMany({
        data: [invitation.job.employer.userId, worker.userId].map(
          (memberUserId) => ({
            conversationId: conversation.id,
            userId: memberUserId,
            memberRole: 'MEMBER' as const,
          }),
        ),
        skipDuplicates: true,
      });

      return {
        ...updatedInvitation,
        applicationId: application.id,
        conversationId: conversation.id,
      };
    });
  }
}