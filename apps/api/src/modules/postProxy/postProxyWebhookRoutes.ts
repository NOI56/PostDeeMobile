import { createHmac, timingSafeEqual } from 'node:crypto';

import type { Request, Response, Router } from 'express';

import type { ServerConfig } from '../../config/env.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { ProviderWebhookEventState, ProviderWebhookEventStore } from './providerWebhookEventStore.js';

/**
 * Receives PostProxy webhook deliveries (`POST /webhooks/postproxy`).
 *
 * PostProxy signs every delivery with `X-Postproxy-Signature:
 * t=<unix seconds>,v1=<hex>`, where v1 = HMAC-SHA256(secret, `<t>.<raw body>`).
 * It retries a delivery up to 5 times over about 2.6 hours, so the timestamp
 * window is 6 hours back and 5 minutes ahead. De-duplication uses the signed
 * body `id` (`whevt_...`), never the unsigned `X-Postproxy-Delivery` header.
 *
 * Inactive until handlers are registered: unhandled event types are recorded
 * and acknowledged only.
 */

export type PostProxyWebhookEvent = {
  id: string;
  type: string;
  createdAt?: string;
  data: Record<string, unknown>;
};

export type PostProxyWebhookHandler = (event: PostProxyWebhookEvent) => Promise<void>;

export type PostProxyWebhookHandlers = Partial<Record<string, PostProxyWebhookHandler>>;

export type PostProxySignatureResult = 'valid' | 'signature_invalid' | 'timestamp_invalid';

const maxPastSkewMs = 6 * 60 * 60 * 1_000;
const maxFutureSkewMs = 5 * 60 * 1_000;
const maxDeliveryIdLength = 200;
const maxEventTypeLength = 100;

const hexSignaturePattern = /^[0-9a-f]+$/i;

export const verifyPostProxySignature = ({
  header,
  rawBody,
  secret,
  nowMs
}: {
  header: string | undefined;
  rawBody: string;
  secret: string;
  nowMs: number;
}): PostProxySignatureResult => {
  if (!header || header.length > 2_048) return 'signature_invalid';

  let timestamp: string | undefined;
  const signatures: string[] = [];
  for (const part of header.split(',')) {
    const separator = part.indexOf('=');
    if (separator <= 0) continue;
    const name = part.slice(0, separator).trim();
    const value = part.slice(separator + 1).trim();
    if (name === 't') {
      // A second timestamp makes the header ambiguous.
      if (timestamp !== undefined) return 'signature_invalid';
      timestamp = value;
    } else if (name === 'v1') {
      signatures.push(value);
    }
  }

  if (!timestamp || !/^\d{1,12}$/.test(timestamp) || signatures.length === 0) {
    return 'signature_invalid';
  }

  const expected = createHmac('sha256', secret).update(`${timestamp}.${rawBody}`, 'utf8').digest();
  const matches = signatures.some((signature) => {
    if (signature.length !== expected.length * 2 || !hexSignaturePattern.test(signature)) return false;
    const provided = Buffer.from(signature, 'hex');
    return provided.length === expected.length && timingSafeEqual(provided, expected);
  });
  if (!matches) return 'signature_invalid';

  const signedAtMs = Number(timestamp) * 1_000;
  if (nowMs - signedAtMs > maxPastSkewMs || signedAtMs - nowMs > maxFutureSkewMs) {
    return 'timestamp_invalid';
  }
  return 'valid';
};

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

const readEvent = (body: unknown): PostProxyWebhookEvent | undefined => {
  if (!isRecord(body)) return undefined;
  const { id, type, data } = body;
  if (typeof id !== 'string' || !id.trim() || id.length > maxDeliveryIdLength) return undefined;
  if (typeof type !== 'string' || !type.trim() || type.length > maxEventTypeLength) return undefined;
  if (!isRecord(data)) return undefined;
  return {
    id: id.trim(),
    type: type.trim(),
    ...(typeof body.created_at === 'string' ? { createdAt: body.created_at } : {}),
    data
  };
};

const sendError = (response: Response, status: number, code: string, message: string) => {
  response.status(status).json({ status: 'error', code, message });
};

// Only the event type and delivery id are logged, never payload contents.
const logDelivery = (event: PostProxyWebhookEvent, outcome: string) => {
  console.info('PostProxy webhook', JSON.stringify({ type: event.type, deliveryId: event.id, outcome }));
};

export const registerPostProxyWebhookRoutes = ({
  router,
  config,
  store,
  handlers = {},
  now = () => new Date(),
  reportError = reportMonitoringError
}: {
  router: Router;
  config: Pick<ServerConfig, 'postProxyWebhookSecret'>;
  store: ProviderWebhookEventStore;
  handlers?: PostProxyWebhookHandlers;
  now?: () => Date;
  reportError?: typeof reportMonitoringError;
}) => {
  router.post('/webhooks/postproxy', async (request: Request, response: Response) => {
    const secret = config.postProxyWebhookSecret;
    if (!secret) {
      sendError(response, 503, 'POSTPROXY_WEBHOOK_NOT_CONFIGURED', 'PostProxy webhook secret is not configured');
      return;
    }

    const rawBody = (request as Request & { rawBody?: string }).rawBody ?? '';
    const header = request.headers['x-postproxy-signature'];
    const signature = verifyPostProxySignature({
      header: Array.isArray(header) ? header[0] : header,
      rawBody,
      secret,
      nowMs: now().getTime()
    });
    if (signature === 'signature_invalid') {
      sendError(response, 401, 'POSTPROXY_WEBHOOK_SIGNATURE_INVALID', 'PostProxy webhook signature is invalid');
      return;
    }
    if (signature === 'timestamp_invalid') {
      sendError(response, 401, 'POSTPROXY_WEBHOOK_TIMESTAMP_INVALID', 'PostProxy webhook timestamp is outside the accepted window');
      return;
    }

    const event = readEvent(request.body);
    if (!event) {
      sendError(response, 400, 'POSTPROXY_WEBHOOK_PAYLOAD_INVALID', 'PostProxy webhook payload is invalid');
      return;
    }

    let state: ProviderWebhookEventState;
    try {
      state = await store.begin({ provider: 'POSTPROXY', deliveryId: event.id, type: event.type, receivedAt: now() });
    } catch (error) {
      reportError(error, { operation: 'postproxy.webhook.store' });
      sendError(response, 503, 'POSTPROXY_WEBHOOK_STORE_UNAVAILABLE', 'PostProxy webhook could not be recorded');
      return;
    }

    if (state === 'processed') {
      logDelivery(event, 'duplicate');
      response.json({ status: 'duplicate' });
      return;
    }

    const handler = Object.hasOwn(handlers, event.type) ? handlers[event.type] : undefined;
    if (handler) {
      try {
        await handler(event);
      } catch (error) {
        // The row stays unprocessed, so PostProxy's next retry dispatches again.
        logDelivery(event, 'handler_failed');
        reportError(error, { operation: 'postproxy.webhook.handler' });
        sendError(response, 500, 'POSTPROXY_WEBHOOK_HANDLER_FAILED', 'PostProxy webhook handler failed');
        return;
      }
    }

    try {
      await store.markProcessed({ deliveryId: event.id, processedAt: now() });
    } catch (error) {
      reportError(error, { operation: 'postproxy.webhook.store' });
      sendError(response, 503, 'POSTPROXY_WEBHOOK_STORE_UNAVAILABLE', 'PostProxy webhook could not be recorded');
      return;
    }

    logDelivery(event, handler ? 'processed' : 'unhandled');
    response.json({ status: 'ok' });
  });
};
