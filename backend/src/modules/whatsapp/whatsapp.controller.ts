import { Body, Controller, Headers, HttpCode, Post, UnauthorizedException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { SkipThrottle } from '@nestjs/throttler';
import { NotificationsService } from '../notifications/notifications.service';
import { WhatsappService } from './whatsapp.service';

/**
 * Evolution API (and compatible) webhooks — adapt payload mapping to your instance version.
 * @see https://doc.evolution-api.com/
 */
@ApiTags('whatsapp')
@Controller('webhooks/whatsapp')
export class WhatsappController {
  constructor(
    private readonly whatsapp: WhatsappService,
    private readonly config: ConfigService,
    private readonly notify: NotificationsService,
  ) {}

  @Post('evolution')
  @HttpCode(200)
  @SkipThrottle()
  @ApiOperation({ summary: 'Inbound messages from Evolution API' })
  async evolution(
    @Headers('x-webhook-secret') secret: string | undefined,
    @Body()
    body: {
      event?: string;
      data?: {
        key?: { remoteJid?: string };
        message?: { conversation?: string; extendedTextMessage?: { text?: string } };
        pushName?: string;
      };
      // alternate flat shapes
      from?: string;
      text?: string;
    },
  ) {
    const expected = this.config.get<string>('EVOLUTION_WEBHOOK_SECRET');
    if (expected && secret !== expected) {
      throw new UnauthorizedException();
    }

    const from =
      body.data?.key?.remoteJid?.replace(/@.*/, '') ??
      body.from ??
      '';
    const text =
      body.data?.message?.conversation ??
      body.data?.message?.extendedTextMessage?.text ??
      body.text ??
      '';

    if (!from || !text) {
      return { ok: true, ignored: true };
    }

    const reply = await this.whatsapp.handleInbound({
      from,
      body: text,
      pushName: body.data?.pushName,
    });

    const instance = this.config.get<string>('EVOLUTION_INSTANCE', 'default');
    await this.notify.sendEvolutionText(instance, from.includes('@') ? from : `${from}@s.whatsapp.net`, reply);

    return { ok: true };
  }
}
