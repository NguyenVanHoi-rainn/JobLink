import React, { useCallback, useEffect, useMemo, useState } from 'react';
import api from '../../services/api';

export type ReportStatus = 'OPEN' | 'REVIEWING' | 'RESOLVED' | 'REJECTED' | 'DISMISSED';
export type ReportTargetType = 'JOB' | 'WORKER' | 'EMPLOYER' | 'USER' | 'CONVERSATION';
export type ModerationAction =
  | 'NONE'
  | 'HIDE_JOB'
  | 'LOCK_7D'
  | 'LOCK_PERMANENT'
  | 'DEDUCT_SCORE'
  | 'RESTORE_SCORE';

export interface AdminReport {
  id: string;
  targetType: ReportTargetType;
  targetId: string;
  targetName?: string;
  reporterName?: string;
  reporterEmail?: string;
  reporterRole?: 'WORKER' | 'EMPLOYER' | 'ADMIN';
  reason: string;
  description?: string | null;
  evidenceUrl?: string | null;
  status: ReportStatus;
  resolutionNote?: string | null;
  createdAt: string;
  resolvedAt?: string | null;
}

const statusLabels: Record<string, string> = {
  OPEN: 'Mới gửi',
  REVIEWING: 'Đang xem xét',
  RESOLVED: 'Đã xử lý',
  REJECTED: 'Bác bỏ',
  DISMISSED: 'Bác bỏ',
};

const targetTypeLabels: Record<string, string> = {
  JOB: 'Tin tuyển dụng',
  WORKER: 'Ứng viên',
  EMPLOYER: 'Nhà tuyển dụng',
  USER: 'Người dùng',
  CONVERSATION: 'Cuộc trò chuyện',
};

const actionLabels: Record<ModerationAction, string> = {
  NONE: 'Chỉ ghi nhận kết quả xử lý',
  HIDE_JOB: 'Ẩn tin tuyển dụng vi phạm',
  LOCK_7D: 'Khóa tài khoản vi phạm 7 ngày',
  LOCK_PERMANENT: 'Khóa vĩnh viễn tài khoản vi phạm',
  DEDUCT_SCORE: 'Trừ 15 điểm uy tín (Bùng kèo / No-show)',
  RESTORE_SCORE: 'Hoàn trả 15 điểm uy tín (Khiếu nại hợp lệ)',
};

const RESOLUTION_PRESETS = [
  'Đã xác minh vi phạm, tiến hành ẩn tin và cảnh cáo nhà tuyển dụng.',
  'Xác nhận ứng viên vắng mặt không lý do, đã trừ điểm uy tín theo quy định.',
  'Đối soát tin nhắn xác nhận ứng viên có lý do chính đáng, đã hoàn lại điểm uy tín.',
  'Chưa đủ bằng chứng xác thực vi phạm, tạm đóng báo cáo.',
];

const isRejectedStatus = (status: string) =>
  status === 'REJECTED' || status === 'DISMISSED';

export const ReportListPage: React.FC = () => {
  const [reports, setReports] = useState<AdminReport[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  // Bộ lọc & phân trang
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState<string>('ALL');
  const [targetFilter, setTargetFilter] = useState<string>('ALL');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);

  // Modal phân xử
  const [selectedReport, setSelectedReport] = useState<AdminReport | null>(null);
  const [nextStatus, setNextStatus] = useState<ReportStatus>('RESOLVED');
  const [moderationAction, setModerationAction] = useState<ModerationAction>('NONE');
  const [resolutionNote, setResolutionNote] = useState('');
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  // Nhấn ESC để đóng modal
  useEffect(() => {
    if (!selectedReport) return;
    const handleKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape' && !saving) {
        setSelectedReport(null);
      }
    };
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, [selectedReport, saving]);

  const fetchReports = useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const response = await api.get<AdminReport[] | { items: AdminReport[] }>('/admin/reports');
      const data = response.data;
      const list = Array.isArray(data) ? data : data?.items ?? [];
      setReports(list);
    } catch {
      setError('Không thể tải danh sách báo cáo vi phạm. Hãy kiểm tra kết nối API /admin/reports.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void fetchReports();
  }, [fetchReports]);

  const counts = useMemo(() => {
    return {
      open: reports.filter((r) => r.status === 'OPEN').length,
      reviewing: reports.filter((r) => r.status === 'REVIEWING').length,
      resolved: reports.filter((r) => r.status === 'RESOLVED').length,
      dismissed: reports.filter((r) => isRejectedStatus(r.status)).length,
    };
  }, [reports]);

  const filteredReports = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    const list = reports.filter((r) => {
      const targetName = (r.targetName ?? '').toLocaleLowerCase();
      const reporterName = (r.reporterName ?? '').toLocaleLowerCase();
      const reporterEmail = (r.reporterEmail ?? '').toLocaleLowerCase();
      const reason = (r.reason ?? '').toLocaleLowerCase();

      const matchesSearch =
        !term ||
        targetName.includes(term) ||
        reporterName.includes(term) ||
        reporterEmail.includes(term) ||
        reason.includes(term);

      const matchesStatus =
        statusFilter === 'ALL' ||
        (statusFilter === 'REJECTED'
          ? isRejectedStatus(r.status)
          : r.status === statusFilter);

      return (
        matchesSearch &&
        matchesStatus &&
        (targetFilter === 'ALL' || r.targetType === targetFilter)
      );
    });

    const priority: Record<string, number> = {
      OPEN: 0,
      REVIEWING: 1,
      RESOLVED: 2,
      REJECTED: 3,
      DISMISSED: 3,
    };
    return [...list].sort((a, b) => {
      const pa = priority[a.status] ?? 9;
      const pb = priority[b.status] ?? 9;
      if (pa !== pb) return pa - pb;
      return new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime();
    });
  }, [reports, search, statusFilter, targetFilter]);

  useEffect(() => {
    setPage(1);
  }, [search, statusFilter, targetFilter, pageSize]);

  const totalPages = Math.max(1, Math.ceil(filteredReports.length / pageSize));
  const paginatedReports = useMemo(() => {
    const start = (page - 1) * pageSize;
    return filteredReports.slice(start, start + pageSize);
  }, [filteredReports, page, pageSize]);

  const openResolveModal = (report: AdminReport) => {
    setSelectedReport(report);
    setNextStatus(report.status === 'OPEN' ? 'REVIEWING' : 'RESOLVED');
    setModerationAction('NONE');
    setResolutionNote(report.resolutionNote ?? '');
  };

  const handleSubmitResolution = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedReport) return;

    if ((nextStatus === 'RESOLVED' || isRejectedStatus(nextStatus)) && !resolutionNote.trim()) {
      setToast({ type: 'error', text: 'Vui lòng nhập ghi chú kết quả phân xử.' });
      return;
    }

    try {
      setSaving(true);
      await api.patch(`/admin/reports/${selectedReport.id}`, {
        status: nextStatus,
        action: nextStatus === 'RESOLVED' ? moderationAction : 'NONE',
        resolutionNote: resolutionNote.trim() || undefined,
      });

      setToast({
        type: 'success',
        text: `Đã cập nhật báo cáo sang trạng thái "${statusLabels[nextStatus] ?? nextStatus}".`,
      });
      setSelectedReport(null);
      await fetchReports();
    } catch {
      setToast({ type: 'error', text: 'Không thể lưu kết quả xử lý báo cáo.' });
    } finally {
      setSaving(false);
    }
  };

  const handleExportCsv = () => {
    if (filteredReports.length === 0) return;
    const headers = ['STT', 'Loại đối tượng', 'Đối tượng bị báo cáo', 'Người gửi', 'Email', 'Lý do', 'Trạng thái', 'Kết quả xử lý', 'Ngày gửi'];
    const rows = filteredReports.map((r, idx) => [
      idx + 1,
      targetTypeLabels[r.targetType] ?? r.targetType,
      r.targetName ?? r.targetId,
      r.reporterName ?? '',
      r.reporterEmail ?? '',
      r.reason,
      statusLabels[r.status] ?? r.status,
      r.resolutionNote || '',
      new Date(r.createdAt).toLocaleString('vi-VN'),
    ]);

    const csvContent =
      '\uFEFF' +
      [headers, ...rows]
        .map((row) => row.map((cell) => `"${String(cell ?? '').replace(/"/g, '""')}"`).join(','))
        .join('\n');

    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `joblink_reports_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
    setToast({ type: 'success', text: `Đã xuất ${filteredReports.length} báo cáo ra file CSV.` });
  };

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">AN TOÀN & TRANH CHẤP</p>
          <h1>Báo cáo & Khiếu nại</h1>
          <p className="page-description">
            Tiếp nhận phản ánh lừa đảo, phân xử tranh chấp bùng kèo (No-show) và điều chỉnh điểm uy tín.
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            className="button button-secondary"
            onClick={handleExportCsv}
            disabled={loading || filteredReports.length === 0}
          >
            Xuất CSV ({filteredReports.length})
          </button>
          <button
            className="button button-secondary"
            onClick={() => void fetchReports()}
            disabled={loading}
          >
            {loading ? 'Đang tải...' : 'Làm mới'}
          </button>
        </div>
      </div>

      {/* Thanh tóm tắt trạng thái */}
      <div
        style={{
          display: 'flex',
          gap: '16px',
          flexWrap: 'wrap',
          padding: '12px 16px',
          marginBottom: '16px',
          background: '#fff',
          border: '1px solid #e2e8f0',
          borderRadius: '10px',
          fontSize: '13.5px',
        }}
      >
        <span>
          Mới gửi: <strong style={{ color: '#dc2626' }}>{counts.open}</strong>
        </span>
        <span>•</span>
        <span>
          Đang xem xét: <strong style={{ color: '#d97706' }}>{counts.reviewing}</strong>
        </span>
        <span>•</span>
        <span>
          Đã xử lý: <strong style={{ color: '#16a34a' }}>{counts.resolved}</strong>
        </span>
        <span>•</span>
        <span>
          Bác bỏ: <strong>{counts.dismissed}</strong>
        </span>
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
          aria-label="Tìm báo cáo"
          placeholder="Tìm đối tượng, người báo cáo hoặc lý do..."
          value={search}
          onChange={(e) => setSearch(e.target.value)}
        />
        <select
          aria-label="Lọc trạng thái báo cáo"
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
        >
          <option value="ALL">Tất cả trạng thái ({reports.length})</option>
          <option value="OPEN">Mới gửi ({counts.open})</option>
          <option value="REVIEWING">Đang xem xét ({counts.reviewing})</option>
          <option value="RESOLVED">Đã xử lý ({counts.resolved})</option>
          <option value="REJECTED">Bác bỏ ({counts.dismissed})</option>
        </select>
        <select
          aria-label="Lọc đối tượng bị báo cáo"
          value={targetFilter}
          onChange={(e) => setTargetFilter(e.target.value)}
        >
          <option value="ALL">Tất cả đối tượng</option>
          <option value="JOB">Tin tuyển dụng</option>
          <option value="WORKER">Ứng viên</option>
          <option value="EMPLOYER">Nhà tuyển dụng</option>
          <option value="CONVERSATION">Cuộc trò chuyện</option>
        </select>
        <span className="result-count">
          {loading ? 'Đang tải...' : `${filteredReports.length} báo cáo`}
        </span>
      </div>

      {error && (
        <div className="state-message state-error" role="alert">
          {error}
        </div>
      )}

      {loading && reports.length === 0 ? (
        <div className="state-message">Đang tải danh sách báo cáo...</div>
      ) : paginatedReports.length === 0 ? (
        <div className="state-message">Chưa có báo cáo vi phạm nào phù hợp.</div>
      ) : (
        <div className="table-card">
          <div className="table-scroll">
            <table className="admin-table">
              <thead>
                <tr>
                  <th>Đối tượng bị báo cáo</th>
                  <th>Người gửi phản ánh</th>
                  <th>Nội dung vi phạm</th>
                  <th>Trạng thái</th>
                  <th>Ngày gửi</th>
                  <th>Hành động</th>
                </tr>
              </thead>
              <tbody>
                {paginatedReports.map((report) => {
                  const badgeClass =
                    report.status === 'OPEN'
                      ? 'status-danger'
                      : report.status === 'REVIEWING'
                        ? 'status-pending'
                        : report.status === 'RESOLVED'
                          ? 'status-success'
                          : 'status-closed';

                  return (
                    <tr key={report.id}>
                      <td>
                        <div className="cell-primary">
                          {report.targetName || `Đối tượng #${report.targetId.slice(0, 8)}`}
                        </div>
                        <div className="cell-secondary">
                          {targetTypeLabels[report.targetType] ?? report.targetType}
                        </div>
                      </td>
                      <td>
                        <div className="cell-primary">{report.reporterName || 'Ẩn danh'}</div>
                        <div className="cell-secondary">{report.reporterEmail || '—'}</div>
                      </td>
                      <td style={{ maxWidth: '320px' }}>
                        <div className="cell-primary">{report.reason}</div>
                        {report.description && (
                          <div className="cell-secondary">{report.description}</div>
                        )}
                      </td>
                      <td>
                        <span className={`status-badge ${badgeClass}`}>
                          {statusLabels[report.status] ?? report.status}
                        </span>
                      </td>
                      <td>{new Date(report.createdAt).toLocaleDateString('vi-VN')}</td>
                      <td className="action-cell">
                        <button
                          className="button button-secondary"
                          onClick={() => openResolveModal(report)}
                        >
                          {report.status === 'OPEN' || report.status === 'REVIEWING'
                            ? 'Xem & Phân xử'
                            : 'Xem kết quả'}
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {filteredReports.length > pageSize && (
            <div
              style={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                padding: '12px 16px',
                borderTop: '1px solid #e2e8f0',
                gap: '12px',
                flexWrap: 'wrap',
              }}
            >
              <div style={{ fontSize: '13px', color: '#64748b' }}>
                Hiển thị {(page - 1) * pageSize + 1}–
                {Math.min(page * pageSize, filteredReports.length)} trên tổng{' '}
                <strong>{filteredReports.length}</strong> báo cáo
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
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
        </div>
      )}

      {/* Modal Chi tiết & Phân xử báo cáo */}
      {selectedReport && (
        <div
          className="modal-backdrop"
          role="presentation"
          onClick={(e) => {
            if (e.target === e.currentTarget && !saving) {
              setSelectedReport(null);
            }
          }}
        >
          <form
            className="reject-modal"
            style={{
              maxWidth: '620px',
              width: '92%',
              maxHeight: '90vh',
              overflowY: 'auto',
            }}
            onSubmit={handleSubmitResolution}
            role="dialog"
            aria-modal="true"
            aria-labelledby="report-modal-title"
          >
            <div
              style={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'center',
                gap: '12px',
                paddingBottom: '10px',
                marginBottom: '12px',
                borderBottom: '1px solid #e2e8f0',
              }}
            >
              <h2 id="report-modal-title" style={{ margin: 0 }}>
                Phân xử báo cáo vi phạm
              </h2>
              <button
                type="button"
                className="button button-secondary"
                style={{ padding: '4px 10px', lineHeight: 1.2 }}
                disabled={saving}
                onClick={() => setSelectedReport(null)}
                aria-label="Đóng cửa sổ"
              >
                ✕
              </button>
            </div>

            <dl className="employer-details">
              <div>
                <dt>Đối tượng bị báo cáo</dt>
                <dd>
                  {selectedReport.targetName || selectedReport.targetId} (
                  {targetTypeLabels[selectedReport.targetType] ?? selectedReport.targetType})
                </dd>
              </div>
              <div>
                <dt>Người gửi phản ánh</dt>
                <dd>
                  {selectedReport.reporterName || 'Người dùng'} (
                  {selectedReport.reporterEmail || '—'})
                </dd>
              </div>
              <div>
                <dt>Lý do báo cáo</dt>
                <dd>{selectedReport.reason}</dd>
              </div>
              <div>
                <dt>Thời gian gửi</dt>
                <dd>{new Date(selectedReport.createdAt).toLocaleString('vi-VN')}</dd>
              </div>
            </dl>

            {selectedReport.description && (
              <div style={{ margin: '10px 0' }}>
                <strong style={{ fontSize: '13px' }}>Nội dung chi tiết:</strong>
                <p style={{ marginTop: '4px', fontSize: '13.5px', color: '#334155' }}>
                  {selectedReport.description}
                </p>
              </div>
            )}

            <div style={{ marginTop: '12px', marginBottom: '12px' }}>
              <label style={{ display: 'block', fontWeight: 600, marginBottom: '6px', fontSize: '13px' }}>
                Cập nhật trạng thái xử lý
              </label>
              <select
                value={nextStatus}
                onChange={(e) => setNextStatus(e.target.value as ReportStatus)}
                style={{ width: '100%', padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
              >
                <option value="REVIEWING">Đang xem xét / Đối soát</option>
                <option value="RESOLVED">Đã xử lý (Xác nhận vi phạm / Khiếu nại)</option>
                <option value="REJECTED">Bác bỏ báo cáo (Không đủ căn cứ)</option>
              </select>
            </div>

            {nextStatus === 'RESOLVED' && (
              <div style={{ marginBottom: '12px' }}>
                <label style={{ display: 'block', fontWeight: 600, marginBottom: '6px', fontSize: '13px' }}>
                  Biện pháp chế tài / Điều chỉnh tự động
                </label>
                <select
                  value={moderationAction}
                  onChange={(e) => setModerationAction(e.target.value as ModerationAction)}
                  style={{ width: '100%', padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                >
                  {Object.entries(actionLabels).map(([key, label]) => (
                    <option key={key} value={key}>
                      {label}
                    </option>
                  ))}
                </select>
              </div>
            )}

            <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap', marginBottom: '8px' }}>
              {RESOLUTION_PRESETS.map((preset) => (
                <button
                  key={preset}
                  type="button"
                  onClick={() => setResolutionNote(preset)}
                  style={{
                    fontSize: '12px',
                    padding: '4px 10px',
                    borderRadius: '999px',
                    border: '1px solid #cbd5e1',
                    background: resolutionNote === preset ? '#dbeafe' : '#f8fafc',
                    color: resolutionNote === preset ? '#1d4ed8' : '#334155',
                    cursor: 'pointer',
                  }}
                >
                  {preset}
                </button>
              ))}
            </div>

            <textarea
              value={resolutionNote}
              onChange={(e) => setResolutionNote(e.target.value)}
              placeholder="Nhập ghi chú kết quả phân xử để lưu nhật ký..."
              rows={2}
            />

            <div
              className="card-actions"
              style={{
                marginTop: '14px',
                paddingTop: '12px',
                borderTop: '1px solid #e2e8f0',
              }}
            >
              <button
                type="button"
                className="button button-secondary"
                disabled={saving}
                onClick={() => setSelectedReport(null)}
              >
                Đóng
              </button>
              <button
                type="submit"
                className="button button-success"
                disabled={saving}
              >
                {saving ? 'Đang lưu...' : 'Lưu kết quả xử lý'}
              </button>
            </div>
          </form>
        </div>
      )}
    </section>
  );
};