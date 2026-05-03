import { Global, Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { IoRedisModule } from './io-redis.module';
import { InventoryCacheService } from './inventory-cache.service';

@Global()
@Module({
  imports: [
    IoRedisModule.forRootAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({
        url: config.get<string>('REDIS_URL', 'redis://localhost:6379'),
      }),
    }),
  ],
  providers: [InventoryCacheService],
  exports: [IoRedisModule, InventoryCacheService],
})
export class RedisModule {}
