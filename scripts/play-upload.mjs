import { createHash, createSign } from 'node:crypto';
import { createReadStream } from 'node:fs';
import { readFile, stat } from 'node:fs/promises';
import { request as httpsRequest } from 'node:https';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

// Uploads a signed PostDee app bundle to Google Play as a DRAFT release
// through the Google Play Developer Publishing API, so a release can be
// prepared without dragging the file into Play Console (the browser upload
// tools take at most 10 MB; a bundle is about 175 MB).
//
// It never sends anything for review and never starts a rollout: the new
// release is saved with status "draft" and the edit is committed with
// changesNotSentForReview=true. Opening the draft, choosing the rollout and
// sending it for review stay Play Console steps that need the owner's
// approval (AGENTS.md, "Standing Delivery Authorization").
//
// The service account key lives outside the repository (default
// %USERPROFILE%\.postdee\play-release-upload.json, or POSTDEE_PLAY_UPLOAD_KEY,
// or --key). Nothing here prints the key's contents.
//
// Usage:
//   node scripts/play-upload.mjs --check
//   node scripts/play-upload.mjs --aab <file.aab> --version-code <n> --notes <release-notes.md>
// Options: --track <name> (default production), --package <name>
// (default com.postdee.postdee_mobile), --release-name <text> (default: Play
// names it from the bundle's version name), --key <path>.

export const DEFAULT_PACKAGE = 'com.postdee.postdee_mobile';
export const DEFAULT_TRACK = 'production';
export const REQUIRED_NOTE_LANGUAGES = Object.freeze(['th', 'en-US', 'ja-JP']);
export const MAX_RELEASE_NOTE_LENGTH = 500;
const SCOPE = 'https://www.googleapis.com/auth/androidpublisher';
const DEFAULT_TOKEN_URI = 'https://oauth2.googleapis.com/token';
const API_ROOT = 'https://androidpublisher.googleapis.com';
// Releases in these states would be changed by a new draft or would make
// the result unclear; the script stops and leaves them to Play Console.
const BLOCKING_RELEASE_STATUSES = Object.freeze(['draft', 'inProgress', 'halted']);

export class UsageError extends Error {}

export class PlayApiError extends Error {
  constructor(method, url, status, body) {
    let detail = '';
    try {
      detail = JSON.parse(body)?.error?.message ?? '';
    } catch {
      detail = String(body ?? '').slice(0, 300);
    }
    super(`${method} ${new URL(url).pathname} failed with HTTP ${status}${detail ? `: ${detail}` : ''}`);
    this.status = status;
  }
}

export const defaultKeyPath = (env = process.env) =>
  env.POSTDEE_PLAY_UPLOAD_KEY || join(env.USERPROFILE || homedir(), '.postdee', 'play-release-upload.json');

export const parseArgs = (argv, env = process.env) => {
  const options = {
    mode: 'upload',
    aab: null,
    versionCode: null,
    notes: null,
    releaseName: null,
    track: DEFAULT_TRACK,
    packageName: DEFAULT_PACKAGE,
    keyPath: defaultKeyPath(env),
  };
  const valueFlags = {
    '--aab': 'aab',
    '--version-code': 'versionCode',
    '--notes': 'notes',
    '--release-name': 'releaseName',
    '--track': 'track',
    '--package': 'packageName',
    '--key': 'keyPath',
  };
  for (let index = 0; index < argv.length; index += 1) {
    const flag = argv[index];
    if (flag === '--check') {
      options.mode = 'check';
      continue;
    }
    const field = valueFlags[flag];
    if (!field) throw new UsageError(`Unknown option: ${flag}`);
    const value = argv[index + 1];
    if (value === undefined || value.startsWith('--')) throw new UsageError(`${flag} needs a value`);
    options[field] = value;
    index += 1;
  }
  if (!/^[a-z][a-zA-Z]*$/.test(options.track)) throw new UsageError(`Unexpected track name: ${options.track}`);
  if (!/^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$/.test(options.packageName)) {
    throw new UsageError(`Unexpected package name: ${options.packageName}`);
  }
  if (options.mode === 'check') return options;
  if (!options.aab) throw new UsageError('--aab is required');
  if (!options.aab.toLowerCase().endsWith('.aab')) throw new UsageError('--aab must be an .aab file');
  if (!options.notes) throw new UsageError('--notes is required');
  if (options.versionCode === null || !/^[1-9][0-9]*$/.test(options.versionCode)) {
    throw new UsageError('--version-code must be a positive whole number');
  }
  return options;
};

// Reads release notes in the format Play Console takes when pasted:
// <th>…</th>, <en-US>…</en-US>, <ja-JP>…</ja-JP>, each tag on its own line.
// Anything outside the tags (a heading, a source line) is ignored.
export const parseReleaseNotes = (
  text,
  { requiredLanguages = REQUIRED_NOTE_LANGUAGES, maxLength = MAX_RELEASE_NOTE_LENGTH } = {},
) => {
  const notes = [];
  const pattern = /^<([a-z]{2,3}(?:-[A-Z]{2})?)>\r?\n([\s\S]*?)\r?\n<\/\1>[ \t]*$/gm;
  for (const match of String(text).matchAll(pattern)) {
    const [, language, body] = match;
    const trimmed = body.trim();
    if (notes.some((note) => note.language === language)) {
      throw new UsageError(`Release notes have ${language} twice`);
    }
    if (!trimmed) throw new UsageError(`Release notes for ${language} are empty`);
    const length = [...trimmed].length;
    if (length > maxLength) {
      throw new UsageError(`Release notes for ${language} have ${length} characters; Google Play allows ${maxLength}`);
    }
    notes.push({ language, text: trimmed });
  }
  const missing = requiredLanguages.filter((language) => !notes.some((note) => note.language === language));
  if (missing.length) throw new UsageError(`Release notes are missing: ${missing.join(', ')}`);
  return notes;
};

export const parseServiceAccountKey = (text) => {
  let key;
  try {
    key = JSON.parse(text);
  } catch {
    throw new UsageError('The service account key file is not valid JSON');
  }
  if (key?.type !== 'service_account') throw new UsageError('The key file is not a service account key');
  if (typeof key.client_email !== 'string' || !key.client_email.includes('@')) {
    throw new UsageError('The key file has no client_email');
  }
  if (typeof key.private_key !== 'string' || !key.private_key.includes('PRIVATE KEY')) {
    throw new UsageError('The key file has no private_key');
  }
  return {
    clientEmail: key.client_email,
    privateKey: key.private_key,
    tokenUri: typeof key.token_uri === 'string' && key.token_uri ? key.token_uri : DEFAULT_TOKEN_URI,
  };
};

const base64Url = (value) => Buffer.from(value).toString('base64url');

export const createJwtAssertion = (key, nowSeconds) => {
  const header = base64Url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claims = base64Url(
    JSON.stringify({ iss: key.clientEmail, scope: SCOPE, aud: key.tokenUri, iat: nowSeconds, exp: nowSeconds + 3600 }),
  );
  const signature = createSign('RSA-SHA256').update(`${header}.${claims}`).sign(key.privateKey);
  return `${header}.${claims}.${signature.toString('base64url')}`;
};

// Builds the track body for tracks.update: the releases already in the
// track stay as they are, and the new draft is added. Refuses when the track
// already holds a draft, a staged rollout or a halted release, or the same
// version code, so nothing the owner prepared is replaced.
export const buildTrackUpdate = (currentTrack, { track, versionCode, releaseNotes, releaseName = null }) => {
  const releases = Array.isArray(currentTrack?.releases) ? currentTrack.releases : [];
  const blocking = releases.find((release) => BLOCKING_RELEASE_STATUSES.includes(release.status));
  if (blocking) {
    const codes = (blocking.versionCodes ?? []).join(', ') || 'no bundle';
    throw new UsageError(
      `The ${track} track already has a ${blocking.status} release (${codes}). Finish or discard it in Play Console first.`,
    );
  }
  const code = String(versionCode);
  if (releases.some((release) => (release.versionCodes ?? []).map(String).includes(code))) {
    throw new UsageError(`Version code ${code} is already in the ${track} track`);
  }
  const draft = {
    status: 'draft',
    versionCodes: [code],
    releaseNotes: releaseNotes.map(({ language, text }) => ({ language, text })),
  };
  if (releaseName) draft.name = releaseName;
  return { track, releases: [...releases, draft] };
};

export const createPlayApi = ({ packageName, transport }) => {
  const app = `applications/${encodeURIComponent(packageName)}`;
  const edit = (editId) => `${API_ROOT}/androidpublisher/v3/${app}/edits/${encodeURIComponent(editId)}`;
  return {
    insertEdit: () => transport.json('POST', `${API_ROOT}/androidpublisher/v3/${app}/edits`, {}),
    getTrack: (editId, track) => transport.json('GET', `${edit(editId)}/tracks/${encodeURIComponent(track)}`),
    updateTrack: (editId, track, body) =>
      transport.json('PUT', `${edit(editId)}/tracks/${encodeURIComponent(track)}`, body),
    uploadBundle: (editId, filePath) =>
      transport.upload(
        `${API_ROOT}/upload/androidpublisher/v3/${app}/edits/${encodeURIComponent(editId)}/bundles?uploadType=media`,
        filePath,
      ),
    validateEdit: (editId) => transport.json('POST', `${edit(editId)}:validate`),
    // changesNotSentForReview keeps the committed change out of review until
    // someone sends it from Play Console. Apps whose changes go to review
    // automatically refuse the parameter; a draft release is not reviewed
    // either way, so uploadDraftRelease then commits without it.
    commitEdit: (editId, { changesNotSentForReview = true } = {}) =>
      transport.json(
        'POST',
        changesNotSentForReview ? `${edit(editId)}:commit?changesNotSentForReview=true` : `${edit(editId)}:commit`,
      ),
    deleteEdit: (editId) => transport.json('DELETE', edit(editId)),
  };
};

// Google Play answers HTTP 400 "Changes are sent for review automatically.
// The query parameter changesNotSentForReview must not be set." for apps
// without managed publishing.
export const isAutomaticReviewRefusal = (error) =>
  error instanceof PlayApiError && error.status === 400 && /changesNotSentForReview/.test(error.message);

const summarizeReleases = (track) =>
  (Array.isArray(track?.releases) ? track.releases : []).map((release) => ({
    name: release.name ?? '',
    status: release.status ?? '',
    versionCodes: (release.versionCodes ?? []).map(String),
  }));

const discardEdit = async (api, editId, log) => {
  try {
    await api.deleteEdit(editId);
  } catch (error) {
    log(`Could not discard edit ${editId}; Google Play drops unused edits on its own (${error.message})`);
  }
};

// Read-only access test: opens an edit, reads the track, discards the edit.
export const checkAccess = async ({ api, track, log = () => {} }) => {
  const { id: editId } = await api.insertEdit();
  try {
    return { track, releases: summarizeReleases(await api.getTrack(editId, track)) };
  } finally {
    await discardEdit(api, editId, log);
  }
};

export const uploadDraftRelease = async ({
  api,
  aabPath,
  aabSha256,
  versionCode,
  releaseNotes,
  releaseName = null,
  track,
  log = () => {},
}) => {
  const { id: editId } = await api.insertEdit();
  let committed = false;
  try {
    const current = await api.getTrack(editId, track);
    // Fail before sending 175 MB when the track cannot take the draft.
    buildTrackUpdate(current, { track, versionCode, releaseNotes, releaseName });
    log(`Uploading ${aabPath} …`);
    const bundle = await api.uploadBundle(editId, aabPath);
    if (String(bundle?.versionCode) !== String(versionCode)) {
      throw new UsageError(`Google Play read version code ${bundle?.versionCode}, not the expected ${versionCode}`);
    }
    if (typeof bundle?.sha256 === 'string' && bundle.sha256.toLowerCase() !== aabSha256.toLowerCase()) {
      throw new UsageError(`Google Play received SHA-256 ${bundle.sha256}, not the local ${aabSha256}`);
    }
    const body = buildTrackUpdate(current, { track, versionCode, releaseNotes, releaseName });
    await api.updateTrack(editId, track, body);
    await api.validateEdit(editId);
    try {
      await api.commitEdit(editId);
    } catch (error) {
      if (!isAutomaticReviewRefusal(error)) throw error;
      // The edit holds only a draft release, which Google Play does not
      // review, so committing without the parameter still sends nothing.
      log('Google Play refused changesNotSentForReview for this app; committing the draft without it.');
      await api.commitEdit(editId, { changesNotSentForReview: false });
    }
    committed = true;
    return { editId, versionCode: String(bundle.versionCode), sha256: bundle.sha256 ?? aabSha256, track };
  } finally {
    if (!committed) await discardEdit(api, editId, log);
  }
};

export const sha256File = (path) =>
  new Promise((resolvePromise, reject) => {
    const hash = createHash('sha256');
    createReadStream(path)
      .on('error', reject)
      .on('data', (chunk) => hash.update(chunk))
      .on('end', () => resolvePromise(hash.digest('hex')));
  });

const createTokenSource = (key, fetchImpl = fetch) => {
  let cached = null;
  return async () => {
    const now = Math.floor(Date.now() / 1000);
    if (cached && cached.expiresAt - 300 > now) return cached.token;
    const response = await fetchImpl(key.tokenUri, {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({
        grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
        assertion: createJwtAssertion(key, now),
      }),
    });
    const text = await response.text();
    if (!response.ok) throw new PlayApiError('POST', key.tokenUri, response.status, text);
    const { access_token: token, expires_in: expiresIn } = JSON.parse(text);
    cached = { token, expiresAt: now + Number(expiresIn || 3600) };
    return token;
  };
};

// The bundle goes through node:https with no timeout: Google Play answers a
// large upload only after it has processed the bundle, which can take longer
// than fetch's default five-minute wait for response headers.
const uploadFile = (url, filePath, size, token) =>
  new Promise((resolvePromise, reject) => {
    const req = httpsRequest(
      url,
      {
        method: 'POST',
        headers: {
          authorization: `Bearer ${token}`,
          'content-type': 'application/octet-stream',
          'content-length': size,
        },
      },
      (res) => {
        const chunks = [];
        res.on('data', (chunk) => chunks.push(chunk));
        res.on('error', reject);
        res.on('end', () => {
          const text = Buffer.concat(chunks).toString('utf8');
          if (res.statusCode < 200 || res.statusCode >= 300) {
            reject(new PlayApiError('POST', url, res.statusCode, text));
            return;
          }
          try {
            resolvePromise(text ? JSON.parse(text) : {});
          } catch (error) {
            reject(error);
          }
        });
      },
    );
    req.on('error', reject);
    createReadStream(filePath).on('error', reject).pipe(req);
  });

export const createHttpsTransport = ({ getAccessToken, fetchImpl = fetch }) => ({
  async json(method, url, body) {
    const token = await getAccessToken();
    const headers = { authorization: `Bearer ${token}` };
    if (body !== undefined) headers['content-type'] = 'application/json';
    const response = await fetchImpl(url, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    const text = await response.text();
    if (!response.ok) throw new PlayApiError(method, url, response.status, text);
    return text ? JSON.parse(text) : {};
  },
  async upload(url, filePath) {
    const { size } = await stat(filePath);
    return uploadFile(url, filePath, size, await getAccessToken());
  },
});

const consoleHint = (packageName) =>
  `Next, in Play Console (${packageName}): open the draft release on the track, press Next, set the rollout, ` +
  'Save, then send the change for review from Publishing overview. Sending needs the owner\'s yes.';

const main = async () => {
  const options = parseArgs(process.argv.slice(2));
  const keyPath = resolve(options.keyPath);
  const key = parseServiceAccountKey(await readFile(keyPath, 'utf8'));
  const api = createPlayApi({
    packageName: options.packageName,
    transport: createHttpsTransport({ getAccessToken: createTokenSource(key) }),
  });
  const log = (line) => process.stdout.write(`${line}\n`);
  log(`Service account: ${key.clientEmail}`);
  log(`Package: ${options.packageName}, track: ${options.track}`);

  if (options.mode === 'check') {
    const result = await checkAccess({ api, track: options.track, log });
    log('Access OK (read only; the edit was discarded, nothing changed).');
    for (const release of result.releases) {
      log(`  ${release.status || '?'}: ${release.name || '(no name)'} [${release.versionCodes.join(', ')}]`);
    }
    return;
  }

  const aabPath = resolve(options.aab);
  const { size } = await stat(aabPath);
  const releaseNotes = parseReleaseNotes(await readFile(resolve(options.notes), 'utf8'));
  const aabSha256 = await sha256File(aabPath);
  log(`Bundle: ${aabPath} (${size} bytes)`);
  log(`SHA-256: ${aabSha256}`);
  log(`Version code: ${options.versionCode}; notes: ${releaseNotes.map((note) => note.language).join(', ')}`);
  const result = await uploadDraftRelease({
    api,
    aabPath,
    aabSha256,
    versionCode: options.versionCode,
    releaseNotes,
    releaseName: options.releaseName,
    track: options.track,
    log,
  });
  log(`Saved as a draft release on ${result.track}: version code ${result.versionCode}, SHA-256 ${result.sha256}.`);
  log('Nothing was sent for review.');
  log(consoleHint(options.packageName));
};

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  main().catch((error) => {
    process.stderr.write(`${error instanceof UsageError || error instanceof PlayApiError ? error.message : error.stack}\n`);
    process.exitCode = 1;
  });
}
