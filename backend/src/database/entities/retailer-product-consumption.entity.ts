import {
  Column,
  Entity,
  JoinColumn,
  ManyToOne,
  PrimaryColumn,
  UpdateDateColumn,
} from 'typeorm';
import { Product } from './product.entity';
import { User } from './user.entity';

@Entity('retailer_product_consumption')
export class RetailerProductConsumption {
  @PrimaryColumn('uuid', { name: 'retailer_id' })
  retailerId!: string;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'retailer_id' })
  retailer!: User;

  @PrimaryColumn('uuid', { name: 'product_id' })
  productId!: string;

  @ManyToOne(() => Product, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'product_id' })
  product!: Product;

  @Column({
    name: 'avg_days_between_orders',
    type: 'decimal',
    precision: 10,
    scale: 2,
    nullable: true,
  })
  avgDaysBetweenOrders!: string | null;

  @Column({ name: 'last_ordered_at', type: 'timestamptz', nullable: true })
  lastOrderedAt!: Date | null;

  @Column({ name: 'avg_quantity', type: 'decimal', precision: 12, scale: 2, nullable: true })
  avgQuantity!: string | null;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date;
}
