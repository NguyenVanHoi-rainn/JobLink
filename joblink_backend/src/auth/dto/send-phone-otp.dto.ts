import { IsNotEmpty, IsString } from 'class-validator';

export class SendPhoneOtpDto {
  @IsString()
  @IsNotEmpty({ message: 'Vui lòng nhập số điện thoại' })
  phone!: string;
}