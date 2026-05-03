import {
  Column,
  CreateDateColumn,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  PrimaryGeneratedColumn,
  UpdateDateColumn,
} from 'typeorm';
import { Product } from './product.entity';
import { User } from './user.entity';

export type PricingTierJson = { minQty: number; discountPercent: number };

@Entity('pricing_rules')
@Index(['distributorId', 'productId'])
export class PricingRule {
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

  @Column({ name: 'retailer_id', type: 'uuid', nullable: true })
  retailerId!: string | null;

  @ManyToOne(() => User, { onDelete: 'CASCADE', nullable: true })
  @JoinColumn({ name: 'retailer_id' })
  retailer!: User | null;

  @Column({ name: 'base_price_inr', type: 'decimal', precision: 14, scale: 2 })
  basePriceInr!: string;

  @Column({ name: 'max_discount_percent', type: 'decimal', precision: 5, scale: 2, default: '0' })
  maxDiscountPercent!: string;

  @Column({ type: 'jsonb', default: () => "'[]'::jsonb" })
  tiers!: PricingTierJson[];

  @Column({ name: 'retailer_extra_discount_percent', type: 'decimal', precision: 5, scale: 2, default: '0' })
  retailerExtraDiscountPercent!: string;

  @Column({ name: 'is_active', default: true })
  isActive!: boolean;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt!: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date;
}
