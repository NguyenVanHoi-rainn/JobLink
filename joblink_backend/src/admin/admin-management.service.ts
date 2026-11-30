import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service'; // Chỉnh lại đường dẫn PrismaService nếu cần

@Injectable()
export class AdminManagementService {
  constructor(private readonly prisma: PrismaService) {}

  // =================================================================
  // 1. QUẢN LÝ NGÀNH NGHỀ & KỸ NĂNG (TAXONOMY)
  // =================================================================
  async getCategories() {
    return this.prisma.category.findMany({
      orderBy: { name: 'asc' },
      include: {
        _count: {
          select: {
            jobs: true,
            workerCategories: true, // Đổi thành workerProfiles nếu schema đặt tên khác
          },
        },
      },
    });
  }

  async createCategory(dto: { name: string; description?: string }) {
    const name = dto.name?.trim();
    if (!name) throw new BadRequestException('Tên ngành nghề không được trống');

    return this.prisma.category.create({
      data: {
        name,
        ...(dto.description?.trim()
          ? { description: dto.description.trim() }
          : {}),
      },
    });
  }

  async updateCategory(
    id: string,
    dto: { name?: string; description?: string; isActive?: boolean },
  ) {
    return this.prisma.category.update({
      where: { id },
      data: {
        ...(dto.name?.trim() ? { name: dto.name.trim() } : {}),
        ...(dto.description !== undefined
          ? { description: dto.description.trim() || null }
          : {}),
        ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
      },
    });
  }

  async deleteCategory(id: string) {
    try {
      return await this.prisma.category.delete({ where: { id } });
    } catch {
      throw new BadRequestException(
        'Không thể xóa ngành nghề đang được gắn với tin tuyển dụng hoặc ứng viên.',
      );
    }
  }

  async getSkills() {
    return this.prisma.skill.findMany({
      orderBy: { name: 'asc' },
      include: {
        _count: {
          select: {
            jobSkills: true, // Đổi theo tên relation trong schema của bạn
            workerSkills: true,
          },
        },
      },
    });
  }

  async createSkill(dto: { name: string; description?: string }) {
    const name = dto.name?.trim();
    if (!name) throw new BadRequestException('Tên kỹ năng không được trống');

    return this.prisma.skill.create({
      data: {
        name,
        ...(dto.description?.trim()
          ? { description: dto.description.trim() }
          : {}),
      },
    });
  }

  async updateSkill(
    id: string,
    dto: { name?: string; description?: string; isActive?: boolean },
  ) {
    return this.prisma.skill.update({
      where: { id },
      data: {
        ...(dto.name?.trim() ? { name: dto.name.trim() } : {}),
        ...(dto.description !== undefined
          ? { description: dto.description.trim() || null }
          : {}),
        ...(dto.isActive !== undefined ? { isActive: dto.isActive } : {}),
      },
    });
  }

  async deleteSkill(id: string) {
    try {
      return await this.prisma.skill.delete({ where: { id } });
    } catch {
      throw new BadRequestException(
        'Không thể xóa kỹ năng đang được sử dụng trong hệ thống.',
      );
    }
  }

  // =================================================================
  // 2. KIỂM DUYỆT ĐÁNH GIÁ NHÀ TUYỂN DỤNG
  // =================================================================
  async getEmployerReviews(query: {
    keyword?: string;
    rating?: string;
    isHidden?: string;
  }) {
    const keyword = query.keyword?.trim();
    const rating = query.rating ? Number(query.rating) : undefined;
    const isHidden =
      query.isHidden === 'true'
        ? true
        : query.isHidden === 'false'
          ? false
          : undefined;

    return this.prisma.employerReview.findMany({
      where: {
        ...(rating && !Number.isNaN(rating) ? { rating } : {}),
        ...(isHidden !== undefined ? { isHidden } : {}),
        ...(keyword
          ? {
              OR: [
                { comment: { contains: keyword, mode: 'insensitive' } },
                {
                  employer: {
                    companyName: { contains: keyword, mode: 'insensitive' },
                  },
                },
                {
                  worker: {
                    fullName: { contains: keyword, mode: 'insensitive' },
                  },
                },
              ],
            }
          : {}),
      },
      orderBy: { createdAt: 'desc' },
      include: {
        worker: {
          select: {
            id: true,
            fullName: true,
            user: { select: { email: true } },
          },
        },
        employer: {
          select: {
            id: true,
            companyName: true,
            contactName: true,
          },
        },
        job: {
          select: { id: true, title: true },
        },
      },
    });
  }

  async toggleReviewVisibility(id: string, isHidden: boolean) {
    const existing = await this.prisma.employerReview.findUnique({
      where: { id },
    });
    if (!existing) throw new NotFoundException('Không tìm thấy đánh giá');

    return this.prisma.employerReview.update({
      where: { id },
      data: { isHidden: Boolean(isHidden) },
    });
  }

  async deleteEmployerReview(id: string) {
    return this.prisma.employerReview.delete({ where: { id } });
  }

  // =================================================================
  // 3. GIÁM SÁT LỊCH HẸN & XỬ LÝ ĐIỂM UY TÍN
  // =================================================================
  async getAppointments(query: { keyword?: string; status?: string }) {
    const keyword = query.keyword?.trim();
    const status = query.status?.trim();

    return this.prisma.workAppointment.findMany({
      where: {
        ...(status && status !== 'ALL' ? { status: status as never } : {}),
        ...(keyword
          ? {
              OR: [
                { location: { contains: keyword, mode: 'insensitive' } },
                {
                  application: {
                    job: {
                      title: { contains: keyword, mode: 'insensitive' },
                    },
                  },
                },
                {
                  application: {
                    job: {
                      employer: {
                        companyName: {
                          contains: keyword,
                          mode: 'insensitive',
                        },
                      },
                    },
                  },
                },
                {
                  application: {
                    worker: {
                      fullName: { contains: keyword, mode: 'insensitive' },
                    },
                  },
                },
              ],
            }
          : {}),
      },
      orderBy: { appointmentDate: 'desc' },
      include: {
        application: {
          include: {
            job: {
              include: {
                employer: {
                  select: { id: true, companyName: true, contactName: true },
                },
              },
            },
            worker: {
              include: {
                user: { select: { email: true } },
              },
            },
          },
        },
      },
    });
  }

  async resolveAppointment(
    id: string,
    dto: { status: string; trustScoreDelta?: number; adminNote?: string },
  ) {
    const appointment = await this.prisma.workAppointment.findUnique({
      where: { id },
      include: {
        application: {
          include: { worker: true },
        },
      },
    });

    if (!appointment) {
      throw new NotFoundException('Không tìm thấy thẻ lịch hẹn');
    }

    const delta = Number(dto.trustScoreDelta ?? 0);
    const worker = appointment.application?.worker;

    return this.prisma.$transaction(async (tx) => {
      const updatedAppointment = await tx.workAppointment.update({
        where: { id },
        data: {
          status: dto.status as never,
          ...(dto.adminNote !== undefined
            ? { adminNote: dto.adminNote.trim() || null }
            : {}),
        },
      });

    if (worker && !Number.isNaN(delta) && delta !== 0) {
        const currentScore = Number(worker.reliabilityScore ?? 100);
        const nextScore = Math.max(0, Math.min(100, currentScore + delta));

        await tx.workerProfile.update({
            where: { id: worker.id },
            data: { reliabilityScore: nextScore },
        });
    }
      return updatedAppointment;
    });
  }
}