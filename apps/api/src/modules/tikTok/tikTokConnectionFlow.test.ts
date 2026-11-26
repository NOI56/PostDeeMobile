import { describe, expect, it, vi } from 'vitest';

import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { UserStore } from '../users/userStore.js';
import { createFakeTikTokClient } from './fakeTikTokClient.js';
import { TikTokApiError } from './tikTokClient.js';
import { createTikTokConnectionFlow, readTikTokCallbackQuery, tikTokCodeContext } from './tikTokConnectionFlow.js';
import { createInMemoryTikTokCredentialStore } from './tikTokCredentialStore.js';
import { createTikTokTokenBox } from './tikTokTokenBox.js';
import { createTikTokTokenService } from './tikTokTokenService.js';

const state = 'S'.repeat(43);

describe('readTikTokCallbackQuery', () => {
  it('reads a code, a decline and nothing else', () => {
    expect(readTikTokCallbackQuery(`/cb?code=abc*1&scopes=user.info.basic&state=${state}`))
      .toEqual({ state, outcome: { kind: 'code', code: 'abc*1' } });
    expect(readTikTokCallbackQuery(`/cb?error=access_denied&error_description=no&state=${state}`))
      .toEqual({ state, outcome: { kind: 'failed', errorCode: 'user_abandoned' } });
    expect(readTikTokCallbackQuery(`/cb?error=server_error&state=${state}`))
      .toEqual({ state, outcome: { kind: 'failed', errorCode: 'unknown' } });
    expect(readTikTokCallbackQuery('/cb?code=abc&state=short')).toEqual({ outcome: { kind: 'code', code: 'abc' } });
    expect(readTikTokCallbackQuery(`/cb?code=${'x'.repeat(2049)}&state=${state}`)).toEqual({ state });
    expect(readTikTokCallbackQuery(`/cb?code=a%0Ab&state=${state}`)).toEqual({ state });
    expect(readTikTokCallbackQuery('/cb')).toEqual({});
  });
});

describe('direct TikTok connection flow', () => {
  const setup = () => {
    const now = () => new Date('2026-11-26T00:00:00.000Z');
    const tiktok = createFakeTikTokClient({ now });
    const tokenBox = createTikTokTokenBox({ key: Buffer.alloc(32, 9).toString('base64') });
    const store = createInMemorySocialConnectionStore({ now: () => now().toISOString() });
    const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
    const tokens = createTikTokTokenService({ client: tiktok, tokenBox, credentials, now });
    const userStore = { ensure: vi.fn(async () => undefined) } as unknown as UserStore;
    const onAccountLeft = vi.fn(async () => undefined);
    const flow = createTikTokConnectionFlow({ client: tiktok, tokenBox, tokens, credentials, store, userStore, now, onAccountLeft });
    const begin = async () => {
      const issued = await flow.connect({ authUser: { id: 'seller', provider: 'mock' } as never, setNumber: 1 });
      const issuedState = new URL(issued.connectUrl).searchParams.get('state')!;
      const nonceHash = (await import('node:crypto')).createHash('sha256').update(issued.nonce).digest('hex');
      return { issued, state: issuedState, nonceHash };
    };
    return { tiktok, tokenBox, store, credentials, flow, userStore, onAccountLeft, begin };
  };

  it('persists the member before the attempt and seals the code bound to the return token', async () => {
    const { tiktok, tokenBox, store, flow, userStore, begin } = setup();
    const { state: issuedState, nonceHash } = await begin();
    expect(userStore.ensure).toHaveBeenCalledTimes(1);
    const { code } = tiktok.authorize({ openId: 'open-1' });
    const recorded = await flow.recordCallback(`/cb?code=${code}&state=${issuedState}`);
    expect(recorded.attempt?.providerResult?.status).toBe('authorized');
    const attempt = (await store.getConnectAttempt({ userId: 'seller', nonceHash }))!;
    const sealed = attempt.providerResult?.status === 'authorized' ? attempt.providerResult.codeSealed : '';
    expect(sealed).not.toContain(code);
    expect(tokenBox.open(sealed, tikTokCodeContext(attempt.returnTokenHash!))).toBe(code);
    // A second callback never replaces the sealed code.
    await flow.recordCallback(`/cb?error=access_denied&state=${issuedState}`);
    expect((await store.getConnectAttempt({ userId: 'seller', nonceHash }))!.providerResult).toEqual(attempt.providerResult);
  });

  it('never annotates an attempt of another provider', async () => {
    const { store, flow } = setup();
    const { createHash } = await import('node:crypto');
    await store.beginConnectAttempt({
      userId: 'seller', platform: 'YOUTUBE_SHORTS', profileId: 'grp_1', nonceHash: 'n', provider: 'POSTPROXY',
      expiresAt: '2026-11-26T00:10:00.000Z', baselineIntegrationIds: [], returnTokenHash: createHash('sha256').update(state).digest('hex')
    });
    await expect(flow.recordCallback(`/cb?code=abc&state=${state}`)).resolves.toEqual({ state: true });
    expect((await store.getConnectAttempt({ userId: 'seller', nonceHash: 'n' }))!.providerResult).toBeUndefined();
  });

  it('exchanges the code once for concurrent refreshes in this process', async () => {
    const { tiktok, flow, begin } = setup();
    const { state: issuedState, nonceHash } = await begin();
    await flow.recordCallback(`/cb?code=${tiktok.authorize({ openId: 'open-1' }).code}&state=${issuedState}`);
    const outcomes = await Promise.all([
      flow.refresh({ userId: 'seller', nonceHash }), flow.refresh({ userId: 'seller', nonceHash })
    ]);
    expect(outcomes[0]).toBe(outcomes[1]);
    expect(outcomes[0]).toMatchObject({ kind: 'ok', connectAttemptConsumed: true });
    expect(tiktok.calls.filter((call) => call === 'exchangeCode')).toHaveLength(1);
  });

  it('answers an expired attempt when TikTok refuses the code, and keeps the attempt when TikTok is down', async () => {
    const { tiktok, store, flow, begin } = setup();
    const { state: issuedState, nonceHash } = await begin();
    await flow.recordCallback(`/cb?code=${tiktok.authorize({ openId: 'open-1' }).code}&state=${issuedState}`);
    tiktok.failNext(new TikTokApiError({ operation: 'exchangeCode', status: 503, kind: 'unavailable' }));
    await expect(flow.refresh({ userId: 'seller', nonceHash })).rejects.toMatchObject({ kind: 'unavailable' });
    expect(await store.getConnectAttempt({ userId: 'seller', nonceHash })).toBeDefined();
    tiktok.failNext(new TikTokApiError({ operation: 'exchangeCode', status: 400, kind: 'auth', code: 'invalid_grant' }));
    await expect(flow.refresh({ userId: 'seller', nonceHash })).resolves.toMatchObject({ kind: 'expired' });
    expect(await store.getConnectAttempt({ userId: 'seller', nonceHash })).toBeUndefined();
  });

  it('cancels waiting posts of the account a different TikTok account replaced', async () => {
    const { tiktok, flow, begin, onAccountLeft } = setup();
    for (const openId of ['open-1', 'open-1', 'open-2']) {
      const { state: issuedState, nonceHash } = await begin();
      await flow.recordCallback(`/cb?code=${tiktok.authorize({ openId }).code}&state=${issuedState}`);
      await expect(flow.refresh({ userId: 'seller', nonceHash })).resolves.toMatchObject({ kind: 'ok', connectAttemptConsumed: true });
    }
    // Reconnecting the same account replaced nothing; the second account did.
    expect(onAccountLeft).toHaveBeenCalledTimes(1);
    expect(onAccountLeft).toHaveBeenCalledWith(expect.objectContaining({ postPeerAccountId: 'tiktok:open-1' }));
  });
});
