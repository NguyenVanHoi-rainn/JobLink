import { BadRequestException } from '@nestjs/common';

export interface NormalizedPhone {
  e164: string;  
  local: string; 
}

export function normalizeVnPhone(raw: string): NormalizedPhone {
  const cleaned = raw.trim().replace(/[\s().-]/g, '');

  if (/^0\d{9}$/.test(cleaned)) {
    return {
      e164: `+84${cleaned.slice(1)}`,
      local: cleaned,
    };
  }

  if (/^\+84\d{9}$/.test(cleaned)) {
    return {
      e164: cleaned,
      local: `0${cleaned.slice(3)}`,
    };
  }

  if (/^84\d{9}$/.test(cleaned)) {
    return {
      e164: `+${cleaned}`,
      local: `0${cleaned.slice(2)}`,
    };
  }

  throw new BadRequestException(
    'Số điện thoại Việt Nam không hợp lệ (ví dụ: 0912345678)',
  );
}