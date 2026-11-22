import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { postProxyGroupCleanupReasons } from '../socialConnections/socialConnectionStore.js';
import {
  createSocialAccountSetCleanupNotifier,
  socialAccountSetCleanupMessage
} from './postProxyGroupCleanupNotifier.js';

const languages: AppLanguage[] = ['th', 'en', 'vi', 'tl'];
// Customer text names categories, never the services behind them.
const providerNames = /postproxy|postpeer|repliz|gemini|openai|elevenlabs|revenuecat|firebase|render|cloudflare/i;

describe('account-set cleanup push copy', () => {
  it.each(languages)('has a warning and a removal notice for every reason in %s, without provider names', (language) => {
    const seen = new Set<string>();
    for (const reason of postProxyGroupCleanupReasons) {
      for (const stage of ['warning', 'removed'] as const) {
        const message = socialAccountSetCleanupMessage(language, { stage, reason, setNumber: 2 });
        expect(message.title.trim()).not.toBe('');
        expect(message.body.trim()).not.toBe('');
        expect(`${message.title} ${message.body}`).not.toMatch(providerNames);
        seen.add(message.body);
      }
    }
    // Each warning says why; a removed set reads the same whatever the reason,
    // and the inactive-account removal covers every set.
    expect(seen.size).toBe(postProxyGroupCleanupReasons.length + 2);
  });

  it('names the set by its own name, else by its number in the member language', () => {
    expect(socialAccountSetCleanupMessage('th', { stage: 'warning', reason: 'SET_LOCKED', setNumber: 2 }).title)
      .toBe('ช่องทางใน บัญชี 2 จะถูกยกเลิกการเชื่อมต่อ');
    expect(socialAccountSetCleanupMessage('en', { stage: 'warning', reason: 'SET_LOCKED', setNumber: 2 }).body)
      .toBe('Account 2 is beyond what your current plan includes. Its connected channels will be disconnected in a few days. Renew your plan to keep them.');
    expect(socialAccountSetCleanupMessage('vi', { stage: 'removed', reason: 'CONNECTIONS_UNHEALTHY', setNumber: 3 }).title)
      .toBe('Các kênh trong Tài khoản 3 đã bị ngắt kết nối');
    expect(socialAccountSetCleanupMessage('tl', { stage: 'warning', reason: 'CONNECTIONS_UNHEALTHY', setNumber: 1 }).title)
      .toBe('Nawalan ng koneksyon ang mga channel sa Account 1');
    expect(socialAccountSetCleanupMessage('en', {
      stage: 'removed', reason: 'SET_LOCKED', setNumber: 2, setName: '  Shop A & B  '
    }).title).toBe('Channels in "Shop A & B" were disconnected');
    const long = socialAccountSetCleanupMessage('en', { stage: 'removed', reason: 'SET_LOCKED', setNumber: 2, setName: 'x'.repeat(80) });
    expect(long.title).toBe(`Channels in "${'x'.repeat(39)}…" were disconnected`);
  });

  it('tells inactive members to open the app and that they can connect again', () => {
    expect(socialAccountSetCleanupMessage('th', { stage: 'warning', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: 1 }).body)
      .toContain('เปิดแอปเพื่อเก็บไว้');
    expect(socialAccountSetCleanupMessage('en', { stage: 'removed', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: 1 }).body)
      .toContain('You can connect again any time');
  });

  it('sends one push per device language with the owner, set and stage in the data', async () => {
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'thai', language: 'th' });
    await store.register({ userId: 'owner', token: 'english', language: 'en' });
    await store.register({ userId: 'other', token: 'private', language: 'en' });
    const send = vi.fn(async () => undefined);
    await createSocialAccountSetCleanupNotifier({ deviceTokenStore: store, pushSender: { send } })({
      userId: 'owner', stage: 'warning', reason: 'SET_LOCKED', setNumber: 2
    });
    expect(send).toHaveBeenCalledTimes(2);
    const data = { userId: 'owner', type: 'social_account_set_cleanup', setNumber: '2', stage: 'warning', reason: 'set_locked' };
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['thai'], data }));
    expect(send).toHaveBeenCalledWith(expect.objectContaining({
      tokens: ['english'], title: 'Channels in Account 2 will be disconnected', data
    }));
  });
});
