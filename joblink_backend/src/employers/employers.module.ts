import { Module } from '@nestjs/common';

import { AuthModule } from '../auth/auth.module.js';
import { NotificationsModule } from '../notifications/notifications.module.js';

import { EmployersController } from './employers.controller.js';
import { EmployersService } from './employers.service.js';
import { TaxRegistryAdapter } from './tax-registry.adapter.js';
import { IdentityVerificationAdapter } from './identity-verification.adapter.js';


@Module({
  imports: [AuthModule, NotificationsModule],

  controllers: [EmployersController],

  providers: [
    EmployersService,
    TaxRegistryAdapter,
    IdentityVerificationAdapter,
  ],

  exports: [EmployersService],
})
export class EmployersModule {}
