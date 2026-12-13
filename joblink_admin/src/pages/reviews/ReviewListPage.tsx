import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { AdminEmployerReview, reviewService } from '../../services/reviewService';

type ExtendedReview = AdminEmployerReview & {
  createdAt?: string | null;
};

type ReviewSort = 'NEWEST' | 'LOW_RATING';

export const ReviewListPage: React.FC = () => {
  const [reviews, setReviews] = useState<ExtendedReview[]>([]);
  const [loading, setLoading] = useState(true);
  const [searchInput, setSearchInput] = useState('');
  const [debouncedKeyword, setDebouncedKeyword] = useState('');
  const [ratingFilter, setRatingFilter] = useState<number>(0);
  const [statusFilter, setStatusFilter] = useState<'ALL' | 'VISIBLE' | 'HIDDEN'>('ALL');
  const [sortBy, setSortBy] = useState<ReviewSort>('NEWEST');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);

  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);
  const [selectedIds, setSelectedIds] = useState<string[]>([]);
  const [deleteTarget, setDeleteTarget] = useState<ExtendedReview | null>(null);
  const [processing, setProcessing] = useState(false);

  // Debounce từ khóa tìm kiếm 350ms để tránh gọi API liên tục khi gõ
  useEffect(() => {
    const timer = window.setTimeout(() => {
      setDebouncedKeyword(searchInput.trim());
    }, 350);
    return () => window.clearTimeout(timer);
  }, [searchInput]);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const loadReviews = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const data = await reviewService.getReviews({
        keyword: debouncedKeyword,
        rating: ratingFilter > 0 ? ratingFilter : undefined,
        status: statusFilter,
      });
      setReviews(data as ExtendedReview[]);
      setSelectedIds([]);
    } catch (err: unknown) {
      const apiMessage = (
        err as { response?: { data?: { message?: string | string[] } } }
      )?.response?.data?.message;
      const detail = Array.isArray(apiMessage) ? apiMessage.join(', ') : apiMessage;
      setError(detail || 'Không thể tải danh sách đánh giá nhà tuyển dụng.');
    } finally {
      setLoading(false);
    }
  }, [debouncedKeyword, ratingFilter, statusFilter]);

  useEffect(() => {
    void loadReviews();
  }, [loadReviews]);

  const sortedReviews = useMemo(() => {
    return [...reviews].sort((a, b) => {
      if (sortBy === 'LOW_RATING') {
        return a.rating - b.rating;
      }
      if (a.createdAt && b.createdAt) {
        return new Date(b.createdAt).getTime() - new Date(a.createdAt).getTime();
      }
      return 0;
    });
  }, [reviews, sortBy]);

  useEffect(() => {
    setPage(1);
  }, [debouncedKeyword, ratingFilter, statusFilter, sortBy, pageSize]);

  const totalPages = Math.max(1, Math.ceil(sortedReviews.length / pageSize));
  const paginatedReviews = useMemo(() => {
    const start = (page - 1) * pageSize;
    return sortedReviews.slice(start, start + pageSize);
  }, [sortedReviews, page, pageSize]);

  // Thống kê nhanh
  const summary = useMemo(() => {
    if (reviews.length === 0) {
      return { avg: '0.0', lowCount: 0, hiddenCount: 0 };
    }
    const sum = reviews.reduce((acc, r) => acc + r.rating, 0);
    const lowCount = reviews.filter((r) => r.rating <= 2).length;
    const hiddenCount = reviews.filter((r) => r.isHidden).length;
    return {
      avg: (sum / reviews.length).toFixed(1),
      lowCount,
      hiddenCount,
    };
  }, [reviews]);

  const isAllPageSelected =
    paginatedReviews.length > 0 &&
    paginatedReviews.every((r) => selectedIds.includes(r.id));

  const toggleSelectAllPage = () => {
    if (isAllPageSelected) {
      const pageIds = new Set(paginatedReviews.map((r) => r.id));
      setSelectedIds((prev) => prev.filter((id) => !pageIds.has(id)));
    } else {
      const merged = new Set([...selectedIds, ...paginatedReviews.map((r) => r.id)]);
      setSelectedIds(Array.from(merged));
    }
  };

  const toggleSelectOne = (id: string) => {
    setSelectedIds((prev) =>
      prev.includes(id) ? prev.filter((item) => item !== id) : [...prev, id],
    );
  };

  const handleToggleHide = async (review: ExtendedReview) => {
    try {
      setProcessing(true);
      await reviewService.toggleVisibility(review.id, !review.isHidden);
      setToast({
        type: 'success',
        text: review.isHidden ? 'Đã hiển thị lại đánh giá.' : 'Đã ẩn đánh giá vi phạm.',
      });
      await loadReviews();
    } catch {
      setToast({ type: 'error', text: 'Không thể cập nhật trạng thái hiển thị đánh giá.' });
    } finally {
      setProcessing(false);
    }
  };

  const handleBulkVisibility = async (hide: boolean) => {
    const targets = reviews.filter(
      (r) => selectedIds.includes(r.id) && r.isHidden !== hide,
    );
    if (targets.length === 0) {
      setToast({
        type: 'error',
        text: hide
          ? 'Các đánh giá đã chọn đều đang ở trạng thái ẩn.'
          : 'Các đánh giá đã chọn đều đang hiển thị.',
      });
      return;
    }

    try {
      setProcessing(true);
      await Promise.all(targets.map((r) => reviewService.toggleVisibility(r.id, hide)));
      setToast({
        type: 'success',
        text: hide
          ? `Đã ẩn ${targets.length} đánh giá.`
          : `Đã hiển thị lại ${targets.length} đánh giá.`,
      });
      await loadReviews();
    } catch {
      setToast({ type: 'error', text: 'Thao tác hàng loạt thất bại.' });
    } finally {
      setProcessing(false);
    }
  };

  const handleConfirmDelete = async () => {
    if (!deleteTarget) return;
    try {
      setProcessing(true);
      await reviewService.deleteReview(deleteTarget.id);
      setToast({
        type: 'success',
        text: 'Đã xóa đánh giá và cập nhật lại điểm trung bình của nhà tuyển dụng.',
      });
      setDeleteTarget(null);
      await loadReviews();
    } catch {
      setToast({ type: 'error', text: 'Không thể xóa đánh giá này.' });
    } finally {
      setProcessing(false);
    }
  };

  const handleExportCsv = () => {
    if (sortedReviews.length === 0) return;
    const headers = ['STT', 'Nhà tuyển dụng', 'Tin tuyển dụng', 'Ứng viên', 'Email', 'Số sao', 'Nhận xét', 'Trạng thái', 'Ngày đánh giá'];
    const rows = sortedReviews.map((r, idx) => [
      idx + 1,
      r.employerName,
      r.jobTitle || '',
      r.workerName,
      r.workerEmail || '',
      r.rating,
      r.comment || '',
      r.isHidden ? 'Đã ẩn' : 'Hiển thị',
      r.createdAt ? new Date(r.createdAt).toLocaleDateString('vi-VN') : '',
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
    link.download = `joblink_reviews_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
    setToast({ type: 'success', text: `Đã xuất ${sortedReviews.length} đánh giá ra file CSV.` });
  };

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">CHẤT LƯỢNG DỊCH VỤ</p>
          <h1>Kiểm duyệt Đánh giá Nhà tuyển dụng</h1>
          <p className="page-description">
            Giám sát phản hồi 2 chiều sau ca làm, xử lý bình luận spam hoặc công kích sai sự thật.
          </p>
        </div>
        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            className="button button-secondary"
            onClick={handleExportCsv}
            disabled={loading || sortedReviews.length === 0}
          >
            Xuất CSV ({sortedReviews.length})
          </button>
          <button
            className="button button-secondary"
            onClick={() => void loadReviews()}
            disabled={loading}
          >
            {loading ? 'Đang tải...' : 'Làm mới'}
          </button>
        </div>
      </div>

      {/* Thống kê nhanh */}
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
          Điểm trung bình: <strong style={{ color: '#d97706' }}>{summary.avg} / 5 ★</strong>
        </span>
        <span>•</span>
        <span>
          Đánh giá tiêu cực (1–2★):{' '}
          <strong style={{ color: summary.lowCount > 0 ? '#dc2626' : '#334155' }}>
            {summary.lowCount}
          </strong>
        </span>
        <span>•</span>
        <span>
          Đang ẩn: <strong>{summary.hiddenCount}</strong>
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

      {/* Bộ lọc */}
      <div className="filter-bar">
        <input
          aria-label="Tìm đánh giá"
          placeholder="Tìm theo tên công ty, ứng viên, nội dung..."
          value={searchInput}
          onChange={(e) => setSearchInput(e.target.value)}
        />

        <select
          aria-label="Lọc số sao"
          value={ratingFilter}
          onChange={(e) => setRatingFilter(Number(e.target.value))}
        >
          <option value={0}>Tất cả số sao</option>
          <option value={5}>5 sao</option>
          <option value={4}>4 sao</option>
          <option value={3}>3 sao</option>
          <option value={2}>2 sao</option>
          <option value={1}>1 sao</option>
        </select>

        <select
          aria-label="Lọc trạng thái hiển thị"
          value={statusFilter}
          onChange={(e) =>
            setStatusFilter(e.target.value as 'ALL' | 'VISIBLE' | 'HIDDEN')
          }
        >
          <option value="ALL">Tất cả trạng thái</option>
          <option value="VISIBLE">Đang hiển thị</option>
          <option value="HIDDEN">Đã ẩn</option>
        </select>

        <select
          aria-label="Sắp xếp đánh giá"
          value={sortBy}
          onChange={(e) => setSortBy(e.target.value as ReviewSort)}
        >
          <option value="NEWEST">Mới nhất trước</option>
          <option value="LOW_RATING">Sao thấp nhất trước</option>
        </select>

        <span className="result-count">
          {loading ? 'Đang tải...' : `${sortedReviews.length} đánh giá`}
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
            Đã chọn {selectedIds.length} đánh giá
          </strong>
          <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
            <button
              className="button button-danger"
              disabled={processing}
              onClick={() => void handleBulkVisibility(true)}
            >
              Ẩn hàng loạt
            </button>
            <button
              className="button button-success"
              disabled={processing}
              onClick={() => void handleBulkVisibility(false)}
            >
              Hiện lại hàng loạt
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

      {loading ? (
        <div className="state-message">Đang tải danh sách đánh giá...</div>
      ) : paginatedReviews.length === 0 ? (
        <div className="state-message">Chưa có đánh giá nào phù hợp.</div>
      ) : (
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
                  <th>Nhà tuyển dụng</th>
                  <th>Ứng viên</th>
                  <th>Đánh giá</th>
                  <th>Ngày gửi</th>
                  <th>Trạng thái</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {paginatedReviews.map((review) => (
                  <tr key={review.id}>
                    <td>
                      <input
                        type="checkbox"
                        aria-label={`Chọn đánh giá của ${review.workerName}`}
                        checked={selectedIds.includes(review.id)}
                        onChange={() => toggleSelectOne(review.id)}
                      />
                    </td>
                    <td>
                      <div className="cell-primary">{review.employerName}</div>
                      {review.jobTitle && (
                        <div className="cell-secondary">Tin: {review.jobTitle}</div>
                      )}
                    </td>
                    <td>
                      <div className="cell-primary">{review.workerName}</div>
                      {review.workerEmail && (
                        <div className="cell-secondary">{review.workerEmail}</div>
                      )}
                    </td>
                    <td style={{ maxWidth: '340px' }}>
                      <div
                        style={{
                          color: review.rating <= 2 ? '#dc2626' : '#f59e0b',
                          fontWeight: 700,
                        }}
                      >
                        {'★'.repeat(review.rating)}
                        {'☆'.repeat(5 - review.rating)} ({review.rating}/5)
                      </div>
                      <div style={{ marginTop: '4px', color: '#334155', fontSize: '13.5px' }}>
                        {review.comment || <em>(Không có nhận xét)</em>}
                      </div>
                    </td>
                    <td>
                      {review.createdAt
                        ? new Date(review.createdAt).toLocaleDateString('vi-VN')
                        : '—'}
                    </td>
                    <td>
                      <span
                        className={`status-badge ${
                          review.isHidden ? 'status-danger' : 'status-success'
                        }`}
                      >
                        {review.isHidden ? 'Đã ẩn' : 'Hiển thị'}
                      </span>
                    </td>
                    <td className="action-cell">
                      <button
                        type="button"
                        className="button button-secondary"
                        disabled={processing}
                        onClick={() => void handleToggleHide(review)}
                      >
                        {review.isHidden ? 'Hiện lại' : 'Ẩn'}
                      </button>
                      <button
                        type="button"
                        className="button button-danger"
                        disabled={processing}
                        onClick={() => setDeleteTarget(review)}
                      >
                        Xóa
                      </button>
                    </td>
                  </tr>
                ))}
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
              {Math.min(page * pageSize, sortedReviews.length)} trên tổng{' '}
              <strong>{sortedReviews.length}</strong> đánh giá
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

      {/* Modal xác nhận xóa */}
      {deleteTarget && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="delete-review-title"
          >
            <h2 id="delete-review-title">Xóa vĩnh viễn đánh giá</h2>
            <p>
              Bạn có chắc chắn muốn xóa đánh giá <strong>{deleteTarget.rating}★</strong> của{' '}
              <strong>{deleteTarget.workerName}</strong> dành cho{' '}
              <strong>{deleteTarget.employerName}</strong>? Điểm trung bình của nhà tuyển dụng
              sẽ được tính toán lại.
            </p>
            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={processing}
                onClick={() => setDeleteTarget(null)}
              >
                Hủy
              </button>
              <button
                type="button"
                className="button button-danger"
                disabled={processing}
                onClick={() => void handleConfirmDelete()}
              >
                {processing ? 'Đang xóa...' : 'Xác nhận xóa'}
              </button>
            </div>
          </section>
        </div>
      )}
    </section>
  );
};