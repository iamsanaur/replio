import {
  Column,
  CreateDateColumn,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  OneToMany,
  PrimaryGeneratedColumn,
  UpdateDateColumn,
} from 'typeorm';
import { OrderStatus } from '../../common/enums/order-status.enum';
import { OrderItem } from './order-item.entity';
import { User } from './user.entity';

@Entity('orders')
@Index(['retailerId', 'createdAt'])
@Index(['distributorId', 'createdAt'])
export class Order {
  @PrimaryGeneratedColumn('uuid')
  id!: string;

  @Column({ name: 'order_number', type: 'varchar', length: 32, unique: true })
  orderNumber!: string;

  @Column({ name: 'retailer_id', type: 'uuid' })
  retailerId!: string;

  @ManyToOne(() => User, { onDelete: 'RESTRICT' })
  @JoinColumn({ name: 'retailer_id' })
  retailer!: User;

  @Column({ name: 'distributor_id', type: 'uuid' })
  distributorId!: string;

  @ManyToOne(() => User, { onDelete: 'RESTRICT' })
  @JoinColumn({ name: 'distributor_id' })
  distributor!: User;

  @Column({ type: 'enum', enum: OrderStatus, enumName: 'order_status', default: OrderStatus.PENDING })
  status!: OrderStatus;

  @Column({ type: 'text', nullable: true })
  notes!: string | null;

  @Column({ type: 'varchar', length: 32, default: 'APP' })
  channel!: string;

  @Column({ name: 'reminder_pending_distributor_at', type: 'timestamptz', nullable: true })
  reminderPendingDistributorAt!: Date | null;

  @Column({ name: 'reminder_pending_retailer_at', type: 'timestamptz', nullable: true })
  reminderPendingRetailerAt!: Date | null;

  @Column({ name: 'reminder_fulfil_distributor_at', type: 'timestamptz', nullable: true })
  reminderFulfilDistributorAt!: Date | null;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt!: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date;

  @OneToMany(() => OrderItem, (i) => i.order, { cascade: true })
  items!: OrderItem[];
}
