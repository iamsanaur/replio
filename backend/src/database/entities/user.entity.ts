import {
  Column,
  CreateDateColumn,
  Entity,
  OneToOne,
  PrimaryGeneratedColumn,
  UpdateDateColumn,
} from 'typeorm';
import { UserRole } from '../../common/enums/user-role.enum';
import { DistributorProfile } from './distributor-profile.entity';
import { RetailerProfile } from './retailer-profile.entity';

@Entity('users')
export class User {
  @PrimaryGeneratedColumn('uuid')
  id!: string;

  @Column({ name: 'firebase_uid', unique: true, length: 128 })
  firebaseUid!: string;

  @Column({ type: 'varchar', length: 20, nullable: true })
  phone!: string | null;

  @Column({ type: 'varchar', length: 255, nullable: true })
  email!: string | null;

  @Column({ type: 'enum', enum: UserRole, enumName: 'user_role', default: UserRole.RETAILER })
  role!: UserRole;

  @Column({ name: 'display_name', type: 'varchar', length: 255, nullable: true })
  displayName!: string | null;

  @Column({ name: 'profile_image_url', type: 'varchar', length: 1024, nullable: true })
  profileImageUrl!: string | null;

  @Column({ name: 'profile_bio', type: 'text', nullable: true })
  profileBio!: string | null;

  @Column({ name: 'is_active', default: true })
  isActive!: boolean;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt!: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt!: Date;

  @OneToOne(() => RetailerProfile, (r) => r.user, { cascade: true })
  retailerProfile?: RetailerProfile;

  @OneToOne(() => DistributorProfile, (d) => d.user, { cascade: true })
  distributorProfile?: DistributorProfile;
}
