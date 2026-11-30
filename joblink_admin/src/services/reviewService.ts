import api from './api';

export interface AdminEmployerReview {
  id: string;
  rating: number;
  comment?: string | null;
  isHidden: boolean;
  createdAt?: string;
  workerName: string;
  workerEmail?: string;
  employerId: string;
  employerName: string;
  jobTitle?: string;
}

export const reviewService = {
  getReviews: async (params?: {
    keyword?: string;
    rating?: number;
    status?: 'ALL' | 'VISIBLE' | 'HIDDEN';
  }): Promise<AdminEmployerReview[]> => {
    const response = await api.get('/admin/employer-reviews', {
      params: {
        ...(params?.keyword?.trim() ? { keyword: params.keyword.trim() } : {}),
        ...(params?.rating ? { rating: params.rating } : {}),
        ...(params?.status && params.status !== 'ALL'
          ? { isHidden: params.status === 'HIDDEN' }
          : {}),
      },
    });

    const raw = response.data;
    const source =
      raw && typeof raw === 'object' && 'data' in raw ? raw.data : raw;
    const list = Array.isArray(source)
      ? source
      : source && typeof source === 'object' && 'items' in source
        ? source.items
        : [];

    if (!Array.isArray(list)) return [];

    return list.map((item: Record<string, unknown>) => {
      const worker = (item.worker as Record<string, unknown>) ?? {};
      const workerUser = (worker.user as Record<string, unknown>) ?? {};
      const employer = (item.employer as Record<string, unknown>) ?? {};
      const job = (item.job as Record<string, unknown>) ?? {};

      return {
        id: String(item.id ?? ''),
        rating: Number(item.rating ?? 5),
        comment: item.comment ? String(item.comment) : null,
        isHidden: item.isHidden === true,
        createdAt: item.createdAt ? String(item.createdAt) : undefined,
        workerName: String(worker.fullName ?? 'Ứng viên'),
        workerEmail: workerUser.email ? String(workerUser.email) : undefined,
        employerId: String(employer.id ?? item.employerId ?? ''),
        employerName: String(
          employer.companyName ?? employer.contactName ?? 'Nhà tuyển dụng',
        ),
        jobTitle: job.title ? String(job.title) : undefined,
      };
    });
  },

  toggleVisibility: async (id: string, isHidden: boolean) => {
    const response = await api.patch(`/admin/employer-reviews/${id}/visibility`, {
      isHidden,
    });
    return response.data;
  },

  deleteReview: async (id: string) => {
    const response = await api.delete(`/admin/employer-reviews/${id}`);
    return response.data;
  },
};