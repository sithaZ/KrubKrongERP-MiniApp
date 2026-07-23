import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Post,
  Patch,
  Query,
  Request,
  UseGuards,
  UseInterceptors,
  UploadedFile,
  BadRequestException,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { AuthGuard } from '../auth/auth.guard';
import { Roles } from '../common/decorators/roles.decorator';
import { Role } from '../common/enums/role.enum';
import { RolesGuard } from '../common/guards/roles.guard';
import { CreateKitchenProductDto } from './dto/create-kitchen-product.dto';
import { UpdateKitchenProductDto } from './dto/update-kitchen-product.dto';
import { UpsertDailyLogsDto } from './dto/upsert-daily-logs.dto';
import { CreateStockInDto, UpdateStockInDto } from './dto/stock-in.dto';
import { KitchenService } from './kitchen.service';

@Controller('kitchen')
@UseGuards(AuthGuard, RolesGuard)
@Roles(Role.MANAGER, Role.EMPLOYEE, Role.OWNER, Role.ADMIN, Role.STAFF)
export class KitchenController {
  constructor(private readonly kitchenService: KitchenService) {}

  // ─── Products (master data) ────────────────────────────────────────────────

  /** GET /api/kitchen/products – list all active kitchen ingredient masters */
  @Get('products')
  findAllProducts(@Request() req: any) {
    return this.kitchenService.findAllProducts(req.user);
  }

  /** POST /api/kitchen/products – add a new ingredient master */
  @Post('products')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  createProduct(@Body() dto: CreateKitchenProductDto, @Request() req: any) {
    return this.kitchenService.createProduct(dto, req.user);
  }

  /** POST /api/kitchen/products/upload – bulk import ingredient masters from excel/csv */
  @Post('products/upload')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  @UseInterceptors(FileInterceptor('file'))
  uploadProducts(
    @UploadedFile() file: any,
    @Request() req: any,
  ) {
    if (!file) {
      throw new BadRequestException('No file uploaded');
    }
    return this.kitchenService.importProductsFromExcel(file.buffer, req.user);
  }

  /** PATCH /api/kitchen/products/:id – update an ingredient master */
  @Patch('products/:id')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  updateProduct(
    @Param('id') id: string,
    @Body() dto: UpdateKitchenProductDto,
    @Request() req: any,
  ) {
    return this.kitchenService.updateProduct(id, dto, req.user);
  }

  /** DELETE /api/kitchen/products/:id – soft-delete an ingredient master */
  @Delete('products/:id')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  deleteProduct(@Param('id') id: string, @Request() req: any) {
    return this.kitchenService.deleteProduct(id, req.user);
  }

  // ─── Daily Logs ────────────────────────────────────────────────────────────

  /**
   * GET /api/kitchen/daily?date=YYYY-MM-DD
   * Returns all products merged with their log entries for the given date.
   */
  @Get('daily')
  getDailySheet(
    @Query('date') date: string,
    @Request() req: any,
  ) {
    // Default to today (server-side) if no date provided
    const resolvedDate = date ?? new Date().toISOString().split('T')[0];
    return this.kitchenService.getDailySheet(req.user, resolvedDate);
  }

  /**
   * POST /api/kitchen/daily
   * Upserts the full daily log sheet for the given date.
   * Body: { date: "YYYY-MM-DD", logs: [...] }
   */
  @Post('daily')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  upsertDailyLogs(@Body() dto: UpsertDailyLogsDto, @Request() req: any) {
    return this.kitchenService.upsertDailyLogs(dto, req.user);
  }

  // ─── Stock-In ──────────────────────────────────────────────────────────────

  /** POST /api/kitchen/stock-in – create a stock-in (purchase) entry */
  @Post('stock-in')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  createStockIn(@Body() dto: CreateStockInDto, @Request() req: any) {
    return this.kitchenService.createStockIn(dto, req.user);
  }

  /** GET /api/kitchen/stock-in?date=YYYY-MM-DD – list stock-ins for a date */
  @Get('stock-in')
  getStockIns(
    @Query('date') date: string,
    @Query('from') from: string,
    @Query('to') to: string,
    @Request() req: any,
  ) {
    if (from && to) {
      return this.kitchenService.getStockInsByRange(req.user, from, to);
    }
    const resolvedDate = date ?? new Date().toISOString().split('T')[0];
    return this.kitchenService.getStockIns(req.user, resolvedDate);
  }

  /** PATCH /api/kitchen/stock-in/:id – update a stock-in entry */
  @Patch('stock-in/:id')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  updateStockIn(
    @Param('id') id: string,
    @Body() dto: UpdateStockInDto,
    @Request() req: any,
  ) {
    return this.kitchenService.updateStockIn(id, dto, req.user);
  }

  /** DELETE /api/kitchen/stock-in/:id – delete a stock-in entry */
  @Delete('stock-in/:id')
  @Roles(Role.MANAGER, Role.OWNER, Role.ADMIN)
  deleteStockIn(@Param('id') id: string, @Request() req: any) {
    return this.kitchenService.deleteStockIn(id, req.user);
  }
}

