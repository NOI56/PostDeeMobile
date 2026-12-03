import { describe, expect, it, vi } from 'vitest';
import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES } from '../shared/appLanguage.js';
import {
  createCapacityTeamNotifier,
  createPublishingPausedTeamNotifier,
  createSupportTeamNotifier,
  publishingPausedAlertIntervalMs,
  type CapacityAlertPush
} from './supportTeamNotifier.js';

describe('support team notifier', () => {
  it('notifies deduplicated allowed administrators with their recipient UID and no customer details', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-live', platform: 'ANDROID' });
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-dead', platform: 'IOS' });
    await deviceTokenStore.register({ userId: 'viewer', token: 'viewer-live', platform: 'ANDROID' });
    await deviceTokenStore.register({ userId: 'member', token: 'member-private', platform: 'ANDROID' });
    const send = vi.fn(async () => ({ invalidTokens: ['owner-dead', 'member-private'] }));
    await createSupportTeamNotifier({ deviceTokenStore, adminUserIds: ['owner', 'viewer', 'owner'], pushSender: { send } })();
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith({ tokens: ['owner-live', 'owner-dead'], title: 'มีข้อความใหม่ถึงทีมงาน PostDee',
      body: 'เปิดเว็บแอดมินเพื่ออ่านและตอบกลับ', data: { userId: 'owner', type: 'support_new_message' } });
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['viewer-live'], data: { userId: 'viewer', type: 'support_new_message' } }));
    expect(JSON.stringify(send.mock.calls)).not.toContain('member-private');
    expect((await deviceTokenStore.listForUser('owner')).map(device => device.token)).toEqual(['owner-live']);
    expect((await deviceTokenStore.listForUser('member')).map(device => device.token)).toEqual(['member-private']);
  });
  it('skips administrators without registered devices and continues after one recipient fails', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-token' });
    await deviceTokenStore.register({ userId: 'viewer', token: 'viewer-token' });
    const send = vi.fn(async ({ tokens }: { tokens: string[] }) => {
      if (tokens.includes('owner-token')) throw new Error('Push unavailable');
    });
    await expect(createSupportTeamNotifier({ deviceTokenStore, adminUserIds: ['owner', 'viewer', 'no-device'], pushSender: { send } })()).resolves.toBeUndefined();
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['viewer-token'] }));
  });
});

describe('publishing paused team alert', () => {
  it('pushes administrators once per reason per hour, with the code only and no provider name', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-token', platform: 'ANDROID', language: 'en' });
    await deviceTokenStore.register({ userId: 'member', token: 'member-token', platform: 'ANDROID' });
    const send = vi.fn(async () => undefined);
    let current = new Date('2026-11-23T10:00:00.000Z');
    const notify = createPublishingPausedTeamNotifier({
      deviceTokenStore, adminUserIds: ['owner', 'owner'], pushSender: { send }, now: () => current
    });

    await notify({ reason: 'NO_CREDITS' });
    await notify({ reason: 'NO_CREDITS' });
    await notify({ reason: 'UNAUTHORIZED' });
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith({
      tokens: ['owner-token'], title: 'PostDee publishing is paused',
      body: 'Waiting posts are kept and tried again. Check the publishing service.',
      data: { userId: 'owner', type: 'team_publishing_paused', reason: 'NO_CREDITS' }
    });
    expect(JSON.stringify(send.mock.calls)).not.toMatch(/member-token|PostProxy|PostPeer/);

    current = new Date(current.getTime() + publishingPausedAlertIntervalMs);
    await notify({ reason: 'NO_CREDITS' });
    expect(send).toHaveBeenCalledTimes(3);
  });
});

describe('capacity team alert', () => {
  const alert = (overrides: Partial<CapacityAlertPush> = {}): CapacityAlertPush => ({
    id: 'posts:YOUTUBE_SHORTS:PAID', kind: 'POSTS', platform: 'YOUTUBE_SHORTS', provider: 'PAID', plan: null,
    value: 1250, attempts: null, watchAt: 300, problemAt: 800, level: 'PROBLEM', ...overrides
  });
  const alerts: CapacityAlertPush[] = [
    alert(),
    alert({ id: 'posts:YOUTUBE_SHORTS:FREE', provider: 'FREE', value: 4, watchAt: 4, problemAt: 5, level: 'WATCH' }),
    alert({ id: 'posts:TIKTOK', platform: 'TIKTOK', provider: null, value: 1000, watchAt: 1000, problemAt: 3000, level: 'WATCH' }),
    alert({ id: 'credits:FREE', kind: 'FREE_CREDITS', platform: null, provider: 'FREE', value: 17, watchAt: 16, problemAt: 20, level: 'WATCH' }),
    alert({ id: 'failures:INSTAGRAM_REELS', kind: 'FAILURES', platform: 'INSTAGRAM_REELS', provider: null, value: 31, attempts: 100,
      watchAt: 10, problemAt: 30 }),
    alert({ id: 'limitFailure:THREADS', kind: 'LIMIT_FAILURE', platform: 'THREADS', provider: null, value: 2, watchAt: 1, problemAt: null,
      level: 'WATCH' }),
    alert({ id: 'planCap:PRO', kind: 'PLAN_CAP', platform: null, provider: null, plan: 'PRO', value: 93, watchAt: 90, problemAt: 100,
      level: 'WATCH' })
  ];

  it('pushes every owner and viewer once, in their language, with the check id and level only', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-token', platform: 'ANDROID', language: 'en' });
    await deviceTokenStore.register({ userId: 'viewer', token: 'viewer-token', platform: 'ANDROID', language: 'th' });
    await deviceTokenStore.register({ userId: 'member', token: 'member-token', platform: 'ANDROID' });
    const send = vi.fn(async () => undefined);
    const notify = createCapacityTeamNotifier({ deviceTokenStore, adminUserIds: ['owner', 'viewer', 'owner'], pushSender: { send } });
    await notify(alert());
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith({
      tokens: ['owner-token'], title: 'PostDee problem: YouTube Shorts on paid plans',
      body: '1,250 posts in 24 hours (watch from 300, problem from 800). Open the admin console to check.',
      data: { userId: 'owner', type: 'team_capacity_alert', checkId: 'posts:YOUTUBE_SHORTS:PAID', level: 'PROBLEM' }
    });
    expect(send).toHaveBeenCalledWith({
      tokens: ['viewer-token'], title: 'PostDee มีปัญหา: YouTube Shorts ของแพ็กเกจเสียเงิน',
      body: '1,250 โพสต์ใน 24 ชั่วโมง (เฝ้าระวังที่ 300 มีปัญหาที่ 800) เปิดเว็บแอดมินเพื่อตรวจสอบ',
      data: { userId: 'viewer', type: 'team_capacity_alert', checkId: 'posts:YOUTUBE_SHORTS:PAID', level: 'PROBLEM' }
    });
    expect(JSON.stringify(send.mock.calls)).not.toContain('member-token');
    // No memory between calls: the repeat rule is the monitor's, kept in the database.
    await notify(alert());
    expect(send).toHaveBeenCalledTimes(4);
  });

  it('words every check in every app language with its number and no provider name', async () => {
    const languages = APP_LANGUAGES;
    for (const check of alerts) {
      const deviceTokenStore = createInMemoryDeviceTokenStore();
      for (const language of languages) {
        await deviceTokenStore.register({ userId: 'owner', token: `token-${language}`, platform: 'ANDROID', language });
      }
      const send = vi.fn(async (_message: { tokens: string[]; title: string; body: string }) => undefined);
      await createCapacityTeamNotifier({ deviceTokenStore, adminUserIds: ['owner'], pushSender: { send } })(check);
      expect(send).toHaveBeenCalledTimes(languages.length);
      const texts = new Set<string>();
      for (const [message] of send.mock.calls) {
        const language = message.tokens[0].replace('token-', '');
        const text = `${message.title} ${message.body}`;
        texts.add(text);
        expect(text).not.toMatch(/PostProxy|PostPeer/i);
        expect(text).not.toMatch(/\bundefined\b|\bnull\b|\bNaN\b/);
        expect(message.body).toMatch(/\d/);
        const numberLocale = { tl: 'fil', es: 'es-419', pt: 'pt-BR' }[language] ?? language;
        expect(text).toContain(new Intl.NumberFormat(numberLocale).format(check.value));
        if (language !== 'th') expect(text).not.toMatch(/[฀-๿]/);
        if (language === 'ja') expect(message.title).toMatch(/[぀-ヿ一-鿿]/);
      }
      expect(texts.size).toBe(languages.length);
    }
  });
});
