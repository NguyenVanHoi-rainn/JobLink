import api from './api';

export type AppointmentStatus =
  | 'PENDING'
  | 'CONFIRMED'
  | 'DECLINED'
  | 'COMPLETED'
  | 'NO_SHOW'
  | 'CANCELLED';

export interface AdminAppointmentItem {
  id: string;
  appointmentDate: string;
  location: string;
  status: AppointmentStatus;
  instruction?: string | null;
  adminNote?: string | null;
  jobId?: string;
  jobTitle: string;
  employerId?: string;
  companyName: string;
  workerId?: string;
  workerName: string;
  workerEmail?: string;
  workerTrustScore?: number;
  createdAt?: string;
}

export interface ResolveAppointmentPayload {
  status: AppointmentStatus;
  trustScoreDelta?: number;
  adminNote?: string;
}

function asRecord(value: unknown): Record<string, unknown> {
  return value && typeof value === 'object'
    ? (value as Record<string, unknown>)
    : {};
}

export const appointmentService = {
  getAppointments: async (params?: {
    keyword?: string;
    status?: string;
  }): Promise<AdminAppointmentItem[]> => {
    const response = await api.get('/admin/appointments', {
      params: {
        ...(params?.keyword?.trim() ? { keyword: params.keyword.trim() } : {}),
        ...(params?.status && params.status !== 'ALL'
          ? { status: params.status }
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

    return list.map((entry: unknown) => {
      const item = asRecord(entry);
      const application = asRecord(item.application);
      const job =
        Object.keys(asRecord(application.job)).length > 0
          ? asRecord(application.job)
          : asRecord(item.job);
      const employer =
        Object.keys(asRecord(job.employer)).length > 0
          ? asRecord(job.employer)
          : asRecord(item.employer);
      const worker =
        Object.keys(asRecord(application.worker)).length > 0
          ? asRecord(application.worker)
          : asRecord(item.worker);
      const workerUser = asRecord(worker.user);

      return {
        id: String(item.id ?? ''),
        appointmentDate: String(
          item.appointmentDate ?? item.appointment_date ?? '',
        ),
        location: String(item.location ?? job.location ?? ''),
        status: (String(item.status ?? 'PENDING') as AppointmentStatus),
        instruction: item.instruction ? String(item.instruction) : null,
        adminNote: item.adminNote ? String(item.adminNote) : null,
        jobId: job.id ? String(job.id) : undefined,
        jobTitle: String(job.title ?? item.jobTitle ?? 'Công việc'),
        employerId: employer.id ? String(employer.id) : undefined,
        companyName: String(
          employer.companyName ??
            employer.contactName ??
            item.companyName ??
            'Nhà tuyển dụng',
        ),
        workerId: worker.id ? String(worker.id) : undefined,
        workerName: String(
          worker.fullName ?? item.workerName ?? 'Ứng viên',
        ),
        workerEmail: workerUser.email
          ? String(workerUser.email)
          : item.workerEmail
            ? String(item.workerEmail)
            : undefined,
        workerTrustScore:
          worker.trustScore !== undefined
            ? Number(worker.trustScore)
            : item.workerTrustScore !== undefined
              ? Number(item.workerTrustScore)
              : undefined,
        createdAt: item.createdAt ? String(item.createdAt) : undefined,
      };
    });
  },

  resolveAppointment: async (
    id: string,
    payload: ResolveAppointmentPayload,
  ) => {
    const response = await api.patch(
      `/admin/appointments/${id}/resolve`,
      payload,
    );
    return response.data;
  },
};