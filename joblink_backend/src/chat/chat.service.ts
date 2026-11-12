import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

import { CreatePrivateConversationDto } from './dto/create-private-conversation.dto.js';
import { SendMessageDto } from './dto/send-message.dto.js';
import { CreateSelectedGroupDto } from './dto/create-selected-group.dto.js';
import { AddSelectedGroupMembersDto } from './dto/add-selected-group-members.dto.js';
import { NotificationsService } from '../notifications/notifications.service.js';

type SelectedGroupInput =
  | CreateSelectedGroupDto
  | {
      groupName?: string;
      workerUserIds: string[];
    };

@Injectable()
export class ChatService {
  constructor(
    private readonly prisma: PrismaService,
    private readonly notificationsService: NotificationsService,
  ) {}

    private async getEmployer(
    userId: string,
    ) {
    const employer =
        await this.prisma.employerProfile.findUnique({
        where: {
            userId,
        },
        });

    if (!employer) {
        throw new NotFoundException(
        'Không tìm thấy hồ sơ Employer',
        );
    }

    return employer;
    }  

    private async getEmployerJob(
    userId: string,
    jobId: string,
    ) {
    const employer =
        await this.getEmployer(userId);

    const job =
        await this.prisma.job.findFirst({
        where: {
            id: jobId,
            employerId: employer.id,
        },
        });

    if (!job) {
        throw new NotFoundException(
        'Không tìm thấy tin tuyển dụng',
        );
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
        console.error(
        'Chat notification failed:',
        error,
        );
    }
    }

  async assertMember(
    userId: string,
    conversationId: string,
  ) {
    const member =
      await this.prisma.conversationMember.findFirst({
        where: {
          conversationId,
          userId,
        },
      });

    if (!member) {
      throw new ForbiddenException(
        'Bạn không thuộc cuộc trò chuyện này',
      );
    }

    return member;
  }

  async getConversationIdsForUser(
    userId: string,
  ) {
    const memberships =
      await this.prisma.conversationMember.findMany({
        where: {
          userId,
        },

        select: {
          conversationId: true,
        },
      });

    return memberships.map(
      (item) => item.conversationId,
    );
  }

  private async checkRecruitmentRelationship(
    userId: string,
    targetUserId: string,
  ) {
    const user =
      await this.prisma.user.findUnique({
        where: { id: userId },
      });

    const target =
      await this.prisma.user.findUnique({
        where: { id: targetUserId },
      });

    if (!user || !target) {
      throw new NotFoundException(
        'Không tìm thấy người dùng',
      );
    }

    if (
      user.status !== 'ACTIVE' ||
      target.status !== 'ACTIVE'
    ) {
      throw new BadRequestException(
        'Tài khoản không hoạt động',
      );
    }

    const validPair =
      (user.role === 'WORKER' &&
        target.role === 'EMPLOYER') ||
      (user.role === 'EMPLOYER' &&
        target.role === 'WORKER');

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

    const worker =
      await this.prisma.workerProfile.findUnique({
        where: {
          userId: workerUserId,
        },
      });

    const employer =
      await this.prisma.employerProfile.findUnique({
        where: {
          userId: employerUserId,
        },
      });

    if (!worker || !employer) {
      throw new NotFoundException(
        'Không tìm thấy hồ sơ Worker hoặc Employer',
      );
    }

    const employerJobs =
      await this.prisma.job.findMany({
        where: {
          employerId: employer.id,
        },

        select: {
          id: true,
        },
      });

    const jobIds =
      employerJobs.map(
        (job) => job.id,
      );

    if (jobIds.length === 0) {
      throw new ForbiddenException(
        'Worker và Employer chưa có quan hệ tuyển dụng',
      );
    }

    const application =
      await this.prisma.application.findFirst({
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

  private async getChatUserInfo(
    userId: string,
  ) {
    const user =
      await this.prisma.user.findUnique({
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
      };
    }

    if (user.role === 'WORKER') {
      const worker =
        await this.prisma.workerProfile.findUnique({
          where: {
            userId,
          },

          select: {
            fullName: true,
          },
        });

      return {
        userId: user.id,
        role: user.role,
        displayName:
          worker?.fullName ??
          user.email,
        companyName: null,
      };
    }

    if (user.role === 'EMPLOYER') {
      const employer =
        await this.prisma.employerProfile.findUnique({
          where: {
            userId,
          },

          select: {
            companyName: true,
          },
        });

      return {
        userId: user.id,
        role: user.role,
        displayName:
          employer?.companyName ??
          user.email,

        companyName:
          employer?.companyName ??
          null,
      };
    }

    return {
      userId: user.id,
      role: user.role,
      displayName: user.email,
      companyName: null,
    };
  }  

  async createPrivateConversation(
    userId: string,
    dto: CreatePrivateConversationDto,
  ) {
    if (userId === dto.targetUserId) {
      throw new BadRequestException(
        'Không thể tự chat với chính mình',
      );
    }

    await this.checkRecruitmentRelationship(
      userId,
      dto.targetUserId,
    );

    // Tìm conversation mà cả hai cùng là member.
    const myMemberships =
      await this.prisma.conversationMember.findMany({
        where: {
          userId,
        },

        select: {
          conversationId: true,
        },
      });

    const myConversationIds =
      myMemberships.map(
        (item) => item.conversationId,
      );

    if (myConversationIds.length > 0) {
      const targetMemberships =
        await this.prisma.conversationMember.findMany({
          where: {
            userId: dto.targetUserId,

            conversationId: {
              in: myConversationIds,
            },
          },

          select: {
            conversationId: true,
          },
        });

      const commonIds =
        targetMemberships.map(
          (item) => item.conversationId,
        );

      if (commonIds.length > 0) {
        const existing =
          await this.prisma.conversation.findFirst({
            where: {
              id: {
                in: commonIds,
              },

              type: 'PRIVATE',
            },
          });

        if (existing) {
          return existing;
        }
      }
    }

    return this.prisma.$transaction(
      async (tx) => {
        const conversation =
          await tx.conversation.create({
            data: {
              createdBy: userId,
              type: 'PRIVATE',
            },
          });

        await tx.conversationMember.createMany({
          data: [
            {
              conversationId:
                conversation.id,

              userId,

              memberRole:
                'MEMBER',
            },

            {
              conversationId:
                conversation.id,

              userId:
                dto.targetUserId,

              memberRole:
                'MEMBER',
            },
          ],
        });

        return conversation;
      },
    );
  }

  async createApplicationConversation(
    userId: string,
    applicationId: string,
  ) {
    const application =
      await this.prisma.application.findUnique({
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
      throw new NotFoundException(
        'Không tìm thấy đơn ứng tuyển',
      );
    }

    const workerUserId = application.worker.userId;
    const employerUserId = application.job.employer.userId;

    if (
      application.worker.user.status !== 'ACTIVE' ||
      application.job.employer.user.status !== 'ACTIVE'
    ) {
      throw new BadRequestException(
        'Tài khoản không hoạt động',
      );
    }

    if (
      userId !== workerUserId &&
      userId !== employerUserId
    ) {
      throw new NotFoundException(
        'Không tìm thấy đơn ứng tuyển',
      );
    }

    const otherUserId =
      userId === workerUserId
        ? employerUserId
        : workerUserId;

    const conversation =
      await this.prisma.$transaction(async (tx) => {
        const existingOrCreated =
          await tx.conversation.upsert({
            where: { applicationId },
            update: {},
            create: {
              applicationId,
              jobId: application.jobId,
              createdBy: userId,
              type: 'PRIVATE',
              name: application.job.title,
            },
          });

        await tx.conversationMember.createMany({
          data: [userId, otherUserId].map((memberUserId) => ({
            conversationId: existingOrCreated.id,
            userId: memberUserId,
            memberRole: 'MEMBER' as const,
          })),
          skipDuplicates: true,
        });

        return existingOrCreated;
      });

    return this.getConversationDetails(
      userId,
      conversation.id,
    );
  }

  private async getConversationDetails(
    userId: string,
    conversationId: string,
  ) {
    const conversation =
      await this.prisma.conversation.findFirst({
        where: {
          id: conversationId,
          members: { some: { userId } },
        },
        include: { members: true },
      });

    if (!conversation) {
      throw new NotFoundException(
        'Không tìm thấy cuộc trò chuyện',
      );
    }

    const members = await Promise.all(
      conversation.members.map(async (member) => ({
        ...member,
        ...(await this.getChatUserInfo(member.userId)),
      })),
    );
    const otherMember = members.find(
      (member) => member.userId !== userId,
    );
    const lastMessage =
      await this.prisma.message.findFirst({
        where: { conversationId },
        orderBy: { sentAt: 'desc' },
        include: {
          reactions: {
            select: { userId: true, emoji: true },
          },
        },
      });
    const myMembership = conversation.members.find(
      (member) => member.userId === userId,
    );
    const unreadCount = myMembership
      ? await this.prisma.message.count({
          where: {
            conversationId,
            senderId: { not: userId },
            sentAt: { gt: myMembership.lastReadAt },
          },
        })
      : 0;
    const lastMessageWithSender = lastMessage
      ? {
          ...lastMessage,
          sender: await this.getChatUserInfo(
            lastMessage.senderId,
          ),
        }
      : null;

    return {
      ...conversation,
      displayName: otherMember?.displayName ?? 'Người dùng',
      subtitle:
        otherMember?.role === 'EMPLOYER'
          ? 'Nhà tuyển dụng'
          : 'Ứng viên',
      jobTitle: conversation.name,
      members,
      lastMessage: lastMessageWithSender,
      unreadCount,
    };
  }

  async getMyConversations(
    userId: string,
  ) {
    const ids =
      await this.getConversationIdsForUser(
        userId,
      );

    if (ids.length === 0) {
      return [];
    }

    const conversations =
      await this.prisma.conversation.findMany({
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
      conversations.map(
        async (conversation) => {
          const members =
            await this.prisma.conversationMember.findMany({
              where: {
                conversationId:
                  conversation.id,
              },

              select: {
                userId: true,
                memberRole: true,
                joinedAt: true,
                lastReadAt: true,
              },
            });

          const myMembership =
            members.find(
              (member) =>
                member.userId === userId,
            );
          const enrichedMembers =
            await Promise.all(
              members.map(
                async (member) => ({
                  ...member,
                  ...(await this.getChatUserInfo(
                    member.userId,
                  )),
                }),
              ),
            );

          const lastMessage =
            await this.prisma.message.findFirst({
              where: {
                conversationId:
                  conversation.id,
              },

              orderBy: {
                sentAt: 'desc',
              },
            });

          const unreadCount =
            myMembership
              ? await this.prisma.message.count({
                  where: {
                    conversationId:
                      conversation.id,

                    senderId: {
                      not: userId,
                    },

                    sentAt: {
                      gt: myMembership.lastReadAt,
                    },
                  },
                })
              : 0;
          const job =
            conversation.jobId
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

          const otherMember =
            enrichedMembers.find(
              (member) =>
                member.userId !== userId,
            );

          let displayName =
            conversation.name ??
            'Cuộc trò chuyện';

          let subtitle =
            'Tin nhắn';

          if (
            conversation.type === 'PRIVATE'
          ) {
            displayName =
              otherMember?.displayName ??
              'Người dùng';

            subtitle =
              otherMember?.role ===
              'EMPLOYER'
                ? 'Nhà tuyển dụng'
                : 'Ứng viên';
          } else if (
            conversation.type ===
            'APPLICANT_GROUP'
          ) {
            displayName =
              conversation.name ??
              'Nhóm ứng viên';

            subtitle =
              'Thông báo tuyển dụng';
          } else if (
            conversation.type ===
            'SELECTED_GROUP'
          ) {
            displayName =
              conversation.name ??
              'Nhóm làm việc';

            subtitle =
              'Nhóm được chọn';
          }

          const lastMessageWithSender =
            lastMessage
              ? {
                  ...lastMessage,
                  sender:
                    await this.getChatUserInfo(
                      lastMessage.senderId,
                    ),
                }
              : null;

          return {
            ...conversation,

            displayName,
            subtitle,

            jobTitle:
              job?.title ?? null,

            members:
              enrichedMembers,

            lastMessage:
              lastMessageWithSender,

            unreadCount,
          };
        },
      ),
    );

    return enrichedConversations.sort((first, second) => {
      const firstActivity =
        first.lastMessage?.sentAt ?? first.createdAt;
      const secondActivity =
        second.lastMessage?.sentAt ?? second.createdAt;

      return (
        secondActivity.getTime() -
        firstActivity.getTime()
      );
    });
  }

  async getMessages(
    userId: string,
    conversationId: string,
    page = 1,
    limit = 50,
  ) {
    await this.assertMember(
      userId,
      conversationId,
    );

    const skip =
      (page - 1) * limit;

    const messages =
      await this.prisma.message.findMany({
        where: {
          conversationId,
        },

        orderBy: {
          sentAt: 'desc',
        },

        skip,
        take: limit,
        include: {
          reactions: {
            select: { userId: true, emoji: true },
          },
        },
      });

    const total =
      await this.prisma.message.count({
        where: {
          conversationId,
        },
      });

    const orderedMessages =
      messages.reverse();

    const senderIds = [
      ...new Set(
        orderedMessages.map(
          (message) =>
            message.senderId,
        ),
      ),
    ];

    const senderEntries =
      await Promise.all(
        senderIds.map(
          async (senderId) =>
            [
              senderId,
              await this.getChatUserInfo(
                senderId,
              ),
            ] as const,
        ),
      );

    const senderMap =
      new Map(senderEntries);

    return {
      page,
      limit,
      total,

      totalPages:
        Math.ceil(total / limit),

      items:
        orderedMessages.map(
          (message) => ({
            ...message,
            sender:
              senderMap.get(
                message.senderId,
              ) ?? null,
          }),
        ),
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
      throw new ForbiddenException(
        'Bạn chỉ có thể sửa tin nhắn của mình',
      );
    }

    if (message.messageType !== 'TEXT' || message.recalledAt) {
      throw new BadRequestException(
        'Tin nhắn này không thể chỉnh sửa',
      );
    }

    const trimmedContent = content.trim();
    if (!trimmedContent) {
      throw new BadRequestException(
        'Tin nhắn không được để trống',
      );
    }

    const updated = await this.prisma.message.update({
      where: { id: messageId },
      data: {
        content: trimmedContent,
        editedAt: new Date(),
      },
      include: {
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
      throw new ForbiddenException(
        'Bạn chỉ có thể thu hồi tin nhắn của mình',
      );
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
    const membership =
      await this.assertMember(
        userId,
        conversationId,
      );

    const conversation =
      await this.prisma.conversation.findUnique({
        where: {
          id: conversationId,
        },
      });

    if (!conversation) {
      throw new NotFoundException(
        'Không tìm thấy cuộc trò chuyện',
      );
    }

    // Applicant Group: Worker chỉ đọc.
    if (
      conversation.type === 'APPLICANT_GROUP' &&
      membership.memberRole !== 'OWNER'
    ) {
      throw new ForbiddenException(
        'Worker chỉ có quyền đọc trong Applicant Group',
      );
    }

    const messageType =
      dto.messageType ?? 'TEXT';

    if (
      messageType === 'TEXT' &&
      !dto.content?.trim()
    ) {
      throw new BadRequestException(
        'Tin nhắn không được để trống',
      );
    }

    if (
      (messageType === 'IMAGE' ||
        messageType === 'FILE') &&
      !dto.fileUrl
    ) {
      throw new BadRequestException(
        'Tin nhắn IMAGE/FILE cần có fileUrl',
      );
    }

    if (dto.replyToId) {
      const replyMessage =
        await this.prisma.message.findFirst({
          where: {
            id: dto.replyToId,
            conversationId,
          },
        });

      if (!replyMessage) {
        throw new NotFoundException(
          'Tin nhắn được reply không tồn tại',
        );
      }
    }

    const message =
    await this.prisma.message.create({
        data: {
        conversationId,
        senderId: userId,

        content:
            dto.content?.trim() ||
            null,

        messageType:
            dto.messageType ??
            'TEXT',

        fileUrl:
            dto.fileUrl ??
            null,

        replyToId:
            dto.replyToId ??
            null,
        },
    });

    const otherMembers =
    await this.prisma.conversationMember.findMany({
        where: {
        conversationId,

        userId: {
            not: userId,
        },
        },

        select: {
        userId: true,
        },
    });

    let title =
    'Bạn có tin nhắn mới';

    if (
    conversation.type ===
    'APPLICANT_GROUP'
    ) {
    title =
        'Thông báo từ nhà tuyển dụng';
    } else if (
    conversation.type ===
    'SELECTED_GROUP'
    ) {
    title =
        'Tin nhắn mới trong nhóm';
    }

    await Promise.all(
    otherMembers.map(
        (member) =>
        this.safeNotify({
            userId:
            member.userId,

            title,

            content:
            message.messageType ===
            'TEXT'
                ? (
                    message.content ||
                    'Bạn có tin nhắn mới'
                )
                : message.messageType ===
                    'IMAGE'
                ? 'Bạn nhận được một hình ảnh.'
                : 'Bạn nhận được một file.',

            type:
            'CHAT_MESSAGE',

            referenceType:
            'CONVERSATION',

            referenceId:
            conversationId,
        }),
    ),
    );

    return {
      ...message,

      sender:
        await this.getChatUserInfo(
          userId,
        ),
    };
  }

  async getApplicantGroup(
  userId: string,
  jobId: string,
  ) {
  const group =
      await this.prisma.conversation.findFirst({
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

  async getJobGroups(
  userId: string,
  jobId: string,
  ) {
  await this.getEmployerJob(
      userId,
      jobId,
  );

  return this.prisma.conversation.findMany({
      where: {
      jobId,

      type: {
          in: [
          'APPLICANT_GROUP',
          'SELECTED_GROUP',
          ],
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
          throw new ForbiddenException('Chỉ nhà tuyển dụng mới được tạo nhóm làm việc');
        }

        const job = await this.prisma.job.findFirst({
          where: { id: jobId, employerId: employer.id },
        });

        if (!job) {
          throw new NotFoundException('Không tìm thấy công việc hoặc bạn không có quyền');
        }

        const workerUserIds =
          'workerUserIds' in dto
            ? dto.workerUserIds
            : dto.memberUserIds;

        if (!workerUserIds || workerUserIds.length === 0) {
          throw new BadRequestException('Vui lòng chọn ít nhất một ứng viên để thêm vào nhóm');
        }

        const uniqueWorkerUserIds = [...new Set(workerUserIds)].filter(id => id !== userId);
        if (uniqueWorkerUserIds.length === 0) {
          throw new BadRequestException('Vui lòng chọn ít nhất một ứng viên để thêm vào nhóm');
        }

        // 1. Lấy danh sách WorkerProfile tương ứng với userIds
        const workerProfiles = await this.prisma.workerProfile.findMany({
          where: {
            userId: {
              in: uniqueWorkerUserIds,
            },
          },
          select: { id: true, userId: true },
        });

        const workerProfileIds = workerProfiles.map((w) => w.id);

        // 2. Kiểm tra đơn ứng tuyển hợp lệ thông qua workerId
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

        const validWorkerProfileIds = new Set(applications.map((app) => app.workerId));
        const validUserIds = workerProfiles
          .filter((w) => validWorkerProfileIds.has(w.id))
          .map((w) => w.userId);

        if (validUserIds.length !== uniqueWorkerUserIds.length) {
          throw new BadRequestException('Có Worker không thuộc danh sách ứng viên hợp lệ của Job');
        }

        // 3. Tạo Group Chat trong Transaction
        return this.prisma.$transaction(async (tx) => {
          const groupName =
            'workerUserIds' in dto
              ? dto.groupName
              : dto.name;
          const conversation = await tx.conversation.create({
            data: {
              jobId,
              type: 'SELECTED_GROUP',
              name: groupName?.trim() || `Nhóm làm việc - ${job.title}`,
              createdBy: userId,
            },
          });

          // Thêm Employer (OWNER)
          await tx.conversationMember.create({
            data: {
              conversationId: conversation.id,
              userId,
              memberRole: 'OWNER',
            },
          });

          // Thêm các Worker (MEMBER)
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
  const group =
      await this.prisma.conversation.findFirst({
      where: {
          id: groupId,

          type:
          'SELECTED_GROUP',

          createdBy:
          userId,
      },
      });

  if (!group) {
      throw new NotFoundException(
      'Không tìm thấy Selected Group hoặc bạn không có quyền quản lý',
      );
  }

  if (!group.jobId) {
      throw new BadRequestException(
      'Selected Group không gắn với Job',
      );
  }

  const uniqueIds = [
      ...new Set(
      dto.memberUserIds,
      ),
  ];

  const applications =
      await this.prisma.application.findMany({
      where: {
          jobId:
          group.jobId,

          status: {
          notIn: [
              'WITHDRAWN',
              'REJECTED',
          ],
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

  const validUserIds =
      applications.map(
      (application) =>
          application.worker.userId,
      );

  if (
      validUserIds.length !==
      uniqueIds.length
  ) {
      throw new BadRequestException(
      'Có Worker không phải ứng viên hợp lệ của Job',
      );
  }

  await this.prisma.conversationMember.createMany({
      data:
      uniqueIds.map(
          (workerUserId) => ({
          conversationId:
              groupId,

          userId:
              workerUserId,

          memberRole:
              'MEMBER',
          }),
      ),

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
  const group =
      await this.prisma.conversation.findFirst({
      where: {
          id: groupId,

          type:
          'SELECTED_GROUP',

          createdBy:
          employerUserId,
      },
      });

  if (!group) {
      throw new NotFoundException(
      'Không tìm thấy Selected Group hoặc bạn không có quyền quản lý',
      );
  }

  if (
      employerUserId ===
      memberUserId
  ) {
      throw new BadRequestException(
      'Không thể xóa OWNER khỏi Selected Group',
      );
  }

  const member =
      await this.prisma.conversationMember.findFirst({
      where: {
          conversationId:
          groupId,

          userId:
          memberUserId,
      },
      });

  if (!member) {
      throw new NotFoundException(
      'Worker không thuộc Selected Group',
      );
  }

  await this.prisma.conversationMember.deleteMany({
      where: {
      conversationId:
          groupId,

      userId:
          memberUserId,
      },
  });

  return {
      message:
      'Xóa thành viên khỏi Selected Group thành công',
  };
  }    

  async markConversationRead(
  userId: string,
  conversationId: string,
) {
  await this.assertMember(
    userId,
    conversationId,
  );

  const member =
    await this.prisma.conversationMember.update({
      where: {
        conversationId_userId: {
          conversationId,
          userId,
        },
      },

      data: {
        lastReadAt: new Date(),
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
}