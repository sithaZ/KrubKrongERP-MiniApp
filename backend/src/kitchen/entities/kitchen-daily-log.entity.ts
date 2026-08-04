import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document, Types } from 'mongoose';

@Schema({ timestamps: true })
export class KitchenDailyLog extends Document {
  @Prop({ type: Types.ObjectId, ref: 'KitchenProduct', required: true, index: true })
  kitchenProductId: Types.ObjectId;

  /** Stored as YYYY-MM-DD string for easy querying without timezone drift */
  @Prop({ required: true })
  logDate: string;

  @Prop({ required: true, min: 0, default: 0 })
  openingStock: number;

  @Prop({ required: true, min: 0, default: 0 })
  purchased: number;

  @Prop({ required: true, default: 0 })
  c2s: number;

  @Prop({ required: true, min: 0, default: 0 })
  used: number;

  @Prop({ required: true, min: 0, default: 0 })
  waste: number;

  @Prop({ default: '' })
  remarks: string;

  @Prop({ type: Types.ObjectId, ref: 'Company', index: true })
  companyId?: Types.ObjectId;

  @Prop({ type: Types.ObjectId, ref: 'User' })
  updatedBy?: Types.ObjectId;

  createdAt?: Date;
  updatedAt?: Date;
}

export const KitchenDailyLogSchema = SchemaFactory.createForClass(KitchenDailyLog);

// Compound unique index: one log per product per day per company
KitchenDailyLogSchema.index(
  { kitchenProductId: 1, logDate: 1, companyId: 1 },
  { unique: true },
);
