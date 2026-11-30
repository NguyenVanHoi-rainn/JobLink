import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { CreateQuickRatingDto } from './dto/create-quick-rating.dto.js';

@Injectable()
export class QuickRatingsService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notificationsService: NotificationsService,
  ) {}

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
      console.error('QuickRating notification failed:', error);
    }
  }

  async submitQuickRating(fromUserId: string, dto: CreateQuickRatingDto) {
    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id: dto.appointmentId },
      include: {
        application: {
          include: {
            worker: true,
            job: {
              include: {
                employer: true,
              },
            },
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn làm việc');
    }

    const worker = appointment.application.worker;
    const employer = appointment.application.job.employer;

    const isWorker = fromUserId === worker.userId;
    const isEmployer = fromUserId === employer.userId;

    if (!isWorker && !isEmployer) {
      throw new ForbiddenException(
        'Bạn không thuộc lịch hẹn này nên không thể đánh giá',
      );
    }

    const canRate =
      appointment.status === 'COMPLETED' ||
      (isEmployer && appointment.status === 'NO_SHOW');

    if (!canRate) {
      throw new BadRequestException(
        'Chỉ có thể đánh giá nhanh sau khi ca làm việc đã hoàn thành',
      );
    }

    const toUserId = isWorker ? employer.userId : worker.userId;

    const existing = await this.prisma.quickRating.findUnique({
      where: {
        appointmentId_fromUserId: {
          appointmentId: dto.appointmentId,
          fromUserId,
        },
      },
    });

    if (existing) {
      throw new BadRequestException('Bạn đã đánh giá ca làm việc này rồi');
    }

    const created = await this.prisma.$transaction(async (tx) => {
      const rating = await tx.quickRating.create({
        data: {
          appointmentId: dto.appointmentId,
          fromUserId,
          toUserId,
          isPositive: dto.isPositive,
        },
      });

      // Nếu Employer đánh giá Worker: cập nhật nhẹ điểm uy tín
      if (isEmployer) {
        const currentScore = Number(worker.reliabilityScore);
        const delta = dto.isPositive ? 1 : -3;
        const nextScore = Math.min(
          100,
          Math.max(0, Math.round((currentScore + delta) * 100) / 100),
        );

        await tx.workerProfile.update({
          where: { id: worker.id },
          data: {
            reliabilityScore: nextScore,
          },
        });
      }

      return rating;
    });

    const raterLabel = isWorker
      ? worker.fullName || 'Ứng viên'
      : employer.companyName;

    await this.safeNotify({
      userId: toUserId,
      title: dto.isPositive
        ? 'Bạn nhận được đánh giá tích cực 👍'
        : 'Bạn nhận được phản hồi sau ca làm',
      content: `${raterLabel} vừa gửi đánh giá nhanh cho công việc "${appointment.application.job.title}".`,
      type: 'QUICK_RATING_RECEIVED',
      referenceType: 'APPOINTMENT',
      referenceId: appointment.id,
    });

    const summary = await this.getUserRatingSummary(toUserId);

    return {
      rating: created,
      targetSummary: summary,
    };
  }

  async getAppointmentRatingStatus(userId: string, appointmentId: string) {
    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id: appointmentId },
      include: {
        application: {
          include: {
            worker: { select: { userId: true } },
            job: {
              include: {
                employer: { select: { userId: true } },
              },
            },
          },
        },
        quickRatings: true,
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn làm việc');
    }

    const workerUserId = appointment.application.worker.userId;
    const employerUserId = appointment.application.job.employer.userId;

    if (userId !== workerUserId && userId !== employerUserId) {
      throw new ForbiddenException('Bạn không thuộc lịch hẹn này');
    }

    const myRating =
      appointment.quickRatings.find((r) => r.fromUserId === userId) ?? null;
    const partnerRating =
      appointment.quickRatings.find((r) => r.fromUserId !== userId) ?? null;

    const canRate =
      !myRating &&
      (appointment.status === 'COMPLETED' ||
        (userId === employerUserId && appointment.status === 'NO_SHOW'));

    return {
      appointmentId: appointment.id,
      appointmentStatus: appointment.status,
      canRate,
      myRating,
      partnerRating,
    };
  }

  async getUserRatingSummary(userId: string) {
    const ratings = await this.prisma.quickRating.findMany({
      where: { toUserId: userId },
      select: { isPositive: true },
    });

    const totalRatings = ratings.length;
    const positiveCount = ratings.filter((r) => r.isPositive).length;
    const negativeCount = totalRatings - positiveCount;
    const positiveRate =
      totalRatings > 0
        ? Math.round((positiveCount / totalRatings) * 1000) / 10
        : 100;

    return {
      userId,
      totalRatings,
      positiveCount,
      negativeCount,
      positiveRate,
    };
  }
}