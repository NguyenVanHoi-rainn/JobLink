import { IsBoolean, IsOptional } from 'class-validator';

export class UpdateConversationSettingsDto {
  @IsOptional()
  @IsBoolean()
  isPinned?: boolean;

  @IsOptional()
  @IsBoolean()
  isMuted?: boolean;

  @IsOptional()
  @IsBoolean()
  isHidden?: boolean;

  @IsOptional()
  @IsBoolean()
  markedUnread?: boolean;

  @IsOptional()
  @IsBoolean()
  deleted?: boolean;
}