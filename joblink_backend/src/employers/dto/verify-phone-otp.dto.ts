import { IsString, Matches } from 'class-validator';

export class VerifyPhoneOtpDto {
  @IsString()
  @Matches(/^\d{4,8}$/, {
    message: 'Mã OTP không đúng định dạng',
  })
  code: string;
}
