import { ForbiddenException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { UserRole } from '../../common/enums/user-role.enum';
import { Inventory } from '../../database/entities/inventory.entity';
import { Product } from '../../database/entities/product.entity';
import { InventoryCacheService } from '../../infrastructure/redis/inventory-cache.service';
import { UpdateStockDto } from './dto/update-stock.dto';

@Injectable()
export class InventoryService {
  constructor(
    @InjectRepository(Inventory) private readonly inventory: Repository<Inventory>,
    @InjectRepository(Product) private readonly products: Repository<Product>,
    private readonly cache: InventoryCacheService,
  ) {}

  async updateStock(userId: string, role: UserRole, dto: UpdateStockDto): Promise<Inventory> {
    if (role !== UserRole.DISTRIBUTOR && role !== UserRole.ADMIN) {
      throw new ForbiddenException('Only distributors can update stock');
    }

    const product = await this.products.findOne({ where: { id: dto.productId } });
    if (!product) throw new NotFoundException('Product not found');

    let row = await this.inventory.findOne({
      where: { distributorId: userId, productId: dto.productId },
      relations: { product: true },
    });

    if (!row) {
      row = this.inventory.create({
        distributorId: userId,
        productId: dto.productId,
        status: dto.status,
        quantityHint: dto.quantityHint ?? null,
        lastUpdatedBy: userId,
      });
    } else {
      row.status = dto.status;
      row.quantityHint = dto.quantityHint ?? null;
      row.lastUpdatedBy = userId;
    }

    row = await this.inventory.save(row);

    const payload = {
      status: row.status,
      quantityHint: row.quantityHint,
      updatedAt: row.updatedAt.toISOString(),
    };
    await this.cache.set(userId, dto.productId, payload);
    await this.cache.publishUpdate(userId, dto.productId, payload);

    return this.inventory.findOneOrFail({
      where: { id: row.id },
      relations: { product: true },
    });
  }

  async getDistributorStock(distributorId: string, productIds?: string[]): Promise<Inventory[]> {
    const qb = this.inventory
      .createQueryBuilder('i')
      .leftJoinAndSelect('i.product', 'product')
      .where('i.distributorId = :id', { id: distributorId });

    if (productIds?.length) {
      qb.andWhere('i.product_id IN (:...pids)', { pids: productIds });
    }

    return qb.getMany();
  }

  async getAvailabilityForPair(
    distributorId: string,
    productId: string,
  ): Promise<{ status: string; quantityHint: number | null } | null> {
    const cached = await this.cache.get(distributorId, productId);
    if (cached) {
      return { status: cached.status, quantityHint: cached.quantityHint };
    }

    const row = await this.inventory.findOne({ where: { distributorId, productId } });
    if (!row) return null;

    await this.cache.set(distributorId, productId, {
      status: row.status,
      quantityHint: row.quantityHint,
      updatedAt: row.updatedAt.toISOString(),
    });

    return { status: row.status, quantityHint: row.quantityHint };
  }
}
