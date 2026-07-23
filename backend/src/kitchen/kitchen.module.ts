import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { AuthModule } from '../auth/auth.module';
import {
  KitchenDailyLog,
  KitchenDailyLogSchema,
} from './entities/kitchen-daily-log.entity';
import {
  KitchenProduct,
  KitchenProductSchema,
} from './entities/kitchen-product.entity';
import {
  KitchenStockIn,
  KitchenStockInSchema,
} from './entities/kitchen-stock-in.entity';
import { KitchenController } from './kitchen.controller';
import { KitchenService } from './kitchen.service';

@Module({
  imports: [
    AuthModule,
    MongooseModule.forFeature([
      { name: KitchenProduct.name, schema: KitchenProductSchema },
      { name: KitchenDailyLog.name, schema: KitchenDailyLogSchema },
      { name: KitchenStockIn.name, schema: KitchenStockInSchema },
    ]),
  ],
  controllers: [KitchenController],
  providers: [KitchenService],
  exports: [KitchenService],
})
export class KitchenModule {}

