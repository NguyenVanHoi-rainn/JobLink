import {
  ArrayMaxSize,
  ArrayUnique,
  IsArray,
  IsBoolean,
  IsDateString,
  IsIn,
  IsInt,
  IsMilitaryTime,
  IsNotEmpty,
  IsNumber,
  IsOptional,
  IsPositive,
  IsString,
  IsUUID,
  Max,
  Min,
  ValidateNested,
} from 'class-validator';

import { Type } from 'class-transformer';

export type SalaryTypeDto =
  | 'HOURLY'
  | 'DAILY'
  | 'SHIFT'
  | 'MONTHLY'
  | 'FIXED';

export type ShiftTypeDto =
  | 'MORNING'
  | 'AFTERNOON'
  | 'EVENING'
  | 'NIGHT'
  | 'FLEXIBLE';

export type WorkTypeDto =
  | 'PART_TIME'
  | 'FULL_TIME'
  | 'TEMPORARY'
  | 'INTERNSHIP';

export type PayoutFrequencyDto =
  | 'AFTER_SHIFT'
  | 'WEEKLY'
  | 'MONTHLY';

export type ExperienceLevelDto =
  | 'NO_EXPERIENCE'
  | 'LESS_THAN_1_YEAR'
  | 'ONE_TO_THREE_YEARS'
  | 'THREE_TO_FIVE_YEARS'
  | 'MORE_THAN_FIVE_YEARS';

export type JobDayOfWeekDto =
  | 'MONDAY'
  | 'TUESDAY'
  | 'WEDNESDAY'
  | 'THURSDAY'
  | 'FRIDAY'
  | 'SATURDAY'
  | 'SUNDAY';

export type JobHireModeDto = 'MANUAL' | 'INSTANT_BOOK';

export type ShiftSelectionModeDto = 'FLEXIBLE_SHIFT' | 'FIXED_PACKAGE';

export class CreateJobBranchDto {
  @IsString()
  @IsNotEmpty()
  branchName: string;

  @IsString()
  @IsNotEmpty()
  address: string;

  @Type(() => Number)
  @IsNumber()
  latitude: number;

  @Type(() => Number)
  @IsNumber()
  longitude: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  headcount?: number;
}

export class CreateJobShiftDto {
  @IsString()
  @IsNotEmpty()
  label: string;

  @IsOptional()
  @IsIn([
    'MONDAY',
    'TUESDAY',
    'WEDNESDAY',
    'THURSDAY',
    'FRIDAY',
    'SATURDAY',
    'SUNDAY',
  ])
  dayOfWeek?: JobDayOfWeekDto;

  @IsOptional()
  @IsDateString()
  shiftDate?: string;

  @Type(() => Number)
  @IsInt()
  @Min(0)
  @Max(1440)
  startMinute: number;

  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(2880)
  endMinute: number;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  headcount?: number;
}

export class CreateJobDto {
  // =====================================================
  // BASIC
  // =====================================================

  @IsString()
  @IsNotEmpty()
  title: string;

  @IsString()
  @IsNotEmpty()
  description: string;

  @IsOptional()
  @IsString()
  requirements?: string;

  @IsUUID('4')
  categoryId: string;

  // =====================================================
  // SALARY
  // =====================================================

  @Type(() => Number)
  @IsNumber()
  @IsPositive()
  salary: number;

  @IsIn(['HOURLY', 'DAILY', 'SHIFT', 'MONTHLY', 'FIXED'])
  salaryType: SalaryTypeDto;

  // =====================================================
  // LOCATION
  // =====================================================

  @IsString()
  @IsNotEmpty()
  location: string;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  latitude?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  longitude?: number;

  // =====================================================
  // WORK SCHEDULE
  // =====================================================

  @IsIn(['MORNING', 'AFTERNOON', 'EVENING', 'NIGHT', 'FLEXIBLE'])
  shiftType: ShiftTypeDto;

  @IsMilitaryTime()
  startTime: string;

  @IsMilitaryTime()
  endTime: string;

  @IsArray()
  @ArrayUnique()
  @IsIn(
    [
      'MONDAY',
      'TUESDAY',
      'WEDNESDAY',
      'THURSDAY',
      'FRIDAY',
      'SATURDAY',
      'SUNDAY',
    ],
    {
      each: true,
    },
  )
  workDays: JobDayOfWeekDto[];

  // =====================================================
  // CV
  // =====================================================

  @IsOptional()
  @IsBoolean()
  cvRequired?: boolean;

  // =====================================================
  // DEADLINE
  // =====================================================

  @IsOptional()
  @IsDateString()
  deadline?: string;

  // =====================================================
  // SKILLS (CHỌN CÓ SẴN HOẶC TỰ TẠO THÊM)
  // =====================================================

  @IsOptional()
  @IsArray()
  @ArrayUnique()
  @IsUUID('4', {
    each: true,
  })
  skillIds?: string[];

  @IsOptional()
  @IsArray()
  @ArrayUnique()
  @IsString({ each: true })
  customSkills?: string[];

  // ====================================================
  // WORK TYPE & SHIFT
  // ====================================================

  @IsOptional()
  @IsIn(['PART_TIME', 'FULL_TIME', 'TEMPORARY', 'INTERNSHIP'])
  workType?: WorkTypeDto;

  @IsOptional()
  @IsBoolean()
  flexibleSchedule?: boolean;

  // ====================================================
  // PAYOUT & CONTACT
  // ====================================================

  @IsOptional()
  @IsIn(['AFTER_SHIFT', 'WEEKLY', 'MONTHLY'])
  payoutFrequency?: PayoutFrequencyDto;

  @IsOptional()
  @IsString()
  contactPerson?: string;

  @IsOptional()
  @IsString()
  contactPhone?: string;

  // ====================================================
  // EXPERIENCE & BENEFITS & HEADCOUNT
  // ====================================================

  @IsOptional()
  @IsIn([
    'NO_EXPERIENCE',
    'LESS_THAN_1_YEAR',
    'ONE_TO_THREE_YEARS',
    'THREE_TO_FIVE_YEARS',
    'MORE_THAN_FIVE_YEARS',
  ])
  experienceLevel?: ExperienceLevelDto;

  @IsOptional()
  @IsString()
  benefits?: string;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  headcount?: number;

  // ====================================================
  // HIGH-VOLUME PART-TIME (MULTI-BRANCH, SHIFT, INSTANT BOOK)
  // ====================================================

  @IsOptional()
  @IsIn(['MANUAL', 'INSTANT_BOOK'])
  hireMode?: JobHireModeDto;

  @IsOptional()
  @IsIn(['FLEXIBLE_SHIFT', 'FIXED_PACKAGE'])
  shiftSelectionMode?: ShiftSelectionModeDto;

  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  minShiftsPerWeek?: number;

  @IsOptional()
  @IsBoolean()
  autoCloseWhenFull?: boolean;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0.5)
  maxRadiusKm?: number;

  @IsOptional()
  @Type(() => Number)
  @IsNumber()
  @Min(0)
  @Max(100)
  minReliabilityScore?: number;

  @IsOptional()
  @IsBoolean()
  requireReconfirm?: boolean;

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(30)
  @ValidateNested({ each: true })
  @Type(() => CreateJobBranchDto)
  branches?: CreateJobBranchDto[];

  @IsOptional()
  @IsArray()
  @ArrayMaxSize(30)
  @ValidateNested({ each: true })
  @Type(() => CreateJobShiftDto)
  shifts?: CreateJobShiftDto[];
}