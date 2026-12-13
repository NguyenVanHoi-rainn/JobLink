import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { AdminJobStatus, jobService } from '../../services/jobService';

interface JobShift {
  id?: string;
  label?: string;
  name?: string;
  dayOfWeek?: string | null;
  shiftDate?: string | null;
  startMinute?: number;
  endMinute?: number;
  startTime?: string;
  endTime?: string;
  headcount?: number;
  acceptedCount?: number;
}

interface JobBranch {
  id: string;
  branchName: string;
  address: string;
  headcount: number;
  acceptedCount: number;
}

interface JobSkillItem {
  skillId?: string;
  skill?: {
    id: string;
    name: string;
  };
  name?: string;
}

interface Job {
  id: string;
  title: string;
  description?: string | null;
  requirements?: string | null;
  benefits?: string | null;
  salary: string | number | null;
  salaryType: string;
  payoutFrequency?: string | null;
  workType?: string | null;
  shiftType?: string | null;
  flexibleSchedule?: boolean;
  hireMode?: string | null;
  shiftSelectionMode?: string | null;
  minShiftsPerWeek?: number | null;
  experienceLevel?: string | null;
  cvRequired?: boolean;
  autoCloseWhenFull?: boolean;
  requireReconfirm?: boolean;
  minReliabilityScore?: string | number | null;
  maxRadiusKm?: string | number | null;
  contactPerson?: string | null;
  contactPhone?: string | null;
  location: string;
  latitude?: string | number | null;
  longitude?: string | number | null;
  status: AdminJobStatus | 'FULL';
  headcount?: number | null;
  acceptedCount?: number | null;
  applicationsCount?: number | null;
  deadline?: string | null;
  expiresAt?: string | null;
  moderationReason?: string | null;
  hiddenReason?: string | null;
  workDays?: string[];
  createdAt: string;
  updatedAt?: string;
  category?: {
    id: string;
    name: string;
  } | null;
  branches?: JobBranch[];
  shifts?: JobShift[];
  jobSkills?: JobSkillItem[];
  _count?: {
    applications?: number;
  };
  employer: {
    id?: string;
    companyName: string;
    contactName?: string | null;
    phone?: string | null;
    address?: string | null;
    verificationStatus?: string;
    user?: {
      email?: string;
    };
  };
}

const statusLabels: Record<string, string> = {
  DRAFT: 'Bản nháp',
  PUBLISHED: 'Đang hiển thị',
  FULL: 'Đã đủ người',
  CLOSED: 'Đã đóng',
  HIDDEN: 'Đã ẩn',
};

const salaryTypeLabels: Record<string, string> = {
  HOURLY: '/ giờ',
  SHIFT: '/ ca',
  DAILY: '/ ngày',
  MONTHLY: '/ tháng',
  FIXED: '(trọn gói)',
};

const payoutLabels: Record<string, string> = {
  AFTER_SHIFT: 'Trả ngay sau ca',
  WEEKLY: 'Trả theo tuần',
  MONTHLY: 'Trả theo tháng',
};

const workTypeLabels: Record<string, string> = {
  PART_TIME: 'Bán thời gian (Part-time)',
  FULL_TIME: 'Toàn thời gian (Full-time)',
  TEMPORARY: 'Thời vụ / Ngắn hạn',
  INTERNSHIP: 'Thực tập',
};

const experienceLabels: Record<string, string> = {
  NO_EXPERIENCE: 'Không yêu cầu kinh nghiệm',
  LESS_THAN_1_YEAR: 'Dưới 1 năm',
  ONE_TO_THREE_YEARS: '1 – 3 năm',
  THREE_TO_FIVE_YEARS: '3 – 5 năm',
  MORE_THAN_FIVE_YEARS: 'Trên 5 năm',
};

const dayOfWeekLabels: Record<string, string> = {
  MONDAY: 'Thứ 2',
  TUESDAY: 'Thứ 3',
  WEDNESDAY: 'Thứ 4',
  THURSDAY: 'Thứ 5',
  FRIDAY: 'Thứ 6',
  SATURDAY: 'Thứ 7',
  SUNDAY: 'Chủ nhật',
};

const SENSITIVE_KEYWORDS = [
  'việc nhẹ lương cao',
  'thu phí',
  'đặt cọc',
  'đa cấp',
  'nạp tiền',
  'chuyển khoản trước',
  'hoa hồng cao',
];

const HIDE_REASONS = [
  'Chứa từ khóa nhạy cảm hoặc có dấu hiệu lừa đảo, thu phí',
  'Thông tin mức lương hoặc địa điểm làm việc không đúng thực tế',
  'Đăng tin trùng lặp nhiều lần gây spam trang chủ',
  'Nội dung mô tả vi phạm quy định đăng tin của hệ thống',
];

const compactCellStyle: React.CSSProperties = {
  padding: '12px 10px',
  verticalAlign: 'middle',
};

const truncateTextStyle: React.CSSProperties = {
  overflow: 'hidden',
  textOverflow: 'ellipsis',
  whiteSpace: 'nowrap',
};

function formatMinuteToTime(minute?: number): string {
  if (typeof minute !== 'number' || !Number.isFinite(minute)) return '';
  const hh = Math.floor(minute / 60)
    .toString()
    .padStart(2, '0');
  const mm = (minute % 60).toString().padStart(2, '0');
  return `${hh}:${mm}`;
}

export const JobListPage: React.FC = () => {
  const [jobs, setJobs] = useState<Job[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  // Bộ lọc & phân trang
  const [search, setSearch] = useState('');
  const [statusFilter, setStatusFilter] = useState<string>('ALL');
  const [onlyFlagged, setOnlyFlagged] = useState(false);
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);

  // Chọn hàng loạt & Modal
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [detailJob, setDetailJob] = useState<Job | null>(null);
  const [detailLoading, setDetailLoading] = useState(false);
  const [hideTargetJobs, setHideTargetJobs] = useState<Job[]>([]);
  const [hideReason, setHideReason] = useState(HIDE_REASONS[0]);
  const [updating, setUpdating] = useState(false);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const fetchJobs = useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const data = await jobService.getJobs();
      setJobs(data as Job[]);
      setSelectedIds([]);
    } catch {
      setError('Không thể tải danh sách tin tuyển dụng. Hãy thử tải lại.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void fetchJobs();
  }, [fetchJobs]);

  const handleOpenDetail = async (baseJob: Job) => {
    setDetailJob(baseJob);
    setDetailLoading(true);
    try {
      const fullData = (await jobService.getJobById(baseJob.id)) as Partial<Job>;
      if (fullData && typeof fullData === 'object') {
        setDetailJob((prev) =>
          prev && prev.id === baseJob.id
            ? {
                ...prev,
                ...fullData,
                employer: {
                  ...prev.employer,
                  ...(fullData.employer ?? {}),
                },
              }
            : prev,
        );
      }
    } catch {
      setToast({
        type: 'error',
        text: 'Không tải được chi tiết đầy đủ từ máy chủ.',
      });
    } finally {
      setDetailLoading(false);
    }
  };

  const detectSensitiveWords = useCallback((job: Job): string[] => {
    const content = `${job.title} ${job.description ?? ''} ${job.requirements ?? ''} ${job.benefits ?? ''}`.toLocaleLowerCase();
    return SENSITIVE_KEYWORDS.filter((kw) => content.includes(kw));
  }, []);

  const flaggedCount = useMemo(
    () => jobs.filter((job) => detectSensitiveWords(job).length > 0).length,
    [jobs, detectSensitiveWords],
  );

  const filteredJobs = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    return jobs.filter((job) => {
      const matchesSearch =
        !term ||
        job.title.toLocaleLowerCase().includes(term) ||
        job.employer.companyName.toLocaleLowerCase().includes(term) ||
        job.location.toLocaleLowerCase().includes(term);

      const matchesStatus = statusFilter === 'ALL' || job.status === statusFilter;
      const matchesFlag = !onlyFlagged || detectSensitiveWords(job).length > 0;

      return matchesSearch && matchesStatus && matchesFlag;
    });
  }, [jobs, search, statusFilter, onlyFlagged, detectSensitiveWords]);

  useEffect(() => {
    setPage(1);
  }, [search, statusFilter, onlyFlagged, pageSize]);

  const totalPages = Math.max(1, Math.ceil(filteredJobs.length / pageSize));
  const paginatedJobs = useMemo(() => {
    const start = (page - 1) * pageSize;
    return filteredJobs.slice(start, start + pageSize);
  }, [filteredJobs, page, pageSize]);

  const isAllPageSelected =
    paginatedJobs.length > 0 &&
    paginatedJobs.every((job) => selectedIds.includes(job.id));

  const toggleSelectAllPage = () => {
    if (isAllPageSelected) {
      const pageIds = new Set(paginatedJobs.map((j) => j.id));
      setSelectedIds((prev) => prev.filter((id) => !pageIds.has(id)));
    } else {
      const merged = new Set([...selectedIds, ...paginatedJobs.map((j) => j.id)]);
      setSelectedIds(Array.from(merged));
    }
  };

  const toggleSelectOne = (id: string) => {
    setSelectedIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id],
    );
  };

  const applyStatusUpdate = async (
    targets: Job[],
    status: AdminJobStatus,
    reason?: string,
  ) => {
    if (targets.length === 0) return;
    try {
      setUpdating(true);
      setError(null);

      await Promise.all(
        targets.map((job) =>
          jobService.updateJobStatus(job.id, status, reason ? { reason } : undefined),
        ),
      );

      const label =
        status === 'PUBLISHED'
          ? 'hiển thị'
          : status === 'HIDDEN'
            ? 'ẩn'
            : 'đóng';

      setToast({
        type: 'success',
        text: `Đã ${label} ${targets.length} tin tuyển dụng.`,
      });
      setDetailJob(null);
      setHideTargetJobs([]);
      await fetchJobs();
    } catch {
      setToast({
        type: 'error',
        text: 'Không thể cập nhật trạng thái tin tuyển dụng.',
      });
    } finally {
      setUpdating(false);
    }
  };

  const openHideModal = (targets: Job[]) => {
    const valid = targets.filter((j) => j.status !== 'HIDDEN');
    if (valid.length === 0) {
      setToast({ type: 'error', text: 'Các tin đã chọn đều đang ở trạng thái ẩn.' });
      return;
    }
    setHideReason(HIDE_REASONS[0]);
    setHideTargetJobs(valid);
  };

  const handleConfirmHide = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!hideReason.trim()) return;
    await applyStatusUpdate(hideTargetJobs, 'HIDDEN', hideReason.trim());
  };

  const formatSalary = (job: Job): string => {
    if (job.salary == null) return 'Thỏa thuận';
    const amount = `${Number(job.salary).toLocaleString('vi-VN')} đ`;
    const suffix = salaryTypeLabels[job.salaryType] ?? '';
    return `${amount} ${suffix}`.trim();
  };

  const getApplicationCount = (job: Job): number | null => {
    if (typeof job.applicationsCount === 'number') return job.applicationsCount;
    if (typeof job._count?.applications === 'number') return job._count.applications;
    return null;
  };

  const handleExportCsv = () => {
    if (filteredJobs.length === 0) return;
    const headers = ['STT', 'Tiêu đề', 'Nhà tuyển dụng', 'Địa điểm', 'Mức lương', 'Trạng thái', 'Cảnh báo từ khóa', 'Ngày đăng'];
    const rows = filteredJobs.map((job, idx) => [
      idx + 1,
      job.title,
      job.employer.companyName,
      job.location,
      formatSalary(job),
      statusLabels[job.status] ?? job.status,
      detectSensitiveWords(job).join('; '),
      new Date(job.createdAt).toLocaleDateString('vi-VN'),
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
    link.download = `joblink_jobs_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
    setToast({ type: 'success', text: `Đã xuất ${filteredJobs.length} tin tuyển dụng ra file CSV.` });
  };

  const selectedJobsList = jobs.filter((j) => selectedIds.includes(j.id));

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">KIỂM DUYỆT</p>
          <h1>Tin tuyển dụng</h1>
          <p className="page-description">
            Kiểm soát chất lượng nội dung, cảnh báo từ khóa rủi ro và điều phối trạng thái hiển thị.
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            className="button button-secondary"
            onClick={handleExportCsv}
            disabled={loading || filteredJobs.length === 0}
          >
            Xuất CSV ({filteredJobs.length})
          </button>
          <button
            className="button button-secondary"
            onClick={() => void fetchJobs()}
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
          aria-label="Tìm tin tuyển dụng"
          placeholder="Tìm tiêu đề, công ty hoặc địa điểm..."
          value={search}
          onChange={(event) => setSearch(event.target.value)}
        />
        <select
          aria-label="Lọc trạng thái tin"
          value={statusFilter}
          onChange={(event) => setStatusFilter(event.target.value)}
        >
          <option value="ALL">Tất cả trạng thái ({jobs.length})</option>
          {Object.entries(statusLabels).map(([status, label]) => {
            const count = jobs.filter((j) => j.status === status).length;
            return (
              <option key={status} value={status}>
                {label} ({count})
              </option>
            );
          })}
        </select>

        <button
          type="button"
          className="button"
          onClick={() => setOnlyFlagged((prev) => !prev)}
          style={{
            background: onlyFlagged ? '#fef3c7' : '#f1f5f9',
            color: onlyFlagged ? '#b45309' : '#334155',
            border: onlyFlagged ? '1px solid #f59e0b' : '1px solid #cbd5e1',
          }}
        >
          ⚠ Tin cảnh báo ({flaggedCount})
        </button>

        <span className="result-count">
          {loading && jobs.length === 0 ? 'Đang tải...' : `${filteredJobs.length} tin tuyển dụng`}
        </span>
      </div>

      {selectedIds.length > 0 && (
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
            Đã chọn {selectedIds.length} tin tuyển dụng
          </strong>
          <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
            <button
              className="button button-success"
              disabled={updating}
              onClick={() => {
                const targets = selectedJobsList.filter((j) => j.status !== 'PUBLISHED');
                if (targets.length === 0) {
                  setToast({ type: 'error', text: 'Các tin đã chọn đều đang hiển thị.' });
                  return;
                }
                void applyStatusUpdate(targets, 'PUBLISHED');
              }}
            >
              Duyệt hàng loạt
            </button>
            <button
              className="button button-danger"
              disabled={updating}
              onClick={() => openHideModal(selectedJobsList)}
            >
              Ẩn hàng loạt
            </button>
            <button
              className="button button-secondary"
              disabled={updating}
              onClick={() => {
                const targets = selectedJobsList.filter((j) => j.status !== 'CLOSED');
                if (targets.length === 0) {
                  setToast({ type: 'error', text: 'Các tin đã chọn đều đã đóng.' });
                  return;
                }
                void applyStatusUpdate(targets, 'CLOSED');
              }}
            >
              Đóng hàng loạt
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
      {loading && jobs.length === 0 && (
        <div className="state-message">Đang tải danh sách tin tuyển dụng...</div>
      )}

      {!loading && !error && filteredJobs.length === 0 && (
        <div className="state-message">
          {jobs.length === 0 ? 'Chưa có tin tuyển dụng.' : 'Không tìm thấy tin phù hợp.'}
        </div>
      )}

      {paginatedJobs.length > 0 && (
        <div className="table-card">
          <div className="table-scroll">
            <table
              className="admin-table"
              style={{ width: '100%', tableLayout: 'fixed' }}
            >
              <thead>
                <tr>
                  <th style={{ ...compactCellStyle, width: '36px' }}>
                    <input
                      type="checkbox"
                      aria-label="Chọn tất cả trang này"
                      checked={isAllPageSelected}
                      onChange={toggleSelectAllPage}
                    />
                  </th>
                  <th style={{ ...compactCellStyle, width: '26%' }}>Tin tuyển dụng</th>
                  <th style={{ ...compactCellStyle, width: '15%' }}>Nhà tuyển dụng</th>
                  <th style={{ ...compactCellStyle, width: '13%' }}>Lương</th>
                  <th style={{ ...compactCellStyle, width: '12%' }}>Trạng thái</th>
                  <th style={{ ...compactCellStyle, width: '11%' }}>Ngày đăng</th>
                  <th style={{ ...compactCellStyle, width: '23%' }}>Hành động</th>
                </tr>
              </thead>
              <tbody>
                {paginatedJobs.map((job) => {
                  const flaggedWords = detectSensitiveWords(job);
                  const appCount = getApplicationCount(job);
                  const subText = `${job.location}${appCount !== null ? ` • ${appCount} ứng viên` : ''}`;

                  return (
                    <tr key={job.id}>
                      <td style={compactCellStyle}>
                        <input
                          type="checkbox"
                          aria-label={`Chọn tin ${job.title}`}
                          checked={selectedIds.includes(job.id)}
                          onChange={() => toggleSelectOne(job.id)}
                        />
                      </td>
                      <td style={compactCellStyle}>
                        <div
                          className="cell-primary"
                          style={{ display: 'flex', alignItems: 'center', gap: '6px' }}
                        >
                          <span style={truncateTextStyle} title={job.title}>
                            {job.title}
                          </span>
                          {flaggedWords.length > 0 && (
                            <span
                              title={`Phát hiện từ khóa: ${flaggedWords.join(', ')}`}
                              style={{
                                flexShrink: 0,
                                padding: '2px 6px',
                                fontSize: '11px',
                                fontWeight: 700,
                                borderRadius: '999px',
                                background: '#fef3c7',
                                color: '#b45309',
                              }}
                            >
                              ⚠ Nhạy cảm
                            </span>
                          )}
                        </div>
                        <div
                          className="cell-secondary"
                          style={truncateTextStyle}
                          title={subText}
                        >
                          {subText}
                        </div>
                      </td>
                      <td
                        style={{ ...compactCellStyle, ...truncateTextStyle }}
                        title={job.employer.companyName}
                      >
                        {job.employer.companyName}
                      </td>
                      <td style={{ ...compactCellStyle, whiteSpace: 'nowrap' }}>
                        {formatSalary(job)}
                      </td>
                      <td style={{ ...compactCellStyle, whiteSpace: 'nowrap' }}>
                        <span className={`status-badge status-${job.status.toLowerCase()}`}>
                          {statusLabels[job.status] ?? job.status}
                        </span>
                      </td>
                      <td style={{ ...compactCellStyle, whiteSpace: 'nowrap' }}>
                        {new Date(job.createdAt).toLocaleDateString('vi-VN')}
                      </td>
                      <td
                        className="action-cell"
                        style={{ ...compactCellStyle, whiteSpace: 'nowrap' }}
                      >
                        <button
                          className="button button-secondary"
                          style={{ padding: '6px 10px' }}
                          onClick={() => void handleOpenDetail(job)}
                        >
                          Xem
                        </button>
                        {job.status !== 'PUBLISHED' && (
                          <button
                            className="button button-success"
                            style={{ padding: '6px 10px' }}
                            disabled={updating}
                            onClick={() => void applyStatusUpdate([job], 'PUBLISHED')}
                          >
                            Duyệt
                          </button>
                        )}
                        {job.status === 'PUBLISHED' && (
                          <button
                            className="button button-danger"
                            style={{ padding: '6px 10px' }}
                            disabled={updating}
                            onClick={() => openHideModal([job])}
                          >
                            Ẩn tin
                          </button>
                        )}
                        {job.status !== 'CLOSED' && (
                          <button
                            className="button button-secondary"
                            style={{ padding: '6px 10px' }}
                            disabled={updating}
                            onClick={() => void applyStatusUpdate([job], 'CLOSED')}
                          >
                            Đóng
                          </button>
                        )}
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {/* Thanh phân trang */}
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
              {Math.min(page * pageSize, filteredJobs.length)} trên tổng{' '}
              <strong>{filteredJobs.length}</strong> tin tuyển dụng
            </div>

            <div style={{ display: 'flex', alignItems: 'center', gap: '8px' }}>
              <select
                aria-label="Số dòng mỗi trang"
                value={pageSize}
                onChange={(e) => setPageSize(Number(e.target.value))}
                style={{
                  padding: '6px 8px',
                  borderRadius: '6px',
                  border: '1px solid #cbd5e1',
                }}
              >
                <option value={10}>10 / trang</option>
                <option value={15}>15 / trang</option>
                <option value={30}>30 / trang</option>
                <option value={50}>50 / trang</option>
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
        </div>
      )}

      {/* Modal Xem chi tiết tin tuyển dụng đầy đủ */}
      {detailJob && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            style={{
              maxWidth: '780px',
              width: '94%',
              maxHeight: '90vh',
              overflowY: 'auto',
            }}
            role="dialog"
            aria-modal="true"
            aria-labelledby="job-detail-title"
          >
            <div
              style={{
                display: 'flex',
                justifyContent: 'space-between',
                alignItems: 'flex-start',
                gap: '12px',
                borderBottom: '1px solid #e2e8f0',
                paddingBottom: '12px',
                marginBottom: '14px',
              }}
            >
              <div>
                <div style={{ display: 'flex', alignItems: 'center', gap: '8px', flexWrap: 'wrap' }}>
                  <span className={`status-badge status-${detailJob.status.toLowerCase()}`}>
                    {statusLabels[detailJob.status] ?? detailJob.status}
                  </span>
                  {detailJob.category?.name && (
                    <span
                      style={{
                        padding: '3px 9px',
                        borderRadius: '999px',
                        background: '#eff6ff',
                        color: '#1d4ed8',
                        fontSize: '12px',
                        fontWeight: 600,
                      }}
                    >
                      {detailJob.category.name}
                    </span>
                  )}
                  {detailLoading && (
                    <span style={{ fontSize: '12px', color: '#64748b' }}>
                      Đang tải chi tiết...
                    </span>
                  )}
                </div>
                <h2 id="job-detail-title" style={{ marginTop: '8px', marginBottom: '4px' }}>
                  {detailJob.title}
                </h2>
                <p style={{ color: '#64748b', margin: 0, fontSize: '13px' }}>
                  Đăng bởi <strong>{detailJob.employer.companyName}</strong>
                  {detailJob.employer.verificationStatus === 'VERIFIED' && (
                    <span style={{ color: '#15803d', fontWeight: 600 }}> (Đã xác minh KYC)</span>
                  )}{' '}
                  • Ngày tạo: {new Date(detailJob.createdAt).toLocaleString('vi-VN')}
                </p>
              </div>

              <button
                type="button"
                className="button button-secondary"
                onClick={() => setDetailJob(null)}
                aria-label="Đóng chi tiết"
              >
                ✕
              </button>
            </div>

            {detectSensitiveWords(detailJob).length > 0 && (
              <div
                style={{
                  padding: '10px 12px',
                  marginBottom: '14px',
                  borderRadius: '8px',
                  background: '#fef3c7',
                  color: '#92400e',
                  fontSize: '13px',
                }}
              >
                <strong>⚠ Cảnh báo hệ thống:</strong> Phát hiện từ khóa nhạy cảm (
                <em>{detectSensitiveWords(detailJob).join(', ')}</em>). Cần kiểm tra kỹ trước khi cho hiển thị.
              </div>
            )}

            {(detailJob.moderationReason || detailJob.hiddenReason) && (
              <p className="rejection-reason" style={{ marginBottom: '14px' }}>
                <strong>Lý do ẩn / kiểm duyệt:</strong>{' '}
                {detailJob.moderationReason || detailJob.hiddenReason}
              </p>
            )}

            {/* Nhóm 1: Thông tin lương, tuyển dụng & liên hệ */}
            <dl
              className="employer-details"
              style={{
                gridTemplateColumns: 'repeat(auto-fit, minmax(210px, 1fr))',
                marginTop: 0,
                padding: '12px',
                background: '#f8fafc',
                borderRadius: '10px',
                border: '1px solid #e2e8f0',
              }}
            >
              <div>
                <dt>Mức lương</dt>
                <dd style={{ fontWeight: 700, color: '#0f172a' }}>{formatSalary(detailJob)}</dd>
              </div>
              {detailJob.payoutFrequency && (
                <div>
                  <dt>Hình thức trả lương</dt>
                  <dd>{payoutLabels[detailJob.payoutFrequency] ?? detailJob.payoutFrequency}</dd>
                </div>
              )}
              {detailJob.workType && (
                <div>
                  <dt>Loại hình công việc</dt>
                  <dd>{workTypeLabels[detailJob.workType] ?? detailJob.workType}</dd>
                </div>
              )}
              <div>
                <dt>Chỉ tiêu tuyển dụng</dt>
                <dd>
                  {detailJob.acceptedCount ?? 0} / {detailJob.headcount ?? 1} người
                  {detailJob.autoCloseWhenFull ? ' (Tự đóng khi đủ)' : ''}
                </dd>
              </div>
              {getApplicationCount(detailJob) !== null && (
                <div>
                  <dt>Tổng hồ sơ đã nộp</dt>
                  <dd>{getApplicationCount(detailJob)} ứng viên</dd>
                </div>
              )}
              {detailJob.hireMode && (
                <div>
                  <dt>Cơ chế nhận việc</dt>
                  <dd>
                    {detailJob.hireMode === 'INSTANT_BOOK'
                      ? 'Nhận việc ngay (Instant Book)'
                      : 'Nhà tuyển dụng duyệt hồ sơ'}
                  </dd>
                </div>
              )}
              <div>
                <dt>Hạn nộp hồ sơ</dt>
                <dd>
                  {detailJob.deadline || detailJob.expiresAt
                    ? new Date(detailJob.deadline || detailJob.expiresAt!).toLocaleDateString('vi-VN')
                    : 'Không giới hạn'}
                </dd>
              </div>
              <div>
                <dt>Yêu cầu CV</dt>
                <dd>{detailJob.cvRequired ? 'Bắt buộc đính kèm CV' : 'Không yêu cầu CV'}</dd>
              </div>
              {detailJob.experienceLevel && (
                <div>
                  <dt>Kinh nghiệm</dt>
                  <dd>{experienceLabels[detailJob.experienceLevel] ?? detailJob.experienceLevel}</dd>
                </div>
              )}
              {detailJob.minReliabilityScore != null && (
                <div>
                  <dt>Điểm uy tín tối thiểu</dt>
                  <dd>{Number(detailJob.minReliabilityScore)} / 100 điểm</dd>
                </div>
              )}
              {detailJob.maxRadiusKm != null && (
                <div>
                  <dt>Bán kính ưu tiên</dt>
                  <dd>{Number(detailJob.maxRadiusKm)} km</dd>
                </div>
              )}
              <div>
                <dt>Người liên hệ & SĐT</dt>
                <dd>
                  {detailJob.contactPerson || detailJob.employer.contactName || 'Chưa cập nhật'}
                  {(detailJob.contactPhone || detailJob.employer.phone) &&
                    ` • ${detailJob.contactPhone || detailJob.employer.phone}`}
                </dd>
              </div>
            </dl>

            {/* Nhóm 2: Địa điểm & Chi nhánh làm việc */}
            <div style={{ marginTop: '14px' }}>
              <strong style={{ fontSize: '13.5px', color: '#1e293b' }}>
                Địa điểm làm việc chính:
              </strong>
              <p style={{ margin: '4px 0 0', fontSize: '13.5px', color: '#334155' }}>
                {detailJob.location}
              </p>

              {detailJob.branches && detailJob.branches.length > 0 && (
                <div style={{ marginTop: '8px', display: 'grid', gap: '6px' }}>
                  <strong style={{ fontSize: '13px', color: '#475569' }}>
                    Danh sách chi nhánh tuyển dụng ({detailJob.branches.length}):
                  </strong>
                  {detailJob.branches.map((branch) => (
                    <div
                      key={branch.id}
                      style={{
                        padding: '8px 12px',
                        borderRadius: '8px',
                        background: '#f8fafc',
                        border: '1px solid #e2e8f0',
                        fontSize: '13px',
                        display: 'flex',
                        justifyContent: 'space-between',
                        gap: '10px',
                        flexWrap: 'wrap',
                      }}
                    >
                      <div>
                        <strong>{branch.branchName}</strong> — {branch.address}
                      </div>
                      <span style={{ color: '#475569', fontWeight: 600 }}>
                        Tuyển: {branch.acceptedCount}/{branch.headcount}
                      </span>
                    </div>
                  ))}
                </div>
              )}
            </div>

            {/* Nhóm 3: Ngày làm việc & Khung ca */}
            {((detailJob.workDays && detailJob.workDays.length > 0) ||
              (detailJob.shifts && detailJob.shifts.length > 0)) && (
              <div style={{ marginTop: '14px' }}>
                <strong style={{ fontSize: '13.5px', color: '#1e293b' }}>
                  Lịch làm việc & Khung ca:
                </strong>

                {detailJob.workDays && detailJob.workDays.length > 0 && (
                  <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap', marginTop: '6px' }}>
                    {detailJob.workDays.map((day) => (
                      <span
                        key={day}
                        style={{
                          padding: '3px 9px',
                          borderRadius: '6px',
                          background: '#e0f2fe',
                          color: '#0369a1',
                          fontSize: '12px',
                          fontWeight: 600,
                        }}
                      >
                        {dayOfWeekLabels[day] ?? day}
                      </span>
                    ))}
                  </div>
                )}

                {detailJob.shifts && detailJob.shifts.length > 0 && (
                  <div style={{ display: 'grid', gap: '6px', marginTop: '8px' }}>
                    {detailJob.shifts.map((s, i) => {
                      const startStr =
                        s.startTime || formatMinuteToTime(s.startMinute);
                      const endStr =
                        s.endTime || formatMinuteToTime(s.endMinute);
                      const dayStr = s.dayOfWeek
                        ? dayOfWeekLabels[s.dayOfWeek] ?? s.dayOfWeek
                        : s.shiftDate
                          ? new Date(s.shiftDate).toLocaleDateString('vi-VN')
                          : '';

                      return (
                        <div
                          key={s.id ?? i}
                          style={{
                            padding: '7px 12px',
                            borderRadius: '8px',
                            background: '#f1f5f9',
                            fontSize: '13px',
                            display: 'flex',
                            justifyContent: 'space-between',
                            alignItems: 'center',
                            gap: '8px',
                            flexWrap: 'wrap',
                          }}
                        >
                          <span>
                            <strong>{s.label || s.name || `Ca ${i + 1}`}</strong>
                            {dayStr ? ` • ${dayStr}` : ''}
                            {startStr && endStr ? ` (${startStr} – ${endStr})` : ''}
                          </span>
                          {typeof s.headcount === 'number' && (
                            <span style={{ color: '#475569', fontSize: '12.5px' }}>
                              Chỉ tiêu: {s.acceptedCount ?? 0}/{s.headcount}
                            </span>
                          )}
                        </div>
                      );
                    })}
                  </div>
                )}
              </div>
            )}

            {/* Nhóm 4: Kỹ năng yêu cầu */}
            {detailJob.jobSkills && detailJob.jobSkills.length > 0 && (
              <div style={{ marginTop: '14px' }}>
                <strong style={{ fontSize: '13.5px', color: '#1e293b' }}>
                  Kỹ năng yêu cầu:
                </strong>
                <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap', marginTop: '6px' }}>
                  {detailJob.jobSkills.map((item, idx) => {
                    const skillName = item.skill?.name ?? item.name;
                    if (!skillName) return null;
                    return (
                      <span
                        key={item.skillId ?? item.skill?.id ?? idx}
                        style={{
                          padding: '4px 10px',
                          borderRadius: '999px',
                          background: '#f1f5f9',
                          border: '1px solid #cbd5e1',
                          fontSize: '12.5px',
                          color: '#334155',
                        }}
                      >
                        {skillName}
                      </span>
                    );
                  })}
                </div>
              </div>
            )}

            {/* Nhóm 5: Mô tả, Yêu cầu & Phúc lợi đầy đủ */}
            <div style={{ marginTop: '14px', display: 'grid', gap: '12px' }}>
              <div>
                <strong style={{ fontSize: '13.5px', color: '#1e293b' }}>
                  Mô tả công việc:
                </strong>
                <div
                  style={{
                    marginTop: '6px',
                    padding: '10px 12px',
                    borderRadius: '8px',
                    background: '#f8fafc',
                    border: '1px solid #e2e8f0',
                    whiteSpace: 'pre-line',
                    fontSize: '13.5px',
                    lineHeight: 1.55,
                    color: '#334155',
                  }}
                >
                  {detailJob.description?.trim() || 'Nhà tuyển dụng chưa nhập mô tả công việc.'}
                </div>
              </div>

              <div>
                <strong style={{ fontSize: '13.5px', color: '#1e293b' }}>
                  Yêu cầu ứng viên:
                </strong>
                <div
                  style={{
                    marginTop: '6px',
                    padding: '10px 12px',
                    borderRadius: '8px',
                    background: '#f8fafc',
                    border: '1px solid #e2e8f0',
                    whiteSpace: 'pre-line',
                    fontSize: '13.5px',
                    lineHeight: 1.55,
                    color: '#334155',
                  }}
                >
                  {detailJob.requirements?.trim() || 'Nhà tuyển dụng chưa nhập yêu cầu bổ sung.'}
                </div>
              </div>

              {detailJob.benefits && (
                <div>
                  <strong style={{ fontSize: '13.5px', color: '#1e293b' }}>
                    Quyền lợi & Phúc lợi:
                  </strong>
                  <div
                    style={{
                      marginTop: '6px',
                      padding: '10px 12px',
                      borderRadius: '8px',
                      background: '#f0fdf4',
                      border: '1px solid #bbf7d0',
                      whiteSpace: 'pre-line',
                      fontSize: '13.5px',
                      lineHeight: 1.55,
                      color: '#166534',
                    }}
                  >
                    {detailJob.benefits}
                  </div>
                </div>
              )}
            </div>

            <div
              className="card-actions"
              style={{
                marginTop: '18px',
                paddingTop: '12px',
                borderTop: '1px solid #e2e8f0',
              }}
            >
              <button
                className="button button-secondary"
                onClick={() => setDetailJob(null)}
              >
                Đóng cửa sổ
              </button>
              {detailJob.status !== 'PUBLISHED' && (
                <button
                  className="button button-success"
                  disabled={updating}
                  onClick={() => void applyStatusUpdate([detailJob], 'PUBLISHED')}
                >
                  Duyệt / Hiển thị
                </button>
              )}
              {detailJob.status === 'PUBLISHED' && (
                <button
                  className="button button-danger"
                  disabled={updating}
                  onClick={() => openHideModal([detailJob])}
                >
                  Ẩn tin này
                </button>
              )}
              {detailJob.status !== 'CLOSED' && (
                <button
                  className="button button-secondary"
                  disabled={updating}
                  onClick={() => void applyStatusUpdate([detailJob], 'CLOSED')}
                >
                  Đóng tin
                </button>
              )}
            </div>
          </section>
        </div>
      )}

      {/* Modal Ẩn tin tuyển dụng kèm lý do */}
      {hideTargetJobs.length > 0 && (
        <div className="modal-backdrop" role="presentation">
          <form
            className="reject-modal"
            onSubmit={handleConfirmHide}
            role="dialog"
            aria-modal="true"
            aria-labelledby="hide-job-title"
          >
            <h2 id="hide-job-title">
              Ẩn {hideTargetJobs.length === 1 ? `"${hideTargetJobs[0].title}"` : `${hideTargetJobs.length} tin tuyển dụng`}
            </h2>
            <p>Chọn hoặc nhập lý do ẩn tin để thông báo cho nhà tuyển dụng chỉnh sửa.</p>

            <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap', marginBottom: '10px' }}>
              {HIDE_REASONS.map((preset) => (
                <button
                  key={preset}
                  type="button"
                  onClick={() => setHideReason(preset)}
                  style={{
                    fontSize: '12px',
                    padding: '4px 10px',
                    borderRadius: '999px',
                    border: '1px solid #cbd5e1',
                    background: hideReason === preset ? '#fee2e2' : '#f8fafc',
                    color: hideReason === preset ? '#b91c1c' : '#334155',
                    cursor: 'pointer',
                  }}
                >
                  {preset}
                </button>
              ))}
            </div>

            <textarea
              value={hideReason}
              onChange={(e) => setHideReason(e.target.value)}
              placeholder="Nhập lý do ẩn tin tuyển dụng..."
              required
              minLength={3}
              rows={3}
            />

            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={updating}
                onClick={() => setHideTargetJobs([])}
              >
                Hủy
              </button>
              <button
                type="submit"
                className="button button-danger"
                disabled={updating || !hideReason.trim()}
              >
                {updating ? 'Đang xử lý...' : 'Xác nhận ẩn tin'}
              </button>
            </div>
          </form>
        </div>
      )}
    </section>
  );
};