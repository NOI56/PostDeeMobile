import { describe, expect, it } from 'vitest';

import { createPrismaClient, withConnectionLimit } from './prisma.js';

describe('withConnectionLimit', () => {
  it('adds the limit to a URL without a query', () => {
    expect(withConnectionLimit('postgresql://user:pass@db.internal/postdee', 20))
      .toBe('postgresql://user:pass@db.internal/postdee?connection_limit=20');
  });

  it('keeps existing parameters and adds the limit after them', () => {
    expect(withConnectionLimit('postgresql://user:pass@db:5432/postdee?schema=public', 20))
      .toBe('postgresql://user:pass@db:5432/postdee?schema=public&connection_limit=20');
    expect(withConnectionLimit('postgresql://user:pass@db/postdee?', 5))
      .toBe('postgresql://user:pass@db/postdee?connection_limit=5');
    expect(withConnectionLimit('postgresql://user:pass@db/postdee?schema=public&', 5))
      .toBe('postgresql://user:pass@db/postdee?schema=public&connection_limit=5');
  });

  it('leaves a URL that already names a limit unchanged', () => {
    const url = 'postgresql://user:pass@db/postdee?connection_limit=9&schema=public';
    expect(withConnectionLimit(url, 20)).toBe(url);
  });

  it('does not re-encode the credentials', () => {
    expect(withConnectionLimit('postgres://u%40x:p%2Fq%3Fr@db/postdee', 3))
      .toBe('postgres://u%40x:p%2Fq%3Fr@db/postdee?connection_limit=3');
  });
});

describe('createPrismaClient', () => {
  it('creates a client with or without a limit and does not connect', async () => {
    const plain = createPrismaClient();
    const limited = createPrismaClient({
      databaseUrl: 'postgresql://user:pass@127.0.0.1:1/postdee?schema=public',
      connectionLimit: 20
    });

    expect(plain).toBeDefined();
    expect(limited).toBeDefined();
    await Promise.all([plain.$disconnect(), limited.$disconnect()]);
  });
});
