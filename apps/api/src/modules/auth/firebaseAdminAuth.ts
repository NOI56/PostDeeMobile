import { type App, cert, getApps, initializeApp } from 'firebase-admin/app';
import { getAuth, type Auth } from 'firebase-admin/auth';

const firebaseAdminAppName = 'postdee-backend';

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

export const parseFirebaseServiceAccountJson = (serviceAccountJson: string) => {
  let serviceAccount: unknown;

  try {
    serviceAccount = JSON.parse(serviceAccountJson);
  } catch {
    throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON must be valid JSON');
  }

  if (!isRecord(serviceAccount)) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON must be a JSON object');
  }

  return serviceAccount;
};

export type FirebaseAdminAuth = Pick<Auth, 'deleteUser' | 'verifyIdToken'>;

// The one named Admin app of this process. Sign-in checks and App Check
// verification share it, so the key is loaded once.
export const getFirebaseAdminApp = ({
  serviceAccountJson
}: {
  serviceAccountJson: string;
}): App => {
  const serviceAccount = parseFirebaseServiceAccountJson(serviceAccountJson);

  return (
    getApps().find((app) => app.name === firebaseAdminAppName) ??
    initializeApp(
      {
        credential: cert(serviceAccount)
      },
      firebaseAdminAppName
    )
  );
};

export const createFirebaseAdminAuth = ({
  serviceAccountJson
}: {
  serviceAccountJson: string;
}): FirebaseAdminAuth => getAuth(getFirebaseAdminApp({ serviceAccountJson }));
