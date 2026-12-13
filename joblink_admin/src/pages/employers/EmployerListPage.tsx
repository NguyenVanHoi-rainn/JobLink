import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { employerService } from '../../services/employerService';
import { EmployerVerification } from '../../types/employer';

const verificationLabels: Record<EmployerVerification['verificationStatus'], string> = {
  UNVERIFIED: 'Chưa gửi xác minh',
  PENDING: 'Chờ xác minh',
  VERIFIED: 'Đã xác minh',
  REJECTED: 'Bị từ chối',
};

const REJECT_PRESETS = [
  'Ảnh giấy phép kinh doanh / mặt tiền cửa hàng mờ, không đọc được thông tin',
  'Mã số thuế hoặc địa chỉ cơ sở không khớp với hồ sơ đăng ký',
  'Thiếu thông tin người đại diện hoặc số điện thoại liên hệ chưa xác thực',
  'Ngành nghề hoạt động không thuộc phạm vi hỗ trợ của nền tảng',
];

export const EmployerListPage: React.FC = () => {
  const [employers, setEmployers] = useState<EmployerVerification[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  // Bộ lọc & phân trang
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [typeFilter, setTypeFilter] = useState('ALL');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(12);

  // Chọn hàng loạt & Modal
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [approveTargets, setApproveTargets] = useState<EmployerVerification[]>([]);
  const [rejectTarget, setRejectTarget] = useState<EmployerVerification | null>(null);
  const [selectedDetail, setSelectedDetail] = useState<EmployerVerification | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);
  const [rejectReason, setRejectReason] = useState('');
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const fetchEmployers = useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const data = await employerService.getPendingVerifications(statusFilter, typeFilter);
      setEmployers(data);
      setSelectedIds([]);
    } catch {
      setError('Không thể tải danh sách nhà tuyển dụng. Hãy thử tải lại.');
    } finally {
      setLoading(false);
    }
  }, [statusFilter, typeFilter]);

  useEffect(() => {
    void fetchEmployers();
  }, [fetchEmployers]);

  const pendingCount = useMemo(
    () => employers.filter((e) => e.verificationStatus === 'PENDING').length,
    [employers],
  );

  const filteredEmployers = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    const list = employers.filter((employer) => {
      const matchesSearch =
        !term ||
        (employer.companyName ?? '').toLocaleLowerCase().includes(term) ||
        (employer.contactName ?? '').toLocaleLowerCase().includes(term) ||
        employer.user.email.toLocaleLowerCase().includes(term) ||
        (employer.taxCode ?? '').toLocaleLowerCase().includes(term) ||
        (employer.address ?? '').toLocaleLowerCase().includes(term);

      return (
        matchesSearch &&
        (statusFilter === 'ALL' || employer.verificationStatus === statusFilter) &&
        (typeFilter === 'ALL' || employer.employerType === typeFilter)
      );
    });

    // Ưu tiên hồ sơ đang chờ xác minh (PENDING) lên đầu danh sách
    return [...list].sort((a, b) => {
      if (a.verificationStatus === 'PENDING' && b.verificationStatus !== 'PENDING') return -1;
      if (a.verificationStatus !== 'PENDING' && b.verificationStatus === 'PENDING') return 1;
      return new Date(b.user.createdAt).getTime() - new Date(a.user.createdAt).getTime();
    });
  }, [employers, search, statusFilter, typeFilter]);

  useEffect(() => {
    setPage(1);
  }, [search, statusFilter, typeFilter, pageSize]);

  const totalPages = Math.max(1, Math.ceil(filteredEmployers.length / pageSize));
  const paginatedEmployers = useMemo(() => {
    const start = (page - 1) * pageSize;
    return filteredEmployers.slice(start, start + pageSize);
  }, [filteredEmployers, page, pageSize]);

  const toggleSelectOne = (id: string) => {
    setSelectedIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id],
    );
  };

  const openDetails = async (id: string) => {
    try {
      setDetailLoading(true);
      setSelectedDetail(null);
      const details = await employerService.getVerificationDetail(id);
      setSelectedDetail(details);
    } catch {
      setToast({ type: 'error', text: 'Không thể tải chi tiết hồ sơ.' });
    } finally {
      setDetailLoading(false);
    }
  };

  const openBusinessLicense = async (id: string) => {
    try {
      const file = await employerService.getVerificationFile(id);
      const url = window.URL.createObjectURL(file);
      window.open(url, '_blank', 'noopener,noreferrer');
      window.setTimeout(() => window.URL.revokeObjectURL(url), 60_000);
    } catch {
      setToast({ type: 'error', text: 'Không thể mở tài liệu pháp lý.' });
    }
  };

  const handleConfirmApprove = async () => {
    if (approveTargets.length === 0) return;
    try {
      setSaving(true);
      await Promise.all(approveTargets.map((emp) => employerService.approveEmployer(emp.id)));
      setToast({
        type: 'success',
        text: `Đã xác minh thành công ${approveTargets.length} nhà tuyển dụng.`,
      });
      setApproveTargets([]);
      setSelectedDetail(null);
      await fetchEmployers();
    } catch {
      setToast({ type: 'error', text: 'Không thể duyệt hồ sơ đã chọn.' });
    } finally {
      setSaving(false);
    }
  };

  const openRejectModal = (employer: EmployerVerification) => {
    setRejectReason(REJECT_PRESETS[0]);
    setRejectTarget(employer);
  };

  const handleReject = async (event: React.FormEvent) => {
    event.preventDefault();
    if (!rejectTarget || !rejectReason.trim()) return;

    try {
      setSaving(true);
      await employerService.rejectEmployer(rejectTarget.id, rejectReason.trim());
      setToast({
        type: 'success',
        text:
          rejectTarget.verificationStatus === 'VERIFIED'
            ? 'Đã thu hồi trạng thái xác minh của nhà tuyển dụng.'
            : 'Đã từ chối hồ sơ và gửi lý do phản hồi.',
      });
      setRejectTarget(null);
      setSelectedDetail(null);
      setRejectReason('');
      await fetchEmployers();
    } catch {
      setToast({ type: 'error', text: 'Không thể cập nhật trạng thái hồ sơ này.' });
    } finally {
      setSaving(false);
    }
  };

  const handleExportCsv = () => {
    if (filteredEmployers.length === 0) return;
    const headers = ['STT', 'Tên đơn vị / Đại diện', 'Email', 'Loại hình', 'Mã số thuế', 'Địa chỉ', 'Trạng thái', 'Ngày tạo'];
    const rows = filteredEmployers.map((emp, idx) => [
      idx + 1,
      emp.companyName || emp.contactName || 'Nhà tuyển dụng',
      emp.user.email,
      emp.employerType === 'COMPANY' ? 'Doanh nghiệp' : 'Cá nhân / Hộ gia đình',
      emp.taxCode || '',
      emp.address || '',
      verificationLabels[emp.verificationStatus],
      new Date(emp.user.createdAt).toLocaleDateString('vi-VN'),
    ]);

    const csvContent =
      '\uFEFF' +
      [headers, ...rows]
        .map((row) =>
          row.map((cell) => `"${String(cell ?? '').replace(/"/g, '""')}"`).join(','),
        )
        .join('\n');

    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `joblink_employers_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
    setToast({ type: 'success', text: `Đã xuất ${filteredEmployers.length} hồ sơ ra file CSV.` });
  };

  const selectedPendingEmployers = employers.filter(
    (e) => selectedIds.includes(e.id) && e.verificationStatus === 'PENDING',
  );

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">ĐỐI TÁC</p>
          <h1>Nhà tuyển dụng</h1>
          <p className="page-description">
            Xác thực pháp lý (KYC), kiểm tra địa chỉ cơ sở và quản lý đối tác tuyển dụng.
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            className="button button-secondary"
            onClick={handleExportCsv}
            disabled={loading || filteredEmployers.length === 0}
          >
            Xuất CSV ({filteredEmployers.length})
          </button>
          <button
            className="button button-secondary"
            onClick={() => void fetchEmployers()}
            disabled={loading}
          >
            {loading ? 'Đang tải...' : 'Làm mới'}
          </button>
        </div>
      </div>

      {toast && (
        <div
          className={`state-message ${toast.type === 'error' ? 'state-error' : ''}`}
          style={
            toast.type === 'success'
              ? { background: '#dcfce7', color: '#15803d', borderColor: '#86efac' }
              : undefined
          }
          role="status"
        >
          {toast.text}
        </div>
      )}

      <div className="filter-bar">
        <input
          aria-label="Tìm nhà tuyển dụng"
          placeholder="Tìm tên, email, địa chỉ hoặc mã số thuế..."
          value={search}
          onChange={(event) => setSearch(event.target.value)}
        />
        <select
          aria-label="Lọc xác minh"
          value={statusFilter}
          onChange={(event) => setStatusFilter(event.target.value)}
        >
          <option value="ALL">Tất cả trạng thái ({employers.length})</option>
          {Object.entries(verificationLabels).map(([status, label]) => {
            const count = employers.filter((e) => e.verificationStatus === status).length;
            return (
              <option key={status} value={status}>
                {label} ({count})
              </option>
            );
          })}
        </select>
        <select
          aria-label="Lọc loại nhà tuyển dụng"
          value={typeFilter}
          onChange={(event) => setTypeFilter(event.target.value)}
        >
          <option value="ALL">Tất cả loại nhà tuyển dụng</option>
          <option value="COMPANY">Doanh nghiệp</option>
          <option value="INDIVIDUAL">Cá nhân / Hộ gia đình</option>
        </select>
        <span className="result-count">
          {loading && employers.length === 0
            ? 'Đang tải...'
            : `${filteredEmployers.length} hồ sơ${pendingCount > 0 ? ` (${pendingCount} chờ duyệt)` : ''}`}
        </span>
      </div>

      {selectedPendingEmployers.length > 0 && (
        <div
          style={{
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'space-between',
            gap: '12px',
            padding: '10px 16px',
            marginBottom: '14px',
            background: '#eff6ff',
            border: '1px solid #bfdbfe',
            borderRadius: '10px',
            flexWrap: 'wrap',
          }}
        >
          <strong style={{ color: '#1e40af', fontSize: '14px' }}>
            Đã chọn {selectedPendingEmployers.length} hồ sơ chờ xác minh
          </strong>
          <div style={{ display: 'flex', gap: '8px' }}>
            <button
              className="button button-success"
              disabled={saving}
              onClick={() => setApproveTargets(selectedPendingEmployers)}
            >
              Duyệt hàng loạt ({selectedPendingEmployers.length})
            </button>
            <button
              className="button button-secondary"
              onClick={() => setSelectedIds([])}
            >
              Bỏ chọn
            </button>
          </div>
        </div>
      )}

      {error && (
        <div className="state-message state-error" role="alert">
          {error}
        </div>
      )}
      {loading && employers.length === 0 && (
        <div className="state-message">Đang tải nhà tuyển dụng...</div>
      )}

      {!loading && !error && filteredEmployers.length === 0 && (
        <div className="state-message">
          {employers.length === 0
            ? 'Chưa có hồ sơ nhà tuyển dụng.'
            : 'Không tìm thấy hồ sơ phù hợp.'}
        </div>
      )}

      <div className="employer-grid">
        {paginatedEmployers.map((employer) => (
          <article className="employer-card" key={employer.id}>
            <div className="employer-card-heading">
              <div style={{ display: 'flex', gap: '10px', alignItems: 'flex-start' }}>
                {employer.verificationStatus === 'PENDING' && (
                  <input
                    type="checkbox"
                    style={{ marginTop: '4px' }}
                    aria-label={`Chọn hồ sơ ${employer.companyName || employer.user.email}`}
                    checked={selectedIds.includes(employer.id)}
                    onChange={() => toggleSelectOne(employer.id)}
                  />
                )}
                <div>
                  <h2>{employer.contactName || employer.companyName || 'Nhà tuyển dụng'}</h2>
                  <p>{employer.user.email}</p>
                  <small>
                    {employer.employerType === 'INDIVIDUAL'
                      ? 'Cá nhân / Hộ gia đình'
                      : employer.employerType === 'COMPANY'
                        ? 'Doanh nghiệp / Cửa hàng'
                        : 'Chưa phân loại'}
                  </small>
                </div>
              </div>
              <span
                className={`status-badge status-${employer.verificationStatus.toLowerCase()}`}
              >
                {verificationLabels[employer.verificationStatus]}
              </span>
            </div>

            <dl className="employer-details">
              <div>
                <dt>
                  {employer.employerType === 'INDIVIDUAL' ? 'Xác minh danh tính' : 'Mã số thuế'}
                </dt>
                <dd>
                  {employer.employerType === 'INDIVIDUAL'
                    ? employer.phoneVerifiedAt && employer.identityVerifiedAt
                      ? 'Đã xác minh danh tính'
                      : employer.phoneVerifiedAt
                        ? 'Đã xác minh điện thoại'
                        : 'Chưa xác minh'
                    : employer.taxCode || 'Chưa cập nhật'}
                </dd>
              </div>
              <div>
                <dt>Địa chỉ</dt>
                <dd>{employer.address || 'Chưa cập nhật'}</dd>
              </div>
              <div>
                <dt>Ngày tạo</dt>
                <dd>{new Date(employer.user.createdAt).toLocaleDateString('vi-VN')}</dd>
              </div>
            </dl>

            <div className="card-actions">
              <button
                className="button button-secondary"
                onClick={() => void openDetails(employer.id)}
              >
                Xem chi tiết
              </button>
              {employer.employerType === 'COMPANY' && employer.businessLicense && (
                <button
                  className="button button-secondary"
                  onClick={() => void openBusinessLicense(employer.id)}
                >
                  Xem giấy phép
                </button>
              )}
            </div>

            {employer.rejectionReason && (
              <p className="rejection-reason">
                <strong>Lý do từ chối:</strong> {employer.rejectionReason}
              </p>
            )}

            {employer.verificationStatus === 'PENDING' && (
              <div className="card-actions">
                <button
                  className="button button-success"
                  disabled={saving}
                  onClick={() => setApproveTargets([employer])}
                >
                  Duyệt hồ sơ
                </button>
                <button
                  className="button button-danger"
                  disabled={saving}
                  onClick={() => openRejectModal(employer)}
                >
                  Từ chối
                </button>
              </div>
            )}
          </article>
        ))}
      </div>

      {/* Thanh phân trang */}
      {filteredEmployers.length > pageSize && (
        <div
          style={{
            display: 'flex',
            justifyContent: 'space-between',
            alignItems: 'center',
            padding: '12px 16px',
            marginTop: '16px',
            background: '#fff',
            border: '1px solid #e2e8f0',
            borderRadius: '10px',
            gap: '12px',
            flexWrap: 'wrap',
          }}
        >
          <div style={{ fontSize: '13px', color: '#64748b' }}>
            Hiển thị {(page - 1) * pageSize + 1}–
            {Math.min(page * pageSize, filteredEmployers.length)} trên tổng{' '}
            <strong>{filteredEmployers.length}</strong> hồ sơ
          </div>

          <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
            <select
              aria-label="Số thẻ mỗi trang"
              value={pageSize}
              onChange={(e) => setPageSize(Number(e.target.value))}
              style={{
                padding: '6px 8px',
                borderRadius: '6px',
                border: '1px solid #cbd5e1',
              }}
            >
              <option value={12}>12 / trang</option>
              <option value={24}>24 / trang</option>
              <option value={48}>48 / trang</option>
            </select>

            <button
              className="button button-secondary"
              disabled={page <= 1}
              onClick={() => setPage((p) => Math.max(1, p - 1))}
            >
              ← Trước
            </button>
            <span style={{ fontSize: '13px', fontWeight: 600 }}>
              Trang {page} / {totalPages}
            </span>
            <button
              className="button button-secondary"
              disabled={page >= totalPages}
              onClick={() => setPage((p) => Math.min(totalPages, p + 1))}
            >
              Sau →
            </button>
          </div>
        </div>
      )}

      {/* Modal Xác nhận Duyệt */}
      {approveTargets.length > 0 && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="approve-employer-title"
          >
            <h2 id="approve-employer-title">Xác nhận duyệt hồ sơ</h2>
            <p>
              Bạn có chắc chắn muốn cấp tích xác minh cho{' '}
              <strong>
                {approveTargets.length === 1
                  ? approveTargets[0].companyName ||
                    approveTargets[0].contactName ||
                    approveTargets[0].user.email
                  : `${approveTargets.length} nhà tuyển dụng đã chọn`}
              </strong>
              ?
            </p>
            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={saving}
                onClick={() => setApproveTargets([])}
              >
                Hủy
              </button>
              <button
                type="button"
                className="button button-success"
                disabled={saving}
                onClick={() => void handleConfirmApprove()}
              >
                {saving ? 'Đang duyệt...' : 'Xác nhận duyệt'}
              </button>
            </div>
          </section>
        </div>
      )}

      {/* Modal Từ chối / Thu hồi xác minh */}
      {rejectTarget && (
        <div className="modal-backdrop" role="presentation">
          <form
            className="reject-modal"
            onSubmit={handleReject}
            role="dialog"
            aria-modal="true"
            aria-labelledby="reject-title"
          >
            <h2 id="reject-title">
              {rejectTarget.verificationStatus === 'VERIFIED'
                ? 'Thu hồi xác minh đối tác'
                : 'Từ chối hồ sơ xác minh'}
            </h2>
            <p>Chọn nhanh hoặc nhập lý do để nhà tuyển dụng biết cần bổ sung thông tin gì.</p>

            <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap', marginBottom: '10px' }}>
              {REJECT_PRESETS.map((preset) => (
                <button
                  key={preset}
                  type="button"
                  onClick={() => setRejectReason(preset)}
                  style={{
                    fontSize: '12px',
                    padding: '4px 10px',
                    borderRadius: '999px',
                    border: '1px solid #cbd5e1',
                    background: rejectReason === preset ? '#fee2e2' : '#f8fafc',
                    color: rejectReason === preset ? '#b91c1c' : '#334155',
                    cursor: 'pointer',
                  }}
                >
                  {preset}
                </button>
              ))}
            </div>

            <textarea
              value={rejectReason}
              onChange={(event) => setRejectReason(event.target.value)}
              placeholder="Lý do từ chối..."
              required
              minLength={3}
              rows={4}
            />
            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={saving}
                onClick={() => setRejectTarget(null)}
              >
                Hủy
              </button>
              <button
                type="submit"
                className="button button-danger"
                disabled={saving || !rejectReason.trim()}
              >
                {saving ? 'Đang lưu...' : 'Xác nhận'}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Modal Chi tiết hồ sơ (có nút Duyệt / Từ chối trực tiếp) */}
      {(detailLoading || selectedDetail) && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            style={{ maxWidth: '620px', width: '92%' }}
            role="dialog"
            aria-modal="true"
            aria-labelledby="employer-detail-title"
          >
            {detailLoading ? (
              <p>Đang tải hồ sơ...</p>
            ) : (
              selectedDetail && (
                <>
                  <h2 id="employer-detail-title">
                    {selectedDetail.employerType === 'INDIVIDUAL'
                      ? 'Hồ sơ cá nhân'
                      : selectedDetail.employerType === 'COMPANY'
                        ? 'Hồ sơ doanh nghiệp'
                        : 'Hồ sơ chưa phân loại'}
                  </h2>
                  <dl className="employer-details">
                    <div>
                      <dt>Tên hiển thị</dt>
                      <dd>
                        {selectedDetail.contactName ||
                          selectedDetail.companyName ||
                          'Chưa cập nhật'}
                      </dd>
                    </div>
                    <div>
                      <dt>Email</dt>
                      <dd>{selectedDetail.user.email}</dd>
                    </div>
                    <div>
                      <dt>Điện thoại</dt>
                      <dd>{selectedDetail.phone || 'Chưa cập nhật'}</dd>
                    </div>
                    <div>
                      <dt>Địa chỉ</dt>
                      <dd>{selectedDetail.address || 'Chưa cập nhật'}</dd>
                    </div>
                    {selectedDetail.employerType === 'COMPANY' && (
                      <>
                        <div>
                          <dt>Tên công ty</dt>
                          <dd>{selectedDetail.companyName}</dd>
                        </div>
                        <div>
                          <dt>Mã số thuế</dt>
                          <dd>{selectedDetail.taxCode || 'Chưa cập nhật'}</dd>
                        </div>
                        <div>
                          <dt>Lĩnh vực</dt>
                          <dd>{selectedDetail.industry || 'Chưa cập nhật'}</dd>
                        </div>
                        <div>
                          <dt>Quy mô</dt>
                          <dd>{selectedDetail.companySize || 'Chưa cập nhật'}</dd>
                        </div>
                        <div>
                          <dt>Website</dt>
                          <dd>{selectedDetail.website || 'Chưa cập nhật'}</dd>
                        </div>
                        <div>
                          <dt>Người đại diện</dt>
                          <dd>{selectedDetail.contactName || 'Chưa cập nhật'}</dd>
                        </div>
                        {selectedDetail.businessLicense && (
                          <div>
                            <dt>Giấy phép kinh doanh</dt>
                            <dd>
                              <button
                                className="button button-secondary"
                                onClick={() => void openBusinessLicense(selectedDetail.id)}
                              >
                                Mở tài liệu bảo mật
                              </button>
                            </dd>
                          </div>
                        )}
                      </>
                    )}
                    {selectedDetail.employerType === 'INDIVIDUAL' && (
                      <>
                        <div>
                          <dt>Điện thoại xác minh</dt>
                          <dd>
                            {selectedDetail.phoneVerifiedAt ? 'Đã xác minh' : 'Chưa xác minh'}
                          </dd>
                        </div>
                        <div>
                          <dt>Danh tính eKYC</dt>
                          <dd>
                            {selectedDetail.identityVerifiedAt
                              ? 'Đã xác minh'
                              : 'Chưa xác minh'}
                          </dd>
                        </div>
                      </>
                    )}
                    <div>
                      <dt>Trạng thái hồ sơ</dt>
                      <dd>{verificationLabels[selectedDetail.verificationStatus]}</dd>
                    </div>
                  </dl>

                  {selectedDetail.rejectionReason && (
                    <p className="rejection-reason">
                      <strong>Lý do từ chối:</strong> {selectedDetail.rejectionReason}
                    </p>
                  )}

                  <div className="card-actions">
                    <button
                      className="button button-secondary"
                      onClick={() => setSelectedDetail(null)}
                    >
                      Đóng
                    </button>
                    {selectedDetail.verificationStatus === 'PENDING' && (
                      <>
                        <button
                          className="button button-success"
                          disabled={saving}
                          onClick={() => setApproveTargets([selectedDetail])}
                        >
                          Duyệt hồ sơ
                        </button>
                        <button
                          className="button button-danger"
                          disabled={saving}
                          onClick={() => openRejectModal(selectedDetail)}
                        >
                          Từ chối
                        </button>
                      </>
                    )}
                    {selectedDetail.verificationStatus === 'VERIFIED' && (
                      <button
                        className="button button-danger"
                        disabled={saving}
                        onClick={() => openRejectModal(selectedDetail)}
                      >
                        Thu hồi xác minh
                      </button>
                    )}
                  </div>
                </>
              )
            )}
          </section>
        </div>
      )}
    </section>
  );
};