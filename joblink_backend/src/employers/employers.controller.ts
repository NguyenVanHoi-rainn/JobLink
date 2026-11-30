import {
  BadRequestException,
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';

import { EmployersService } from './employers.service.js';

import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';

import { UpdateEmployerProfileDto } from './dto/update-employer-profile.dto.js';
import { SubmitVerificationDto } from './dto/submit-verification.dto.js';
import { LookupTaxCodeDto } from './dto/lookup-tax-code.dto.js';
import { VerifyPhoneOtpDto } from './dto/verify-phone-otp.dto.js';
import { SearchAvailableWorkersDto } from './dto/search-available-workers.dto.js';
import { InviteWorkerDto } from './dto/invite-worker.dto.js';
import { ListEmployersDto } from './dto/list-employers.dto.js';
import { CreateEmployerReviewDto } from './dto/create-employer-review.dto.js';
import { FileInterceptor } from '@nestjs/platform-express';

import { diskStorage } from 'multer';
import { extname, join } from 'path';
import { unlink } from 'fs/promises';

import type { Response } from 'express';

@Controller('employers')
export class EmployersController {
  constructor(private readonly employersService: EmployersService) {}

  // =====================================================
  // EMPLOYER SELF ROUTES (MUST BE BEFORE :employerId)
  // =====================================================

  @Get('me')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  getMyProfile(@CurrentUser() user: any) {
    return this.employersService.getMyProfile(user.sub);
  }

  @Patch('me')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  updateMyProfile(
    @CurrentUser() user: any,
    @Body() dto: UpdateEmployerProfileDto,
  ) {
    return this.employersService.updateMyProfile(user.sub, dto);
  }

  @Get('me/available-workers')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  findAvailableWorkers(
    @CurrentUser() user: any,
    @Query() query: SearchAvailableWorkersDto,
  ) {
    return this.employersService.findAvailableWorkers(user.sub, query);
  }

  @Post('me/jobs/:jobId/invitations')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  inviteWorkerToJob(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
    @Body() dto: InviteWorkerDto,
  ) {
    return this.employersService.inviteWorkerToJob(user.sub, jobId, dto);
  }

  @Get('me/jobs/:jobId/invitations')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  getJobInvitations(
    @CurrentUser() user: any,
    @Param('jobId', ParseUUIDPipe) jobId: string,
  ) {
    return this.employersService.getJobInvitations(user.sub, jobId);
  }

  @Patch('me/avatar')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  @UseInterceptors(
    FileInterceptor('file', {
      storage: diskStorage({
        destination: './uploads/avatars/employers',
        filename: (req, file, callback) => {
          const uniqueName = `${Date.now()}-${Math.round(Math.random() * 1e9)}`;
          const extension = extname(file.originalname);

          callback(null, `${uniqueName}${extension}`);
        },
      }),
      limits: {
        fileSize: 5 * 1024 * 1024,
      },
      fileFilter: (req, file, callback) => {
        const allowedTypes = ['image/jpeg', 'image/png', 'image/webp'];

        if (!allowedTypes.includes(file.mimetype)) {
          return callback(
            new BadRequestException(
              'Avatar chỉ chấp nhận JPG, PNG hoặc WEBP',
            ),
            false,
          );
        }

        callback(null, true);
      },
    }),
  )
  async uploadAvatar(
    @CurrentUser() user: any,
    @UploadedFile() file: Express.Multer.File,
  ) {
    if (!file) {
      throw new BadRequestException('Vui lòng chọn file ảnh avatar');
    }

    const avatarUrl = `uploads/avatars/employers/${file.filename}`;
    return this.employersService.updateAvatar(user.sub, avatarUrl);
  }

  @Get('me/verification')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  getVerification(@CurrentUser() user: any) {
    return this.employersService.getVerification(user.sub);
  }

  @Post('me/verification/tax-lookup')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  lookupTaxCode(@CurrentUser() user: any, @Body() dto: LookupTaxCodeDto) {
    return this.employersService.lookupTaxCode(user.sub, dto);
  }

  @Post('me/verification/phone-otp')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  requestPhoneOtp(@CurrentUser() user: any) {
    return this.employersService.requestPhoneOtp(user.sub);
  }

  @Post('me/verification/phone-otp/verify')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  verifyPhoneOtp(@CurrentUser() user: any, @Body() dto: VerifyPhoneOtpDto) {
    return this.employersService.verifyPhoneOtp(user.sub, dto);
  }

  @Post('me/verification/identity-session')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  startIdentityVerification(@CurrentUser() user: any) {
    return this.employersService.startIdentityVerification(user.sub);
  }

  @Post('me/verification/identity-session/refresh')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  refreshIdentityVerification(@CurrentUser() user: any) {
    return this.employersService.refreshIdentityVerification(user.sub);
  }

  @Post('me/verification')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  @UseInterceptors(
    FileInterceptor('businessLicense', {
      storage: diskStorage({
        destination: './uploads/business-licenses',
        filename: (req, file, callback) => {
          const uniqueName = `${Date.now()}-${Math.round(Math.random() * 1e9)}`;
          const extension = extname(file.originalname);

          callback(null, `${uniqueName}${extension}`);
        },
      }),
      limits: {
        fileSize: 5 * 1024 * 1024,
      },
      fileFilter: (req, file, callback) => {
        const allowedTypes = ['application/pdf', 'image/jpeg', 'image/png'];

        if (!allowedTypes.includes(file.mimetype)) {
          return callback(
            new BadRequestException(
              'Giấy phép kinh doanh chỉ chấp nhận PDF, JPG hoặc PNG',
            ),
            false,
          );
        }

        callback(null, true);
      },
    }),
  )
  async submitVerification(
    @CurrentUser() user: any,
    @Body() dto: SubmitVerificationDto,
    @UploadedFile() file: Express.Multer.File,
  ) {
    if (!file) {
      throw new BadRequestException('Vui lòng tải lên giấy phép kinh doanh');
    }

    const filePath = `uploads/business-licenses/${file.filename}`;

    try {
      return await this.employersService.submitVerification(
        user.sub,
        dto,
        filePath,
      );
    } catch (error) {
      try {
        await unlink(join(process.cwd(), filePath));
      } catch {}

      throw error;
    }
  }

  @Get('me/verification/file')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('EMPLOYER')
  async getVerificationFile(@CurrentUser() user: any, @Res() res: Response) {
    const fileUrl = await this.employersService.getVerificationFile(user.sub);
    const filePath = join(process.cwd(), fileUrl);

    return res.sendFile(filePath);
  }

  // =====================================================
  // PUBLIC EMPLOYER DIRECTORY & REVIEWS
  // =====================================================

  @Get()
  listEmployers(@Query() query: ListEmployersDto) {
    return this.employersService.listEmployers(query);
  }

  @Get(':employerId')
  getPublicEmployerDetail(
    @Param('employerId', ParseUUIDPipe) employerId: string,
  ) {
    return this.employersService.getPublicEmployerDetail(employerId);
  }

  @Get(':employerId/my-review-eligibility')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('WORKER')
  getMyReviewEligibility(
    @CurrentUser() user: any,
    @Param('employerId', ParseUUIDPipe) employerId: string,
  ) {
    return this.employersService.getMyReviewEligibility(user.sub, employerId);
  }

  @Post(':employerId/reviews')
  @UseGuards(JwtAuthGuard, RolesGuard)
  @Roles('WORKER')
  submitEmployerReview(
    @CurrentUser() user: any,
    @Param('employerId', ParseUUIDPipe) employerId: string,
    @Body() dto: CreateEmployerReviewDto,
  ) {
    return this.employersService.submitEmployerReview(
      user.sub,
      employerId,
      dto,
    );
  }
}