import api from './api';

export type AdminJobStatus = 'DRAFT' | 'PUBLISHED' | 'CLOSED' | 'HIDDEN';

export const jobService = {
  getJobs: async (status?: string) => {
    const response = await api.get('/admin/jobs', {
      params: status ? { status } : undefined,
    });
    return response.data;
  },

  getJobById: async (jobId: string) => {
    const response = await api.get(`/admin/jobs/${jobId}`);
    return response.data;
  },

  updateJobStatus: async (
    jobId: string,
    status: AdminJobStatus,
    payload?: { reason?: string },
  ) => {
    const response = await api.patch(`/admin/jobs/${jobId}/status`, {
      status,
      ...(payload ?? {}),
    });
    return response.data;
  },
};