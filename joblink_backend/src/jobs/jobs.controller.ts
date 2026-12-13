import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  UseGuards,
  Query,
} from '@nestjs/common';

import { JobsService } from './jobs.service.js';

import { CreateJobDto } from './dto/create-job.dto.js';
import { UpdateJobDto } from './dto/update-job.dto.js';
import { UpdateEmployerProfileDto } from './dto/update-employer-profile.dto.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';

import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { TalentInviteService } from './talent-invite.service.js';

@Controller('employers/me')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('EMPLOYER')
export class JobsController {
  constructor(
    private readonly jobsService: JobsService,
    private readonly talentInviteService: TalentInviteService,
  ) {}

  // =====================================================
  // EMPLOYER PROFILE
  // =====================================================

  @Get('profile')
  getMyEmployerProfile(@CurrentUser() user: any) {
    return this.jobsService.getMyEmployerProfile(user.sub);
  }

  @Patch('profile')
  updateMyEmployerProfile(
    @CurrentUser() user: any,
    @Body() dto: UpdateEmployerProfileDto,
  ) {
    return this.jobsService.updateMyEmployerProfile(user.sub, dto);
  }

  @Patch('profile/submit-verification')
  submitEmployerVerification(@CurrentUser() user: any) {
    return this.jobsService.submitEmployerVerification(user.sub);
  }

  // =====================================================
  // JOB META
  // =====================================================

  @Get('jobs/meta/categories')
  getActiveCategories() {
    return this.jobsService.getActiveCategories();
  }

  @Get('jobs/meta/skills')
  getActiveSkills(@Query('categoryId') categoryId?: string) {
    return this.jobsService.getActiveSkills(categoryId);
  }

  // =====================================================
  // JOB LIST
  // =====================================================

  @Get('jobs')
  getMyJobs(@CurrentUser() user: any) {
    return this.jobsService.getMyJobs(user.sub);
  }

  // =====================================================
  // JOB DETAIL
  // =====================================================

  @Get('jobs/:id')
  getMyJobById(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.jobsService.getMyJobById(user.sub, id);
  }

  // =====================================================
  // CREATE
  // =====================================================

  @Post('jobs')
  createJob(@CurrentUser() user: any, @Body() dto: CreateJobDto) {
    return this.jobsService.createJob(user.sub, dto);
  }

  // =====================================================
  // QUICK PARSE JOB WITH AI (10 SECONDS)
  // =====================================================

  @Post('jobs/quick-parse')
  quickParseJob(
    @CurrentUser() user: any,
    @Body('prompt') prompt: string,
  ) {
    return this.jobsService.quickParseJob(user.sub, prompt);
  }

  // =====================================================
  // UPDATE
  // =====================================================

  @Patch('jobs/:id')
  updateJob(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateJobDto,
  ) {
    return this.jobsService.updateJob(user.sub, id, dto);
  }

  // =====================================================
  // PUBLISH
  // =====================================================

  @Patch('jobs/:id/publish')
  publishJob(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.jobsService.publishJob(user.sub, id);
  }

  // =====================================================
  // CLOSE
  // =====================================================

  @Patch('jobs/:id/close')
  closeJob(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.jobsService.closeJob(user.sub, id);
  }

  // =====================================================
  // REPUBLISH
  // =====================================================

  @Patch('jobs/:id/republish')
  republishJob(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.jobsService.republishJob(user.sub, id);
  }

  // =====================================================
  // DUPLICATE JOB
  // =====================================================

  @Post('jobs/:id/duplicate')
  duplicateJob(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.jobsService.duplicateJob(user.sub, id);
  }

  // =====================================================
  // INSTANT TALENT INVITE & SMART SCREENING
  // =====================================================

  @Get('jobs/:id/nearby-talents')
  getNearbyTalents(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Query('maxDistanceKm') maxDistanceKm?: string,
    @Query('minReliability') minReliability?: string,
    @Query('onlyMatchingSchedule') onlyMatchingSchedule?: string,
    @Query('onlyAvailableNow') onlyAvailableNow?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.talentInviteService.findNearbyTalentsForJob(user.sub, id, {
      maxDistanceKm: maxDistanceKm ? Number(maxDistanceKm) : undefined,
      minReliability: minReliability ? Number(minReliability) : undefined,
      onlyMatchingSchedule: onlyMatchingSchedule === 'true',
      onlyAvailableNow: onlyAvailableNow === 'true',
      page: page ? Number(page) : undefined,
      limit: limit ? Number(limit) : undefined,
    });
  }

  @Post('jobs/:id/invite')
  inviteWorker(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body('workerId', ParseUUIDPipe) workerId: string,
    @Body('message') message?: string,
  ) {
    return this.talentInviteService.inviteWorkerToJob(
      user.sub,
      id,
      workerId,
      message,
    );
  }
}