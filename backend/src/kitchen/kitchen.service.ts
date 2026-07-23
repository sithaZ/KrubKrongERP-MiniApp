import {
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { Role } from '../common/enums/role.enum';
import { normalizeRole } from '../common/utils/role.utils';
import { KitchenDailyLog } from './entities/kitchen-daily-log.entity';
import { KitchenProduct } from './entities/kitchen-product.entity';
import { KitchenStockIn } from './entities/kitchen-stock-in.entity';
import { CreateKitchenProductDto } from './dto/create-kitchen-product.dto';
import { UpdateKitchenProductDto } from './dto/update-kitchen-product.dto';
import { UpsertDailyLogsDto } from './dto/upsert-daily-logs.dto';
import { CreateStockInDto, UpdateStockInDto } from './dto/stock-in.dto';
import * as XLSX from 'xlsx';

type RequestUser = {
  userId: string;
  role?: string;
  companyId?: string | null;
};

@Injectable()
export class KitchenService {
  constructor(
    @InjectModel(KitchenProduct.name)
    private readonly productModel: Model<KitchenProduct>,
    @InjectModel(KitchenDailyLog.name)
    private readonly logModel: Model<KitchenDailyLog>,
    @InjectModel(KitchenStockIn.name)
    private readonly stockInModel: Model<KitchenStockIn>,
  ) {}

  // ─── RBAC helpers ──────────────────────────────────────────────────────────

  private isAdmin(user: RequestUser) {
    return user.role?.toUpperCase() === Role.ADMIN;
  }

  private isManagerLike(user: RequestUser) {
    const role = normalizeRole(user.role);
    return role === Role.MANAGER || role === Role.OWNER || this.isAdmin(user);
  }

  private buildCompanyFilter(user: RequestUser) {
    if (this.isAdmin(user)) return {};
    if (!user.companyId)
      throw new ForbiddenException('This account is missing company access');
    return { companyId: new Types.ObjectId(user.companyId) };
  }

  private resolveCompanyId(user: RequestUser, overrideId?: string) {
    if (this.isAdmin(user)) {
      return overrideId ? new Types.ObjectId(overrideId) : undefined;
    }
    if (!user.companyId)
      throw new ForbiddenException('This account is missing company access');
    return new Types.ObjectId(user.companyId);
  }

  // ─── KitchenProduct CRUD ───────────────────────────────────────────────────

  async findAllProducts(user: RequestUser) {
    const filter = { ...this.buildCompanyFilter(user), isActive: true };
    const products = await this.productModel.find(filter).sort({ categoryName: 1, name: 1 }).exec();
    return products.map((p) => this.mapProduct(p));
  }

  async createProduct(dto: CreateKitchenProductDto, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can manage kitchen products');

    const companyId = this.resolveCompanyId(user, dto.companyId);
    const createdBy = Types.ObjectId.isValid(user.userId)
      ? new Types.ObjectId(user.userId)
      : undefined;

    const product = await this.productModel.create({
      name: dto.name.trim(),
      categoryName: dto.categoryName.trim(),
      unit: dto.unit.trim(),
      minimumStock: dto.minimumStock ?? 0,
      companyId,
      parentId: dto.parentId ? new Types.ObjectId(dto.parentId) : undefined,
      createdBy,
    });

    return this.mapProduct(product);
  }

  async updateProduct(id: string, dto: UpdateKitchenProductDto, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can update kitchen products');

    const updateFields: any = {};
    if (dto.name !== undefined) updateFields.name = dto.name.trim();
    if (dto.categoryName !== undefined) updateFields.categoryName = dto.categoryName.trim();
    if (dto.unit !== undefined) updateFields.unit = dto.unit.trim();
    if (dto.minimumStock !== undefined) updateFields.minimumStock = dto.minimumStock;
    if (dto.parentId !== undefined) {
      updateFields.parentId = dto.parentId ? new Types.ObjectId(dto.parentId) : null;
    }

    const product = await this.productModel.findOneAndUpdate(
      { _id: id, ...this.buildCompanyFilter(user) },
      { $set: updateFields },
      { new: true },
    );

    if (!product) throw new NotFoundException('Kitchen product not found');
    return this.mapProduct(product);
  }

  async deleteProduct(id: string, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can delete kitchen products');

    const product = await this.productModel.findOneAndUpdate(
      { _id: id, ...this.buildCompanyFilter(user) },
      { isActive: false },
      { new: true },
    );

    if (!product) throw new NotFoundException('Kitchen product not found');
    return { success: true };
  }

  // ─── Daily Log Endpoints ───────────────────────────────────────────────────

  /**
   * Returns all active kitchen products joined with their log for the given date.
   * Products with no log entry for that day still appear with zero-filled values.
   */
  async getDailySheet(user: RequestUser, date: string) {
    const companyFilter = this.buildCompanyFilter(user);
    const companyId = user.companyId
      ? new Types.ObjectId(user.companyId)
      : undefined;

    // 1. Fetch all active products for this company
    const allProducts = await this.productModel
      .find({ ...companyFilter, isActive: true })
      .exec();

    if (allProducts.length === 0) return [];

    // Separate parents and children
    const parents = allProducts.filter((p) => !p.parentId);
    const children = allProducts.filter((p) => !!p.parentId);


    // Sort parents by categoryName, then name
    parents.sort((a, b) => {
      const catCompare = a.categoryName.localeCompare(b.categoryName);
      if (catCompare !== 0) return catCompare;
      return a.name.localeCompare(b.name);
    });

    // Group children by parentId
    const childrenMap = new Map<string, KitchenProduct[]>();
    for (const child of children) {
      const pId = child.parentId!.toString();
      if (!childrenMap.has(pId)) {
        childrenMap.set(pId, []);
      }
      childrenMap.get(pId)!.push(child);
    }

    // Sort children under each parent by name
    for (const [pId, list] of childrenMap.entries()) {
      list.sort((a, b) => a.name.localeCompare(b.name));
    }

    // Interleave parents and their children
    const orderedProducts: KitchenProduct[] = [];
    for (const parent of parents) {
      orderedProducts.push(parent);
      const subProducts = childrenMap.get(parent._id.toString());
      if (subProducts) {
        orderedProducts.push(...subProducts);
      }
    }

    // Any children that were orphaned (parent not found / inactive) should still be appended
    for (const child of children) {
      if (!orderedProducts.some((p) => p._id.toString() === child._id.toString())) {
        orderedProducts.push(child);
      }
    }

    const productIds = orderedProducts.map((p) => p._id);

    // 2. Fetch all logs for this date in one query
    const logFilter: any = { logDate: date, kitchenProductId: { $in: productIds } };
    if (companyId) logFilter.companyId = companyId;
    const logs = await this.logModel.find(logFilter).exec();

    // 3. Calculate yesterday's date string safely without timezone offsets
    const parts = date.split('-');
    const year = parseInt(parts[0], 10);
    const month = parseInt(parts[1], 10) - 1; // 0-based
    const day = parseInt(parts[2], 10);
    const d = new Date(Date.UTC(year, month, day));
    d.setUTCDate(d.getUTCDate() - 1);
    const yesterdayStr = d.toISOString().split('T')[0];

    // Fetch yesterday's logs in one query
    const yesterdayLogFilter: any = { logDate: yesterdayStr, kitchenProductId: { $in: productIds } };
    if (companyId) yesterdayLogFilter.companyId = companyId;
    const yesterdayLogs = await this.logModel.find(yesterdayLogFilter).exec();

    // 4. Build lookup maps
    const logMap = new Map<string, KitchenDailyLog>();
    for (const log of logs) {
      logMap.set(log.kitchenProductId.toString(), log);
    }

    const yesterdayLogMap = new Map<string, KitchenDailyLog>();
    for (const log of yesterdayLogs) {
      yesterdayLogMap.set(log.kitchenProductId.toString(), log);
    }

    // 5. Merge products with their logs
    let parentCount = 0;
    return orderedProducts.map((product) => {
      const log = logMap.get(product._id.toString());
      
      let opening = 0;
      if (log) {
        // If a log for today already exists, use its stored openingStock (which could be edited)
        opening = log.openingStock;
      } else {
        // If no log exists for today, default to yesterday's closing stock
        const yesterdayLog = yesterdayLogMap.get(product._id.toString());
        if (yesterdayLog) {
          const yesterdayAvailable = yesterdayLog.openingStock + yesterdayLog.purchased;
          const yesterdayClosing = yesterdayAvailable - yesterdayLog.used - yesterdayLog.waste;
          opening = Math.max(0, yesterdayClosing);
        }
      }

      const purchased = log?.purchased ?? 0;
      const used = log?.used ?? 0;
      const waste = log?.waste ?? 0;

      const isSub = !!product.parentId;
      if (!isSub) {
        parentCount++;
      }

      return {
        no: isSub ? null : parentCount,
        kitchenProductId: product._id.toString(),
        name: product.name,
        categoryName: product.categoryName,
        unit: product.unit,
        minimumStock: product.minimumStock,
        // Editable log fields
        openingStock: opening,
        purchased,
        used,
        waste,
        remarks: log?.remarks ?? '',
        // Derived (computed also on server for reference)
        availableStock: opening + purchased,
        closingStock: Math.max(0, opening + purchased - used - waste),
        logId: log?._id?.toString() ?? null,
        parentId: product.parentId?.toString() ?? null,
        isSubProduct: isSub,
      };
    });
  }

  /**
   * Upserts all log entries for a given date atomically.
   * Uses MongoDB findOneAndUpdate with upsert:true to avoid race conditions.
   */
  async upsertDailyLogs(dto: UpsertDailyLogsDto, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can save kitchen logs');

    const companyId = this.resolveCompanyId(user);
    const updatedBy = Types.ObjectId.isValid(user.userId)
      ? new Types.ObjectId(user.userId)
      : undefined;

    const results = await Promise.all(
      dto.logs.map((entry) => {
        const filter = {
          kitchenProductId: new Types.ObjectId(entry.kitchenProductId),
          logDate: dto.date,
          ...(companyId ? { companyId } : {}),
        };

        const updateData = {
          $set: {
            openingStock: entry.openingStock,
            purchased: entry.purchased,
            used: entry.used,
            waste: entry.waste,
            remarks: entry.remarks?.trim() ?? '',
            updatedBy,
          },
        };

        return this.logModel.findOneAndUpdate(filter, updateData, {
          upsert: true,
          new: true,
        });
      }),
    );

    return { saved: results.length, date: dto.date };
  }

  async importProductsFromExcel(fileBuffer: Buffer, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can import kitchen products');

    const companyId = this.resolveCompanyId(user);
    const createdBy = Types.ObjectId.isValid(user.userId)
      ? new Types.ObjectId(user.userId)
      : undefined;

    const workbook = XLSX.read(fileBuffer, { type: 'buffer' });
    const sheetName = workbook.SheetNames[0];
    const sheet = workbook.Sheets[sheetName];
    const rows = XLSX.utils.sheet_to_json<any>(sheet);

    let imported = 0;
    let updated = 0;
    let skipped = 0;

    for (const row of rows) {
      // Resolve name
      const name = (
        row['name'] ??
        row['Name'] ??
        row['Product Name'] ??
        row['product name'] ??
        ''
      ).toString().trim();

      // Resolve category
      const categoryName = (
        row['categoryName'] ??
        row['category'] ??
        row['Category'] ??
        row['Category Name'] ??
        row['category name'] ??
        ''
      ).toString().trim();

      // Resolve unit
      const unit = (
        row['unit'] ??
        row['Unit'] ??
        row['Unit of Measurement'] ??
        'pcs'
      ).toString().trim();

      // Resolve minimum stock
      const minStockRaw =
        row['minimumStock'] ??
        row['minStock'] ??
        row['Min Stock'] ??
        row['min stock'] ??
        row['Minimum Stock'] ??
        row['minimum stock'] ??
        0;
      const minimumStock = Math.max(0, parseFloat(minStockRaw) || 0);

      // Skip invalid rows
      if (!name || !categoryName) {
        skipped++;
        continue;
      }

      // Check if product with this name already exists in this company
      const existingProduct = await this.productModel.findOne({
        name: new RegExp('^' + name.replace(/[-\/\\^$*+?.()|[\]{}]/g, '\\$&') + '$', 'i'),
        companyId,
        isActive: true,
      });

      if (existingProduct) {
        // Update existing product
        existingProduct.categoryName = categoryName;
        existingProduct.unit = unit;
        existingProduct.minimumStock = minimumStock;
        await existingProduct.save();
        updated++;
      } else {
        // Create new product
        await this.productModel.create({
          name,
          categoryName,
          unit,
          minimumStock,
          companyId,
          createdBy,
        });
        imported++;
      }
    }

    return { imported, updated, skipped };
  }

  // ─── Stock-In CRUD ────────────────────────────────────────────────────────

  /**
   * Helper: atomically increment (or decrement) the `purchased` field
   * on a daily log. Creates the log if it doesn't exist yet.
   */
  private async adjustDailyLogPurchased(
    kitchenProductId: string | Types.ObjectId,
    date: string,
    delta: number,
    companyId?: Types.ObjectId,
  ) {
    const filter: any = {
      kitchenProductId: new Types.ObjectId(kitchenProductId.toString()),
      logDate: date,
    };
    if (companyId) filter.companyId = companyId;

    await this.logModel.findOneAndUpdate(
      filter,
      {
        $inc: { purchased: delta },
        $setOnInsert: { openingStock: 0, used: 0, waste: 0, remarks: '' },
      },
      { upsert: true, new: true },
    );
  }

  async createStockIn(dto: CreateStockInDto, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can create stock-in entries');

    const companyId = this.resolveCompanyId(user);
    const createdBy = Types.ObjectId.isValid(user.userId)
      ? new Types.ObjectId(user.userId)
      : undefined;

    // Look up the product to snapshot its data
    const product = await this.productModel.findById(dto.kitchenProductId);
    if (!product) throw new NotFoundException('Kitchen product not found');

    const totalPriceRiel = dto.quantity * (dto.unitPriceRiel ?? 0);
    const totalPriceDollar = dto.quantity * (dto.unitPriceDollar ?? 0);

    const subDistributions = (dto.subDistributions ?? []).map((sub) => ({
      kitchenProductId: new Types.ObjectId(sub.kitchenProductId),
      name: sub.name,
      quantity: sub.quantity,
      unit: sub.unit,
    }));

    const stockIn = await this.stockInModel.create({
      kitchenProductId: new Types.ObjectId(dto.kitchenProductId),
      date: dto.date,
      categoryName: product.categoryName,
      productName: product.name,
      stockInUnit: dto.stockInUnit.trim(),
      quantity: dto.quantity,
      unitPriceRiel: dto.unitPriceRiel ?? 0,
      unitPriceDollar: dto.unitPriceDollar ?? 0,
      totalPriceRiel,
      totalPriceDollar,
      remark: dto.remark?.trim() ?? '',
      c2sQuantity: dto.c2sQuantity,
      c2sUnit: dto.c2sUnit.trim(),
      subDistributions,
      companyId,
      createdBy,
    });

    // Update daily log: parent's purchased
    await this.adjustDailyLogPurchased(
      dto.kitchenProductId,
      dto.date,
      dto.c2sQuantity,
      companyId,
    );

    // Update daily log: each sub-ingredient's purchased
    for (const sub of subDistributions) {
      await this.adjustDailyLogPurchased(
        sub.kitchenProductId,
        dto.date,
        sub.quantity,
        companyId,
      );
    }

    return this.mapStockIn(stockIn);
  }

  async getStockIns(user: RequestUser, date: string) {
    const companyFilter = this.buildCompanyFilter(user);
    const entries = await this.stockInModel
      .find({ ...companyFilter, date })
      .sort({ createdAt: -1 })
      .exec();
    return entries.map((e) => this.mapStockIn(e));
  }

  async getStockInsByRange(user: RequestUser, from: string, to: string) {
    const companyFilter = this.buildCompanyFilter(user);
    const entries = await this.stockInModel
      .find({ ...companyFilter, date: { $gte: from, $lte: to } })
      .sort({ date: -1, createdAt: -1 })
      .exec();
    return entries.map((e) => this.mapStockIn(e));
  }

  async updateStockIn(id: string, dto: UpdateStockInDto, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can update stock-in entries');

    const existing = await this.stockInModel.findOne({
      _id: id,
      ...this.buildCompanyFilter(user),
    });
    if (!existing) throw new NotFoundException('Stock-in entry not found');

    const companyId = existing.companyId;

    // 1. Reverse old values from daily logs
    await this.adjustDailyLogPurchased(
      existing.kitchenProductId,
      existing.date,
      -existing.c2sQuantity,
      companyId,
    );
    for (const sub of existing.subDistributions) {
      await this.adjustDailyLogPurchased(
        sub.kitchenProductId,
        existing.date,
        -sub.quantity,
        companyId,
      );
    }

    // 2. Apply updates
    if (dto.stockInUnit !== undefined) existing.stockInUnit = dto.stockInUnit.trim();
    if (dto.quantity !== undefined) existing.quantity = dto.quantity;
    if (dto.unitPriceRiel !== undefined) existing.unitPriceRiel = dto.unitPriceRiel;
    if (dto.unitPriceDollar !== undefined) existing.unitPriceDollar = dto.unitPriceDollar;
    if (dto.remark !== undefined) existing.remark = dto.remark.trim();
    if (dto.c2sQuantity !== undefined) existing.c2sQuantity = dto.c2sQuantity;
    if (dto.c2sUnit !== undefined) existing.c2sUnit = dto.c2sUnit.trim();
    if (dto.subDistributions !== undefined) {
      existing.subDistributions = dto.subDistributions.map((sub) => ({
        kitchenProductId: new Types.ObjectId(sub.kitchenProductId),
        name: sub.name,
        quantity: sub.quantity,
        unit: sub.unit,
      }));
    }

    existing.totalPriceRiel = existing.quantity * existing.unitPriceRiel;
    existing.totalPriceDollar = existing.quantity * existing.unitPriceDollar;

    await existing.save();

    // 3. Apply new values to daily logs
    await this.adjustDailyLogPurchased(
      existing.kitchenProductId,
      existing.date,
      existing.c2sQuantity,
      companyId,
    );
    for (const sub of existing.subDistributions) {
      await this.adjustDailyLogPurchased(
        sub.kitchenProductId,
        existing.date,
        sub.quantity,
        companyId,
      );
    }

    return this.mapStockIn(existing);
  }

  async deleteStockIn(id: string, user: RequestUser) {
    if (!this.isManagerLike(user))
      throw new ForbiddenException('Only managers can delete stock-in entries');

    const existing = await this.stockInModel.findOne({
      _id: id,
      ...this.buildCompanyFilter(user),
    });
    if (!existing) throw new NotFoundException('Stock-in entry not found');

    const companyId = existing.companyId;

    // Reverse purchased values from daily logs
    await this.adjustDailyLogPurchased(
      existing.kitchenProductId,
      existing.date,
      -existing.c2sQuantity,
      companyId,
    );
    for (const sub of existing.subDistributions) {
      await this.adjustDailyLogPurchased(
        sub.kitchenProductId,
        existing.date,
        -sub.quantity,
        companyId,
      );
    }

    await this.stockInModel.deleteOne({ _id: id });
    return { success: true };
  }

  // ─── Mappers ───────────────────────────────────────────────────────────────

  private mapProduct(product: KitchenProduct) {
    return {
      id: product._id.toString(),
      name: product.name,
      categoryName: product.categoryName,
      unit: product.unit,
      minimumStock: product.minimumStock,
      isActive: product.isActive,
      companyId: product.companyId?.toString() ?? null,
      parentId: product.parentId?.toString() ?? null,
      createdAt: product.createdAt,
    };
  }

  private mapStockIn(entry: KitchenStockIn) {
    return {
      id: entry._id.toString(),
      kitchenProductId: entry.kitchenProductId.toString(),
      date: entry.date,
      categoryName: entry.categoryName,
      productName: entry.productName,
      stockInUnit: entry.stockInUnit,
      quantity: entry.quantity,
      unitPriceRiel: entry.unitPriceRiel,
      unitPriceDollar: entry.unitPriceDollar,
      totalPriceRiel: entry.totalPriceRiel,
      totalPriceDollar: entry.totalPriceDollar,
      remark: entry.remark,
      c2sQuantity: entry.c2sQuantity,
      c2sUnit: entry.c2sUnit,
      subDistributions: entry.subDistributions.map((sub) => ({
        kitchenProductId: sub.kitchenProductId.toString(),
        name: sub.name,
        quantity: sub.quantity,
        unit: sub.unit,
      })),
      companyId: entry.companyId?.toString() ?? null,
      createdAt: entry.createdAt,
    };
  }
}
// force rebuild

