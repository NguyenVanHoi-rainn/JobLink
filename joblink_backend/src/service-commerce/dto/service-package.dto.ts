import {
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsEnum,
  IsInt,
  Matches,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';
import {
  EmployerType,
  ServicePackageKind,
} from '../../generated/prisma/client.js';

export class ServicePackageBenefitDto {
  @IsString()
  @MaxLength(80)
  @Matches(/^[a-z][a-z0-9._-]*$/)
  key: string;

  @IsString()
  @MaxLength(120)
  label: string;

  @IsInt()
  @Min(1)
  @Max(1000000000)
  quantity: number;

  @IsString()
  @MaxLength(30)
  @Matches(/^[a-zA-Z][a-zA-Z0-9_-]*$/)
  unit: string;

  @IsOptional()
  @IsInt()
  @Min(1)
  @Max(36500)
  durationDays?: number | null;
}

export class ServicePackageDto {
  @IsString()
  @MaxLength(60)
  @Matches(/^[A-Z0-9][A-Z0-9_-]*$/)
  code: string;

  @IsString()
  @MaxLength(120)
  name: string;

  @IsOptional()
  @IsString()
  @MaxLength(4000)
  description?: string | null;

  @IsEnum(ServicePackageKind)
  kind: ServicePackageKind;

  @IsInt()
  @Min(1)
  @Max(1000000000)
  priceVnd: number;

  @IsArray()
  @ArrayUnique()
  @IsEnum(EmployerType, { each: true })
  availableTo: EmployerType[];

  @IsBoolean()
  isActive: boolean;

  @IsInt()
  @Min(0)
  @Max(1000000)
  sortOrder: number;

  @IsArray()
  @ArrayMinSize(1)
  @ArrayUnique((benefit: ServicePackageBenefitDto) => benefit.key)
  @ValidateNested({ each: true })
  @Type(() => ServicePackageBenefitDto)
  benefits: ServicePackageBenefitDto[];
}
