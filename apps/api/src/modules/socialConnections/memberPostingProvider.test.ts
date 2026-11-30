import { describe, expect, it } from 'vitest';

import {
  createMemberPostPublishingReader,
  createMemberPostingReader,
  freePlanPlatforms,
  isPlanLockedPlatform,
  readMemberPostingProvider,
  readPlanLockedPlatforms
} from './memberPostingProvider.js';
import {
  SocialAccountReconnectRequiredError,
  createInMemorySocialConnectionStore
} from './socialConnectionStore.js';

describe('member posting provider (SOCIAL_FREE_PLAN_PUBLISHER=postpeer)', () => {
  it('posts paid plans through PostProxy and BASIC through PostPeer unless a PostProxy row remains', () => {
    for (const plan of ['STARTER', 'PRO', 'BUSINESS'] as const) {
      expect(readMemberPostingProvider(plan, [])).toBe('POSTPROXY');
      expect(readMemberPostingProvider(plan, [{ provider: 'POSTPEER' }])).toBe('POSTPROXY');
    }
    expect(readMemberPostingProvider('BASIC', [])).toBe('POSTPEER');
    // Rows saved before PostProxy have no provider and are PostPeer rows.
    expect(readMemberPostingProvider('BASIC', [{}, { provider: 'POSTPEER' }])).toBe('POSTPEER');
    // The grace after a paid plan ended: PostProxy until cleanup removes it.
    expect(readMemberPostingProvider('BASIC', [{ provider: 'POSTPEER' }, { provider: 'POSTPROXY' }])).toBe('POSTPROXY');
  });

  it('locks Instagram and Facebook for BASIC only', () => {
    expect(freePlanPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(readPlanLockedPlatforms('BASIC', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']))
      .toEqual(['INSTAGRAM_REELS', 'FACEBOOK_REELS']);
    for (const plan of ['STARTER', 'PRO', 'BUSINESS'] as const) {
      expect(readPlanLockedPlatforms(plan, ['INSTAGRAM_REELS', 'FACEBOOK_REELS'])).toEqual([]);
    }
    expect(isPlanLockedPlatform('BASIC', 'TIKTOK')).toBe(false);
    expect(isPlanLockedPlatform('BASIC', 'INSTAGRAM_REELS')).toBe(true);
  });

  it('reads the plan with the entitlement reader and the saved rows once', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({ userId: 'grace', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_1' });
    const reader = createMemberPostingReader({
      readPlan: async (authUser) => (authUser.id === 'paid' ? 'PRO' : 'BASIC'),
      store
    });
    expect(await reader.read({ id: 'paid', provider: 'mock' })).toEqual({ plan: 'PRO', provider: 'POSTPROXY' });
    expect(await reader.read({ id: 'free', provider: 'mock' })).toEqual({ plan: 'BASIC', provider: 'POSTPEER' });
    expect(await reader.read({ id: 'grace', provider: 'mock' })).toEqual({ plan: 'BASIC', provider: 'POSTPROXY' });
    // Given connections are used instead of a store read.
    expect(await reader.read({ id: 'grace', provider: 'mock' }, { connections: [] }))
      .toEqual({ plan: 'BASIC', provider: 'POSTPEER' });
  });

  it("gives each post the member provider's account lookup and publishProvider", async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({ userId: 'free', platform: 'TIKTOK', postPeerAccountId: 'postpeer-tiktok', externalAccountId: 'tt-1' });
    await store.upsert({
      userId: 'paid', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_tiktok', externalAccountId: 'tt-2'
    });
    await store.upsert({ userId: 'paid', platform: 'YOUTUBE_SHORTS', postPeerAccountId: 'postpeer-youtube', externalAccountId: 'yt-2' });
    const read = createMemberPostPublishingReader(store);

    const free = await read({ userId: 'free', plan: 'BASIC' });
    expect(free).toMatchObject({ provider: 'POSTPEER' });
    expect(free.publishProvider).toBeUndefined();
    expect(await free.resolvePlatformTarget({ userId: 'free', platform: 'TIKTOK' }))
      .toMatchObject({ accountId: 'postpeer-tiktok', externalAccountId: 'tt-1' });

    const paid = await read({ userId: 'paid', plan: 'PRO' });
    expect(paid).toMatchObject({ provider: 'POSTPROXY', publishProvider: 'POSTPROXY' });
    expect(await paid.resolvePlatformTarget({ userId: 'paid', platform: 'TIKTOK' }))
      .toMatchObject({ accountId: 'prof_tiktok', externalAccountId: 'tt-2' });
    // The odd row of a mixed set needs a reconnect.
    await expect(paid.resolvePlatformTarget({ userId: 'paid', platform: 'YOUTUBE_SHORTS' }))
      .rejects.toBeInstanceOf(SocialAccountReconnectRequiredError);
  });
});
