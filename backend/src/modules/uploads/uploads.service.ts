import { Injectable, OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { mkdir } from 'fs/promises';
import { join } from 'path';

@Injectable()
export class UploadsService implements OnModuleInit {
  constructor(private readonly config: ConfigService) {}

  getUploadsRoot(): string {
    const configured = this.config.get<string>('UPLOADS_DIR');
    if (configured && configured.trim().length > 0) return configured;
    return join(process.cwd(), 'uploads');
  }

  async onModuleInit() {
    const root = this.getUploadsRoot();
    await mkdir(join(root, 'profile'), { recursive: true });
    await mkdir(join(root, 'product'), { recursive: true });
  }

  /** Public origin for absolute image URLs (no trailing slash). */
  getPublicBase(): string {
    return (this.config.get<string>('PUBLIC_BASE_URL') ?? 'http://localhost:3000').replace(/\/$/, '');
  }

  buildFileUrl(subfolder: 'profile' | 'product', filename: string): string {
    return `${this.getPublicBase()}/uploads/${subfolder}/${filename}`;
  }
}
