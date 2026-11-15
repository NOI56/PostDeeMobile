import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createProxyChainCheck } from './proxyChainCheck.js';

const createCheckedApp = (options: { maxShapes?: number; maxSamples?: number } = {}) => {
  const log = vi.fn();
  const app = express();
  // Same hop count as createApp, so request.ip is the rightmost entry.
  app.set('trust proxy', 1);
  app.use(createProxyChainCheck({ log, ...options }));
  app.get('/checked', (_request, response) => response.json({ status: 'ok' }));
  return { app, log };
};

const loggedShapes = (log: ReturnType<typeof vi.fn>) =>
  log.mock.calls.map((call) => JSON.parse(String(call[0])) as Record<string, unknown>);

describe('proxy chain check', () => {
  it('stays silent for a request without x-forwarded-for', async () => {
    const { app, log } = createCheckedApp();

    await request(app).get('/checked').expect(200);

    expect(log).not.toHaveBeenCalled();
  });

  it('logs the shape of a two-entry chain once', async () => {
    const { app, log } = createCheckedApp();

    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.7, 10.0.0.3').expect(200);
    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.8, 10.0.0.4').expect(200);

    expect(loggedShapes(log)).toEqual([
      {
        forwardedEntries: 2,
        fromRight: ['private', 'public'],
        peer: 'private',
        resolved: 1,
        edgeClient: { 'cf-connecting-ip': 'absent', 'true-client-ip': 'absent' }
      }
    ]);
  });

  it('reports where the edge client address sits in the chain', async () => {
    const { app, log } = createCheckedApp();

    await request(app)
      .get('/checked')
      .set('x-forwarded-for', '203.0.113.9, 198.51.100.7, 10.0.0.3')
      .set('cf-connecting-ip', '198.51.100.7')
      .set('true-client-ip', '192.0.2.200')
      .expect(200);

    const [shape] = loggedShapes(log);
    expect(shape?.edgeClient).toEqual({ 'cf-connecting-ip': 2, 'true-client-ip': 'unlisted' });
    expect(shape?.forwardedEntries).toBe(3);
    expect(shape?.fromRight).toEqual(['private', 'public', 'public']);
  });

  it('matches addresses after trimming, lower-casing and removing ::ffff:', async () => {
    const { app, log } = createCheckedApp();

    await request(app)
      .get('/checked')
      .set('x-forwarded-for', '2001:DB8::5 , ::ffff:10.0.0.3')
      .set('cf-connecting-ip', ' 2001:db8::5')
      .expect(200);

    const [shape] = loggedShapes(log);
    expect(shape?.fromRight).toEqual(['private', 'public']);
    expect(shape?.edgeClient).toEqual({ 'cf-connecting-ip': 2, 'true-client-ip': 'absent' });
  });

  it('classifies IPv4-mapped, unique-local, link-local and public IPv6 addresses', async () => {
    const { app, log } = createCheckedApp();

    // Nearest first: hex-spelled mapped 10.0.0.1, link-local with a zone,
    // unique-local, then a public documentation address.
    await request(app)
      .get('/checked')
      .set('x-forwarded-for', '2001:db8::5, fc00::1, fe80::1%eth0, ::ffff:a00:1')
      .expect(200);
    // Mapped public and private addresses in dotted form.
    await request(app)
      .get('/checked')
      .set('x-forwarded-for', '::ffff:8.8.8.8, ::FFFF:192.168.1.1')
      .expect(200);

    const [ipv6Shape, mappedShape] = loggedShapes(log);
    expect(ipv6Shape?.fromRight).toEqual(['private', 'private', 'private', 'public']);
    expect(mappedShape?.fromRight).toEqual(['private', 'public']);
  });

  it('reports a match further than 9 entries from the right as not found', async () => {
    const log = vi.fn();
    const app = express();
    // Ten trusted hops make request.ip the 10th entry from the right.
    app.set('trust proxy', 10);
    app.use(createProxyChainCheck({ log }));
    app.get('/checked', (_request, response) => response.json({ status: 'ok' }));
    const entries = Array.from({ length: 11 }, (_value, index) => `198.51.100.${index + 1}`);

    await request(app)
      .get('/checked')
      .set('x-forwarded-for', entries.join(', '))
      .set('cf-connecting-ip', entries[0] ?? '')
      .set('true-client-ip', entries[2] ?? '')
      .expect(200);

    const [shape] = loggedShapes(log);
    expect(shape?.resolved).toBe(0);
    // The 11th entry is beyond the cap; the 9th is the last one searched.
    expect(shape?.edgeClient).toEqual({ 'cf-connecting-ip': 'unlisted', 'true-client-ip': 9 });
  });

  it('marks entries that are not addresses as invalid and caps the count', async () => {
    const { app, log } = createCheckedApp();
    const entries = Array.from({ length: 12 }, (_value, index) => `198.51.100.${index + 1}`);
    entries[entries.length - 1] = 'not-an-address';

    await request(app).get('/checked').set('x-forwarded-for', entries.join(', ')).expect(200);

    const [shape] = loggedShapes(log);
    expect(shape?.forwardedEntries).toBe(9);
    expect(shape?.fromRight).toEqual(['invalid', 'public', 'public', 'public']);
  });

  it('stops logging after maxShapes distinct shapes', async () => {
    const { app, log } = createCheckedApp({ maxShapes: 2 });

    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1').expect(200);
    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1, 10.0.0.1').expect(200);
    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1, 10.0.0.1, 10.0.0.2').expect(200);

    expect(log).toHaveBeenCalledTimes(2);
  });

  it('stops looking after maxSamples requests that carried the header', async () => {
    const { app, log } = createCheckedApp({ maxSamples: 2 });

    await request(app).get('/checked').expect(200);
    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1').expect(200);
    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1').expect(200);
    await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1, 10.0.0.1').expect(200);

    expect(log).toHaveBeenCalledTimes(1);
  });

  it('never logs an address or a header value', async () => {
    const { app, log } = createCheckedApp();

    await request(app)
      .get('/checked')
      .set('x-forwarded-for', '203.0.113.9, 198.51.100.7, 10.0.0.3')
      .set('cf-connecting-ip', '203.0.113.9')
      .set('true-client-ip', 'header-value-secret')
      .expect(200);
    await request(app).get('/checked').set('x-forwarded-for', 'garbage-entry, 2001:db8::77').expect(200);

    const lines = JSON.stringify(log.mock.calls);
    expect(log).toHaveBeenCalledTimes(2);
    for (const value of ['203.0.113', '198.51.100', '10.0.0', '127.0.0.1', '::1', '2001:db8', 'garbage-entry', 'header-value-secret']) {
      expect(lines).not.toContain(value);
    }
  });

  it('logs with console.info by default and still continues when logging fails', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      const app = express();
      app.set('trust proxy', 1);
      app.use(createProxyChainCheck());
      app.get('/checked', (_request, response) => response.json({ status: 'ok' }));
      await request(app).get('/checked').set('x-forwarded-for', '198.51.100.1').expect(200);
      expect(info).toHaveBeenCalledWith('Proxy chain shape', expect.any(String));

      const failingApp = express();
      failingApp.set('trust proxy', 1);
      failingApp.use(createProxyChainCheck({ log: () => { throw new Error('log down'); } }));
      failingApp.get('/checked', (_request, response) => response.json({ status: 'ok' }));
      await request(failingApp).get('/checked').set('x-forwarded-for', '198.51.100.1').expect(200);
    } finally {
      info.mockRestore();
    }
  });
});
