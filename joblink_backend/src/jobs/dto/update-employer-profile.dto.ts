import {
  IsEnum,
  IsNotEmpty,
  IsOptional,
  IsPhoneNumber,
  IsString,
  MaxLength,
  IsUrl,
  Matches,
  ValidateIf,
} from 'class-validator';
import { EmployerType } from '../../generated/prisma/client.js';

export class UpdateEmployerProfileDto {
  @ValidateIf((_, value: EmployerType | null | undefined) => value !== undefined)
  @IsEnum(EmployerType)
  employerType?: EmployerType;

  @IsOptional()
  @IsString()
  @IsNotEmpty()
  @MaxLength(255)
  companyName?: string;

  @IsOptional()
  @IsString()
  @MaxLength(150)
  contactName?: string;

  @IsOptional()
  @IsString()
  @MaxLength(20)
  @IsPhoneNumber('VN')
  phone?: string;

  @IsOptional()
  @IsString()
  description?: string;

  @IsOptional()
  @IsString()
  @MaxLength(255)
  address?: string;

  @IsOptional()
  @ValidateIf((_, value: string | null | undefined) => value !== '')
  @IsString()
  @Matches(/^(https?:\/\/.+|\/?uploads\/.+)$/, {
    message: 'avatarUrl phải là đường dẫn ảnh hợp lệ',
  })
  avatarUrl?: string;

  @IsOptional()
  @IsString()
  @MaxLength(100)
  taxCode?: string;

  @IsOptional()
  @IsString()
  @MaxLength(150)
  industry?: string;

  @IsOptional()
  @IsString()
  @MaxLength(50)
  companySize?: string;

  @IsOptional()
  @ValidateIf((_, value: string | null | undefined) => value !== '')
  @IsUrl({ require_protocol: true })
  @MaxLength(255)
  website?: string;
}