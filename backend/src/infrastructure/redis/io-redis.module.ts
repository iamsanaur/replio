import { DynamicModule, Global, Module, Provider } from '@nestjs/common';
import Redis from 'ioredis';

export const REDIS_CLIENT = 'REDIS_CLIENT';
export const REDIS_SUBSCRIBER = 'REDIS_SUBSCRIBER';

export type IoRedisModuleOptions = { url: string };

@Global()
@Module({})
export class IoRedisModule {
  static forRootAsync(options: {
    imports?: any[];
    inject?: any[];
    useFactory: (...args: any[]) => IoRedisModuleOptions | Promise<IoRedisModuleOptions>;
  }): DynamicModule {
    const redisProvider: Provider = {
      provide: REDIS_CLIENT,
      inject: options.inject ?? [],
      useFactory: async (...args: any[]) => {
        const opts = await options.useFactory(...args);
        return new Redis(opts.url, { maxRetriesPerRequest: null });
      },
    };

    const subProvider: Provider = {
      provide: REDIS_SUBSCRIBER,
      inject: options.inject ?? [],
      useFactory: async (...args: any[]) => {
        const opts = await options.useFactory(...args);
        return new Redis(opts.url, { maxRetriesPerRequest: null });
      },
    };

    return {
      module: IoRedisModule,
      imports: options.imports ?? [],
      providers: [redisProvider, subProvider],
      exports: [REDIS_CLIENT, REDIS_SUBSCRIBER],
    };
  }
}
