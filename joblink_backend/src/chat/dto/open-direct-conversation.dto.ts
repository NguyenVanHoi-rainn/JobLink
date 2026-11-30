import { IsUUID } from 'class-validator';

export class OpenDirectConversationDto {
  @IsUUID('4', { message: 'targetUserId không hợp lệ' })
  targetUserId: string;
}