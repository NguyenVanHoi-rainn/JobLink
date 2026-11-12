import {
  Body,
  Controller,
  Delete,
  DefaultValuePipe,
  Get,
  Param,
  ParseIntPipe,
  ParseUUIDPipe,
  Post,
  Put,
  Query,
  Patch,
  UseGuards,
  BadRequestException,
  UploadedFile,
  UseInterceptors,
} from '@nestjs/common';


import { ChatService } from './chat.service.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';

import { CreatePrivateConversationDto } from './dto/create-private-conversation.dto.js';
import { SendMessageDto,
        MessageTypeDto,
    } from './dto/send-message.dto.js';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import { extname } from 'path';
import { ChatGateway } from './chat.gateway.js';
import { EditMessageDto } from './dto/edit-message.dto.js';
import { ReactToMessageDto } from './dto/react-to-message.dto.js';

@Controller('conversations')
@UseGuards(JwtAuthGuard)
export class ChatController {
  constructor(
    private readonly chatService:
      ChatService,

    private readonly chatGateway:
    ChatGateway,
  ) {}

  @Post('private')
  createPrivateConversation(
    @CurrentUser()
    user: any,

    @Body()
    dto: CreatePrivateConversationDto,
  ) {
    return this.chatService.createPrivateConversation(
      user.sub,
      dto,
    );
  }

  @Post('application/:applicationId')
  createApplicationConversation(
    @CurrentUser() user: any,
    @Param('applicationId', ParseUUIDPipe) applicationId: string,
  ) {
    return this.chatService.createApplicationConversation(
      user.sub,
      applicationId,
    );
  }

  @Get()
  getMyConversations(
    @CurrentUser()
    user: any,
  ) {
    return this.chatService.getMyConversations(
      user.sub,
    );
  }

  @Get(':id/messages')
  getMessages(
    @CurrentUser()
    user: any,

    @Param(
      'id',
      ParseUUIDPipe,
    )
    id: string,

    @Query(
      'page',
      new DefaultValuePipe(1),
      ParseIntPipe,
    )
    page: number,

    @Query(
      'limit',
      new DefaultValuePipe(50),
      ParseIntPipe,
    )
    limit: number,
  ) {
    return this.chatService.getMessages(
      user.sub,
      id,
      page,
      limit,
    );
  }

  @Patch(':id/read')
  async markConversationRead(
    @CurrentUser()
    user: any,

    @Param(
      'id',
      ParseUUIDPipe,
    )
    id: string,
  ) {
    const result =
      await this.chatService
        .markConversationRead(
          user.sub,
          id,
        );

    this.chatGateway
      .emitConversationRead(
        id,
        user.sub,
        result.lastReadAt,
      );

    return result;
  }

  @Post(':id/messages')
  async sendMessage(
    @CurrentUser()
    user: any,

    @Param(
      'id',
      ParseUUIDPipe,
    )
    id: string,

    @Body()
    dto: SendMessageDto,
  ) {
    const message =
      await this.chatService.sendMessage(
        user.sub,
        id,
        dto,
      );

    this.chatGateway.emitNewMessage(
      id,
      message,
    );

    return message;
  }

  @Patch(':id/messages/:messageId')
  async editMessage(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Param('messageId', ParseUUIDPipe) messageId: string,
    @Body() dto: EditMessageDto,
  ) {
    const message = await this.chatService.editMessage(
      user.sub,
      id,
      messageId,
      dto.content,
    );
    this.chatGateway.emitMessageUpdated(id, message);
    return message;
  }

  @Delete(':id/messages/:messageId')
  async recallMessage(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Param('messageId', ParseUUIDPipe) messageId: string,
  ) {
    const message = await this.chatService.recallMessage(
      user.sub,
      id,
      messageId,
    );
    this.chatGateway.emitMessageUpdated(id, message);
    return message;
  }

  @Put(':id/messages/:messageId/reaction')
  async reactToMessage(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Param('messageId', ParseUUIDPipe) messageId: string,
    @Body() dto: ReactToMessageDto,
  ) {
    const message = await this.chatService.toggleMessageReaction(
      user.sub,
      id,
      messageId,
      dto.emoji,
    );
    this.chatGateway.emitMessageUpdated(id, message);
    return message;
  }

  @Post('selected-group')
    createSelectedGroup(
      @CurrentUser() user: any,
      @Body() body: { jobId: string; groupName?: string; workerUserIds: string[] },
    ) {
      return this.chatService.createSelectedGroup(
        user.sub,
        body.jobId,
          {
            groupName: body.groupName,
            workerUserIds: body.workerUserIds,
          },
        );
    }

  @Post(':id/files')
  @UseInterceptors(
  FileInterceptor('file', {
      storage: diskStorage({
      destination: './uploads/chat',

      filename: (
          req,
          file,
          callback,
      ) => {
          const uniqueName =
          `${Date.now()}-${Math.round(
              Math.random() * 1e9,
          )}`;

          callback(
          null,
          `${uniqueName}${extname(file.originalname)}`,
          );
      },
      }),

      limits: {
      fileSize: 10 * 1024 * 1024,
      },
  }),
  )
  async sendFile(
  @CurrentUser()
  user: any,

  @Param('id', ParseUUIDPipe)
  id: string,

  @UploadedFile()
  file: Express.Multer.File,
  ) {
  if (!file) {
      throw new BadRequestException(
      'Vui lòng chọn file',
      );
  }

  const imageTypes = [
      'image/jpeg',
      'image/png',
      'image/webp',
  ];

  const messageType: MessageTypeDto =
      imageTypes.includes(file.mimetype)
          ? MessageTypeDto.IMAGE
          : MessageTypeDto.FILE;

  const message =
    await this.chatService.sendMessage(
      user.sub,
      id,
      {
        messageType,
        fileUrl:
          `uploads/chat/${file.filename}`,
      },
    );

  this.chatGateway.emitNewMessage(
    id,
    message,
  );

  return message;
  }
}