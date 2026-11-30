import { Type } from 'class-transformer';
import {
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  Max,
  Min,
} from 'class-validator';

export class SearchAvailableWorkersDto {
  @IsOptional()
  @IsUUID('4')
  jobId?: string;

  @IsOptional()
  @IsUUID('4')
  skillId?: string;

  @IsOptional()
  @IsUUID('4')
  categoryId?: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  @Max(100)
  maxDistanceKm?: number;

  @IsOptional()
  @IsString()
  onlyAvailableNow?: string;
}