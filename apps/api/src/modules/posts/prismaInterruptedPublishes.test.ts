import { describe, expect, it, vi } from 'vitest';

import { createPrismaPostRepository } from './prismaPostRepository.js';
import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';

// The periodic recovery of publishes a restart interrupted reads only
// in-process posts (no publishProvider) still PUBLISHING since before the
// cutoff, oldest claim first, a page at a time.

type RawQuery = { sql: string; values: unknown[] };

describe('listing interrupted in-process publishes', () => {
  const createRepository = () => {
    const $queryRaw = vi.fn().mockResolvedValue([{
      id: 'post-1', userId: 'seller-1', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      claimedAt: new Date('2026-12-08T02:00:00.000Z')
    }]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: {}, $queryRaw }) });
    return { repository, $queryRaw };
  };
  const queryOf = ($queryRaw: ReturnType<typeof vi.fn>, index = 0) => $queryRaw.mock.calls[index][0] as RawQuery;

  it('reads only PUBLISHING posts without a publishProvider claimed before the cutoff', async () => {
    const { repository, $queryRaw } = createRepository();

    expect(await repository.listInterruptedPublishes!({ claimedBefore: '2026-12-08T02:45:00.000Z', limit: 50 })).toEqual([{
      id: 'post-1', userId: 'seller-1', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], claimedAt: '2026-12-08T02:00:00.000Z'
    }]);

    const { sql, values } = queryOf($queryRaw);
    expect(sql).toContain(`p."status" = 'PUBLISHING'`);
    expect(sql).toContain('p."publishProvider" IS NULL');
    expect(sql).toContain('p."updatedAt" < timezone(\'UTC\',');
    expect(sql).toContain('ORDER BY p."updatedAt", p."id"');
    expect(sql).not.toContain('p."id") >');
    expect(values).toEqual(['2026-12-08T02:45:00.000Z', 50]);
  });

  it('continues after the cursor of the previous page', async () => {
    const { repository, $queryRaw } = createRepository();

    await repository.listInterruptedPublishes!({
      claimedBefore: '2026-12-08T02:45:00.000Z', limit: 50,
      after: { claimedAt: '2026-12-08T01:00:00.000Z', id: 'post-0' }
    });

    const { sql, values } = queryOf($queryRaw);
    expect(sql).toContain('(p."updatedAt", p."id") > (timezone(\'UTC\',');
    expect(values).toEqual(['2026-12-08T02:45:00.000Z', '2026-12-08T01:00:00.000Z', 'post-0', 50]);
  });
});
