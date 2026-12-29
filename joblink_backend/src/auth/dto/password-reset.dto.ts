import {
  IsEmail,
  IsNotEmpty,
  IsString,
  Matches,
  MaxLength,
  MinLength,
} from 'class-validator';

export class ForgotPasswordDto {
  @IsString({ message: 'Vui lòng nhập email' })
  @IsNotEmpty({ message: 'Vui lòng nhập email' })
  @IsEmail({}, { message: 'Email không đúng định dạng' })
  @MaxLength(255, { message: 'Email không hợp lệ' })
  email!: string;
}

export class VerifyResetOtpDto {
  @IsString({ message: 'Vui lòng nhập email' })
  @IsNotEmpty({ message: 'Vui lòng nhập email' })
  @IsEmail({}, { message: 'Email không đúng định dạng' })
  @MaxLength(255, { message: 'Email không hợp lệ' })
  email!: string;

  @IsString({ message: 'Vui lòng nhập mã OTP' })
  @Matches(/^\d{6}$/, { message: 'Mã OTP phải gồm đúng 6 chữ số' })
  otp!: string;
}

export class ResetPasswordDto {
  @IsString({ message: 'Thiếu mã xác thực đặt lại mật khẩu' })
  @IsNotEmpty({ message: 'Thiếu mã xác thực đặt lại mật khẩu' })
  resetToken!: string;

  @IsString({ message: 'Vui lòng nhập mật khẩu mới' })
  @MinLength(8, { message: 'Mật khẩu phải có ít nhất 8 ký tự' })
  @MaxLength(128, { message: 'Mật khẩu không được vượt quá 128 ký tự' })
  @Matches(/^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).+$/, {
    message:
      'Mật khẩu phải có chữ hoa, chữ thường, chữ số và ký tự đặc biệt',
  })
  newPassword!: string;
}