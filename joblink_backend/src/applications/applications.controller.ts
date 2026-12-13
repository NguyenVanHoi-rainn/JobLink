import {
  ArrayMinSize,
  ArrayUnique,
  IsArray,
  IsIn,
  IsNumber,
  IsOptional,
  IsUUID,
} from 'class-validator';
import { Type } from 'class-transformer';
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

import {
  ApplicationsService,
  JobApplicationsFilterDto,
} from './applications.service.js';
import { ApplyJobDto } from './dto/apply-job.dto.js';
import { RecordAttendanceDto } from './dto/record-attendance.dto.js';
import { UpdateApplicationStatusDto } from './dto/update-application-status.dto.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';

import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { Roles } from '../auth/decorators/roles.decorator.js';

class BulkUpdateApplicationsBodyDto {
  @IsArray()
  @ArrayMinSize(1)
  @ArrayUnique()
  @IsUUID('4', { each: true })
  applicationIds: string[];

  @IsIn(['ACCEPTED', 'SHORTLISTED', 'WAITLIST', 'REJECTED'])
  action: 'ACCEPTED' | 'SHORTLISTED' | 'WAITLIST' | 'REJECTED';

  @IsOptional()
  @IsUUID('4')
  assignedBranchId?: string;
}

class ArrivalCheckInBodyDto {
  @Type(() => Number)
  @IsNumber()
  lat: number;

  @Type(() => Number)
  @IsNumber()
  lng: number;
}

class ShiftOutcomeBodyDto {
  @IsIn(['COMPLETED', 'NO_SHOW'])
  outcome: 'COMPLETED' | 'NO_SHOW';
}

@Controller()
@UseGuards(JwtAuthGuard, RolesGuard)
export class ApplicationsController {
  constructor(private readonly applicationsService: ApplicationsService) {}

  // =====================================================
  // WORKER
  // =====================================================

  @Post('jobs/:jobId/apply')
  @Roles('WORKER')
  applyJob(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
    @Body() dto: ApplyJobDto,
  ) {
    return this.applicationsService.applyJob(user.sub, jobId, dto);
  }

  @Post('jobs/:jobId/quick-apply')
  @Roles('WORKER')
  quickApplyJob(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
    @Body('note') note?: string,
  ) {
    return this.applicationsService.quickApplyJob(user.sub, jobId, note);
  }

  @Get('applications/me')
  @Roles('WORKER')
  getMyApplications(@CurrentUser() user: any) {
    return this.applicationsService.getMyApplications(user.sub);
  }

  @Get('applications/me/:id')
  @Roles('WORKER')
  getMyApplicationById(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.getMyApplicationById(user.sub, id);
  }

  @Patch('applications/me/:id/withdraw')
  @Roles('WORKER')
  withdrawApplication(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.withdrawApplication(user.sub, id);
  }

  @Patch('applications/me/:id/reconfirm')
  @Roles('WORKER')
  reconfirmApplication(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.reconfirmApplication(user.sub, id);
  }

  @Post('applications/me/:id/claim-waitlist')
  @Roles('WORKER')
  claimWaitlistOffer(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.claimWaitlistOffer(user.sub, id);
  }

  @Post('applications/me/:id/arrival-checkin')
  @Roles('WORKER')
  confirmArrivalCheckIn(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ArrivalCheckInBodyDto,
  ) {
    return this.applicationsService.confirmArrivalCheckIn(
      user.sub,
      id,
      dto.lat,
      dto.lng,
    );
  }

  // =====================================================
  // EMPLOYER
  // =====================================================

  @Get('employer/jobs')
  @Roles('EMPLOYER')
  getEmployerJobs(@CurrentUser() user: any) {
    return this.applicationsService.getEmployerJobs(user.sub);
  }

  @Get('employer/jobs/:jobId/applications')
  @Roles('EMPLOYER')
  getJobApplications(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
    @Query('status') status?: string,
    @Query('branchId') branchId?: string,
    @Query('minShiftMatch') minShiftMatch?: string,
    @Query('maxDistanceKm') maxDistanceKm?: string,
    @Query('keyword') keyword?: string,
    @Query('sortBy') sortBy?: JobApplicationsFilterDto['sortBy'],
  ) {
    return this.applicationsService.getJobApplications(user.sub, jobId, {
      status,
      branchId,
      minShiftMatch:
        minShiftMatch !== undefined ? Number(minShiftMatch) : undefined,
      maxDistanceKm:
        maxDistanceKm !== undefined ? Number(maxDistanceKm) : undefined,
      keyword,
      sortBy,
    });
  }

  @Patch('employer/jobs/:jobId/applications/bulk')
  @Roles('EMPLOYER')
  bulkUpdateApplications(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
    @Body() dto: BulkUpdateApplicationsBodyDto,
  ) {
    return this.applicationsService.bulkUpdateApplications(
      user.sub,
      jobId,
      dto,
    );
  }

  @Get('employer/applications/:id')
  @Roles('EMPLOYER')
  getApplicationForEmployer(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.getApplicationForEmployer(user.sub, id);
  }

  @Get('employer/applications/:id/cv')
  @Roles('EMPLOYER')
  getApplicationCv(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.getApplicationCv(user.sub, id);
  }

  @Patch('employer/applications/:id/status')
  @Roles('EMPLOYER')
  updateApplicationStatus(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateApplicationStatusDto,
  ) {
    return this.applicationsService.updateApplicationStatus(
      user.sub,
      id,
      dto,
    );
  }

  @Patch('employer/applications/:id/quick-decide')
  @Roles('EMPLOYER')
  quickDecideApplication(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body('decision') decision: 'ACCEPTED' | 'REJECTED',
  ) {
    return this.applicationsService.quickDecideApplication(
      user.sub,
      id,
      decision,
    );
  }

  @Patch('employer/applications/:id/outcome')
  @Roles('EMPLOYER')
  markShiftOutcome(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ShiftOutcomeBodyDto,
  ) {
    return this.applicationsService.markShiftOutcome(
      user.sub,
      id,
      dto.outcome,
    );
  }

  @Patch('employer/applications/:id/attendance')
  @Roles('EMPLOYER')
  recordAttendance(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: RecordAttendanceDto,
  ) {
    return this.applicationsService.recordAttendance(user.sub, id, dto);
  }

  @Get('employer/applications/:id/match')
  @Roles('EMPLOYER')
  getCandidateMatch(
    @CurrentUser() user: any,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.applicationsService.getCandidateMatch(user.sub, id);
  }

  // =====================================================
  // ADMIN / MAINTENANCE
  // =====================================================

  @Post('admin/applications/release-unconfirmed')
  @Roles('ADMIN')
  releaseUnconfirmedApplications() {
    return this.applicationsService.releaseUnconfirmedApplications();
  }
}