import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

import { CreateReportDto } from './dto/create-report.dto.js';

@Injectable()
export class ReportsService {
  constructor(
    private readonly prisma: PrismaService,
  ) {}

  async createReport(
    reporterId: string,
    dto: CreateReportDto,
  ) {
    const targetType =
      dto.targetType
        .trim()
        .toUpperCase();

    if (
      targetType === 'USER' &&
      dto.targetId === reporterId
    ) {
      throw new BadRequestException(
        'Bạn không thể báo cáo chính mình',
      );
    }

    if (targetType === 'USER') {
      const user =
        await this.prisma.user.findUnique({
          where: {
            id: dto.targetId,
          },
          select: {
            id: true,
          },
        });

      if (!user) {
        throw new NotFoundException(
          'Không tìm thấy người dùng cần báo cáo',
        );
      }
    }

    if (targetType === 'JOB') {
      const job =
        await this.prisma.job.findUnique({
          where: {
            id: dto.targetId,
          },
          select: {
            id: true,
          },
        });

      if (!job) {
        throw new NotFoundException(
          'Không tìm thấy việc làm cần báo cáo',
        );
      }
    }

    if (targetType === 'CONVERSATION') {
      const conversation =
        await this.prisma.conversation.findUnique({
          where: {
            id: dto.targetId,
          },
          select: {
            id: true,
            members: {
              where: {
                userId: reporterId,
              },
              select: {
                userId: true,
              },
            },
          },
        });

      if (!conversation) {
        throw new NotFoundException(
          'Không tìm thấy cuộc trò chuyện',
        );
      }

      if (
        conversation.members.length === 0
      ) {
        throw new ForbiddenException(
          'Bạn không thuộc cuộc trò chuyện này',
        );
      }
    }

    const existing =
      await this.prisma.report.findFirst({
        where: {
          reporterId,
          targetType,
          targetId:
            dto.targetId,
          status: {
            in: [
              'OPEN',
              'REVIEWING',
            ],
          },
        },
      });

    if (existing) {
      throw new BadRequestException(
        'Bạn đã có báo cáo đang được xử lý cho đối tượng này',
      );
    }

    return this.prisma.report.create({
      data: {
        reporterId,
        targetType,
        targetId:
          dto.targetId,
        reason:
          dto.reason.trim(),
        description:
          dto.description?.trim() ||
          null,
        status:
          'OPEN',
      },
    });
  }

  async getMyReports(
    reporterId: string,
  ) {
    return this.prisma.report.findMany({
      where: {
        reporterId,
      },
      orderBy: {
        createdAt: 'desc',
      },
    });
  }

  async getMyReportById(
    reporterId: string,
    reportId: string,
  ) {
    const report =
      await this.prisma.report.findUnique({
        where: {
          id: reportId,
        },
      });

    if (!report) {
      throw new NotFoundException(
        'Không tìm thấy báo cáo',
      );
    }

    if (
      report.reporterId !==
      reporterId
    ) {
      throw new ForbiddenException(
        'Bạn không có quyền xem báo cáo này',
      );
    }

    return report;
  }

  private async enrichAdminReport(report: any) {
    const workerProfile = report.reporter?.workerProfile as
      | { fullName?: string; name?: string }
      | null
      | undefined;
    const employerProfile = report.reporter?.employerProfile as
      | { companyName?: string; contactName?: string }
      | null
      | undefined;

    const reporterName =
      employerProfile?.companyName ||
      employerProfile?.contactName ||
      workerProfile?.fullName ||
      workerProfile?.name ||
      report.reporter?.email ||
      'Người dùng hệ thống';

    let resolvedTargetType = report.targetType;
    let targetName = `Đối tượng #${String(report.targetId).slice(0, 8)}`;

    if (report.targetType === 'JOB') {
      const job = await this.prisma.job.findUnique({
        where: { id: report.targetId },
        select: { title: true },
      });
      targetName = job?.title ?? 'Tin tuyển dụng đã bị xóa';
    } else if (
      report.targetType === 'USER' ||
      report.targetType === 'WORKER' ||
      report.targetType === 'EMPLOYER'
    ) {
      const targetUser = await this.prisma.user.findUnique({
        where: { id: report.targetId },
        select: {
          email: true,
          role: true,
          employerProfile: {
            select: { companyName: true, contactName: true },
          },
          workerProfile: true,
        },
      });

      if (targetUser) {
        resolvedTargetType =
          targetUser.role === 'EMPLOYER' ? 'EMPLOYER' : 'WORKER';
        const tWorker = targetUser.workerProfile as
          | { fullName?: string; name?: string }
          | null
          | undefined;
        targetName =
          targetUser.employerProfile?.companyName ||
          targetUser.employerProfile?.contactName ||
          tWorker?.fullName ||
          tWorker?.name ||
          targetUser.email;
      } else {
        targetName = 'Tài khoản không còn tồn tại';
      }
    } else if (report.targetType === 'CONVERSATION') {
      targetName = `Cuộc trò chuyện #${String(report.targetId).slice(0, 8)}`;
    }

    return {
      ...report,
      targetType: resolvedTargetType,
      targetName,
      reporterName,
      reporterEmail: report.reporter?.email ?? '',
      reporterRole: report.reporter?.role ?? 'WORKER',
    };
  }

  async getAdminReports(
    status?: string,
  ) {
    const normalizedStatus =
      status === 'DISMISSED' ? 'REJECTED' : status;

    const reports = await this.prisma.report.findMany({
      where: {
        ...(normalizedStatus && {
          status:
            normalizedStatus as any,
        }),
      },
      include: {
        reporter: {
          select: {
            id: true,
            email: true,
            role: true,
            status: true,
            employerProfile: {
              select: {
                companyName: true,
                contactName: true,
              },
            },
            workerProfile: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });

    return Promise.all(
      reports.map((report) => this.enrichAdminReport(report)),
    );
  }

  async getAdminReportById(
    reportId: string,
  ) {
    const report =
      await this.prisma.report.findUnique({
        where: {
          id: reportId,
        },
        include: {
          reporter: {
            select: {
              id: true,
              email: true,
              role: true,
              status: true,
              employerProfile: {
                select: {
                  companyName: true,
                  contactName: true,
                },
              },
              workerProfile: true,
            },
          },
        },
      });

    if (!report) {
      throw new NotFoundException(
        'Không tìm thấy báo cáo',
      );
    }

    return this.enrichAdminReport(report);
  }

  async updateAdminReport(
    reportId: string,
    dto: {
      status: string;
      action?: string;
      resolutionNote?: string;
    },
  ) {
    const report = await this.prisma.report.findUnique({
      where: { id: reportId },
    });

    if (!report) {
      throw new NotFoundException('Không tìm thấy báo cáo');
    }

    const dbStatus =
      dto.status === 'DISMISSED' ? 'REJECTED' : dto.status;

    if (!['OPEN', 'REVIEWING', 'RESOLVED', 'REJECTED'].includes(dbStatus)) {
      throw new BadRequestException('Trạng thái báo cáo không hợp lệ');
    }

    if (dbStatus === 'RESOLVED' && dto.action === 'HIDE_JOB') {
      await this.prisma.job.updateMany({
        where: { id: report.targetId },
        data: { status: 'HIDDEN' },
      });
    }

    const isFinal = dbStatus === 'RESOLVED' || dbStatus === 'REJECTED';

    return this.prisma.report.update({
      where: { id: reportId },
      data: {
        status: dbStatus as any,
        ...(isFinal ? { resolvedAt: new Date() } : {}),
      },
    });
  }

  async startReview(
    reportId: string,
  ) {
    const report =
      await this.prisma.report.findUnique({
        where: {
          id: reportId,
        },
      });

    if (!report) {
      throw new NotFoundException(
        'Không tìm thấy báo cáo',
      );
    }

    if (
      report.status !== 'OPEN'
    ) {
      throw new BadRequestException(
        'Chỉ báo cáo OPEN mới có thể chuyển sang REVIEWING',
      );
    }

    return this.prisma.report.update({
      where: {
        id: reportId,
      },
      data: {
        status:
          'REVIEWING',
      },
    });
  }

  async resolveReport(
    reportId: string,
  ) {
    const report =
      await this.prisma.report.findUnique({
        where: {
          id: reportId,
        },
      });

    if (!report) {
      throw new NotFoundException(
        'Không tìm thấy báo cáo',
      );
    }

    if (
      report.status !== 'REVIEWING'
    ) {
      throw new BadRequestException(
        'Chỉ báo cáo REVIEWING mới có thể RESOLVED',
      );
    }

    return this.prisma.report.update({
      where: {
        id: reportId,
      },
      data: {
        status:
          'RESOLVED',
        resolvedAt:
          new Date(),
      },
    });
  }

  async rejectReport(
    reportId: string,
  ) {
    const report =
      await this.prisma.report.findUnique({
        where: {
          id: reportId,
        },
      });

    if (!report) {
      throw new NotFoundException(
        'Không tìm thấy báo cáo',
      );
    }

    if (
      report.status !== 'REVIEWING'
    ) {
      throw new BadRequestException(
        'Chỉ báo cáo REVIEWING mới có thể REJECTED',
      );
    }

    return this.prisma.report.update({
      where: {
        id: reportId,
      },
      data: {
        status:
          'REJECTED',
        resolvedAt:
          new Date(),
      },
    });
  }
}