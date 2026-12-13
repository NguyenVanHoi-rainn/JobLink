import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { userService } from '../../services/userService';
import { User } from '../../types/user';

type ExtendedUser = User & {
  fullName?: string | null;
  phone?: string | null;
  reliabilityScore?: number | null;
  lockReason?: string | null;
  lockedUntil?: string | null;
  worker?: {
    fullName?: string | null;
    phone?: string | null;
    searchArea?: string | null;
    reliabilityScore?: number | null;
    _count?: { applications?: number };
  } | null;
  employer?: {
    companyName?: string | null;
    contactName?: string | null;
    phone?: string | null;
    verificationStatus?: string | null;
    _count?: { jobs?: number };
  } | null;
};

type SortOption = 'NEWEST' | 'OLDEST' | 'LOW_SCORE';

const LOCK_REASONS = [
  'Bùng kèo / Vắng mặt (No-show) nhiều lần',
  'Spam ứng tuyển hoặc đăng tin rác',
  'Thông tin hồ sơ / tin tuyển dụng sai sự thật',
  'Vi phạm quy tắc ứng xử trên hệ thống',
];

const roleLabels: Record<string, string> = {
  WORKER: 'Ứng viên',
  EMPLOYER: 'Nhà tuyển dụng',
  ADMIN: 'Quản trị viên',
};

export const UserListPage: React.FC = () => {
  const [users, setUsers] = useState<ExtendedUser[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  // Bộ lọc & phân trang
  const [search, setSearch] = useState('');
  const [roleFilter, setRoleFilter] = useState('ALL');
  const [statusFilter, setStatusFilter] = useState('ALL');
  const [sortBy, setSortBy] = useState<SortOption>('NEWEST');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);

  // Chọn hàng loạt & Modal
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [detailUser, setDetailUser] = useState<ExtendedUser | null>(null);
  const [lockModalUsers, setLockModalUsers] = useState<ExtendedUser[]>([]);
  const [lockReason, setLockReason] = useState(LOCK_REASONS[0]);
  const [lockDays, setLockDays] = useState<number | null>(7);
  const [unlockModalUsers, setUnlockModalUsers] = useState<ExtendedUser[]>([]);
  const [saving, setSaving] = useState(false);

  const showToast = useCallback((type: 'success' | 'error', text: string) => {
    setToast({ type, text });
  }, []);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const fetchUsers = useCallback(async () => {
    try {
      setLoading(true);
      setError(null);
      const data = await userService.getUsers();
      setUsers(data as ExtendedUser[]);
      setSelectedIds([]);
    } catch {
      setError('Không thể tải danh sách người dùng. Hãy thử tải lại.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void fetchUsers();
  }, [fetchUsers]);

  const getDisplayName = (user: ExtendedUser): string => {
    return (
      user.fullName ||
      user.worker?.fullName ||
      user.employer?.companyName ||
      user.employer?.contactName ||
      'Chưa cập nhật tên'
    );
  };

  const getPhone = (user: ExtendedUser): string => {
    return user.phone || user.worker?.phone || user.employer?.phone || '';
  };

  const getReliabilityScore = (user: ExtendedUser): number | null => {
    const score = user.reliabilityScore ?? user.worker?.reliabilityScore;
    return typeof score === 'number' ? score : null;
  };

  const filteredUsers = useMemo(() => {
    const term = search.trim().toLocaleLowerCase();
    const result = users.filter((user) => {
      const name = getDisplayName(user).toLocaleLowerCase();
      const phone = getPhone(user).toLocaleLowerCase();
      const matchesSearch =
        !term ||
        user.email.toLocaleLowerCase().includes(term) ||
        name.includes(term) ||
        phone.includes(term);

      return (
        matchesSearch &&
        (roleFilter === 'ALL' || user.role === roleFilter) &&
        (statusFilter === 'ALL' || user.status === statusFilter)
      );
    });

    return [...result].sort((a, b) => {
      if (sortBy === 'LOW_SCORE') {
        const sa = getReliabilityScore(a) ?? 999;
        const sb = getReliabilityScore(b) ?? 999;
        return sa - sb;
      }
      const ta = new Date(a.createdAt).getTime();
      const tb = new Date(b.createdAt).getTime();
      return sortBy === 'OLDEST' ? ta - tb : tb - ta;
    });
  }, [users, search, roleFilter, statusFilter, sortBy]);

  useEffect(() => {
    setPage(1);
  }, [search, roleFilter, statusFilter, sortBy, pageSize]);

  const totalPages = Math.max(1, Math.ceil(filteredUsers.length / pageSize));
  const paginatedUsers = useMemo(() => {
    const start = (page - 1) * pageSize;
    return filteredUsers.slice(start, start + pageSize);
  }, [filteredUsers, page, pageSize]);

  const selectableOnPage = paginatedUsers.filter((u) => u.role !== 'ADMIN');
  const isAllPageSelected =
    selectableOnPage.length > 0 &&
    selectableOnPage.every((u) => selectedIds.includes(u.id));

  const toggleSelectAllPage = () => {
    if (isAllPageSelected) {
      const pageIds = new Set(selectableOnPage.map((u) => u.id));
      setSelectedIds((prev) => prev.filter((id) => !pageIds.has(id)));
    } else {
      const merged = new Set([...selectedIds, ...selectableOnPage.map((u) => u.id)]);
      setSelectedIds(Array.from(merged));
    }
  };

  const toggleSelectOne = (id: string) => {
    setSelectedIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id],
    );
  };

  const openLockModal = (targets: ExtendedUser[]) => {
    const valid = targets.filter((u) => u.role !== 'ADMIN' && u.status !== 'LOCKED');
    if (valid.length === 0) {
      showToast('error', 'Không có tài khoản hợp lệ để khóa.');
      return;
    }
    setLockReason(LOCK_REASONS[0]);
    setLockDays(7);
    setLockModalUsers(valid);
  };

  const handleConfirmLock = async (e: React.FormEvent) => {
    e.preventDefault();
    if (lockModalUsers.length === 0 || !lockReason.trim()) return;

    try {
      setSaving(true);
      const lockFn = userService.lockUser as (
        id: string,
        payload?: { reason?: string; durationDays?: number | null },
      ) => Promise<unknown>;

      await Promise.all(
        lockModalUsers.map((u) =>
          lockFn(u.id, { reason: lockReason.trim(), durationDays: lockDays }),
        ),
      );

      showToast(
        'success',
        `Đã khóa ${lockModalUsers.length} tài khoản (${lockDays ? `${lockDays} ngày` : 'vĩnh viễn'}).`,
      );
      setLockModalUsers([]);
      setDetailUser(null);
      await fetchUsers();
    } catch {
      showToast('error', 'Không thể khóa tài khoản đã chọn.');
    } finally {
      setSaving(false);
    }
  };

  const handleConfirmUnlock = async () => {
    if (unlockModalUsers.length === 0) return;
    try {
      setSaving(true);
      await Promise.all(unlockModalUsers.map((u) => userService.unlockUser(u.id)));
      showToast('success', `Đã mở khóa ${unlockModalUsers.length} tài khoản.`);
      setUnlockModalUsers([]);
      setDetailUser(null);
      await fetchUsers();
    } catch {
      showToast('error', 'Không thể mở khóa tài khoản đã chọn.');
    } finally {
      setSaving(false);
    }
  };

  const handleExportCsv = () => {
    if (filteredUsers.length === 0) {
      showToast('error', 'Không có dữ liệu để xuất.');
      return;
    }
    const headers = ['STT', 'Họ tên / Đơn vị', 'Email', 'Số điện thoại', 'Vai trò', 'Điểm uy tín', 'Trạng thái', 'Ngày tạo'];
    const rows = filteredUsers.map((u, idx) => [
      idx + 1,
      getDisplayName(u),
      u.email,
      getPhone(u),
      roleLabels[u.role] ?? u.role,
      getReliabilityScore(u) ?? '',
      u.status === 'LOCKED' ? 'Đã khóa' : 'Hoạt động',
      new Date(u.createdAt).toLocaleDateString('vi-VN'),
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
    link.download = `joblink_users_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
    showToast('success', `Đã xuất ${filteredUsers.length} tài khoản ra file CSV.`);
  };

  const selectedUsersList = users.filter((u) => selectedIds.includes(u.id));

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">TÀI KHOẢN</p>
          <h1>Quản lý người dùng</h1>
          <p className="page-description">
            Tra cứu hồ sơ, theo dõi điểm uy tín và xử lý khóa/mở khóa tài khoản.
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            className="button button-secondary"
            onClick={handleExportCsv}
            disabled={loading || filteredUsers.length === 0}
          >
            Xuất CSV ({filteredUsers.length})
          </button>
          <button
            className="button button-secondary"
            onClick={() => void fetchUsers()}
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
          aria-label="Tìm người dùng"
          placeholder="Tìm theo tên, email hoặc SĐT..."
          value={search}
          onChange={(event) => setSearch(event.target.value)}
        />
        <select
          aria-label="Lọc vai trò"
          value={roleFilter}
          onChange={(event) => setRoleFilter(event.target.value)}
        >
          <option value="ALL">Tất cả vai trò</option>
          <option value="WORKER">Ứng viên (Worker)</option>
          <option value="EMPLOYER">Nhà tuyển dụng (Employer)</option>
          <option value="ADMIN">Admin</option>
        </select>
        <select
          aria-label="Lọc trạng thái"
          value={statusFilter}
          onChange={(event) => setStatusFilter(event.target.value)}
        >
          <option value="ALL">Tất cả trạng thái</option>
          <option value="ACTIVE">Đang hoạt động</option>
          <option value="LOCKED">Đã khóa</option>
        </select>
        <select
          aria-label="Sắp xếp"
          value={sortBy}
          onChange={(event) => setSortBy(event.target.value as SortOption)}
        >
          <option value="NEWEST">Mới tạo nhất</option>
          <option value="OLDEST">Cũ nhất</option>
          <option value="LOW_SCORE">Điểm uy tín thấp nhất</option>
        </select>
        <span className="result-count">
          {loading && users.length === 0 ? 'Đang tải...' : `${filteredUsers.length} tài khoản`}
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
            Đã chọn {selectedIds.length} tài khoản
          </strong>
          <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
            <button
              className="button button-danger"
              onClick={() => openLockModal(selectedUsersList)}
            >
              Khóa hàng loạt
            </button>
            <button
              className="button button-success"
              onClick={() => {
                const locked = selectedUsersList.filter((u) => u.status === 'LOCKED');
                if (locked.length === 0) {
                  showToast('error', 'Không có tài khoản bị khóa trong mục đã chọn.');
                  return;
                }
                setUnlockModalUsers(locked);
              }}
            >
              Mở khóa hàng loạt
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
      {loading && users.length === 0 && (
        <div className="state-message">Đang tải danh sách người dùng...</div>
      )}

      {!loading && !error && filteredUsers.length === 0 && (
        <div className="state-message">
          {users.length === 0
            ? 'Chưa có tài khoản người dùng.'
            : 'Không tìm thấy người dùng phù hợp.'}
        </div>
      )}

      {paginatedUsers.length > 0 && (
        <div className="table-card">
          <div className="table-scroll">
            <table className="admin-table">
              <thead>
                <tr>
                  <th style={{ width: '36px' }}>
                    <input
                      type="checkbox"
                      aria-label="Chọn tất cả trang này"
                      checked={isAllPageSelected}
                      onChange={toggleSelectAllPage}
                    />
                  </th>
                  <th>Người dùng</th>
                  <th>Số điện thoại</th>
                  <th>Vai trò</th>
                  <th>Uy tín</th>
                  <th>Trạng thái</th>
                  <th>Ngày tạo</th>
                  <th>Hành động</th>
                </tr>
              </thead>
              <tbody>
                {paginatedUsers.map((user) => {
                  const isLocked = user.status === 'LOCKED';
                  const score = getReliabilityScore(user);
                  const phone = getPhone(user);

                  return (
                    <tr key={user.id}>
                      <td>
                        {user.role !== 'ADMIN' && (
                          <input
                            type="checkbox"
                            aria-label={`Chọn ${user.email}`}
                            checked={selectedIds.includes(user.id)}
                            onChange={() => toggleSelectOne(user.id)}
                          />
                        )}
                      </td>
                      <td>
                        <div className="cell-primary">{getDisplayName(user)}</div>
                        <div className="cell-secondary">{user.email}</div>
                      </td>
                      <td>{phone || '—'}</td>
                      <td>{roleLabels[user.role] ?? user.role}</td>
                      <td>
                        {score !== null ? (
                          <span
                            style={{
                              fontWeight: 700,
                              color: score < 60 ? '#dc2626' : score < 80 ? '#d97706' : '#16a34a',
                            }}
                          >
                            {score}/100
                          </span>
                        ) : (
                          '—'
                        )}
                      </td>
                      <td>
                        <span
                          className={`status-badge ${
                            isLocked ? 'status-danger' : 'status-success'
                          }`}
                        >
                          {isLocked ? 'Đã khóa' : 'Hoạt động'}
                        </span>
                      </td>
                      <td>{new Date(user.createdAt).toLocaleDateString('vi-VN')}</td>
                      <td className="action-cell">
                        <button
                          className="button button-secondary"
                          onClick={() => setDetailUser(user)}
                        >
                          Chi tiết
                        </button>
                        {user.role !== 'ADMIN' &&
                          (isLocked ? (
                            <button
                              className="button button-success"
                              onClick={() => setUnlockModalUsers([user])}
                            >
                              Mở khóa
                            </button>
                          ) : (
                            <button
                              className="button button-danger"
                              onClick={() => openLockModal([user])}
                            >
                              Khóa
                            </button>
                          ))}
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
              {Math.min(page * pageSize, filteredUsers.length)} trên tổng{' '}
              <strong>{filteredUsers.length}</strong> tài khoản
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

      {/* Modal Chi tiết tài khoản */}
      {detailUser && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="user-detail-title"
          >
            <h2 id="user-detail-title">Chi tiết tài khoản</h2>
            <dl className="employer-details">
              <div>
                <dt>Tên hiển thị</dt>
                <dd>{getDisplayName(detailUser)}</dd>
              </div>
              <div>
                <dt>Email</dt>
                <dd>{detailUser.email}</dd>
              </div>
              <div>
                <dt>Số điện thoại</dt>
                <dd>{getPhone(detailUser) || 'Chưa cập nhật'}</dd>
              </div>
              <div>
                <dt>Vai trò</dt>
                <dd>{roleLabels[detailUser.role] ?? detailUser.role}</dd>
              </div>
              <div>
                <dt>Trạng thái</dt>
                <dd>{detailUser.status === 'LOCKED' ? 'Đã khóa' : 'Đang hoạt động'}</dd>
              </div>
              {getReliabilityScore(detailUser) !== null && (
                <div>
                  <dt>Điểm uy tín</dt>
                  <dd>{getReliabilityScore(detailUser)} / 100 điểm</dd>
                </div>
              )}
              {detailUser.worker && (
                <>
                  <div>
                    <dt>Khu vực tìm việc</dt>
                    <dd>{detailUser.worker.searchArea || 'Chưa cập nhật'}</dd>
                  </div>
                  {detailUser.worker._count?.applications !== undefined && (
                    <div>
                      <dt>Lượt ứng tuyển</dt>
                      <dd>{detailUser.worker._count.applications} đơn</dd>
                    </div>
                  )}
                </>
              )}
              {detailUser.employer && (
                <>
                  <div>
                    <dt>Xác minh NTD</dt>
                    <dd>{detailUser.employer.verificationStatus || 'Chưa xác minh'}</dd>
                  </div>
                  {detailUser.employer._count?.jobs !== undefined && (
                    <div>
                      <dt>Số tin đã đăng</dt>
                      <dd>{detailUser.employer._count.jobs} tin</dd>
                    </div>
                  )}
                </>
              )}
              <div>
                <dt>Ngày tham gia</dt>
                <dd>{new Date(detailUser.createdAt).toLocaleString('vi-VN')}</dd>
              </div>
            </dl>

            {detailUser.lockReason && (
              <p className="rejection-reason">
                <strong>Lý do khóa gần nhất:</strong> {detailUser.lockReason}
              </p>
            )}

            <div className="card-actions">
              <button
                className="button button-secondary"
                onClick={() => setDetailUser(null)}
              >
                Đóng
              </button>
              {detailUser.role !== 'ADMIN' &&
                (detailUser.status === 'LOCKED' ? (
                  <button
                    className="button button-success"
                    onClick={() => setUnlockModalUsers([detailUser])}
                  >
                    Mở khóa tài khoản
                  </button>
                ) : (
                  <button
                    className="button button-danger"
                    onClick={() => openLockModal([detailUser])}
                  >
                    Khóa tài khoản
                  </button>
                ))}
            </div>
          </section>
        </div>
      )}

      {/* Modal Khóa tài khoản */}
      {lockModalUsers.length > 0 && (
        <div className="modal-backdrop" role="presentation">
          <form
            className="reject-modal"
            onSubmit={handleConfirmLock}
            role="dialog"
            aria-modal="true"
            aria-labelledby="lock-user-title"
          >
            <h2 id="lock-user-title">
              Khóa {lockModalUsers.length === 1 ? lockModalUsers[0].email : `${lockModalUsers.length} tài khoản`}
            </h2>
            <p>Chọn thời hạn và lý do khóa để lưu nhật ký kiểm duyệt.</p>

            <div style={{ marginBottom: '12px' }}>
              <label style={{ display: 'block', fontWeight: 600, marginBottom: '6px', fontSize: '13px' }}>
                Thời hạn khóa
              </label>
              <select
                value={lockDays ?? 'PERMANENT'}
                onChange={(e) =>
                  setLockDays(e.target.value === 'PERMANENT' ? null : Number(e.target.value))
                }
                style={{ width: '100%', padding: '8px 10px', borderRadius: '8px', border: '1px solid #cbd5e1' }}
              >
                <option value={7}>Khóa tạm thời 7 ngày</option>
                <option value={30}>Khóa tạm thời 30 ngày</option>
                <option value="PERMANENT">Khóa vĩnh viễn</option>
              </select>
            </div>

            <div style={{ display: 'flex', gap: '6px', flexWrap: 'wrap', marginBottom: '10px' }}>
              {LOCK_REASONS.map((preset) => (
                <button
                  key={preset}
                  type="button"
                  onClick={() => setLockReason(preset)}
                  style={{
                    fontSize: '12px',
                    padding: '4px 10px',
                    borderRadius: '999px',
                    border: '1px solid #cbd5e1',
                    background: lockReason === preset ? '#fee2e2' : '#f8fafc',
                    color: lockReason === preset ? '#b91c1c' : '#334155',
                    cursor: 'pointer',
                  }}
                >
                  {preset}
                </button>
              ))}
            </div>

            <textarea
              value={lockReason}
              onChange={(e) => setLockReason(e.target.value)}
              placeholder="Nhập lý do khóa tài khoản..."
              required
              minLength={3}
              rows={3}
            />

            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={saving}
                onClick={() => setLockModalUsers([])}
              >
                Hủy
              </button>
              <button
                type="submit"
                className="button button-danger"
                disabled={saving || !lockReason.trim()}
              >
                {saving ? 'Đang xử lý...' : 'Xác nhận khóa'}
              </button>
            </div>
          </form>
        </div>
      )}

      {/* Modal Mở khóa tài khoản */}
      {unlockModalUsers.length > 0 && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="unlock-user-title"
          >
            <h2 id="unlock-user-title">Xác nhận mở khóa</h2>
            <p>
              Bạn có chắc chắn muốn mở khóa cho{' '}
              <strong>
                {unlockModalUsers.length === 1
                  ? unlockModalUsers[0].email
                  : `${unlockModalUsers.length} tài khoản đã chọn`}
              </strong>
              ? Người dùng sẽ có thể đăng nhập lại ngay lập tức.
            </p>
            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={saving}
                onClick={() => setUnlockModalUsers([])}
              >
                Hủy
              </button>
              <button
                type="button"
                className="button button-success"
                disabled={saving}
                onClick={() => void handleConfirmUnlock()}
              >
                {saving ? 'Đang mở khóa...' : 'Xác nhận mở khóa'}
              </button>
            </div>
          </section>
        </div>
      )}
    </section>
  );
};