import {
  IsNotEmpty,
  IsOptional,
  IsString,
  Matches,
  MaxLength,
} from 'class-validator';

export class VerifyPhoneOtpDto {
  @IsString()
  @IsNotEmpty({ message: 'Vui lòng nhập số điện thoại' })
  phone!: string;

  @IsString()
  @Matches(/^\d{6}$/, { message: 'Mã OTP phải gồm đúng 6 chữ số' })
  otp!: string;

  @IsOptional()
  @IsString()
  @MaxLength(150, { message: 'Họ và tên tối đa 150 ký tự' })
  fullName?: string;
}