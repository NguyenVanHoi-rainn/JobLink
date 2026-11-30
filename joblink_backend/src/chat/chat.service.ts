import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { RespondAppointmentDto } from './dto/respond-appointment.dto.js';
import { CreatePrivateConversationDto } from './dto/create-private-conversation.dto.js';
import { MessageTypeDto, SendMessageDto } from './dto/send-message.dto.js';
import { CreateSelectedGroupDto } from './dto/create-selected-group.dto.js';
import { AddSelectedGroupMembersDto } from './dto/add-selected-group-members.dto.js';
import { UpdateConversationSettingsDto } from './dto/update-conversation-settings.dto.js';
import { ReportConversationDto } from './dto/report-conversation.dto.js';
import { OpenDirectConversationDto } from './dto/open-direct-conversation.dto.js';
import { NotificationsService } from '../notifications/notifications.service.js';

type SelectedGroupInput =
  | CreateSelectedGroupDto
  | {
      groupName?: string;
      workerUserIds: string[];
    };

export interface QuickChatTemplate {
  id: string;
  label: string;
  text: string;
  category: 'GREETING' | 'SCHEDULE' | 'CONFIRM' | 'INFO';
}

@Injectable()
export class ChatService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notificationsService: NotificationsService,
  ) {}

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

  private async getEmployerJob(userId: string, jobId: string) {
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

    return {
      employer,
      job,
    };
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
      console.error('Chat notification failed:', error);
    }
  }

  async assertMember(userId: string, conversationId: string) {
    const member = await this.prisma.conversationMember.findFirst({
      where: {
        conversationId,
        userId,
      },
    });

    if (!member) {
      throw new ForbiddenException('Bạn không thuộc cuộc trò chuyện này');
    }

    return member;
  }

  async getConversationIdsForUser(userId: string) {
    const memberships = await this.prisma.conversationMember.findMany({
      where: {
        userId,
      },
      select: {
        conversationId: true,
      },
    });

    return memberships.map((item) => item.conversationId);
  }

  private async checkRecruitmentRelationship(
    userId: string,
    targetUserId: string,
  ) {
    const user = await this.prisma.user.findUnique({
      where: { id: userId },
    });

    const target = await this.prisma.user.findUnique({
      where: { id: targetUserId },
    });

    if (!user || !target) {
      throw new NotFoundException('Không tìm thấy người dùng');
    }

    if (user.status !== 'ACTIVE' || target.status !== 'ACTIVE') {
      throw new BadRequestException('Tài khoản không hoạt động');
    }

    const validPair =
      (user.role === 'WORKER' && target.role === 'EMPLOYER') ||
      (user.role === 'EMPLOYER' && target.role === 'WORKER');

    if (!validPair) {
      throw new BadRequestException(
        'Chat riêng chỉ áp dụng giữa Worker và Employer',
      );
    }

    let workerUserId: string;
    let employerUserId: string;

    if (user.role === 'WORKER') {
      workerUserId = userId;
      employerUserId = targetUserId;
    } else {
      workerUserId = targetUserId;
      employerUserId = userId;
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: {
        userId: workerUserId,
      },
    });

    const employer = await this.prisma.employerProfile.findUnique({
      where: {
        userId: employerUserId,
      },
    });

    if (!worker || !employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker hoặc Employer');
    }

    const employerJobs = await this.prisma.job.findMany({
      where: {
        employerId: employer.id,
      },
      select: {
        id: true,
      },
    });

    const jobIds = employerJobs.map((job) => job.id);

    if (jobIds.length === 0) {
      throw new ForbiddenException(
        'Worker và Employer chưa có quan hệ tuyển dụng',
      );
    }

    const application = await this.prisma.application.findFirst({
      where: {
        workerId: worker.id,
        jobId: {
          in: jobIds,
        },
      },
    });

    if (!application) {
      throw new ForbiddenException(
        'Worker cần ứng tuyển công việc của Employer trước khi chat',
      );
    }
  }

  private async getChatUserInfo(userId: string) {
    const user = await this.prisma.user.findUnique({
      where: {
        id: userId,
      },
      select: {
        id: true,
        email: true,
        role: true,
      },
    });

    if (!user) {
      return {
        userId,
        role: 'UNKNOWN',
        displayName: 'Người dùng',
        companyName: null,
        avatarUrl: null,
      };
    }

    if (user.role === 'WORKER') {
      const worker = await this.prisma.workerProfile.findUnique({
        where: {
          userId,
        },
        select: {
          fullName: true,
          avatarUrl: true,
        },
      });

      return {
        userId: user.id,
        role: user.role,
        displayName: worker?.fullName ?? user.email,
        companyName: null,
        avatarUrl: worker?.avatarUrl ?? null,
      };
    }

    if (user.role === 'EMPLOYER') {
      const employer = await this.prisma.employerProfile.findUnique({
        where: {
          userId,
        },
        select: {
          companyName: true,
          avatarUrl: true,
        },
      });

      return {
        userId: user.id,
        role: user.role,
        displayName: employer?.companyName ?? user.email,
        companyName: employer?.companyName ?? null,
        avatarUrl: employer?.avatarUrl ?? null,
      };
    }

    return {
      userId: user.id,
      role: user.role,
      displayName: user.email,
      companyName: null,
      avatarUrl: null,
    };
  }

  /**
   * Đảm bảo giữa 2 người dùng chỉ tồn tại duy nhất 1 cuộc trò chuyện PRIVATE.
   * Nếu trước đó đã có nhiều phòng PRIVATE trùng nhau (do tách theo từng jobId),
   * toàn bộ tin nhắn và trạng thái thành viên sẽ được gộp về phòng có hoạt động gần nhất.
   */
  private async findOrCreateMergedPrivateConversation(
    userAId: string,
    userBId: string,
    options?: {
      createdBy?: string;
      applicationId?: string;
      jobId?: string;
      jobTitle?: string;
      unhideForUserId?: string;
      announceNewContext?: boolean;
    },
  ) {
    return this.prisma.$transaction(async (tx) => {
      const candidates = await tx.conversation.findMany({
        where: {
          type: 'PRIVATE',
          AND: [
            { members: { some: { userId: userAId } } },
            { members: { some: { userId: userBId } } },
          ],
        },
        include: {
          members: true,
          messages: {
            orderBy: { sentAt: 'desc' },
            take: 1,
            select: { sentAt: true },
          },
        },
        orderBy: { createdAt: 'desc' },
      });

      if (candidates.length === 0) {
        const created = await tx.conversation.create({
          data: {
            createdBy: options?.createdBy ?? userAId,
            type: 'PRIVATE',
            applicationId: options?.applicationId ?? null,
            jobId: options?.jobId ?? null,
            name: options?.jobTitle ?? null,
          },
        });

        await tx.conversationMember.createMany({
          data: [userAId, userBId].map((memberUserId) => ({
            conversationId: created.id,
            userId: memberUserId,
            memberRole: 'MEMBER' as const,
          })),
          skipDuplicates: true,
        });

        return created;
      }

      const sorted = [...candidates].sort((a, b) => {
        const aTime = (a.messages[0]?.sentAt ?? a.createdAt).getTime();
        const bTime = (b.messages[0]?.sentAt ?? b.createdAt).getTime();
        return bTime - aTime;
      });

      const primary = sorted[0];
      const duplicates = sorted.slice(1);

      for (const dup of duplicates) {
        await tx.message.updateMany({
          where: { conversationId: dup.id },
          data: { conversationId: primary.id },
        });

        for (const memberUserId of [userAId, userBId]) {
          const primaryMember = primary.members.find(
            (m) => m.userId === memberUserId,
          );
          const dupMember = dup.members.find((m) => m.userId === memberUserId);

          if (primaryMember && dupMember) {
            const latestReadAt =
              primaryMember.lastReadAt > dupMember.lastReadAt
                ? primaryMember.lastReadAt
                : dupMember.lastReadAt;

            await tx.conversationMember.update({
              where: {
                conversationId_userId: {
                  conversationId: primary.id,
                  userId: memberUserId,
                },
              },
              data: {
                lastReadAt: latestReadAt,
                isPinned: primaryMember.isPinned || dupMember.isPinned,
                isMuted: primaryMember.isMuted && dupMember.isMuted,
                isHidden: primaryMember.isHidden && dupMember.isHidden,
                markedUnread:
                  primaryMember.markedUnread || dupMember.markedUnread,
                deletedAt:
                  primaryMember.deletedAt && dupMember.deletedAt
                    ? primaryMember.deletedAt > dupMember.deletedAt
                      ? primaryMember.deletedAt
                      : dupMember.deletedAt
                    : null,
              },
            });
          } else if (!primaryMember && dupMember) {
            await tx.conversationMember.create({
              data: {
                conversationId: primary.id,
                userId: memberUserId,
                memberRole: dupMember.memberRole,
                lastReadAt: dupMember.lastReadAt,
                isPinned: dupMember.isPinned,
                isMuted: dupMember.isMuted,
                isHidden: dupMember.isHidden,
                markedUnread: dupMember.markedUnread,
                deletedAt: dupMember.deletedAt,
              },
            });
          }
        }

        await tx.conversationMember.deleteMany({
          where: { conversationId: dup.id },
        });
        await tx.conversation.delete({
          where: { id: dup.id },
        });
      }

      for (const memberUserId of [userAId, userBId]) {
        const shouldUnhide = options?.unhideForUserId === memberUserId;
        await tx.conversationMember.upsert({
          where: {
            conversationId_userId: {
              conversationId: primary.id,
              userId: memberUserId,
            },
          },
          update: shouldUnhide
            ? {
                deletedAt: null,
                isHidden: false,
              }
            : {},
          create: {
            conversationId: primary.id,
            userId: memberUserId,
            memberRole: 'MEMBER',
          },
        });
      }

      const fallbackJobSource =
        sorted.find((c) => c.jobId != null) ?? primary;
      const nextApplicationId =
        options?.applicationId ??
        primary.applicationId ??
        fallbackJobSource.applicationId;
      const nextJobId =
        options?.jobId ?? primary.jobId ?? fallbackJobSource.jobId;
      const nextName =
        options?.jobTitle ?? primary.name ?? fallbackJobSource.name;

      const contextChanged =
        Boolean(options?.applicationId) &&
        primary.applicationId !== options?.applicationId;

      const updatedPrimary = await tx.conversation.update({
        where: { id: primary.id },
        data: {
          applicationId: nextApplicationId,
          jobId: nextJobId,
          name: nextName,
        },
      });

      if (
        contextChanged &&
        options?.announceNewContext &&
        options?.jobTitle &&
        options?.createdBy
      ) {
        await tx.message.create({
          data: {
            conversationId: primary.id,
            senderId: options.createdBy,
            messageType: 'TEXT',
            content: `📋 Trao đổi về công việc: ${options.jobTitle}`,
          },
        });
      }

      return updatedPrimary;
    });
  }

  async createPrivateConversation(
    userId: string,
    dto: CreatePrivateConversationDto,
  ) {
    if (userId === dto.targetUserId) {
      throw new BadRequestException('Không thể tự chat với chính mình');
    }

    await this.checkRecruitmentRelationship(userId, dto.targetUserId);

    return this.findOrCreateMergedPrivateConversation(
      userId,
      dto.targetUserId,
      {
        createdBy: userId,
        unhideForUserId: userId,
      },
    );
  }

  async createApplicationConversation(userId: string, applicationId: string) {
    const application = await this.prisma.application.findUnique({
      where: { id: applicationId },
      select: {
        id: true,
        jobId: true,
        worker: {
          select: {
            userId: true,
            user: { select: { status: true } },
          },
        },
        job: {
          select: {
            title: true,
            employer: {
              select: {
                userId: true,
                user: { select: { status: true } },
              },
            },
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    const workerUserId = application.worker.userId;
    const employerUserId = application.job.employer.userId;

    if (
      application.worker.user.status !== 'ACTIVE' ||
      application.job.employer.user.status !== 'ACTIVE'
    ) {
      throw new BadRequestException('Tài khoản không hoạt động');
    }

    if (userId !== workerUserId && userId !== employerUserId) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    const conversation = await this.findOrCreateMergedPrivateConversation(
      workerUserId,
      employerUserId,
      {
        createdBy: userId,
        applicationId: application.id,
        jobId: application.jobId,
        jobTitle: application.job.title,
        unhideForUserId: userId,
        announceNewContext: true,
      },
    );

    return this.getConversationDetails(userId, conversation.id);
  }

  async getConversationDetails(userId: string, conversationId: string) {
    const conversation = await this.prisma.conversation.findFirst({
      where: {
        id: conversationId,
        members: { some: { userId } },
      },
      include: {
        members: true,
        job: {
          select: {
            id: true,
            title: true,
            location: true,
            employer: {
              select: {
                address: true,
              },
            },
          },
        },
      },
    });

    if (!conversation) {
      throw new NotFoundException('Không tìm thấy cuộc trò chuyện');
    }

    const members = await Promise.all(
      conversation.members.map(async (member) => ({
        ...member,
        ...(await this.getChatUserInfo(member.userId)),
      })),
    );
    const otherMember = members.find((member) => member.userId !== userId);
    const lastMessage = await this.prisma.message.findFirst({
      where: { conversationId },
      orderBy: { sentAt: 'desc' },
      include: {
        appointment: true,
        reactions: {
          select: { userId: true, emoji: true },
        },
      },
    });
    const myMembership = conversation.members.find(
      (member) => member.userId === userId,
    );
    const rawUnreadCount = myMembership
      ? await this.prisma.message.count({
          where: {
            conversationId,
            senderId: { not: userId },
            sentAt: { gt: myMembership.lastReadAt },
          },
        })
      : 0;
    const unreadCount =
      rawUnreadCount > 0 ? rawUnreadCount : myMembership?.markedUnread ? 1 : 0;

    const lastMessageWithSender = lastMessage
      ? {
          ...lastMessage,
          sender: await this.getChatUserInfo(lastMessage.senderId),
        }
      : null;

    let displayName = conversation.name ?? 'Cuộc trò chuyện';
    let subtitle = 'Tin nhắn';

    if (conversation.type === 'PRIVATE') {
      displayName = otherMember?.displayName ?? 'Người dùng';
      subtitle =
        otherMember?.role === 'EMPLOYER' ? 'Nhà tuyển dụng' : 'Ứng viên';
    } else if (conversation.type === 'APPLICANT_GROUP') {
      displayName = conversation.name ?? 'Nhóm ứng viên';
      subtitle = 'Thông báo tuyển dụng';
    } else if (conversation.type === 'SELECTED_GROUP') {
      displayName = conversation.name ?? 'Nhóm làm việc';
      subtitle = 'Nhóm được chọn';
    }

    let defaultJobTitle = conversation.job?.title ?? conversation.name ?? null;
    let defaultAppointmentLocation =
      conversation.job?.location?.trim() ||
      conversation.job?.employer?.address?.trim() ||
      null;

    if (
      !defaultAppointmentLocation &&
      conversation.type === 'PRIVATE' &&
      otherMember
    ) {
      const employerUserId =
        otherMember.role === 'EMPLOYER' ? otherMember.userId : userId;
      const workerUserId =
        otherMember.role === 'WORKER' ? otherMember.userId : userId;

      const latestApp = await this.prisma.application.findFirst({
        where: {
          worker: { userId: workerUserId },
          job: { employer: { userId: employerUserId } },
          status: { notIn: ['WITHDRAWN', 'REJECTED'] },
        },
        include: {
          job: {
            select: {
              title: true,
              location: true,
              employer: { select: { address: true } },
            },
          },
        },
        orderBy: { appliedAt: 'desc' },
      });

      if (latestApp) {
        defaultJobTitle = defaultJobTitle ?? latestApp.job.title;
        defaultAppointmentLocation =
          latestApp.job.location?.trim() ||
          latestApp.job.employer.address?.trim() ||
          null;
      }
    }

    return {
      ...conversation,
      displayName,
      subtitle,
      jobTitle: defaultJobTitle,
      defaultAppointmentLocation,
      members,
      lastMessage: lastMessageWithSender,
      unreadCount,
      isPinned: myMembership?.isPinned ?? false,
      isMuted: myMembership?.isMuted ?? false,
      isHidden: myMembership?.isHidden ?? false,
      markedUnread: myMembership?.markedUnread ?? false,
    };
  }

  async getQuickChatTemplates(
    userId: string,
    conversationId: string,
  ): Promise<{ templates: QuickChatTemplate[] }> {
    await this.assertMember(userId, conversationId);

    const [user, conversation] = await Promise.all([
      this.prisma.user.findUnique({
        where: { id: userId },
        select: { id: true, role: true },
      }),
      this.prisma.conversation.findUnique({
        where: { id: conversationId },
      }),
    ]);

    if (!user || !conversation) {
      throw new NotFoundException('Không tìm thấy cuộc trò chuyện');
    }

    const job = conversation.jobId
      ? await this.prisma.job.findUnique({
          where: { id: conversation.jobId },
          select: {
            id: true,
            title: true,
            employer: {
              select: {
                companyName: true,
                address: true,
              },
            },
          },
        })
      : null;

    const appointment = conversation.applicationId
      ? await this.prisma.workAppointment.findUnique({
          where: { applicationId: conversation.applicationId },
          select: {
            id: true,
            status: true,
            location: true,
          },
        })
      : null;

    const jobTitle = job?.title ?? conversation.name ?? 'công việc này';
    const workAddress =
      appointment?.location ?? job?.employer?.address ?? null;

    if (conversation.type === 'APPLICANT_GROUP') {
      return {
        templates: [
          {
            id: 'group-announce-shift',
            label: 'Thông báo lịch phỏng vấn / nhận ca',
            text: `Chào các bạn ứng viên "${jobTitle}", bên mình đang sắp xếp lịch trao đổi và nhận việc. Các bạn kiểm tra tin nhắn riêng để chốt ca nhé!`,
            category: 'SCHEDULE',
          },
          {
            id: 'group-urgent-call',
            label: 'Hỏi ai đi làm được ngay hôm nay',
            text: `Hiện tại "${jobTitle}" đang cần người nhận ca sớm. Bạn nào có thể đi làm ngay vui lòng phản hồi lại giúp mình nhé!`,
            category: 'CONFIRM',
          },
          {
            id: 'group-location-note',
            label: 'Gửi hướng dẫn địa điểm làm việc',
            text: workAddress
              ? `Địa điểm làm việc của "${jobTitle}" tại: ${workAddress}. Các bạn đến trước 10 phút để nhận hướng dẫn nhé.`
              : `Các bạn lưu ý đến trước giờ làm 10 phút và mang theo giấy tờ tùy thân để nhận hướng dẫn công việc nhé.`,
            category: 'INFO',
          },
        ],
      };
    }

    if (conversation.type === 'SELECTED_GROUP') {
      if (user.role === 'EMPLOYER') {
        return {
          templates: [
            {
              id: 'selected-checkin',
              label: 'Điểm danh trước ca làm',
              text: `Chào cả nhóm, mọi người xác nhận giúp mình giờ có mặt cho ca "${jobTitle}" nhé!`,
              category: 'SCHEDULE',
            },
            {
              id: 'selected-address',
              label: 'Nhắc địa chỉ & trang phục',
              text: workAddress
                ? `Nhắc lịch cả nhóm: Địa điểm làm việc tại ${workAddress}. Mọi người mặc trang phục gọn gàng, lịch sự và đến đúng giờ nhé.`
                : `Nhắc lịch cả nhóm: Mọi người mặc trang phục gọn gàng, lịch sự và đến trước giờ làm 10 phút nhé.`,
              category: 'INFO',
            },
          ],
        };
      }

      return {
        templates: [
          {
            id: 'worker-group-ready',
            label: 'Xác nhận đã sẵn sàng',
            text: `Em đã nắm rõ lịch làm "${jobTitle}" và sẵn sàng có mặt đúng giờ ạ!`,
            category: 'CONFIRM',
          },
          {
            id: 'worker-group-arrived',
            label: 'Báo đã tới điểm làm việc',
            text: `Em đã có mặt tại điểm làm việc rồi ạ.`,
            category: 'SCHEDULE',
          },
        ],
      };
    }

    // PRIVATE 1-1
    if (user.role === 'EMPLOYER') {
      const templates: QuickChatTemplate[] = [
        {
          id: 'emp-available-check',
          label: 'Hỏi lịch rảnh đi làm ngay',
          text: `Chào bạn, mình đã xem hồ sơ ứng tuyển "${jobTitle}". Bạn có thể bắt đầu đi làm từ hôm nay hoặc ngày mai không?`,
          category: 'GREETING',
        },
        {
          id: 'emp-send-address',
          label: 'Gửi địa chỉ & thời gian ca làm',
          text: workAddress
            ? `Mời bạn đến trao đổi và nhận việc "${jobTitle}" tại ${workAddress}. Bạn cho mình xin khung giờ bạn tiện ghé qua nhé!`
            : `Mời bạn trao đổi nhanh về ca làm "${jobTitle}". Bạn cho mình xin khung giờ bạn có thể nhận việc nhé!`,
          category: 'SCHEDULE',
        },
        {
          id: 'emp-confirm-hire',
          label: 'Chốt nhận việc & gửi thẻ hẹn',
          text: `Hồ sơ của bạn rất phù hợp với "${jobTitle}". Mình sẽ gửi thẻ lịch hẹn ngay bây giờ, bạn bấm Xác nhận giúp mình nhé!`,
          category: 'CONFIRM',
        },
        {
          id: 'emp-ask-exp',
          label: 'Hỏi nhanh kinh nghiệm liên quan',
          text: `Bạn đã từng làm công việc tương tự "${jobTitle}" chưa? Chia sẻ ngắn gọn giúp mình nhé.`,
          category: 'INFO',
        },
      ];

      return { templates };
    }

    // WORKER in PRIVATE 1-1
    const templates: QuickChatTemplate[] = [
      {
        id: 'wrk-ready-now',
        label: 'Em sẵn sàng đi làm ngay ạ!',
        text: `Em chào anh/chị, em vừa ứng tuyển "${jobTitle}". Hiện em đang rảnh và có thể đi làm ngay ạ!`,
        category: 'GREETING',
      },
      {
        id: 'wrk-ask-shift',
        label: 'Hỏi thời gian & địa điểm nhận ca',
        text: `Anh/chị cho em hỏi thời gian cụ thể và địa điểm nhận ca của "${jobTitle}" để em sắp xếp qua đúng giờ ạ?`,
        category: 'SCHEDULE',
      },
      {
        id: 'wrk-confirm-attendance',
        label: 'Xác nhận tham gia đúng giờ',
        text:
          appointment?.status === 'PENDING'
            ? `Em đã nhận được thẻ lịch hẹn và xác nhận tham gia "${jobTitle}" đúng giờ ạ!`
            : `Em xác nhận có thể đáp ứng đầy đủ lịch làm của "${jobTitle}" và sẽ có mặt đúng giờ ạ!`,
        category: 'CONFIRM',
      },
      {
        id: 'wrk-ask-prep',
        label: 'Hỏi giấy tờ / trang phục cần chuẩn bị',
        text: `Khi đến nhận việc "${jobTitle}" em cần mang theo giấy tờ hoặc chuẩn bị trang phục gì không ạ?`,
        category: 'INFO',
      },
    ];

    return { templates };
  }

  async getMyConversations(userId: string) {
    // Tự động dọn và gộp các phòng PRIVATE trùng cặp người dùng (nếu có từ dữ liệu cũ)
    const privateConvs = await this.prisma.conversation.findMany({
      where: {
        type: 'PRIVATE',
        members: { some: { userId } },
      },
      select: {
        id: true,
        members: { select: { userId: true } },
      },
    });

    const otherUserCounts = new Map<string, number>();
    for (const conv of privateConvs) {
      const other = conv.members.find((m) => m.userId !== userId);
      if (other) {
        otherUserCounts.set(
          other.userId,
          (otherUserCounts.get(other.userId) ?? 0) + 1,
        );
      }
    }

    for (const [otherUserId, count] of otherUserCounts.entries()) {
      if (count > 1) {
        await this.findOrCreateMergedPrivateConversation(userId, otherUserId);
      }
    }

    const myActiveMemberships = await this.prisma.conversationMember.findMany({
      where: {
        userId,
        deletedAt: null,
      },
      select: {
        conversationId: true,
        lastReadAt: true,
        isPinned: true,
        isMuted: true,
        isHidden: true,
        markedUnread: true,
      },
    });

    if (myActiveMemberships.length === 0) {
      return [];
    }

    const membershipMap = new Map(
      myActiveMemberships.map((m) => [m.conversationId, m]),
    );
    const ids = myActiveMemberships.map((m) => m.conversationId);

    const conversations = await this.prisma.conversation.findMany({
      where: {
        id: {
          in: ids,
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });

    const enrichedConversations = await Promise.all(
      conversations.map(async (conversation) => {
        const members = await this.prisma.conversationMember.findMany({
          where: {
            conversationId: conversation.id,
          },
          select: {
            userId: true,
            memberRole: true,
            joinedAt: true,
            lastReadAt: true,
          },
        });

        const myMembership = membershipMap.get(conversation.id);
        const enrichedMembers = await Promise.all(
          members.map(async (member) => ({
            ...member,
            ...(await this.getChatUserInfo(member.userId)),
          })),
        );

        const lastMessage = await this.prisma.message.findFirst({
          where: {
            conversationId: conversation.id,
          },
          orderBy: {
            sentAt: 'desc',
          },
          include: {
            appointment: true,
          },
        });

        const rawUnreadCount = myMembership
          ? await this.prisma.message.count({
              where: {
                conversationId: conversation.id,
                senderId: {
                  not: userId,
                },
                sentAt: {
                  gt: myMembership.lastReadAt,
                },
              },
            })
          : 0;

        const unreadCount =
          rawUnreadCount > 0
            ? rawUnreadCount
            : myMembership?.markedUnread
              ? 1
              : 0;

        const job = conversation.jobId
          ? await this.prisma.job.findUnique({
              where: {
                id: conversation.jobId,
              },
              select: {
                id: true,
                title: true,
              },
            })
          : null;

        const otherMember = enrichedMembers.find(
          (member) => member.userId !== userId,
        );

        let displayName = conversation.name ?? 'Cuộc trò chuyện';
        let subtitle = 'Tin nhắn';

        if (conversation.type === 'PRIVATE') {
          displayName = otherMember?.displayName ?? 'Người dùng';
          subtitle =
            otherMember?.role === 'EMPLOYER' ? 'Nhà tuyển dụng' : 'Ứng viên';
        } else if (conversation.type === 'APPLICANT_GROUP') {
          displayName = conversation.name ?? 'Nhóm ứng viên';
          subtitle = 'Thông báo tuyển dụng';
        } else if (conversation.type === 'SELECTED_GROUP') {
          displayName = conversation.name ?? 'Nhóm làm việc';
          subtitle = 'Nhóm được chọn';
        }

        const lastMessageWithSender = lastMessage
          ? {
              ...lastMessage,
              sender: await this.getChatUserInfo(lastMessage.senderId),
            }
          : null;

        return {
          ...conversation,
          displayName,
          subtitle,
          jobTitle: job?.title ?? null,
          members: enrichedMembers,
          lastMessage: lastMessageWithSender,
          unreadCount,
          isPinned: myMembership?.isPinned ?? false,
          isMuted: myMembership?.isMuted ?? false,
          isHidden: myMembership?.isHidden ?? false,
          markedUnread: myMembership?.markedUnread ?? false,
        };
      }),
    );

    return enrichedConversations.sort((first, second) => {
      if (first.isPinned !== second.isPinned) {
        return first.isPinned ? -1 : 1;
      }
      const firstActivity = first.lastMessage?.sentAt ?? first.createdAt;
      const secondActivity = second.lastMessage?.sentAt ?? second.createdAt;

      return secondActivity.getTime() - firstActivity.getTime();
    });
  }

  async getMessages(
    userId: string,
    conversationId: string,
    page = 1,
    limit = 50,
  ) {
    await this.assertMember(userId, conversationId);

    const skip = (page - 1) * limit;

    const messages = await this.prisma.message.findMany({
      where: {
        conversationId,
      },
      orderBy: {
        sentAt: 'desc',
      },
      skip,
      take: limit,
      include: {
        appointment: true,
        reactions: {
          select: { userId: true, emoji: true },
        },
      },
    });

    const total = await this.prisma.message.count({
      where: {
        conversationId,
      },
    });

    const orderedMessages = messages.reverse();

    const senderIds = [
      ...new Set(orderedMessages.map((message) => message.senderId)),
    ];

    const senderEntries = await Promise.all(
      senderIds.map(
        async (senderId) =>
          [senderId, await this.getChatUserInfo(senderId)] as const,
      ),
    );

    const senderMap = new Map(senderEntries);

    return {
      page,
      limit,
      total,
      totalPages: Math.ceil(total / limit),
      items: orderedMessages.map((message) => ({
        ...message,
        sender: senderMap.get(message.senderId) ?? null,
      })),
    };
  }

  async editMessage(
    userId: string,
    conversationId: string,
    messageId: string,
    content: string,
  ) {
    await this.assertMember(userId, conversationId);

    const message = await this.prisma.message.findFirst({
      where: { id: messageId, conversationId },
    });

    if (!message) {
      throw new NotFoundException('Không tìm thấy tin nhắn');
    }

    if (message.senderId !== userId) {
      throw new ForbiddenException('Bạn chỉ có thể sửa tin nhắn của mình');
    }

    if (message.messageType !== 'TEXT' || message.recalledAt) {
      throw new BadRequestException('Tin nhắn này không thể chỉnh sửa');
    }

    const trimmedContent = content.trim();
    if (!trimmedContent) {
      throw new BadRequestException('Tin nhắn không được để trống');
    }

    const updated = await this.prisma.message.update({
      where: { id: messageId },
      data: {
        content: trimmedContent,
        editedAt: new Date(),
      },
      include: {
        appointment: true,
        reactions: {
          select: { userId: true, emoji: true },
        },
      },
    });

    return {
      ...updated,
      sender: await this.getChatUserInfo(userId),
    };
  }

  async recallMessage(
    userId: string,
    conversationId: string,
    messageId: string,
  ) {
    await this.assertMember(userId, conversationId);

    const message = await this.prisma.message.findFirst({
      where: { id: messageId, conversationId },
    });

    if (!message) {
      throw new NotFoundException('Không tìm thấy tin nhắn');
    }

    if (message.senderId !== userId) {
      throw new ForbiddenException('Bạn chỉ có thể thu hồi tin nhắn của mình');
    }

    if (message.recalledAt) {
      return {
        ...message,
        sender: await this.getChatUserInfo(userId),
      };
    }

    const updated = await this.prisma.message.update({
      where: { id: messageId },
      data: {
        content: null,
        fileUrl: null,
        recalledAt: new Date(),
      },
      include: {
        appointment: true,
        reactions: {
          select: { userId: true, emoji: true },
        },
      },
    });

    return {
      ...updated,
      sender: await this.getChatUserInfo(userId),
    };
  }

  async toggleMessageReaction(
    userId: string,
    conversationId: string,
    messageId: string,
    emoji: string,
  ) {
    await this.assertMember(userId, conversationId);

    const message = await this.prisma.message.findFirst({
      where: { id: messageId, conversationId },
      select: { id: true, recalledAt: true },
    });

    if (!message) {
      throw new NotFoundException('Không tìm thấy tin nhắn');
    }

    if (message.recalledAt) {
      throw new BadRequestException(
        'Không thể bày tỏ cảm xúc với tin nhắn đã thu hồi',
      );
    }

    const existing = await this.prisma.messageReaction.findUnique({
      where: {
        messageId_userId: { messageId, userId },
      },
    });

    if (existing?.emoji === emoji) {
      await this.prisma.messageReaction.delete({
        where: {
          messageId_userId: { messageId, userId },
        },
      });
    } else {
      await this.prisma.messageReaction.upsert({
        where: {
          messageId_userId: { messageId, userId },
        },
        update: { emoji },
        create: { messageId, userId, emoji },
      });
    }

    const updated = await this.prisma.message.findUniqueOrThrow({
      where: { id: messageId },
      include: {
        appointment: true,
        reactions: {
          select: { userId: true, emoji: true },
        },
      },
    });

    return {
      ...updated,
      sender: await this.getChatUserInfo(updated.senderId),
    };
  }

  async sendMessage(
    userId: string,
    conversationId: string,
    dto: SendMessageDto,
  ) {
    const membership = await this.assertMember(userId, conversationId);

    const conversation = await this.prisma.conversation.findUnique({
      where: {
        id: conversationId,
      },
    });

    if (!conversation) {
      throw new NotFoundException('Không tìm thấy cuộc trò chuyện');
    }

    if (
      conversation.type === 'APPLICANT_GROUP' &&
      membership.memberRole !== 'OWNER'
    ) {
      throw new ForbiddenException(
        'Worker chỉ có quyền đọc trong Applicant Group',
      );
    }

    const messageType = dto.messageType ?? MessageTypeDto.TEXT;

    if (messageType === MessageTypeDto.APPOINTMENT_CARD) {
      return this.sendAppointmentCard(userId, conversationId, dto);
    }

    if (
      (messageType === MessageTypeDto.TEXT ||
        messageType === MessageTypeDto.CALL_LOG) &&
      !dto.content?.trim()
    ) {
      throw new BadRequestException('Tin nhắn không được để trống');
    }

    if (
      (messageType === MessageTypeDto.IMAGE ||
        messageType === MessageTypeDto.FILE) &&
      !dto.fileUrl
    ) {
      throw new BadRequestException('Tin nhắn IMAGE/FILE cần có fileUrl');
    }

    if (dto.replyToId) {
      const replyMessage = await this.prisma.message.findFirst({
        where: {
          id: dto.replyToId,
          conversationId,
        },
      });

      if (!replyMessage) {
        throw new NotFoundException('Tin nhắn được reply không tồn tại');
      }
    }

    const message = await this.prisma.message.create({
      data: {
        conversationId,
        senderId: userId,
        content: dto.content?.trim() || null,
        messageType: dto.messageType ?? 'TEXT',
        fileUrl: dto.fileUrl ?? null,
        replyToId: dto.replyToId ?? null,
      },
    });

    // Tự động khôi phục cuộc trò chuyện nếu một trong hai bên từng Ẩn hoặc Xóa
    await this.prisma.conversationMember.updateMany({
      where: {
        conversationId,
      },
      data: {
        isHidden: false,
        deletedAt: null,
        markedUnread: false,
      },
    });

    // Chỉ bắn thông báo cho những thành viên KHÔNG bật Tắt thông báo (isMuted = false)
    const otherMembers = await this.prisma.conversationMember.findMany({
      where: {
        conversationId,
        userId: {
          not: userId,
        },
        isMuted: false,
      },
      select: {
        userId: true,
      },
    });

    let title = 'Bạn có tin nhắn mới';

    if (conversation.type === 'APPLICANT_GROUP') {
      title = 'Thông báo từ nhà tuyển dụng';
    } else if (conversation.type === 'SELECTED_GROUP') {
      title = 'Tin nhắn mới trong nhóm';
    }

    await Promise.all(
      otherMembers.map((member) =>
        this.safeNotify({
          userId: member.userId,
          title,
          content:
            message.messageType === 'TEXT'
              ? message.content || 'Bạn có tin nhắn mới'
              : message.messageType === 'CALL_LOG'
                ? message.content || 'Cuộc gọi thoại'
                : message.messageType === 'IMAGE'
                  ? 'Bạn nhận được một hình ảnh.'
                  : 'Bạn nhận được một file.',
          type: 'CHAT_MESSAGE',
          referenceType: 'CONVERSATION',
          referenceId: conversationId,
        }),
      ),
    );

    return {
      ...message,
      sender: await this.getChatUserInfo(userId),
    };
  }

  async getApplicantGroup(userId: string, jobId: string) {
    const group = await this.prisma.conversation.findFirst({
      where: {
        jobId,
        type: 'APPLICANT_GROUP',
        members: {
          some: {
            userId,
          },
        },
      },
      include: {
        members: true,
      },
    });

    if (!group) {
      throw new NotFoundException(
        'Không tìm thấy Applicant Group hoặc bạn không thuộc nhóm',
      );
    }

    return group;
  }

  async getJobGroups(userId: string, jobId: string) {
    await this.getEmployerJob(userId, jobId);

    return this.prisma.conversation.findMany({
      where: {
        jobId,
        type: {
          in: ['APPLICANT_GROUP', 'SELECTED_GROUP'],
        },
      },
      include: {
        members: true,
        _count: {
          select: {
            messages: true,
          },
        },
      },
      orderBy: {
        createdAt: 'asc',
      },
    });
  }

  async createSelectedGroup(
    userId: string,
    jobId: string,
    dto: SelectedGroupInput,
  ) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
    });

    if (!employer) {
      throw new ForbiddenException(
        'Chỉ nhà tuyển dụng mới được tạo nhóm làm việc',
      );
    }

    const job = await this.prisma.job.findFirst({
      where: { id: jobId, employerId: employer.id },
    });

    if (!job) {
      throw new NotFoundException(
        'Không tìm thấy công việc hoặc bạn không có quyền',
      );
    }

    const workerUserIds =
      'workerUserIds' in dto ? dto.workerUserIds : dto.memberUserIds;

    if (!workerUserIds || workerUserIds.length === 0) {
      throw new BadRequestException(
        'Vui lòng chọn ít nhất một ứng viên để thêm vào nhóm',
      );
    }

    const uniqueWorkerUserIds = [...new Set(workerUserIds)].filter(
      (id) => id !== userId,
    );
    if (uniqueWorkerUserIds.length === 0) {
      throw new BadRequestException(
        'Vui lòng chọn ít nhất một ứng viên để thêm vào nhóm',
      );
    }

    const workerProfiles = await this.prisma.workerProfile.findMany({
      where: {
        userId: {
          in: uniqueWorkerUserIds,
        },
      },
      select: { id: true, userId: true },
    });

    const workerProfileIds = workerProfiles.map((w) => w.id);

    const applications = await this.prisma.application.findMany({
      where: {
        jobId,
        status: {
          notIn: ['WITHDRAWN', 'REJECTED'],
        },
        workerId: {
          in: workerProfileIds,
        },
      },
      select: { workerId: true },
    });

    const validWorkerProfileIds = new Set(
      applications.map((app) => app.workerId),
    );
    const validUserIds = workerProfiles
      .filter((w) => validWorkerProfileIds.has(w.id))
      .map((w) => w.userId);

    if (validUserIds.length !== uniqueWorkerUserIds.length) {
      throw new BadRequestException(
        'Có Worker không thuộc danh sách ứng viên hợp lệ của Job',
      );
    }

    return this.prisma.$transaction(async (tx) => {
      const groupName = 'workerUserIds' in dto ? dto.groupName : dto.name;
      const conversation = await tx.conversation.create({
        data: {
          jobId,
          type: 'SELECTED_GROUP',
          name: groupName?.trim() || `Nhóm làm việc - ${job.title}`,
          createdBy: userId,
        },
      });

      await tx.conversationMember.create({
        data: {
          conversationId: conversation.id,
          userId,
          memberRole: 'OWNER',
        },
      });

      const memberData = validUserIds.map((workerUserId) => ({
        conversationId: conversation.id,
        userId: workerUserId,
        memberRole: 'MEMBER' as const,
      }));

      await tx.conversationMember.createMany({
        data: memberData,
        skipDuplicates: true,
      });

      return tx.conversation.findUnique({
        where: {
          id: conversation.id,
        },
        include: {
          members: true,
        },
      });
    });
  }

  async addSelectedGroupMembers(
    userId: string,
    groupId: string,
    dto: AddSelectedGroupMembersDto,
  ) {
    const group = await this.prisma.conversation.findFirst({
      where: {
        id: groupId,
        type: 'SELECTED_GROUP',
        createdBy: userId,
      },
    });

    if (!group) {
      throw new NotFoundException(
        'Không tìm thấy Selected Group hoặc bạn không có quyền quản lý',
      );
    }

    if (!group.jobId) {
      throw new BadRequestException('Selected Group không gắn với Job');
    }

    const uniqueIds = [...new Set(dto.memberUserIds)];

    const applications = await this.prisma.application.findMany({
      where: {
        jobId: group.jobId,
        status: {
          notIn: ['WITHDRAWN', 'REJECTED'],
        },
        worker: {
          userId: {
            in: uniqueIds,
          },
        },
      },
      include: {
        worker: true,
      },
    });

    const validUserIds = applications.map(
      (application) => application.worker.userId,
    );

    if (validUserIds.length !== uniqueIds.length) {
      throw new BadRequestException(
        'Có Worker không phải ứng viên hợp lệ của Job',
      );
    }

    await this.prisma.conversationMember.createMany({
      data: uniqueIds.map((workerUserId) => ({
        conversationId: groupId,
        userId: workerUserId,
        memberRole: 'MEMBER',
      })),
      skipDuplicates: true,
    });

    return this.prisma.conversation.findUnique({
      where: {
        id: groupId,
      },
      include: {
        members: true,
      },
    });
  }

  async removeSelectedGroupMember(
    employerUserId: string,
    groupId: string,
    memberUserId: string,
  ) {
    const group = await this.prisma.conversation.findFirst({
      where: {
        id: groupId,
        type: 'SELECTED_GROUP',
        createdBy: employerUserId,
      },
    });

    if (!group) {
      throw new NotFoundException(
        'Không tìm thấy Selected Group hoặc bạn không có quyền quản lý',
      );
    }

    if (employerUserId === memberUserId) {
      throw new BadRequestException(
        'Không thể xóa OWNER khỏi Selected Group',
      );
    }

    const member = await this.prisma.conversationMember.findFirst({
      where: {
        conversationId: groupId,
        userId: memberUserId,
      },
    });

    if (!member) {
      throw new NotFoundException('Worker không thuộc Selected Group');
    }

    await this.prisma.conversationMember.deleteMany({
      where: {
        conversationId: groupId,
        userId: memberUserId,
      },
    });

    return {
      message: 'Xóa thành viên khỏi Selected Group thành công',
    };
  }

  async markConversationRead(userId: string, conversationId: string) {
    await this.assertMember(userId, conversationId);

    const member = await this.prisma.conversationMember.update({
      where: {
        conversationId_userId: {
          conversationId,
          userId,
        },
      },
      data: {
        lastReadAt: new Date(),
        markedUnread: false,
      },
      select: {
        conversationId: true,
        userId: true,
        lastReadAt: true,
      },
    });

    return {
      success: true,
      ...member,
    };
  }

  // =====================================================
  // APPOINTMENT CARD
  // =====================================================

  async sendAppointmentCard(
    employerUserId: string,
    conversationId: string,
    dto: SendMessageDto,
  ) {
    await this.assertMember(employerUserId, conversationId);

    const employer = await this.getEmployer(employerUserId);

    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: { members: true },
    });

    if (!conversation || conversation.type !== 'PRIVATE') {
      throw new BadRequestException(
        'Thẻ lịch hẹn chỉ hỗ trợ trong cuộc trò chuyện riêng 1-1',
      );
    }

    if (!dto.appointmentTime) {
      throw new BadRequestException(
        'Thẻ lịch hẹn cần có thời gian (appointmentTime)',
      );
    }

    const appointmentDate = new Date(dto.appointmentTime);
    if (Number.isNaN(appointmentDate.getTime())) {
      throw new BadRequestException('Thời gian lịch hẹn không hợp lệ');
    }

    const otherMember = conversation.members.find(
      (m) => m.userId !== employerUserId,
    );
    if (!otherMember) {
      throw new BadRequestException(
        'Không tìm thấy ứng viên trong cuộc trò chuyện',
      );
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId: otherMember.userId },
    });
    if (!worker) {
      throw new ForbiddenException(
        'Đối phương không phải là ứng viên (Worker)',
      );
    }

    let application = conversation.applicationId
      ? await this.prisma.application.findUnique({
          where: { id: conversation.applicationId },
          include: { job: true },
        })
      : null;

    if (!application) {
      application = await this.prisma.application.findFirst({
        where: {
          workerId: worker.id,
          job: { employerId: employer.id },
          status: { notIn: ['WITHDRAWN', 'REJECTED'] },
        },
        include: { job: true },
        orderBy: { appliedAt: 'desc' },
      });
    }

    if (!application || application.job.employerId !== employer.id) {
      throw new ForbiddenException(
        'Không tìm thấy đơn ứng tuyển hợp lệ của ứng viên này với công việc của bạn',
      );
    }

    const location =
      dto.appointmentLocation?.trim() ||
      application.job.location?.trim() ||
      employer.address?.trim();

    if (!location) {
      throw new BadRequestException(
        'Vui lòng nhập địa điểm hẹn hoặc cập nhật địa chỉ trong tin tuyển dụng',
      );
    }

    const instruction = dto.appointmentNote?.trim() || null;
    const cardTitle = dto.appointmentTitle?.trim() || application.job.title;
    const summaryText =
      dto.content?.trim() || `Lịch hẹn làm việc "${cardTitle}" tại ${location}`;

    const createdMessage = await this.prisma.$transaction(async (tx) => {
      if (!conversation.applicationId) {
        await tx.conversation.update({
          where: { id: conversation.id },
          data: {
            applicationId: application.id,
            jobId: application.jobId,
          },
        });
      }

      const existingAppointment = await tx.workAppointment.findUnique({
        where: { applicationId: application.id },
        include: { chatMessage: true },
      });

      if (existingAppointment?.chatMessage) {
        await tx.message.update({
          where: { id: existingAppointment.chatMessage.id },
          data: { appointmentId: null },
        });
      }

      const appointment = await tx.workAppointment.upsert({
        where: { applicationId: application.id },
        update: {
          appointmentDate,
          location,
          instruction,
          status: 'PENDING',
          reminderSentAt: null,
        },
        create: {
          applicationId: application.id,
          appointmentDate,
          location,
          instruction,
          status: 'PENDING',
        },
      });

      return tx.message.create({
        data: {
          conversationId: conversation.id,
          senderId: employerUserId,
          appointmentId: appointment.id,
          content: summaryText,
          messageType: 'APPOINTMENT_CARD',
          replyToId: dto.replyToId ?? null,
          metadata: {
            appointmentId: appointment.id,
            applicationId: application.id,
            jobTitle: cardTitle,
            appointmentDate: appointment.appointmentDate.toISOString(),
            location: appointment.location,
            instruction: appointment.instruction,
            status: appointment.status,
          },
        },
        include: {
          appointment: true,
          reactions: {
            select: { userId: true, emoji: true },
          },
        },
      });
    });

    await this.safeNotify({
      userId: worker.userId,
      title: `Thẻ lịch hẹn mới từ ${employer.companyName}`,
      content: `${summaryText}. Vui lòng mở chat để xác nhận tham gia.`,
      type: 'APPOINTMENT_CREATED',
      referenceType: 'CONVERSATION',
      referenceId: conversation.id,
    });

    return {
      ...createdMessage,
      sender: await this.getChatUserInfo(employerUserId),
    };
  }

  async respondToAppointment(
    workerUserId: string,
    conversationId: string,
    appointmentId: string,
    dto: RespondAppointmentDto,
  ) {
    await this.assertMember(workerUserId, conversationId);

    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id: appointmentId },
      include: {
        application: {
          include: {
            worker: true,
            job: {
              include: { employer: true },
            },
          },
        },
        chatMessage: true,
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy thẻ lịch hẹn');
    }

    if (appointment.application.worker.userId !== workerUserId) {
      throw new ForbiddenException(
        'Chỉ ứng viên được hẹn mới có thể xác nhận lịch hẹn này',
      );
    }

    if (
      appointment.chatMessage &&
      appointment.chatMessage.conversationId !== conversationId
    ) {
      throw new BadRequestException(
        'Thẻ lịch hẹn không thuộc cuộc trò chuyện này',
      );
    }

    if (appointment.status !== 'PENDING') {
      throw new BadRequestException(
        'Lịch hẹn này đã được phản hồi hoặc đã đóng trước đó',
      );
    }

    const updated = await this.prisma.$transaction(async (tx) => {
      const updatedAppointment = await tx.workAppointment.update({
        where: { id: appointment.id },
        data: { status: dto.status },
      });

      let updatedMessage = null;
      if (appointment.chatMessage) {
        updatedMessage = await tx.message.update({
          where: { id: appointment.chatMessage.id },
          data: {
            metadata: {
              appointmentId: updatedAppointment.id,
              applicationId: appointment.applicationId,
              jobTitle: appointment.application.job.title,
              appointmentDate: updatedAppointment.appointmentDate.toISOString(),
              location: updatedAppointment.location,
              instruction: updatedAppointment.instruction,
              status: updatedAppointment.status,
            },
          },
          include: {
            appointment: true,
            reactions: {
              select: { userId: true, emoji: true },
            },
          },
        });
      }

      return { updatedAppointment, updatedMessage };
    });

    const isConfirmed = dto.status === 'CONFIRMED';
    await this.safeNotify({
      userId: appointment.application.job.employer.userId,
      title: isConfirmed
        ? `${appointment.application.worker.fullName ?? 'Ứng viên'} đã xác nhận lịch hẹn!`
        : `${appointment.application.worker.fullName ?? 'Ứng viên'} đã từ chối lịch hẹn`,
      content: isConfirmed
        ? `Ứng viên đã chốt tham gia ca làm "${appointment.application.job.title}".`
        : `Ứng viên không thể tham gia lịch hẹn cho "${appointment.application.job.title}".`,
      type: isConfirmed ? 'APPOINTMENT_CONFIRMED' : 'APPOINTMENT_DECLINED',
      referenceType: 'CONVERSATION',
      referenceId: conversationId,
    });

    return {
      appointment: updated.updatedAppointment,
      message: updated.updatedMessage
        ? {
            ...updated.updatedMessage,
            sender: await this.getChatUserInfo(
              updated.updatedMessage.senderId,
            ),
          }
        : null,
    };
  }

  async updateGroupAvatar(
    userId: string,
    conversationId: string,
    avatarUrl: string | null,
  ) {
    const conversation = await this.prisma.conversation.findUnique({
      where: { id: conversationId },
      include: {
        members: true,
      },
    });

    if (!conversation) {
      throw new NotFoundException('Không tìm thấy cuộc trò chuyện');
    }

    if (conversation.type === 'PRIVATE') {
      throw new BadRequestException(
        'Không thể đặt ảnh đại diện cho cuộc trò chuyện 1-1',
      );
    }

    const isOwner =
      conversation.createdBy === userId ||
      conversation.members.some(
        (m) => m.userId === userId && m.memberRole === 'OWNER',
      );

    if (!isOwner) {
      throw new ForbiddenException(
        'Chỉ quản trị viên nhóm mới có quyền đổi ảnh đại diện',
      );
    }

    const normalizedAvatarUrl =
      avatarUrl && avatarUrl.trim().length > 0 ? avatarUrl.trim() : null;

    await this.prisma.conversation.update({
      where: { id: conversationId },
      data: {
        avatarUrl: normalizedAvatarUrl,
      },
    });

    return this.getConversationDetails(userId, conversationId);
  }

  // =====================================================
  // CONVERSATION SETTINGS, REPORT & PHONE SEARCH
  // =====================================================

  async updateConversationSettings(
    userId: string,
    conversationId: string,
    dto: UpdateConversationSettingsDto,
  ) {
    await this.assertMember(userId, conversationId);

    const updated = await this.prisma.conversationMember.update({
      where: {
        conversationId_userId: {
          conversationId,
          userId,
        },
      },
      data: {
        ...(dto.isPinned !== undefined ? { isPinned: dto.isPinned } : {}),
        ...(dto.isMuted !== undefined ? { isMuted: dto.isMuted } : {}),
        ...(dto.isHidden !== undefined
          ? {
              isHidden: dto.isHidden,
              ...(dto.isHidden ? { isPinned: false } : {}),
            }
          : {}),
        ...(dto.markedUnread !== undefined
          ? { markedUnread: dto.markedUnread }
          : {}),
        ...(dto.deleted !== undefined
          ? {
              deletedAt: dto.deleted ? new Date() : null,
              ...(dto.deleted ? { isPinned: false, isHidden: false } : {}),
            }
          : {}),
      },
    });

    return {
      conversationId,
      isPinned: updated.isPinned,
      isMuted: updated.isMuted,
      isHidden: updated.isHidden,
      markedUnread: updated.markedUnread,
      deleted: updated.deletedAt !== null,
    };
  }

  async reportConversation(
    reporterId: string,
    conversationId: string,
    dto: ReportConversationDto,
  ) {
    await this.assertMember(reporterId, conversationId);

    const members = await this.prisma.conversationMember.findMany({
      where: { conversationId },
      select: { userId: true },
    });
    const otherMember = members.find((m) => m.userId !== reporterId);
    const otherInfo = otherMember
      ? await this.getChatUserInfo(otherMember.userId)
      : null;

    const detailLines = [
      otherInfo
        ? `Đối tượng bị báo cáo: ${otherInfo.displayName} (${otherInfo.role} - ${otherInfo.userId})`
        : null,
      dto.description?.trim() ? `Chi tiết: ${dto.description.trim()}` : null,
    ].filter(Boolean);

    const report = await this.prisma.report.create({
      data: {
        reporterId,
        targetType: 'CONVERSATION',
        targetId: conversationId,
        reason: dto.reason.trim(),
        description: detailLines.length > 0 ? detailLines.join('\n') : null,
      },
    });

    return {
      id: report.id,
      status: report.status,
      message: 'Đã gửi báo cáo vi phạm về hệ thống kiểm duyệt.',
    };
  }

  async findUserByPhone(currentUserId: string, rawPhone?: string) {
    const cleaned = (rawPhone ?? '').replace(/[\s.\-()]/g, '');
    let localPhone = cleaned;
    if (cleaned.startsWith('+84')) {
      localPhone = `0${cleaned.slice(3)}`;
    } else if (cleaned.startsWith('84') && cleaned.length >= 10) {
      localPhone = `0${cleaned.slice(2)}`;
    }

    if (!/^0\d{9,10}$/.test(localPhone)) {
      throw new BadRequestException('Số điện thoại không hợp lệ');
    }

    const intlPhone = `+84${localPhone.slice(1)}`;
    const phoneVariants = [localPhone, intlPhone];

    const worker = await this.prisma.workerProfile.findFirst({
      where: {
        phone: { in: phoneVariants },
        userId: { not: currentUserId },
        user: { status: 'ACTIVE' },
      },
      select: {
        userId: true,
        fullName: true,
        phone: true,
        avatarUrl: true,
        user: { select: { email: true, role: true } },
      },
    });

    if (worker) {
      return {
        id: worker.userId,
        displayName: worker.fullName?.trim() || worker.user.email,
        phone: worker.phone ?? localPhone,
        avatarUrl: worker.avatarUrl,
        role: worker.user.role,
        companyName: null,
      };
    }

    const employer = await this.prisma.employerProfile.findFirst({
      where: {
        phone: { in: phoneVariants },
        userId: { not: currentUserId },
        user: { status: 'ACTIVE' },
      },
      select: {
        userId: true,
        companyName: true,
        contactName: true,
        phone: true,
        avatarUrl: true,
        user: { select: { role: true } },
      },
    });

    if (employer) {
      return {
        id: employer.userId,
        displayName:
          employer.companyName || employer.contactName || 'Nhà tuyển dụng',
        phone: employer.phone ?? localPhone,
        avatarUrl: employer.avatarUrl,
        role: employer.user.role,
        companyName: employer.companyName,
      };
    }

    throw new NotFoundException(
      'Không tìm thấy người dùng với số điện thoại này',
    );
  }

  async openDirectConversation(
    userId: string,
    dto: OpenDirectConversationDto,
  ) {
    if (userId === dto.targetUserId) {
      throw new BadRequestException('Không thể tự nhắn tin cho chính mình');
    }

    const [me, target] = await Promise.all([
      this.prisma.user.findUnique({ where: { id: userId } }),
      this.prisma.user.findUnique({ where: { id: dto.targetUserId } }),
    ]);

    if (
      !me ||
      !target ||
      me.status !== 'ACTIVE' ||
      target.status !== 'ACTIVE'
    ) {
      throw new NotFoundException('Không tìm thấy tài khoản người dùng hợp lệ');
    }

    const conversation = await this.findOrCreateMergedPrivateConversation(
      userId,
      dto.targetUserId,
      {
        createdBy: userId,
        unhideForUserId: userId,
      },
    );

    return this.getConversationDetails(userId, conversation.id);
  }
}