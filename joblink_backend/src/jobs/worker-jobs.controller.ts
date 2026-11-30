import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';

import { JobsService } from './jobs.service.js';
import { TalentInviteService } from './talent-invite.service.js';

import { SearchJobsDto } from './dto/search-jobs.dto.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';

@Controller('jobs')
export class WorkerJobsController {
  constructor(
    private readonly jobsService: JobsService,
    private readonly talentInviteService: TalentInviteService,
  ) {}

  // =====================================================
  // META
  // =====================================================

  @Get('meta/categories')
  getCategories() {
    return this.jobsService.getActiveCategories();
  }

  @Get('meta/skills')
  getSkills() {
    return this.jobsService.getActiveSkills();
  }

  // =====================================================
  // WORKER INVITATIONS (LỜI MỜI NHẬN VIỆC TRỰC TIẾP)
  // =====================================================

  @Get('invitations/me')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('WORKER')
  getMyInvitations(
    @CurrentUser()
    user: { sub: string },
  ) {
    return this.talentInviteService.getMyInvitations(user.sub);
  }

  @Patch('invitations/:id/respond')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('WORKER')
  respondInvitation(
    @CurrentUser()
    user: { sub: string },

    @Param('id', ParseUUIDPipe)
    id: string,

    @Body('accept')
    accept: boolean,
  ) {
    return this.talentInviteService.respondToInvitation(
      user.sub,
      id,
      Boolean(accept),
    );
  }

  // =====================================================
  // REPORT JOB (BÁO CÁO TIN XẤU 1 CHẠM)
  // =====================================================

  @Post(':id/report')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('WORKER')
  reportJob(
    @CurrentUser()
    user: { sub: string },

    @Param('id', ParseUUIDPipe)
    id: string,

    @Body('reason')
    reason: string,

    @Body('description')
    description?: string,
  ) {
    return this.jobsService.reportJob(user.sub, id, reason, description);
  }

  // =====================================================
  // SEARCH / FILTER
  // GET /api/v1/jobs
  // =====================================================

  @Get()
  searchJobs(
    @CurrentUser()
    user: { sub: string } | undefined,

    @Query()
    query: SearchJobsDto,
  ) {
    return this.jobsService.searchJobs(user?.sub, query);
  }

  // =====================================================
  // DETAIL
  // =====================================================

  @Get(':id')
  getJobDetail(
    @Param('id', ParseUUIDPipe)
    id: string,
  ) {
    return this.jobsService.getPublishedJobById(id);
  }
}