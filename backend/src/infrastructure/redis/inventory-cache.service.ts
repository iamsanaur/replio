import { Inject, Injectable, Logger, OnModuleDestroy } from '@nestjs/common';
import Redis from 'ioredis';
import { StockStatus } from '../../common/enums/stock-status.enum';
import { REDIS_CLIENT, REDIS_SUBSCRIBER } from './io-redis.module';

const INV_KEY = (distributorId: string, productId: string) =>
  `inv:${distributorId}:${productId}`;
const CHANNEL = (distributorId: string) => `inventory:${distributorId}`;

export type InventoryCachePayload = {
  status: StockStatus;
  quantityHint: number | null;
  updatedAt: string;
};

@Injectable()
export class InventoryCacheService implements OnModuleDestroy {
  private readonly logger = new Logger(InventoryCacheService.name);

  constructor(
    @Inject(REDIS_CLIENT) private readonly redis: Redis,
    @Inject(REDIS_SUBSCRIBER) private readonly subscriber: Redis,
  ) {}

  async get(distributorId: string, productId: string): Promise<InventoryCachePayload | null> {
    const raw = await this.redis.get(INV_KEY(distributorId, productId));
    if (!raw) return null;
    try {
      return JSON.parse(raw) as InventoryCachePayload;
    } catch {
      return null;
    }
  }

  async set(distributorId: string, productId: string, payload: InventoryCachePayload): Promise<void> {
    const key = INV_KEY(distributorId, productId);
    await this.redis.set(key, JSON.stringify(payload), 'EX', 3600);
  }

  async invalidate(distributorId: string, productId: string): Promise<void> {
    await this.redis.del(INV_KEY(distributorId, productId));
  }

  async publishUpdate(distributorId: string, productId: string, payload: InventoryCachePayload): Promise<void> {
    const message = JSON.stringify({ productId, ...payload });
    await this.redis.publish(CHANNEL(distributorId), message);
  }

  subscribeInventory(
    distributorId: string,
    handler: (msg: { productId: string } & InventoryCachePayload) => void,
  ): () => void {
    const ch = CHANNEL(distributorId);
    void this.subscriber.subscribe(ch).catch((e) => this.logger.error(e));
    const fn = (_channel: string, message: string) => {
      try {
        const parsed = JSON.parse(message) as { productId: string } & InventoryCachePayload;
        handler(parsed);
      } catch {
        /* ignore */
      }
    };
    this.subscriber.on('message', fn);
    return () => {
      this.subscriber.off('message', fn);
      void this.subscriber.unsubscribe(ch);
    };
  }

  onModuleDestroy() {
    void this.redis.quit();
    void this.subscriber.quit();
  }
}
