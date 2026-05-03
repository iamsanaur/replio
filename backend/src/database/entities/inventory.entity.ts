import {
  Column,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  PrimaryGeneratedColumn,
  Unique,
  UpdateDateColumn,
} from 'typeorm';
import { StockStatus } from '../../common/enums/stock-status.enum';
import { Product } from './product.entity';
import { User } from './user.entity';

@Entity('inventory')
@Unique(['distributorId', 'productId'])
@Index(['distributorId'])
@Index(['productId'])
export class Inventory {
  @PrimaryGeneratedColumn('uuid')
  id!: string;

  @Column({ name: 'distributor_id', type: 'uuid' })
  distributorId!: string;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'distributor_id' })
  distributor!: User;

  @Column({ name: 'product_id', type: 'uuid' })
  productId!: string;

  @ManyToOne(() => Product, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'product_id' })
  product!: Product;

  @Column({ type: 'enum', enum: StockStatus, enumName: 'stock_status', default: StockStatus.IN_STOCK })
  status!: StockStatus;

  @Column({ name: 'quantity_hint', type: 'int', nullable: true })
  quantityHint!: number | null;

  @Column({ name: 'last_updated_by', type: 'uuid', nullable: true })
  lastUpdatedBy!: string | null;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date;
}
