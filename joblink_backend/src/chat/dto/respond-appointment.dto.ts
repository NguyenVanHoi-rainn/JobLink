import { IsIn } from 'class-validator';

export class RespondAppointmentDto {
  @IsIn(['CONFIRMED', 'DECLINED'])
  status: 'CONFIRMED' | 'DECLINED';
}