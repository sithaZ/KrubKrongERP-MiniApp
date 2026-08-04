import {
  IsArray,
  IsNumber,
  IsOptional,
  IsString,
  Min,
  ValidateNested,
} from 'class-validator';
import { Type } from 'class-transformer';

export class SubDistributionDto {
  @IsString()
  kitchenProductId: string;

  @IsString()
  name: string;

  @IsNumber()
  @Min(0)
  quantity: number;

  @IsString()
  unit: string;
}

export class CreateStockInDto {
  @IsString()
  kitchenProductId: string;

  @IsString()
  date: string; // YYYY-MM-DD

  @IsString()
  stockInUnit: string;

  @IsNumber()
  @Min(0)
  quantity: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  unitPriceRiel?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  unitPriceDollar?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  totalPriceRiel?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  totalPriceDollar?: number;

  @IsOptional()
  @IsString()
  remark?: string;

  @IsNumber()
  @Min(0)
  c2sQuantity: number;

  @IsString()
  c2sUnit: string;

  @IsOptional()
  @IsString()
  c2sDate?: string;

  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SubDistributionDto)
  subDistributions?: SubDistributionDto[];
}

export class UpdateStockInDto {
  @IsOptional()
  @IsString()
  stockInUnit?: string;

  @IsOptional()
  @IsNumber()
  @Min(0)
  quantity?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  unitPriceRiel?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  unitPriceDollar?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  totalPriceRiel?: number;

  @IsOptional()
  @IsNumber()
  @Min(0)
  totalPriceDollar?: number;

  @IsOptional()
  @IsString()
  remark?: string;

  @IsOptional()
  @IsNumber()
  @Min(0)
  c2sQuantity?: number;

  @IsOptional()
  @IsString()
  c2sUnit?: string;

  @IsOptional()
  @IsString()
  c2sDate?: string;

  @IsOptional()
  @IsArray()
  @ValidateNested({ each: true })
  @Type(() => SubDistributionDto)
  subDistributions?: SubDistributionDto[];
}
