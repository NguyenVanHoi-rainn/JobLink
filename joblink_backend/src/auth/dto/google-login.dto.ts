import {
  IsEnum,
  IsNotEmpty,
  IsOptional,
  IsString,
  Matches,
} from 'class-validator';
import { RegisterRole } from './register.dto.js';

export enum GoogleEmployerType {
  COMPANY = 'COMPANY',
  INDIVIDUAL = 'INDIVIDUAL',
}

export class GoogleLoginDto {
  @IsString()
  @IsNotEmpty({ message: 'Thiếu idToken từ Google' })
  idToken!: string;

  @IsOptional()
  @IsEnum(RegisterRole, {
    message: 'Vai trò chỉ được là WORKER hoặc EMPLOYER',
  })
  role?: RegisterRole;

  @IsOptional()
  @IsEnum(GoogleEmployerType, {
    message: 'Loại nhà tuyển dụng chỉ được là COMPANY hoặc INDIVIDUAL',
  })
  employerType?: GoogleEmployerType;

  @IsOptional()
  @IsString()
  @Matches(/^(?:\+84|84|0)\d{9,10}$/, {
    message: 'Số điện thoại chưa đúng định dạng',
  })
  phone?: string;
}