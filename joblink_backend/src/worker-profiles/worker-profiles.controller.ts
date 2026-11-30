import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  UseGuards,
} from '@nestjs/common';

import { WorkerProfilesService } from './worker-profiles.service.js';

import { UpdateWorkerProfileDto } from './dto/update-worker-profile.dto.js';
import { ToggleAvailableNowDto } from './dto/toggle-available-now.dto.js';
import { RespondJobInvitationDto } from './dto/respond-job-invitation.dto.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';

@Controller('workers/me/profile')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('WORKER')
export class WorkerProfilesController {
  constructor(
    private readonly workerProfilesService: WorkerProfilesService,
  ) {}

  @Get()
  getMyProfile(@CurrentUser() user: any) {
    return this.workerProfilesService.getMyProfile(user.sub);
  }

  @Patch()
  updateMyProfile(
    @CurrentUser() user: any,
    @Body() dto: UpdateWorkerProfileDto,
  ) {
    return this.workerProfilesService.updateMyProfile(user.sub, dto);
  }

  @Patch('availability-now')
  toggleAvailableNow(
    @CurrentUser() user: any,
    @Body() dto: ToggleAvailableNowDto,
  ) {
    return this.workerProfilesService.toggleAvailableNow(user.sub, dto);
  }

  @Get('invitations')
  getMyInvitations(@CurrentUser() user: any) {
    return this.workerProfilesService.getMyInvitations(user.sub);
  }

  @Patch('invitations/:invitationId/respond')
  respondToInvitation(
    @CurrentUser() user: any,
    @Param('invitationId', ParseUUIDPipe) invitationId: string,
    @Body() dto: RespondJobInvitationDto,
  ) {
    return this.workerProfilesService.respondToInvitation(
      user.sub,
      invitationId,
      dto,
    );
  }
}