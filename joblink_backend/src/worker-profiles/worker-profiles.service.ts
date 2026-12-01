import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
  Optional,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { NotificationsService } from '../notifications/notifications.service.js';

import { UpdateWorkerProfileDto } from './dto/update-worker-profile.dto.js';
import { ToggleAvailableNowDto } from './dto/toggle-available-now.dto.js';
import { RespondJobInvitationDto } from './dto/respond-job-invitation.dto.js';

@Injectable()
export class WorkerProfilesService {
  constructor(
    private readonly prisma: PrismaService,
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
      console.error('WorkerProfile notification failed:', error);
    }
  }

  // =====================================================
  // ENSURE WORKER PROFILE
  // =====================================================

  async ensureProfile(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: {
        id: userId,
      },
      select: {
        id: true,
        role: true,
        status: true,
      },
    });

    if (!user) {
      throw new NotFoundException('Không tìm thấy tài khoản');
    }

    if (user.role !== 'WORKER') {
      throw new ForbiddenException('Chỉ Worker mới có hồ sơ Worker');
    }

    return this.prisma.workerProfile.upsert({
      where: {
        userId,
      },
      update: {},
      create: {
        userId,
      },
    });
  }

  // =====================================================
  // GET PROFILE
  // =====================================================

  async getMyProfile(userId: string) {
    await this.ensureProfile(userId);

    const profile = await this.prisma.workerProfile.findUnique({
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
        workerSkills: {
          include: {
            skill: true,
          },
          orderBy: {
            skill: {
              name: 'asc',
            },
          },
        },
        workerCategories: {
          include: {
            category: true,
          },
          orderBy: {
            category: {
              name: 'asc',
            },
          },
        },
        availabilities: {
          orderBy: {
            dayOfWeek: 'asc',
          },
        },
        cvs: {
          orderBy: {
            uploadedAt: 'desc',
          },
        },
      },
    });

    if (!profile) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.buildProfileResponse(profile);
  }

  // =====================================================
  // TOGGLE AVAILABLE NOW (1-TAP INSTANT WORK)
  // =====================================================

  async toggleAvailableNow(userId: string, dto: ToggleAvailableNowDto) {
    const profile = await this.ensureProfile(userId);
    const availableUntil =
      dto.isAvailableNow && dto.durationHours
        ? new Date(Date.now() + dto.durationHours * 60 * 60 * 1000)
        : null;

    await this.prisma.workerProfile.update({
      where: { id: profile.id },
      data: {
        isAvailableNow: dto.isAvailableNow,
        availableUntil,
      },
    });

    return this.getMyProfile(userId);
  }

  // =====================================================
  // JOB INVITATIONS (WORKER SIDE)
  // =====================================================

  async getMyInvitations(userId: string) {
    const worker = await this.ensureProfile(userId);
    const now = new Date();

    await this.prisma.jobInvitation.updateMany({
      where: {
        workerId: worker.id,
        status: 'PENDING',
        expiresAt: { lte: now },
      },
      data: {
        status: 'EXPIRED',
      },
    });

    return this.prisma.jobInvitation.findMany({
      where: {
        workerId: worker.id,
      },
      include: {
        job: {
          include: {
            category: true,
            jobSkills: {
              include: {
                skill: true,
              },
            },
          },
        },
        employer: {
          select: {
            id: true,
            userId: true,
            companyName: true,
            avatarUrl: true,
            logoUrl: true,
            address: true,
            verificationStatus: true,
            responseRate: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });
  }

  async respondToInvitation(
    userId: string,
    invitationId: string,
    dto: RespondJobInvitationDto,
  ) {
    const worker = await this.ensureProfile(userId);

    const invitation = await this.prisma.jobInvitation.findUnique({
      where: { id: invitationId },
      include: {
        job: true,
        employer: true,
      },
    });

    if (!invitation || invitation.workerId !== worker.id) {
      throw new NotFoundException('Không tìm thấy lời mời nhận việc');
    }

    if (invitation.status !== 'PENDING') {
      throw new BadRequestException('Lời mời này đã được phản hồi hoặc đã đóng');
    }

    const now = new Date();
    if (invitation.expiresAt.getTime() <= now.getTime()) {
      await this.prisma.jobInvitation.update({
        where: { id: invitation.id },
        data: { status: 'EXPIRED' },
      });
      throw new BadRequestException('Lời mời nhận việc này đã hết hạn');
    }

    if (dto.action === 'DECLINE') {
      const declined = await this.prisma.jobInvitation.update({
        where: { id: invitation.id },
        data: {
          status: 'DECLINED',
          respondedAt: now,
        },
      });

      await this.safeNotify({
        userId: invitation.employer.userId,
        title: 'Ứng viên đã từ chối lời mời làm việc',
        content: `${worker.fullName || 'Ứng viên'} chưa thể nhận công việc "${invitation.job.title}".`,
        type: 'JOB_INVITATION_DECLINED',
        referenceType: 'JOB_INVITATION',
        referenceId: invitation.id,
      });

      return {
        invitation: declined,
        application: null,
        conversationId: null,
      };
    }

    if (invitation.job.status !== 'PUBLISHED') {
      throw new BadRequestException(
        'Tin tuyển dụng này đã đóng hoặc không còn nhận người',
      );
    }

    const acceptedResult = await this.prisma.$transaction(async (tx) => {
      const updatedInvitation = await tx.jobInvitation.update({
        where: { id: invitation.id },
        data: {
          status: 'ACCEPTED',
          respondedAt: now,
        },
      });

      const application = await tx.application.upsert({
        where: {
          jobId_workerId: {
            jobId: invitation.jobId,
            workerId: worker.id,
          },
        },
        update: {
          status: 'ACCEPTED',
        },
        create: {
          jobId: invitation.jobId,
          workerId: worker.id,
          status: 'ACCEPTED',
          note: 'Nhận việc qua lời mời trực tiếp từ nhà tuyển dụng',
        },
      });

      const applicantGroup = await tx.conversation.findFirst({
        where: {
          jobId: invitation.jobId,
          type: 'APPLICANT_GROUP',
        },
        select: { id: true },
      });

      if (applicantGroup) {
        await tx.conversationMember.createMany({
          data: [
            {
              conversationId: applicantGroup.id,
              userId: worker.userId,
              memberRole: 'MEMBER',
            },
          ],
          skipDuplicates: true,
        });
      }

      const conversation = await tx.conversation.upsert({
        where: {
          applicationId: application.id,
        },
        update: {},
        create: {
          applicationId: application.id,
          jobId: invitation.jobId,
          createdBy: invitation.employer.userId,
          type: 'PRIVATE',
          name: invitation.job.title,
        },
      });

      await tx.conversationMember.createMany({
        data: [invitation.employer.userId, worker.userId].map(
          (memberUserId) => ({
            conversationId: conversation.id,
            userId: memberUserId,
            memberRole: 'MEMBER' as const,
          }),
        ),
        skipDuplicates: true,
      });

      return {
        invitation: updatedInvitation,
        application,
        conversationId: conversation.id,
      };
    });

    await this.safeNotify({
      userId: invitation.employer.userId,
      title: 'Ứng viên đã nhận lời mời làm việc! 🎉',
      content: `${worker.fullName || 'Ứng viên'} đã đồng ý nhận việc "${invitation.job.title}". Mở chat để gửi thẻ lịch hẹn ngay!`,
      type: 'JOB_INVITATION_ACCEPTED',
      referenceType: 'CONVERSATION',
      referenceId: acceptedResult.conversationId,
    });

    return acceptedResult;
  }

  // =====================================================
  // UPDATE PROFILE
  // =====================================================

  async updateMyProfile(userId: string, dto: UpdateWorkerProfileDto) {
    const profile = await this.ensureProfile(userId);

    const hasLatitude = dto.latitude !== undefined;
    const hasLongitude = dto.longitude !== undefined;

    if (hasLatitude !== hasLongitude) {
      throw new BadRequestException(
        'Phải cập nhật latitude và longitude cùng lúc',
      );
    }

    if (dto.skillIds !== undefined && dto.skillIds.length > 0) {
      const validSkills = await this.prisma.skill.count({
        where: {
          id: {
            in: dto.skillIds,
          },
          status: true,
        },
      });

      if (validSkills !== dto.skillIds.length) {
        throw new BadRequestException(
          'Có kỹ năng không tồn tại hoặc đã bị vô hiệu hóa',
        );
      }
    }

    if (dto.categoryIds !== undefined && dto.categoryIds.length > 0) {
      const validCategories = await this.prisma.category.count({
        where: {
          id: {
            in: dto.categoryIds,
          },
          status: true,
        },
      });

      if (validCategories !== dto.categoryIds.length) {
        throw new BadRequestException(
          'Có lĩnh vực không tồn tại hoặc đã bị vô hiệu hóa',
        );
      }
    }

    if (dto.availabilities !== undefined) {
      for (const availability of dto.availabilities) {
        if (availability.startTime === availability.endTime) {
          throw new BadRequestException(
            'Giờ bắt đầu và giờ kết thúc không được giống nhau',
          );
        }
      }
    }

    await this.prisma.$transaction(async (tx) => {
      const data: any = {};

      if (dto.fullName !== undefined) {
        data.fullName = this.normalizeText(dto.fullName);
      }

      if (dto.phone !== undefined) {
        data.phone = this.normalizeText(dto.phone);
      }

      if (dto.bio !== undefined) {
        data.bio = this.normalizeText(dto.bio);
      }

      if (dto.searchArea !== undefined) {
        data.searchArea = this.normalizeText(dto.searchArea);
      }

      if (dto.latitude !== undefined) {
        data.latitude = dto.latitude;
      }

      if (dto.longitude !== undefined) {
        data.longitude = dto.longitude;
      }

      if (dto.maxDistanceKm !== undefined) {
        data.maxDistanceKm = dto.maxDistanceKm;
      }

      if (dto.preferredMinSalary !== undefined) {
        data.preferredMinSalary = dto.preferredMinSalary;
      }

      if (dto.preferredSalaryType !== undefined) {
        data.preferredSalaryType = dto.preferredSalaryType;
      }

      if (Object.keys(data).length > 0) {
        await tx.workerProfile.update({
          where: {
            id: profile.id,
          },
          data,
        });
      }

      if (dto.skillIds !== undefined) {
        await tx.workerSkill.deleteMany({
          where: {
            workerId: profile.id,
          },
        });

        if (dto.skillIds.length > 0) {
          await tx.workerSkill.createMany({
            data: dto.skillIds.map((skillId) => ({
              workerId: profile.id,
              skillId,
            })),
          });
        }
      }

      if (dto.categoryIds !== undefined) {
        await tx.workerCategory.deleteMany({
          where: {
            workerId: profile.id,
          },
        });

        if (dto.categoryIds.length > 0) {
          await tx.workerCategory.createMany({
            data: dto.categoryIds.map((categoryId) => ({
              workerId: profile.id,
              categoryId,
            })),
          });
        }
      }

      if (dto.availabilities !== undefined) {
        await tx.workerAvailability.deleteMany({
          where: {
            workerId: profile.id,
          },
        });

        if (dto.availabilities.length > 0) {
          await tx.workerAvailability.createMany({
            data: dto.availabilities.map((item) => ({
              workerId: profile.id,
              dayOfWeek: item.dayOfWeek,
              startTime: this.timeToDate(item.startTime),
              endTime: this.timeToDate(item.endTime),
            })),
          });
        }
      }
    });

    return this.getMyProfile(userId);
  }

  // =====================================================
  // AI PROFILE STATUS & RESPONSE BUILDER
  // =====================================================

  private buildProfileResponse(profile: any) {
    const skills = profile.workerSkills.map((item: any) => ({
      id: item.skill.id,
      name: item.skill.name,
    }));

    const categories = profile.workerCategories.map((item: any) => ({
      id: item.category.id,
      name: item.category.name,
    }));

    const availabilities = profile.availabilities.map((item: any) => ({
      id: item.id,
      dayOfWeek: item.dayOfWeek,
      startTime: this.formatTime(item.startTime),
      endTime: this.formatTime(item.endTime),
    }));

    const missingRequiredFields: string[] = [];

    if (skills.length === 0) {
      missingRequiredFields.push('SKILLS');
    }

    if (categories.length === 0) {
      missingRequiredFields.push('CATEGORIES');
    }

    if (availabilities.length === 0) {
      missingRequiredFields.push('AVAILABILITY');
    }

    const missingOptionalFields: string[] = [];

    const hasCoordinates =
      profile.latitude !== null && profile.longitude !== null;

    const hasSearchArea =
      profile.searchArea !== null && profile.searchArea.trim().length > 0;

    const hasLocation = hasCoordinates || hasSearchArea;

    if (!hasLocation) {
      missingOptionalFields.push('LOCATION');
    }

    const hasSalaryPreference =
      profile.preferredMinSalary !== null &&
      profile.preferredSalaryType !== null;

    if (!hasSalaryPreference) {
      missingOptionalFields.push('SALARY');
    }

    const ready = missingRequiredFields.length === 0;
    const totalAiSections = 5;
    const missingAllFields = [
      ...missingRequiredFields,
      ...missingOptionalFields,
    ];
    const completed = totalAiSections - missingAllFields.length;
    const completionPercent = Math.round((completed / totalAiSections) * 100);

    const isExpired =
      Boolean(profile.isAvailableNow) &&
      profile.availableUntil !== null &&
      new Date(profile.availableUntil).getTime() <= Date.now();
    const effectiveAvailableNow =
      Boolean(profile.isAvailableNow) && !isExpired;

    return {
      id: profile.id,
      userId: profile.userId,
      email: profile.user.email,
      fullName: profile.fullName,
      phone: profile.phone,
      avatarUrl: profile.avatarUrl ?? null,
      bio: profile.bio,
      searchArea: profile.searchArea,
      latitude: profile.latitude === null ? null : Number(profile.latitude),
      longitude:
        profile.longitude === null ? null : Number(profile.longitude),
      preferredMinSalary:
        profile.preferredMinSalary === null
          ? null
          : Number(profile.preferredMinSalary),
      preferredSalaryType: profile.preferredSalaryType,
      maxDistanceKm: profile.maxDistanceKm,
      isAvailableNow: effectiveAvailableNow,
      availableUntil: effectiveAvailableNow ? profile.availableUntil : null,
      reliabilityScore: Number(profile.reliabilityScore ?? 100),
      completedAppointments: profile.completedAppointments ?? 0,
      noShowCount: profile.noShowCount ?? 0,
      isPhoneVerified: Boolean(profile.isPhoneVerified),
      skills,
      categories,
      availabilities,
      cvs: profile.cvs,
      aiProfile: {
        ready,
        completionPercent,
        missingFields: missingRequiredFields,
        missingRequiredFields,
        missingOptionalFields,
      },
      createdAt: profile.createdAt,
      updatedAt: profile.updatedAt,
    };
  }

  // =====================================================
  // HELPERS
  // =====================================================

  private normalizeText(value: string | null) {
    if (value === null) {
      return null;
    }

    const trimmed = value.trim();

    return trimmed.length === 0 ? null : trimmed;
  }

  private timeToDate(value: string) {
    return new Date(`1970-01-01T${value}:00.000Z`);
  }

  private formatTime(value: Date) {
    const hours = value.getUTCHours().toString().padStart(2, '0');
    const minutes = value.getUTCMinutes().toString().padStart(2, '0');

    return `${hours}:${minutes}`;
  }
}