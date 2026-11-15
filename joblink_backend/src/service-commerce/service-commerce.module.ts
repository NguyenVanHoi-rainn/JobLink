import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module.js';
import { AdminServiceCommerceController } from './admin-service-commerce.controller.js';
import { ServiceCommerceController } from './service-commerce.controller.js';
import { ServiceCommerceService } from './service-commerce.service.js';

@Module({
  imports: [AuthModule],
  controllers: [
    ServiceCommerceController,
    AdminServiceCommerceController,
  ],
  providers: [ServiceCommerceService],
  exports: [ServiceCommerceService],
})
export class ServiceCommerceModule {}
