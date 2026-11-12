import {
  BadGatewayException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';

export interface TaxRegistryRecord {
  taxCode: string;
  companyName: string;
  registeredAddress: string | null;
  active: boolean;
}

@Injectable()
export class TaxRegistryAdapter {
  async lookup(taxCode: string): Promise<TaxRegistryRecord> {
    const endpoint = process.env.TAX_LOOKUP_URL;
    const apiKey = process.env.TAX_LOOKUP_API_KEY;

    if (!endpoint || !apiKey) {
      throw new ServiceUnavailableException(
        'Tra cứu MST chưa được cấu hình. Vui lòng xác minh thủ công hoặc thử lại sau.',
      );
    }

    let url: URL;
    try {
      url = new URL(endpoint);
    } catch {
      throw new ServiceUnavailableException(
        'Cấu hình dịch vụ tra cứu MST không hợp lệ.',
      );
    }

    if (
      url.protocol !== 'https:' &&
      !['localhost', '127.0.0.1'].includes(url.hostname)
    ) {
      throw new ServiceUnavailableException(
        'Dịch vụ tra cứu MST phải sử dụng HTTPS.',
      );
    }

    url.searchParams.set('taxCode', taxCode);

    let response: Response;
    try {
      response = await fetch(url, {
        headers: {
          Accept: 'application/json',
          Authorization: `Bearer ${apiKey}`,
        },
        signal: AbortSignal.timeout(10_000),
      });
    } catch {
      throw new ServiceUnavailableException(
        'Không thể kết nối dịch vụ tra cứu MST.',
      );
    }

    if (!response.ok) {
      throw new ServiceUnavailableException(
        'Dịch vụ tra cứu MST hiện không khả dụng.',
      );
    }

    let data: unknown;
    try {
      data = await response.json();
    } catch {
      throw new BadGatewayException(
        'Dịch vụ tra cứu MST trả dữ liệu không hợp lệ.',
      );
    }

    if (!data || typeof data !== 'object') {
      throw new BadGatewayException(
        'Dịch vụ tra cứu MST trả dữ liệu không hợp lệ.',
      );
    }

    const record = data as Record<string, unknown>;
    const matchedTaxCode = this.digits(record.taxCode);
    const companyName =
      typeof record.companyName === 'string' ? record.companyName.trim() : '';
    const status =
      typeof record.status === 'string'
        ? record.status.trim().toUpperCase()
        : '';

    if (
      matchedTaxCode !== taxCode ||
      !companyName ||
      !['ACTIVE', 'INACTIVE'].includes(status)
    ) {
      throw new BadGatewayException(
        'Dịch vụ tra cứu MST không khớp định dạng hoặc mã số đã yêu cầu.',
      );
    }

    return {
      taxCode: matchedTaxCode,
      companyName,
      registeredAddress:
        typeof record.registeredAddress === 'string'
          ? record.registeredAddress.trim()
          : null,
      active: status === 'ACTIVE',
    };
  }

  private digits(value: unknown): string {
    return typeof value === 'string' ? value.replace(/\D/g, '') : '';
  }
}
