import { Type } from 'class-transformer';
import {
  IsIn,
  IsInt,
  IsNumber,
  IsOptional,
  IsString,
  Max,
  Min,
} from 'class-validator';

export class ListEmployersDto {
  @IsOptional()
  @IsString()
  q?: string;

  @IsOptional()
  @IsIn(['COMPANY', 'INDIVIDUAL'])
  employerType?: 'COMPANY' | 'INDIVIDUAL';

  @IsOptional()
  @IsString()
  industry?: string;

  @IsOptional()
  @IsIn(['true', 'false'])
  verifiedOnly?: 'true' | 'false';

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(1)
  @Max(5)
  minRating?: number;

  @IsOptional()
  @IsIn(['rating', 'jobs', 'newest'])
  sort?: 'rating' | 'jobs' | 'newest';

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  page?: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(50)
  limit?: number;
}