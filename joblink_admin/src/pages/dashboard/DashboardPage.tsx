import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { dashboardService } from '../../services/dashboardService';
import { DashboardOverview } from '../../types/dashboard';

type ExtendedDashboardOverview = DashboardOverview & {
  employers: DashboardOverview['employers'] & {
    total?: number;
    verified?: number;
  };
  applications: DashboardOverview['applications'] & {
    today?: number;
    accepted?: number;
  };
};

export const DashboardPage: React.FC = () => {
  const [stats, setStats] = useState<ExtendedDashboardOverview | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [lastUpdated, setLastUpdated] = useState<Date | null>(null);

  const fetchOverview = useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const data = await dashboardService.getOverview();
      setStats(data as ExtendedDashboardOverview);
      setLastUpdated(new Date());
    } catch {
      setError('Không thể tải dữ liệu thống kê. Hãy thử tải lại.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void fetchOverview();
  }, [fetchOverview]);

  const metrics = useMemo(() => {
    if (!stats) return null;

    const totalUsers = Math.max(stats.users.total, 0);
    const activeUserRate =
      totalUsers > 0 ? Math.round((stats.users.active / totalUsers) * 100) : 0;

    const totalJobs = Math.max(stats.jobs.total, 0);
    const publishedPct =
      totalJobs > 0 ? Math.round((stats.jobs.published / totalJobs) * 100) : 0;
    const draftPct =
      totalJobs > 0 ? Math.round((stats.jobs.draft / totalJobs) * 100) : 0;
    const closedPct =
      totalJobs > 0 ? Math.round((stats.jobs.closed / totalJobs) * 100) : 0;
    const hiddenPct =
      totalJobs > 0 ? Math.max(0, 100 - publishedPct - draftPct - closedPct) : 0;

    const avgAppsPerJob =
      stats.jobs.published > 0
        ? (stats.applications.total / stats.jobs.published).toFixed(1)
        : '0.0';

    const appointmentRate =
      stats.applications.total > 0
        ? Math.round((stats.appointments.total / stats.applications.total) * 100)
        : 0;

    const openReports = stats.reports.open + stats.reports.reviewing;

    return {
      activeUserRate,
      publishedPct,
      draftPct,
      closedPct,
      hiddenPct,
      avgAppsPerJob,
      appointmentRate,
      openReports,
    };
  }, [stats]);

  const cards = stats && metrics
    ? [
        {
          label: 'Người dùng hệ thống',
          value: stats.users.total,
          note: `${stats.users.active} hoạt động (${metrics.activeUserRate}%) · ${stats.users.locked} bị khóa`,
          color: '#315bd6',
          to: '/users',
        },
        {
          label: 'Hồ sơ chờ xác minh',
          value: stats.employers.pendingVerifications,
          note: 'Nhà tuyển dụng cần duyệt KYC',
          color: '#d88716',
          to: '/employers',
        },
        {
          label: 'Tin tuyển dụng',
          value: stats.jobs.total,
          note: `${stats.jobs.published} đang hiển thị (${metrics.publishedPct}%)`,
          color: '#14804a',
          to: '/jobs',
        },
        {
          label: 'Đơn ứng tuyển',
          value: stats.applications.total,
          note: `Trung bình ${metrics.avgAppsPerJob} đơn / tin đang mở`,
          color: '#7c52c5',
          to: '/jobs',
        },
        {
          label: 'Báo cáo cần xử lý',
          value: metrics.openReports,
          note: `${stats.reports.open} mới · ${stats.reports.reviewing} đang xem xét`,
          color: '#c13d4b',
          to: '/reports',
        },
      ]
    : [];

  const handleExportReport = () => {
    if (!stats || !metrics) return;
    const rows = [
      ['Chỉ số hệ thống JobLink', 'Giá trị', 'Ghi chú'],
      ['Thời điểm xuất báo cáo', new Date().toLocaleString('vi-VN'), ''],
      ['Tổng số người dùng', stats.users.total, `${stats.users.active} hoạt động / ${stats.users.locked} bị khóa`],
      ['Hồ sơ NTD chờ xác minh', stats.employers.pendingVerifications, 'Cần kiểm duyệt KYC'],
      ['Tổng tin tuyển dụng', stats.jobs.total, `${stats.jobs.published} hiển thị, ${stats.jobs.draft} nháp, ${stats.jobs.closed} đóng, ${stats.jobs.hidden} ẩn`],
      ['Tổng đơn ứng tuyển', stats.applications.total, `TB ${metrics.avgAppsPerJob} đơn / tin mở`],
      ['Tổng lịch hẹn nhận việc', stats.appointments.total, `Tỷ lệ ${metrics.appointmentRate}% trên tổng đơn`],
      ['Báo cáo vi phạm cần xử lý', metrics.openReports, `Tổng ${stats.reports.total} báo cáo`],
    ];

    const csvContent =
      '\uFEFF' +
      rows
        .map((r) => r.map((cell) => `"${String(cell).replace(/"/g, '""')}"`).join(','))
        .join('\n');

    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `joblink_dashboard_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
  };

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">TỔNG QUAN</p>
          <h1>Dashboard</h1>
          <p className="page-description">
            Giám sát sức khỏe hệ thống, hiệu quả kết nối việc làm và các tác vụ cần xử lý ngay.
            {lastUpdated && (
              <span style={{ marginLeft: '8px', color: '#64748b', fontSize: '12.5px' }}>
                (Cập nhật lúc {lastUpdated.toLocaleTimeString('vi-VN')})
              </span>
            )}
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            className="button button-secondary"
            onClick={handleExportReport}
            disabled={loading || !stats}
          >
            Xuất báo cáo CSV
          </button>
          <button
            className="button button-secondary"
            onClick={() => void fetchOverview()}
            disabled={loading}
          >
            {loading ? 'Đang cập nhật...' : 'Làm mới số liệu'}
          </button>
        </div>
      </div>

      {error && (
        <div className="state-message state-error" role="alert">
          {error}
        </div>
      )}
      {loading && !stats && (
        <div className="state-message">Đang tải số liệu thống kê...</div>
      )}

      {stats && metrics && (
        <>
          {/* Cảnh báo vận hành nóng */}
          {(stats.employers.pendingVerifications > 0 ||
            metrics.openReports > 0 ||
            stats.jobs.hidden > 0) && (
            <div
              style={{
                display: 'flex',
                gap: '10px',
                flexWrap: 'wrap',
                padding: '12px 16px',
                marginBottom: '18px',
                background: '#fffbeb',
                border: '1px solid #fde68a',
                borderRadius: '12px',
                alignItems: 'center',
              }}
            >
              <strong style={{ color: '#92400e', fontSize: '13.5px' }}>
                ⚡ Cần xử lý ngay:
              </strong>
              {stats.employers.pendingVerifications > 0 && (
                <Link
                  to="/employers"
                  style={{
                    padding: '4px 10px',
                    borderRadius: '999px',
                    background: '#fef3c7',
                    color: '#b45309',
                    fontSize: '12.5px',
                    fontWeight: 700,
                    textDecoration: 'none',
                  }}
                >
                  {stats.employers.pendingVerifications} hồ sơ NTD chờ xác minh →
                </Link>
              )}
                {metrics.openReports > 0 && (
                <Link
                  to="/reports"
                  style={{
                    padding: '4px 10px',
                    borderRadius: '999px',
                    background: '#fee2e2',
                    color: '#b91c1c',
                    fontSize: '12.5px',
                    fontWeight: 700,
                    textDecoration: 'none',
                  }}
                >
                  {metrics.openReports} báo cáo vi phạm chưa đóng →
                </Link>
              )}
              {stats.jobs.hidden > 0 && (
                <Link
                  to="/jobs"
                  style={{
                    padding: '4px 10px',
                    borderRadius: '999px',
                    background: '#e0e7ff',
                    color: '#3730a3',
                    fontSize: '12.5px',
                    fontWeight: 700,
                    textDecoration: 'none',
                  }}
                >
                  {stats.jobs.hidden} tin đang bị ẩn →
                </Link>
              )}
            </div>
          )}

          {/* KPI Cards */}
          <div className="stats-grid">
            {cards.map((card) => (
              <Link
                to={card.to}
                key={card.label}
                style={{ textDecoration: 'none', color: 'inherit' }}
              >
                <article
                  className="stat-card"
                  style={{ '--accent': card.color } as React.CSSProperties}
                >
                  <div className="stat-label">{card.label}</div>
                  <div className="stat-value">
                    {card.value.toLocaleString('vi-VN')}
                  </div>
                  <div className="stat-note">{card.note}</div>
                </article>
              </Link>
            ))}
          </div>

          <div className="dashboard-lower">
            {/* Phân bổ trạng thái tin & hiệu quả kết nối */}
            <section className="dashboard-panel">
              <h2>Phân bổ trạng thái tin tuyển dụng</h2>

              {/* Thanh biểu đồ tỷ trọng ngang */}
              <div
                style={{
                  display: 'flex',
                  height: '12px',
                  borderRadius: '999px',
                  overflow: 'hidden',
                  background: '#e2e8f0',
                  margin: '12px 0 16px',
                }}
                title="Tỷ trọng trạng thái tin tuyển dụng"
              >
                {metrics.publishedPct > 0 && (
                  <div
                    style={{ width: `${metrics.publishedPct}%`, background: '#16a34a' }}
                    title={`Đang hiển thị: ${stats.jobs.published} (${metrics.publishedPct}%)`}
                  />
                )}
                {metrics.draftPct > 0 && (
                  <div
                    style={{ width: `${metrics.draftPct}%`, background: '#94a3b8' }}
                    title={`Bản nháp: ${stats.jobs.draft} (${metrics.draftPct}%)`}
                  />
                )}
                {metrics.closedPct > 0 && (
                  <div
                    style={{ width: `${metrics.closedPct}%`, background: '#3b82f6' }}
                    title={`Đã đóng: ${stats.jobs.closed} (${metrics.closedPct}%)`}
                  />
                )}
                {metrics.hiddenPct > 0 && (
                  <div
                    style={{ width: `${metrics.hiddenPct}%`, background: '#ef4444' }}
                    title={`Đang ẩn: ${stats.jobs.hidden} (${metrics.hiddenPct}%)`}
                  />
                )}
              </div>

              <div className="breakdown-row">
                <span>🟢 Tin đang hiển thị</span>
                <strong>
                  {stats.jobs.published} ({metrics.publishedPct}%)
                </strong>
              </div>
              <div className="breakdown-row">
                <span>⚪ Tin bản nháp</span>
                <strong>
                  {stats.jobs.draft} ({metrics.draftPct}%)
                </strong>
              </div>
              <div className="breakdown-row">
                <span>🔵 Tin đã đóng</span>
                <strong>
                  {stats.jobs.closed} ({metrics.closedPct}%)
                </strong>
              </div>
              <div className="breakdown-row">
                <span>🔴 Tin đang ẩn</span>
                <strong>
                  {stats.jobs.hidden} ({metrics.hiddenPct}%)
                </strong>
              </div>
              <div className="breakdown-row">
                <span>📅 Lịch hẹn nhận việc đã tạo</span>
                <strong>
                  {stats.appointments.total} ({metrics.appointmentRate}% tổng đơn)
                </strong>
              </div>
            </section>

            {/* Truy cập nhanh đầy đủ phân hệ */}
            <section className="dashboard-panel">
              <h2>Truy cập nhanh phân hệ</h2>
<div className="quick-links">
                <Link className="quick-link" to="/employers">
                  <span>🏢 Xác minh nhà tuyển dụng (KYC)</span>
                  <strong>{stats.employers.pendingVerifications}</strong>
                </Link>
                <Link className="quick-link" to="/jobs">
                  <span>📝 Kiểm duyệt tin tuyển dụng</span>
                  <strong>{stats.jobs.published}</strong>
                </Link>
                <Link className="quick-link" to="/users">
                  <span>👥 Quản lý tài khoản & Uy tín</span>
                  <strong>{stats.users.total}</strong>
                </Link>
                <Link className="quick-link" to="/reports">
                  <span>🚩 Báo cáo & Khiếu nại</span>
                  <strong>{metrics.openReports}</strong>
                </Link>
                <Link className="quick-link" to="/reviews">
                  <span>⭐ Kiểm duyệt đánh giá NTD</span>
                  <span>→</span>
                </Link>
                <Link className="quick-link" to="/taxonomy">
                  <span>🏷️ Danh mục ngành nghề & Kỹ năng</span>
                  <span>→</span>
                </Link>
                <Link className="quick-link" to="/settings">
                  <span>⚙️ Cấu hình & Nhật ký</span>
                  <span>→</span>
                </Link>
              </div>
            </section>
          </div>
        </>
      )}
    </section>
  );
};