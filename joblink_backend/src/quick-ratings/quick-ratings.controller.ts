import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Post,
  UseGuards,
} from '@nestjs/common';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { QuickRatingsService } from './quick-ratings.service.js';
import { CreateQuickRatingDto } from './dto/create-quick-rating.dto.js';

@Controller('quick-ratings')
@UseGuards(JwtAuthGuard)
export class QuickRatingsController {
  constructor(private readonly quickRatingsService: QuickRatingsService) {}

  @Post()
  submitQuickRating(
    @CurrentUser() user: any,
    @Body() dto: CreateQuickRatingDto,
  ) {
    return this.quickRatingsService.submitQuickRating(user.sub, dto);
  }

  @Get('appointment/:appointmentId')
  getAppointmentRatingStatus(
    @CurrentUser() user: any,
    @Param('appointmentId', ParseUUIDPipe) appointmentId: string,
  ) {
    return this.quickRatingsService.getAppointmentRatingStatus(
      user.sub,
      appointmentId,
    );
  }

  @Get('users/:userId/summary')
  getUserRatingSummary(@Param('userId', ParseUUIDPipe) userId: string) {
    return this.quickRatingsService.getUserRatingSummary(userId);
  }
}