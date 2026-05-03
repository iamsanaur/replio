import { Injectable, Logger } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { UserRole } from '../../common/enums/user-role.enum';
import { User } from '../../database/entities/user.entity';
import { DiscoveryService } from '../discovery/discovery.service';
import { OrdersService } from '../orders/orders.service';
import { ProductsService } from '../products/products.service';
import { WhatsappNlpService } from './whatsapp-nlp.service';

export type EvolutionInbound = {
  from: string;
  body: string;
  pushName?: string;
};

@Injectable()
export class WhatsappService {
  private readonly logger = new Logger(WhatsappService.name);
  private readonly nlp = new WhatsappNlpService();

  constructor(
    @InjectRepository(User) private readonly users: Repository<User>,
    private readonly products: ProductsService,
    private readonly discovery: DiscoveryService,
    private readonly orders: OrdersService,
  ) {}

  async handleInbound(msg: EvolutionInbound, defaultLat = 28.6, defaultLng = 77.2): Promise<string> {
    const user = await this.findUserByPhone(msg.from);
    if (!user) {
      return 'Please log in to the Replio app once with this phone number to link your WhatsApp.';
    }

    const intent = this.nlp.parse(msg.body);
    this.logger.debug(`Parsed intent: ${JSON.stringify(intent)}`);

    if (intent.type === 'unknown') {
      return [
        'I can help with:',
        '• "Maggi available?" — check stock near you',
        '• "Order 2 cartons Maggi" — place an order',
        'Send your message in a similar format.',
      ].join('\n');
    }

    const candidates = await this.products.searchFullQuery(intent.productQuery, 0, 5);
    if (!candidates.length) {
      return `No product matched "${intent.productQuery}". Try another name or SKU.`;
    }
    const product = candidates[0];

    if (intent.type === 'availability') {
      const ranked = await this.discovery.nearbyForProduct({
        productId: product.id,
        lat: defaultLat,
        lng: defaultLng,
        limit: 5,
      });

      if (!ranked.length) {
        return `${product.name}: no in-stock distributors found in your area. Try the app for a wider search.`;
      }

      const lines = ranked.map(
        (r, i) =>
          `${i + 1}. ${r.businessName} (${r.city}) — ${r.availability}, ~${r.distanceKm} km, score ${r.score.toFixed(2)}`,
      );
      return [`${product.name} — nearby options:`, ...lines].join('\n');
    }

    if (intent.type === 'order') {
      if (user.role !== UserRole.RETAILER && user.role !== UserRole.ADMIN) {
        return 'Only retailer accounts can place orders via WhatsApp.';
      }
      const ranked = await this.discovery.nearbyForProduct({
        productId: product.id,
        lat: defaultLat,
        lng: defaultLng,
        limit: 1,
      });
      if (!ranked.length) {
        return `Cannot place order: no distributor has ${product.name} in stock nearby.`;
      }
      const distributorId = ranked[0].distributorId;

      const order = await this.orders.createOrder(
        user.id,
        user.role,
        {
          distributorId,
          items: [{ productId: product.id, quantity: intent.quantity }],
          notes: 'WhatsApp',
        },
        'WHATSAPP',
      );

      return `Order ${order.orderNumber} placed for ${intent.quantity} x ${product.name} with ${ranked[0].businessName}.`;
    }

    return 'Sorry, I could not process that.';
  }

  private async findUserByPhone(raw: string): Promise<User | null> {
    const digits = raw.replace(/\D/g, '');
    const last10 = digits.slice(-10);
    if (last10.length !== 10) {
      return this.users.findOne({ where: { phone: raw } });
    }
    return this.users
      .createQueryBuilder('u')
      .where('u.phone LIKE :tail', { tail: `%${last10}` })
      .getOne();
  }
}
