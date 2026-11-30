const SCAM_KEYWORDS = [
  'viec nhe luong cao',
  'dong phi',
  'nap tien',
  'dat coc',
  'chuyen khoan truoc',
  'thu phi ho so',
  'phi dong phuc truoc',
  'giu cmnd',
  'giu cccd',
  'da cap',
  'tuyen cong tac vien nap don',
];

export function normalizeVietnamese(input: string): string {
  return input
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .replace(/đ/g, 'd')
    .replace(/Đ/g, 'D')
    .toLowerCase();
}

export function detectSpamOrScamContent(
  title?: string | null,
  description?: string | null,
  requirements?: string | null,
): string | null {
  const combined = [title, description, requirements]
    .filter(Boolean)
    .join(' ');

  if (!combined.trim()) return null;

  // Loại bỏ ký tự chèn lách luật (vd: "đ.ó.n.g p.h.í" -> "dong phi")
  const normalized = normalizeVietnamese(combined)
    .replace(/[._\-*•|/\\]+/g, '')
    .replace(/\s+/g, ' ')
    .trim();

  for (const keyword of SCAM_KEYWORDS) {
    if (normalized.includes(keyword)) {
      return `Phát hiện từ khóa nhạy cảm: "${keyword}"`;
    }
  }

  return null;
}

export function hasAvailabilityOverlap(
  workerAvailabilities: Array<{
    dayOfWeek: string;
    startTime: Date;
    endTime: Date;
  }>,
  job: {
    flexibleSchedule?: boolean;
    workDays?: string[] | null;
    startTime?: Date | null;
    endTime?: Date | null;
  },
): boolean {
  if (job.flexibleSchedule) return true;
  if (!workerAvailabilities.length || !job.workDays?.length) return false;

  const jobDays = new Set(job.workDays.map((d) => d.trim().toUpperCase()));
  const sameDaySlots = workerAvailabilities.filter((a) =>
    jobDays.has(a.dayOfWeek.trim().toUpperCase()),
  );

  if (sameDaySlots.length === 0) return false;
  if (!job.startTime || !job.endTime) return true;

  const toMinutes = (d: Date) => d.getUTCHours() * 60 + d.getUTCMinutes();
  const jobStart = toMinutes(job.startTime);
  const jobEnd = toMinutes(job.endTime);

  return sameDaySlots.some((slot) => {
    const wStart = toMinutes(slot.startTime);
    const wEnd = toMinutes(slot.endTime);
    if (jobEnd > jobStart && wEnd > wStart) {
      return Math.min(jobEnd, wEnd) > Math.max(jobStart, wStart);
    }
    return true;
  });
}