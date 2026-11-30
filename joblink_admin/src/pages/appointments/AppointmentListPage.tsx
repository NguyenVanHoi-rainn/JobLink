import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AdminAppointmentItem,
  AppointmentStatus,
  appointmentService,
} from '../../services/appointmentService';

const STATUS_META: Record<
  AppointmentStatus,
  { label: string; bg: string; color: string }
> = {
  PENDING: { label: 'Chờ xác nhận', bg: '#fef3c7', color: '#b45309' },
  CONFIRMED: { label: 'Đã xác nhận', bg: '#dcfce7', color: '#15803d' },
  DECLINED: { label: 'Đã từ chối', bg: '#fee2e2', color: '#b91c1c' },
  COMPLETED: { label: 'Hoàn thành (+5%)', bg: '#dbeafe', color: '#1d4ed8' },
  NO_SHOW: { label: 'Vắng mặt (-15%)', bg: '#ffedd5', color: '#c2410c' },
  CANCELLED: { label: 'Đã hủy', bg: '#f1f5f9', color: '#475569' },
};

function formatDateTime(iso: string): string {
  if (!iso) return '—';
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return iso;
  return date.toLocaleString('vi-VN', {
    day: '2-digit',
    month: '2-digit',
    year: 'numeric',
    hour: '2-digit',
    minute: '2-digit',
  });
}

export const AppointmentListPage: React.FC = () => {
  const [appointments, setAppointments] = useState<AdminAppointmentItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [keyword, setKeyword] = useState('');
  const [statusFilter, setStatusFilter] = useState<string>('ALL');
  const [error, setError] = useState<string | null>(null);

  // Modal xử lý khiếu nại / điều chỉnh
  const [selectedAppt, setSelectedAppt] = useState<AdminAppointmentItem | null>(
    null,
  );
  const [newStatus, setNewStatus] = useState<AppointmentStatus>('COMPLETED');
  const [trustDelta, setTrustDelta] = useState<number>(0);
  const [adminNote, setAdminNote] = useState<string>('');
  const [submitting, setSubmitting] = useState<boolean>(false);

  const loadAppointments = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const data = await appointmentService.getAppointments({
        keyword,
        status: statusFilter,
      });
      setAppointments(data);
    } catch {
      setError('Không thể tải danh sách lịch hẹn làm việc.');
    } finally {
      setLoading(false);
    }
  }, [keyword, statusFilter]);

  useEffect(() => {
    loadAppointments();
  }, [loadAppointments]);

  const stats = useMemo(() => {
    const total = appointments.length;
    const completed = appointments.filter((a) => a.status === 'COMPLETED').length;
    const noShow = appointments.filter((a) => a.status === 'NO_SHOW').length;
    const pending = appointments.filter(
      (a) => a.status === 'PENDING' || a.status === 'CONFIRMED',
    ).length;
    const finished = completed + noShow;
    const noShowRate =
      finished > 0 ? Math.round((noShow / finished) * 100) : 0;

    return { total, completed, noShow, pending, noShowRate };
  }, [appointments]);

  const openResolveModal = (appt: AdminAppointmentItem) => {
    setSelectedAppt(appt);
    if (appt.status === 'NO_SHOW') {
      setNewStatus('COMPLETED');
      setTrustDelta(20); // Hoàn 15% phạt + cộng 5% hoàn thành
    } else {
      setNewStatus(appt.status);
      setTrustDelta(0);
    }
    setAdminNote(appt.adminNote ?? '');
  };

  const handleResolveSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!selectedAppt || submitting) return;

    setSubmitting(true);
    try {
      await appointmentService.resolveAppointment(selectedAppt.id, {
        status: newStatus,
        trustScoreDelta: Number(trustDelta) || 0,
        ...(adminNote.trim() ? { adminNote: adminNote.trim() } : {}),
      });
      setSelectedAppt(null);
      await loadAppointments();
    } catch (err: unknown) {
      const message =
        (err as { response?: { data?: { message?: string } } })?.response?.data
          ?.message || 'Không thể cập nhật lịch hẹn.';
      alert(Array.isArray(message) ? message.join('\n') : message);
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div style={{ padding: '24px' }}>
      <div style={{ marginBottom: '20px' }}>
        <h2 style={{ margin: 0, fontSize: '22px', fontWeight: 700 }}>
          📅 Giám sát Lịch hẹn & Khiếu nại Uy tín
        </h2>
        <p style={{ margin: '4px 0 0', color: '#64748b', fontSize: '14px' }}>
          Theo dõi tình trạng nhận ca, kiểm tra các trường hợp báo vắng mặt (NO_SHOW) và điều chỉnh điểm uy tín.
        </p>
      </div>

      {/* Thống kê nhanh */}
      <div
        style={{
          display: 'grid',
          gridTemplateColumns: 'repeat(auto-fit, minmax(190px, 1fr))',
          gap: '14px',
          marginBottom: '20px',
        }}
      >
        <div
          style={{
            background: '#fff',
            padding: '16px',
            borderRadius: '12px',
            border: '1px solid #e2e8f0',
          }}
        >
          <div style={{ fontSize: '12.5px', color: '#64748b' }}>
            Tổng thẻ lịch hẹn
          </div>
          <div style={{ fontSize: '24px', fontWeight: 800, marginTop: '4px' }}>
            {stats.total}
          </div>
        </div>
        <div
          style={{
            background: '#fff',
            padding: '16px',
            borderRadius: '12px',
            border: '1px solid #e2e8f0',
          }}
        >
          <div style={{ fontSize: '12.5px', color: '#64748b' }}>
            Hoàn thành ca làm
          </div>
          <div
            style={{
              fontSize: '24px',
              fontWeight: 800,
              color: '#1d4ed8',
              marginTop: '4px',
            }}
          >
            {stats.completed}
          </div>
        </div>
        <div
          style={{
            background: '#fff',
            padding: '16px',
            borderRadius: '12px',
            border: '1px solid #fed7aa',
          }}
        >
          <div style={{ fontSize: '12.5px', color: '#9a3412' }}>
            Báo vắng mặt (NO_SHOW)
          </div>
          <div
            style={{
              fontSize: '24px',
              fontWeight: 800,
              color: '#c2410c',
              marginTop: '4px',
            }}
          >
            {stats.noShow}{' '}
            <span style={{ fontSize: '13px', fontWeight: 600 }}>
              ({stats.noShowRate}%)
            </span>
          </div>
        </div>
        <div
          style={{
            background: '#fff',
            padding: '16px',
            borderRadius: '12px',
            border: '1px solid #e2e8f0',
          }}
        >
          <div style={{ fontSize: '12.5px', color: '#64748b' }}>
            Chờ / Sắp diễn ra
          </div>
          <div
            style={{
              fontSize: '24px',
              fontWeight: 800,
              color: '#15803d',
              marginTop: '4px',
            }}
          >
            {stats.pending}
          </div>
        </div>
      </div>

      {/* Bộ lọc */}
      <div
        style={{
          display: 'flex',
          gap: '12px',
          marginBottom: '18px',
          flexWrap: 'wrap',
          alignItems: 'center',
        }}
      >
        <input
          type="text"
          placeholder="Tìm theo công việc, NTD, ứng viên, địa điểm..."
          value={keyword}
          onChange={(e) => setKeyword(e.target.value)}
          style={{
            flex: '1 1 260px',
            maxWidth: '380px',
            padding: '9px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        />

        <select
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
          style={{
            padding: '9px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        >
          <option value="ALL">Tất cả trạng thái</option>
          <option value="NO_SHOW">⚠️ Vắng mặt (Cần rà soát)</option>
          <option value="PENDING">Chờ xác nhận</option>
          <option value="CONFIRMED">Đã xác nhận</option>
          <option value="COMPLETED">Hoàn thành</option>
          <option value="DECLINED">Đã từ chối</option>
          <option value="CANCELLED">Đã hủy</option>
        </select>

        {statusFilter !== 'NO_SHOW' && (
          <button
            type="button"
            className="button"
            onClick={() => setStatusFilter('NO_SHOW')}
            style={{ backgroundColor: '#ffedd5', color: '#c2410c' }}
          >
            Lọc nhanh ca Vắng mặt
          </button>
        )}
      </div>

      {error && (
        <div
          style={{
            padding: '12px',
            background: '#fee2e2',
            color: '#b91c1c',
            borderRadius: '8px',
            marginBottom: '16px',
          }}
        >
          {error}
        </div>
      )}

      {loading ? (
        <p>Đang tải danh sách lịch hẹn...</p>
      ) : (
        <div
          style={{
            background: '#fff',
            borderRadius: '12px',
            border: '1px solid #e2e8f0',
            overflowX: 'auto',
          }}
        >
          <table style={{ width: '100%', borderCollapse: 'collapse' }}>
            <thead>
              <tr style={{ background: '#f8fafc', textAlign: 'left' }}>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Công việc & NTD
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Ứng viên
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Thời gian & Địa điểm
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Trạng thái
                </th>
                <th
                  style={{
                    padding: '12px 16px',
                    borderBottom: '1px solid #e2e8f0',
                    textAlign: 'right',
                  }}
                >
                  Thao tác
                </th>
              </tr>
            </thead>
            <tbody>
              {appointments.length === 0 ? (
                <tr>
                  <td
                    colSpan={5}
                    style={{
                      padding: '24px',
                      textAlign: 'center',
                      color: '#64748b',
                    }}
                  >
                    Không có lịch hẹn nào phù hợp.
                  </td>
                </tr>
              ) : (
                appointments.map((appt) => {
                  const meta = STATUS_META[appt.status] ?? STATUS_META.PENDING;
                  return (
                    <tr
                      key={appt.id}
                      style={{ borderBottom: '1px solid #f1f5f9' }}
                    >
                      <td style={{ padding: '12px 16px' }}>
                        <div style={{ fontWeight: 600 }}>{appt.jobTitle}</div>
                        <div style={{ fontSize: '12.5px', color: '#64748b' }}>
                          {appt.companyName}
                        </div>
                      </td>

                      <td style={{ padding: '12px 16px' }}>
                        <div style={{ fontWeight: 600 }}>{appt.workerName}</div>
                        {appt.workerEmail && (
                          <div style={{ fontSize: '12px', color: '#64748b' }}>
                            {appt.workerEmail}
                          </div>
                        )}
                        {appt.workerTrustScore !== undefined && (
                          <div
                            style={{
                              fontSize: '12px',
                              fontWeight: 600,
                              color:
                                appt.workerTrustScore >= 80
                                  ? '#15803d'
                                  : appt.workerTrustScore >= 50
                                    ? '#b45309'
                                    : '#b91c1c',
                              marginTop: '2px',
                            }}
                          >
                            Uy tín: {appt.workerTrustScore}%
                          </div>
                        )}
                      </td>

                      <td style={{ padding: '12px 16px', maxWidth: '300px' }}>
                        <div style={{ fontWeight: 600, fontSize: '13.5px' }}>
                          {formatDateTime(appt.appointmentDate)}
                        </div>
                        <div
                          style={{
                            fontSize: '12.5px',
                            color: '#475569',
                            marginTop: '2px',
                          }}
                        >
                          {appt.location || '—'}
                        </div>
                        {appt.adminNote && (
                          <div
                            style={{
                              marginTop: '4px',
                              fontSize: '12px',
                              color: '#2563eb',
                              background: '#eff6ff',
                              padding: '3px 7px',
                              borderRadius: '6px',
                            }}
                          >
                            Admin: {appt.adminNote}
                          </div>
                        )}
                      </td>

                      <td style={{ padding: '12px 16px' }}>
                        <span
                          style={{
                            padding: '4px 10px',
                            borderRadius: '999px',
                            fontSize: '12px',
                            fontWeight: 600,
                            backgroundColor: meta.bg,
                            color: meta.color,
                            whiteSpace: 'nowrap',
                          }}
                        >
                          {meta.label}
                        </span>
                      </td>

                      <td style={{ padding: '12px 16px', textAlign: 'right' }}>
                        <button
                          type="button"
                          className="button"
                          onClick={() => openResolveModal(appt)}
                          style={{
                            backgroundColor: '#eff6ff',
                            color: '#2563eb',
                          }}
                        >
                          Xử lý / Điều chỉnh
                        </button>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      )}

      {/* Modal xử lý tranh chấp / điểm uy tín */}
      {selectedAppt && (
        <div
          style={{
            position: 'fixed',
            inset: 0,
            backgroundColor: 'rgba(15, 23, 42, 0.45)',
            display: 'flex',
            alignItems: 'center',
            justifyContent: 'center',
            padding: '16px',
            zIndex: 50,
          }}
          onClick={() => !submitting && setSelectedAppt(null)}
        >
          <div
            style={{
              background: '#fff',
              borderRadius: '16px',
              padding: '22px',
              width: '100%',
              maxWidth: '480px',
              boxShadow: '0 20px 25px -5px rgba(0, 0, 0, 0.15)',
            }}
            onClick={(e) => e.stopPropagation()}
          >
            <h3 style={{ margin: '0 0 6px', fontSize: '18px' }}>
              Điều chỉnh trạng thái & Điểm uy tín
            </h3>
            <p
              style={{
                margin: '0 0 16px',
                fontSize: '13px',
                color: '#64748b',
              }}
            >
              Ứng viên <strong>{selectedAppt.workerName}</strong> • Tin:{' '}
              <strong>{selectedAppt.jobTitle}</strong>
            </p>

            {/* Nút gợi ý nhanh khi giải quyết khiếu nại NO_SHOW */}
            <div
              style={{
                display: 'flex',
                gap: '8px',
                flexWrap: 'wrap',
                marginBottom: '14px',
              }}
            >
              <button
                type="button"
                className="button"
                style={{
                  fontSize: '12px',
                  backgroundColor: '#dbeafe',
                  color: '#1d4ed8',
                }}
                onClick={() => {
                  setNewStatus('COMPLETED');
                  setTrustDelta(20);
                  setAdminNote('Xác minh ứng viên có đi làm (+20% hoàn điểm)');
                }}
              >
                Khôi phục Hoàn thành (+20%)
              </button>
              <button
                type="button"
                className="button"
                style={{
                  fontSize: '12px',
                  backgroundColor: '#f1f5f9',
                  color: '#334155',
                }}
                onClick={() => {
                  setNewStatus('CANCELLED');
                  setTrustDelta(15);
                  setAdminNote('Hủy lịch hợp lệ, hoàn lại 15% điểm uy tín');
                }}
              >
                Chuyển Hủy hợp lệ (+15%)
              </button>
            </div>

            <form onSubmit={handleResolveSubmit}>
              <div style={{ marginBottom: '12px' }}>
                <label
                  style={{
                    display: 'block',
                    fontSize: '13px',
                    fontWeight: 600,
                    marginBottom: '6px',
                  }}
                >
                  Trạng thái mới
                </label>
                <select
                  value={newStatus}
                  onChange={(e) =>
                    setNewStatus(e.target.value as AppointmentStatus)
                  }
                  style={{
                    width: '100%',
                    padding: '9px 12px',
                    borderRadius: '8px',
                    border: '1px solid #cbd5e1',
                  }}
                >
                  <option value="PENDING">Chờ xác nhận (PENDING)</option>
                  <option value="CONFIRMED">Đã xác nhận (CONFIRMED)</option>
                  <option value="COMPLETED">Hoàn thành (COMPLETED)</option>
                  <option value="NO_SHOW">Vắng mặt (NO_SHOW)</option>
                  <option value="CANCELLED">Đã hủy (CANCELLED)</option>
                  <option value="DECLINED">Đã từ chối (DECLINED)</option>
                </select>
              </div>

              <div style={{ marginBottom: '12px' }}>
                <label
                  style={{
                    display: 'block',
                    fontSize: '13px',
                    fontWeight: 600,
                    marginBottom: '6px',
                  }}
                >
                  Cộng / Trừ điểm uy tín (%)
                </label>
                <input
                  type="number"
                  min={-100}
                  max={100}
                  value={trustDelta}
                  onChange={(e) => setTrustDelta(Number(e.target.value))}
                  style={{
                    width: '100%',
                    padding: '9px 12px',
                    borderRadius: '8px',
                    border: '1px solid #cbd5e1',
                    boxSizing: 'border-box',
                  }}
                />
                <small style={{ color: '#64748b' }}>
                  Nhập số dương để hoàn/cộng điểm (VD: 15 hoặc 20), số âm để phạt thêm, 0 nếu giữ nguyên.
                </small>
              </div>

              <div style={{ marginBottom: '18px' }}>
                <label
                  style={{
                    display: 'block',
                    fontSize: '13px',
                    fontWeight: 600,
                    marginBottom: '6px',
                  }}
                >
                  Ghi chú xử lý của Admin
                </label>
                <textarea
                  rows={3}
                  placeholder="Nhập lý do điều chỉnh để lưu lịch sử đối soát..."
                  value={adminNote}
                  onChange={(e) => setAdminNote(e.target.value)}
                  style={{
                    width: '100%',
                    padding: '9px 12px',
                    borderRadius: '8px',
                    border: '1px solid #cbd5e1',
                    boxSizing: 'border-box',
                  }}
                />
              </div>

              <div
                style={{
                  display: 'flex',
                  justifyContent: 'flex-end',
                  gap: '10px',
                }}
              >
                <button
                  type="button"
                  className="button"
                  disabled={submitting}
                  onClick={() => setSelectedAppt(null)}
                  style={{ backgroundColor: '#e2e8f0', color: '#334155' }}
                >
                  Đóng
                </button>
                <button
                  type="submit"
                  className="button"
                  disabled={submitting}
                  style={{ backgroundColor: '#2563eb', color: '#fff' }}
                >
                  {submitting ? 'Đang lưu...' : 'Lưu thay đổi'}
                </button>
              </div>
            </form>
          </div>
        </div>
      )}
    </div>
  );
};