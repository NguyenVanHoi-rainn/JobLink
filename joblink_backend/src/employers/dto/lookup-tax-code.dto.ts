import { IsString, Matches } from 'class-validator';

export class LookupTaxCodeDto {
  @IsString()
  @Matches(/^\d{10}(\d{3})?$/, {
    message: 'Mã số thuế phải gồm 10 hoặc 13 chữ số',
  })
  taxCode: string;
}
