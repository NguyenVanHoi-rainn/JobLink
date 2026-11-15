import {
  BadRequestException,
  ConflictException,
  BadGatewayException,
  Inject,
  Injectable,
  NotFoundException,
  Optional,
  ServiceUnavailableException,
} from '@nestjs/common';
import {
  EntitlementEntryType,
  EntitlementStatus,
  PaymentStatus,
  ServiceOrderStatus,
  type PaymentTransaction as PaymentTransactionRecord,
} from '../generated/prisma/client.js';
import { PrismaService } from '../prisma/prisma.service.js';
import { CancelServiceOrderDto } from './dto/cancel-service-order.dto.js';
import { CreatePaymentCheckoutDto } from './dto/create-payment-checkout.dto.js';
import { CreateServiceOrderDto } from './dto/create-service-order.dto.js';
import { EmployerEntitlementQueryDto, PaymentTransactionQueryDto, ServiceOrderQueryDto } from './dto/service-commerce-query.dto.js';
import { RevokeEntitlementDto } from './dto/revoke-entitlement.dto.js';
import { ServicePackageDto } from './dto/service-package.dto.js';
import {
  PAYMENT_PROVIDER,
  type PaymentProvider,
  type VerifiedProviderPayment,
} from './payment-provider.interface.js';

function isUniqueConstraintError(error: unknown): boolean {
  return (
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    error.code === 'P2002'
  );
}

function isSerializationConflict(error: unknown): boolean {
  return (
    typeof error === 'object' &&
    error !== null &&
    'code' in error &&
    error.code === 'P2034'
  );
}

function assertReusablePayment(
  payment: {
    orderId: string;
    providerCode: string;
    status: PaymentStatus;
  },
  orderId: string,
  providerCode: string,
) {
  if (payment.orderId !== orderId || payment.providerCode !== providerCode) {
    throw new ConflictException(
      'Idempotency key đã được dùng cho một giao dịch khác',
    );
  }
  if (payment.status !== PaymentStatus.PENDING) {
    throw new ConflictException('Giao dịch này không còn chờ thanh toán');
  }
}

@Injectable()
export class ServiceCommerceService {
  constructor(
    private readonly prisma: PrismaService,
    @Optional()
    @Inject(PAYMENT_PROVIDER)
    private readonly paymentProvider?: PaymentProvider,
  ) {}

  private checkoutStatus() {
    if (this.paymentProvider) {
      return {
        available: true,
        providerCode: this.paymentProvider.code,
        message: 'Thanh toán trực tuyến đã được cấu hình.',
      };
    }

    return {
      available: false,
      providerCode: null,
      message: 'Thanh toán trực tuyến chưa được cấu hình; đơn hàng chưa tạo giao dịch hoặc quyền lợi.',
    };
  }

  private pageOptions(query: { page?: number; limit?: number }) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 25;

    return {
      page,
      limit,
      skip: (page - 1) * limit,
    };
  }

  private pageResult<T>(items: T[], total: number, page: number, limit: number) {
    return {
      items,
      total,
      page,
      limit,
      totalPages: total === 0 ? 0 : Math.ceil(total / limit),
    };
  }

  private async getEmployerProfile(userId: string) {
    const employer = await this.prisma.employerProfile.findUnique({
      where: { userId },
      select: { id: true, employerType: true },
    });

    if (!employer) {
      throw new NotFoundException('Không tìm thấy hồ sơ nhà tuyển dụng');
    }

    return employer;
  }

  async getEmployerCommerceStatus() {
    return {
      checkout: this.checkoutStatus(),
    };
  }

  async startEmployerCheckout(
    userId: string,
    orderId: string,
    dto: CreatePaymentCheckoutDto,
  ) {
    const provider = this.paymentProvider;
    if (!provider) {
      throw new ServiceUnavailableException(
        'Thanh toán trực tuyến chưa được cấu hình',
      );
    }

    const employer = await this.getEmployerProfile(userId);
    const order = await this.prisma.serviceOrder.findFirst({
      where: {
        id: orderId,
        employerProfileId: employer.id,
      },
    });

    if (!order) {
      throw new NotFoundException('Không tìm thấy đơn hàng');
    }
    if (order.status !== ServiceOrderStatus.PENDING_PAYMENT) {
      throw new ConflictException('Đơn hàng không còn chờ thanh toán');
    }

    let payment: PaymentTransactionRecord | null = null;
    try {
      payment = await this.prisma.$transaction(
        async (tx) => {
          const existingByKey = await tx.paymentTransaction.findUnique({
            where: { idempotencyKey: dto.idempotencyKey },
          });
          if (existingByKey) {
            assertReusablePayment(existingByKey, order.id, provider.code);
            return existingByKey;
          }

          const pendingForOrder = await tx.paymentTransaction.findFirst({
            where: {
              orderId: order.id,
              providerCode: provider.code,
              status: PaymentStatus.PENDING,
            },
            orderBy: { createdAt: 'desc' },
          });
          if (pendingForOrder) {
            return pendingForOrder;
          }

          return tx.paymentTransaction.create({
            data: {
              orderId: order.id,
              providerCode: provider.code,
              idempotencyKey: dto.idempotencyKey,
              amountVnd: order.amountVnd,
              currency: order.currency,
            },
          });
        },
        { isolationLevel: 'Serializable' },
      );
    } catch (error) {
      if (!isUniqueConstraintError(error) && !isSerializationConflict(error)) {
        throw error;
      }

      payment = await this.prisma.paymentTransaction.findUnique({
        where: { idempotencyKey: dto.idempotencyKey },
      });
      if (!payment) {
        payment = await this.prisma.paymentTransaction.findFirst({
          where: {
            orderId: order.id,
            providerCode: provider.code,
            status: PaymentStatus.PENDING,
          },
          orderBy: { createdAt: 'desc' },
        });
      }
      if (!payment) {
        throw new ConflictException('Không thể tạo giao dịch với khóa idempotency này');
      }
      assertReusablePayment(payment, order.id, provider.code);
    }

    if (!payment) {
      throw new ConflictException('Không thể tạo giao dịch thanh toán');
    }

    const checkout = await provider.createCheckout({
      orderId: order.id,
      amountVnd: order.amountVnd,
      currency: 'VND',
      idempotencyKey: payment.idempotencyKey,
    });
    let checkoutUrl: URL;
    try {
      checkoutUrl = new URL(checkout.checkoutUrl);
    } catch {
      throw new BadGatewayException('Nhà cung cấp trả về đường dẫn thanh toán không hợp lệ');
    }

    if (
      checkout.providerCode !== provider.code ||
      !checkout.providerTransactionId ||
      checkoutUrl.protocol !== 'https:'
    ) {
      throw new BadGatewayException(
        'Phản hồi tạo thanh toán từ nhà cung cấp không hợp lệ',
      );
    }

    payment = await this.prisma.paymentTransaction.update({
      where: { id: payment.id },
      data: { providerTransactionId: checkout.providerTransactionId },
    });

    return {
      transaction: payment,
      checkoutUrl: checkoutUrl.toString(),
    };
  }

  async getEmployerPackages(userId: string) {
    const employer = await this.getEmployerProfile(userId);
    const availableTo = employer.employerType
      ? {
          OR: [
            { availableTo: { isEmpty: true } },
            { availableTo: { has: employer.employerType } },
          ],
        }
      : { availableTo: { isEmpty: true } };
    const items = await this.prisma.servicePackage.findMany({
      where: {
        isActive: true,
        ...availableTo,
      },
      include: { benefits: { orderBy: { key: 'asc' } } },
      orderBy: [{ sortOrder: 'asc' }, { name: 'asc' }],
    });

    return {
      items,
      checkout: this.checkoutStatus(),
    };
  }

  async createEmployerOrder(userId: string, dto: CreateServiceOrderDto) {
    const employer = await this.getEmployerProfile(userId);
    const orderKey = {
      employerProfileId_idempotencyKey: {
        employerProfileId: employer.id,
        idempotencyKey: dto.idempotencyKey,
      },
    };
    const existing = await this.prisma.serviceOrder.findUnique({
      where: orderKey,
      include: { benefits: { orderBy: { key: 'asc' } } },
    });

    if (existing) {
      if (existing.packageId !== dto.packageId) {
        throw new ConflictException(
          'Idempotency key đã được dùng cho một gói dịch vụ khác',
        );
      }

      return {
        order: existing,
        checkout: this.checkoutStatus(),
      };
    }

    const servicePackage = await this.prisma.servicePackage.findFirst({
      where: { id: dto.packageId, isActive: true },
      include: { benefits: { orderBy: { key: 'asc' } } },
    });

    if (!servicePackage) {
      throw new NotFoundException('Gói dịch vụ không tồn tại hoặc đã ngừng bán');
    }

    if (
      servicePackage.availableTo.length > 0 &&
      (!employer.employerType ||
        !servicePackage.availableTo.includes(employer.employerType))
    ) {
      throw new BadRequestException('Gói dịch vụ không áp dụng cho loại tài khoản này');
    }

    try {
      const order = await this.prisma.serviceOrder.create({
        data: {
          employerProfileId: employer.id,
          packageId: servicePackage.id,
          idempotencyKey: dto.idempotencyKey,
          packageCode: servicePackage.code,
          packageName: servicePackage.name,
          packageKind: servicePackage.kind,
          packageVersion: servicePackage.version,
          amountVnd: servicePackage.priceVnd,
          benefits: {
            create: servicePackage.benefits.map((benefit) => ({
              key: benefit.key,
              label: benefit.label,
              quantity: benefit.quantity,
              unit: benefit.unit,
              durationDays: benefit.durationDays,
            })),
          },
        },
        include: { benefits: { orderBy: { key: 'asc' } } },
      });

      return {
        order,
        checkout: this.checkoutStatus(),
      };
    } catch (error) {
      if (!isUniqueConstraintError(error)) {
        throw error;
      }

      const retriedOrder = await this.prisma.serviceOrder.findUnique({
        where: orderKey,
        include: { benefits: { orderBy: { key: 'asc' } } },
      });

      if (!retriedOrder || retriedOrder.packageId !== dto.packageId) {
        throw new ConflictException('Không thể tạo đơn hàng với khóa idempotency này');
      }

      return {
        order: retriedOrder,
        checkout: this.checkoutStatus(),
      };
    }
  }

  async getEmployerOrders(userId: string, query: ServiceOrderQueryDto) {
    const employer = await this.getEmployerProfile(userId);
    const { page, limit, skip } = this.pageOptions(query);
    const where = {
      employerProfileId: employer.id,
      ...(query.status ? { status: query.status } : {}),
    };
    const [items, total] = await this.prisma.$transaction([
      this.prisma.serviceOrder.findMany({
        where,
        include: {
          benefits: { orderBy: { key: 'asc' } },
          transactions: {
            select: {
              id: true,
              providerCode: true,
              amountVnd: true,
              currency: true,
              status: true,
              createdAt: true,
              verifiedAt: true,
            },
            orderBy: { createdAt: 'desc' },
          },
        },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.serviceOrder.count({ where }),
    ]);

    return this.pageResult(items, total, page, limit);
  }

  async cancelEmployerOrder(
    userId: string,
    orderId: string,
    dto: CancelServiceOrderDto,
  ) {
    const employer = await this.getEmployerProfile(userId);
    return this.prisma.$transaction(async (tx) => {
      const order = await tx.serviceOrder.findFirst({
        where: { id: orderId, employerProfileId: employer.id },
      });

      if (!order) {
        throw new NotFoundException('Không tìm thấy đơn hàng');
      }

      if (order.status === ServiceOrderStatus.CANCELLED) {
        return order;
      }

      if (order.status !== ServiceOrderStatus.PENDING_PAYMENT) {
        throw new ConflictException('Chỉ có thể hủy đơn hàng đang chờ thanh toán');
      }

      const updated = await tx.serviceOrder.updateMany({
        where: {
          id: order.id,
          status: ServiceOrderStatus.PENDING_PAYMENT,
        },
        data: {
          status: ServiceOrderStatus.CANCELLED,
          cancellationReason: dto.reason.trim(),
          cancelledAt: new Date(),
        },
      });

      if (updated.count !== 1) {
        throw new ConflictException('Trạng thái đơn hàng vừa thay đổi; vui lòng tải lại');
      }

      return tx.serviceOrder.findUniqueOrThrow({ where: { id: order.id } });
    });
  }

  async getEmployerTransactions(userId: string, query: PaymentTransactionQueryDto) {
    const employer = await this.getEmployerProfile(userId);
    const { page, limit, skip } = this.pageOptions(query);
    const where = {
      order: { employerProfileId: employer.id },
      ...(query.status ? { status: query.status } : {}),
    };
    const [items, total] = await this.prisma.$transaction([
      this.prisma.paymentTransaction.findMany({
        where,
        include: {
          order: {
            select: {
              id: true,
              packageName: true,
              packageCode: true,
              amountVnd: true,
              currency: true,
              status: true,
            },
          },
        },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.paymentTransaction.count({ where }),
    ]);

    return this.pageResult(items, total, page, limit);
  }

  async getEmployerEntitlements(userId: string, query: EmployerEntitlementQueryDto) {
    const employer = await this.getEmployerProfile(userId);
    const { page, limit, skip } = this.pageOptions(query);
    const where = {
      employerProfileId: employer.id,
      ...(query.status ? { status: query.status } : {}),
    };
    const [items, total] = await this.prisma.$transaction([
      this.prisma.employerEntitlement.findMany({
        where,
        include: {
          sourceTransaction: {
            select: {
              id: true,
              providerCode: true,
              status: true,
              verifiedAt: true,
              order: { select: { id: true, packageName: true } },
            },
          },
          ledgerEntries: { orderBy: { createdAt: 'desc' } },
        },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.employerEntitlement.count({ where }),
    ]);

    return this.pageResult(items, total, page, limit);
  }

  async getAvailableEntitlementQuantity(
    employerProfileId: string,
    key: string,
    now = new Date(),
  ) {
    const result = await this.prisma.employerEntitlement.aggregate({
      where: {
        employerProfileId,
        key,
        status: EntitlementStatus.ACTIVE,
        startsAt: { lte: now },
        OR: [{ expiresAt: null }, { expiresAt: { gt: now } }],
      },
      _sum: { grantedQuantity: true },
    });

    return result._sum.grantedQuantity ?? 0;
  }

  async consumeEntitlement(input: {
    employerProfileId: string;
    actorUserId: string;
    key: string;
    quantity: number;
    idempotencyKey: string;
    reason?: string;
  }) {
    if (!Number.isInteger(input.quantity) || input.quantity <= 0) {
      throw new BadRequestException('Số lượng sử dụng phải là số nguyên dương');
    }
    if (
      !input.idempotencyKey.trim() ||
      input.idempotencyKey.length > 120 ||
      !/^[a-zA-Z0-9._:-]+$/.test(input.idempotencyKey)
    ) {
      throw new BadRequestException('Idempotency key không hợp lệ');
    }

    const operationKey =
      `consume:${input.employerProfileId}:${input.key}:${input.idempotencyKey}:`;

    return this.prisma.$transaction(
      async (tx) => {
        const previousEntries = await tx.serviceEntitlementLedger.findMany({
          where: {
            idempotencyKey: { startsWith: operationKey },
            entryType: EntitlementEntryType.CONSUME,
          },
        });

        if (previousEntries.length > 0) {
          const previousQuantity = previousEntries.reduce(
            (total, entry) => total + entry.quantity,
            0,
          );
          if (previousQuantity !== input.quantity) {
            throw new ConflictException(
              'Idempotency key đã được dùng cho một lượng quyền lợi khác',
            );
          }

          return {
            consumedQuantity: previousQuantity,
            entries: previousEntries,
            replayed: true,
          };
        }

        const now = new Date();
        const entitlements = await tx.employerEntitlement.findMany({
          where: {
            employerProfileId: input.employerProfileId,
            key: input.key,
            status: EntitlementStatus.ACTIVE,
            startsAt: { lte: now },
            remainingQuantity: { gt: 0 },
            OR: [{ expiresAt: null }, { expiresAt: { gt: now } }],
          },
          orderBy: [
            { expiresAt: { sort: 'asc', nulls: 'last' } },
            { createdAt: 'asc' },
          ],
        });
        const available = entitlements.reduce(
          (total, entitlement) => total + entitlement.remainingQuantity,
          0,
        );

        if (available < input.quantity) {
          throw new BadRequestException({
            code: 'INSUFFICIENT_ENTITLEMENT',
            message: 'Không đủ quyền lợi để thực hiện giao dịch này',
            required: input.quantity,
            available,
          });
        }

        let remainingToConsume = input.quantity;
        const entries: Array<{
          id: string;
          entitlementId: string;
          quantity: number;
          balanceAfter: number;
        }> = [];

        for (const entitlement of entitlements) {
          if (remainingToConsume === 0) {
            break;
          }

          const quantity = Math.min(
            remainingToConsume,
            entitlement.remainingQuantity,
          );
          const balanceAfter = entitlement.remainingQuantity - quantity;
          const update = await tx.employerEntitlement.updateMany({
            where: {
              id: entitlement.id,
              status: EntitlementStatus.ACTIVE,
              remainingQuantity: { gte: quantity },
              startsAt: { lte: now },
              OR: [{ expiresAt: null }, { expiresAt: { gt: now } }],
            },
            data: {
              remainingQuantity: { decrement: quantity },
              ...(balanceAfter === 0 && { status: EntitlementStatus.EXHAUSTED }),
            },
          });

          if (update.count !== 1) {
            throw new ConflictException(
              'Quyền lợi vừa được sử dụng ở một yêu cầu khác; vui lòng thử lại',
            );
          }

          const entry = await tx.serviceEntitlementLedger.create({
            data: {
              entitlementId: entitlement.id,
              actorUserId: input.actorUserId,
              entryType: EntitlementEntryType.CONSUME,
              quantity,
              balanceAfter,
              idempotencyKey: `${operationKey}${entitlement.id}`,
              reason: input.reason?.trim() || null,
            },
            select: {
              id: true,
              entitlementId: true,
              quantity: true,
              balanceAfter: true,
            },
          });
          entries.push(entry);
          remainingToConsume -= quantity;
        }

        return {
          consumedQuantity: input.quantity,
          entries,
          replayed: false,
        };
      },
      { isolationLevel: 'Serializable' },
    );
  }

  async getAdminSummary() {
    const now = new Date();
    const [
      totalOrders,
      pendingOrders,
      paidOrders,
      cancelledOrders,
      reviewOrders,
      verifiedPayments,
      activeEntitlements,
    ] = await Promise.all([
      this.prisma.serviceOrder.count(),
      this.prisma.serviceOrder.count({
        where: { status: ServiceOrderStatus.PENDING_PAYMENT },
      }),
      this.prisma.serviceOrder.count({
        where: { status: ServiceOrderStatus.PAID },
      }),
      this.prisma.serviceOrder.count({
        where: { status: ServiceOrderStatus.CANCELLED },
      }),
      this.prisma.serviceOrder.count({
        where: { status: ServiceOrderStatus.PAYMENT_REVIEW_REQUIRED },
      }),
      this.prisma.paymentTransaction.aggregate({
        where: { status: PaymentStatus.VERIFIED },
        _count: { _all: true },
        _sum: { amountVnd: true },
      }),
      this.prisma.employerEntitlement.count({
        where: {
          status: EntitlementStatus.ACTIVE,
          startsAt: { lte: now },
          OR: [{ expiresAt: null }, { expiresAt: { gt: now } }],
        },
      }),
    ]);

    return {
      orders: {
        total: totalOrders,
        pendingPayment: pendingOrders,
        paid: paidOrders,
        cancelled: cancelledOrders,
        paymentReviewRequired: reviewOrders,
      },
      payments: {
        verifiedCount: verifiedPayments._count._all,
        verifiedAmountVnd: verifiedPayments._sum.amountVnd ?? 0,
      },
      activeEntitlements,
      checkout: this.checkoutStatus(),
    };
  }

  async getAdminPackages() {
    return this.prisma.servicePackage.findMany({
      include: { benefits: { orderBy: { key: 'asc' } } },
      orderBy: [{ sortOrder: 'asc' }, { createdAt: 'desc' }],
    });
  }

  async createAdminPackage(dto: ServicePackageDto) {
    try {
      return await this.prisma.servicePackage.create({
        data: {
          code: dto.code.trim().toUpperCase(),
          name: dto.name.trim(),
          description: dto.description?.trim() || null,
          kind: dto.kind,
          priceVnd: dto.priceVnd,
          availableTo: dto.availableTo,
          isActive: dto.isActive,
          sortOrder: dto.sortOrder,
          benefits: {
            create: dto.benefits.map((benefit) => ({
              key: benefit.key.trim().toLowerCase(),
              label: benefit.label.trim(),
              quantity: benefit.quantity,
              unit: benefit.unit.trim(),
              durationDays: benefit.durationDays ?? null,
            })),
          },
        },
        include: { benefits: { orderBy: { key: 'asc' } } },
      });
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        throw new ConflictException('Mã gói dịch vụ đã tồn tại');
      }
      throw error;
    }
  }

  async updateAdminPackage(id: string, dto: ServicePackageDto) {
    try {
      return await this.prisma.$transaction(async (tx) => {
        const existing = await tx.servicePackage.findUnique({
          where: { id },
          select: { id: true },
        });
        if (!existing) {
          throw new NotFoundException('Không tìm thấy gói dịch vụ');
        }

        await tx.servicePackage.update({
          where: { id },
          data: {
            code: dto.code.trim().toUpperCase(),
            name: dto.name.trim(),
            description: dto.description?.trim() || null,
            kind: dto.kind,
            priceVnd: dto.priceVnd,
            availableTo: dto.availableTo,
            isActive: dto.isActive,
            sortOrder: dto.sortOrder,
            version: { increment: 1 },
          },
        });
        await tx.servicePackageBenefit.deleteMany({ where: { packageId: id } });
        await tx.servicePackageBenefit.createMany({
          data: dto.benefits.map((benefit) => ({
            packageId: id,
            key: benefit.key.trim().toLowerCase(),
            label: benefit.label.trim(),
            quantity: benefit.quantity,
            unit: benefit.unit.trim(),
            durationDays: benefit.durationDays ?? null,
          })),
        });

        return tx.servicePackage.findUniqueOrThrow({
          where: { id },
          include: { benefits: { orderBy: { key: 'asc' } } },
        });
      });
    } catch (error) {
      if (isUniqueConstraintError(error)) {
        throw new ConflictException('Mã gói dịch vụ đã tồn tại');
      }
      throw error;
    }
  }

  async getAdminOrders(query: ServiceOrderQueryDto) {
    const { page, limit, skip } = this.pageOptions(query);
    const where = query.status ? { status: query.status } : {};
    const [items, total] = await this.prisma.$transaction([
      this.prisma.serviceOrder.findMany({
        where,
        include: {
          benefits: { orderBy: { key: 'asc' } },
          employerProfile: {
            select: {
              id: true,
              companyName: true,
              employerType: true,
              user: { select: { email: true } },
            },
          },
          transactions: {
            select: {
              id: true,
              providerCode: true,
              amountVnd: true,
              status: true,
              verifiedAt: true,
            },
            orderBy: { createdAt: 'desc' },
          },
        },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.serviceOrder.count({ where }),
    ]);

    return this.pageResult(items, total, page, limit);
  }

  async getAdminOrder(id: string) {
    const order = await this.prisma.serviceOrder.findUnique({
      where: { id },
      include: {
        benefits: { orderBy: { key: 'asc' } },
        employerProfile: {
          select: {
            id: true,
            companyName: true,
            employerType: true,
            user: { select: { email: true } },
          },
        },
        transactions: {
          include: {
            webhookEvents: { orderBy: { receivedAt: 'desc' } },
          },
          orderBy: { createdAt: 'desc' },
        },
      },
    });

    if (!order) {
      throw new NotFoundException('Không tìm thấy đơn hàng');
    }

    return order;
  }

  async cancelAdminOrder(id: string, dto: CancelServiceOrderDto) {
    return this.prisma.$transaction(async (tx) => {
      const order = await tx.serviceOrder.findUnique({ where: { id } });

      if (!order) {
        throw new NotFoundException('Không tìm thấy đơn hàng');
      }

      if (order.status === ServiceOrderStatus.CANCELLED) {
        return order;
      }

      if (order.status !== ServiceOrderStatus.PENDING_PAYMENT) {
        throw new ConflictException(
          'Chỉ có thể hủy đơn hàng chưa thanh toán; giao dịch đã xác nhận cần được đối soát',
        );
      }

      const updated = await tx.serviceOrder.updateMany({
        where: { id, status: ServiceOrderStatus.PENDING_PAYMENT },
        data: {
          status: ServiceOrderStatus.CANCELLED,
          cancellationReason: dto.reason.trim(),
          cancelledAt: new Date(),
        },
      });

      if (updated.count !== 1) {
        throw new ConflictException('Trạng thái đơn hàng vừa thay đổi; vui lòng tải lại');
      }

      return tx.serviceOrder.findUniqueOrThrow({ where: { id } });
    });
  }

  async getAdminTransactions(query: PaymentTransactionQueryDto) {
    const { page, limit, skip } = this.pageOptions(query);
    const where = query.status ? { status: query.status } : {};
    const [items, total] = await this.prisma.$transaction([
      this.prisma.paymentTransaction.findMany({
        where,
        include: {
          order: {
            select: {
              id: true,
              packageName: true,
              packageCode: true,
              amountVnd: true,
              currency: true,
              status: true,
              employerProfile: {
                select: {
                  companyName: true,
                  user: { select: { email: true } },
                },
              },
            },
          },
          webhookEvents: { orderBy: { receivedAt: 'desc' } },
        },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.paymentTransaction.count({ where }),
    ]);

    return this.pageResult(items, total, page, limit);
  }

  async getAdminEntitlements(query: EmployerEntitlementQueryDto) {
    const { page, limit, skip } = this.pageOptions(query);
    const where = query.status ? { status: query.status } : {};
    const [items, total] = await this.prisma.$transaction([
      this.prisma.employerEntitlement.findMany({
        where,
        include: {
          employerProfile: {
            select: {
              id: true,
              companyName: true,
              employerType: true,
              user: { select: { email: true } },
            },
          },
          sourceTransaction: {
            select: {
              id: true,
              providerCode: true,
              status: true,
              verifiedAt: true,
              order: { select: { id: true, packageName: true } },
            },
          },
          ledgerEntries: {
            include: { actor: { select: { email: true } } },
            orderBy: { createdAt: 'desc' },
          },
        },
        orderBy: { createdAt: 'desc' },
        skip,
        take: limit,
      }),
      this.prisma.employerEntitlement.count({ where }),
    ]);

    return this.pageResult(items, total, page, limit);
  }

  async revokeAdminEntitlement(
    id: string,
    adminUserId: string,
    dto: RevokeEntitlementDto,
  ) {
    return this.prisma.$transaction(async (tx) => {
      const entitlement = await tx.employerEntitlement.findUnique({
        where: { id },
      });

      if (!entitlement) {
        throw new NotFoundException('Không tìm thấy quyền lợi');
      }

      if (
        entitlement.status !== EntitlementStatus.ACTIVE ||
        entitlement.remainingQuantity <= 0
      ) {
        throw new ConflictException('Quyền lợi này không còn khả dụng');
      }

      const balanceAfter = 0;
      const updated = await tx.employerEntitlement.updateMany({
        where: {
          id,
          status: EntitlementStatus.ACTIVE,
          remainingQuantity: entitlement.remainingQuantity,
        },
        data: {
          status: EntitlementStatus.REVOKED,
          remainingQuantity: balanceAfter,
        },
      });
      if (updated.count !== 1) {
        throw new ConflictException('Quyền lợi vừa được cập nhật; vui lòng tải lại');
      }
      await tx.serviceEntitlementLedger.create({
        data: {
          entitlementId: id,
          actorUserId: adminUserId,
          entryType: EntitlementEntryType.REVOKE,
          quantity: entitlement.remainingQuantity,
          balanceAfter,
          idempotencyKey: `admin-revoke:${id}`,
          reason: dto.reason.trim(),
        },
      });

      return tx.employerEntitlement.findUniqueOrThrow({
        where: { id },
        include: {
          ledgerEntries: {
            include: { actor: { select: { email: true } } },
            orderBy: { createdAt: 'desc' },
          },
        },
      });
    });
  }

  async processVerifiedPayment(notification: VerifiedProviderPayment) {
    return this.prisma.$transaction(
      async (tx) => {
        const webhookEvent = await tx.paymentWebhookEvent.upsert({
          where: {
            providerCode_eventId: {
              providerCode: notification.providerCode,
              eventId: notification.eventId,
            },
          },
          create: {
            providerCode: notification.providerCode,
            eventId: notification.eventId,
            payloadHash: notification.payloadHash,
            status: 'VERIFIED',
          },
          update: {},
        });

        if (webhookEvent.payloadHash !== notification.payloadHash) {
          throw new ConflictException(
            'Mã sự kiện thanh toán đã được ghi nhận với nội dung khác',
          );
        }

        if (webhookEvent.status === 'PROCESSED') {
          return { processed: true, replayed: true };
        }

        const payment = await tx.paymentTransaction.findUnique({
          where: { id: notification.transactionId },
          include: {
            order: {
              include: { benefits: { orderBy: { key: 'asc' } } },
            },
          },
        });

        if (!payment) {
          throw new NotFoundException('Không tìm thấy giao dịch thanh toán');
        }

        if (
          payment.providerCode !== notification.providerCode ||
          (payment.providerTransactionId !== null &&
            payment.providerTransactionId !== notification.providerTransactionId)
        ) {
          throw new ConflictException('Thông tin giao dịch không khớp');
        }

        if (
          payment.amountVnd !== payment.order.amountVnd ||
          payment.currency !== payment.order.currency ||
          notification.amountVnd !== payment.amountVnd ||
          notification.currency !== payment.currency ||
          !notification.providerTransactionId
        ) {
          throw new ConflictException('Số tiền giao dịch không khớp với đơn hàng');
        }

        if (payment.status === PaymentStatus.VERIFIED) {
          await tx.paymentWebhookEvent.update({
            where: { id: webhookEvent.id },
            data: {
              transactionId: payment.id,
              status: 'PROCESSED',
              processedAt: new Date(),
            },
          });
          return { processed: true, replayed: true };
        }

        if (payment.status !== PaymentStatus.PENDING) {
          throw new ConflictException('Giao dịch không ở trạng thái chờ xác nhận');
        }

        const verifiedAt = new Date();
        await tx.paymentTransaction.update({
          where: { id: payment.id },
          data: {
            status: PaymentStatus.VERIFIED,
            providerTransactionId: notification.providerTransactionId,
            verifiedAt,
          },
        });

        if (payment.order.status !== ServiceOrderStatus.PENDING_PAYMENT) {
          await tx.serviceOrder.update({
            where: { id: payment.orderId },
            data: { status: ServiceOrderStatus.PAYMENT_REVIEW_REQUIRED },
          });
          await tx.paymentWebhookEvent.update({
            where: { id: webhookEvent.id },
            data: {
              transactionId: payment.id,
              status: 'PROCESSED',
              processedAt: verifiedAt,
            },
          });
          return { processed: true, reviewRequired: true };
        }

        const orderUpdate = await tx.serviceOrder.updateMany({
          where: {
            id: payment.orderId,
            status: ServiceOrderStatus.PENDING_PAYMENT,
          },
          data: {
            status: ServiceOrderStatus.PAID,
            paidAt: verifiedAt,
          },
        });

        if (orderUpdate.count !== 1) {
          await tx.serviceOrder.update({
            where: { id: payment.orderId },
            data: { status: ServiceOrderStatus.PAYMENT_REVIEW_REQUIRED },
          });
          await tx.paymentWebhookEvent.update({
            where: { id: webhookEvent.id },
            data: {
              transactionId: payment.id,
              status: 'PROCESSED',
              processedAt: verifiedAt,
            },
          });
          return { processed: true, reviewRequired: true };
        }

        for (const benefit of payment.order.benefits) {
          const entitlement = await tx.employerEntitlement.upsert({
            where: {
              sourceTransactionId_key: {
                sourceTransactionId: payment.id,
                key: benefit.key,
              },
            },
            create: {
              employerProfileId: payment.order.employerProfileId,
              sourceTransactionId: payment.id,
              key: benefit.key,
              label: benefit.label,
              unit: benefit.unit,
              grantedQuantity: benefit.quantity,
              remainingQuantity: benefit.quantity,
              startsAt: verifiedAt,
              expiresAt: benefit.durationDays
                ? new Date(
                    verifiedAt.getTime() +
                      benefit.durationDays * 24 * 60 * 60 * 1000,
                  )
                : null,
            },
            update: {},
          });

          await tx.serviceEntitlementLedger.upsert({
            where: {
              idempotencyKey: `payment-grant:${payment.id}:${benefit.key}`,
            },
            create: {
              entitlementId: entitlement.id,
              entryType: EntitlementEntryType.GRANT,
              quantity: benefit.quantity,
              balanceAfter: benefit.quantity,
              idempotencyKey: `payment-grant:${payment.id}:${benefit.key}`,
              reason: `Xác nhận thanh toán đơn ${payment.orderId}`,
            },
            update: {},
          });
        }

        await tx.paymentWebhookEvent.update({
          where: { id: webhookEvent.id },
          data: {
            transactionId: payment.id,
            status: 'PROCESSED',
            processedAt: verifiedAt,
          },
        });

        return { processed: true, replayed: false };
      },
      { isolationLevel: 'Serializable' },
    );
  }
}
