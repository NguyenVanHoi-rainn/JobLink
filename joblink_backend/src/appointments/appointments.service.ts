import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

import { CreateWorkAppointmentDto } from './dto/create-work-appointment.dto.js';
import { UpdateWorkAppointmentDto } from './dto/update-work-appointment.dto.js';
import { ConfirmWorkAppointmentDto } from './dto/confirm-work-appointment.dto.js';
import { NotificationsService } from '../notifications/notifications.service.js';

@Injectable()
export class AppointmentsService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(AppointmentsService.name);
  private reminderTimer: NodeJS.Timeout | null = null;
  private startupReminderTimer: NodeJS.Timeout | null = null;

  constructor(
    private readonly prisma: PrismaService,
    private readonly notificationsService: NotificationsService,
  ) {}

  onModuleInit() {
    if (process.env.NODE_ENV === 'test') {
      return;
    }

    this.startupReminderTimer = setTimeout(() => {
      void this.runScheduledMaintenance();
    }, 15_000);
    this.startupReminderTimer.unref();

    this.reminderTimer = setInterval(() => {
      void this.runScheduledMaintenance();
    }, 5 * 60_000);
    this.reminderTimer.unref();
  }

  onModuleDestroy() {
    if (this.startupReminderTimer) {
      clearTimeout(this.startupReminderTimer);
      this.startupReminderTimer = null;
    }
    if (this.reminderTimer) {
      clearInterval(this.reminderTimer);
      this.reminderTimer = null;
    }
  }

  private async runScheduledMaintenance() {
    await this.processUpcomingAppointmentReminders();
    await this.processAutoCompleteAppointments();
  }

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

  private async getWorker(userId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return worker;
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

  private async syncLinkedChatCard(appointment: {
    id: string;
    applicationId: string;
    appointmentDate: Date;
    location: string;
    instruction: string | null;
    status: string;
    jobTitle: string;
    chatMessageId?: string | null;
  }) {
    if (!appointment.chatMessageId) {
      return;
    }

    try {
      await this.prisma.message.update({
        where: { id: appointment.chatMessageId },
        data: {
          metadata: {
            appointmentId: appointment.id,
            applicationId: appointment.applicationId,
            jobTitle: appointment.jobTitle,
            appointmentDate: appointment.appointmentDate.toISOString(),
            location: appointment.location,
            instruction: appointment.instruction,
            status: appointment.status,
          },
        },
      });
    } catch (error) {
      this.logger.warn(
        `Không thể đồng bộ chat card cho appointment ${appointment.id}: ${String(error)}`,
      );
    }
  }

  async processAutoCompleteAppointments() {
    const twoHoursAgo = new Date(Date.now() - 2 * 60 * 60 * 1000);

    try {
      const dueAppointments = await this.prisma.workAppointment.findMany({
        where: {
          status: 'CONFIRMED',
          appointmentDate: {
            lte: twoHoursAgo,
          },
        },
        include: {
          chatMessage: {
            select: { id: true },
          },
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

      let completedCount = 0;

      for (const appt of dueAppointments) {
        const claimed = await this.prisma.workAppointment.updateMany({
          where: {
            id: appt.id,
            status: 'CONFIRMED',
          },
          data: {
            status: 'COMPLETED',
          },
        });

        if (claimed.count === 0) {
          continue;
        }

        await this.prisma.workerProfile.update({
          where: { id: appt.application.workerId },
          data: {
            completedAppointments: { increment: 1 },
          },
        });

        await this.syncLinkedChatCard({
          id: appt.id,
          applicationId: appt.applicationId,
          appointmentDate: appt.appointmentDate,
          location: appt.location,
          instruction: appt.instruction,
          status: 'COMPLETED',
          jobTitle: appt.application.job.title,
          chatMessageId: appt.chatMessage?.id,
        });

        await this.safeNotify({
          userId: appt.application.worker.userId,
          title: 'Buổi hẹn phỏng vấn đã hoàn thành',
          content: `Buổi hẹn cho vị trí "${appt.application.job.title}" đã hoàn tất. Bạn có thể vào trang của ${appt.application.job.employer.companyName} để để lại đánh giá!`,
          type: 'APPOINTMENT_COMPLETED',
          referenceType: 'EMPLOYER_PROFILE',
          referenceId: appt.application.job.employerId,
        });

        completedCount += 1;
      }

      return { completedCount };
    } catch (error) {
      this.logger.error('Lỗi khi tự động hoàn thành lịch hẹn:', error);
      return { completedCount: 0 };
    }
  }

  async processUpcomingAppointmentReminders() {
    const now = new Date();
    const twoHoursLater = new Date(now.getTime() + 2 * 60 * 60 * 1000);

    try {
      const upcomingAppointments = await this.prisma.workAppointment.findMany({
        where: {
          status: { in: ['PENDING', 'CONFIRMED'] },
          reminderSentAt: null,
          appointmentDate: {
            gt: now,
            lte: twoHoursLater,
          },
        },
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

      let sentCount = 0;

      for (const appt of upcomingAppointments) {
        const claimed = await this.prisma.workAppointment.updateMany({
          where: {
            id: appt.id,
            reminderSentAt: null,
          },
          data: {
            reminderSentAt: now,
          },
        });

        if (claimed.count === 0) {
          continue;
        }

        const formattedTime = new Intl.DateTimeFormat('vi-VN', {
          dateStyle: 'short',
          timeStyle: 'short',
          timeZone: 'Asia/Ho_Chi_Minh',
        }).format(appt.appointmentDate);

        const jobTitle = appt.application.job.title;
        const workerUserId = appt.application.worker.userId;
        const employerUserId = appt.application.job.employer.userId;

        await this.safeNotify({
          userId: workerUserId,
          title:
            appt.status === 'CONFIRMED'
              ? 'Nhắc lịch hẹn phỏng vấn sắp diễn ra ⏰'
              : 'Lịch hẹn sắp diễn ra — Vui lòng xác nhận ⏰',
          content:
            appt.status === 'CONFIRMED'
              ? `Bạn có lịch hẹn cho "${jobTitle}" lúc ${formattedTime} tại ${appt.location}. Hãy đến đúng giờ nhé!`
              : `Bạn có lịch hẹn cho "${jobTitle}" lúc ${formattedTime} tại ${appt.location}. Vui lòng mở ứng dụng để xác nhận!`,
          type: 'APPOINTMENT_REMINDER',
          referenceType: 'WORK_APPOINTMENT',
          referenceId: appt.id,
        });

        if (appt.status === 'CONFIRMED') {
          const workerName = appt.application.worker.fullName || 'Ứng viên';
          await this.safeNotify({
            userId: employerUserId,
            title: 'Nhắc lịch hẹn sắp tới ⏰',
            content: `${workerName} có lịch hẹn "${jobTitle}" lúc ${formattedTime} tại ${appt.location}.`,
            type: 'APPOINTMENT_REMINDER',
            referenceType: 'WORK_APPOINTMENT',
            referenceId: appt.id,
          });
        }

        sentCount += 1;
      }

      return {
        checked: upcomingAppointments.length,
        sentCount,
      };
    } catch (error) {
      this.logger.error('Lỗi khi chạy nhắc lịch hẹn tự động:', error);
      return { checked: 0, sentCount: 0 };
    }
  }

  async nudgeAppointmentReminder(
    employerUserId: string,
    appointmentId: string,
  ) {
    const employer = await this.getEmployer(employerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id: appointmentId },
      include: {
        application: {
          include: {
            worker: true,
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.job.employerId !== employer.id) {
      throw new ForbiddenException('Bạn không có quyền gửi nhắc nhở lịch này');
    }

    if (
      appointment.status !== 'PENDING' &&
      appointment.status !== 'CONFIRMED'
    ) {
      throw new BadRequestException(
        'Chỉ có thể gửi nhắc nhở cho lịch đang PENDING hoặc CONFIRMED',
      );
    }

    const formattedTime = new Intl.DateTimeFormat('vi-VN', {
      dateStyle: 'short',
      timeStyle: 'short',
      timeZone: 'Asia/Ho_Chi_Minh',
    }).format(appointment.appointmentDate);

    await this.prisma.workAppointment.update({
      where: { id: appointment.id },
      data: { reminderSentAt: new Date() },
    });

    await this.safeNotify({
      userId: appointment.application.worker.userId,
      title: `Lời nhắc từ ${employer.companyName} ⏰`,
      content:
        appointment.status === 'PENDING'
          ? `Nhà tuyển dụng đang chờ bạn xác nhận lịch hẹn "${appointment.application.job.title}" lúc ${formattedTime} tại ${appointment.location}.`
          : `Nhắc bạn lịch hẹn "${appointment.application.job.title}" lúc ${formattedTime} tại ${appointment.location}.`,
      type: 'APPOINTMENT_REMINDER',
      referenceType: 'WORK_APPOINTMENT',
      referenceId: appointment.id,
    });

    return {
      success: true,
      message: 'Đã gửi thông báo nhắc lịch tới ứng viên',
    };
  }

  async createAppointment(
    employerUserId: string,
    applicationId: string,
    dto: CreateWorkAppointmentDto,
  ) {
    const employer = await this.getEmployer(employerUserId);

    const application = await this.prisma.application.findUnique({
      where: {
        id: applicationId,
      },
      include: {
        job: true,
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    if (application.job.employerId !== employer.id) {
      throw new ForbiddenException(
        'Bạn không có quyền tạo lịch cho đơn ứng tuyển này',
      );
    }

    if (
      application.status === 'WITHDRAWN' ||
      application.status === 'REJECTED'
    ) {
      throw new BadRequestException(
        'Không thể tạo lịch hẹn cho đơn ứng tuyển đã rút hoặc đã từ chối',
      );
    }

    const existing = await this.prisma.workAppointment.findUnique({
      where: {
        applicationId,
      },
      include: {
        chatMessage: {
          select: { id: true },
        },
      },
    });

    if (
      existing &&
      (existing.status === 'PENDING' || existing.status === 'CONFIRMED')
    ) {
      throw new BadRequestException('Đơn ứng tuyển này đang có lịch hẹn');
    }

    const appointmentDate = new Date(dto.appointmentDate);

    if (appointmentDate.getTime() <= Date.now()) {
      throw new BadRequestException('Thời gian hẹn phải ở tương lai');
    }

    const resolvedLocation =
      dto.location?.trim() ||
      application.job.location ||
      employer.address ||
      'Trao đổi trực tiếp';

    let createdAppointment;

    if (
      existing &&
      (existing.status === 'CANCELLED' || existing.status === 'DECLINED')
    ) {
      createdAppointment = await this.prisma.workAppointment.update({
        where: {
          id: existing.id,
        },
        data: {
          appointmentDate,
          location: resolvedLocation,
          instruction: dto.instruction?.trim() || null,
          status: 'PENDING',
          reminderSentAt: null,
        },
      });

      await this.syncLinkedChatCard({
        id: createdAppointment.id,
        applicationId: createdAppointment.applicationId,
        appointmentDate: createdAppointment.appointmentDate,
        location: createdAppointment.location,
        instruction: createdAppointment.instruction,
        status: createdAppointment.status,
        jobTitle: application.job.title,
        chatMessageId: existing.chatMessage?.id,
      });
    } else {
      createdAppointment = await this.prisma.workAppointment.create({
        data: {
          applicationId,
          appointmentDate,
          location: resolvedLocation,
          instruction: dto.instruction?.trim() || null,
          status: 'PENDING',
        },
      });
    }

    if (application.status === 'APPLIED') {
      await this.prisma.application.update({
        where: { id: application.id },
        data: { status: 'REVIEWING' },
      });
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: {
        id: application.workerId,
      },
      select: {
        userId: true,
      },
    });

    if (worker) {
      const formattedDate = new Intl.DateTimeFormat('vi-VN', {
        dateStyle: 'medium',
        timeStyle: 'short',
        timeZone: 'Asia/Ho_Chi_Minh',
      }).format(appointmentDate);
      const formattedShift = this.formatRecurringShift(application.job);

      await this.safeNotify({
        userId: worker.userId,
        title: 'Bạn có lịch hẹn phỏng vấn mới',
        content: `Lịch hẹn "${application.job.title}" lúc ${formattedDate} tại ${resolvedLocation}.${formattedShift ? ` Ca dự kiến: ${formattedShift}.` : ''}`,
        type: 'APPOINTMENT_CREATED',
        referenceType: 'WORK_APPOINTMENT',
        referenceId: createdAppointment.id,
      });
    }

    return createdAppointment;
  }

  async getEmployerAppointments(userId: string) {
    const employer = await this.getEmployer(userId);

    return this.prisma.workAppointment.findMany({
      where: {
        application: {
          job: {
            employerId: employer.id,
          },
        },
      },
      include: {
        chatMessage: {
          select: {
            id: true,
            conversationId: true,
          },
        },
        application: {
          include: {
            conversation: {
              select: {
                id: true,
              },
            },
            job: {
              include: {
                category: true,
              },
            },
            worker: {
              include: {
                user: true,
              },
            },
          },
        },
      },
      orderBy: {
        appointmentDate: 'asc',
      },
    });
  }

  async getWorkerAppointments(userId: string) {
    const worker = await this.getWorker(userId);

    return this.prisma.workAppointment.findMany({
      where: {
        application: {
          workerId: worker.id,
        },
      },
      include: {
        chatMessage: {
          select: {
            id: true,
            conversationId: true,
          },
        },
        application: {
          include: {
            conversation: {
              select: {
                id: true,
              },
            },
            job: {
              include: {
                category: true,
                employer: {
                  include: {
                    user: true,
                  },
                },
              },
            },
          },
        },
      },
      orderBy: {
        appointmentDate: 'asc',
      },
    });
  }

  async updateAppointment(
    employerUserId: string,
    appointmentId: string,
    dto: UpdateWorkAppointmentDto,
  ) {
    const employer = await this.getEmployer(employerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: {
        id: appointmentId,
      },
      include: {
        chatMessage: {
          select: { id: true },
        },
        application: {
          include: {
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.job.employerId !== employer.id) {
      throw new ForbiddenException('Bạn không có quyền chỉnh sửa lịch này');
    }

    if (appointment.status !== 'PENDING') {
      throw new BadRequestException('Chỉ có thể chỉnh sửa lịch đang PENDING');
    }

    if (dto.appointmentDate) {
      const newDate = new Date(dto.appointmentDate);

      if (newDate.getTime() <= Date.now()) {
        throw new BadRequestException('Thời gian hẹn phải ở tương lai');
      }
    }

    const updated = await this.prisma.workAppointment.update({
      where: {
        id: appointmentId,
      },
      data: {
        ...(dto.appointmentDate !== undefined && {
          appointmentDate: new Date(dto.appointmentDate),
          reminderSentAt: null,
        }),
        ...(dto.location !== undefined && {
          location: dto.location.trim(),
        }),
        ...(dto.instruction !== undefined && {
          instruction: dto.instruction.trim() || null,
        }),
      },
    });

    await this.syncLinkedChatCard({
      id: updated.id,
      applicationId: updated.applicationId,
      appointmentDate: updated.appointmentDate,
      location: updated.location,
      instruction: updated.instruction,
      status: updated.status,
      jobTitle: appointment.application.job.title,
      chatMessageId: appointment.chatMessage?.id,
    });

    return updated;
  }

  async confirmAppointment(
    workerUserId: string,
    appointmentId: string,
    dto: ConfirmWorkAppointmentDto = {},
  ) {
    const worker = await this.getWorker(workerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: {
        id: appointmentId,
      },
      include: {
        chatMessage: {
          select: { id: true },
        },
        application: {
          include: {
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.workerId !== worker.id) {
      throw new ForbiddenException('Bạn không có quyền xác nhận lịch này');
    }

    if (appointment.status !== 'PENDING') {
      throw new BadRequestException('Chỉ có thể xác nhận lịch đang PENDING');
    }

    const conflictingSchedules = await this.findScheduleConflicts(
      worker.id,
      appointment.application.job,
      appointmentId,
    );

    if (conflictingSchedules.length > 0 && !dto.ignoreScheduleConflict) {
      throw new ConflictException({
        message: 'Lịch làm việc này trùng với ca bạn đã xác nhận.',
        code: 'WORK_SCHEDULE_CONFLICT',
        conflicts: conflictingSchedules,
      });
    }

    const updated = await this.prisma.workAppointment.update({
      where: {
        id: appointmentId,
      },
      data: {
        status: 'CONFIRMED',
      },
    });

    await this.syncLinkedChatCard({
      id: updated.id,
      applicationId: updated.applicationId,
      appointmentDate: updated.appointmentDate,
      location: updated.location,
      instruction: updated.instruction,
      status: updated.status,
      jobTitle: appointment.application.job.title,
      chatMessageId: appointment.chatMessage?.id,
    });

    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        id: appointment.application.job.employerId,
      },
      select: {
        userId: true,
      },
    });

    if (employer) {
      await this.safeNotify({
        userId: employer.userId,
        title: 'Ứng viên đã xác nhận lịch hẹn',
        content: `Ứng viên đã xác nhận lịch hẹn cho "${appointment.application.job.title}".`,
        type: 'APPOINTMENT_CONFIRMED',
        referenceType: 'WORK_APPOINTMENT',
        referenceId: appointmentId,
      });
    }

    return updated;
  }

  async completeAppointment(employerUserId: string, appointmentId: string) {
    const employer = await this.getEmployer(employerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id: appointmentId },
      include: {
        chatMessage: { select: { id: true } },
        application: {
          include: {
            worker: true,
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.job.employerId !== employer.id) {
      throw new ForbiddenException('Bạn không có quyền cập nhật lịch này');
    }

    if (appointment.status !== 'CONFIRMED') {
      throw new BadRequestException(
        'Chỉ có thể hoàn thành lịch hẹn đã được xác nhận (CONFIRMED)',
      );
    }

    const updated = await this.prisma.$transaction(async (tx) => {
      const appt = await tx.workAppointment.update({
        where: { id: appointment.id },
        data: { status: 'COMPLETED' },
      });

      await tx.workerProfile.update({
        where: { id: appointment.application.workerId },
        data: { completedAppointments: { increment: 1 } },
      });

      return appt;
    });

    await this.syncLinkedChatCard({
      id: updated.id,
      applicationId: updated.applicationId,
      appointmentDate: updated.appointmentDate,
      location: updated.location,
      instruction: updated.instruction,
      status: updated.status,
      jobTitle: appointment.application.job.title,
      chatMessageId: appointment.chatMessage?.id,
    });

    return updated;
  }

  async markNoShowAppointment(employerUserId: string, appointmentId: string) {
    const employer = await this.getEmployer(employerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id: appointmentId },
      include: {
        chatMessage: { select: { id: true } },
        application: {
          include: {
            worker: true,
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.job.employerId !== employer.id) {
      throw new ForbiddenException('Bạn không có quyền cập nhật lịch này');
    }

    if (appointment.status !== 'CONFIRMED') {
      throw new BadRequestException(
        'Chỉ có thể đánh dấu vắng mặt cho lịch đã xác nhận (CONFIRMED)',
      );
    }

    const updated = await this.prisma.$transaction(async (tx) => {
      const appt = await tx.workAppointment.update({
        where: { id: appointment.id },
        data: { status: 'NO_SHOW' },
      });

      const currentScore = Number(
        appointment.application.worker.reliabilityScore ?? 100,
      );
      const nextScore = Math.max(0, Math.round((currentScore - 5) * 100) / 100);

      await tx.workerProfile.update({
        where: { id: appointment.application.workerId },
        data: {
          noShowCount: { increment: 1 },
          reliabilityScore: nextScore,
        },
      });

      return appt;
    });

    await this.syncLinkedChatCard({
      id: updated.id,
      applicationId: updated.applicationId,
      appointmentDate: updated.appointmentDate,
      location: updated.location,
      instruction: updated.instruction,
      status: updated.status,
      jobTitle: appointment.application.job.title,
      chatMessageId: appointment.chatMessage?.id,
    });

    return updated;
  }

  private async findScheduleConflicts(
    workerId: string,
    targetJob: {
      id: string;
      title: string;
      workDays: string[];
      startTime: Date | null;
      endTime: Date | null;
    },
    appointmentId: string,
  ) {
    const targetShifts = this.expandWeeklyShift(targetJob);
    if (targetShifts.length === 0) {
      return [];
    }

    const existingAppointments = await this.prisma.workAppointment.findMany({
      where: {
        id: { not: appointmentId },
        status: 'CONFIRMED',
        application: {
          workerId,
          status: 'ACCEPTED',
        },
      },
      select: {
        id: true,
        application: {
          select: {
            job: {
              select: {
                id: true,
                title: true,
                workDays: true,
                startTime: true,
                endTime: true,
                employer: {
                  select: {
                    companyName: true,
                  },
                },
              },
            },
          },
        },
      },
    });

    const conflicts = new Map<
      string,
      {
        appointmentId: string;
        jobTitle: string;
        companyName: string;
        day: string;
        startTime: string;
        endTime: string;
      }
    >();

    for (const existing of existingAppointments) {
      const job = existing.application.job;
      const existingShifts = this.expandWeeklyShift(job);

      for (const target of targetShifts) {
        for (const current of existingShifts) {
          if (
            target.day === current.day &&
            target.start < current.end &&
            current.start < target.end
          ) {
            conflicts.set(`${existing.id}:${target.day}`, {
              appointmentId: existing.id,
              jobTitle: job.title,
              companyName: job.employer.companyName,
              day: target.day,
              startTime: this.formatMinutes(current.start),
              endTime: this.formatMinutes(current.end),
            });
          }
        }
      }
    }

    return [...conflicts.values()];
  }

  private expandWeeklyShift(job: {
    workDays: string[];
    startTime: Date | null;
    endTime: Date | null;
  }) {
    if (!job.startTime || !job.endTime || job.workDays.length === 0) {
      return [];
    }

    const start = this.minutesOfDay(job.startTime);
    const end = this.minutesOfDay(job.endTime);

    if (start === end) {
      return [];
    }

    const days = [
      'MONDAY',
      'TUESDAY',
      'WEDNESDAY',
      'THURSDAY',
      'FRIDAY',
      'SATURDAY',
      'SUNDAY',
    ];

    return job.workDays.flatMap((day) => {
      const dayIndex = days.indexOf(day);
      if (dayIndex < 0) {
        return [];
      }

      if (end > start) {
        return [{ day, start, end }];
      }

      const nextDay = days[(dayIndex + 1) % days.length];
      return [
        { day, start, end: 1440 },
        { day: nextDay, start: 0, end },
      ];
    });
  }

  private minutesOfDay(value: Date) {
    return value.getUTCHours() * 60 + value.getUTCMinutes();
  }

  private formatMinutes(minutes: number) {
    const normalized = minutes % 1440;
    const hours = Math.floor(normalized / 60);
    const mins = normalized % 60;
    return `${hours.toString().padStart(2, '0')}:${mins
      .toString()
      .padStart(2, '0')}`;
  }

  private formatRecurringShift(job: {
    workDays: string[];
    startTime: Date | null;
    endTime: Date | null;
  }) {
    if (!job.startTime || !job.endTime || job.workDays.length === 0) {
      return '';
    }

    const dayLabels: Record<string, string> = {
      MONDAY: 'Thứ 2',
      TUESDAY: 'Thứ 3',
      WEDNESDAY: 'Thứ 4',
      THURSDAY: 'Thứ 5',
      FRIDAY: 'Thứ 6',
      SATURDAY: 'Thứ 7',
      SUNDAY: 'Chủ nhật',
    };
    const days = job.workDays
      .map((day) => dayLabels[day])
      .filter((day): day is string => Boolean(day))
      .join(', ');

    if (!days) {
      return '';
    }

    return `${days}, ${this.formatMinutes(this.minutesOfDay(job.startTime))} - ${this.formatMinutes(this.minutesOfDay(job.endTime))}`;
  }

  async declineAppointment(workerUserId: string, appointmentId: string) {
    const worker = await this.getWorker(workerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: {
        id: appointmentId,
      },
      include: {
        chatMessage: {
          select: { id: true },
        },
        application: {
          include: {
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.workerId !== worker.id) {
      throw new ForbiddenException('Bạn không có quyền từ chối lịch này');
    }

    if (appointment.status !== 'PENDING') {
      throw new BadRequestException('Chỉ có thể từ chối lịch đang PENDING');
    }

    const updated = await this.prisma.workAppointment.update({
      where: {
        id: appointmentId,
      },
      data: {
        status: 'DECLINED',
      },
    });

    await this.syncLinkedChatCard({
      id: updated.id,
      applicationId: updated.applicationId,
      appointmentDate: updated.appointmentDate,
      location: updated.location,
      instruction: updated.instruction,
      status: updated.status,
      jobTitle: appointment.application.job.title,
      chatMessageId: appointment.chatMessage?.id,
    });

    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        id: appointment.application.job.employerId,
      },
      select: {
        userId: true,
      },
    });

    if (employer) {
      await this.safeNotify({
        userId: employer.userId,
        title: 'Ứng viên đã từ chối lịch hẹn',
        content: `Ứng viên đã từ chối lịch hẹn cho "${appointment.application.job.title}".`,
        type: 'APPOINTMENT_DECLINED',
        referenceType: 'WORK_APPOINTMENT',
        referenceId: appointmentId,
      });
    }

    return updated;
  }

  async cancelAppointment(employerUserId: string, appointmentId: string) {
    const employer = await this.getEmployer(employerUserId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: {
        id: appointmentId,
      },
      include: {
        chatMessage: {
          select: { id: true },
        },
        application: {
          include: {
            job: true,
          },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy lịch hẹn');
    }

    if (appointment.application.job.employerId !== employer.id) {
      throw new ForbiddenException('Bạn không có quyền hủy lịch này');
    }

    if (
      appointment.status === 'CANCELLED' ||
      appointment.status === 'DECLINED'
    ) {
      throw new BadRequestException('Lịch này không thể hủy');
    }

    const updated = await this.prisma.workAppointment.update({
      where: {
        id: appointmentId,
      },
      data: {
        status: 'CANCELLED',
      },
    });

    await this.syncLinkedChatCard({
      id: updated.id,
      applicationId: updated.applicationId,
      appointmentDate: updated.appointmentDate,
      location: updated.location,
      instruction: updated.instruction,
      status: updated.status,
      jobTitle: appointment.application.job.title,
      chatMessageId: appointment.chatMessage?.id,
    });

    const worker = await this.prisma.workerProfile.findUnique({
      where: {
        id: appointment.application.workerId,
      },
      select: {
        userId: true,
      },
    });

    if (worker) {
      await this.safeNotify({
        userId: worker.userId,
        title: 'Lịch hẹn đã bị hủy',
        content: `Nhà tuyển dụng đã hủy lịch hẹn cho "${appointment.application.job.title}".`,
        type: 'APPOINTMENT_CANCELLED',
        referenceType: 'WORK_APPOINTMENT',
        referenceId: appointmentId,
      });
    }

    return updated;
  }
}