import {
  IsEmail,
  IsEnum,
  IsNotEmpty,
  IsOptional,
  IsString,
  MinLength,
} from 'class-validator';
import { EmployerType } from '../../generated/prisma/client.js';

export enum RegisterRole {
  WORKER = 'WORKER',
  EMPLOYER = 'EMPLOYER',
}

export class RegisterDto {
  @IsEmail()
  email: string;

  @IsString()
  @MinLength(6)
  password: string;

  @IsEnum(RegisterRole)
  role: RegisterRole;

  @IsString()
  @IsNotEmpty()
  name: string;

  @IsOptional()
  @IsEnum(EmployerType)
  employerType?: EmployerType;

  @IsOptional()
  @IsString()
  phone?: string;
}
