import { getAppCheck } from 'firebase-admin/app-check';

import { getFirebaseAdminApp } from '../auth/firebaseAdminAuth.js';

export type AppCheckVerification =
  | { status: 'valid'; appId: string }
  // 'token': not a genuine, unexpired App Check token of this Firebase
  // project. 'app-id': a genuine token from an app outside the allowed list.
  | { status: 'invalid'; reason: 'token' | 'app-id'; appId?: string }
  // Verification could not run, so nothing is known about the token.
  | { status: 'unavailable'; reason: AppCheckUnavailableReason };

export type AppCheckUnavailableReason = 'key-fetch' | 'credential' | 'timeout' | 'error';

export type AppCheckVerifier = {
  // Never rejects: every failure is reported as invalid or unavailable.
  verify: (token: string) => Promise<AppCheckVerification>;
};

// Checks the token's signature, project and expiry and resolves with the app
// id it was issued to; rejects otherwise (Firebase Admin verifyToken).
export type AppCheckTokenCheck = (token: string) => Promise<{ appId: string }>;

const defaultTimeoutMs = 3_000;

const readField = (value: unknown, field: 'code' | 'message' | 'cause') =>
  typeof value === 'object' && value !== null && field in value
    ? (value as Record<string, unknown>)[field]
    : undefined;

const readString = (value: unknown) => (typeof value === 'string' ? value : undefined);

// Only Firebase App Check errors about the token itself count as invalid.
// The Admin SDK reports a failed signing-key download as invalid-argument with
// a key-fetch cause, and a server without a project credential as
// invalid-credential; those and any other failure (network, timeouts, bugs)
// mean the token could not be checked.
export const classifyAppCheckError = (
  error: unknown
): Exclude<AppCheckVerification, { status: 'valid' }> => {
  const code = readString(readField(error, 'code'));

  if (!code?.startsWith('app-check/')) {
    return { status: 'unavailable', reason: 'error' };
  }

  if (code === 'app-check/invalid-credential') {
    return { status: 'unavailable', reason: 'credential' };
  }

  const cause = readField(error, 'cause');
  if (
    readString(readField(cause, 'code')) === 'key-fetch-error' ||
    readString(readField(cause, 'message'))?.startsWith('Error fetching Json Web Keys')
  ) {
    return { status: 'unavailable', reason: 'key-fetch' };
  }

  return { status: 'invalid', reason: 'token' };
};

export const createAppCheckVerifier = ({
  checkToken,
  allowedAppIds,
  timeoutMs = defaultTimeoutMs
}: {
  checkToken: AppCheckTokenCheck;
  allowedAppIds: readonly string[];
  // A stalled key download must not hold signed-in requests for long.
  timeoutMs?: number;
}): AppCheckVerifier => {
  const allowed = new Set(allowedAppIds);

  return {
    verify: async (token) => {
      let timer: ReturnType<typeof setTimeout> | undefined;

      try {
        const result = await Promise.race([
          checkToken(token),
          new Promise<'timeout'>((resolve) => {
            timer = setTimeout(() => resolve('timeout'), timeoutMs);
          })
        ]);

        if (result === 'timeout') {
          return { status: 'unavailable', reason: 'timeout' };
        }

        return allowed.has(result.appId)
          ? { status: 'valid', appId: result.appId }
          : { status: 'invalid', reason: 'app-id', appId: result.appId };
      } catch (error) {
        return classifyAppCheckError(error);
      } finally {
        if (timer) clearTimeout(timer);
      }
    }
  };
};

// Verifies with the Firebase Admin app that sign-in checks already use.
export const createFirebaseAppCheckVerifier = ({
  serviceAccountJson,
  allowedAppIds,
  timeoutMs
}: {
  serviceAccountJson: string;
  allowedAppIds: readonly string[];
  timeoutMs?: number;
}): AppCheckVerifier => {
  const appCheck = getAppCheck(getFirebaseAdminApp({ serviceAccountJson }));

  return createAppCheckVerifier({
    checkToken: async (token) => ({ appId: (await appCheck.verifyToken(token)).appId }),
    allowedAppIds,
    ...(timeoutMs !== undefined ? { timeoutMs } : {})
  });
};
