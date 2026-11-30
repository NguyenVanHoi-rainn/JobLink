import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { NotificationsModule } from '../notifications/notifications.module.js';
import { ChatModule } from '../chat/chat.module.js';

import { JobsController } from './jobs.controller.js';
import { WorkerJobsController } from './worker-jobs.controller.js';

import { JobsService } from './jobs.service.js';
import { TalentInviteService } from './talent-invite.service.js';

@Module({
  imports: [
    AuthModule,
    NotificationsModule,
    ChatModule,
  ],

  controllers: [
    JobsController,
    WorkerJobsController,
  ],

  providers: [
    JobsService,
    TalentInviteService,
  ],

  exports: [
    JobsService,
    TalentInviteService,
  ],
})
export class JobsModule {}