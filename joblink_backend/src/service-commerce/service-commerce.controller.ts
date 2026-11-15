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
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { CancelServiceOrderDto } from './dto/cancel-service-order.dto.js';
import { CreatePaymentCheckoutDto } from './dto/create-payment-checkout.dto.js';
import { CreateServiceOrderDto } from './dto/create-service-order.dto.js';
import {
  EmployerEntitlementQueryDto,
  PaymentTransactionQueryDto,
  ServiceOrderQueryDto,
} from './dto/service-commerce-query.dto.js';
import { ServiceCommerceService } from './service-commerce.service.js';

type AuthenticatedUser = { sub: string };

@Controller('employers/me')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('EMPLOYER')
export class ServiceCommerceController {
  constructor(private readonly service: ServiceCommerceService) {}

  @Get('service-commerce/status')
  getCommerceStatus() {
    return this.service.getEmployerCommerceStatus();
  }

  @Get('service-packages')
  getPackages(@CurrentUser() user: AuthenticatedUser) {
    return this.service.getEmployerPackages(user.sub);
  }

  @Post('service-orders')
  createOrder(
    @CurrentUser() user: AuthenticatedUser,
    @Body() dto: CreateServiceOrderDto,
  ) {
    return this.service.createEmployerOrder(user.sub, dto);
  }

  @Post('service-orders/:id/checkout')
  startCheckout(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreatePaymentCheckoutDto,
  ) {
    return this.service.startEmployerCheckout(user.sub, id, dto);
  }

  @Get('service-orders')
  getOrders(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: ServiceOrderQueryDto,
  ) {
    return this.service.getEmployerOrders(user.sub, query);
  }

  @Patch('service-orders/:id/cancel')
  cancelOrder(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CancelServiceOrderDto,
  ) {
    return this.service.cancelEmployerOrder(user.sub, id, dto);
  }

  @Get('service-transactions')
  getTransactions(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: PaymentTransactionQueryDto,
  ) {
    return this.service.getEmployerTransactions(user.sub, query);
  }

  @Get('service-entitlements')
  getEntitlements(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: EmployerEntitlementQueryDto,
  ) {
    return this.service.getEmployerEntitlements(user.sub, query);
  }
}
