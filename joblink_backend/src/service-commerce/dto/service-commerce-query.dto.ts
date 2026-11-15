import { Type } from 'class-transformer';
import {
  IsEnum,
  IsInt,
  IsOptional,
  Max,
  Min,
} from 'class-validator';
import {
  EntitlementStatus,
  PaymentStatus,
  ServiceOrderStatus,
} from '../../generated/prisma/client.js';

export class ServiceCommerceQueryDto {
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(100)
  limit?: number;
}

export class ServiceOrderQueryDto extends ServiceCommerceQueryDto {
  @IsOptional()
  @IsEnum(ServiceOrderStatus)
  status?: ServiceOrderStatus;
}

export class PaymentTransactionQueryDto extends ServiceCommerceQueryDto {
  @IsOptional()
  @IsEnum(PaymentStatus)
  status?: PaymentStatus;
}

export class EmployerEntitlementQueryDto extends ServiceCommerceQueryDto {
  @IsOptional()
  @IsEnum(EntitlementStatus)
  status?: EntitlementStatus;
}
