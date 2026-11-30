import { Module } from '@nestjs/common';
import { QuickRatingsController } from './quick-ratings.controller.js';
import { QuickRatingsService } from './quick-ratings.service.js';
import { PrismaModule } from '../prisma/prisma.module.js';
import { NotificationsModule } from '../notifications/notifications.module.js';
import { AuthModule } from '../auth/auth.module.js';

@Module({
  imports: [PrismaModule, NotificationsModule, AuthModule],
  controllers: [QuickRatingsController],
  providers: [QuickRatingsService],
  exports: [QuickRatingsService],
})
export class QuickRatingsModule {}