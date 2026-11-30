import React, { useCallback, useEffect, useMemo, useState } from 'react';
import { taxonomyService, TaxonomyItem } from '../../services/taxonomyService';

type TabType = 'CATEGORIES' | 'SKILLS';

export const TaxonomyPage: React.FC = () => {
  const [activeTab, setActiveTab] = useState<TabType>('CATEGORIES');
  const [categories, setCategories] = useState<TaxonomyItem[]>([]);
  const [skills, setSkills] = useState<TaxonomyItem[]>([]);
  const [loading, setLoading] = useState(true);
  const [keyword, setKeyword] = useState('');
  const [error, setError] = useState<string | null>(null);

  // Form thêm / sửa
  const [editingItem, setEditingItem] = useState<TaxonomyItem | null>(null);
  const [nameInput, setNameInput] = useState('');
  const [descInput, setDescInput] = useState('');
  const [submitting, setSubmitting] = useState(false);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const [catList, skillList] = await Promise.all([
        taxonomyService.getCategories(),
        taxonomyService.getSkills(),
      ]);
      setCategories(catList);
      setSkills(skillList);
    } catch {
      setError('Không thể tải danh sách ngành nghề và kỹ năng.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    loadData();
  }, [loadData]);

  const currentList = activeTab === 'CATEGORIES' ? categories : skills;

  const filteredList = useMemo(() => {
    const q = keyword.trim().toLowerCase();
    if (!q) return currentList;
    return currentList.filter(
      (item) =>
        item.name.toLowerCase().includes(q) ||
        (item.description ?? '').toLowerCase().includes(q),
    );
  }, [currentList, keyword]);

  const resetForm = () => {
    setEditingItem(null);
    setNameInput('');
    setDescInput('');
  };

  const handleEditClick = (item: TaxonomyItem) => {
    setEditingItem(item);
    setNameInput(item.name);
    setDescInput(item.description ?? '');
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    const cleanName = nameInput.trim();
    if (!cleanName || submitting) return;

    setSubmitting(true);
    try {
      const payload = {
        name: cleanName,
        ...(descInput.trim() ? { description: descInput.trim() } : {}),
      };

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

      resetForm();
      await loadData();
    } catch (err: unknown) {
      const message =
        (err as { response?: { data?: { message?: string } } })?.response?.data
          ?.message || 'Thao tác thất bại. Vui lòng thử lại.';
      alert(Array.isArray(message) ? message.join('\n') : message);
    } finally {
      setSubmitting(false);
    }
  };

  const handleDelete = async (item: TaxonomyItem) => {
    const label = activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng';
    if (!window.confirm(`Bạn có chắc muốn xóa ${label} "${item.name}"?`)) {
      return;
    }

    try {
      if (activeTab === 'CATEGORIES') {
        await taxonomyService.deleteCategory(item.id);
      } else {
        await taxonomyService.deleteSkill(item.id);
      }
      if (editingItem?.id === item.id) resetForm();
      await loadData();
    } catch (err: unknown) {
      const message =
        (err as { response?: { data?: { message?: string } } })?.response?.data
          ?.message || 'Không thể xóa mục này (có thể đang được sử dụng).';
      alert(Array.isArray(message) ? message.join('\n') : message);
    }
  };

  return (
    <div style={{ padding: '24px' }}>
      <div
        style={{
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          marginBottom: '20px',
          flexWrap: 'wrap',
          gap: '12px',
        }}
      >
        <div>
          <h2 style={{ margin: 0, fontSize: '22px', fontWeight: 700 }}>
            🏷️ Quản lý Ngành nghề & Kỹ năng
          </h2>
          <p style={{ margin: '4px 0 0', color: '#64748b', fontSize: '14px' }}>
            Dữ liệu chuẩn dùng cho đăng tin tuyển dụng, hồ sơ Worker và thuật toán gợi ý AI.
          </p>
        </div>

        <div style={{ display: 'flex', gap: '8px' }}>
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
        </div>
      </div>

      {/* Form Thêm / Sửa nhanh */}
      <form
        onSubmit={handleSubmit}
        style={{
          background: '#fff',
          padding: '16px',
          borderRadius: '12px',
          border: '1px solid #e2e8f0',
          marginBottom: '20px',
          display: 'flex',
          gap: '12px',
          flexWrap: 'wrap',
          alignItems: 'center',
        }}
      >
        <input
          type="text"
          placeholder={
            activeTab === 'CATEGORIES'
              ? 'Tên ngành nghề (VD: Phục vụ / F&B)...'
              : 'Tên kỹ năng (VD: Giao tiếp, Pha chế)...'
          }
          value={nameInput}
          onChange={(e) => setNameInput(e.target.value)}
          required
          style={{
            flex: '1 1 240px',
            padding: '10px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        />
        <input
          type="text"
          placeholder="Mô tả ngắn (tùy chọn)..."
          value={descInput}
          onChange={(e) => setDescInput(e.target.value)}
          style={{
            flex: '1 1 260px',
            padding: '10px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        />
        <button
          type="submit"
          className="button"
          disabled={submitting}
          style={{ backgroundColor: '#2563eb', color: '#fff' }}
        >
          {submitting
            ? 'Đang lưu...'
            : editingItem
              ? 'Cập nhật'
              : activeTab === 'CATEGORIES'
                ? '+ Thêm ngành nghề'
                : '+ Thêm kỹ năng'}
        </button>
        {editingItem && (
          <button
            type="button"
            className="button"
            onClick={resetForm}
            style={{ backgroundColor: '#e2e8f0', color: '#334155' }}
          >
            Hủy sửa
          </button>
        )}
      </form>

      {/* Thanh tìm kiếm */}
      <div style={{ marginBottom: '16px' }}>
        <input
          type="text"
          placeholder="Tìm kiếm theo tên..."
          value={keyword}
          onChange={(e) => setKeyword(e.target.value)}
          style={{
            width: '100%',
            maxWidth: '360px',
            padding: '9px 12px',
            borderRadius: '8px',
            border: '1px solid #cbd5e1',
          }}
        />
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
        <p>Đang tải dữ liệu...</p>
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
                  Tên {activeTab === 'CATEGORIES' ? 'ngành nghề' : 'kỹ năng'}
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Mô tả
                </th>
                <th style={{ padding: '12px 16px', borderBottom: '1px solid #e2e8f0' }}>
                  Mức độ sử dụng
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
              {filteredList.length === 0 ? (
                <tr>
                  <td colSpan={4} style={{ padding: '24px', textAlign: 'center', color: '#64748b' }}>
                    Không có dữ liệu phù hợp.
                  </td>
                </tr>
              ) : (
                filteredList.map((item) => (
                  <tr key={item.id} style={{ borderBottom: '1px solid #f1f5f9' }}>
                    <td style={{ padding: '12px 16px', fontWeight: 600 }}>{item.name}</td>
                    <td style={{ padding: '12px 16px', color: '#475569' }}>
                      {item.description || '—'}
                    </td>
                    <td style={{ padding: '12px 16px', fontSize: '13px', color: '#475569' }}>
                      {item.jobCount ?? 0} tin tuyển • {item.workerCount ?? 0} ứng viên
                    </td>
                    <td style={{ padding: '12px 16px', textAlign: 'right' }}>
                      <button
                        type="button"
                        className="button"
                        onClick={() => handleEditClick(item)}
                        style={{
                          marginRight: '8px',
                          backgroundColor: '#eff6ff',
                          color: '#2563eb',
                        }}
                      >
                        Sửa
                      </button>
                      <button
                        type="button"
                        className="button button-danger"
                        onClick={() => handleDelete(item)}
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