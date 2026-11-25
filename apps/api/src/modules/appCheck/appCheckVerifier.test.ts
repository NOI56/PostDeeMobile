import { generateKeyPairSync } from 'node:crypto';

import { describe, expect, it, vi } from 'vitest';

import {
  classifyAppCheckError,
  createAppCheckVerifier,
  createFirebaseAppCheckVerifier
} from './appCheckVerifier.js';

const androidAppId = '1:123456789012:android:0123456789abcdef';
const iosAppId = '1:123456789012:ios:fedcba9876543210';

// Shapes the Firebase Admin SDK (v14) rejects with; see
// firebase-admin/lib/app-check/token-verifier.js and utils/jwt.js.
const appCheckError = (code: string, cause?: unknown) =>
  Object.assign(new Error('App Check verification failed'), { code: `app-check/${code}`, ...(cause ? { cause } : {}) });

describe('createAppCheckVerifier', () => {
  it('accepts a genuine token from an allowed app', async () => {
    const checkToken = vi.fn(async () => ({ appId: androidAppId }));
    const verifier = createAppCheckVerifier({ checkToken, allowedAppIds: [androidAppId, iosAppId] });

    await expect(verifier.verify('token-a')).resolves.toEqual({ status: 'valid', appId: androidAppId });
    expect(checkToken).toHaveBeenCalledWith('token-a');
  });

  it('treats a genuine token from an app outside the allowed list as invalid', async () => {
    const otherAppId = '1:123456789012:android:aaaaaaaaaaaaaaaa';
    const verifier = createAppCheckVerifier({
      checkToken: async () => ({ appId: otherAppId }),
      allowedAppIds: [androidAppId]
    });

    await expect(verifier.verify('token-b')).resolves.toEqual({
      status: 'invalid', reason: 'app-id', appId: otherAppId
    });
  });

  it('reports a rejected token as invalid', async () => {
    const verifier = createAppCheckVerifier({
      checkToken: async () => { throw appCheckError('app-check-token-expired'); },
      allowedAppIds: [androidAppId]
    });

    await expect(verifier.verify('expired')).resolves.toEqual({ status: 'invalid', reason: 'token' });
  });

  it('reports a failed key download as unavailable', async () => {
    const verifier = createAppCheckVerifier({
      checkToken: async () => {
        throw appCheckError('invalid-argument', Object.assign(new Error('getaddrinfo ENOTFOUND'), { code: 'key-fetch-error' }));
      },
      allowedAppIds: [androidAppId]
    });

    await expect(verifier.verify('token-c')).resolves.toEqual({ status: 'unavailable', reason: 'key-fetch' });
  });

  it('gives up after the timeout so a stalled check cannot hold the request', async () => {
    const verifier = createAppCheckVerifier({
      checkToken: () => new Promise(() => undefined),
      allowedAppIds: [androidAppId],
      timeoutMs: 5
    });

    await expect(verifier.verify('token-d')).resolves.toEqual({ status: 'unavailable', reason: 'timeout' });
  });

  it('never rejects, also when the check throws synchronously', async () => {
    const verifier = createAppCheckVerifier({
      checkToken: () => { throw new TypeError('fetch failed'); },
      allowedAppIds: [androidAppId]
    });

    await expect(verifier.verify('token-e')).resolves.toEqual({ status: 'unavailable', reason: 'error' });
  });
});

describe('classifyAppCheckError', () => {
  it.each([
    ['a malformed or forged token', appCheckError('invalid-argument')],
    ['an expired token', appCheckError('app-check-token-expired')],
    ['a bad signature', appCheckError('invalid-argument', Object.assign(new Error('invalid'), { code: 'invalid-token' }))],
    ['an unknown signing key', appCheckError('invalid-argument', Object.assign(new Error('kid'), { code: 'no-matching-kid-error' }))],
    ['an unexpected App Check code', appCheckError('permission-denied')]
  ])('counts %s as invalid', (_name, error) => {
    expect(classifyAppCheckError(error)).toEqual({ status: 'invalid', reason: 'token' });
  });

  it.each([
    ['a key download failure', appCheckError('invalid-argument', Object.assign(new Error('timeout'), { code: 'key-fetch-error' })),
      'key-fetch'],
    ['a key download failure on a token without key id',
      appCheckError('invalid-argument', new Error('Error fetching Json Web Keys: socket hang up')), 'key-fetch'],
    ['a server without a project credential', appCheckError('invalid-credential'), 'credential'],
    ['a network error outside the SDK', new TypeError('fetch failed'), 'error'],
    ['a value that is not an error', 'boom', 'error']
  ])('counts %s as unavailable', (_name, error, reason) => {
    expect(classifyAppCheckError(error)).toEqual({ status: 'unavailable', reason });
  });
});

// The real Admin SDK, with a throwaway key. These tokens fail before any key
// download (decode and audience checks), so nothing reaches Google.
describe('createFirebaseAppCheckVerifier', () => {
  const { privateKey } = generateKeyPairSync('rsa', {
    modulusLength: 2048,
    privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
    publicKeyEncoding: { type: 'spki', format: 'pem' }
  });
  const serviceAccountJson = JSON.stringify({
    type: 'service_account',
    project_id: 'postdee-app-check-test',
    client_email: 'fixture@postdee-app-check-test.iam.gserviceaccount.com',
    private_key: privateKey
  });
  const base64Url = (value: unknown) => Buffer.from(JSON.stringify(value)).toString('base64url');

  it('reports a malformed token as invalid', async () => {
    const verifier = createFirebaseAppCheckVerifier({ serviceAccountJson, allowedAppIds: [androidAppId] });

    await expect(verifier.verify('not-a-token')).resolves.toEqual({ status: 'invalid', reason: 'token' });
  });

  it('reports a token issued for another Firebase project as invalid', async () => {
    const verifier = createFirebaseAppCheckVerifier({ serviceAccountJson, allowedAppIds: [androidAppId] });
    const token = [
      base64Url({ alg: 'RS256', typ: 'JWT', kid: 'fixture' }),
      base64Url({
        iss: 'https://firebaseappcheck.googleapis.com/123456789012',
        aud: ['projects/123456789012', 'projects/another-project'],
        sub: androidAppId,
        exp: Math.floor(Date.now() / 1000) + 3600
      }),
      'c2lnbmF0dXJl'
    ].join('.');

    await expect(verifier.verify(token)).resolves.toEqual({ status: 'invalid', reason: 'token' });
  });
});
