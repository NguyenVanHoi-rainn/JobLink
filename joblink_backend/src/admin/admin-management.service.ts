import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';

@Injectable()
export class AdminManagementService {
  constructor(private readonly prisma: PrismaService) {}

  // =================================================================
  // 1. QUẢN LÝ NGÀNH NGHỀ & KỸ NĂNG (TAXONOMY)
  // =================================================================
  async getCategories() {
    const categories = await this.prisma.category.findMany({
      orderBy: { name: 'asc' },
      include: {
        _count: {
          select: {
            jobs: true,
            workerCategories: true,
          },
        },
      },
    });

    return categories.map((item) => ({
      ...item,
      isActive: item.status,
    }));
  }

  async createCategory(dto: { name: string; status?: boolean }) {
    const name = dto.name?.trim();
    if (!name) throw new BadRequestException('Tên ngành nghề không được trống');

    const created = await this.prisma.category.create({
      data: {
        name,
        ...(dto.status !== undefined ? { status: dto.status } : {}),
      },
    });

    return {
      ...created,
      isActive: created.status,
    };
  }

  async updateCategory(
    id: string,
    dto: { name?: string; status?: boolean; isActive?: boolean },
  ) {
    const nextStatus = dto.status ?? dto.isActive;

    const updated = await this.prisma.category.update({
      where: { id },
      data: {
        ...(dto.name?.trim() ? { name: dto.name.trim() } : {}),
        ...(nextStatus !== undefined ? { status: nextStatus } : {}),
      },
    });

    return {
      ...updated,
      isActive: updated.status,
    };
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
    const skills = await this.prisma.skill.findMany({
      orderBy: { name: 'asc' },
      include: {
        _count: {
          select: {
            jobSkills: true,
            workerSkills: true,
          },
        },
      },
    });

    return skills.map((item) => ({
      ...item,
      isActive: item.status,
    }));
  }

  async createSkill(dto: { name: string; status?: boolean }) {
    const name = dto.name?.trim();
    if (!name) throw new BadRequestException('Tên kỹ năng không được trống');

    const created = await this.prisma.skill.create({
      data: {
        name,
        ...(dto.status !== undefined ? { status: dto.status } : {}),
      },
    });

    return {
      ...created,
      isActive: created.status,
    };
  }

  async updateSkill(
    id: string,
    dto: { name?: string; status?: boolean; isActive?: boolean },
  ) {
    const nextStatus = dto.status ?? dto.isActive;

    const updated = await this.prisma.skill.update({
      where: { id },
      data: {
        ...(dto.name?.trim() ? { name: dto.name.trim() } : {}),
        ...(nextStatus !== undefined ? { status: nextStatus } : {}),
      },
    });

    return {
      ...updated,
      isActive: updated.status,
    };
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
                  employer: {
                    contactName: { contains: keyword, mode: 'insensitive' },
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
    const existing = await this.prisma.employerReview.findUnique({
      where: { id },
    });
    if (!existing) throw new NotFoundException('Không tìm thấy đánh giá');

    return this.prisma.employerReview.delete({ where: { id } });
  }

}