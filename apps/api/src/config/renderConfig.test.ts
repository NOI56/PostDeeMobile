import { readFile } from 'node:fs/promises';

import { describe, expect, it } from 'vitest';

const readRenderConfig = async () =>
  readFile(new URL('../../../../render.yaml', import.meta.url), 'utf8');

const expectEnvValue = (source: string, key: string, value: string) => {
  expect(source).toMatch(new RegExp(`- key: ${key}\\s+value: ${value}`));
};

const expectEnvSecret = (source: string, key: string) => {
  expect(source).toMatch(new RegExp(`- key: ${key}\\s+sync: false`));
};

// Returns the trimmed lines of the list item whose `name:` is `name`, up to
// the next item at the same indentation, so a setting is checked on the right
// resource. The item may open with `- name:` or with another key (`- type:`).
const resourceBlock = (source: string, name: string) => {
  const lines = source.split(/\r?\n/);
  // Prefer an item that opens with `- name:`; a bare `name:` can also be a
  // reference such as `fromDatabase.name`.
  const listed = lines.findIndex((line) => line.trim() === `- name: ${name}`);
  const start =
    listed >= 0 ? listed : lines.findIndex((line) => line.trim() === `name: ${name}`);
  expect(start).toBeGreaterThanOrEqual(0);
  const nameLine = lines[start];
  const itemIndent = nameLine.trim().startsWith('-')
    ? nameLine.indexOf('-')
    : nameLine.search(/\S/) - 2;
  const end = lines.findIndex(
    (line, index) =>
      index > start && line.trim() !== '' && line.search(/\S/) <= itemIndent,
  );
  return lines.slice(start, end === -1 ? undefined : end).map((line) => line.trim());
};

describe('render.yaml production config', () => {
  it('persists API quota and business stores with Prisma', async () => {
    const source = await readRenderConfig();

    expect(source).toContain('- key: DATABASE_URL');
    expectEnvValue(source, 'TEMPLATE_STORE', 'prisma');
    expectEnvValue(source, 'POST_STORE', 'prisma');
    expectEnvValue(source, 'SUBSCRIPTION_STORE', 'prisma');
    expectEnvValue(source, 'ANALYTICS_STORE', 'prisma');
    expectEnvValue(source, 'CAPTION_USAGE_STORE', 'prisma');
    expectEnvValue(source, 'AI_EDIT_USAGE_STORE', 'prisma');
  });

  it('declares required secrets for enabled real providers', async () => {
    const source = await readRenderConfig();

    expectEnvValue(source, 'CAPTION_PROVIDER', 'gemini');
    expectEnvValue(source, 'GEMINI_CAPTION_MODEL', 'gemini-2.5-flash-lite');
    expectEnvValue(source, 'GEMINI_CAPTION_SMART_MODEL', 'gemini-3.5-flash-lite');
    expectEnvValue(source, 'GEMINI_CAPTION_FALLBACK_MODEL', 'gemini-3.1-flash-lite');
    // Smart captions are on in Production since 2026-12-01 (owner approval).
    expectEnvValue(source, 'AI_CAPTION_SMART_ENABLED', '"true"');
    // Business is offered since 2026-12-01 (owner approval).
    expectEnvValue(source, 'BILLING_BUSINESS_ENABLED', '"true"');
    // Short store links on postdee.link since 2026-12-01.
    expectEnvValue(source, 'PUBLIC_STORE_LINK_BASE_URL', 'https://postdee.link');
    // TikTok Direct Post is on in Production since 2026-12-01 (owner approval,
    // with posting opened).
    expectEnvValue(source, 'TIKTOK_DIRECT_POST_ENABLED', '"true"');
    expectEnvSecret(source, 'GEMINI_API_KEY');
    // Transcription is off on Production (owner decision 2026-11-24): AI
    // captions go to Gemini directly, so no ElevenLabs key is required to boot.
    expectEnvValue(source, 'TRANSCRIPTION_PROVIDER', 'disabled');
    expect(source).not.toContain('key: ELEVENLABS_');
    expect(source).not.toContain('EDIT_PLAN_');
    expect(source).not.toContain('GROQ_');
    // Posting is on in Production since 2026-12-01 (owner approval): paid
    // plans through PostProxy, free members through PostPeer, stats on.
    expectEnvValue(source, 'SOCIAL_PUBLISHER', 'postproxy');
    expectEnvSecret(source, 'POSTPROXY_API_KEY');
    expectEnvSecret(source, 'POSTPROXY_WEBHOOK_SECRET');
    expectEnvValue(source, 'PUBLIC_API_BASE_URL', 'https://postdee-api.onrender.com');
    expectEnvValue(source, 'SOCIAL_FREE_PLAN_PUBLISHER', 'postpeer');
    // Quoted: a bare on is a YAML 1.1 boolean.
    expectEnvValue(source, 'POST_STATS_SYNC', '"on"');
    // Account sets and paid extra sets are on since 2026-12-01 (owner
    // approval).
    expectEnvValue(source, 'SOCIAL_MULTI_ACCOUNT_ENABLED', '"true"');
    expectEnvValue(source, 'SOCIAL_EXTRA_SETS_ENABLED', '"true"');
    // The free plan cannot combine with direct TikTok publishing.
    expect(source).not.toContain('key: TIKTOK_PUBLISHER');
    // Quoted: a bare off is a YAML 1.1 boolean.
    expectEnvValue(source, 'SOCIAL_GROUP_CLEANUP', '"off"');
    // Reminder channels: switched on in Production by the owner (2026-12-21).
    expectEnvValue(source, 'REMINDER_CHANNELS', '"on"');
    expect(source).not.toContain('SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG');
    // Publishing key of the free plan on PostPeer, also used to delete
    // PostPeer profiles with the account.
    expectEnvSecret(source, 'POSTPEER_API_KEY');
    expectEnvSecret(source, 'GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN');
    expectEnvSecret(source, 'FIREBASE_SERVICE_ACCOUNT_JSON');
    expectEnvSecret(source, 'REVENUECAT_REST_API_V1_KEY');
    // Google Play and the Privacy Policy 1.0 require in-app account deletion.
    expectEnvValue(source, 'FIREBASE_AUTH_DELETE_ENABLED', '"true"');
    expect(source).not.toContain('POSTPEER_TIKTOK_ACCOUNT_ID');
    expect(source).not.toContain('POSTPEER_YOUTUBE_ACCOUNT_ID');
    expect(source).not.toContain('POSTPEER_INSTAGRAM_ACCOUNT_ID');
    expect(source).not.toContain('POSTPEER_FACEBOOK_ACCOUNT_ID');
  });

  it('serves the owner admin console on the Production API host', async () => {
    const source = await readRenderConfig();

    // Owners grant the Google reviewer's Pro trial and handle emailed
    // deletion requests here. Owner UIDs and the Firebase web config stay
    // out of git.
    expectEnvValue(source, 'ADMIN_CONSOLE_ENABLED', '"true"');
    expectEnvValue(source, 'TRIAL_ACCESS_ENABLED', '"true"');
    expectEnvValue(source, 'ADMIN_CONSOLE_ORIGIN', 'https://postdee-api.onrender.com');
    expectEnvValue(source, 'ADMIN_ENVIRONMENT', 'PRODUCTION');
    expectEnvSecret(source, 'ADMIN_OWNER_UIDS');
    expectEnvSecret(source, 'ADMIN_FIREBASE_WEB_CONFIG');
  });

  it('caps the Prisma connection pool of the single API instance', async () => {
    const source = await readRenderConfig();

    expectEnvValue(source, 'DATABASE_CONNECTION_LIMIT', '"20"');
  });

  it('limits production R2 signed upload URLs to five minutes', async () => {
    const source = await readRenderConfig();

    expectEnvValue(source, 'CLOUDFLARE_R2_UPLOAD_EXPIRES_SECONDS', '"300"');
  });

  it('requires managed multipart uploads so account deletion can abort every upload', async () => {
    const source = await readRenderConfig();

    // Legacy signed PUT URLs cannot be revoked and could land after deletion.
    expectEnvValue(source, 'UPLOAD_PROTOCOL_MODE', 'multipart');
    expectEnvValue(source, 'MULTIPART_UPLOAD_PART_SIZE_BYTES', '"16777216"');
    expectEnvValue(source, 'MULTIPART_UPLOAD_SESSION_EXPIRES_SECONDS', '"3600"');
  });

  it('never deploys Production automatically from a main commit', async () => {
    const source = await readRenderConfig();

    // A single main commit without [skip render] must not reach Production.
    expect(resourceBlock(source, 'postdee-api')).toContain('autoDeployTrigger: "off"');
  });

  it('keeps the Production database closed to connections from outside Render', async () => {
    const source = await readRenderConfig();

    expect(resourceBlock(source, 'postdee-postgres')).toContain('ipAllowList: []');
  });

  it('keeps one web instance while the deploy uses the in-process memory queue', async () => {
    const source = await readRenderConfig();

    expectEnvValue(source, 'PUBLISH_QUEUE', 'memory');
    expect(source).toMatch(/numInstances: 1/);
  });

  it('keeps native build tools through migration and prunes unused runtime modules before start', async () => {
    const source = await readRenderConfig();

    expect(source).toContain(
      'buildCommand: (npm install --include=dev && npm run prisma:generate && npm run build)',
    );
    expect(source).toContain(
      '|| (cd apps/api && npm install --include=dev && npm run prisma:generate && npm run build)',
    );
    expect(source).toContain(
      'preDeployCommand: npm run prisma:migrate:deploy || (cd apps/api',
    );
    expect(source).toContain(
      'startCommand: npm prune --omit=dev --omit=optional && npm run start || (cd apps/api && npm prune --omit=dev --omit=optional && npm run start)',
    );
  });
});
