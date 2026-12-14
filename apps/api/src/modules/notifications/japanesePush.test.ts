import { readFile } from 'node:fs/promises';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { createPublishNotifier } from './publishNotifier.js';
import type { PushMessage, PushSender } from './pushSender.js';
import { socialAccountSetCleanupMessage } from './postProxyGroupCleanupNotifier.js';
import { socialConnectionDisconnectedMessage } from './socialConnectionDisconnectedNotifier.js';
import { socialConnectionMovedMessage } from './socialConnectionMovedNotifier.js';
import { createSupportReplyNotifier } from './supportReplyNotifier.js';
import { createPublishingPausedTeamNotifier, createSupportTeamNotifier } from './supportTeamNotifier.js';

const thaiLetters = /[\u0E00-\u0E7F]/;
const japaneseLetters = /[\u3040-\u30FF\u4E00-\u9FFF]/;

// The app re-words known pushes by exact text, so each Japanese push must equal
// the app catalog's Japanese for the same English message.
const readAppJapaneseCatalog = async () => {
  const dart = await readFile(
    new URL('../../../../mobile/lib/core/localization/postdee_copy_ja.dart', import.meta.url),
    'utf8'
  );
  const literal = String.raw`'((?:[^'\\]|\\.)*)'`;
  const entry = new RegExp(`^  ${literal}:\\r?\\n      ${literal},\\r?$`, 'gm');
  const unescape = (value: string) => value.replace(/\\(.)/g, (_, char: string) => (char === 'n' ? '\n' : char));
  return new Map([...dart.matchAll(entry)].map(match => [unescape(match[1]), unescape(match[2])]));
};

const sendTo = async (notify: (send: PushSender['send']) => Promise<void>) => {
  const send = vi.fn(async (_message: PushMessage) => undefined);
  await notify(send);
  return send.mock.calls;
};

describe('Japanese pushes', () => {
  it('match the app catalog for the pushes the app re-words', async () => {
    const catalog = await readAppJapaneseCatalog();
    expect(catalog.size).toBeGreaterThan(2000);
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'ja-device', language: 'ja' });
    await store.register({ userId: 'owner', token: 'en-device', language: 'en' });

    const pairs: Array<[PushMessage, PushMessage]> = [];
    const collect = (calls: Array<[PushMessage]>) => {
      const ja = calls.find(([message]) => japaneseLetters.test(message.title))?.[0];
      const en = calls.find(([message]) => !japaneseLetters.test(message.title))?.[0];
      expect(ja).toBeDefined();
      expect(en).toBeDefined();
      pairs.push([en!, ja!]);
    };
    for (const outcome of ['PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED'] as const) {
      collect(await sendTo(send => createPublishNotifier({ deviceTokenStore: store, pushSender: { send } })
        .notifyPublishResult({ userId: 'owner', postId: 'post', outcome })));
    }
    collect(await sendTo(send => createSupportReplyNotifier({ deviceTokenStore: store, pushSender: { send } })('owner')));
    collect(await sendTo(send => createSupportTeamNotifier({
      deviceTokenStore: store, pushSender: { send }, adminUserIds: ['owner']
    })()));

    for (const [english, japanese] of pairs) {
      expect(catalog.get(english.title)).toBe(japanese.title);
      expect(catalog.get(english.body)).toBe(japanese.body);
    }
  });

  it('names the failed channels in Japanese and keeps the catalog title', async () => {
    const catalog = await readAppJapaneseCatalog();
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'ja-device', language: 'ja' });
    const partial = await sendTo(send => createPublishNotifier({ deviceTokenStore: store, pushSender: { send } })
      .notifyPublishResult({ userId: 'owner', postId: 'post', outcome: 'PARTIAL_PUBLISHED', failedPlatforms: ['YOUTUBE_SHORTS'] }));
    expect(partial[0]?.[0]).toMatchObject({
      title: catalog.get('Video partially delivered'),
      body: 'YouTube Shortsに動画を送信できませんでした。タップして詳細を確認してください。'
    });
    const failed = await sendTo(send => createPublishNotifier({ deviceTokenStore: store, pushSender: { send } })
      .notifyPublishResult({ userId: 'owner', postId: 'post', outcome: 'FAILED', failedPlatforms: ['THREADS', 'TIKTOK'] }));
    expect(failed[0]?.[0]).toMatchObject({
      title: catalog.get('Video delivery failed'),
      body: 'TikTok、Threadsに動画を送信できませんでした。タップして詳細を確認してください。'
    });
  });

  it('words the publishing-paused team alert in Japanese', async () => {
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'ja-device', language: 'ja' });
    const calls = await sendTo(send => createPublishingPausedTeamNotifier({
      deviceTokenStore: store, pushSender: { send }, adminUserIds: ['owner']
    })({ reason: 'NO_CREDITS' }));
    expect(calls[0]?.[0].title).toMatch(japaneseLetters);
    expect(calls[0]?.[0].body).not.toMatch(thaiLetters);
  });

  it('keeps the account name in the moved-account notice', () => {
    const message = socialConnectionMovedMessage('ja', 'TIKTOK', 'ร้าน A & B');
    expect(message.title).toBe('TikTokアカウントが移動されました');
    expect(message.body).toContain('「ร้าน A & B」');
    expect(message.body).not.toContain('ถูกเชื่อมกับบัญชี');
    const nameless = socialConnectionMovedMessage('ja', 'YOUTUBE_SHORTS', '  ');
    expect(nameless.body.startsWith('YouTubeアカウントが別のPostDeeアカウントに連携されました。')).toBe(true);
  });

  it.each([
    ['warning', 'INACTIVE_FREE_ACCOUNT'], ['warning', 'EXTRA_SET_ENDED'], ['warning', 'SET_LOCKED'],
    ['warning', 'CONNECTIONS_UNHEALTHY'], ['removed', 'INACTIVE_FREE_ACCOUNT'], ['removed', 'EXTRA_SET_ENDED']
  ] as const)('words the %s %s account-set notice in Japanese', (stage, reason) => {
    const message = socialAccountSetCleanupMessage('ja', {
      stage,
      reason,
      setNumber: 2
    });
    expect(message.title).toMatch(japaneseLetters);
    expect(`${message.title}${message.body}`).not.toMatch(thaiLetters);
    if (reason !== 'INACTIVE_FREE_ACCOUNT') expect(message.title).toContain('アカウント2');
  });

  it('words the disconnected-account notice in Japanese with Japanese brackets', () => {
    const message = socialConnectionDisconnectedMessage('ja', {
      platform: 'YOUTUBE_SHORTS', displayName: 'ร้าน A & B', setNumber: 2, setName: 'ร้านหลัก'
    });
    expect(message.title).toBe('YouTubeの連携が切れました');
    expect(message.body).toContain('「ร้าน A & B」（「ร้านหลัก」）');
    expect(message.body).not.toContain('หลุดการเชื่อมต่อ');
  });

  it('quotes a set name with Japanese brackets', () => {
    const message = socialAccountSetCleanupMessage('ja', {
      stage: 'removed', reason: 'EXTRA_SET_ENDED', setNumber: 3, setName: 'ร้านหลัก'
    });
    expect(message.title).toContain('「ร้านหลัก」');
  });
});
