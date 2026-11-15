import {
  Body,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Put,
  Query,
  UseGuards,
} from '@nestjs/common';
import { CurrentUser } from '../auth/decorators/current-user.decorator.js';
import { Roles } from '../auth/decorators/roles.decorator.js';
import { JwtAuthGuard } from '../auth/guards/jwt-auth.guard.js';
import { RolesGuard } from '../auth/guards/roles.guard.js';
import { CancelServiceOrderDto } from './dto/cancel-service-order.dto.js';
import {
  EmployerEntitlementQueryDto,
  PaymentTransactionQueryDto,
  ServiceOrderQueryDto,
} from './dto/service-commerce-query.dto.js';
import { RevokeEntitlementDto } from './dto/revoke-entitlement.dto.js';
import { ServicePackageDto } from './dto/service-package.dto.js';
import { ServiceCommerceService } from './service-commerce.service.js';

type AuthenticatedUser = { sub: string };

@Controller('admin/service-commerce')
@UseGuards(JwtAuthGuard, RolesGuard)
@Roles('ADMIN')
export class AdminServiceCommerceController {
  constructor(private readonly service: ServiceCommerceService) {}

  @Get('summary')
  getSummary() {
    return this.service.getAdminSummary();
  }

  @Get('packages')
  getPackages() {
    return this.service.getAdminPackages();
  }

  @Post('packages')
  createPackage(@Body() dto: ServicePackageDto) {
    return this.service.createAdminPackage(dto);
  }

  @Put('packages/:id')
  updatePackage(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: ServicePackageDto,
  ) {
    return this.service.updateAdminPackage(id, dto);
  }

  @Get('orders')
  getOrders(@Query() query: ServiceOrderQueryDto) {
    return this.service.getAdminOrders(query);
  }

  @Get('orders/:id')
  getOrder(@Param('id', ParseUUIDPipe) id: string) {
    return this.service.getAdminOrder(id);
  }

  @Patch('orders/:id/cancel')
  cancelOrder(
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CancelServiceOrderDto,
  ) {
    return this.service.cancelAdminOrder(id, dto);
  }

  @Get('transactions')
  getTransactions(@Query() query: PaymentTransactionQueryDto) {
    return this.service.getAdminTransactions(query);
  }

  @Get('entitlements')
  getEntitlements(@Query() query: EmployerEntitlementQueryDto) {
    return this.service.getAdminEntitlements(query);
  }

  @Patch('entitlements/:id/revoke')
  revokeEntitlement(
    @Param('id', ParseUUIDPipe) id: string,
    @CurrentUser() user: AuthenticatedUser,
    @Body() dto: RevokeEntitlementDto,
  ) {
    return this.service.revokeAdminEntitlement(id, user.sub, dto);
  }
}
