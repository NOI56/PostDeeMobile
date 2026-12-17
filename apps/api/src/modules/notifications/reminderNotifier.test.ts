import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES } from '../shared/appLanguage.js';
import type { PushMessage } from './pushSender.js';
import { createPostReminderNotifier, postReminderMessage } from './reminderNotifier.js';

// Customer text never names the services PostDee runs on.
const providerNames = /postproxy|postpeer|gemini|openai|elevenlabs|firebase|revenuecat|cloudflare|render|sentry/i;

describe('post reminder push', () => {
  it('has its own copy in every app language, naming only the social platforms', () => {
    const titles = new Set<string>();
    for (const language of APP_LANGUAGES) {
      for (const appCanFinish of [true, false]) {
        const message = postReminderMessage(language, { platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE'], appCanFinish });
        expect(message.title).toContain('Instagram');
        expect(message.title).toContain('Facebook');
        expect(message.body.length).toBeGreaterThan(10);
        expect(`${message.title} ${message.body}`).not.toMatch(providerNames);
        if (!appCanFinish) expect(message.body).toContain('PostDee');
      }
      titles.add(postReminderMessage(language, { platforms: ['INSTAGRAM_PERSONAL'], appCanFinish: true }).title);
    }
    expect(titles.size).toBe(APP_LANGUAGES.length);
  });

  it('names Facebook once for a Facebook profile and group in one post', () => {
    for (const language of APP_LANGUAGES) {
      for (const appCanFinish of [true, false]) {
        const both = postReminderMessage(language, { platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], appCanFinish });
        expect(both).toEqual(postReminderMessage(language, { platforms: ['FACEBOOK_GROUP'], appCanFinish }));
        expect(both.title.split('Facebook')).toHaveLength(2);
        expect(both.title).not.toContain('Instagram');
        const all = postReminderMessage(language, {
          platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], appCanFinish
        });
        expect(all).toEqual(postReminderMessage(language, { platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE'], appCanFinish }));
        expect(all.title.split('Facebook')).toHaveLength(2);
      }
    }
  });

  it('tells devices without the reminder screen to update, by language, with high priority', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    // A Staging build of 2026-12-16 knows reminders only on the automatic platforms.
    await deviceTokenStore.register({ userId: 'seller', token: 'old-reminders-en', language: 'en', capabilities: ['reminders'] });
    await deviceTokenStore.register({ userId: 'seller', token: 'new-th', language: 'th', capabilities: ['reminder_platforms'] });
    await deviceTokenStore.register({ userId: 'seller', token: 'old-en', language: 'en' });
    await deviceTokenStore.register({ userId: 'seller', token: 'gone-en', language: 'en' });
    await deviceTokenStore.register({ userId: 'other', token: 'other-th', language: 'th', capabilities: ['reminder_platforms'] });
    const sent: PushMessage[] = [];
    const send = vi.fn(async (message: PushMessage) => {
      sent.push(message);
      return { invalidTokens: message.tokens.includes('gone-en') ? ['gone-en'] : [] };
    });
    await createPostReminderNotifier({ deviceTokenStore, pushSender: { send } })({
      userId: 'seller', postId: 'post-1', platforms: ['INSTAGRAM_PERSONAL']
    });
    expect(send).toHaveBeenCalledTimes(2);
    const thai = sent.find((message) => message.tokens.includes('new-th'))!;
    const english = sent.find((message) => message.tokens.includes('old-en'))!;
    expect(thai).toMatchObject({
      tokens: ['new-th'], androidPriority: 'high',
      data: { type: 'post_reminder', postId: 'post-1', userId: 'seller', platforms: 'INSTAGRAM_PERSONAL' },
      ...postReminderMessage('th', { platforms: ['INSTAGRAM_PERSONAL'], appCanFinish: true })
    });
    expect(english.tokens).toEqual(['old-reminders-en', 'old-en', 'gone-en']);
    expect(english.body).toBe('Your reminder post is ready. Update PostDee to finish it.');
    expect((await deviceTokenStore.listForUser('seller')).map((device) => device.token))
      .toEqual(['old-reminders-en', 'new-th', 'old-en']);
  });

  it('never throws when devices cannot be read', async () => {
    const send = vi.fn();
    await expect(createPostReminderNotifier({
      deviceTokenStore: { ...createInMemoryDeviceTokenStore(), listForUser: async () => { throw new Error('down'); } },
      pushSender: { send }
    })({ userId: 'seller', postId: 'post-1', platforms: ['FACEBOOK_GROUP'] })).resolves.toBeUndefined();
    expect(send).not.toHaveBeenCalled();
  });
});
