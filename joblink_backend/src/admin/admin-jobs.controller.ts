import {
  Body,
  Controller,
  Get,
  NotFoundException,
  Patch,
  Param,
  ParseUUIDPipe,
  UseGuards,
} from '@nestjs/common';

import { PrismaService } from '../prisma/prisma.service.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { UpdateAdminJobStatusDto } from './dto/admin-job.dto.js';

@Controller('admin/jobs')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN')
export class AdminJobsController {
  constructor(private readonly prisma: PrismaService) {}

  @Get()
  getJobs() {
    return this.prisma.job.findMany({
      select: {
        id: true,
        title: true,
        description: true,
        requirements: true,
        salary: true,
        salaryType: true,
        location: true,
        status: true,
        createdAt: true,
        employer: {
          select: {
            companyName: true,
          },
        },
        _count: {
          select: {
            applications: true,
          },
        },
      },
      orderBy: {
        createdAt: 'desc',
      },
    });
  }

  @Get(':id')
  async getJobDetail(@Param('id', ParseUUIDPipe) id: string) {
    const job = await this.prisma.job.findUnique({
      where: { id },
      include: {
        category: true,
        branches: true,
        shifts: true,
        jobSkills: {
          include: {
            skill: true,
          },
        },
        employer: {
          select: {
            id: true,
            companyName: true,
            contactName: true,
            phone: true,
            address: true,
            verificationStatus: true,
            user: {
              select: {
                email: true,
              },
            },
          },
        },
        _count: {
          select: {
            applications: true,
          },
        },
      },
    });

    if (!job) {
      throw new NotFoundException('Không tìm thấy tin tuyển dụng');
    }

    return job;
  }

  @Patch(':id/status')
  updateJobStatus(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateAdminJobStatusDto,
  ) {
    return this.prisma.job.update({
      where: { id },
      data: { status: dto.status },
      select: {
        id: true,
        status: true,
      },
    });
  }
}