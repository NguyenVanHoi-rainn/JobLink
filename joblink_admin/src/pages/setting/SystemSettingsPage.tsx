import React, { useCallback, useEffect, useMemo, useState } from 'react';

export interface SystemConfig {
  maxDailyApplicationsPerWorker: number;
  maxApplicationsPerJob: number;
  jobAutoExpireDays: number;
  urgentJobHoursThreshold: number;
  initialReliabilityScore: number;
  noShowPenaltyPoints: number;
  lateCancelPenaltyPoints: number;
  autoLockScoreThreshold: number;
  autoLockDurationDays: number;
  duplicateSimilarityThreshold: number;
  defaultGeoPushRadiusKm: number;
  requireReapprovalOnSensitiveEdit: boolean;
}

export interface AuditLogItem {
  id: string;
  adminEmail: string;
  action: string;
  targetType: string;
  targetName: string;
  detail?: string | null;
  createdAt: string;
}

const DEFAULT_CONFIG: SystemConfig = {
  maxDailyApplicationsPerWorker: 5,
  maxApplicationsPerJob: 200,
  jobAutoExpireDays: 14,
  urgentJobHoursThreshold: 24,
  initialReliabilityScore: 100,
  noShowPenaltyPoints: 15,
  lateCancelPenaltyPoints: 5,
  autoLockScoreThreshold: 40,
  autoLockDurationDays: 7,
  duplicateSimilarityThreshold: 80,
  defaultGeoPushRadiusKm: 5,
  requireReapprovalOnSensitiveEdit: true,
};

const API_BASE = import.meta.env.VITE_API_URL ?? 'http://localhost:3000';

async function requestAdmin<T>(path: string, init?: RequestInit): Promise<T> {
  const token = localStorage.getItem('admin_token');
  const res = await fetch(`${API_BASE}${path}`, {
    ...init,
    headers: {
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(init?.headers ?? {}),
    },
  });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  return res.json() as Promise<T>;
}

export const SystemSettingsPage: React.FC = () => {
  const [activeTab, setActiveTab] = useState<'CONFIG' | 'AUDIT_LOG'>('CONFIG');
  const [config, setConfig] = useState<SystemConfig>(DEFAULT_CONFIG);
  const [loadingConfig, setLoadingConfig] = useState(true);
  const [savingConfig, setSavingConfig] = useState(false);

  // Nhật ký hoạt động
  const [logs, setLogs] = useState<AuditLogItem[]>([]);
  const [loadingLogs, setLoadingLogs] = useState(false);
  const [logKeyword, setLogKeyword] = useState('');
  const [logPage, setLogPage] = useState(1);
  const logPageSize = 15;

  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const loadConfig = useCallback(async () => {
    try {
      setLoadingConfig(true);
      const data = await requestAdmin<Partial<SystemConfig>>('/admin/settings');
      setConfig({ ...DEFAULT_CONFIG, ...data });
    } catch {
      // Giữ cấu hình mặc định nếu backend chưa khởi tạo bảng settings
      setConfig(DEFAULT_CONFIG);
    } finally {
      setLoadingConfig(false);
    }
  }, []);

  const loadAuditLogs = useCallback(async () => {
    try {
      setLoadingLogs(true);
      const data = await requestAdmin<AuditLogItem[] | { items: AuditLogItem[] }>('/admin/audit-logs');
      setLogs(Array.isArray(data) ? data : data.items ?? []);
    } catch {
      setLogs([]);
    } finally {
      setLoadingLogs(false);
    }
  }, []);

  useEffect(() => {
    void loadConfig();
    void loadAuditLogs();
  }, [loadConfig, loadAuditLogs]);

  const handleNumberChange = (key: keyof SystemConfig, value: string) => {
    const parsed = Number(value);
    setConfig((prev) => ({
      ...prev,
      [key]: Number.isFinite(parsed) ? parsed : 0,
    }));
  };

  const handleSaveConfig = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      setSavingConfig(true);
      await requestAdmin('/admin/settings', {
        method: 'PUT',
        body: JSON.stringify(config),
      });
      setToast({
        type: 'success',
        text: 'Đã lưu cấu hình vận hành hệ thống.',
      });
      void loadAuditLogs();
    } catch {
      setToast({
        type: 'error',
        text: 'Không thể lưu cấu hình lên máy chủ. Hãy kiểm tra API /admin/settings.',
      });
    } finally {
      setSavingConfig(false);
    }
  };

  const filteredLogs = useMemo(() => {
    const q = logKeyword.trim().toLocaleLowerCase();
    if (!q) return logs;
    return logs.filter(
      (item) =>
        item.adminEmail.toLocaleLowerCase().includes(q) ||
        item.action.toLocaleLowerCase().includes(q) ||
        item.targetName.toLocaleLowerCase().includes(q) ||
        (item.detail ?? '').toLocaleLowerCase().includes(q),
    );
  }, [logs, logKeyword]);

  useEffect(() => {
    setLogPage(1);
  }, [logKeyword]);

  const totalLogPages = Math.max(1, Math.ceil(filteredLogs.length / logPageSize));
  const paginatedLogs = useMemo(() => {
    const start = (logPage - 1) * logPageSize;
    return filteredLogs.slice(start, start + logPageSize);
  }, [filteredLogs, logPage]);

  const handleExportLogsCsv = () => {
    if (filteredLogs.length === 0) return;
    const headers = ['STT', 'Thời gian', 'Admin thực hiện', 'Hành động', 'Loại đối tượng', 'Đối tượng', 'Chi tiết'];
    const rows = filteredLogs.map((l, idx) => [
      idx + 1,
      new Date(l.createdAt).toLocaleString('vi-VN'),
      l.adminEmail,
      l.action,
      l.targetType,
      l.targetName,
      l.detail || '',
    ]);

    const csvContent =
      '\uFEFF' +
      [headers, ...rows]
        .map((r) => r.map((cell) => `"${String(cell ?? '').replace(/"/g, '""')}"`).join(','))
        .join('\n');

    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `joblink_audit_logs_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
  };

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">QUẢN TRỊ HỆ THỐNG</p>
          <h1>Cấu hình & Nhật ký</h1>
          <p className="page-description">
            Thiết lập ngưỡng điều tiết chống spam, quy tắc điểm uy tín và theo dõi lịch sử thao tác Admin.
          </p>
        </div>

        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            type="button"
            className="button"
            style={{
              backgroundColor: activeTab === 'CONFIG' ? '#2563eb' : '#e2e8f0',
              color: activeTab === 'CONFIG' ? '#fff' : '#1e293b',
            }}
            onClick={() => setActiveTab('CONFIG')}
          >
            Tham số vận hành
          </button>
          <button
            type="button"
            className="button"
            style={{
              backgroundColor: activeTab === 'AUDIT_LOG' ? '#2563eb' : '#e2e8f0',
              color: activeTab === 'AUDIT_LOG' ? '#fff' : '#1e293b',
            }}
            onClick={() => setActiveTab('AUDIT_LOG')}
          >
            Nhật ký hoạt động ({logs.length})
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

      {activeTab === 'CONFIG' ? (
        loadingConfig ? (
          <div className="state-message">Đang tải cấu hình hệ thống...</div>
        ) : (
          <form onSubmit={handleSaveConfig}>
            <div className="dashboard-lower" style={{ marginBottom: '18px' }}>
              {/* Nhóm 1: Điều tiết lưu lượng & Chống spam */}
              <section className="dashboard-panel">
                <h2>1. Chống Spam & Điều tiết lưu lượng</h2>

                <div style={{ display: 'grid', gap: '12px', marginTop: '12px' }}>
                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Giới hạn đơn ứng tuyển / ứng viên / ngày</strong>
                    <input
                      type="number"
                      min={1}
                      max={50}
                      value={config.maxDailyApplicationsPerWorker}
                      onChange={(e) =>
                        handleNumberChange('maxDailyApplicationsPerWorker', e.target.value)
                      }
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                    <small style={{ color: '#64748b' }}>
                      Ngăn ứng viên rải đơn hàng loạt gây rác danh sách nhà tuyển dụng.
                    </small>
                  </label>

                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Sức chứa hồ sơ tối đa mỗi tin (Application Cap)</strong>
                    <input
                      type="number"
                      min={10}
                      max={2000}
                      value={config.maxApplicationsPerJob}
                      onChange={(e) => handleNumberChange('maxApplicationsPerJob', e.target.value)}
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                    <small style={{ color: '#64748b' }}>
                      Tự động đóng nhận hồ sơ khi tin đạt đủ ngưỡng để tránh quá tải.
                    </small>
                  </label>

                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Thời hạn hiển thị mặc định của tin (ngày)</strong>
                    <input
                      type="number"
                      min={1}
                      max={90}
                      value={config.jobAutoExpireDays}
                      onChange={(e) => handleNumberChange('jobAutoExpireDays', e.target.value)}
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                  </label>

                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Ngưỡng cảnh báo tin cần gấp trước giờ làm (giờ)</strong>
                    <input
                      type="number"
                      min={1}
                      max={72}
                      value={config.urgentJobHoursThreshold}
                      onChange={(e) =>
                        handleNumberChange('urgentJobHoursThreshold', e.target.value)
                      }
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                  </label>
                </div>
              </section>

              {/* Nhóm 2: Quy tắc điểm uy tín & Kiểm duyệt */}
              <section className="dashboard-panel">
                <h2>2. Điểm uy tín & Quy tắc kiểm duyệt</h2>

                <div style={{ display: 'grid', gap: '12px', marginTop: '12px' }}>
                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Điểm trừ khi vắng mặt không phép (No-show)</strong>
                    <input
                      type="number"
                      min={1}
                      max={100}
                      value={config.noShowPenaltyPoints}
                      onChange={(e) => handleNumberChange('noShowPenaltyPoints', e.target.value)}
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                  </label>

                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Điểm trừ khi hủy lịch hẹn sát giờ</strong>
                    <input
                      type="number"
                      min={1}
                      max={50}
                      value={config.lateCancelPenaltyPoints}
                      onChange={(e) =>
                        handleNumberChange('lateCancelPenaltyPoints', e.target.value)
                      }
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                  </label>

                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Ngưỡng điểm tự động tạm khóa tài khoản (trên 100)</strong>
                    <input
                      type="number"
                      min={0}
                      max={90}
                      value={config.autoLockScoreThreshold}
                      onChange={(e) =>
                        handleNumberChange('autoLockScoreThreshold', e.target.value)
                      }
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                  </label>

                  <label style={{ display: 'grid', gap: '4px', fontSize: '13.5px' }}>
                    <strong>Bán kính gửi thông báo đẩy tin gấp mặc định (km)</strong>
                    <input
                      type="number"
                      min={1}
                      max={30}
                      value={config.defaultGeoPushRadiusKm}
                      onChange={(e) =>
                        handleNumberChange('defaultGeoPushRadiusKm', e.target.value)
                      }
                      style={{ padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
                    />
                  </label>

                  <label
                    style={{
                      display: 'flex',
                      alignItems: 'center',
                      gap: '8px',
                      fontSize: '13.5px',
                      marginTop: '4px',
                    }}
                  >
                    <input
                      type="checkbox"
                      checked={config.requireReapprovalOnSensitiveEdit}
                      onChange={(e) =>
                        setConfig((prev) => ({
                          ...prev,
                          requireReapprovalOnSensitiveEdit: e.target.checked,
                        }))
                      }
                    />
                    <span>Tự động tạm ẩn tin để duyệt lại khi NTD sửa lương hoặc địa điểm</span>
                  </label>
                </div>
              </section>
            </div>

            <div style={{ display: 'flex', gap: '10px', justifyContent: 'flex-end' }}>
              <button
                type="button"
                className="button button-secondary"
                disabled={savingConfig}
                onClick={() => setConfig(DEFAULT_CONFIG)}
              >
                Khôi phục mặc định
              </button>
              <button
                type="submit"
                className="button button-success"
                disabled={savingConfig}
              >
                {savingConfig ? 'Đang lưu cấu hình...' : 'Lưu cấu hình hệ thống'}
              </button>
            </div>
          </form>
        )
      ) : (
        <>
          <div className="filter-bar">
            <input
              aria-label="Tìm nhật ký"
              placeholder="Tìm theo email Admin, hành động hoặc đối tượng..."
              value={logKeyword}
              onChange={(e) => setLogKeyword(e.target.value)}
            />
            <button
              className="button button-secondary"
              onClick={handleExportLogsCsv}
              disabled={filteredLogs.length === 0}
            >
              Xuất CSV ({filteredLogs.length})
            </button>
            <button
              className="button button-secondary"
              onClick={() => void loadAuditLogs()}
              disabled={loadingLogs}
            >
              {loadingLogs ? 'Đang tải...' : 'Làm mới'}
            </button>
          </div>

          {loadingLogs ? (
            <div className="state-message">Đang tải nhật ký hoạt động...</div>
          ) : paginatedLogs.length === 0 ? (
            <div className="state-message">Chưa có bản ghi nhật ký hoạt động nào.</div>
          ) : (
            <div className="table-card">
              <div className="table-scroll">
                <table className="admin-table">
                  <thead>
                    <tr>
                      <th>Thời gian</th>
                      <th>Quản trị viên</th>
                      <th>Hành động</th>
                      <th>Đối tượng tác động</th>
                      <th>Chi tiết</th>
                    </tr>
                  </thead>
                  <tbody>
                    {paginatedLogs.map((log) => (
                      <tr key={log.id}>
                        <td>{new Date(log.createdAt).toLocaleString('vi-VN')}</td>
                        <td className="cell-primary">{log.adminEmail}</td>
                        <td>
                          <span className="status-badge status-published">{log.action}</span>
                        </td>
                        <td>
                          <div className="cell-primary">{log.targetName}</div>
                          <div className="cell-secondary">{log.targetType}</div>
                        </td>
                        <td>{log.detail || '—'}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>

              {filteredLogs.length > logPageSize && (
                <div
                  style={{
                    display: 'flex',
                    justifyContent: 'space-between',
                    alignItems: 'center',
                    padding: '12px 16px',
                    borderTop: '1px solid #e2e8f0',
                  }}
                >
                  <span style={{ fontSize: '13px', color: '#64748b' }}>
                    Trang {logPage} / {totalLogPages} ({filteredLogs.length} bản ghi)
                  </span>
                  <div style={{ display: 'flex', gap: '8px' }}>
                    <button
                      className="button button-secondary"
                      disabled={logPage <= 1}
                      onClick={() => setLogPage((p) => Math.max(1, p - 1))}
                    >
                      ← Trước
                    </button>
                    <button
                      className="button button-secondary"
                      disabled={logPage >= totalLogPages}
                      onClick={() => setLogPage((p) => Math.min(totalLogPages, p + 1))}
                    >
                      Sau →
                    </button>
                  </div>
                </div>
              )}
            </div>
          )}
        </>
      )}
    </section>
  );
};