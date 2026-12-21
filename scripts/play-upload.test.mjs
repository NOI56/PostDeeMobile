import assert from 'node:assert/strict';
import { createVerify, generateKeyPairSync } from 'node:crypto';
import { join } from 'node:path';
import { test } from 'node:test';
import {
  DEFAULT_PACKAGE,
  PlayApiError,
  UsageError,
  buildTrackUpdate,
  checkAccess,
  createJwtAssertion,
  createPlayApi,
  defaultKeyPath,
  parseArgs,
  parseReleaseNotes,
  parseServiceAccountKey,
  uploadDraftRelease,
} from './play-upload.mjs';

const NOTES = `# รุ่น 2034 (แทร็ก Production): ข้อความประจำรุ่น

ต่อจากรุ่น 2033

<th>
• หน้าสร้างโพสต์เลื่อนลื่นขึ้น
• แก้ไขข้อผิดพลาด
</th>
<en-US>
• Smoother create post
• Bug fixes
</en-US>
<ja-JP>
• 投稿作成がなめらかに
• 不具合の修正
</ja-JP>
`;

const releaseNotes = parseReleaseNotes(NOTES);
const env = { USERPROFILE: 'C:\\Users\\tester' };

test('parseArgs reads an upload and defaults package, track and key', () => {
  const options = parseArgs(['--aab', 'out/postdee-2035.aab', '--version-code', '2035', '--notes', 'n.md'], env);
  assert.equal(options.mode, 'upload');
  assert.equal(options.versionCode, '2035');
  assert.equal(options.packageName, DEFAULT_PACKAGE);
  assert.equal(options.track, 'production');
  assert.equal(options.keyPath, join('C:\\Users\\tester', '.postdee', 'play-release-upload.json'));
});

test('parseArgs check mode needs no bundle', () => {
  assert.equal(parseArgs(['--check'], env).mode, 'check');
});

test('parseArgs refuses missing or malformed values', () => {
  assert.throws(() => parseArgs(['--version-code', '2035', '--notes', 'n.md'], env), /--aab is required/);
  assert.throws(() => parseArgs(['--aab', 'a.apk', '--version-code', '1', '--notes', 'n'], env), /\.aab/);
  assert.throws(() => parseArgs(['--aab', 'a.aab', '--version-code', '20x5', '--notes', 'n'], env), /whole number/);
  assert.throws(() => parseArgs(['--aab', 'a.aab', '--version-code', '2035'], env), /--notes is required/);
  assert.throws(() => parseArgs(['--aab'], env), /needs a value/);
  assert.throws(() => parseArgs(['--aab', '--check'], env), /needs a value/);
  assert.throws(() => parseArgs(['--send-for-review'], env), /Unknown option/);
  assert.throws(() => parseArgs(['--check', '--track', 'prod/../x'], env), /track name/);
});

test('defaultKeyPath prefers POSTDEE_PLAY_UPLOAD_KEY', () => {
  assert.equal(defaultKeyPath({ ...env, POSTDEE_PLAY_UPLOAD_KEY: 'D:\\k.json' }), 'D:\\k.json');
});

test('parseReleaseNotes reads the three languages and ignores the heading', () => {
  assert.deepEqual(
    releaseNotes.map((note) => note.language),
    ['th', 'en-US', 'ja-JP'],
  );
  assert.equal(releaseNotes[1].text, '• Smoother create post\n• Bug fixes');
});

test('parseReleaseNotes accepts Windows line endings', () => {
  assert.equal(parseReleaseNotes(NOTES.replace(/\n/g, '\r\n')).length, 3);
});

test('parseReleaseNotes refuses a missing, empty, repeated or too long language', () => {
  assert.throws(() => parseReleaseNotes(NOTES.replace(/<ja-JP>[\s\S]*<\/ja-JP>/, '')), /missing: ja-JP/);
  assert.throws(() => parseReleaseNotes(NOTES.replace('• Smoother create post\n• Bug fixes', '  ')), /en-US are empty/);
  assert.throws(() => parseReleaseNotes(`${NOTES}<th>\nอีกครั้ง\n</th>\n`), /th twice/);
  assert.throws(
    () => parseReleaseNotes(NOTES.replace('• Bug fixes', 'x'.repeat(501))),
    /en-US have \d+ characters; Google Play allows 500/,
  );
});

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const privatePem = privateKey.export({ type: 'pkcs8', format: 'pem' });
const keyJson = JSON.stringify({
  type: 'service_account',
  client_email: 'uploader@example.iam.gserviceaccount.com',
  private_key: privatePem,
  token_uri: 'https://oauth2.googleapis.com/token',
});

test('parseServiceAccountKey reads the fields it needs', () => {
  const key = parseServiceAccountKey(keyJson);
  assert.equal(key.clientEmail, 'uploader@example.iam.gserviceaccount.com');
  assert.equal(key.tokenUri, 'https://oauth2.googleapis.com/token');
});

test('parseServiceAccountKey errors never repeat the key text', () => {
  for (const text of ['not json ' + privatePem, JSON.stringify({ type: 'user', private_key: privatePem })]) {
    try {
      parseServiceAccountKey(text);
      assert.fail('expected an error');
    } catch (error) {
      assert.ok(error instanceof UsageError);
      assert.ok(!error.message.includes('PRIVATE KEY'));
    }
  }
});

test('createJwtAssertion signs the androidpublisher scope with RS256', () => {
  const key = parseServiceAccountKey(keyJson);
  const [header, claims, signature] = createJwtAssertion(key, 1_000_000).split('.');
  assert.deepEqual(JSON.parse(Buffer.from(header, 'base64url')), { alg: 'RS256', typ: 'JWT' });
  assert.deepEqual(JSON.parse(Buffer.from(claims, 'base64url')), {
    iss: 'uploader@example.iam.gserviceaccount.com',
    scope: 'https://www.googleapis.com/auth/androidpublisher',
    aud: 'https://oauth2.googleapis.com/token',
    iat: 1_000_000,
    exp: 1_003_600,
  });
  const verified = createVerify('RSA-SHA256')
    .update(`${header}.${claims}`)
    .verify(publicKey, Buffer.from(signature, 'base64url'));
  assert.equal(verified, true);
});

const liveTrack = { track: 'production', releases: [{ name: '2034 (1.0.0)', status: 'completed', versionCodes: ['2034'] }] };

test('buildTrackUpdate keeps the live release and adds a draft only', () => {
  const body = buildTrackUpdate(liveTrack, { track: 'production', versionCode: '2035', releaseNotes });
  assert.equal(body.track, 'production');
  assert.deepEqual(body.releases[0], liveTrack.releases[0]);
  assert.deepEqual(body.releases[1], { status: 'draft', versionCodes: ['2035'], releaseNotes });
  assert.equal(body.releases.length, 2);
});

test('buildTrackUpdate names the draft only when asked', () => {
  const body = buildTrackUpdate({}, { track: 'production', versionCode: 2035, releaseNotes, releaseName: '2035 (1.0.0)' });
  assert.deepEqual(body.releases, [{ status: 'draft', versionCodes: ['2035'], releaseNotes, name: '2035 (1.0.0)' }]);
});

test('buildTrackUpdate refuses to touch a draft, a staged rollout or a halted release', () => {
  for (const status of ['draft', 'inProgress', 'halted']) {
    const track = { releases: [...liveTrack.releases, { status, versionCodes: ['2035'] }] };
    assert.throws(
      () => buildTrackUpdate(track, { track: 'production', versionCode: '2036', releaseNotes }),
      new RegExp(`already has a ${status} release \\(2035\\)`),
    );
  }
});

test('buildTrackUpdate refuses a version code the track already has', () => {
  assert.throws(
    () => buildTrackUpdate(liveTrack, { track: 'production', versionCode: '2034', releaseNotes }),
    /Version code 2034 is already/,
  );
});

// A fake transport that records every call and answers like Google Play.
const fakeTransport = ({ track = liveTrack, bundle = { versionCode: 2035, sha256: 'abc123' }, failOn = null } = {}) => {
  const calls = [];
  const answer = (method, url, body) => {
    calls.push({ method, url, body });
    if (failOn && url.includes(failOn)) throw new Error(`fake failure at ${failOn}`);
    if (method === 'POST' && url.endsWith('/edits')) return { id: 'edit-1' };
    if (method === 'GET') return track;
    if (method === 'PUT') return body;
    return {};
  };
  return {
    calls,
    json: async (method, url, body) => answer(method, url, body),
    upload: async (url, filePath) => {
      answer('UPLOAD', `${url}#${filePath}`);
      return bundle;
    },
  };
};

const run = (transport, overrides = {}) =>
  uploadDraftRelease({
    api: createPlayApi({ packageName: DEFAULT_PACKAGE, transport }),
    aabPath: 'E:/out/postdee-2035.aab',
    aabSha256: 'ABC123',
    versionCode: '2035',
    releaseNotes,
    track: 'production',
    ...overrides,
  });

const step = ({ method, url }) => {
  const path = new URL(url.split('#')[0]).pathname.replace(/.*\/applications\/com\.postdee\.postdee_mobile/, '');
  return `${method} ${path}${url.includes('?') ? url.slice(url.indexOf('?')).split('#')[0] : ''}`;
};

test('uploadDraftRelease uploads, adds a draft and commits without sending for review', async () => {
  const transport = fakeTransport();
  const result = await run(transport);
  assert.deepEqual(transport.calls.map(step), [
    'POST /edits',
    'GET /edits/edit-1/tracks/production',
    'UPLOAD /edits/edit-1/bundles?uploadType=media',
    'PUT /edits/edit-1/tracks/production',
    'POST /edits/edit-1:validate',
    'POST /edits/edit-1:commit?changesNotSentForReview=true',
  ]);
  assert.ok(transport.calls[0].url.startsWith('https://androidpublisher.googleapis.com/androidpublisher/v3/'));
  assert.ok(transport.calls[2].url.startsWith('https://androidpublisher.googleapis.com/upload/androidpublisher/v3/'));
  const put = transport.calls[3].body;
  assert.deepEqual(
    put.releases.map((release) => release.status),
    ['completed', 'draft'],
  );
  assert.deepEqual(result, { editId: 'edit-1', versionCode: '2035', sha256: 'abc123', track: 'production' });
});

test('uploadDraftRelease never commits a release that is not a draft', async () => {
  const transport = fakeTransport();
  await run(transport);
  const added = transport.calls.find((call) => call.method === 'PUT').body.releases.at(-1);
  assert.equal(added.status, 'draft');
  assert.equal(added.userFraction, undefined);
  const commits = transport.calls.filter((call) => call.url.includes(':commit'));
  assert.equal(commits.length, 1);
  assert.match(commits[0].url, /changesNotSentForReview=true$/);
});

test('uploadDraftRelease commits the draft without the parameter when Play refuses it', async () => {
  const transport = fakeTransport();
  const original = transport.json;
  transport.json = async (method, url, body) => {
    if (url.endsWith(':commit?changesNotSentForReview=true')) {
      transport.calls.push({ method, url, body });
      throw new PlayApiError(
        method,
        url,
        400,
        JSON.stringify({
          error: {
            message:
              'Changes are sent for review automatically. The query parameter changesNotSentForReview must not be set.',
          },
        }),
      );
    }
    return original(method, url, body);
  };
  const result = await run(transport);
  assert.deepEqual(transport.calls.slice(-2).map(step), [
    'POST /edits/edit-1:commit?changesNotSentForReview=true',
    'POST /edits/edit-1:commit',
  ]);
  assert.equal(transport.calls.find((call) => call.method === 'PUT').body.releases.at(-1).status, 'draft');
  assert.equal(result.versionCode, '2035');
});

test('uploadDraftRelease does not retry the commit after any other error', async () => {
  const transport = fakeTransport({ failOn: ':commit' });
  await assert.rejects(run(transport), /fake failure at :commit/);
  assert.equal(transport.calls.filter((call) => call.url.includes(':commit')).length, 1);
  assert.equal(transport.calls.at(-1).method, 'DELETE');
});

test('uploadDraftRelease stops before uploading when the track holds a draft', async () => {
  const transport = fakeTransport({ track: { releases: [{ status: 'draft', versionCodes: ['2035'] }] } });
  await assert.rejects(run(transport), /already has a draft release/);
  assert.deepEqual(transport.calls.map(step), [
    'POST /edits',
    'GET /edits/edit-1/tracks/production',
    'DELETE /edits/edit-1',
  ]);
});

test('uploadDraftRelease discards the edit when Play reads another version code', async () => {
  const transport = fakeTransport({ bundle: { versionCode: 2034, sha256: 'abc123' } });
  await assert.rejects(run(transport), /read version code 2034, not the expected 2035/);
  assert.equal(transport.calls.at(-1).method, 'DELETE');
  assert.ok(!transport.calls.some((call) => call.url.includes(':commit')));
});

test('uploadDraftRelease discards the edit when the uploaded file hash differs', async () => {
  const transport = fakeTransport({ bundle: { versionCode: 2035, sha256: 'ffff' } });
  await assert.rejects(run(transport), /received SHA-256 ffff, not the local ABC123/);
  assert.equal(transport.calls.at(-1).method, 'DELETE');
});

test('uploadDraftRelease discards the edit when validation fails', async () => {
  const transport = fakeTransport({ failOn: ':validate' });
  await assert.rejects(run(transport), /fake failure at :validate/);
  assert.equal(transport.calls.at(-1).method, 'DELETE');
  assert.ok(!transport.calls.some((call) => call.url.includes(':commit')));
});

test('uploadDraftRelease keeps the first error when discarding the edit also fails', async () => {
  const transport = fakeTransport({ failOn: '/bundles' });
  const original = transport.json;
  transport.json = async (method, url, body) => {
    if (method === 'DELETE') throw new Error('delete failed');
    return original(method, url, body);
  };
  const lines = [];
  await assert.rejects(run(transport, { log: (line) => lines.push(line) }), /fake failure at \/bundles/);
  assert.ok(lines.some((line) => line.includes('Could not discard edit edit-1')));
});

test('checkAccess reads the track and discards the edit', async () => {
  const transport = fakeTransport();
  const result = await checkAccess({ api: createPlayApi({ packageName: DEFAULT_PACKAGE, transport }), track: 'production' });
  assert.deepEqual(result, {
    track: 'production',
    releases: [{ name: '2034 (1.0.0)', status: 'completed', versionCodes: ['2034'] }],
  });
  assert.deepEqual(transport.calls.map(step), [
    'POST /edits',
    'GET /edits/edit-1/tracks/production',
    'DELETE /edits/edit-1',
  ]);
});
