import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { AdminManagementService } from './admin-management.service';
// Gắn thêm @UseGuards(JwtAuthGuard, RolesGuard) & @Roles('ADMIN') giống các controller admin hiện có của bạn

@Controller('admin')
export class AdminManagementController {
  constructor(private readonly service: AdminManagementService) {}

  // ===== CATEGORIES =====
  @Get('categories')
  getCategories() {
    return this.service.getCategories();
  }

  @Post('categories')
  createCategory(@Body() body: { name: string; description?: string }) {
    return this.service.createCategory(body);
  }

  @Patch('categories/:id')
  updateCategory(
    @Param('id') id: string,
    @Body() body: { name?: string; description?: string; isActive?: boolean },
  ) {
    return this.service.updateCategory(id, body);
  }

  @Delete('categories/:id')
  deleteCategory(@Param('id') id: string) {
    return this.service.deleteCategory(id);
  }

  // ===== SKILLS =====
  @Get('skills')
  getSkills() {
    return this.service.getSkills();
  }

  @Post('skills')
  createSkill(@Body() body: { name: string; description?: string }) {
    return this.service.createSkill(body);
  }

  @Patch('skills/:id')
  updateSkill(
    @Param('id') id: string,
    @Body() body: { name?: string; description?: string; isActive?: boolean },
  ) {
    return this.service.updateSkill(id, body);
  }

  @Delete('skills/:id')
  deleteSkill(@Param('id') id: string) {
    return this.service.deleteSkill(id);
  }

  // ===== EMPLOYER REVIEWS =====
  @Get('employer-reviews')
  getEmployerReviews(
    @Query('keyword') keyword?: string,
    @Query('rating') rating?: string,
    @Query('isHidden') isHidden?: string,
  ) {
    return this.service.getEmployerReviews({ keyword, rating, isHidden });
  }

  @Patch('employer-reviews/:id/visibility')
  toggleReviewVisibility(
    @Param('id') id: string,
    @Body() body: { isHidden: boolean },
  ) {
    return this.service.toggleReviewVisibility(id, body.isHidden);
  }

  @Delete('employer-reviews/:id')
  deleteEmployerReview(@Param('id') id: string) {
    return this.service.deleteEmployerReview(id);
  }

  // ===== APPOINTMENTS =====
  @Get('appointments')
  getAppointments(
    @Query('keyword') keyword?: string,
    @Query('status') status?: string,
  ) {
    return this.service.getAppointments({ keyword, status });
  }

  @Patch('appointments/:id/resolve')
  resolveAppointment(
    @Param('id') id: string,
    @Body()
    body: { status: string; trustScoreDelta?: number; adminNote?: string },
  ) {
    return this.service.resolveAppointment(id, body);
  }
}