import api from './api';

export type ServicePackageKind = 'SERVICE' | 'SUBSCRIPTION' | 'CREDIT_TOP_UP';
export type ServiceOrderStatus =
  | 'PENDING_PAYMENT'
  | 'PAID'
  | 'CANCELLED'
  | 'EXPIRED'
  | 'REFUNDED'
  | 'PAYMENT_REVIEW_REQUIRED';
export type PaymentStatus = 'PENDING' | 'VERIFIED' | 'FAILED' | 'CANCELLED' | 'REFUNDED';
export type EntitlementStatus = 'ACTIVE' | 'EXHAUSTED' | 'EXPIRED' | 'REVOKED';

export interface ServicePackageBenefit {
  key: string;
  label: string;
  quantity: number;
  unit: string;
  durationDays: number | null;
}

export interface ServicePackage {
  id: string;
  code: string;
  name: string;
  description: string | null;
  kind: ServicePackageKind;
  priceVnd: number;
  availableTo: ('COMPANY' | 'INDIVIDUAL')[];
  isActive: boolean;
  sortOrder: number;
  version: number;
  benefits: ServicePackageBenefit[];
}

export interface PageResult<T> {
  items: T[];
  total: number;
  page: number;
  limit: number;
  totalPages: number;
}

export interface ServiceCommerceSummary {
  orders: {
    total: number;
    pendingPayment: number;
    paid: number;
    cancelled: number;
    paymentReviewRequired: number;
  };
  payments: {
    verifiedCount: number;
    verifiedAmountVnd: number;
  };
  activeEntitlements: number;
  checkout: {
    available: boolean;
    providerCode: string | null;
    message: string;
  };
}

export interface ServiceOrder {
  id: string;
  packageCode: string;
  packageName: string;
  packageVersion: number;
  amountVnd: number;
  currency: string;
  status: ServiceOrderStatus;
  createdAt: string;
  cancellationReason: string | null;
  employerProfile: {
    companyName: string;
    employerType: 'COMPANY' | 'INDIVIDUAL' | null;
    user: { email: string };
  };
}

export interface PaymentTransaction {
  id: string;
  providerCode: string;
  providerTransactionId: string | null;
  amountVnd: number;
  currency: string;
  status: PaymentStatus;
  createdAt: string;
  verifiedAt: string | null;
  order: {
    id: string;
    packageName: string;
    status: ServiceOrderStatus;
    employerProfile: {
      companyName: string;
      user: { email: string };
    };
  };
}

export interface EmployerEntitlement {
  id: string;
  key: string;
  label: string;
  unit: string;
  grantedQuantity: number;
  remainingQuantity: number;
  status: EntitlementStatus;
  expiresAt: string | null;
  createdAt: string;
  employerProfile: {
    companyName: string;
    user: { email: string };
  };
  sourceTransaction: {
    status: PaymentStatus;
    order: { packageName: string };
  };
  ledgerEntries: {
    id: string;
    entryType: 'GRANT' | 'CONSUME' | 'REVOKE';
    quantity: number;
    balanceAfter: number;
    reason: string | null;
    createdAt: string;
    actor: { email: string } | null;
  }[];
}

export interface ServicePackageInput {
  code: string;
  name: string;
  description: string;
  kind: ServicePackageKind;
  priceVnd: number;
  availableTo: ('COMPANY' | 'INDIVIDUAL')[];
  isActive: boolean;
  sortOrder: number;
  benefits: ServicePackageBenefit[];
}

export const serviceCommerceService = {
  getSummary: async () => {
    const response = await api.get<ServiceCommerceSummary>('/admin/service-commerce/summary');
    return response.data;
  },
  getPackages: async () => {
    const response = await api.get<ServicePackage[]>('/admin/service-commerce/packages');
    return response.data;
  },
  createPackage: async (packageInput: ServicePackageInput) => {
    const response = await api.post<ServicePackage>('/admin/service-commerce/packages', packageInput);
    return response.data;
  },
  updatePackage: async (id: string, packageInput: ServicePackageInput) => {
    const response = await api.put<ServicePackage>(`/admin/service-commerce/packages/${id}`, packageInput);
    return response.data;
  },
  getOrders: async (page: number, status?: ServiceOrderStatus | 'ALL') => {
    const response = await api.get<PageResult<ServiceOrder>>('/admin/service-commerce/orders', {
      params: { page, limit: 25, ...(status && status !== 'ALL' ? { status } : {}) },
    });
    return response.data;
  },
  cancelOrder: async (id: string, reason: string) => {
    const response = await api.patch(`/admin/service-commerce/orders/${id}/cancel`, { reason });
    return response.data;
  },
  getTransactions: async (page: number, status?: PaymentStatus | 'ALL') => {
    const response = await api.get<PageResult<PaymentTransaction>>('/admin/service-commerce/transactions', {
      params: { page, limit: 25, ...(status && status !== 'ALL' ? { status } : {}) },
    });
    return response.data;
  },
  getEntitlements: async (page: number, status?: EntitlementStatus | 'ALL') => {
    const response = await api.get<PageResult<EmployerEntitlement>>('/admin/service-commerce/entitlements', {
      params: { page, limit: 25, ...(status && status !== 'ALL' ? { status } : {}) },
    });
    return response.data;
  },
  revokeEntitlement: async (id: string, reason: string) => {
    const response = await api.patch(`/admin/service-commerce/entitlements/${id}/revoke`, { reason });
    return response.data;
  },
};
