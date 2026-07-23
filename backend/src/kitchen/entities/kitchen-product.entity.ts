import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document, Types } from 'mongoose';

@Schema({ timestamps: true })
export class KitchenProduct extends Document {
  @Prop({ required: true, trim: true })
  name: string;

  @Prop({ required: true, trim: true })
  categoryName: string;

  @Prop({ required: true, trim: true })
  unit: string;

  @Prop({ required: true, min: 0, default: 0 })
  minimumStock: number;

  @Prop({ default: true })
  isActive: boolean;

  @Prop({ type: Types.ObjectId, ref: 'Company', index: true })
  companyId?: Types.ObjectId;

  @Prop({ type: Types.ObjectId, ref: 'KitchenProduct', default: null, index: true })
  parentId?: Types.ObjectId;

  @Prop({ type: Types.ObjectId, ref: 'User' })
  createdBy?: Types.ObjectId;

  createdAt?: Date;
  updatedAt?: Date;
}

export const KitchenProductSchema = SchemaFactory.createForClass(KitchenProduct);
KitchenProductSchema.index({ companyId: 1, name: 1 });
