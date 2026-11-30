import { IsIn } from 'class-validator';

export class RecordAttendanceDto {
  @IsIn(['COMPLETED', 'NO_SHOW', 'CANCELLED'])
  status: 'COMPLETED' | 'NO_SHOW' | 'CANCELLED';
}