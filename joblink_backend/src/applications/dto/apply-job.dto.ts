import {
  ArrayMaxSize,
  ArrayUnique,
  IsArray,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
} from 'class-validator';
import { Type } from 'class-transformer';

export class ApplyJobDto {
  @IsOptional()
  @IsUUID('4')
  cvId?: string;

  @IsOptional()
  @IsString()
  note?: string;

  @IsOptional()
  @IsArray()
  @ArrayUnique()
  @IsUUID('4', { each: true })
  selectedShiftIds?: string[];

  @IsOptional()
  @IsArray()
  @ArrayUnique()
  @ArrayMaxSize(3)
  @IsUUID('4', { each: true })
  selectedBranchIds?: string[];

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  currentLat?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  currentLng?: number;
}