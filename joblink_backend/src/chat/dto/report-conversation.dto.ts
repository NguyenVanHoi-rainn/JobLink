import { IsNotEmpty, IsOptional, IsString, MaxLength } from 'class-validator';

export class ReportConversationDto {
  @IsString()
  @IsNotEmpty({ message: 'Vui lòng chọn lý do báo cáo' })
  @MaxLength(255)
  reason: string;

  @IsOptional()
  @IsString()
  @MaxLength(1000)
  description?: string;
}