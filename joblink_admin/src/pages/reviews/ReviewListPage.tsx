import React, { useCallback, useEffect, useState } from 'react';
import { AdminEmployerReview, reviewService } from '../../services/reviewService';

export const ReviewListPage: React.FC = () => {
  const [reviews, setReviews] = useState<AdminEmployerReview[]>([]);
  const [loading, setLoading] = useState(true);
  const [keyword, setKeyword] = useState('');
  const [ratingFilter, setRatingFilter] = useState<number>(0);
  const [statusFilter, setStatusFilter] = useState<'ALL' | 'VISIBLE' | 'HIDDEN'>('ALL');
  const [error, setError] = useState<string | null>(null);

  const loadReviews = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const data = await reviewService.getReviews({
        keyword,
        rating: ratingFilter > 0 ? ratingFilter : undefined,
        status: statusFilter,
      });
      setReviews(data);
    } catch (err: unknown) {
      const apiMessage = (
        err as { response?: { data?: { message?: string | string[] } } }
      )?.response?.data?.message;
      const detail = Array.isArray(apiMessage) ? apiMessage.join(', ') : apiMessage;
      setError(detail || 'Không thể tải danh sách đánh giá nhà tuyển dụng.');
    } finally {
      setLoading(false);
    }
  }, [keyword, ratingFilter, statusFilter]);

  useEffect(() => {
    loadReviews();
  }, [loadReviews]);

  const handleToggleHide = async (review: AdminEmployerReview) => {
    try {
      await reviewService.toggleVisibility(review.id, !review.isHidden);
      await loadReviews();
    } catch {
      alert('Không thể cập nhật trạng thái hiển thị đánh giá.');
    }
  };

  const handleDelete = async (review: AdminEmployerReview) => {
    if (!window.confirm('Xóa vĩnh viễn đánh giá này? Điểm trung bình của NTD sẽ được tính lại.')) {
      return;
    }
    try {
      await reviewService.deleteReview(review.id);
      await loadReviews();
    } catch {
      alert('Không thể xóa đánh giá.');
    }
  };

  return (
    <div style={{ padding: '24px' }}>
      <div style={{ marginBottom: '20px' }}>
        <h2 style={{ margin: 0, fontSize: '22px', fontWeight: 700 }}>
          ⭐ Kiểm duyệt Đánh giá Nhà tuyển dụng
        </h2>
        <p style={{ margin: '4px 0 0', color: '#64748b', fontSize: '14px' }}>
          Giám sát đánh giá từ ứng viên, ẩn bình luận spam hoặc công kích sai sự thật.
        </p>
      </div>

      {/* Bộ lọc */}
      <div
        style={{
          display: 'flex',
          gap: '12px',
          marginBottom: '18px',
          flexWrap: 'wrap',
        }}
      >
        <input
          type="text"
          placeholder="Tìm theo tên công ty, ứng viên, nội dung..."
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
          value={ratingFilter}
          onChange={(e) => setRatingFilter(Number(e.target.value))}
          style={{
            padding: '9px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        >
          <option value={0}>Tất cả số sao</option>
          <option value={5}>5 sao</option>
          <option value={4}>4 sao</option>
          <option value={3}>3 sao</option>
          <option value={2}>2 sao</option>
          <option value={1}>1 sao</option>
        </select>

        <select
          value={statusFilter}
          onChange={(e) =>
            setStatusFilter(e.target.value as 'ALL' | 'VISIBLE' | 'HIDDEN')
          }
          style={{
            padding: '9px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        >
          <option value="ALL">Tất cả trạng thái</option>
          <option value="VISIBLE">Đang hiển thị</option>
          <option value="HIDDEN">Đã ẩn</option>
        </select>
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
        <p>Đang tải danh sách đánh giá...</p>
      ) : (
        <div
          style={{
            background: '#fff',
            borderRadius: '12px',
            border: '1px solid #e2e8f0',
            overflow: 'hidden',
          }}
        >
          <table style={{ width: '100%', borderCollapse: 'collapse' }}>
            <thead>
              <tr style={{ background: '#f8fafc', textAlign: 'left' }}>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Nhà tuyển dụng
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Ứng viên
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Đánh giá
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
              {reviews.length === 0 ? (
                <tr>
                  <td colSpan={5} style={{ padding: '24px', textAlign: 'center', color: '#64748b' }}>
                    Chưa có đánh giá nào phù hợp.
                  </td>
                </tr>
              ) : (
                reviews.map((review) => (
                  <tr key={review.id} style={{ borderBottom: '1px solid #f1f5f9' }}>
                    <td style={{ padding: '12px 16px', fontWeight: 600 }}>
                      {review.employerName}
                      {review.jobTitle && (
                        <div style={{ fontSize: '12px', color: '#64748b', fontWeight: 400 }}>
                          Tin: {review.jobTitle}
                        </div>
                      )}
                    </td>
                    <td style={{ padding: '12px 16px' }}>
                      <div>{review.workerName}</div>
                      {review.workerEmail && (
                        <div style={{ fontSize: '12px', color: '#64748b' }}>
                          {review.workerEmail}
                        </div>
                      )}
                    </td>
                    <td style={{ padding: '12px 16px', maxWidth: '340px' }}>
                      <div style={{ color: '#f59e0b', fontWeight: 700 }}>
                        {'★'.repeat(review.rating)}
                        {'☆'.repeat(5 - review.rating)} ({review.rating}/5)
                      </div>
                      <div style={{ marginTop: '4px', color: '#334155', fontSize: '13.5px' }}>
                        {review.comment || <em>(Không có nhận xét)</em>}
                      </div>
                    </td>
                    <td style={{ padding: '12px 16px' }}>
                      <span
                        style={{
                          padding: '4px 10px',
                          borderRadius: '999px',
                          fontSize: '12px',
                          fontWeight: 600,
                          backgroundColor: review.isHidden ? '#fee2e2' : '#dcfce7',
                          color: review.isHidden ? '#b91c1c' : '#15803d',
                        }}
                      >
                        {review.isHidden ? 'Đã ẩn' : 'Hiển thị'}
                      </span>
                    </td>
                    <td style={{ padding: '12px 16px', textAlign: 'right' }}>
                      <button
                        type="button"
                        className="button"
                        onClick={() => handleToggleHide(review)}
                        style={{
                          marginRight: '8px',
                          backgroundColor: '#f1f5f9',
                          color: '#1e293b',
                        }}
                      >
                        {review.isHidden ? 'Hiện lại' : 'Ẩn'}
                      </button>
                      <button
                        type="button"
                        className="button button-danger"
                        onClick={() => handleDelete(review)}
                      >
                        Xóa
                      </button>
                    </td>
                  </tr>
                ))
              )}
            </tbody>
          </table>
        </div>
      )}
    </div>
  );
};