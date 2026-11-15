export const PAYMENT_PROVIDER = Symbol('PAYMENT_PROVIDER');

export interface PaymentCheckoutRequest {
  orderId: string;
  amountVnd: number;
  currency: 'VND';
  idempotencyKey: string;
}

export interface PaymentCheckoutResult {
  providerCode: string;
  providerTransactionId: string;
  checkoutUrl: string;
}

export interface VerifiedProviderPayment {
  providerCode: string;
  eventId: string;
  payloadHash: string;
  transactionId: string;
  providerTransactionId: string;
  amountVnd: number;
  currency: 'VND';
}

export interface PaymentProvider {
  readonly code: string;
  createCheckout(
    request: PaymentCheckoutRequest,
  ): Promise<PaymentCheckoutResult>;
  verifyWebhook(
    rawBody: Uint8Array,
    headers: Record<string, string | undefined>,
  ): Promise<VerifiedProviderPayment>;
}
