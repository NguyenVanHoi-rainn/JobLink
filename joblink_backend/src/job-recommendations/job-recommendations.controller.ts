import {
  BadRequestException,
  Controller,
  Get,
  Query,
  UseGuards,
} from '@nestjs/common';

import { JobRecommendationsService } from './job-recommendations.service.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';

import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';

@Controller('workers/me/recommendations')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('WORKER')
export class JobRecommendationsController {
  constructor(
    private readonly jobRecommendationsService: JobRecommendationsService,
  ) {}

  @Get('jobs')
  getRecommendedJobs(
    @CurrentUser() user: any,
    @Query('refresh') refresh?: string,
    @Query('latitude') latitude?: string,
    @Query('longitude') longitude?: string,
  ) {
    const parsedLatitude = this.parseCoordinate(latitude, 'latitude', -90, 90);
    const parsedLongitude = this.parseCoordinate(
      longitude,
      'longitude',
      -180,
      180,
    );

    return this.jobRecommendationsService.getRecommendations(
      user.sub,
      refresh === 'true',
      parsedLatitude,
      parsedLongitude,
    );
  }

  private parseCoordinate(
    raw: string | undefined,
    fieldName: string,
    min: number,
    max: number,
  ): number | undefined {
    if (raw === undefined || raw.trim() === '') {
      return undefined;
    }

    const value = Number(raw);
    if (!Number.isFinite(value) || value < min || value > max) {
      throw new BadRequestException(
        `Tham số ${fieldName} không hợp lệ (phải nằm trong khoảng ${min} đến ${max})`,
      );
    }

    return value;
  }
}