import {
  Column,
  CreateDateColumn,
  Entity,
  JoinColumn,
  OneToOne,
  PrimaryColumn,
  UpdateDateColumn,
} from 'typeorm';
import { CreditRiskBand } from '../../common/enums/credit-risk-band.enum';
import { User } from './user.entity';

@Entity('retailer_credit_profiles')
export class RetailerCreditProfile {
  @PrimaryColumn('uuid', { name: 'retailer_id' })
  retailerId!: string;

  @OneToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'retailer_id' })
  retailer!: User;

  @Column({ type: 'smallint' })
  score!: number;

  @Column({ type: 'enum', enum: CreditRiskBand, enumName: 'credit_risk_band' })
  band!: CreditRiskBand;

  @Column({ name: 'credit_limit_inr', type: 'decimal', precision: 14, scale: 2, default: 0 })
  creditLimitInr!: string;

  @Column({ name: 'utilization_inr', type: 'decimal', precision: 14, scale: 2, default: 0 })
  utilizationInr!: string;

  @Column({ name: 'monthly_order_value_inr', type: 'decimal', precision: 14, scale: 2, nullable: true })
  monthlyOrderValueInr!: string | null;

  @Column({ name: 'feature_snapshot', type: 'jsonb', nullable: true })
  featureSnapshot!: Record<string, unknown> | null;

  @Column({ type: 'int', default: 1 })
  version!: number;

  @CreateDateColumn({ name: 'computed_at', type: 'timestamptz' })
  computedAt!: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date;
}
