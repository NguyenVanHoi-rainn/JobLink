import { IsString, MaxLength, MinLength } from 'class-validator';

export class CancelServiceOrderDto {
  @IsString()
  @MinLength(1)
  @MaxLength(500)
  reason: string;
}
