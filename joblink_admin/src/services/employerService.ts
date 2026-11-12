import api from './api';

export const employerService = {
  getPendingVerifications: async (status?: string, employerType?: string) => {
    const response = await api.get('/admin/employer-verifications', {
      params: {
        ...(status && status !== 'ALL' ? { status } : {}),
        ...(employerType && employerType !== 'ALL' ? { employerType } : {}),
      },
    });
    return response.data;
  },

  getVerificationDetail: async (id: string) => {
    const response = await api.get(`/admin/employer-verifications/${id}`);
    return response.data;
  },

  getVerificationFile: async (id: string) => {
    const response = await api.get(`/admin/employer-verifications/${id}/file`, {
      responseType: 'blob',
    });
    return response.data as Blob;
  },

  approveEmployer: async (id: string) => {
    const response = await api.patch(`/admin/employer-verifications/${id}/approve`);
    return response.data;
  },

  rejectEmployer: async (id: string, reason: string) => {
    const response = await api.patch(`/admin/employer-verifications/${id}/reject`, { reason });
    return response.data;
  },
};