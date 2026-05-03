import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { randomBytes } from 'crypto';
import { Repository } from 'typeorm';
import { OrderStatus } from '../../common/enums/order-status.enum';
import { StockStatus } from '../../common/enums/stock-status.enum';
import { UserRole } from '../../common/enums/user-role.enum';
import { DemandLog } from '../../database/entities/demand-log.entity';
import { DailyProductDemand } from '../../database/entities/daily-product-demand.entity';
import { OrderItem } from '../../database/entities/order-item.entity';
import { Order } from '../../database/entities/order.entity';
import { Payment } from '../../database/entities/payment.entity';
import { Product } from '../../database/entities/product.entity';
import { RetailerProductConsumption } from '../../database/entities/retailer-product-consumption.entity';
import { User } from '../../database/entities/user.entity';
import { InventoryService } from '../inventory/inventory.service';
import { NotificationsService } from '../notifications/notifications.service';
import { PaymentsService } from '../payments/payments.service';
import { PricingEngineService } from '../pricing/pricing-engine.service';
import { CreateOrderDto } from './dto/create-order.dto';
import { UpdateOrderStatusDto } from './dto/update-order-status.dto';

@Injectable()
export class OrdersService {
  private readonly logger = new Logger(OrdersService.name);

  constructor(
    @InjectRepository(Order) private readonly orders: Repository<Order>,
    @InjectRepository(OrderItem) private readonly items: Repository<OrderItem>,
    @InjectRepository(Product) private readonly products: Repository<Product>,
    @InjectRepository(User) private readonly users: Repository<User>,
    @InjectRepository(DemandLog) private readonly demandLogs: Repository<DemandLog>,
    @InjectRepository(DailyProductDemand) private readonly daily: Repository<DailyProductDemand>,
    @InjectRepository(RetailerProductConsumption) private readonly consumption: Repository<RetailerProductConsumption>,
    private readonly inventory: InventoryService,
    private readonly payments: PaymentsService,
    private readonly notify: NotificationsService,
    private readonly pricing: PricingEngineService,
  ) {}

  private genOrderNumber(): string {
    return `ORD-${Date.now().toString(36)}-${randomBytes(3).toString('hex')}`.toUpperCase();
  }

  async createOrder(
    retailerId: string,
    role: UserRole,
    dto: CreateOrderDto,
    channel: string = 'APP',
  ): Promise<Order> {
    if (role !== UserRole.RETAILER && role !== UserRole.ADMIN) {
      throw new ForbiddenException('Only retailers can place orders');
    }

    const distributor = await this.users.findOne({ where: { id: dto.distributorId } });
    if (!distributor || distributor.role !== UserRole.DISTRIBUTOR) {
      throw new BadRequestException('Invalid distributor');
    }

    let lockedUnitPriceInr: number | null = null;
    if (dto.pricingDealSessionId) {
      if (dto.items.length !== 1) {
        throw new BadRequestException('A locked deal order must have exactly one line item');
      }
      const only = dto.items[0];
      const consumed = await this.pricing.consumeDealSession({
        sessionId: dto.pricingDealSessionId,
        retailerId,
        distributorId: dto.distributorId,
        productId: only.productId,
        quantity: only.quantity,
      });
      lockedUnitPriceInr = consumed.bargainedUnitPriceInr;
    }

    const order = this.orders.create({
      orderNumber: this.genOrderNumber(),
      retailerId,
      distributorId: dto.distributorId,
      status: OrderStatus.PENDING,
      notes: dto.notes ?? null,
      channel,
    });

    const saved = await this.orders.save(order);

    for (const line of dto.items) {
      const product = await this.products.findOne({ where: { id: line.productId } });
      if (!product) throw new BadRequestException(`Unknown product ${line.productId}`);

      const avail = await this.inventory.getAvailabilityForPair(dto.distributorId, line.productId);
      if (!avail || avail.status === StockStatus.OUT_OF_STOCK) {
        throw new BadRequestException(`Product ${product.name} is not available from this distributor`);
      }

      const orderUnit = (line.orderUnit?.trim() || 'pcs').slice(0, 32).toLowerCase();
      const unitSnap = lockedUnitPriceInr != null ? lockedUnitPriceInr.toFixed(2) : null;

      await this.items.save(
        this.items.create({
          orderId: saved.id,
          productId: line.productId,
          quantity: line.quantity,
          orderUnit,
          unitPriceSnapshot: unitSnap,
        }),
      );

      await this.demandLogs.save(
        this.demandLogs.create({
          productId: line.productId,
          distributorId: dto.distributorId,
          eventType: 'ORDER_PLACED',
          quantity: line.quantity,
          metadata: { orderId: saved.id, orderUnit },
        }),
      );
    }

    await this.bumpDailyDemand(dto.items, dto.distributorId);
    await this.bumpConsumption(retailerId, dto.items);

    const created = await this.orders.findOneOrFail({
      where: { id: saved.id },
      relations: { items: { product: true }, retailer: true, distributor: true },
    });
    void this.pushOrderCreated(created).catch((e) => this.logger.warn(`Notify create: ${e}`));
    return created;
  }

  private async pushOrderCreated(order: Order): Promise<void> {
    await this.notify.notifyUser(
      order.distributorId,
      'New order',
      `You have a new order ${order.orderNumber}. Open Replio to accept or reject.`,
      { type: 'ORDER_NEW', orderId: order.id },
    );
  }

  private async pushOrderStatusToCounterparty(order: Order, status: OrderStatus): Promise<void> {
    const n = order.orderNumber;
    const oid = order.id;
    switch (status) {
      case OrderStatus.ACCEPTED:
        await this.notify.notifyUser(order.retailerId, 'Order accepted', `Your order ${n} was accepted.`, {
          type: 'ORDER_ACCEPTED',
          orderId: oid,
        });
        break;
      case OrderStatus.REJECTED:
        await this.notify.notifyUser(order.retailerId, 'Order declined', `Your order ${n} was declined.`, {
          type: 'ORDER_REJECTED',
          orderId: oid,
        });
        break;
      case OrderStatus.FULFILLED:
        await this.notify.notifyUser(order.retailerId, 'Order fulfilled', `Order ${n} was marked fulfilled.`, {
          type: 'ORDER_FULFILLED',
          orderId: oid,
        });
        break;
      case OrderStatus.CANCELLED:
        await this.notify.notifyUser(order.distributorId, 'Order cancelled', `Order ${n} was cancelled by the retailer.`, {
          type: 'ORDER_CANCELLED',
          orderId: oid,
        });
        break;
      default:
        break;
    }
  }

  private async bumpDailyDemand(
    items: { productId: string; quantity: number }[],
    distributorId: string,
  ): Promise<void> {
    const today = new Date().toISOString().slice(0, 10);
    for (const line of items) {
      let row = await this.daily.findOne({
        where: { productId: line.productId, distributorId, demandDate: today },
      });
      if (!row) {
        row = this.daily.create({
          productId: line.productId,
          distributorId,
          demandDate: today,
          orderCount: 1,
          unitsOrdered: line.quantity,
        });
      } else {
        row.orderCount += 1;
        row.unitsOrdered += line.quantity;
      }
      await this.daily.save(row);
    }
  }

  private async bumpConsumption(
    retailerId: string,
    items: { productId: string; quantity: number }[],
  ): Promise<void> {
    const now = new Date();
    for (const line of items) {
      let row = await this.consumption.findOne({
        where: { retailerId, productId: line.productId },
      });
      if (!row) {
        row = this.consumption.create({
          retailerId,
          productId: line.productId,
          lastOrderedAt: now,
          avgQuantity: String(line.quantity),
        });
      } else {
        const prev = row.lastOrderedAt;
        row.lastOrderedAt = now;
        if (prev) {
          const days = Math.max(
            1,
            (now.getTime() - prev.getTime()) / (1000 * 60 * 60 * 24),
          );
          const prevAvg = row.avgDaysBetweenOrders ? parseFloat(row.avgDaysBetweenOrders) : days;
          row.avgDaysBetweenOrders = String((prevAvg + days) / 2);
        }
        const aq = row.avgQuantity ? parseFloat(row.avgQuantity) : line.quantity;
        row.avgQuantity = String((aq + line.quantity) / 2);
      }
      await this.consumption.save(row);
    }
  }

  async listForUser(userId: string, role: UserRole): Promise<Order[]> {
    const qb = this.orders
      .createQueryBuilder('o')
      .leftJoinAndSelect('o.items', 'items')
      .leftJoinAndSelect('items.product', 'product')
      .leftJoinAndSelect('o.retailer', 'retailer')
      .leftJoinAndSelect('retailer.retailerProfile', 'retailerProfile')
      .leftJoinAndSelect('o.distributor', 'distributor')
      .leftJoinAndSelect('distributor.distributorProfile', 'distributorProfile')
      .orderBy('o.createdAt', 'DESC');

    if (role === UserRole.RETAILER) {
      qb.where('o.retailerId = :uid', { uid: userId });
    } else if (role === UserRole.DISTRIBUTOR) {
      qb.where('o.distributorId = :uid', { uid: userId });
    }

    return qb.getMany();
  }

  async updateStatus(
    userId: string,
    role: UserRole,
    orderId: string,
    dto: UpdateOrderStatusDto,
  ): Promise<Order> {
    const order = await this.orders.findOne({ where: { id: orderId } });
    if (!order) throw new NotFoundException('Order not found');

    if (role !== UserRole.ADMIN) {
      if (role === UserRole.DISTRIBUTOR && order.distributorId !== userId) {
        throw new ForbiddenException();
      }
      if (role === UserRole.RETAILER && order.retailerId !== userId) {
        throw new ForbiddenException();
      }
    }

    const allowedForDistributor = [OrderStatus.ACCEPTED, OrderStatus.REJECTED, OrderStatus.FULFILLED];
    if (role === UserRole.DISTRIBUTOR && !allowedForDistributor.includes(dto.status)) {
      throw new BadRequestException('Invalid status transition');
    }
    if (role === UserRole.RETAILER) {
      if (dto.status !== OrderStatus.CANCELLED) {
        throw new BadRequestException('Retailers can only cancel orders');
      }
      if (order.status !== OrderStatus.PENDING) {
        throw new BadRequestException('Only pending orders can be cancelled');
      }
    }

    order.status = dto.status;
    if (dto.notes) order.notes = dto.notes;
    await this.orders.save(order);

    if (dto.status === OrderStatus.FULFILLED) {
      await this.payments.ensureReceivableForFulfilledOrder(order.id);
    }

    const updated = await this.orders.findOneOrFail({
      where: { id: orderId },
      relations: { items: { product: true }, retailer: true, distributor: true },
    });
    void this.pushOrderStatusToCounterparty(updated, dto.status).catch((e) =>
      this.logger.warn(`Notify status: ${e}`),
    );
    return updated;
  }

  /** Distributor (or admin) records that the retailer settled the invoice for this order. */
  async recordPaymentReceived(userId: string, role: UserRole, orderId: string): Promise<Payment> {
    return this.payments.recordPaidForOrder(orderId, userId, role);
  }
}
