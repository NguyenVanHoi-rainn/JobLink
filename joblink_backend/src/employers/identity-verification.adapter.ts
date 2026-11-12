import {
  BadGatewayException,
  Injectable,
  ServiceUnavailableException,
} from '@nestjs/common';

@Injectable()
export class IdentityVerificationAdapter {
  async requestPhoneOtp(phone: string) {
    const result = await this.request(
      'OTP_PROVIDER_URL',
      'OTP_PROVIDER_API_KEY',
      'send',
      { phone, purpose: 'employer-verification' },
    );

    if (result.accepted !== true) {
      throw new BadGatewayException('Nhà cung cấp chưa chấp nhận gửi mã OTP.');
    }

    return { accepted: true };
  }

  async verifyPhoneOtp(phone: string, code: string) {
    const result = await this.request(
      'OTP_PROVIDER_URL',
      'OTP_PROVIDER_API_KEY',
      'verify',
      { phone, code, purpose: 'employer-verification' },
    );

    return result.verified === true;
  }

  async startIdentitySession(reference: string, phone: string) {
    const result = await this.request(
      'EKYC_PROVIDER_URL',
      'EKYC_PROVIDER_API_KEY',
      'sessions',
      { reference, phone },
    );

    if (
      typeof result.sessionId !== 'string' ||
      typeof result.redirectUrl !== 'string'
    ) {
      throw new BadGatewayException(
        'Nhà cung cấp eKYC trả về dữ liệu phiên không hợp lệ.',
      );
    }

    let redirectUrl: URL;
    try {
      redirectUrl = new URL(result.redirectUrl);
    } catch {
      throw new BadGatewayException(
        'Nhà cung cấp eKYC trả về đường dẫn không hợp lệ.',
      );
    }

    if (redirectUrl.protocol !== 'https:') {
      throw new BadGatewayException('Đường dẫn eKYC phải sử dụng HTTPS.');
    }

    return {
      sessionId: result.sessionId,
      redirectUrl: redirectUrl.toString(),
    };
  }

  async getIdentitySessionStatus(sessionId: string) {
    const baseUrl = this.getBaseUrl(
      'EKYC_PROVIDER_URL',
      'EKYC_PROVIDER_API_KEY',
    );
    const apiKey = process.env.EKYC_PROVIDER_API_KEY!;
    const url = new URL(`sessions/${encodeURIComponent(sessionId)}`, baseUrl);
    const result = await this.send(url, apiKey, 'GET');
    const status =
      typeof result.status === 'string' ? result.status.toUpperCase() : '';

    if (!['PENDING', 'VERIFIED', 'REJECTED'].includes(status)) {
      throw new BadGatewayException(
        'Nhà cung cấp eKYC trả về trạng thái không hợp lệ.',
      );
    }

    return status;
  }

  private async request(
    urlVariable: string,
    keyVariable: string,
    path: string,
    payload: Record<string, string>,
  ) {
    const baseUrl = this.getBaseUrl(urlVariable, keyVariable);
    const apiKey = process.env[keyVariable]!;
    return this.send(new URL(path, baseUrl), apiKey, 'POST', payload);
  }

  private getBaseUrl(urlVariable: string, keyVariable: string) {
    const configuredUrl = process.env[urlVariable];
    const apiKey = process.env[keyVariable];
    if (!configuredUrl || !apiKey) {
      throw new ServiceUnavailableException(
        'Nhà cung cấp xác minh chưa được cấu hình.',
      );
    }

    let baseUrl: URL;
    try {
      baseUrl = new URL(
        configuredUrl.endsWith('/') ? configuredUrl : `${configuredUrl}/`,
      );
    } catch {
      throw new ServiceUnavailableException(
        'Cấu hình nhà cung cấp xác minh không hợp lệ.',
      );
    }

    if (
      baseUrl.protocol !== 'https:' &&
      !['localhost', '127.0.0.1'].includes(baseUrl.hostname)
    ) {
      throw new ServiceUnavailableException(
        'Nhà cung cấp xác minh phải sử dụng HTTPS.',
      );
    }

    return baseUrl;
  }

  private async send(
    url: URL,
    apiKey: string,
    method: 'GET' | 'POST',
    payload?: Record<string, string>,
  ): Promise<Record<string, unknown>> {
    let response: Response;
    try {
      response = await fetch(url, {
        method,
        headers: {
          Accept: 'application/json',
          Authorization: `Bearer ${apiKey}`,
          ...(method === 'POST' ? { 'Content-Type': 'application/json' } : {}),
        },
        ...(payload ? { body: JSON.stringify(payload) } : {}),
        signal: AbortSignal.timeout(10_000),
      });
    } catch {
      throw new ServiceUnavailableException(
        'Không thể kết nối nhà cung cấp xác minh.',
      );
    }

    if (!response.ok) {
      throw new ServiceUnavailableException(
        'Nhà cung cấp xác minh hiện không khả dụng.',
      );
    }

    let data: unknown;
    try {
      data = await response.json();
    } catch {
      throw new BadGatewayException(
        'Nhà cung cấp xác minh trả dữ liệu không hợp lệ.',
      );
    }

    if (!data || typeof data !== 'object' || Array.isArray(data)) {
      throw new BadGatewayException(
        'Nhà cung cấp xác minh trả dữ liệu không hợp lệ.',
      );
    }

    return data as Record<string, unknown>;
  }
}
