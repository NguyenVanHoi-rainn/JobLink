import { Test, TestingModule } from '@nestjs/testing';
import { EmployerType, ServicePackageKind } from '../generated/prisma/client.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { ServiceCommerceService } from './service-commerce.service.js';

describe('ServiceCommerceService', () => {
  let service: ServiceCommerceService;
  let prisma: {
    employerProfile: { findUnique: jest.Mock };
    servicePackage: { findFirst: jest.Mock; findMany: jest.Mock };
    serviceOrder: { findUnique: jest.Mock; create: jest.Mock };
    paymentTransaction: { create: jest.Mock };
    $transaction: jest.Mock;
    employerEntitlement: { aggregate: jest.Mock };
  };
  let moduleRef: TestingModule;

  beforeEach(async () => {
    prisma = {
      employerProfile: { findUnique: jest.fn() },
      servicePackage: { findFirst: jest.fn(), findMany: jest.fn() },
      serviceOrder: { findUnique: jest.fn(), create: jest.fn() },
      paymentTransaction: { create: jest.fn() },
      $transaction: jest.fn(),
      employerEntitlement: { aggregate: jest.fn() },
    };
    moduleRef = await Test.createTestingModule({
      providers: [
        ServiceCommerceService,
        { provide: PrismaService, useValue: prisma },
      ],
    }).compile();
    service = moduleRef.get(ServiceCommerceService);
  });

  afterEach(async () => {
    await moduleRef.close();
  });

  it('creates an immutable pending order without creating a payment or entitlement', async () => {
    const packageBenefit = {
      key: 'active_job_slots',
      label: 'Tin hoạt động bổ sung',
      quantity: 3,
      unit: 'slots',
      durationDays: 30,
    };
    prisma.employerProfile.findUnique.mockResolvedValue({
      id: 'employer-1',
      employerType: EmployerType.COMPANY,
    });
    prisma.serviceOrder.findUnique.mockResolvedValue(null);
    prisma.servicePackage.findFirst.mockResolvedValue({
      id: 'package-1',
      code: 'COMPANY-PLUS',
      name: 'Company Plus',
      kind: ServicePackageKind.SUBSCRIPTION,
      priceVnd: 125000,
      version: 3,
      availableTo: [EmployerType.COMPANY],
      benefits: [packageBenefit],
    });
    prisma.serviceOrder.create.mockImplementation(async ({ data }) => ({
      id: 'order-1',
      status: 'PENDING_PAYMENT',
      ...data,
      benefits: [packageBenefit],
    }));

    const result = await service.createEmployerOrder('user-1', {
      packageId: 'package-1',
      idempotencyKey: 'mobile-request-0001',
    });

    expect(result.order).toMatchObject({
      amountVnd: 125000,
      packageName: 'Company Plus',
      packageVersion: 3,
      status: 'PENDING_PAYMENT',
      benefits: [packageBenefit],
    });
    expect(result.checkout.available).toBe(false);
    expect(prisma.serviceOrder.create).toHaveBeenCalledTimes(1);
    expect(prisma.paymentTransaction.create).not.toHaveBeenCalled();
  });

  it('returns the original order for a matching idempotency key', async () => {
    const existingOrder = {
      id: 'order-1',
      packageId: 'package-1',
      status: 'PENDING_PAYMENT',
      benefits: [],
    };
    prisma.employerProfile.findUnique.mockResolvedValue({
      id: 'employer-1',
      employerType: EmployerType.COMPANY,
    });
    prisma.serviceOrder.findUnique.mockResolvedValue(existingOrder);

    const result = await service.createEmployerOrder('user-1', {
      packageId: 'package-1',
      idempotencyKey: 'mobile-request-0001',
    });

    expect(result.order).toBe(existingOrder);
    expect(prisma.servicePackage.findFirst).not.toHaveBeenCalled();
    expect(prisma.serviceOrder.create).not.toHaveBeenCalled();
  });

  it('rejects reusing an idempotency key for another package', async () => {
    prisma.employerProfile.findUnique.mockResolvedValue({
      id: 'employer-1',
      employerType: EmployerType.COMPANY,
    });
    prisma.serviceOrder.findUnique.mockResolvedValue({
      id: 'order-1',
      packageId: 'package-1',
      benefits: [],
    });

    await expect(
      service.createEmployerOrder('user-1', {
        packageId: 'package-2',
        idempotencyKey: 'mobile-request-0001',
      }),
    ).rejects.toThrow('Idempotency key đã được dùng cho một gói dịch vụ khác');
  });

  it('reports zero paid job slots when no active entitlement exists', async () => {
    prisma.employerEntitlement.aggregate.mockResolvedValue({
      _sum: { grantedQuantity: null },
    });

    await expect(
      service.getAvailableEntitlementQuantity('employer-1', 'active_job_slots'),
    ).resolves.toBe(0);
  });

  it('refuses to create a payment attempt until a provider is configured', async () => {
    await expect(
      service.startEmployerCheckout('user-1', 'order-1', {
        idempotencyKey: '8e3cc260-6a9c-44d1-84a4-0fb1a2a3a934',
      }),
    ).rejects.toThrow('Thanh toán trực tuyến chưa được cấu hình');
    expect(prisma.paymentTransaction.create).not.toHaveBeenCalled();
  });

  it('grants the snapshotted benefits only after provider amount verification', async () => {
    const tx = {
      paymentWebhookEvent: {
        upsert: jest.fn().mockResolvedValue({
          id: 'event-1',
          payloadHash: 'payload-hash',
          status: 'VERIFIED',
        }),
        update: jest.fn(),
      },
      paymentTransaction: {
        findUnique: jest.fn().mockResolvedValue({
          id: 'payment-1',
          orderId: 'order-1',
          providerCode: 'MOMO',
          providerTransactionId: null,
          amountVnd: 125000,
          currency: 'VND',
          status: 'PENDING',
          order: {
            id: 'order-1',
            employerProfileId: 'employer-1',
            amountVnd: 125000,
            currency: 'VND',
            status: 'PENDING_PAYMENT',
            benefits: [
              {
                key: 'active_job_slots',
                label: 'Tin hoạt động bổ sung',
                quantity: 3,
                unit: 'slots',
                durationDays: 30,
              },
            ],
          },
        }),
        update: jest.fn(),
      },
      serviceOrder: { update: jest.fn(), updateMany: jest.fn().mockResolvedValue({ count: 1 }) },
      employerEntitlement: { upsert: jest.fn().mockResolvedValue({ id: 'entitlement-1' }) },
      serviceEntitlementLedger: { upsert: jest.fn() },
    };
    prisma.$transaction.mockImplementation(
      (operation: (transaction: typeof tx) => Promise<unknown>) =>
        operation(tx),
    );

    await expect(
      service.processVerifiedPayment({
        providerCode: 'MOMO',
        eventId: 'event-1',
        payloadHash: 'payload-hash',
        transactionId: 'payment-1',
        providerTransactionId: 'momo-transaction-1',
        amountVnd: 125000,
        currency: 'VND',
      }),
    ).resolves.toMatchObject({ processed: true, replayed: false });
    expect(tx.employerEntitlement.upsert).toHaveBeenCalledTimes(1);
    expect(tx.serviceEntitlementLedger.upsert).toHaveBeenCalledTimes(1);

    tx.paymentWebhookEvent.upsert.mockResolvedValue({
      id: 'event-2',
      payloadHash: 'another-payload',
      status: 'VERIFIED',
    });
    tx.paymentTransaction.update.mockClear();
    tx.employerEntitlement.upsert.mockClear();

    await expect(
      service.processVerifiedPayment({
        providerCode: 'MOMO',
        eventId: 'event-2',
        payloadHash: 'another-payload',
        transactionId: 'payment-1',
        providerTransactionId: 'momo-transaction-1',
        amountVnd: 125001,
        currency: 'VND',
      }),
    ).rejects.toThrow('Số tiền giao dịch không khớp với đơn hàng');
    expect(tx.paymentTransaction.update).not.toHaveBeenCalled();
    expect(tx.employerEntitlement.upsert).not.toHaveBeenCalled();
  });
});
