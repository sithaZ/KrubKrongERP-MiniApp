import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document, Types } from 'mongoose';

@Schema({ timestamps: true })
export class Employee extends Document {
  @Prop({ type: Types.ObjectId, ref: 'User', required: false })
  userId?: Types.ObjectId;

  @Prop({ type: Types.ObjectId, ref: 'Company', required: false, index: true })
  companyId?: Types.ObjectId;

  @Prop({ required: true })
  fullName!: string;

  @Prop({ trim: true, lowercase: true })
  email?: string;

  @Prop({ required: true, unique: true, trim: true, index: true })
  employeeCode!: string;

  @Prop({ default: 'staff', trim: true })
  position!: string;

  @Prop({ default: 'general', trim: true })
  department!: string;

  @Prop({ required: true, enum: ['daily', 'monthly'] })
  salaryType!: 'daily' | 'monthly';

  @Prop({ required: true, min: 0 })
  baseSalary!: number;

  @Prop({ default: true })
  isActive!: boolean;

  @Prop({ trim: true })
  phone?: string;

  @Prop()
  hireDate?: Date;

  @Prop({ type: Types.ObjectId, ref: 'Shift', required: false })
  shiftId?: Types.ObjectId;

  @Prop({ required: false, trim: true })
  customStartTime?: string;

  /** Per-employee recurring weekly off days (e.g. ["Sunday", "Monday"]) */
  @Prop({ type: [String], default: [] })
  daysOff?: string[];

  /** Specific dates off (e.g. ["2026-08-15"]) */
  @Prop({ type: [String], default: [] })
  specificDatesOff?: string[];
}

export const EmployeeSchema = SchemaFactory.createForClass(Employee);
