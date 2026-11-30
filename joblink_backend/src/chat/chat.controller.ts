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
import { SendMessageDto, MessageTypeDto } from './dto/send-message.dto.js';
import { FileInterceptor } from '@nestjs/platform-express';
import { diskStorage } from 'multer';
import { extname } from 'path';
import { ChatGateway } from './chat.gateway.js';
import { EditMessageDto } from './dto/edit-message.dto.js';
import { ReactToMessageDto } from './dto/react-to-message.dto.js';
import { RespondAppointmentDto } from './dto/respond-appointment.dto.js';
import { AddSelectedGroupMembersDto } from './dto/add-selected-group-members.dto.js';
import { UpdateConversationSettingsDto } from './dto/update-conversation-settings.dto.js';
import { ReportConversationDto } from './dto/report-conversation.dto.js';
import { OpenDirectConversationDto } from './dto/open-direct-conversation.dto.js';

@Controller('conversations')
@UseGuards(JwtAuthGuard)
export class ChatController {
  constructor(
    private readonly chatService: ChatService,
    private readonly chatGateway: ChatGateway,
  ) {}

  @Post('private')
  createPrivateConversation(
    @CurrentUser() user: any,
    @Body() dto: CreatePrivateConversationDto,
  ) {
    return this.chatService.createPrivateConversation(user.sub, dto);
  }

  @Post('direct')
  openDirectConversation(
    @CurrentUser() user: any,
    @Body() dto: OpenDirectConversationDto,
  ) {
    return this.chatService.openDirectConversation(user.sub, dto);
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

  @Post('selected-group')
  createSelectedGroup(
    @CurrentUser() user: any,
    @Body()
    body: { jobId: string; groupName?: string; workerUserIds: string[] },
  ) {
    return this.chatService.createSelectedGroup(user.sub, body.jobId, {
      groupName: body.groupName,
      workerUserIds: body.workerUserIds,
    });
  }

  @Post('selected-group/:groupId/members')
  addSelectedGroupMembers(
    @CurrentUser() user: any,
    @Param('groupId', ParseUUIDPipe) groupId: string,
    @Body() dto: AddSelectedGroupMembersDto,
  ) {
    return this.chatService.addSelectedGroupMembers(user.sub, groupId, dto);
  }

  @Delete('selected-group/:groupId/members/:memberUserId')
  removeSelectedGroupMember(
    @CurrentUser() user: any,
    @Param('groupId', ParseUUIDPipe) groupId: string,
    @Param('memberUserId', ParseUUIDPipe) memberUserId: string,
  ) {
    return this.chatService.removeSelectedGroupMember(
      user.sub,
      groupId,
      memberUserId,
    );
  }

  @Get('job/:jobId/applicant-group')
  getApplicantGroup(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
  ) {
    return this.chatService.getApplicantGroup(user.sub, jobId);
  }

  @Get('job/:jobId/groups')
  getJobGroups(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
  ) {
    return this.chatService.getJobGroups(user.sub, jobId);
  }

  @Get('users/by-phone')
  findUserByPhone(@CurrentUser() user: any, @Query('phone') phone: string) {
    return this.chatService.findUserByPhone(user.sub, phone);
  }

  @Get()
  getMyConversations(@CurrentUser() user: any) {
    return this.chatService.getMyConversations(user.sub);
  }

  @Get(':id')
  getConversationDetails(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.chatService.getConversationDetails(user.sub, id);
  }

  @Patch(':id/settings')
  updateConversationSettings(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateConversationSettingsDto,
  ) {
    return this.chatService.updateConversationSettings(user.sub, id, dto);
  }

  @Post(':id/report')
  reportConversation(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ReportConversationDto,
  ) {
    return this.chatService.reportConversation(user.sub, id, dto);
  }

  @Get(':id/quick-templates')
  getQuickChatTemplates(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.chatService.getQuickChatTemplates(user.sub, id);
  }

  @Get(':id/messages')
  getMessages(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Query('page', new DefaultValuePipe(1), ParseIntPipe) page: number,
    @Query('limit', new DefaultValuePipe(50), ParseIntPipe) limit: number,
  ) {
    return this.chatService.getMessages(user.sub, id, page, limit);
  }

  @Patch(':id/read')
  async markConversationRead(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    const result = await this.chatService.markConversationRead(user.sub, id);

    this.chatGateway.emitConversationRead(id, user.sub, result.lastReadAt);

    return result;
  }

  @Post(':id/messages')
  async sendMessage(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: SendMessageDto,
  ) {
    const message = await this.chatService.sendMessage(user.sub, id, dto);

    this.chatGateway.emitNewMessage(id, message);

    return message;
  }

  @Patch(':id/appointments/:appointmentId/respond')
  async respondToAppointment(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Param('appointmentId', ParseUUIDPipe) appointmentId: string,
    @Body() dto: RespondAppointmentDto,
  ) {
    const result = await this.chatService.respondToAppointment(
      user.sub,
      id,
      appointmentId,
      dto,
    );

    if (result.message) {
      this.chatGateway.emitMessageUpdated(id, result.message);
    }

    return result;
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

  @Post(':id/files')
  @UseInterceptors(
    FileInterceptor('file', {
      storage: diskStorage({
        destination: './uploads/chat',
        filename: (req, file, callback) => {
          const uniqueName = `${Date.now()}-${Math.round(
            Math.random() * 1e9,
          )}`;

          callback(null, `${uniqueName}${extname(file.originalname)}`);
        },
      }),
      limits: {
        fileSize: 10 * 1024 * 1024,
      },
    }),
  )
  async sendFile(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @UploadedFile() file: Express.Multer.File,
  ) {
    if (!file) {
      throw new BadRequestException('Vui lòng chọn file');
    }

    const imageTypes = ['image/jpeg', 'image/png', 'image/webp'];

    const messageType: MessageTypeDto = imageTypes.includes(file.mimetype)
      ? MessageTypeDto.IMAGE
      : MessageTypeDto.FILE;

    const message = await this.chatService.sendMessage(user.sub, id, {
      messageType,
      fileUrl: `uploads/chat/${file.filename}`,
    });

    this.chatGateway.emitNewMessage(id, message);

    return message;
  }
}