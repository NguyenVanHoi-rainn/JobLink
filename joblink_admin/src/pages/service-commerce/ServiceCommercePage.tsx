import React, { useCallback, useEffect, useState } from 'react';
import { isAxiosError } from 'axios';
import {
  EmployerEntitlement,
  EntitlementStatus,
  PageResult,
  PaymentStatus,
  PaymentTransaction,
  ServiceCommerceSummary,
  ServiceOrder,
  ServiceOrderStatus,
  ServicePackage,
  ServicePackageInput,
  ServicePackageKind,
  serviceCommerceService,
} from '../../services/serviceCommerceService';

type Tab = 'packages' | 'orders' | 'transactions' | 'entitlements';

const initialForm: ServicePackageInput = {
  code: '',
  name: '',
  description: '',
  kind: 'SERVICE',
  priceVnd: 0,
  availableTo: [],
  isActive: true,
  sortOrder: 0,
  benefits: [],
};

const packageKindLabels: Record<ServicePackageKind, string> = {
  SERVICE: 'Dịch vụ',
  SUBSCRIPTION: 'Thuê bao',
  CREDIT_TOP_UP: 'Nạp JobLink Credits',
};

const orderStatusLabels: Record<ServiceOrderStatus, string> = {
  PENDING_PAYMENT: 'Chờ thanh toán',
  PAID: 'Đã thanh toán',
  CANCELLED: 'Đã hủy',
  EXPIRED: 'Hết hạn',
  REFUNDED: 'Đã hoàn tiền',
  PAYMENT_REVIEW_REQUIRED: 'Cần đối soát',
};

const paymentStatusLabels: Record<PaymentStatus, string> = {
  PENDING: 'Đang chờ',
  VERIFIED: 'Đã xác minh',
  FAILED: 'Thất bại',
  CANCELLED: 'Đã hủy',
  REFUNDED: 'Đã hoàn tiền',
};

const entitlementStatusLabels: Record<EntitlementStatus, string> = {
  ACTIVE: 'Đang hoạt động',
  EXHAUSTED: 'Đã sử dụng hết',
  EXPIRED: 'Hết hạn',
  REVOKED: 'Đã thu hồi',
};

function formatVnd(value: number) {
  return `${value.toLocaleString('vi-VN')} ₫`;
}

function errorMessage(error: unknown) {
  if (isAxiosError(error)) {
    const message = error.response?.data?.message;
    if (Array.isArray(message)) return message.join(', ');
    if (typeof message === 'string') return message;
  }
  return error instanceof Error ? error.message : 'Đã xảy ra lỗi không xác định.';
}

function statusClass(status: string) {
  return `status-badge status-${status.toLowerCase().replaceAll('_', '-')}`;
}

export const ServiceCommercePage: React.FC = () => {
  const [tab, setTab] = useState<Tab>('packages');
  const [summary, setSummary] = useState<ServiceCommerceSummary | null>(null);
  const [packages, setPackages] = useState<ServicePackage[]>([]);
  const [orders, setOrders] = useState<PageResult<ServiceOrder> | null>(null);
  const [transactions, setTransactions] = useState<PageResult<PaymentTransaction> | null>(null);
  const [entitlements, setEntitlements] = useState<PageResult<EmployerEntitlement> | null>(null);
  const [page, setPage] = useState(1);
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [form, setForm] = useState<ServicePackageInput | null>(null);
  const [editingId, setEditingId] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [refreshKey, setRefreshKey] = useState(0);

  const loadSummary = useCallback(async () => {
    try {
      setError(null);
      const [nextSummary, nextPackages] = await Promise.all([
        serviceCommerceService.getSummary(),
        serviceCommerceService.getPackages(),
      ]);
      setSummary(nextSummary);
      setPackages(nextPackages);
    } catch (loadError) {
      setError(`Không thể tải cấu hình dịch vụ: ${errorMessage(loadError)}`);
    }
  }, []);

  useEffect(() => {
    void loadSummary();
  }, [loadSummary, refreshKey]);

  useEffect(() => {
    if (tab === 'packages') return;
    let active = true;
    setLoading(true);
    setError(null);

    const load = async () => {
      try {
        if (tab === 'orders') {
          const result = await serviceCommerceService.getOrders(
            page,
            statusFilter as ServiceOrderStatus | 'ALL',
          );
          if (active) setOrders(result);
        } else if (tab === 'transactions') {
          const result = await serviceCommerceService.getTransactions(
            page,
            statusFilter as PaymentStatus | 'ALL',
          );
          if (active) setTransactions(result);
        } else {
          const result = await serviceCommerceService.getEntitlements(
            page,
            statusFilter as EntitlementStatus | 'ALL',
          );
          if (active) setEntitlements(result);
        }
      } catch (loadError) {
        if (active) setError(`Không thể tải dữ liệu: ${errorMessage(loadError)}`);
      } finally {
        if (active) setLoading(false);
      }
    };

    void load();
    return () => {
      active = false;
    };
  }, [tab, page, statusFilter, refreshKey]);

  const changeTab = (nextTab: Tab) => {
    setTab(nextTab);
    setPage(1);
    setStatusFilter('ALL');
  };

  const openNewPackage = () => {
    setEditingId(null);
    setForm({ ...initialForm, benefits: [] });
  };

  const openEditPackage = (item: ServicePackage) => {
    setEditingId(item.id);
    setForm({
      code: item.code,
      name: item.name,
      description: item.description ?? '',
      kind: item.kind,
      priceVnd: item.priceVnd,
      availableTo: [...item.availableTo],
      isActive: item.isActive,
      sortOrder: item.sortOrder,
      benefits: item.benefits.map((benefit) => ({ ...benefit })),
    });
  };

  const savePackage = async (event: React.FormEvent<HTMLFormElement>) => {
    event.preventDefault();
    if (!form) return;
    try {
      setSaving(true);
      setError(null);
      if (editingId) {
        await serviceCommerceService.updatePackage(editingId, form);
      } else {
        await serviceCommerceService.createPackage(form);
      }
      setForm(null);
      setEditingId(null);
      setRefreshKey((key) => key + 1);
    } catch (saveError) {
      setError(`Không thể lưu gói dịch vụ: ${errorMessage(saveError)}`);
    } finally {
      setSaving(false);
    }
  };

  const cancelOrder = async (order: ServiceOrder) => {
    const reason = window.prompt(`Lý do hủy đơn ${order.id}:`);
    if (!reason?.trim()) return;
    try {
      await serviceCommerceService.cancelOrder(order.id, reason.trim());
      setRefreshKey((key) => key + 1);
    } catch (actionError) {
      setError(`Không thể hủy đơn hàng: ${errorMessage(actionError)}`);
    }
  };

  const revokeEntitlement = async (entitlement: EmployerEntitlement) => {
    const reason = window.prompt(`Lý do thu hồi quyền lợi "${entitlement.label}":`);
    if (!reason?.trim()) return;
    try {
      await serviceCommerceService.revokeEntitlement(entitlement.id, reason.trim());
      setRefreshKey((key) => key + 1);
    } catch (actionError) {
      setError(`Không thể thu hồi quyền lợi: ${errorMessage(actionError)}`);
    }
  };

  const updateForm = <K extends keyof ServicePackageInput>(
    key: K,
    value: ServicePackageInput[K],
  ) => {
    setForm((current) => current ? { ...current, [key]: value } : current);
  };

  const updateBenefit = (
    index: number,
    key: keyof ServicePackageInput['benefits'][number],
    value: string | number | null,
  ) => {
    setForm((current) => {
      if (!current) return current;
      const benefits = current.benefits.map((benefit, benefitIndex) =>
        benefitIndex === index ? { ...benefit, [key]: value } : benefit,
      );
      return { ...current, benefits };
    });
  };

  const pageResult =
    tab === 'orders' ? orders :
      tab === 'transactions' ? transactions :
        tab === 'entitlements' ? entitlements : null;

  const refresh = () => setRefreshKey((key) => key + 1);

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">THƯƠNG MẠI</p>
          <h1>Dịch vụ & thanh toán</h1>
          <p className="page-description">Cấu hình gói và theo dõi sổ đơn hàng, giao dịch, quyền lợi.</p>
        </div>
        <button className="button button-secondary" onClick={refresh} disabled={loading || saving}>
          Làm mới
        </button>
      </div>

      {summary && (
        <>
          <div className="stats-grid commerce-stats">
            <article className="stat-card"><div className="stat-label">Đơn hàng</div><div className="stat-value">{summary.orders.total.toLocaleString('vi-VN')}</div><div className="stat-note">{summary.orders.pendingPayment} chờ thanh toán</div></article>
            <article className="stat-card"><div className="stat-label">Giao dịch đã xác minh</div><div className="stat-value">{summary.payments.verifiedCount.toLocaleString('vi-VN')}</div><div className="stat-note">Chỉ tính giao dịch đã xác minh</div></article>
            <article className="stat-card"><div className="stat-label">Doanh thu xác minh</div><div className="stat-value commerce-revenue">{formatVnd(summary.payments.verifiedAmountVnd)}</div><div className="stat-note">Không bao gồm giao dịch chờ/thất bại</div></article>
            <article className="stat-card"><div className="stat-label">Quyền lợi hoạt động</div><div className="stat-value">{summary.activeEntitlements.toLocaleString('vi-VN')}</div><div className="stat-note">{summary.orders.paymentReviewRequired} đơn cần đối soát</div></article>
          </div>
          <div className="commerce-provider-notice" role="status">
            <strong>Chưa bật thanh toán trực tuyến.</strong> {summary.checkout.message}
          </div>
        </>
      )}

      {error && <div className="state-message state-error" role="alert">{error}</div>}

      <div className="commerce-tabs" role="tablist" aria-label="Quản lý thương mại">
        {([
          ['packages', 'Gói dịch vụ'],
          ['orders', 'Đơn hàng'],
          ['transactions', 'Giao dịch'],
          ['entitlements', 'Quyền lợi'],
        ] as const).map(([key, label]) => (
          <button
            key={key}
            role="tab"
            aria-selected={tab === key}
            className={`commerce-tab${tab === key ? ' commerce-tab-active' : ''}`}
            onClick={() => changeTab(key)}
          >
            {label}
          </button>
        ))}
      </div>

      {tab === 'packages' && (
        <section>
          <div className="commerce-section-heading">
            <div>
              <h2>Cấu hình gói</h2>
              <p>Giá VND và quyền lợi được lưu theo phiên bản; đơn hàng giữ nguyên bản chụp lúc tạo.</p>
            </div>
            <button className="button button-primary" onClick={openNewPackage}>Tạo gói</button>
          </div>
          {packages.length === 0 ? (
            <div className="state-message">Chưa có gói dịch vụ. Tạo gói đầu tiên để cấu hình giá và quyền lợi.</div>
          ) : (
            <div className="table-card">
              <div className="table-scroll">
                <table className="admin-table">
                  <thead><tr><th>Gói</th><th>Loại</th><th>Giá</th><th>Đối tượng</th><th>Quyền lợi</th><th>Trạng thái</th><th></th></tr></thead>
                  <tbody>
                    {packages.map((item) => (
                      <tr key={item.id}>
                        <td><div className="cell-primary">{item.name}</div><div className="cell-secondary">{item.code} · v{item.version}</div></td>
                        <td>{packageKindLabels[item.kind]}</td>
                        <td>{formatVnd(item.priceVnd)}</td>
                        <td>{item.availableTo.length === 0 ? 'Tất cả Employer' : item.availableTo.join(', ')}</td>
                        <td><div className="commerce-benefit-list">{item.benefits.map((benefit) => <span key={benefit.key}>{benefit.label}: {benefit.quantity.toLocaleString('vi-VN')} {benefit.unit}{benefit.durationDays ? ` / ${benefit.durationDays} ngày` : ''}</span>)}</div></td>
                        <td><span className={statusClass(item.isActive ? 'ACTIVE' : 'REVOKED')}>{item.isActive ? 'Đang bán' : 'Đã lưu trữ'}</span></td>
                        <td><button className="button button-secondary" onClick={() => openEditPackage(item)}>Chỉnh sửa</button></td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </div>
          )}
        </section>
      )}

      {tab !== 'packages' && (
        <>
          <div className="filter-bar">
            <select
              aria-label="Lọc trạng thái"
              value={statusFilter}
              onChange={(event) => {
                setStatusFilter(event.target.value);
                setPage(1);
              }}
            >
              <option value="ALL">Tất cả trạng thái</option>
              {tab === 'orders' && Object.entries(orderStatusLabels).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
              {tab === 'transactions' && Object.entries(paymentStatusLabels).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
              {tab === 'entitlements' && Object.entries(entitlementStatusLabels).map(([value, label]) => <option key={value} value={value}>{label}</option>)}
            </select>
            <span className="result-count">{pageResult ? `${pageResult.total.toLocaleString('vi-VN')} kết quả` : ''}</span>
          </div>
          {loading && <div className="state-message">Đang tải dữ liệu...</div>}
          {!loading && tab === 'orders' && (
            orders?.items.length ? (
              <div className="table-card">
                <div className="table-scroll">
                  <table className="admin-table">
                    <thead><tr><th>Đơn hàng</th><th>Nhà tuyển dụng</th><th>Số tiền</th><th>Trạng thái</th><th>Ngày tạo</th><th></th></tr></thead>
                    <tbody>{orders.items.map((order) => (
                      <tr key={order.id}>
                        <td><div className="cell-primary">{order.packageName}</div><div className="cell-secondary">{order.id}</div></td>
                        <td><div className="cell-primary">{order.employerProfile.companyName}</div><div className="cell-secondary">{order.employerProfile.user.email}</div></td>
                        <td>{formatVnd(order.amountVnd)}</td>
                        <td><span className={statusClass(order.status)}>{orderStatusLabels[order.status]}</span></td>
                        <td>{new Date(order.createdAt).toLocaleString('vi-VN')}</td>
                        <td>{order.status === 'PENDING_PAYMENT' && <button className="button button-danger" onClick={() => void cancelOrder(order)}>Hủy đơn</button>}</td>
                      </tr>
                    ))}</tbody>
                  </table>
                </div>
              </div>
            ) : <div className="state-message">Chưa có đơn hàng phù hợp.</div>
          )}
          {!loading && tab === 'transactions' && (
            transactions?.items.length ? (
              <div className="table-card">
                <div className="table-scroll">
                  <table className="admin-table">
                    <thead><tr><th>Giao dịch</th><th>Đơn hàng</th><th>Nhà tuyển dụng</th><th>Nhà cung cấp</th><th>Số tiền</th><th>Trạng thái</th><th>Ngày</th></tr></thead>
                    <tbody>{transactions.items.map((transaction) => (
                      <tr key={transaction.id}>
                        <td><div className="cell-primary">{transaction.id}</div><div className="cell-secondary">{transaction.providerTransactionId ?? 'Chưa có mã phía nhà cung cấp'}</div></td>
                        <td>{transaction.order.packageName}<div className="cell-secondary">{transaction.order.id}</div></td>
                        <td><div className="cell-primary">{transaction.order.employerProfile.companyName}</div><div className="cell-secondary">{transaction.order.employerProfile.user.email}</div></td>
                        <td>{transaction.providerCode}</td>
                        <td>{formatVnd(transaction.amountVnd)}</td>
                        <td><span className={statusClass(transaction.status)}>{paymentStatusLabels[transaction.status]}</span></td>
                        <td>{new Date(transaction.createdAt).toLocaleString('vi-VN')}</td>
                      </tr>
                    ))}</tbody>
                  </table>
                </div>
              </div>
            ) : <div className="state-message">Chưa có giao dịch. Giao dịch chỉ được ghi nhận sau khi tích hợp và xác minh nhà cung cấp thanh toán.</div>
          )}
          {!loading && tab === 'entitlements' && (
            entitlements?.items.length ? (
              <div className="table-card">
                <div className="table-scroll">
                  <table className="admin-table">
                    <thead><tr><th>Quyền lợi</th><th>Employer</th><th>Số lượng</th><th>Nguồn xác minh</th><th>Trạng thái</th><th>Lịch sử</th><th></th></tr></thead>
                    <tbody>{entitlements.items.map((entitlement) => (
                      <tr key={entitlement.id}>
                        <td><div className="cell-primary">{entitlement.label}</div><div className="cell-secondary">{entitlement.key}</div></td>
                        <td><div className="cell-primary">{entitlement.employerProfile.companyName}</div><div className="cell-secondary">{entitlement.employerProfile.user.email}</div></td>
                        <td>{entitlement.remainingQuantity.toLocaleString('vi-VN')} / {entitlement.grantedQuantity.toLocaleString('vi-VN')} {entitlement.unit}</td>
                        <td>{entitlement.sourceTransaction.order.packageName}<div className="cell-secondary">{paymentStatusLabels[entitlement.sourceTransaction.status]}</div></td>
                        <td><span className={statusClass(entitlement.status)}>{entitlementStatusLabels[entitlement.status]}</span></td>
                        <td>{entitlement.ledgerEntries.length} mục</td>
                        <td>{entitlement.status === 'ACTIVE' && entitlement.remainingQuantity > 0 && <button className="button button-danger" onClick={() => void revokeEntitlement(entitlement)}>Thu hồi</button>}</td>
                      </tr>
                    ))}</tbody>
                  </table>
                </div>
              </div>
            ) : <div className="state-message">Chưa có quyền lợi. Hệ thống chỉ cấp quyền sau giao dịch đã xác minh.</div>
          )}
          {pageResult && pageResult.totalPages > 1 && (
            <div className="commerce-pagination">
              <button className="button button-secondary" disabled={page <= 1 || loading} onClick={() => setPage((value) => value - 1)}>Trước</button>
              <span>Trang {page} / {pageResult.totalPages}</span>
              <button className="button button-secondary" disabled={page >= pageResult.totalPages || loading} onClick={() => setPage((value) => value + 1)}>Tiếp</button>
            </div>
          )}
        </>
      )}

      {form && (
        <div className="modal-backdrop" role="presentation">
          <form className="commerce-modal" onSubmit={(event) => void savePackage(event)}>
            <div className="commerce-modal-heading">
              <div><p className="eyebrow">CẤU HÌNH SẢN PHẨM</p><h2>{editingId ? 'Chỉnh sửa gói dịch vụ' : 'Tạo gói dịch vụ'}</h2></div>
              <button type="button" className="button button-secondary" onClick={() => setForm(null)}>Đóng</button>
            </div>
            <div className="commerce-form-grid">
              <label>Mã gói<input required maxLength={60} value={form.code} onChange={(event) => updateForm('code', event.target.value.toUpperCase())} /></label>
              <label>Tên gói<input required maxLength={120} value={form.name} onChange={(event) => updateForm('name', event.target.value)} /></label>
              <label>Loại gói<select value={form.kind} onChange={(event) => updateForm('kind', event.target.value as ServicePackageKind)}><option value="SERVICE">Dịch vụ</option><option value="SUBSCRIPTION">Thuê bao</option><option value="CREDIT_TOP_UP">Nạp JobLink Credits</option></select></label>
              <label>Giá (VND)<input required type="number" min={1} step={1} value={form.priceVnd} onChange={(event) => updateForm('priceVnd', Number(event.target.value))} /></label>
              <label>Thứ tự<input type="number" min={0} step={1} value={form.sortOrder} onChange={(event) => updateForm('sortOrder', Number(event.target.value))} /></label>
              <label>Áp dụng cho<select value={form.availableTo.length === 0 ? 'ALL' : form.availableTo.join(',')} onChange={(event) => updateForm('availableTo', event.target.value === 'ALL' ? [] : event.target.value.split(',') as ('COMPANY' | 'INDIVIDUAL')[])}><option value="ALL">Tất cả Employer</option><option value="COMPANY">Doanh nghiệp</option><option value="INDIVIDUAL">Cá nhân / hộ gia đình</option><option value="COMPANY,INDIVIDUAL">Doanh nghiệp và cá nhân</option></select></label>
              <label className="commerce-form-wide">Mô tả<textarea rows={3} maxLength={4000} value={form.description} onChange={(event) => updateForm('description', event.target.value)} /></label>
              <label className="commerce-checkbox"><input type="checkbox" checked={form.isActive} onChange={(event) => updateForm('isActive', event.target.checked)} /> Đang mở bán</label>
            </div>
            <div className="commerce-benefit-editor">
              <div className="commerce-section-heading"><div><h3>Quyền lợi</h3><p>Chỉ dùng mã quyền lợi được Backend hỗ trợ; số lượng và thời hạn cấu hình tại đây.</p></div><button type="button" className="button button-secondary" onClick={() => updateForm('benefits', [...form.benefits, { key: '', label: '', quantity: 1, unit: '', durationDays: null }])}>Thêm quyền lợi</button></div>
              {form.benefits.map((benefit, index) => (
                <div className="commerce-benefit-row" key={`benefit-${index}`}>
                  <label>Mã<input required maxLength={80} pattern="[a-z][a-z0-9._-]*" value={benefit.key} onChange={(event) => updateBenefit(index, 'key', event.target.value)} /></label>
                  <label>Tên hiển thị<input required maxLength={120} value={benefit.label} onChange={(event) => updateBenefit(index, 'label', event.target.value)} /></label>
                  <label>Số lượng<input required type="number" min={1} step={1} value={benefit.quantity} onChange={(event) => updateBenefit(index, 'quantity', Number(event.target.value))} /></label>
                  <label>Đơn vị<input required maxLength={30} pattern="[a-zA-Z][a-zA-Z0-9_-]*" value={benefit.unit} onChange={(event) => updateBenefit(index, 'unit', event.target.value)} /></label>
                  <label>Thời hạn (ngày)<input type="number" min={1} step={1} placeholder="Không hết hạn" value={benefit.durationDays ?? ''} onChange={(event) => updateBenefit(index, 'durationDays', event.target.value === '' ? null : Number(event.target.value))} /></label>
                  <button type="button" className="button button-danger" aria-label="Xóa quyền lợi" onClick={() => updateForm('benefits', form.benefits.filter((_, benefitIndex) => benefitIndex !== index))}>Xóa</button>
                </div>
              ))}
            </div>
            <div className="commerce-modal-actions">
              <button type="button" className="button button-secondary" onClick={() => setForm(null)}>Hủy</button>
              <button type="submit" className="button button-primary" disabled={saving}>{saving ? 'Đang lưu...' : 'Lưu gói'}</button>
            </div>
          </form>
        </div>
      )}
    </section>
  );
};
