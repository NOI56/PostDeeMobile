import { readFile } from 'node:fs/promises';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { Platform } from '../posts/postStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { createPublishNotifier } from './publishNotifier.js';
import type { PushMessage, PushSender } from './pushSender.js';
import { socialAccountSetCleanupMessage } from './postProxyGroupCleanupNotifier.js';
import { socialConnectionDisconnectedMessage } from './socialConnectionDisconnectedNotifier.js';
import { socialConnectionMovedMessage } from './socialConnectionMovedNotifier.js';
import { createSupportReplyNotifier } from './supportReplyNotifier.js';
import { createPublishingPausedTeamNotifier, createSupportTeamNotifier } from './supportTeamNotifier.js';

const thaiLetters = /[฀-๿]/;

// Each catalog is three Dart files: the main one plus two parts it spreads in.
const catalogFiles = (language: 'es' | 'pt') => [
  `postdee_copy_${language}.dart`,
  `postdee_copy_${language}_account.dart`,
  `postdee_copy_${language}_create.dart`
];

// The app re-words known pushes by exact text, so each Spanish or Portuguese
// push must equal the app catalog's translation of the same English message.
const readAppCatalog = async (language: 'es' | 'pt') => {
  const literal = String.raw`'((?:[^'\\]|\\.)*)'`;
  const entry = new RegExp(`^  ${literal}:\\r?\\n      ${literal},\\r?$`, 'gm');
  const unescape = (value: string) => value.replace(/\\(.)/g, (_, char: string) => (char === 'n' ? '\n' : char));
  const catalog = new Map<string, string>();
  for (const file of catalogFiles(language)) {
    const dart = await readFile(
      new URL(`../../../../mobile/lib/core/localization/${file}`, import.meta.url),
      'utf8'
    );
    for (const match of dart.matchAll(entry)) catalog.set(unescape(match[1]), unescape(match[2]));
  }
  return catalog;
};

const sendTo = async (notify: (send: PushSender['send']) => Promise<void>) => {
  const send = vi.fn(async (_message: PushMessage) => undefined);
  await notify(send);
  return send.mock.calls;
};

describe.each(['es', 'pt'] as const)('%s pushes', (language) => {
  it('match the app catalog for the pushes the app re-words', async () => {
    const catalog = await readAppCatalog(language);
    expect(catalog.size).toBeGreaterThan(2000);
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'local-device', language });
    await store.register({ userId: 'owner', token: 'en-device', language: 'en' });

    const pairs: Array<[PushMessage, PushMessage]> = [];
    const collect = (calls: Array<[PushMessage]>) => {
      const local = calls.find(([message]) => message.tokens.includes('local-device'))?.[0];
      const en = calls.find(([message]) => message.tokens.includes('en-device'))?.[0];
      expect(local).toBeDefined();
      expect(en).toBeDefined();
      pairs.push([en!, local!]);
    };
    for (const outcome of ['PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED'] as const) {
      collect(await sendTo(send => createPublishNotifier({ deviceTokenStore: store, pushSender: { send } })
        .notifyPublishResult({ userId: 'owner', postId: 'post', outcome })));
    }
    collect(await sendTo(send => createSupportReplyNotifier({ deviceTokenStore: store, pushSender: { send } })('owner')));
    collect(await sendTo(send => createSupportTeamNotifier({
      deviceTokenStore: store, pushSender: { send }, adminUserIds: ['owner']
    })()));

    expect(pairs).toHaveLength(5);
    for (const [english, local] of pairs) {
      expect(catalog.get(english.title)).toBe(local.title);
      expect(catalog.get(english.body)).toBe(local.body);
      expect(local.title).not.toBe(english.title);
    }
  });

  it('names the failed channels in its own language and keeps the catalog titles', async () => {
    const catalog = await readAppCatalog(language);
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'local-device', language });
    const named = {
      es: {
        partial: 'Tu video no se pudo enviar a YouTube Shorts. Toca para ver los detalles.',
        failed: 'Tu video no se pudo enviar a TikTok, YouTube Shorts e Instagram Reels. Toca para ver los detalles.',
        pair: 'Tu video no se pudo enviar a Instagram Reels y Facebook Reels. Toca para ver los detalles.'
      },
      pt: {
        partial: 'Não foi possível enviar seu vídeo para YouTube Shorts. Toque para ver os detalhes.',
        failed: 'Não foi possível enviar seu vídeo para TikTok, YouTube Shorts e Instagram Reels. Toque para ver os detalhes.',
        pair: 'Não foi possível enviar seu vídeo para Instagram Reels e Facebook Reels. Toque para ver os detalhes.'
      }
    }[language];
    const notify = (outcome: 'PARTIAL_PUBLISHED' | 'FAILED', failedPlatforms: Platform[]) =>
      sendTo(send => createPublishNotifier({ deviceTokenStore: store, pushSender: { send } })
        .notifyPublishResult({ userId: 'owner', postId: 'post', outcome, failedPlatforms }));
    expect((await notify('PARTIAL_PUBLISHED', ['YOUTUBE_SHORTS']))[0]?.[0])
      .toMatchObject({ title: catalog.get('Video partially delivered'), body: named.partial });
    expect((await notify('FAILED', ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS', 'TIKTOK']))[0]?.[0])
      .toMatchObject({ title: catalog.get('Video delivery failed'), body: named.failed });
    expect((await notify('PARTIAL_PUBLISHED', ['FACEBOOK_REELS', 'INSTAGRAM_REELS']))[0]?.[0].body).toBe(named.pair);
  });

  it('words the publishing-paused team alert without Thai or English', async () => {
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'local-device', language });
    const calls = await sendTo(send => createPublishingPausedTeamNotifier({
      deviceTokenStore: store, pushSender: { send }, adminUserIds: ['owner']
    })({ reason: 'NO_CREDITS' }));
    expect(calls[0]?.[0].title).not.toMatch(thaiLetters);
    expect(calls[0]?.[0].title).not.toBe('PostDee publishing is paused');
  });

  it.each([
    ['warning', 'INACTIVE_FREE_ACCOUNT'], ['warning', 'EXTRA_SET_ENDED'], ['warning', 'SET_LOCKED'],
    ['warning', 'CONNECTIONS_UNHEALTHY'], ['removed', 'INACTIVE_FREE_ACCOUNT'], ['removed', 'EXTRA_SET_ENDED']
  ] as const)('words the %s %s account-set notice in its own language', (stage, reason) => {
    const message = socialAccountSetCleanupMessage(language as AppLanguage, { stage, reason, setNumber: 2 });
    const english = socialAccountSetCleanupMessage('en', { stage, reason, setNumber: 2 });
    expect(`${message.title}${message.body}`).not.toMatch(thaiLetters);
    expect(message.title).not.toBe(english.title);
    if (reason !== 'INACTIVE_FREE_ACCOUNT') expect(message.title).toContain(language === 'es' ? 'Cuenta 2' : 'Conta 2');
  });

  it('words the disconnected-account notice in its own language', () => {
    const message = socialConnectionDisconnectedMessage(language, { platform: 'TIKTOK', displayName: 'ร้าน A & B', setNumber: 2 });
    expect(message.title).toBe(language === 'es' ? 'TikTok se desconectó' : 'TikTok desconectado');
    expect(message.body).toContain('"ร้าน A & B"');
    expect(message.body).toContain(language === 'es' ? 'Cuenta 2' : 'Conta 2');
    expect(message.body).not.toContain('หลุดการเชื่อมต่อ');
  });

  it('keeps the account name in the moved-account notice', () => {
    const message = socialConnectionMovedMessage(language, 'TIKTOK', 'ร้าน A & B');
    expect(message.title).toBe(language === 'es' ? 'Se movió la cuenta de TikTok' : 'A conta do TikTok foi movida');
    expect(message.body).toContain('"ร้าน A & B"');
    expect(message.body).not.toContain('ถูกเชื่อมกับบัญชี');
  });
});

describe('the moved-account notice matches what the app parses', () => {
  it('uses the exact Spanish and Portuguese wording of notifications_screen.dart', async () => {
    const dart = await readFile(
      new URL('../../../../mobile/lib/features/notifications/notifications_screen.dart', import.meta.url),
      'utf8'
    );
    const spanish = socialConnectionMovedMessage('es', 'YOUTUBE_SHORTS', 'Shop');
    const portuguese = socialConnectionMovedMessage('pt', 'YOUTUBE_SHORTS', 'Shop');
    expect(spanish.body).toBe(
      'Tu cuenta de YouTube "Shop" se conectó a otra cuenta de PostDee. ' +
      'Se cancelaron tus publicaciones programadas de YouTube. Si no fuiste tú, vuelve a conectarla en la página Conectar canales.'
    );
    expect(portuguese.body).toBe(
      'Sua conta do YouTube "Shop" foi conectada a outra conta PostDee. ' +
      'Seus posts agendados no YouTube foram cancelados. Se não foi você, reconecte-a na página Conectar canais.'
    );
    for (const sentence of [
      'se conectó a otra cuenta de PostDee',
      'Si no fuiste tú, vuelve a conectarla en la página Conectar canales',
      'foi conectada a outra conta PostDee',
      'Se não foi você, reconecte-a na página Conectar canais'
    ]) {
      expect(dart).toContain(sentence);
    }
  });
});
