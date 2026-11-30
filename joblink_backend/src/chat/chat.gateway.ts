import {
  ConnectedSocket,
  MessageBody,
  OnGatewayConnection,
  OnGatewayDisconnect,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';

import { JwtService } from '@nestjs/jwt';

import { Server, Socket } from 'socket.io';

import { ChatService } from './chat.service.js';
import { SendMessageDto } from './dto/send-message.dto.js';

@WebSocketGateway({
  namespace: '/chat',
  cors: {
    origin: '*',
  },
})
export class ChatGateway implements OnGatewayConnection, OnGatewayDisconnect {
  @WebSocketServer()
  server: Server;

  private readonly onlineSocketsByUser = new Map<string, Set<string>>();

  constructor(
    private readonly jwtService: JwtService,
    private readonly chatService: ChatService,
  ) {}

  // ============================
  // CONNECTION / PRESENCE
  // ============================

  async handleConnection(client: Socket) {
    try {
      let token = client.handshake.auth?.token;

      if (!token) {
        const authorization = client.handshake.headers.authorization;

        if (authorization?.startsWith('Bearer ')) {
          token = authorization.substring(7);
        }
      }

      if (!token) {
        client.disconnect();
        return;
      }

      const payload = await this.jwtService.verifyAsync(token);

      client.data.user = payload;

      // Join phòng cá nhân để nhận cuộc gọi đến ở bất kỳ màn hình nào
      await client.join(`user:${payload.sub}`);

      const conversationIds =
        await this.chatService.getConversationIdsForUser(payload.sub);

      client.data.conversationIds = conversationIds;

      for (const conversationId of conversationIds) {
        await client.join(`conversation:${conversationId}`);
      }

      const becameOnline = this.addOnlineSocket(payload.sub, client.id);

      if (becameOnline) {
        this.emitPresenceToConversations(conversationIds, payload.sub, true);
      }
    } catch {
      client.disconnect();
    }
  }

  async handleDisconnect(client: Socket) {
    const userId = client.data.user?.sub as string | undefined;

    if (!userId) {
      return;
    }

    const conversationIds = Array.isArray(client.data.conversationIds)
      ? (client.data.conversationIds as string[])
      : await this.chatService
          .getConversationIdsForUser(userId)
          .catch(() => []);

    for (const conversationId of conversationIds) {
      this.server.to(`conversation:${conversationId}`).emit('typing', {
        conversationId,
        userId,
        isTyping: false,
      });
    }

    const becameOffline = this.removeOnlineSocket(userId, client.id);

    if (becameOffline) {
      this.emitPresenceToConversations(conversationIds, userId, false);
    }
  }

  // ============================
  // JOIN CONVERSATION
  // ============================

  @SubscribeMessage('joinConversation')
  async joinConversation(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    data: {
      conversationId: string;
    },
  ) {
    const user = client.data.user;

    await this.chatService.assertMember(user.sub, data.conversationId);

    await client.join(`conversation:${data.conversationId}`);

    await this.emitPresenceSnapshot(client, data.conversationId);

    return {
      success: true,
      conversationId: data.conversationId,
    };
  }

  // ============================
  // TYPING
  // ============================

  @SubscribeMessage('typing')
  async typing(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    data: {
      conversationId: string;
      isTyping: boolean;
    },
  ) {
    const user = client.data.user;

    await this.chatService.assertMember(user.sub, data.conversationId);

    client.to(`conversation:${data.conversationId}`).emit('typing', {
      conversationId: data.conversationId,
      userId: user.sub,
      isTyping: data.isTyping === true,
    });

    return {
      success: true,
    };
  }

  // ============================
  // SEND MESSAGE
  // ============================

  @SubscribeMessage('sendMessage')
  async sendMessage(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    data: SendMessageDto & {
      conversationId: string;
    },
  ) {
    const user = client.data.user;

    const message = await this.chatService.sendMessage(
      user.sub,
      data.conversationId,
      data,
    );

    this.emitNewMessage(data.conversationId, message);

    return message;
  }

  // ============================
  // VOICE CALL SIGNALING
  // ============================

  @SubscribeMessage('call:invite')
  async handleCallInvite(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    data: {
      conversationId: string;
      callId: string;
      targetUserId?: string;
      callerName: string;
      callerAvatarUrl?: string | null;
      callerAvatar?: string | null;
      jobTitle?: string | null;
    },
  ) {
    const user = client.data.user;
    await this.chatService.assertMember(user.sub, data.conversationId);

    if (
      data.targetUserId &&
      !this.onlineSocketsByUser.has(data.targetUserId)
    ) {
      client.emit('call:unavailable', {
        conversationId: data.conversationId,
        callId: data.callId,
        targetUserId: data.targetUserId,
      });
      return { success: false, reason: 'unavailable' };
    }

    client.emit('call:ringing', {
      conversationId: data.conversationId,
      callId: data.callId,
    });

    const incomingPayload = {
      conversationId: data.conversationId,
      callId: data.callId,
      callerId: user.sub,
      callerName: data.callerName,
      callerAvatarUrl: data.callerAvatarUrl ?? data.callerAvatar ?? null,
      jobTitle: data.jobTitle ?? null,
    };

    if (data.targetUserId) {
      this.server
        .to(`user:${data.targetUserId}`)
        .emit('call:incoming', incomingPayload);
    } else {
      client
        .to(`conversation:${data.conversationId}`)
        .emit('call:incoming', incomingPayload);
    }

    return { success: true };
  }

  @SubscribeMessage('call:respond')
  async handleCallRespond(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    data: {
      conversationId: string;
      callId: string;
      callerId?: string;
      accepted: boolean;
      reason?: string;
    },
  ) {
    const user = client.data.user;
    await this.chatService.assertMember(user.sub, data.conversationId);

    const eventName = data.accepted === true ? 'call:accepted' : 'call:rejected';
    const payload = {
      conversationId: data.conversationId,
      callId: data.callId,
      responderId: user.sub,
      reason: data.reason,
    };

    if (data.callerId) {
      this.server.to(`user:${data.callerId}`).emit(eventName, payload);
    } else {
      client.to(`conversation:${data.conversationId}`).emit(eventName, payload);
    }

    return { success: true };
  }

  @SubscribeMessage('call:end')
  async handleCallEnd(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    data: {
      conversationId: string;
      callId: string;
      targetUserId?: string;
      reason?: string;
      durationSeconds?: number;
    },
  ) {
    const user = client.data.user;
    await this.chatService.assertMember(user.sub, data.conversationId);

    const payload = {
      conversationId: data.conversationId,
      callId: data.callId,
      endedBy: user.sub,
      reason: data.reason ?? 'hangup',
      durationSeconds: data.durationSeconds ?? 0,
    };

    if (data.targetUserId) {
      this.server.to(`user:${data.targetUserId}`).emit('call:ended', payload);
    } else {
      client.to(`conversation:${data.conversationId}`).emit('call:ended', payload);
    }

    return { success: true };
  }

  // ============================
  // PUBLIC HELPERS
  // ============================

  emitNewMessage(conversationId: string, message: unknown) {
    this.server.to(`conversation:${conversationId}`).emit('newMessage', message);
  }

  emitMessageUpdated(conversationId: string, message: unknown) {
    this.server
      .to(`conversation:${conversationId}`)
      .emit('messageUpdated', message);
  }

  emitConversationRead(
    conversationId: string,
    userId: string,
    lastReadAt: Date,
  ) {
    this.server.to(`conversation:${conversationId}`).emit('conversationRead', {
      conversationId,
      userId,
      lastReadAt: lastReadAt.toISOString(),
    });
  }

  // ============================
  // PRESENCE HELPERS
  // ============================

  private addOnlineSocket(userId: string, socketId: string) {
    let sockets = this.onlineSocketsByUser.get(userId);

    const wasOffline = !sockets || sockets.size === 0;

    if (!sockets) {
      sockets = new Set<string>();
      this.onlineSocketsByUser.set(userId, sockets);
    }

    sockets.add(socketId);

    return wasOffline;
  }

  private removeOnlineSocket(userId: string, socketId: string) {
    const sockets = this.onlineSocketsByUser.get(userId);

    if (!sockets) {
      return false;
    }

    sockets.delete(socketId);

    if (sockets.size > 0) {
      return false;
    }

    this.onlineSocketsByUser.delete(userId);

    return true;
  }

  private emitPresenceToConversations(
    conversationIds: string[],
    userId: string,
    isOnline: boolean,
  ) {
    for (const conversationId of conversationIds) {
      this.server.to(`conversation:${conversationId}`).emit('presence', {
        conversationId,
        userId,
        isOnline,
      });
    }
  }

  private async emitPresenceSnapshot(
    client: Socket,
    conversationId: string,
  ) {
    const room = `conversation:${conversationId}`;

    const sockets = await this.server.in(room).fetchSockets();

    const onlineUserIds = [
      ...new Set(
        sockets
          .map((socket) => socket.data.user?.sub as string | undefined)
          .filter((userId): userId is string => Boolean(userId)),
      ),
    ];

    client.emit('presenceSnapshot', {
      conversationId,
      onlineUserIds,
    });
  }
}