import {
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

interface CandidateMatchAiResponse {
  matchingScore: number;
  semanticScore: number;
  skillScore: number;
  categoryScore: number;
  reasons: string[];
  quickSummary?: string;
}

@Injectable()
export class CandidateMatchingService {
  private readonly logger = new Logger(CandidateMatchingService.name);

  constructor(private readonly prisma: PrismaService) {}

  private calculateDistanceKm(
    lat1: number,
    lon1: number,
    lat2: number,
    lon2: number,
  ): number {
    const earthRadiusKm = 6371;
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLon = toRad(lon2 - lon1);

    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRad(lat1)) *
        Math.cos(toRad(lat2)) *
        Math.sin(dLon / 2) ** 2;

    const km = earthRadiusKm * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return Math.round(km * 10) / 10;
  }

  private getMinutesFromMidnight(value: Date): number {
    return value.getUTCHours() * 60 + value.getUTCMinutes();
  }

  private calculateAvailabilityScore(
    job: {
      flexibleSchedule: boolean;
      workDays: string[];
      startTime: Date | null;
      endTime: Date | null;
    },
    availabilities: Array<{
      dayOfWeek: string;
      startTime: Date;
      endTime: Date;
    }>,
  ): number {
    if (job.flexibleSchedule || !job.workDays || job.workDays.length === 0) {
      return 100;
    }

    if (!availabilities || availabilities.length === 0) {
      return 0;
    }

    const jobStart = job.startTime
      ? this.getMinutesFromMidnight(job.startTime)
      : null;
    let jobEnd = job.endTime ? this.getMinutesFromMidnight(job.endTime) : null;
    if (jobStart !== null && jobEnd !== null && jobEnd <= jobStart) {
      jobEnd += 24 * 60;
    }

    let matchedDayPoints = 0;

    for (const rawDay of job.workDays) {
      const targetDay = String(rawDay).trim().toUpperCase();
      const sameDaySlots = availabilities.filter(
        (a) => String(a.dayOfWeek).trim().toUpperCase() === targetDay,
      );

      if (sameDaySlots.length === 0) {
        continue;
      }

      if (jobStart === null || jobEnd === null) {
        matchedDayPoints += 1;
        continue;
      }

      const hasTimeOverlap = sameDaySlots.some((slot) => {
        const slotStart = this.getMinutesFromMidnight(slot.startTime);
        let slotEnd = this.getMinutesFromMidnight(slot.endTime);
        if (slotEnd <= slotStart) {
          slotEnd += 24 * 60;
        }
        return slotStart < jobEnd! && slotEnd > jobStart;
      });

      matchedDayPoints += hasTimeOverlap ? 1 : 0.5;
    }

    return Math.round((matchedDayPoints / job.workDays.length) * 100);
  }

  private buildFallbackQuickSummary(params: {
    isAvailableNow: boolean;
    distanceKm: number | null;
    availabilityScore: number;
    reliabilityScore: number;
    completedAppointments: number;
    matchedSkillsCount: number;
    totalRequiredSkills: number;
  }): string {
    const parts: string[] = [];

    if (params.isAvailableNow) {
      parts.push('Sẵn sàng đi làm ngay');
    }

    if (params.distanceKm !== null) {
      parts.push(`Cách ${params.distanceKm} km`);
    }

    parts.push(`Khớp ${params.availabilityScore}% lịch làm`);

    if (params.totalRequiredSkills > 0) {
      parts.push(
        `Đạt ${params.matchedSkillsCount}/${params.totalRequiredSkills} kỹ năng`,
      );
    }

    parts.push(
      `Uy tín ${Math.round(params.reliabilityScore)}% (${params.completedAppointments} ca hoàn thành)`,
    );

    return parts.join(' • ');
  }

  async calculateForApplication(applicationId: string) {
    const application = await this.prisma.application.findUnique({
      where: {
        id: applicationId,
      },
      include: {
        job: {
          include: {
            category: true,
            jobSkills: {
              include: {
                skill: true,
              },
            },
          },
        },
        worker: {
          include: {
            workerSkills: {
              include: {
                skill: true,
              },
            },
            workerCategories: {
              include: {
                category: true,
              },
            },
            workExperiences: true,
            availabilities: true,
          },
        },
      },
    });

    if (!application) {
      throw new NotFoundException('Không tìm thấy đơn ứng tuyển');
    }

    const jobLat =
      application.job.latitude !== null
        ? Number(application.job.latitude)
        : null;
    const jobLon =
      application.job.longitude !== null
        ? Number(application.job.longitude)
        : null;
    const workerLat =
      application.worker.latitude !== null
        ? Number(application.worker.latitude)
        : null;
    const workerLon =
      application.worker.longitude !== null
        ? Number(application.worker.longitude)
        : null;

    const distanceKm =
      jobLat !== null &&
      jobLon !== null &&
      workerLat !== null &&
      workerLon !== null
        ? this.calculateDistanceKm(jobLat, jobLon, workerLat, workerLon)
        : null;

    const availabilityScore = this.calculateAvailabilityScore(
      {
        flexibleSchedule: application.job.flexibleSchedule,
        workDays: application.job.workDays,
        startTime: application.job.startTime,
        endTime: application.job.endTime,
      },
      application.worker.availabilities,
    );

    const isAvailableNow = Boolean(application.worker.isAvailableNow);
    const reliabilityScore = Number(application.worker.reliabilityScore ?? 100);

    const payload = {
      jobTitle: application.job.title,
      jobDescription: application.job.description,
      jobCategory: application.job.category?.name ?? null,
      requiredSkills: application.job.jobSkills.map((item) => item.skill.name),
      workerBio: application.worker.bio ?? null,
      workerSkills: application.worker.workerSkills.map(
        (item) => item.skill.name,
      ),
      workerCategories: application.worker.workerCategories.map(
        (item) => item.category.name,
      ),
      experiences: application.worker.workExperiences.map((experience) =>
        [
          experience.position,
          experience.companyName,
          experience.description ?? '',
        ]
          .filter(Boolean)
          .join(' - '),
      ),
      distanceKm,
      availabilityScore,
      isAvailableNow,
      reliabilityScore,
      completedAppointments: application.worker.completedAppointments,
      noShowCount: application.worker.noShowCount,
      urgentJob: application.job.urgent,
    };

    const reqSkills = new Set(
      payload.requiredSkills.map((s) => s.toLowerCase()),
    );
    const wSkills = new Set(payload.workerSkills.map((s) => s.toLowerCase()));
    let matchedCount = 0;
    reqSkills.forEach((s) => {
      if (wSkills.has(s)) matchedCount++;
    });

    const aiServiceUrl =
      process.env.AI_SERVICE_URL || 'http://joblink_ai_service:8000';

    let result: CandidateMatchAiResponse;

    try {
      const response = await fetch(`${aiServiceUrl}/candidate-match`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
        },
        body: JSON.stringify(payload),
        signal: AbortSignal.timeout(10000),
      });

      if (!response.ok) {
        throw new Error(`AI Service HTTP error status: ${response.status}`);
      }

      result = (await response.json()) as CandidateMatchAiResponse;
    } catch (error) {
      this.logger.error(
        'Sự cố AI Candidate Match, kích hoạt Fallback local:',
        error,
      );

      const skillScore =
        reqSkills.size > 0 ? (matchedCount / reqSkills.size) * 100 : 75;
      const categoryMatch =
        payload.jobCategory &&
        payload.workerCategories.includes(payload.jobCategory);
      const categoryScore = categoryMatch ? 100 : 0;

      const fallbackMatchingScore = Math.round(
        skillScore * 0.7 + categoryScore * 0.3,
      );

      result = {
        matchingScore: fallbackMatchingScore,
        semanticScore: 50,
        skillScore: Math.round(skillScore),
        categoryScore,
        reasons: [
          `Khớp ${matchedCount}/${reqSkills.size} kỹ năng yêu cầu.`,
          categoryMatch
            ? 'Ngành nghề phù hợp.'
            : 'Ngành nghề chưa trùng khớp.',
        ],
      };
    }

    const distanceScore =
      distanceKm === null
        ? 75
        : distanceKm <= 2
          ? 100
          : distanceKm <= 5
            ? 90
            : distanceKm <= 10
              ? 75
              : distanceKm <= 20
                ? 50
                : 25;

    const availableBonus = isAvailableNow ? 3 : 0;
    const blendedScore = Math.min(
      100,
      Math.max(
        0,
        Math.round(
          result.matchingScore * 0.65 +
            availabilityScore * 0.2 +
            distanceScore * 0.15 +
            availableBonus,
        ),
      ),
    );

    const enrichedReasons = [...(result.reasons ?? [])];
    if (isAvailableNow) {
      enrichedReasons.unshift('Ứng viên đang bật chế độ Sẵn sàng đi làm ngay.');
    }
    if (distanceKm !== null) {
      enrichedReasons.push(`Khoảng cách tới nơi làm việc: ${distanceKm} km.`);
    }
    enrichedReasons.push(`Mức độ phù hợp lịch làm việc: ${availabilityScore}%.`);

    const quickSummary =
      result.quickSummary?.trim() ||
      this.buildFallbackQuickSummary({
        isAvailableNow,
        distanceKm,
        availabilityScore,
        reliabilityScore,
        completedAppointments: application.worker.completedAppointments,
        matchedSkillsCount: matchedCount,
        totalRequiredSkills: reqSkills.size,
      });

    return this.prisma.candidateMatch.upsert({
      where: {
        applicationId,
      },
      update: {
        matchingScore: blendedScore,
        reasons: JSON.stringify(enrichedReasons),
        distanceKm,
        availabilityScore,
        quickSummary,
      },
      create: {
        applicationId,
        matchingScore: blendedScore,
        reasons: JSON.stringify(enrichedReasons),
        distanceKm,
        availabilityScore,
        quickSummary,
      },
    });
  }
}