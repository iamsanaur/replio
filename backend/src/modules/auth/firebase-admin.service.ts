import * as fs from 'fs';
import * as path from 'path';

import { Injectable, Logger, OnModuleInit } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as admin from 'firebase-admin';

/** Thrown when Admin SDK never initialized (missing credentials or init failure). */
export class FirebaseAdminNotConfiguredError extends Error {
  constructor() {
    super('FIREBASE_ADMIN_NOT_CONFIGURED');
    this.name = 'FirebaseAdminNotConfiguredError';
  }
}

@Injectable()
export class FirebaseAdminService implements OnModuleInit {
  private readonly logger = new Logger(FirebaseAdminService.name);

  constructor(private readonly config: ConfigService) {}

  onModuleInit() {
    const fromEnvFile = this.config.get<string>('GOOGLE_APPLICATION_CREDENTIALS');
    const credPath = (process.env.GOOGLE_APPLICATION_CREDENTIALS ?? fromEnvFile)?.trim();
    const inlineJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON?.trim();

    if (!credPath && !inlineJson) {
      this.logger.warn(
        'Firebase Admin not configured (set GOOGLE_APPLICATION_CREDENTIALS or FIREBASE_SERVICE_ACCOUNT_JSON)',
      );
      return;
    }
    if (admin.apps.length) return;

    try {
      if (inlineJson) {
        const json = JSON.parse(inlineJson) as admin.ServiceAccount;
        admin.initializeApp({ credential: admin.credential.cert(json) });
      } else if (credPath) {
        const resolved = path.isAbsolute(credPath)
          ? credPath
          : path.resolve(process.cwd(), credPath);
        if (!fs.existsSync(resolved)) {
          this.logger.error(
            `Firebase credentials file not found at ${resolved} (cwd=${process.cwd()}). ` +
              'Use a path relative to where you start the API, or an absolute path.',
          );
          return;
        }
        const raw = fs.readFileSync(resolved, 'utf8');
        const json = JSON.parse(raw) as admin.ServiceAccount;
        admin.initializeApp({ credential: admin.credential.cert(json) });
      }
      this.logger.log('Firebase Admin initialized');
    } catch (e) {
      this.logger.error('Firebase Admin init failed', e);
    }
  }

  async verifyIdToken(idToken: string): Promise<admin.auth.DecodedIdToken> {
    if (!admin.apps.length) {
      throw new FirebaseAdminNotConfiguredError();
    }
    return admin.auth().verifyIdToken(idToken);
  }
}
