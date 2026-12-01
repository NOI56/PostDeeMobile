// Local fixture only: in-memory stores and mock providers. No databases,
// credentials, cloud services or real member records. Publishes every Store
// link theme and template through the real API routes, so the browser checks
// in browser-checks/ open the same HTML, headers and files a visitor gets.
//   npm run store-link:preview            (then open http://127.0.0.1:4178/p/<slug>)
//   npm run check:store-link-pages        (starts this server by itself)
import express from 'express';
import { randomUUID } from 'node:crypto';
import { crc32, deflateSync } from 'node:zlib';

import { createApp } from '../src/app.js';
import { readServerConfig } from '../src/config/env.js';
import { createMemoryTrialAccessStore } from '../src/modules/admin/trialAccess.js';
import { createDefaultLinkInBioAppearance, createDefaultLinkInBioTemplateAppearance } from '../src/modules/linkInBio/linkInBioAppearance.js';
import { profileTemplateCatalogVersion } from '../src/modules/linkInBio/profileTemplateCatalog.generated.js';
import {
  fixtureDescription, fixtureLinks, fixtureStoreName, storeLinkFixturePages, storeLinkPreviewPort, storeLinkPreviewReadyPath,
  type StoreLinkFixturePage
} from '../browser-checks/storeLinkFixtures.js';

const portArgument = process.argv.slice(2).find((value) => value.startsWith('--port='))?.slice('--port='.length);
if (portArgument !== undefined && (!/^\d+$/.test(portArgument) || Number(portArgument) < 1024 || Number(portArgument) > 65535)) {
  throw new Error('Use --port=<integer> between 1024 and 65535 for the local fixture.');
}
const port = portArgument === undefined ? storeLinkPreviewPort : Number(portArgument);
const origin = `http://127.0.0.1:${port}`;

// Every page owner gets a Pro trial, so 3D, Cartoon and Premium designs render
// as published instead of falling back to the free look.
const trials = createMemoryTrialAccessStore();
// TRIAL_ACCESS_ENABLED would demand a database; the in-memory trial store
// passed to createApp below replaces it.
const config = { ...readServerConfig({
  NODE_ENV: 'development',
  AUTH_PROVIDER: 'mock',
  BILLING_PROVIDER: 'mock',
  CAPTION_PROVIDER: 'mock',
  CAPTION_USAGE_STORE: 'memory',
  ANALYTICS_STORE: 'memory',
  POST_STORE: 'memory',
  PUBLISH_QUEUE: 'memory',
  SOCIAL_PUBLISHER: 'mock',
  SUBSCRIPTION_STORE: 'memory',
  TEMPLATE_STORE: 'memory',
  TRANSCRIPTION_PROVIDER: 'mock',
  VIDEO_STORAGE: 'mock',
  // The checks open a few hundred pages a minute from one address.
  RATE_LIMIT_MAX_REQUESTS: '100000',
  RATE_LIMIT_ADDRESS_MAX_REQUESTS: '100000'
}), trialAccessEnabled: true };
const api = createApp({ config, trialAccessStore: trials });

let ready = false;
const app = express();
app.get(storeLinkPreviewReadyPath, (_request, response) => {
  response.status(ready ? 200 : 503).json({ ready, pages: storeLinkFixturePages.length });
});
app.get('/', (_request, response) => {
  const rows = storeLinkFixturePages.map((page) => `<li><a href="/p/${page.slug}">${page.group} · ${page.label}</a></li>`).join('');
  response.type('html').send(`<!doctype html><meta charset="utf-8"><title>Store link fixtures</title><h1>Store link fixtures</h1><ul>${rows}</ul>`);
});
app.use(api);

// A small solid-colour PNG writer, so the fixture needs no image files.
const png = (width: number, height: number, colour: (x: number, y: number) => [number, number, number]) => {
  const stride = width * 3 + 1;
  const raw = Buffer.alloc(stride * height);
  for (let y = 0; y < height; y += 1) {
    for (let x = 0; x < width; x += 1) raw.set(colour(x, y), y * stride + 1 + x * 3);
  }
  const chunk = (type: string, data: Buffer) => {
    const body = Buffer.concat([Buffer.from(type, 'ascii'), data]);
    const length = Buffer.alloc(4); length.writeUInt32BE(data.length);
    const checksum = Buffer.alloc(4); checksum.writeUInt32BE(crc32(body));
    return Buffer.concat([length, body, checksum]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(width, 0); header.writeUInt32BE(height, 4); header[8] = 8; header[9] = 2;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', header), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
};
const blend = (from: number[], to: number[], amount: number) => from.map((value, index) => Math.round(value + (to[index] - value) * amount)) as [number, number, number];
const images = {
  logo: png(256, 256, (x, y) => (Math.hypot(x - 128, y - 128) < 92 ? [255, 244, 220] : [22, 120, 74])),
  cover: png(1200, 600, (x, y) => blend([214, 92, 60], [62, 44, 120], (x / 1200 + y / 600) / 2)),
  background: png(720, 1280, (_x, y) => blend([250, 236, 210], [120, 80, 50], y / 1280))
};

const call = async (path: string, userId: string, body: unknown) => {
  const response = await fetch(`${origin}${path}`, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-postdee-user-id': userId, 'x-postdee-profile-catalog': String(profileTemplateCatalogVersion) },
    body: JSON.stringify(body)
  });
  const json = await response.json() as Record<string, unknown>;
  if (!response.ok) throw new Error(`${path} for ${userId} answered ${response.status}: ${JSON.stringify(json)}`);
  return json;
};

const publish = async (page: StoreLinkFixturePage) => {
  const userId = `fixture-${page.slug}`;
  await trials.mutate({ requestId: randomUUID(), actorId: 'fixture-owner', userId, action: 'GRANT', plan: 'PRO', days: 30,
    reason: 'Store link browser check fixture', expectedVersion: 0 });
  const appearance = page.templateId ? createDefaultLinkInBioTemplateAppearance(page.templateId) : createDefaultLinkInBioAppearance(page.themeId);
  appearance.description = fixtureDescription;
  appearance.featuredLinkId = fixtureLinks[0].id;
  if (page.images) {
    const upload = async (slot: keyof typeof images) => {
      const result = await call('/link-in-bio/images', userId, { slot, imageBase64: images[slot].toString('base64') });
      return (result.image as { key: string }).key;
    };
    appearance.logoKey = await upload('logo');
    appearance.coverKey = await upload('cover');
    appearance.background = { ...appearance.background, mode: 'image', imageKey: await upload('background') };
  }
  await call('/link-in-bio/publish', userId, { storeName: fixtureStoreName, slug: page.slug, links: fixtureLinks, appearance });
};

const server = app.listen(port, '127.0.0.1', () => {
  void (async () => {
    for (const page of storeLinkFixturePages) await publish(page);
    ready = true;
    console.log(`Store link fixtures: ${storeLinkFixturePages.length} pages at ${origin}/`);
  })().catch((error: unknown) => {
    console.error(error);
    server.close();
    // The app keeps in-memory timers alive; stop so the checks report the failure.
    process.exit(1);
  });
});
