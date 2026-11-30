import { IsBoolean, IsUUID } from 'class-validator';

export class CreateQuickRatingDto {
  @IsUUID('4')
  appointmentId: string;

  @IsBoolean()
  isPositive: boolean;
}