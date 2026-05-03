import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as admin from 'firebase-admin';

/**
 * Push via FCM (topics or device tokens) and optional Evolution outbound HTTP.
 * Wire credentials in production; methods are safe no-ops when disabled.
 */
@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);

  constructor(private readonly config: ConfigService) {}

  /** Per-user topic; app subscribes after login (`replio_user_{userId}`). */
  userTopic(userId: string): string {
    return `replio_user_${userId}`;
  }

  async notifyUser(userId: string, title: string, body: string, data?: Record<string, string>): Promise<void> {
    return this.sendFcmTopic(this.userTopic(userId), title, body, data);
  }

  async sendFcmTopic(topic: string, title: string, body: string, data?: Record<string, string>) {
    if (this.config.get('FCM_ENABLED') !== 'true' || !admin.apps.length) {
      this.logger.debug(`FCM skip: ${topic} ${title}`);
      return;
    }
    const dataPayload: Record<string, string> = {};
    if (data) {
      for (const [k, v] of Object.entries(data)) {
        if (v != null && v !== '') dataPayload[k] = String(v);
      }
    }
    await admin.messaging().send({
      topic,
      notification: { title, body },
      data: dataPayload,
    });
  }

  async sendEvolutionText(instance: string, phoneE164: string, text: string) {
    const base = this.config.get<string>('EVOLUTION_API_URL');
    const key = this.config.get<string>('EVOLUTION_API_KEY');
    if (!base || !key) {
      this.logger.debug(`Evolution skip outbound to ${phoneE164}`);
      return;
    }
    const url = `${base.replace(/\/$/, '')}/message/sendText/${instance}`;
    const res = await fetch(url, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        apikey: key,
      },
      body: JSON.stringify({ number: phoneE164, text }),
    });
    if (!res.ok) {
      this.logger.warn(`Evolution send failed: ${res.status} ${await res.text()}`);
    }
  }
}
