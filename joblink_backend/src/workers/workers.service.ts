import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { UpdateWorkerProfileDto } from './dto/update-worker-profile.dto.js';
import { CreateWorkExperienceDto } from './dto/create-work-experience.dto.js';
import { CreateAvailabilityDto } from './dto/create-availability.dto.js';
import { UpdateCategoriesDto } from './dto/update-categories.dto.js';
import { CreateCvDto } from './dto/create-cv.dto.js';
import { createWriteStream, existsSync, mkdirSync } from 'fs';
import { unlink } from 'fs/promises';
import { join } from 'path';
import { UpdateWorkExperienceDto } from './dto/update-work-experience.dto.js';

export interface GenerateCvPayload {
  templateId?: string;
  targetRole: string;
  fullName?: string;
  email?: string;
  phone?: string;
  searchArea?: string;
  objective?: string;
  experienceNote?: string;
  skills?: string[];
  categories?: string[];
  availabilities?: Array<{
    dayOfWeek: string;
    startTime: string;
    endTime: string;
  }>;
  preferredMinSalary?: number | null;
  preferredSalaryType?: string | null;
}

const DAY_LABELS: Record<string, string> = {
  MONDAY: 'Thứ 2',
  TUESDAY: 'Thứ 3',
  WEDNESDAY: 'Thứ 4',
  THURSDAY: 'Thứ 5',
  FRIDAY: 'Thứ 6',
  SATURDAY: 'Thứ 7',
  SUNDAY: 'Chủ nhật',
};

@Injectable()
export class WorkersService {
  constructor(private readonly prisma: PrismaService) {}

  async getMyProfile(userId: string) {
    const profile = await this.prisma.workerProfile.findUnique({
      where: {
        userId,
      },
      include: {
        user: {
          select: {
            id: true,
            email: true,
            role: true,
            status: true,
            createdAt: true,
          },
        },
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
        cvs: true,
      },
    });

    if (!profile) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return profile;
  }

  async updateMyProfile(userId: string, dto: UpdateWorkerProfileDto) {
    if ((dto.latitude === undefined) !== (dto.longitude === undefined)) {
      throw new BadRequestException(
        'Phải cung cấp đầy đủ latitude và longitude',
      );
    }

    const profile = await this.prisma.workerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!profile) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.workerProfile.update({
      where: {
        userId,
      },
      data: {
        fullName: dto.fullName,
        phone: dto.phone,
        bio: dto.bio,
        searchArea: dto.searchArea,
        latitude: dto.latitude,
        longitude: dto.longitude,
      },
    });
  }

  async toggleAvailableNow(
    userId: string,
    isAvailableNow: boolean,
    latitude?: number,
    longitude?: number,
  ) {
    if (typeof isAvailableNow !== 'boolean') {
      throw new BadRequestException(
        'Trạng thái sẵn sàng đi làm phải là true hoặc false',
      );
    }

    if ((latitude === undefined) !== (longitude === undefined)) {
      throw new BadRequestException(
        'Phải cung cấp đầy đủ latitude và longitude khi cập nhật vị trí',
      );
    }

    const profile = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!profile) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const updated = await this.prisma.workerProfile.update({
      where: { userId },
      data: {
        isAvailableNow,
        ...(latitude !== undefined &&
          longitude !== undefined && {
            latitude,
            longitude,
          }),
      },
      select: {
        id: true,
        fullName: true,
        isAvailableNow: true,
        latitude: true,
        longitude: true,
        updatedAt: true,
      },
    });

    return {
      ...updated,
      message: isAvailableNow
        ? 'Đã bật chế độ Sẵn sàng đi làm ngay. Nhà tuyển dụng gần bạn sẽ ưu tiên nhìn thấy hồ sơ này.'
        : 'Đã tắt chế độ Sẵn sàng đi làm ngay.',
    };
  }

  async updateAvatar(userId: string, avatarUrl: string) {
    const profile = await this.prisma.workerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!profile) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    if (profile.avatarUrl?.startsWith('uploads/avatars/')) {
      try {
        await unlink(join(process.cwd(), profile.avatarUrl));
      } catch {
        // Bỏ qua nếu file không tồn tại
      }
    }

    return this.prisma.workerProfile.update({
      where: {
        userId,
      },
      data: {
        avatarUrl,
      },
    });
  }

  async updateSkills(userId: string, skillIds: string[]) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: {
        userId,
      },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const skills = await this.prisma.skill.findMany({
      where: {
        id: {
          in: skillIds,
        },
        status: true,
      },
    });

    if (skills.length !== skillIds.length) {
      throw new NotFoundException(
        'Có kỹ năng không tồn tại hoặc đã bị vô hiệu hóa',
      );
    }

    await this.prisma.$transaction([
      this.prisma.workerSkill.deleteMany({
        where: {
          workerId: worker.id,
        },
      }),

      this.prisma.workerSkill.createMany({
        data: skillIds.map((skillId) => ({
          workerId: worker.id,
          skillId,
        })),
      }),
    ]);

    return this.prisma.workerProfile.findUnique({
      where: {
        id: worker.id,
      },
      include: {
        workerSkills: {
          include: {
            skill: true,
          },
        },
      },
    });
  }

  async getWorkExperiences(userId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.workExperience.findMany({
      where: {
        workerId: worker.id,
      },
      orderBy: {
        startDate: 'desc',
      },
    });
  }

  async createWorkExperience(userId: string, dto: CreateWorkExperienceDto) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.workExperience.create({
      data: {
        workerId: worker.id,
        companyName: dto.companyName,
        position: dto.position,
        description: dto.description,
        startDate: new Date(dto.startDate),
        endDate: dto.endDate ? new Date(dto.endDate) : null,
        isCurrent: dto.isCurrent ?? false,
      },
    });
  }

  async getAvailabilities(userId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.workerAvailability.findMany({
      where: {
        workerId: worker.id,
      },
      orderBy: {
        dayOfWeek: 'asc',
      },
    });
  }

  async createAvailability(userId: string, dto: CreateAvailabilityDto) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const startTime = new Date(`1970-01-01T${dto.startTime}:00.000Z`);
    const endTime = new Date(`1970-01-01T${dto.endTime}:00.000Z`);

    if (startTime >= endTime) {
      throw new BadRequestException('Giờ bắt đầu phải nhỏ hơn giờ kết thúc');
    }

    return this.prisma.workerAvailability.create({
      data: {
        workerId: worker.id,
        dayOfWeek: dto.dayOfWeek,
        startTime,
        endTime,
      },
    });
  }

  async replaceAvailabilities(userId: string, slots: CreateAvailabilityDto[]) {
    if (!Array.isArray(slots)) {
      throw new BadRequestException('Danh sách lịch rảnh không hợp lệ');
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const parsedSlots = slots.map((slot) => {
      const startTime = new Date(`1970-01-01T${slot.startTime}:00.000Z`);
      const endTime = new Date(`1970-01-01T${slot.endTime}:00.000Z`);

      if (
        Number.isNaN(startTime.getTime()) ||
        Number.isNaN(endTime.getTime()) ||
        startTime >= endTime
      ) {
        throw new BadRequestException(
          `Khung giờ không hợp lệ cho ngày ${slot.dayOfWeek}`,
        );
      }

      return {
        workerId: worker.id,
        dayOfWeek: slot.dayOfWeek,
        startTime,
        endTime,
      };
    });

    await this.prisma.$transaction(async (tx) => {
      await tx.workerAvailability.deleteMany({
        where: { workerId: worker.id },
      });

      if (parsedSlots.length > 0) {
        await tx.workerAvailability.createMany({
          data: parsedSlots,
        });
      }
    });

    return this.prisma.workerAvailability.findMany({
      where: { workerId: worker.id },
      orderBy: { dayOfWeek: 'asc' },
    });
  }

  async updateCategories(userId: string, dto: UpdateCategoriesDto) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const categories = await this.prisma.category.findMany({
      where: {
        id: {
          in: dto.categoryIds,
        },
        status: true,
      },
    });

    if (categories.length !== dto.categoryIds.length) {
      throw new NotFoundException(
        'Có ngành nghề không tồn tại hoặc đã bị vô hiệu hóa',
      );
    }

    await this.prisma.$transaction([
      this.prisma.workerCategory.deleteMany({
        where: {
          workerId: worker.id,
        },
      }),

      this.prisma.workerCategory.createMany({
        data: dto.categoryIds.map((categoryId) => ({
          workerId: worker.id,
          categoryId,
        })),
      }),
    ]);

    return this.prisma.workerProfile.findUnique({
      where: {
        id: worker.id,
      },
      include: {
        workerCategories: {
          include: {
            category: true,
          },
        },
      },
    });
  }

  async getCvs(userId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.cV.findMany({
      where: {
        workerId: worker.id,
      },
      orderBy: {
        uploadedAt: 'desc',
      },
    });
  }

  async createCv(userId: string, dto: CreateCvDto) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    return this.prisma.cV.create({
      data: {
        workerId: worker.id,
        fileName: dto.fileName,
        fileUrl: dto.fileUrl,
      },
    });
  }

  async generateCvFromProfile(userId: string, payload: GenerateCvPayload) {
    const targetRole = payload.targetRole?.trim();
    if (!targetRole) {
      throw new BadRequestException('Vui lòng nhập vị trí ứng tuyển');
    }

    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
      include: {
        user: { select: { email: true } },
        workerSkills: { include: { skill: true } },
        availabilities: true,
      },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const uploadDir = join(process.cwd(), 'uploads', 'cvs');
    mkdirSync(uploadDir, { recursive: true });

    const safeSlug =
      this._stripDiacritics(targetRole)
        .replace(/[^a-zA-Z0-9]+/g, '_')
        .replace(/^_|_$/g, '')
        .toLowerCase() || 'cv';

    const storedFileName = `cv_${safeSlug}_${Date.now()}.pdf`;
    const fullPath = join(uploadDir, storedFileName);
    const relativeFileUrl = `uploads/cvs/${storedFileName}`;

    const accentColor =
      payload.templateId === 'DYNAMIC_ORANGE'
        ? '#EA580C'
        : payload.templateId === 'MINIMAL_SLATE'
          ? '#0F172A'
          : '#2563EB';

    const fullName =
      payload.fullName?.trim() || worker.fullName?.trim() || 'Ứng viên JobLink';
    const email = payload.email?.trim() || worker.user?.email || '';
    const phone =
      payload.phone?.trim() || worker.phone?.trim() || 'Chưa cập nhật';
    const searchArea =
      payload.searchArea?.trim() ||
      worker.searchArea?.trim() ||
      'Linh hoạt khu vực';
    const skills =
      payload.skills && payload.skills.length > 0
        ? payload.skills
        : worker.workerSkills.map((ws) => ws.skill.name);

    const fontCandidates = [
      join(process.cwd(), 'assets', 'fonts', 'Roboto-Regular.ttf'),
      '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
      '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
      'C:\\Windows\\Fonts\\arial.ttf',
    ];
    const unicodeFont = fontCandidates.find((p) => existsSync(p));
    const safeText = (text: string) =>
      unicodeFont ? text : this._stripDiacritics(text);

    const pdfkitModule = await import('pdfkit');
    const PDFDocument = (pdfkitModule as any).default ?? pdfkitModule;

    await new Promise<void>((resolve, reject) => {
      const doc = new PDFDocument({ size: 'A4', margin: 44 });
      const stream = createWriteStream(fullPath);

      stream.on('finish', resolve);
      stream.on('error', reject);
      doc.pipe(stream);

      if (unicodeFont) {
        doc.font(unicodeFont);
      }

      // Khung tiêu đề CV
      doc
        .rect(44, 44, doc.page.width - 88, 96)
        .fillOpacity(0.08)
        .fillAndStroke(accentColor, accentColor);
      doc.fillOpacity(1);

      doc
        .fillColor(accentColor)
        .fontSize(20)
        .text(safeText(fullName).toUpperCase(), 60, 58);

      doc
        .fillColor('#0F172A')
        .fontSize(12.5)
        .text(safeText(targetRole), 60, 85);

      doc
        .fillColor('#475569')
        .fontSize(10)
        .text(
          safeText(
            `Email: ${email}  |  SĐT: ${phone}  |  Khu vực: ${searchArea}`,
          ),
          60,
          108,
        );

      doc.y = 160;

      const addSection = (title: string, content: string) => {
        doc.fillColor(accentColor).fontSize(11.5).text(safeText(title));
        doc.moveDown(0.35);
        doc
          .fillColor('#1E293B')
          .fontSize(10.5)
          .text(safeText(content || '—'), { lineGap: 3.5 });
        doc.moveDown(1.1);
      };

      addSection('MỤC TIÊU NGHỀ NGHIỆP', payload.objective?.trim() || '');
      addSection(
        'KINH NGHIỆM & ĐIỂM NỔI BẬT',
        payload.experienceNote?.trim() || '',
      );
      addSection(
        'KỸ NĂNG CHUYÊN MÔN',
        skills.length > 0 ? skills.join('  •  ') : 'Chưa cập nhật kỹ năng',
      );

      const scheduleText =
        payload.availabilities && payload.availabilities.length > 0
          ? payload.availabilities
              .map(
                (a) =>
                  `• ${DAY_LABELS[a.dayOfWeek] ?? a.dayOfWeek}: ${a.startTime} - ${a.endTime}`,
              )
              .join('\n')
          : 'Linh hoạt theo sắp xếp của nhà tuyển dụng';

      addSection('THỜI GIAN CÓ THỂ LÀM VIỆC', scheduleText);

      doc.end();
    });

    return this.prisma.cV.create({
      data: {
        workerId: worker.id,
        fileName: `CV_${targetRole}.pdf`,
        fileUrl: relativeFileUrl,
      },
    });
  }

  private _stripDiacritics(value: string): string {
    return value
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
      .replace(/đ/g, 'd')
      .replace(/Đ/g, 'D');
  }

  async deleteCv(userId: string, cvId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const cv = await this.prisma.cV.findFirst({
      where: {
        id: cvId,
        workerId: worker.id,
      },
    });

    if (!cv) {
      throw new NotFoundException('Không tìm thấy CV');
    }

    await this.prisma.cV.delete({
      where: {
        id: cvId,
      },
    });

    if (cv.fileUrl.startsWith('uploads/cvs/')) {
      const filePath = join(process.cwd(), cv.fileUrl);

      try {
        await unlink(filePath);
      } catch (error: any) {
        if (error?.code !== 'ENOENT') {
          console.error('Không thể xóa file CV:', error);
        }
      }
    }

    return {
      message: 'Xóa CV thành công',
    };
  }

  async getCvById(userId: string, cvId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const cv = await this.prisma.cV.findFirst({
      where: {
        id: cvId,
        workerId: worker.id,
      },
    });

    if (!cv) {
      throw new NotFoundException('Không tìm thấy CV');
    }

    return cv;
  }

  async updateWorkExperience(
    userId: string,
    experienceId: string,
    dto: UpdateWorkExperienceDto,
  ) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const experience = await this.prisma.workExperience.findFirst({
      where: {
        id: experienceId,
        workerId: worker.id,
      },
    });

    if (!experience) {
      throw new NotFoundException('Không tìm thấy kinh nghiệm làm việc');
    }

    const startDate = dto.startDate
      ? new Date(dto.startDate)
      : experience.startDate;

    let endDate =
      dto.endDate !== undefined
        ? dto.endDate === null
          ? null
          : new Date(dto.endDate)
        : experience.endDate;

    if (dto.isCurrent === true) {
      endDate = null;
    }

    if (endDate && startDate.getTime() > endDate.getTime()) {
      throw new BadRequestException(
        'Ngày bắt đầu không được sau ngày kết thúc',
      );
    }

    return this.prisma.workExperience.update({
      where: {
        id: experienceId,
      },

      data: {
        ...(dto.companyName !== undefined && {
          companyName: dto.companyName,
        }),

        ...(dto.position !== undefined && {
          position: dto.position,
        }),

        ...(dto.description !== undefined && {
          description: dto.description,
        }),

        ...(dto.startDate !== undefined && {
          startDate,
        }),

        ...(dto.endDate !== undefined && {
          endDate,
        }),

        ...(dto.isCurrent !== undefined && {
          isCurrent: dto.isCurrent,
        }),

        ...(dto.isCurrent === true && {
          endDate: null,
        }),
      },
    });
  }

  async deleteWorkExperience(userId: string, experienceId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const experience = await this.prisma.workExperience.findFirst({
      where: {
        id: experienceId,
        workerId: worker.id,
      },
    });

    if (!experience) {
      throw new NotFoundException('Không tìm thấy kinh nghiệm làm việc');
    }

    await this.prisma.workExperience.delete({
      where: {
        id: experienceId,
      },
    });

    return {
      message: 'Xóa kinh nghiệm làm việc thành công',
    };
  }

  async deleteAvailability(userId: string, availabilityId: string) {
    const worker = await this.prisma.workerProfile.findUnique({
      where: { userId },
    });

    if (!worker) {
      throw new NotFoundException('Không tìm thấy hồ sơ Worker');
    }

    const availability = await this.prisma.workerAvailability.findFirst({
      where: {
        id: availabilityId,
        workerId: worker.id,
      },
    });

    if (!availability) {
      throw new NotFoundException('Không tìm thấy thời gian rảnh');
    }

    await this.prisma.workerAvailability.delete({
      where: {
        id: availabilityId,
      },
    });

    return {
      message: 'Xóa thời gian rảnh thành công',
    };
  }
}