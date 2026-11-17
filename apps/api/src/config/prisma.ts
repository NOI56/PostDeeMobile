import { PrismaClient } from '@prisma/client';

export type PrismaClientOptions = {
  databaseUrl?: string;
  /** DATABASE_CONNECTION_LIMIT: Prisma's pool size for this process. */
  connectionLimit?: number;
};

/**
 * Adds `connection_limit` to a database URL unless the URL already names one.
 * The URL is extended as text rather than re-serialized, so the credentials
 * and the other query parameters (such as `schema`) stay byte-for-byte.
 */
export const withConnectionLimit = (databaseUrl: string, connectionLimit: number) => {
  const queryStart = databaseUrl.indexOf('?');
  const query = queryStart === -1 ? '' : databaseUrl.slice(queryStart + 1);

  if (new URLSearchParams(query).has('connection_limit')) {
    return databaseUrl;
  }

  const separator = queryStart === -1 ? '?' : query === '' || query.endsWith('&') ? '' : '&';
  return `${databaseUrl}${separator}connection_limit=${connectionLimit}`;
};

export const createPrismaClient = ({ databaseUrl, connectionLimit }: PrismaClientOptions = {}) =>
  databaseUrl && connectionLimit !== undefined
    ? new PrismaClient({
        datasources: { db: { url: withConnectionLimit(databaseUrl, connectionLimit) } }
      })
    : new PrismaClient();
