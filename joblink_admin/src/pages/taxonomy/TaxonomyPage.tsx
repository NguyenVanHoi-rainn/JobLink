import React, { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { taxonomyService, TaxonomyItem } from '../../services/taxonomyService';

type TabType = 'CATEGORIES' | 'SKILLS';
type UsageFilter = 'ALL' | 'IN_USE' | 'UNUSED';
type SortOption = 'NAME_ASC' | 'POPULAR' | 'LEAST_USED';

type ExtendedTaxonomyItem = TaxonomyItem & {
  isActive?: boolean;
  isHidden?: boolean;
};

export const TaxonomyPage: React.FC = () => {
  const [activeTab, setActiveTab] = useState<TabType>('CATEGORIES');
  const [categories, setCategories] = useState<ExtendedTaxonomyItem[]>([]);
  const [skills, setSkills] = useState<ExtendedTaxonomyItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ type: 'success' | 'error'; text: string } | null>(null);

  // Bộ lọc & phân trang
  const [keyword, setKeyword] = useState('');
  const [usageFilter, setUsageFilter] = useState<UsageFilter>('ALL');
  const [sortBy, setSortBy] = useState<SortOption>('POPULAR');
  const [page, setPage] = useState(1);
  const [pageSize, setPageSize] = useState(15);

  // Form thêm / sửa & Modal xóa
  const [editingItem, setEditingItem] = useState<ExtendedTaxonomyItem | null>(null);
  const [nameInput, setNameInput] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [deleteTarget, setDeleteTarget] = useState<ExtendedTaxonomyItem | null>(null);
  const inputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    if (!toast) return;
    const timer = window.setTimeout(() => setToast(null), 3500);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [catList, skillList] = await Promise.all([
        taxonomyService.getCategories(),
        taxonomyService.getSkills(),
      ]);
      setCategories(catList as ExtendedTaxonomyItem[]);
      setSkills(skillList as ExtendedTaxonomyItem[]);
    } catch {
      setError('Không thể tải dữ liệu danh mục. Hãy thử tải lại.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  const currentList = activeTab === 'CATEGORIES' ? categories : skills;

  const getTotalUsage = (item: ExtendedTaxonomyItem): number => {
    return (item.jobCount ?? 0) + (item.workerCount ?? 0);
  };

  const isItemHidden = (item: ExtendedTaxonomyItem): boolean => {
    if (typeof item.isHidden === 'boolean') return item.isHidden;
    if (typeof item.isActive === 'boolean') return !item.isActive;
    return false;
  };

  const filteredList = useMemo(() => {
    const q = keyword.trim().toLocaleLowerCase();
    const list = currentList.filter((item) => {
      const matchesKeyword = !q || item.name.toLocaleLowerCase().includes(q);
      const usage = getTotalUsage(item);
      const matchesUsage =
        usageFilter === 'ALL' ||
        (usageFilter === 'IN_USE' && usage > 0) ||
        (usageFilter === 'UNUSED' && usage === 0);
      return matchesKeyword && matchesUsage;
    });

    return [...list].sort((a, b) => {
      if (sortBy === 'POPULAR') {
        return getTotalUsage(b) - getTotalUsage(a);
      }
      if (sortBy === 'LEAST_USED') {
        return getTotalUsage(a) - getTotalUsage(b);
      }
      return a.name.localeCompare(b.name, 'vi');
    });
  }, [currentList, keyword, usageFilter, sortBy]);

  useEffect(() => {
    setPage(1);
  }, [activeTab, keyword, usageFilter, sortBy, pageSize]);

  const totalPages = Math.max(1, Math.ceil(filteredList.length / pageSize));
  const paginatedList = useMemo(() => {
    const start = (page - 1) * pageSize;
    return filteredList.slice(start, start + pageSize);
  }, [filteredList, page, pageSize]);

  const resetForm = () => {
    setEditingItem(null);
    setNameInput('');
  };

  const handleEditClick = (item: ExtendedTaxonomyItem) => {
    setEditingItem(item);
    setNameInput(item.name);
    inputRef.current?.focus();
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    const cleanName = nameInput.trim();
    if (!cleanName || submitting) return;

    const duplicate = currentList.some(
      (item) =>
        item.id !== editingItem?.id &&
        item.name.trim().toLocaleLowerCase() === cleanName.toLocaleLowerCase(),
    );
    if (duplicate) {
      setToast({
        type: 'error',
        text: `Tên "${cleanName}" đã tồn tại trong danh sách.`,
      });
      return;
    }

    setSubmitting(true);
    try {
      const payload = { name: cleanName };
      const label = activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng';

      if (activeTab === 'CATEGORIES') {
        if (editingItem) {
          await taxonomyService.updateCategory(editingItem.id, payload);
        } else {
          await taxonomyService.createCategory(payload);
        }
      } else {
        if (editingItem) {
          await taxonomyService.updateSkill(editingItem.id, payload);
        } else {
          await taxonomyService.createSkill(payload);
        }
      }

      setToast({
        type: 'success',
        text: editingItem
          ? `Đã cập nhật ${label} "${cleanName}".`
          : `Đã thêm ${label} "${cleanName}".`,
      });
      resetForm();
      await loadData();
    } catch (err: unknown) {
      const message =
        (err as { response?: { data?: { message?: string | string[] } } })?.response?.data
          ?.message || 'Thao tác thất bại. Vui lòng thử lại.';
      setToast({
        type: 'error',
        text: Array.isArray(message) ? message.join(', ') : message,
      });
    } finally {
      setSubmitting(false);
    }
  };

  const handleToggleVisibility = async (item: ExtendedTaxonomyItem) => {
    const currentlyHidden = isItemHidden(item);
    const nextHidden = !currentlyHidden;
    const payload = {
      name: item.name,
      isHidden: nextHidden,
      isActive: !nextHidden,
    } as { name: string };

    try {
      setSubmitting(true);
      if (activeTab === 'CATEGORIES') {
        await taxonomyService.updateCategory(item.id, payload);
      } else {
        await taxonomyService.updateSkill(item.id, payload);
      }
      setToast({
        type: 'success',
        text: nextHidden
          ? `Đã ẩn "${item.name}" khỏi danh sách chọn mới.`
          : `Đã hiển thị lại "${item.name}".`,
      });
      await loadData();
    } catch {
      setToast({
        type: 'error',
        text: 'Backend chưa hỗ trợ ẩn/hiện danh mục này.',
      });
    } finally {
      setSubmitting(false);
    }
  };

  const handleConfirmDelete = async () => {
    if (!deleteTarget) return;
    const label = activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng';

    try {
      setSubmitting(true);
      if (activeTab === 'CATEGORIES') {
        await taxonomyService.deleteCategory(deleteTarget.id);
      } else {
        await taxonomyService.deleteSkill(deleteTarget.id);
      }
      if (editingItem?.id === deleteTarget.id) resetForm();
      setToast({
        type: 'success',
        text: `Đã xóa ${label} "${deleteTarget.name}".`,
      });
      setDeleteTarget(null);
      await loadData();
    } catch (err: unknown) {
      const message =
        (err as { response?: { data?: { message?: string | string[] } } })?.response?.data
          ?.message || 'Không thể xóa mục này vì đang được gắn với tin tuyển dụng hoặc hồ sơ.';
      setToast({
        type: 'error',
        text: Array.isArray(message) ? message.join(', ') : message,
      });
      setDeleteTarget(null);
    } finally {
      setSubmitting(false);
    }
  };

  const handleExportCsv = () => {
    if (filteredList.length === 0) return;
    const typeLabel = activeTab === 'CATEGORIES' ? 'Ngành nghề' : 'Kỹ năng';
    const headers = ['STT', `Tên ${typeLabel}`, 'Số tin tuyển dụng', 'Số ứng viên', 'Tổng lượt dùng'];
    const rows = filteredList.map((item, idx) => [
      idx + 1,
      item.name,
      item.jobCount ?? 0,
      item.workerCount ?? 0,
      getTotalUsage(item),
    ]);

    const csvContent =
      '\uFEFF' +
      [headers, ...rows]
        .map((r) => r.map((cell) => `"${String(cell).replace(/"/g, '""')}"`).join(','))
        .join('\n');

    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = window.URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `joblink_${activeTab.toLowerCase()}_${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    window.URL.revokeObjectURL(url);
    setToast({ type: 'success', text: `Đã xuất ${filteredList.length} ${typeLabel.toLowerCase()} ra file CSV.` });
  };

  return (
    <section className="admin-page">
      <div className="page-heading">
        <div>
          <p className="eyebrow">DỮ LIỆU CHUẨN (MASTER DATA)</p>
          <h1>Quản lý Danh mục</h1>
          <p className="page-description">
            Chuẩn hóa danh mục ngành nghề và kỹ năng phục vụ đăng tin, tìm kiếm và gợi ý việc làm.
          </p>
        </div>

        <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
          <button
            type="button"
            className="button"
            style={{
              backgroundColor: activeTab === 'CATEGORIES' ? '#2563eb' : '#e2e8f0',
              color: activeTab === 'CATEGORIES' ? '#fff' : '#1e293b',
            }}
            onClick={() => {
              setActiveTab('CATEGORIES');
              resetForm();
            }}
          >
            Ngành nghề ({categories.length})
          </button>
          <button
            type="button"
            className="button"
            style={{
              backgroundColor: activeTab === 'SKILLS' ? '#2563eb' : '#e2e8f0',
              color: activeTab === 'SKILLS' ? '#fff' : '#1e293b',
            }}
            onClick={() => {
              setActiveTab('SKILLS');
              resetForm();
            }}
          >
            Kỹ năng ({skills.length})
          </button>
          <button
            type="button"
            className="button button-secondary"
            onClick={handleExportCsv}
            disabled={loading || filteredList.length === 0}
          >
            Xuất CSV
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

      {/* Form Thêm / Sửa nhanh */}
      <form
        onSubmit={handleSubmit}
        style={{
          background: '#fff',
          padding: '16px',
          borderRadius: '12px',
          border: editingItem ? '1.5px solid #2563eb' : '1px solid #e2e8f0',
          marginBottom: '18px',
          display: 'flex',
          gap: '12px',
          flexWrap: 'wrap',
          alignItems: 'center',
        }}
      >
        <input
          ref={inputRef}
          type="text"
          aria-label="Tên danh mục"
          placeholder={
            activeTab === 'CATEGORIES'
              ? 'Nhập tên ngành nghề (VD: Phục vụ, Bán lẻ, Sự kiện, Kho vận)...'
              : 'Nhập tên kỹ năng (VD: Giao tiếp, Pha chế, Thu ngân, Bưng bê)...'
          }
          value={nameInput}
          onChange={(e) => setNameInput(e.target.value)}
          required
          style={{
            flex: '1 1 320px',
            padding: '10px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        />
        <button
          type="submit"
          className="button"
          disabled={submitting || !nameInput.trim()}
          style={{ backgroundColor: '#2563eb', color: '#fff' }}
        >
          {submitting
            ? 'Đang lưu...'
            : editingItem
              ? 'Lưu cập nhật'
              : activeTab === 'CATEGORIES'
                ? '+ Thêm ngành nghề'
                : '+ Thêm kỹ năng'}
        </button>
        {editingItem && (
          <button
            type="button"
            className="button button-secondary"
            onClick={resetForm}
          >
            Hủy sửa
          </button>
        )}
      </form>

      {/* Bộ lọc & Sắp xếp */}
      <div className="filter-bar">
        <input
          aria-label="Tìm danh mục"
          placeholder="Tìm kiếm theo tên..."
          value={keyword}
          onChange={(e) => setKeyword(e.target.value)}
        />

        <select
          aria-label="Lọc mức độ sử dụng"
          value={usageFilter}
          onChange={(e) => setUsageFilter(e.target.value as UsageFilter)}
        >
          <option value="ALL">Tất cả mức độ dùng</option>
          <option value="IN_USE">Đang được sử dụng (&gt; 0)</option>
          <option value="UNUSED">Chưa sử dụng (0)</option>
        </select>

        <select
          aria-label="Sắp xếp danh mục"
          value={sortBy}
          onChange={(e) => setSortBy(e.target.value as SortOption)}
        >
          <option value="POPULAR">Phổ biến nhất trước</option>
          <option value="NAME_ASC">Tên A → Z</option>
          <option value="LEAST_USED">Ít sử dụng nhất</option>
        </select>

        <span className="result-count">
          {loading
            ? 'Đang tải...'
            : `${filteredList.length} ${activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng'}`}
        </span>
      </div>

      {error && (
        <div className="state-message state-error" role="alert">
          {error}
        </div>
      )}

      {loading ? (
        <div className="state-message">Đang tải dữ liệu danh mục...</div>
      ) : paginatedList.length === 0 ? (
        <div className="state-message">Không có dữ liệu phù hợp.</div>
      ) : (
        <div className="table-card">
          <div className="table-scroll">
            <table className="admin-table">
              <thead>
                <tr>
                  <th>Tên {activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng'}</th>
                  <th>Tin tuyển dụng</th>
                  <th>Ứng viên gắn thẻ</th>
                  <th>Trạng thái</th>
                  <th>Thao tác</th>
                </tr>
              </thead>
              <tbody>
                {paginatedList.map((item) => {
                  const hidden = isItemHidden(item);
                  return (
                    <tr key={item.id}>
                      <td className="cell-primary">{item.name}</td>
                      <td>{item.jobCount ?? 0} tin</td>
                      <td>{item.workerCount ?? 0} ứng viên</td>
                      <td>
                        <span
                          className={`status-badge ${
                            hidden ? 'status-danger' : 'status-success'
                          }`}
                        >
                          {hidden ? 'Đã ẩn' : 'Đang hiển thị'}
                        </span>
                      </td>
                      <td className="action-cell">
                        <button
                          type="button"
                          className="button button-secondary"
                          onClick={() => handleEditClick(item)}
                        >
                          Sửa
                        </button>
                        <button
                          type="button"
                          className="button button-secondary"
                          disabled={submitting}
                          onClick={() => void handleToggleVisibility(item)}
                        >
                          {hidden ? 'Hiện lại' : 'Ẩn'}
                        </button>
                        <button
                          type="button"
                          className="button button-danger"
                          disabled={submitting}
                          onClick={() => setDeleteTarget(item)}
                        >
                          Xóa
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>

          {/* Thanh phân trang */}
          {filteredList.length > pageSize && (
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
                {Math.min(page * pageSize, filteredList.length)} trên tổng{' '}
                <strong>{filteredList.length}</strong> mục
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
          )}
        </div>
      )}

      {/* Modal xác nhận xóa kèm cảnh báo dữ liệu liên kết */}
      {deleteTarget && (
        <div className="modal-backdrop" role="presentation">
          <section
            className="reject-modal"
            role="dialog"
            aria-modal="true"
            aria-labelledby="delete-taxonomy-title"
          >
            <h2 id="delete-taxonomy-title">
              Xóa {activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng'}
            </h2>
            <p>
              Bạn có chắc chắn muốn xóa <strong>"{deleteTarget.name}"</strong>?
            </p>
            {getTotalUsage(deleteTarget) > 0 && (
              <div
                style={{
                  padding: '10px 12px',
                  marginBottom: '12px',
                  borderRadius: '8px',
                  background: '#fef3c7',
                  color: '#92400e',
                  fontSize: '13px',
                }}
              >
                <strong>⚠ Lưu ý:</strong> Danh mục này đang gắn với{' '}
                <strong>{deleteTarget.jobCount ?? 0} tin tuyển dụng</strong> và{' '}
                <strong>{deleteTarget.workerCount ?? 0} hồ sơ ứng viên</strong>. Nếu không
                muốn mất liên kết dữ liệu cũ, bạn nên chọn <strong>Ẩn</strong> thay vì Xóa.
              </div>
            )}
            <div className="card-actions">
              <button
                type="button"
                className="button button-secondary"
                disabled={submitting}
                onClick={() => setDeleteTarget(null)}
              >
                Hủy
              </button>
              <button
                type="button"
                className="button button-danger"
                disabled={submitting}
                onClick={() => void handleConfirmDelete()}
              >
                {submitting ? 'Đang xóa...' : 'Xác nhận xóa'}
              </button>
            </div>
          </section>
        </div>
      )}
    </section>
  );
};