import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';

import { normalizePersistedPlatformSettings } from '../posts/platformSettings.js';
import type { Platform } from '../posts/postStore.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Reminder platform backfill tests require the dedicated loopback fixture on port 55441');
  }
}

const readSql = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8');
const backfillSql = readSql('../../../prisma/migrations/20261218100100_reminder_platform_backfill/migration.sql');
const reverseSql = readSql('../../../prisma/rollback/20261218_reminder_platform_values_reverse.sql');

// One statement per entry, comments and the script's own BEGIN/COMMIT left
// out (the test runs every statement in one transaction of its own). A
// dollar-quoted body ($$ ... $$) stays one statement.
const splitStatements = (sql: string) => {
  const statements: string[] = [];
  let current = '';
  let inBody = false;
  for (const line of sql.split(/\r?\n/)) {
    const trimmed = line.trim();
    if (!inBody && (trimmed === '' || trimmed.startsWith('--'))) continue;
    current += `${line}\n`;
    if ((line.match(/\$\$/g) ?? []).length % 2 === 1) inBody = !inBody;
    if (!inBody && trimmed.endsWith(';')) {
      statements.push(current.trim());
      current = '';
    }
  }
  return statements.filter((statement) => !/^(BEGIN|COMMIT);$/i.test(statement));
};

const newValues = ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'];

// The reminder platforms backfill (2026-12-18) and its reverse script on real
// PostgreSQL. Both run the shipped SQL files against copies of the affected
// tables in a schema of their own, so rows of other suites in the fixture
// database are never moved.
describe.skipIf(!databaseUrl).sequential('reminder platform backfill and reverse on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } }
  });
  const schema = `reminder_backfill_${randomUUID().replaceAll('-', '')}`;
  const tables = [
    'Post', 'PlatformPublish', 'MonthlyPostUnitReturn', 'SocialConnection', 'SocialConnectAttempt',
    'SocialConnectionTransfer', 'ServiceIncident'
  ];
  const at = '2026-12-16T03:00:00.000Z';

  // Runs SQL with the copied tables first on the search path ("Platform" and
  // the other types still come from public).
  const run = async (statements: string[]) => prisma.$transaction(async (transaction) => {
    await transaction.$executeRawUnsafe(`SET LOCAL search_path TO "${schema}", public`);
    for (const statement of statements) await transaction.$executeRawUnsafe(statement);
  });
  const query = async <T>(sql: string) => prisma.$transaction(async (transaction) => {
    await transaction.$executeRawUnsafe(`SET LOCAL search_path TO "${schema}", public`);
    return transaction.$queryRawUnsafe<T>(sql);
  });
  const sqlText = (value: string) => `'${value.replaceAll("'", "''")}'`;
  const sqlJson = (value: unknown) => `${sqlText(JSON.stringify(value))}::jsonb`;
  const sqlPlatforms = (values: string[]) => `ARRAY[${values.map(sqlText).join(', ')}]::"Platform"[]`;

  type PostFixture = {
    id: string; userId: string; platforms: string[]; publishProvider?: string; refunded?: string[]; addonPostUnits?: number;
    targets?: Record<string, unknown>; videoKeys?: Record<string, string>; settings?: Record<string, unknown>;
  };
  const insertPost = (post: PostFixture) => `INSERT INTO "Post" ("id", "userId", "caption", "videoS3Key", "status",
      "selectedPlatforms", "refundedPlatforms", "addonPostUnits", "publishProvider", "platformTargets", "platformVideoS3Keys",
      "platformSettings", "updatedAt")
    VALUES (${sqlText(post.id)}, ${sqlText(post.userId)}, 'Fixture', ${sqlText(`uploads/${post.userId}/${post.id}.mp4`)}, 'QUEUED',
      ${sqlPlatforms(post.platforms)}, ${sqlPlatforms(post.refunded ?? [])}, ${post.addonPostUnits ?? 0},
      ${post.publishProvider ? sqlText(post.publishProvider) : 'NULL'}, ${post.targets ? sqlJson(post.targets) : 'NULL'},
      ${post.videoKeys ? sqlJson(post.videoKeys) : 'NULL'}, ${post.settings ? sqlJson(post.settings) : 'NULL'}, now())`;
  const insertRow = (postId: string, platform: string, deliveryProvider: string | null) =>
    `INSERT INTO "PlatformPublish" ("id", "postId", "platform", "deliveryProvider", "updatedAt")
      VALUES (${sqlText(`${postId}-${platform}`)}, ${sqlText(postId)}, ${sqlText(platform)}, ${deliveryProvider ? sqlText(deliveryProvider) : 'NULL'}, now())`;
  const insertReturn = (userId: string, postId: string, platform: string) =>
    `INSERT INTO "MonthlyPostUnitReturn" ("id", "userId", "postId", "platform", "postCreatedAt")
      VALUES (${sqlText(`${postId}-${platform}-return`)}, ${sqlText(userId)}, ${sqlText(postId)}, ${sqlText(platform)}, ${sqlText(at)})`;
  const insertConnection = (connection: {
    id: string; userId: string; platform: string; setNumber: number; provider: string; accountId: string; accountKind?: string;
  }) => `INSERT INTO "SocialConnection" ("id", "userId", "platform", "setNumber", "provider", "postPeerAccountId", "accountKind",
      "displayName", "updatedAt")
    VALUES (${sqlText(connection.id)}, ${sqlText(connection.userId)}, ${sqlText(connection.platform)}, ${connection.setNumber},
      ${sqlText(connection.provider)}, ${sqlText(connection.accountId)}, ${connection.accountKind ? sqlText(connection.accountKind) : 'NULL'},
      ${sqlText(`name of ${connection.id}`)}, now())`;

  type PostRow = {
    id: string; selectedPlatforms: string[]; refundedPlatforms: string[]; addonPostUnits: number;
    platformTargets: Record<string, unknown> | null; platformVideoS3Keys: Record<string, string> | null;
    platformSettings: Record<string, unknown> | null;
  };
  // Arrays of the "Platform" enum come back as text arrays.
  const readPosts = () => query<PostRow[]>(`SELECT "id", "selectedPlatforms"::text[] AS "selectedPlatforms",
      "refundedPlatforms"::text[] AS "refundedPlatforms", "addonPostUnits", "platformTargets", "platformVideoS3Keys", "platformSettings"
    FROM "Post" ORDER BY "id"`);
  const postOf = async (id: string) => (await readPosts()).find((post) => post.id === id)!;
  const readRows = () => query<Array<{ postId: string; platform: string; deliveryProvider: string | null }>>(
    `SELECT "postId", "platform"::text AS "platform", "deliveryProvider" FROM "PlatformPublish" ORDER BY "postId", "platform"::text`);
  const readReturns = () => query<Array<{ postId: string; platform: string }>>(
    `SELECT "postId", "platform"::text AS "platform" FROM "MonthlyPostUnitReturn" ORDER BY "postId", "platform"::text`);
  const readConnections = () => query<Array<{
    id: string; userId: string; platform: string; setNumber: number; provider: string; accountKind: string | null; postPeerAccountId: string;
  }>>(`SELECT "id", "userId", "platform"::text AS "platform", "setNumber", "provider", "accountKind", "postPeerAccountId"
    FROM "SocialConnection" ORDER BY "id"`);
  const snapshot = async () => ({
    posts: await readPosts(), rows: await readRows(), returns: await readReturns(), connections: await readConnections()
  });

  const automaticPost: PostFixture = {
    id: 'post-auto', userId: 'seller-a', platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], publishProvider: 'POSTPROXY',
    refunded: ['INSTAGRAM_REELS'],
    targets: { INSTAGRAM_REELS: { accountId: 'prof-ig', connectedAt: at }, FACEBOOK_REELS: { accountId: 'prof-fb', connectedAt: at } },
    videoKeys: { FACEBOOK_REELS: 'uploads/seller-a/auto-fb.mp4' },
    settings: { INSTAGRAM_REELS: { shareToFeed: true, caption: 'auto' }, FACEBOOK_REELS: { publishMode: 'PUBLISH' } }
  };

  beforeAll(async () => {
    await prisma.$executeRawUnsafe(`CREATE SCHEMA "${schema}"`);
    for (const table of tables) {
      await prisma.$executeRawUnsafe(`CREATE TABLE "${schema}"."${table}" (LIKE public."${table}" INCLUDING ALL)`);
    }
    // As stored by the API of 2026-12-16: reminder channels and reminder
    // posts on INSTAGRAM_REELS / FACEBOOK_REELS.
    await run([
      // Seller A, set 1: an automatic Instagram and a reminder Facebook group.
      insertConnection({ id: 'c-ig-auto', userId: 'seller-a', platform: 'INSTAGRAM_REELS', setNumber: 1, provider: 'POSTPROXY', accountId: 'prof-ig' }),
      insertConnection({ id: 'c-fb-group', userId: 'seller-a', platform: 'FACEBOOK_REELS', setNumber: 1, provider: 'REMINDER',
        accountId: 'reminder:group-1', accountKind: 'GROUP' }),
      // Seller A, set 2: a reminder Instagram personal account and a reminder Facebook profile.
      insertConnection({ id: 'c-ig-personal', userId: 'seller-a', platform: 'INSTAGRAM_REELS', setNumber: 2, provider: 'REMINDER',
        accountId: 'reminder:ig-2', accountKind: 'PERSONAL' }),
      insertConnection({ id: 'c-fb-profile', userId: 'seller-a', platform: 'FACEBOOK_REELS', setNumber: 2, provider: 'REMINDER',
        accountId: 'reminder:profile-2', accountKind: 'PROFILE' }),
      // Seller B: an automatic Facebook Page.
      insertConnection({ id: 'c-fb-page', userId: 'seller-b', platform: 'FACEBOOK_REELS', setNumber: 1, provider: 'POSTPROXY', accountId: 'prof-page' }),
      insertPost(automaticPost),
      insertRow('post-auto', 'INSTAGRAM_REELS', null),
      insertRow('post-auto', 'FACEBOOK_REELS', null),
      insertReturn('seller-a', 'post-auto', 'INSTAGRAM_REELS'),
      insertPost({
        id: 'post-r1', userId: 'seller-a', platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], publishProvider: 'REMINDER',
        refunded: ['FACEBOOK_REELS'],
        targets: { INSTAGRAM_REELS: { accountId: 'reminder:ig-2', connectedAt: at }, FACEBOOK_REELS: { accountId: 'reminder:profile-2', connectedAt: at } },
        videoKeys: { FACEBOOK_REELS: 'uploads/seller-a/r1-fb.mp4' },
        settings: { INSTAGRAM_REELS: { shareToFeed: true, caption: 'IG words' }, FACEBOOK_REELS: { publishMode: 'PUBLISH' } }
      }),
      insertRow('post-r1', 'INSTAGRAM_REELS', 'REMINDER'),
      insertRow('post-r1', 'FACEBOOK_REELS', 'REMINDER'),
      insertReturn('seller-a', 'post-r1', 'FACEBOOK_REELS'),
      insertPost({
        id: 'post-r2', userId: 'seller-a', platforms: ['FACEBOOK_REELS'], publishProvider: 'REMINDER',
        targets: { FACEBOOK_REELS: { accountId: 'reminder:group-1', connectedAt: at } },
        settings: { FACEBOOK_REELS: { publishMode: 'PUBLISH', caption: 'group words' } }
      }),
      insertRow('post-r2', 'FACEBOOK_REELS', 'REMINDER'),
      // Bound to a Facebook channel removed since: read as a profile.
      insertPost({
        id: 'post-r3', userId: 'seller-a', platforms: ['FACEBOOK_REELS'], publishProvider: 'REMINDER',
        targets: { FACEBOOK_REELS: { accountId: 'reminder:gone', connectedAt: at } }
      }),
      insertRow('post-r3', 'FACEBOOK_REELS', 'REMINDER')
    ]);
  });

  afterAll(async () => {
    try { await prisma.$executeRawUnsafe(`DROP SCHEMA IF EXISTS "${schema}" CASCADE`); }
    finally { await prisma.$disconnect(); }
  });

  it('moves every reminder row to its own platform and leaves automatic rows alone', async () => {
    const before = await snapshot();
    const statements = splitStatements(backfillSql);
    expect(statements).toHaveLength(4);
    await run(statements);

    expect((await readConnections()).map(({ id, platform, setNumber, provider, accountKind }) => [id, platform, setNumber, provider, accountKind]))
      .toEqual([
        ['c-fb-group', 'FACEBOOK_GROUP', 1, 'REMINDER', 'GROUP'],
        ['c-fb-page', 'FACEBOOK_REELS', 1, 'POSTPROXY', null],
        ['c-fb-profile', 'FACEBOOK_PROFILE', 2, 'REMINDER', 'PROFILE'],
        ['c-ig-auto', 'INSTAGRAM_REELS', 1, 'POSTPROXY', null],
        ['c-ig-personal', 'INSTAGRAM_PERSONAL', 2, 'REMINDER', 'PERSONAL']
      ]);
    expect(await postOf('post-r1')).toEqual({
      id: 'post-r1', selectedPlatforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE'], refundedPlatforms: ['FACEBOOK_PROFILE'], addonPostUnits: 0,
      platformTargets: {
        INSTAGRAM_PERSONAL: { accountId: 'reminder:ig-2', connectedAt: at }, FACEBOOK_PROFILE: { accountId: 'reminder:profile-2', connectedAt: at }
      },
      platformVideoS3Keys: { FACEBOOK_PROFILE: 'uploads/seller-a/r1-fb.mp4' },
      platformSettings: { INSTAGRAM_PERSONAL: { caption: 'IG words' }, FACEBOOK_PROFILE: {} }
    });
    expect(await postOf('post-r2')).toMatchObject({
      selectedPlatforms: ['FACEBOOK_GROUP'], platformTargets: { FACEBOOK_GROUP: { accountId: 'reminder:group-1', connectedAt: at } },
      platformSettings: { FACEBOOK_GROUP: { caption: 'group words' } }, platformVideoS3Keys: null
    });
    expect(await postOf('post-r3')).toMatchObject({ selectedPlatforms: ['FACEBOOK_PROFILE'], platformSettings: null });
    expect((await readRows()).filter((row) => row.postId !== 'post-auto')).toEqual([
      { postId: 'post-r1', platform: 'FACEBOOK_PROFILE', deliveryProvider: 'REMINDER' },
      { postId: 'post-r1', platform: 'INSTAGRAM_PERSONAL', deliveryProvider: 'REMINDER' },
      { postId: 'post-r2', platform: 'FACEBOOK_GROUP', deliveryProvider: 'REMINDER' },
      { postId: 'post-r3', platform: 'FACEBOOK_PROFILE', deliveryProvider: 'REMINDER' }
    ]);
    expect(await readReturns()).toEqual([
      { postId: 'post-auto', platform: 'INSTAGRAM_REELS' }, { postId: 'post-r1', platform: 'FACEBOOK_PROFILE' }
    ]);
    // The automatic post, its rows and its unit return are exactly as before.
    expect(await postOf('post-auto')).toEqual(before.posts.find((post) => post.id === 'post-auto'));
    expect((await readRows()).filter((row) => row.postId === 'post-auto'))
      .toEqual(before.rows.filter((row) => row.postId === 'post-auto'));
    // The API reads every moved post's settings.
    for (const post of await readPosts()) {
      expect(() => normalizePersistedPlatformSettings(post.platformSettings, post.selectedPlatforms as Platform[])).not.toThrow();
    }
  });

  it('changes nothing when it runs again', async () => {
    const before = await snapshot();
    await run(splitStatements(backfillSql));
    expect(await snapshot()).toEqual(before);
  });

  it('reverses for an older build: drops what the older build cannot hold and moves the rest back', async () => {
    // Written by the new API after the backfill.
    await run([
      // Seller A, set 1: an Instagram personal account beside the automatic
      // one, and a Facebook profile beside the group (no Page).
      insertConnection({ id: 'c-ig-personal-1', userId: 'seller-a', platform: 'INSTAGRAM_PERSONAL', setNumber: 1, provider: 'REMINDER',
        accountId: 'reminder:ig-1', accountKind: 'PERSONAL' }),
      insertConnection({ id: 'c-fb-profile-1', userId: 'seller-a', platform: 'FACEBOOK_PROFILE', setNumber: 1, provider: 'REMINDER',
        accountId: 'reminder:profile-1', accountKind: 'PROFILE' }),
      // Seller B: a Facebook group beside the Page.
      insertConnection({ id: 'c-fb-group-b', userId: 'seller-b', platform: 'FACEBOOK_GROUP', setNumber: 1, provider: 'REMINDER',
        accountId: 'reminder:group-b', accountKind: 'GROUP' }),
      // A profile and a group in one post, both paid with add-on units, the group refunded.
      insertPost({
        id: 'post-r4', userId: 'seller-a', platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], publishProvider: 'REMINDER',
        refunded: ['FACEBOOK_GROUP'], addonPostUnits: 2,
        targets: { FACEBOOK_PROFILE: { accountId: 'reminder:profile-1', connectedAt: at }, FACEBOOK_GROUP: { accountId: 'reminder:group-1', connectedAt: at } },
        videoKeys: { FACEBOOK_GROUP: 'uploads/seller-a/r4-group.mp4' },
        settings: { FACEBOOK_PROFILE: { caption: 'profile words' }, FACEBOOK_GROUP: {} }
      }),
      insertRow('post-r4', 'FACEBOOK_PROFILE', 'REMINDER'),
      insertRow('post-r4', 'FACEBOOK_GROUP', 'REMINDER'),
      insertReturn('seller-a', 'post-r4', 'FACEBOOK_GROUP')
    ]);
    const before = await snapshot();
    await run(splitStatements(reverseSql));

    expect((await readConnections()).map(({ id, platform, setNumber, provider, accountKind }) => [id, platform, setNumber, provider, accountKind]))
      .toEqual([
        // Set 1 of seller A: the group goes (a profile is kept), and so does
        // the Instagram personal account beside the automatic Instagram.
        ['c-fb-page', 'FACEBOOK_REELS', 1, 'POSTPROXY', null],
        ['c-fb-profile', 'FACEBOOK_REELS', 2, 'REMINDER', 'PROFILE'],
        ['c-fb-profile-1', 'FACEBOOK_REELS', 1, 'REMINDER', 'PROFILE'],
        ['c-ig-auto', 'INSTAGRAM_REELS', 1, 'POSTPROXY', null],
        ['c-ig-personal', 'INSTAGRAM_REELS', 2, 'REMINDER', 'PERSONAL']
      ]);
    expect(await postOf('post-r1')).toEqual({
      id: 'post-r1', selectedPlatforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], refundedPlatforms: ['FACEBOOK_REELS'], addonPostUnits: 0,
      platformTargets: {
        INSTAGRAM_REELS: { accountId: 'reminder:ig-2', connectedAt: at }, FACEBOOK_REELS: { accountId: 'reminder:profile-2', connectedAt: at }
      },
      platformVideoS3Keys: { FACEBOOK_REELS: 'uploads/seller-a/r1-fb.mp4' },
      platformSettings: { INSTAGRAM_REELS: { shareToFeed: true, caption: 'IG words' }, FACEBOOK_REELS: { publishMode: 'PUBLISH' } }
    });
    expect(await postOf('post-r2')).toMatchObject({
      selectedPlatforms: ['FACEBOOK_REELS'], platformSettings: { FACEBOOK_REELS: { publishMode: 'PUBLISH', caption: 'group words' } }
    });
    expect(await postOf('post-r4')).toEqual({
      id: 'post-r4', selectedPlatforms: ['FACEBOOK_REELS'], refundedPlatforms: [], addonPostUnits: 1,
      platformTargets: { FACEBOOK_REELS: { accountId: 'reminder:profile-1', connectedAt: at } },
      platformVideoS3Keys: {},
      platformSettings: { FACEBOOK_REELS: { publishMode: 'PUBLISH', caption: 'profile words' } }
    });
    expect((await readRows()).filter((row) => row.postId === 'post-r4'))
      .toEqual([{ postId: 'post-r4', platform: 'FACEBOOK_REELS', deliveryProvider: 'REMINDER' }]);
    expect(await readReturns()).toEqual([
      { postId: 'post-auto', platform: 'INSTAGRAM_REELS' }, { postId: 'post-r1', platform: 'FACEBOOK_REELS' }
    ]);
    expect(await postOf('post-auto')).toEqual(before.posts.find((post) => post.id === 'post-auto'));
    // Nothing holds a new value; the settings read as the older build wrote them.
    const all = await snapshot();
    expect(JSON.stringify(all)).not.toMatch(new RegExp(newValues.join('|')));
    for (const post of all.posts) {
      expect(() => normalizePersistedPlatformSettings(post.platformSettings, post.selectedPlatforms as Platform[])).not.toThrow();
    }

    // A second run changes nothing.
    await run(splitStatements(reverseSql));
    expect(await snapshot()).toEqual(all);
  });

  it('changes nothing at all when a new value would remain', async () => {
    await run([
      insertConnection({ id: 'c-late', userId: 'seller-c', platform: 'INSTAGRAM_PERSONAL', setNumber: 1, provider: 'REMINDER',
        accountId: 'reminder:late', accountKind: 'PERSONAL' }),
      `INSERT INTO "ServiceIncident" ("id", "title", "message", "stage", "version", "createdBy", "updatedBy", "startedAt", "updatedAt", "platforms")
        VALUES ('incident-1', 'x', 'x', 'INVESTIGATING', 1, 'admin', 'admin', now(), now(), ${sqlPlatforms(['INSTAGRAM_PERSONAL'])})`
    ]);
    await expect(run(splitStatements(reverseSql))).rejects.toThrow(/Reminder platform values remain/);
    expect((await readConnections()).find((connection) => connection.id === 'c-late')).toMatchObject({ platform: 'INSTAGRAM_PERSONAL' });
  });
});
