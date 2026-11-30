import api from './api';

export interface TaxonomyItem {
  id: string;
  name: string;
  description?: string | null;
  isActive?: boolean;
  jobCount?: number;
  workerCount?: number;
  createdAt?: string;
}

function extractList(raw: unknown): TaxonomyItem[] {
  const source =
    raw && typeof raw === 'object' && 'data' in raw
      ? (raw as { data: unknown }).data
      : raw;

  const list = Array.isArray(source)
    ? source
    : source && typeof source === 'object' && 'items' in source
      ? (source as { items: unknown }).items
      : [];

  if (!Array.isArray(list)) return [];

  return list.map((item: Record<string, unknown>) => {
    const count =
      item._count && typeof item._count === 'object'
        ? (item._count as Record<string, number>)
        : {};
    return {
      id: String(item.id ?? ''),
      name: String(item.name ?? ''),
      description: item.description ? String(item.description) : null,
      isActive: item.isActive !== false,
      jobCount: Number(item.jobCount ?? count.jobs ?? 0),
      workerCount: Number(
        item.workerCount ?? count.workerProfiles ?? count.workers ?? 0,
      ),
      createdAt: item.createdAt ? String(item.createdAt) : undefined,
    };
  });
}

export const taxonomyService = {
  // ===== CATEGORIES =====
  getCategories: async (): Promise<TaxonomyItem[]> => {
    try {
      const response = await api.get('/admin/categories');
      return extractList(response.data);
    } catch {
      const fallback = await api.get('/categories');
      return extractList(fallback.data);
    }
  },

  createCategory: async (payload: { name: string; description?: string }) => {
    const response = await api.post('/admin/categories', payload);
    return response.data;
  },

  updateCategory: async (
    id: string,
    payload: { name?: string; description?: string; isActive?: boolean },
  ) => {
    const response = await api.patch(`/admin/categories/${id}`, payload);
    return response.data;
  },

  deleteCategory: async (id: string) => {
    const response = await api.delete(`/admin/categories/${id}`);
    return response.data;
  },

  // ===== SKILLS =====
  getSkills: async (): Promise<TaxonomyItem[]> => {
    try {
      const response = await api.get('/admin/skills');
      return extractList(response.data);
    } catch {
      const fallback = await api.get('/skills');
      return extractList(fallback.data);
    }
  },

  createSkill: async (payload: { name: string; description?: string }) => {
    const response = await api.post('/admin/skills', payload);
    return response.data;
  },

  updateSkill: async (
    id: string,
    payload: { name?: string; description?: string; isActive?: boolean },
  ) => {
    const response = await api.patch(`/admin/skills/${id}`, payload);
    return response.data;
  },

  deleteSkill: async (id: string) => {
    const response = await api.delete(`/admin/skills/${id}`);
    return response.data;
  },
};