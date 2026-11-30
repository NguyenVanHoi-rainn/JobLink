import { IsIn } from 'class-validator';

export class RespondJobInvitationDto {
  @IsIn(['ACCEPT', 'DECLINE'])
  action: 'ACCEPT' | 'DECLINE';
}