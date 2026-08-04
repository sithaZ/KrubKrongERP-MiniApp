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
   * Helper: finds the most recent daily log for a product *before* the given date.
   * Returns the computed closing stock, or 0 if no previous log exists.
   */
  private async getCarryForwardClosing(
    kitchenProductId: Types.ObjectId,
    beforeDate: string,
    companyId?: Types.ObjectId,
  ): Promise<number> {
    const filter: any = {
      kitchenProductId,
      logDate: { $lt: beforeDate },
    };
    if (companyId) filter.companyId = companyId;

    const prevLog = await this.logModel
      .findOne(filter)
      .sort({ logDate: -1 })
      .exec();

    if (!prevLog) return 0;

    const available = prevLog.openingStock + prevLog.purchased + (prevLog.c2s || 0);
    const closing = available - prevLog.used - prevLog.waste;
    return Math.max(0, closing);
  }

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

    // 3. Build today's log lookup map
    const logMap = new Map<string, KitchenDailyLog>();
    for (const log of logs) {
      logMap.set(log.kitchenProductId.toString(), log);
    }

    // 4. For products WITHOUT a today-log, find the most recent previous log.
    //    Batch-fetch the single most recent log per product (before this date).
    const productsNeedingCarryForward = orderedProducts.filter(
      (p) => !logMap.has(p._id.toString()),
    );

    // Use aggregation to get the most recent log per product in a single query
    const carryForwardMap = new Map<string, number>();
    if (productsNeedingCarryForward.length > 0) {
      const cfProductIds = productsNeedingCarryForward.map((p) => p._id);
      const cfFilter: any = {
        kitchenProductId: { $in: cfProductIds },
        logDate: { $lt: date },
      };
      if (companyId) cfFilter.companyId = companyId;

      const prevLogs = await this.logModel.aggregate([
        { $match: cfFilter },
        { $sort: { logDate: -1 } },
        {
          $group: {
            _id: '$kitchenProductId',
            openingStock: { $first: '$openingStock' },
            purchased: { $first: '$purchased' },
            c2s: { $first: '$c2s' },
            used: { $first: '$used' },
            waste: { $first: '$waste' },
          },
        },
      ]);

      for (const prev of prevLogs) {
        const available = prev.openingStock + prev.purchased + (prev.c2s || 0);
        const closing = available - prev.used - prev.waste;
        carryForwardMap.set(prev._id.toString(), Math.max(0, closing));
      }
    }

    // 5. Merge products with their logs
    let parentCount = 0;
    let subCount = 0;
    return orderedProducts.map((product) => {
      const log = logMap.get(product._id.toString());
      
      let opening = 0;
      if (log) {
        // If a log for today already exists, use its stored openingStock (which could be edited)
        opening = log.openingStock;
      } else {
        // Use carry-forward from the most recent previous log (handles gaps/weekends)
        opening = carryForwardMap.get(product._id.toString()) ?? 0;
      }

      const purchased = log?.purchased ?? 0;
      const c2s = log?.c2s ?? 0;
      const used = log?.used ?? 0;
      const waste = log?.waste ?? 0;

      const isSub = !!product.parentId;
      let displayNo: string;
      if (!isSub) {
        parentCount++;
        subCount = 0;
        displayNo = `${parentCount}`;
      } else {
        subCount++;
        displayNo = `${parentCount}.${subCount}`;
      }

      return {
        no: displayNo,
        kitchenProductId: product._id.toString(),
        name: product.name,
        categoryName: product.categoryName,
        unit: product.unit,
        minimumStock: product.minimumStock,
        // Editable log fields
        openingStock: opening,
        purchased,
        c2s,
        used,
        waste,
        remarks: log?.remarks ?? '',
        // Derived (computed also on server for reference)
        availableStock: opening + purchased + c2s,
        closingStock: Math.max(0, opening + purchased + c2s - used - waste),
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
   * When creating a new log, carries forward closing stock from the most recent previous day.
   */
  private async adjustDailyLogPurchased(
    kitchenProductId: string | Types.ObjectId,
    date: string,
    delta: number,
    companyId?: Types.ObjectId,
  ) {
    const productOid = new Types.ObjectId(kitchenProductId.toString());
    const filter: any = {
      kitchenProductId: productOid,
      logDate: date,
    };
    if (companyId) filter.companyId = companyId;

    // Check if a log already exists for this product+date
    const existingLog = await this.logModel.findOne(filter).exec();

    if (existingLog) {
      // Log exists – just increment purchased
      await this.logModel.findOneAndUpdate(
        filter,
        { $inc: { purchased: delta } },
        { new: true },
      );
    } else {
      // No log yet for today – carry forward opening stock from most recent previous day
      const carryForward = await this.getCarryForwardClosing(
        productOid,
        date,
        companyId,
      );

      await this.logModel.findOneAndUpdate(
        filter,
        {
          $inc: { purchased: delta },
          $setOnInsert: {
            openingStock: carryForward,
            used: 0,
            waste: 0,
            remarks: '',
          },
        },
        { upsert: true, new: true },
      );
    }
  }

  private async adjustDailyLogC2S(
    kitchenProductId: string | Types.ObjectId,
    date: string,
    delta: number,
    companyId?: Types.ObjectId,
  ): Promise<void> {
    if (delta === 0) return;
    const productOid =
      typeof kitchenProductId === 'string'
        ? new Types.ObjectId(kitchenProductId)
        : kitchenProductId;

    const filter: any = {
      kitchenProductId: productOid,
      logDate: date,
    };
    if (companyId) filter.companyId = companyId;

    const existingLog = await this.logModel.findOne(filter).exec();

    if (existingLog) {
      await this.logModel.findOneAndUpdate(
        filter,
        { $inc: { c2s: delta } },
        { new: true },
      );
    } else {
      const carryForward = await this.getCarryForwardClosing(
        productOid,
        date,
        companyId,
      );

      await this.logModel.findOneAndUpdate(
        filter,
        {
          $inc: { c2s: delta },
          $setOnInsert: {
            openingStock: carryForward,
            purchased: 0,
            used: 0,
            waste: 0,
            remarks: '',
          },
        },
        { upsert: true, new: true },
      );
    }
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

    // Calculate prices supporting both total prices and unit prices
    let totalPriceRiel = 0;
    let unitPriceRiel = 0;
    if (dto.totalPriceRiel !== undefined && dto.totalPriceRiel !== null) {
      totalPriceRiel = dto.totalPriceRiel;
      unitPriceRiel = dto.quantity > 0 ? totalPriceRiel / dto.quantity : 0;
    } else {
      unitPriceRiel = dto.unitPriceRiel ?? 0;
      totalPriceRiel = dto.quantity * unitPriceRiel;
    }

    let totalPriceDollar = 0;
    let unitPriceDollar = 0;
    if (dto.totalPriceDollar !== undefined && dto.totalPriceDollar !== null) {
      totalPriceDollar = dto.totalPriceDollar;
      unitPriceDollar = dto.quantity > 0 ? totalPriceDollar / dto.quantity : 0;
    } else {
      unitPriceDollar = dto.unitPriceDollar ?? 0;
      totalPriceDollar = dto.quantity * unitPriceDollar;
    }

    const c2sDate = dto.c2sDate?.trim() || dto.date;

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
      unitPriceRiel,
      unitPriceDollar,
      totalPriceRiel,
      totalPriceDollar,
      remark: dto.remark?.trim() ?? '',
      c2sQuantity: dto.c2sQuantity,
      c2sUnit: dto.c2sUnit.trim(),
      c2sDate,
      subDistributions,
      companyId,
      createdBy,
    });

    // 1. Purchased: Add to Stock-In date log for parent
    await this.adjustDailyLogPurchased(
      dto.kitchenProductId,
      dto.date,
      dto.quantity,
      companyId,
    );

    // 2. C2S: Apply conversions on c2sDate
    const totalSubQty = subDistributions.reduce((sum, s) => sum + s.quantity, 0);
    if (subDistributions.length > 0) {
      // Deduct converted quantity from parent item on c2sDate
      await this.adjustDailyLogC2S(
        dto.kitchenProductId,
        c2sDate,
        -totalSubQty,
        companyId,
      );
      // Add converted quantity to sub-ingredients on c2sDate
      for (const sub of subDistributions) {
        await this.adjustDailyLogC2S(
          sub.kitchenProductId,
          c2sDate,
          sub.quantity,
          companyId,
        );
      }
    } else if (dto.c2sQuantity > 0) {
      // Direct conversion into self
      await this.adjustDailyLogC2S(
        dto.kitchenProductId,
        c2sDate,
        dto.c2sQuantity,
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

    // 1. Reverse old purchased from old stock-in date
    await this.adjustDailyLogPurchased(
      existing.kitchenProductId,
      existing.date,
      -existing.quantity,
      companyId,
    );

    // 2. Reverse old C2S from old c2sDate
    const oldC2sDate = existing.c2sDate || existing.date;
    const oldSubTotal = (existing.subDistributions || []).reduce(
      (acc, s) => acc + s.quantity,
      0,
    );

    if (existing.subDistributions && existing.subDistributions.length > 0) {
      await this.adjustDailyLogC2S(
        existing.kitchenProductId,
        oldC2sDate,
        oldSubTotal,
        companyId,
      );
      for (const sub of existing.subDistributions) {
        await this.adjustDailyLogC2S(
          sub.kitchenProductId,
          oldC2sDate,
          -sub.quantity,
          companyId,
        );
      }
    } else if (existing.c2sQuantity > 0) {
      await this.adjustDailyLogC2S(
        existing.kitchenProductId,
        oldC2sDate,
        -existing.c2sQuantity,
        companyId,
      );
    }

    // Apply model updates
    if (dto.stockInUnit !== undefined) existing.stockInUnit = dto.stockInUnit.trim();
    if (dto.quantity !== undefined) existing.quantity = dto.quantity;
    if (dto.remark !== undefined) existing.remark = dto.remark.trim();
    if (dto.c2sQuantity !== undefined) existing.c2sQuantity = dto.c2sQuantity;
    if (dto.c2sUnit !== undefined) existing.c2sUnit = dto.c2sUnit.trim();
    if (dto.c2sDate !== undefined) existing.c2sDate = dto.c2sDate.trim();
    if (dto.subDistributions !== undefined) {
      existing.subDistributions = dto.subDistributions.map((sub) => ({
        kitchenProductId: new Types.ObjectId(sub.kitchenProductId),
        name: sub.name,
        quantity: sub.quantity,
        unit: sub.unit,
      }));
    }

    if (dto.totalPriceRiel !== undefined) {
      existing.totalPriceRiel = dto.totalPriceRiel;
      existing.unitPriceRiel = existing.quantity > 0 ? dto.totalPriceRiel / existing.quantity : 0;
    } else if (dto.unitPriceRiel !== undefined) {
      existing.unitPriceRiel = dto.unitPriceRiel;
      existing.totalPriceRiel = existing.quantity * dto.unitPriceRiel;
    } else {
      existing.totalPriceRiel = existing.quantity * existing.unitPriceRiel;
    }

    if (dto.totalPriceDollar !== undefined) {
      existing.totalPriceDollar = dto.totalPriceDollar;
      existing.unitPriceDollar = existing.quantity > 0 ? dto.totalPriceDollar / existing.quantity : 0;
    } else if (dto.unitPriceDollar !== undefined) {
      existing.unitPriceDollar = dto.unitPriceDollar;
      existing.totalPriceDollar = existing.quantity * dto.unitPriceDollar;
    } else {
      existing.totalPriceDollar = existing.quantity * existing.unitPriceDollar;
    }

    await existing.save();

    const newC2sDate = existing.c2sDate || existing.date;

    // 3. Apply new purchased to new stock-in date
    await this.adjustDailyLogPurchased(
      existing.kitchenProductId,
      existing.date,
      existing.quantity,
      companyId,
    );

    // 4. Apply new C2S to new c2sDate
    const newSubTotal = (existing.subDistributions || []).reduce(
      (acc, s) => acc + s.quantity,
      0,
    );

    if (existing.subDistributions && existing.subDistributions.length > 0) {
      await this.adjustDailyLogC2S(
        existing.kitchenProductId,
        newC2sDate,
        -newSubTotal,
        companyId,
      );
      for (const sub of existing.subDistributions) {
        await this.adjustDailyLogC2S(
          sub.kitchenProductId,
          newC2sDate,
          sub.quantity,
          companyId,
        );
      }
    } else if (existing.c2sQuantity > 0) {
      await this.adjustDailyLogC2S(
        existing.kitchenProductId,
        newC2sDate,
        existing.c2sQuantity,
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

    // Reverse purchased from stock-in purchase date
    await this.adjustDailyLogPurchased(
      existing.kitchenProductId,
      existing.date,
      -existing.quantity,
      companyId,
    );

    // Reverse C2S from c2sDate
    const targetC2sDate = existing.c2sDate || existing.date;
    const subTotal = (existing.subDistributions || []).reduce(
      (acc, s) => acc + s.quantity,
      0,
    );

    if (existing.subDistributions && existing.subDistributions.length > 0) {
      await this.adjustDailyLogC2S(
        existing.kitchenProductId,
        targetC2sDate,
        subTotal,
        companyId,
      );
      for (const sub of existing.subDistributions) {
        await this.adjustDailyLogC2S(
          sub.kitchenProductId,
          targetC2sDate,
          -sub.quantity,
          companyId,
        );
      }
    } else if (existing.c2sQuantity > 0) {
      await this.adjustDailyLogC2S(
        existing.kitchenProductId,
        targetC2sDate,
        -existing.c2sQuantity,
        companyId,
      );
    }

    await existing.deleteOne();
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
      c2sDate: entry.c2sDate || entry.date,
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

