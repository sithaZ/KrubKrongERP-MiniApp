import { IsNumber, IsOptional, IsString, Min } from 'class-validator';

export class CreateKitchenProductDto {
  @IsString()
  name: string;

  @IsString()
  categoryName: string;

  @IsString()
  unit: string;

  @IsOptional()
  @IsNumber()
  @Min(0)
  minimumStock?: number;

  @IsOptional()
  @IsString()
  companyId?: string;

  @IsOptional()
  @IsString()
  parentId?: string;
}
