import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document, Types } from 'mongoose';

/**
 * Represents a single sub-ingredient distribution within a stock-in entry.
 * When a parent ingredient is stocked in, the purchase is distributed
 * to its sub-ingredients via their individual C2S values.
 */
export class SubDistribution {
  @Prop({ type: Types.ObjectId, ref: 'KitchenProduct', required: true })
  kitchenProductId: Types.ObjectId;

  @Prop({ required: true, trim: true })
  name: string;

  @Prop({ required: true, min: 0 })
  quantity: number;

  @Prop({ required: true, trim: true })
  unit: string;
}

@Schema({ timestamps: true })
export class KitchenStockIn extends Document {
  /** The ingredient being purchased (always the top-level product selected) */
  @Prop({ type: Types.ObjectId, ref: 'KitchenProduct', required: true, index: true })
  kitchenProductId: Types.ObjectId;

  /** Purchase date as YYYY-MM-DD */
  @Prop({ required: true, index: true })
  date: string;

  /** Snapshot of category at time of purchase */
  @Prop({ required: true, trim: true })
  categoryName: string;

  /** Snapshot of product name at time of purchase */
  @Prop({ required: true, trim: true })
  productName: string;

  /** Unit the item was purchased in (e.g., "kg", "package") */
  @Prop({ required: true, trim: true })
  stockInUnit: string;

  /** How much was purchased, in stockInUnit */
  @Prop({ required: true, min: 0 })
  quantity: number;

  /** Price per stockInUnit in Riel */
  @Prop({ min: 0, default: 0 })
  unitPriceRiel: number;

  /** Price per stockInUnit in Dollar */
  @Prop({ min: 0, default: 0 })
  unitPriceDollar: number;

  /** Total = quantity × unitPriceRiel */
  @Prop({ min: 0, default: 0 })
  totalPriceRiel: number;

  /** Total = quantity × unitPriceDollar */
  @Prop({ min: 0, default: 0 })
  totalPriceDollar: number;

  /** Optional note */
  @Prop({ default: '' })
  remark: string;

  /** Converted quantity for the parent product's stock tracking */
  @Prop({ required: true, min: 0 })
  c2sQuantity: number;

  /** The tracking unit (matches the product's `unit` field) */
  @Prop({ required: true, trim: true })
  c2sUnit: string;

  /** Date when C2S is applied to daily inventory tracking (YYYY-MM-DD) */
  @Prop({ required: false, index: true })
  c2sDate?: string;

  /**
   * For parent ingredients with sub-ingredients:
   * how the purchase distributes to each sub's stock tracking.
   */
  @Prop({ type: [SubDistribution], default: [] })
  subDistributions: SubDistribution[];

  @Prop({ type: Types.ObjectId, ref: 'Company', index: true })
  companyId?: Types.ObjectId;

  @Prop({ type: Types.ObjectId, ref: 'User' })
  createdBy?: Types.ObjectId;

  createdAt?: Date;
  updatedAt?: Date;
}

export const KitchenStockInSchema = SchemaFactory.createForClass(KitchenStockIn);
KitchenStockInSchema.index({ companyId: 1, date: 1 });
