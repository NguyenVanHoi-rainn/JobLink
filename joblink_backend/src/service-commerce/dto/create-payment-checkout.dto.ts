import { IsUUID } from 'class-validator';

export class CreatePaymentCheckoutDto {
  @IsUUID()
  idempotencyKey: string;
}
