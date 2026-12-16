import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from './deviceTokenStore.js';
import { registerDeviceRoutes } from './deviceRoutes.js';
import { createPrismaDeviceTokenRepository, type PrismaDeviceTokenClient } from './prismaDeviceTokenRepository.js';

// POST /devices `capabilities` (reminder channels, 2026-12-16): what the
// installed app can show, so a reminder push can ask older apps to update.
const createFixture = () => {
  const app = express();
  const router = express.Router();
  const store = createInMemoryDeviceTokenStore();
  const userStore = { ensure: vi.fn(async (user: { id: string }) => user), exists: vi.fn(async () => true),
    readAgeConfirmation: vi.fn(), confirmAge: vi.fn() };
  app.use(express.json());
  registerDeviceRoutes(router, (_request, response, next) => {
    response.locals.authUser = { id: 'seller', provider: 'mock' };
    next();
  }, store, userStore as never);
  app.use(router);
  return { app, store };
};

describe('device capabilities', () => {
  it('stores the capabilities an app sends, once each and lowercase, and none without them', async () => {
    const { app, store } = createFixture();
    await request(app).post('/devices')
      .send({ token: 'new-app', platform: 'ANDROID', language: 'th', capabilities: ['reminders', 'REMINDERS', ' stickers '] })
      .expect(200);
    await request(app).post('/devices').send({ token: 'old-app', platform: 'ANDROID' }).expect(200);
    const devices = await store.listForUser('seller');
    expect(devices.find((device) => device.token === 'new-app')?.capabilities).toEqual(['reminders', 'stickers']);
    expect(devices.find((device) => device.token === 'old-app')?.capabilities).toEqual([]);
    // A later registration replaces the list.
    await request(app).post('/devices').send({ token: 'new-app', platform: 'ANDROID' }).expect(200);
    expect((await store.listForUser('seller')).find((device) => device.token === 'new-app')?.capabilities).toEqual([]);
  });

  it.each([
    ['reminders'], [[1]], [['has space']], [['x'.repeat(41)]], [Array.from({ length: 17 }, (_, index) => `c${index}`)]
  ])('refuses capabilities %j with 400 DEVICE_CAPABILITIES_INVALID', async (capabilities) => {
    const { app, store } = createFixture();
    const response = await request(app).post('/devices').send({ token: 'device', capabilities }).expect(400);
    expect(response.body.code).toBe('DEVICE_CAPABILITIES_INVALID');
    expect(await store.listForUser('seller')).toEqual([]);
  });

  it('writes and reads capabilities in the Prisma store', async () => {
    const row = { userId: 'seller', token: 'device', platform: 'ANDROID', language: 'th', capabilities: ['reminders'], updatedAt: new Date() };
    const prisma = { deviceToken: { upsert: vi.fn(async () => row), findMany: vi.fn(async () => [row]), deleteMany: vi.fn() } };
    const store = createPrismaDeviceTokenRepository({ prisma: prisma as unknown as PrismaDeviceTokenClient });
    expect(await store.register({ userId: 'seller', token: 'device', platform: 'ANDROID', capabilities: ['reminders'] }))
      .toMatchObject({ capabilities: ['reminders'] });
    expect(prisma.deviceToken.upsert).toHaveBeenCalledWith(expect.objectContaining({
      update: expect.objectContaining({ capabilities: ['reminders'] }),
      create: expect.objectContaining({ capabilities: ['reminders'] })
    }));
    expect((await store.listForUser('seller'))[0]?.capabilities).toEqual(['reminders']);
  });
});
