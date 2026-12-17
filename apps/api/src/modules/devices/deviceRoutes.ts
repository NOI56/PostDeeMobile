import type { RequestHandler, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import { normalizeAppLanguage } from '../shared/appLanguage.js';
import type { UserStore } from '../users/userStore.js';
import type { DevicePlatform, DeviceTokenStore } from './deviceTokenStore.js';

// FCM registration tokens are ~150-250 URL-safe characters with ':' separators.
const maxDeviceTokenLength = 4096;
const isDeviceTokenShaped = (token: string) =>
  token.length <= maxDeviceTokenLength && /^[A-Za-z0-9:_.-]+$/.test(token);

const readPlatform = (value: unknown): DevicePlatform | undefined =>
  value === 'IOS' || value === 'ANDROID' || value === 'WEB' ? value : undefined;

// What the installed app can show (e.g. "reminder_platforms": the reminder
// screen of reminder channels on their own platforms). Optional; lowercase words of 1-40 letters, digits,
// '_' or '-', at most 16, kept once each.
const maxDeviceCapabilities = 16;
const capabilityPattern = /^[a-z0-9_-]{1,40}$/;
const readCapabilities = (value: unknown): { ok: true; value: string[] } | { ok: false } => {
  if (value === undefined || value === null) return { ok: true, value: [] };
  if (!Array.isArray(value) || value.length > maxDeviceCapabilities) return { ok: false };
  const capabilities: string[] = [];
  for (const item of value) {
    if (typeof item !== 'string') return { ok: false };
    const capability = item.trim().toLowerCase();
    if (!capabilityPattern.test(capability)) return { ok: false };
    if (!capabilities.includes(capability)) capabilities.push(capability);
  }
  return { ok: true, value: capabilities };
};

/**
 * Registers `POST /devices`, which stores the caller's FCM device token so a
 * (future) backend sender can target the user's devices with push
 * notifications. The mobile app calls this with the token from the FCM gateway.
 */
export const registerDeviceRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  deviceTokenStore: DeviceTokenStore,
  userStore: UserStore
) => {
  router.delete('/devices', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    const token = typeof request.body?.token === 'string' ? request.body.token.trim() : '';
    if (!token) {
      response.status(400).json({ status: 'error', message: 'token is required' });
      return;
    }
    await deviceTokenStore.unregister({ userId: authUser.id, token });
    response.json({ status: 'ok' });
  });

  router.post('/devices', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    const token =
      typeof request.body?.token === 'string' ? request.body.token.trim() : '';

    if (!token) {
      response.status(400).json({
        status: 'error',
        message: 'token is required'
      });
      return;
    }

    if (!isDeviceTokenShaped(token)) {
      response.status(400).json({
        status: 'error',
        code: 'DEVICE_TOKEN_INVALID',
        message: 'token must be an FCM registration token'
      });
      return;
    }

    const capabilities = readCapabilities(request.body?.capabilities);
    if (!capabilities.ok) {
      response.status(400).json({
        status: 'error',
        code: 'DEVICE_CAPABILITIES_INVALID',
        message: 'capabilities must be a list of at most 16 short lowercase words'
      });
      return;
    }

    const user = await userStore.ensure(authUser);
    await deviceTokenStore.register({
      userId: user.id,
      token,
      platform: readPlatform(request.body?.platform),
      language: normalizeAppLanguage(request.body?.language),
      capabilities: capabilities.value
    });

    response.json({ status: 'ok' });
  });
};
