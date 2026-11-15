import { IsString, IsUUID, Matches, MaxLength, MinLength } from 'class-validator';

export class CreateServiceOrderDto {
  @IsUUID()
  packageId: string;

  @IsString()
  @MinLength(8)
  @MaxLength(120)
  @Matches(/^[A-Za-z0-9._:-]+$/)
  idempotencyKey: string;
}
