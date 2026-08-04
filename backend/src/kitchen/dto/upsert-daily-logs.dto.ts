import {
  IsArray,
  IsNumber,
  IsOptional,
  IsString,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';

export class DailyLogEntryDto {
  /** KitchenProduct._id */
  @IsString()
  kitchenProductId: string;

  @IsNumber()
  @Min(0)
  openingStock: number;

  @IsNumber()
  @Min(0)
  purchased: number;

  @IsOptional()
  @IsNumber()
  c2s?: number;

  @IsNumber()
  @Min(0)
  used: number;

  @IsNumber()
  @Min(0)
  waste: number;

  @IsOptional()
  @IsString()
  remarks?: string;
}

export class UpsertDailyLogsDto {
  /** Date string: YYYY-MM-DD */
  @IsString()
  date: string;

  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => DailyLogEntryDto)
  logs: DailyLogEntryDto[];
}
