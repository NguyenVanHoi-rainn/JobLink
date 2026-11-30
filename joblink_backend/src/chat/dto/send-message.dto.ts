import {
  IsDateString,
  IsEnum,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';

export enum MessageTypeDto {
  TEXT = 'TEXT',
  IMAGE = 'IMAGE',
  FILE = 'FILE',
  APPOINTMENT_CARD = 'APPOINTMENT_CARD',
  CALL_LOG = 'CALL_LOG',
}

export class SendMessageDto {
  @IsOptional()
  @IsString()
  content?: string;

  @IsOptional()
  @IsEnum(MessageTypeDto)
  messageType?: MessageTypeDto;

  @IsOptional()
  @IsString()
  fileUrl?: string;

  @IsOptional()
  @IsUUID('4')
  replyToId?: string;

  // =====================================================
  // APPOINTMENT CARD FIELDS
  // =====================================================

  @IsOptional()
  @IsString()
  appointmentTitle?: string;

  @IsOptional()
  @IsDateString()
  appointmentTime?: string;

  @IsOptional()
  @IsString()
  appointmentLocation?: string;

  @IsOptional()
  @IsString()
  appointmentNote?: string;
}