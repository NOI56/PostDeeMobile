import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';
import { createPrismaSupportChatStore } from './prismaSupportChatStore.js';
import {
  createMemorySupportChatStore, isSupportTyping, maxMemberImagesPerDay, memberMessageView, supportTypingWindowMs,
  type NewSupportImage, type SupportChatStore
} from './supportChat.js';

// Stickers, pictures and typing signals, run against the memory store and,
// opt-in, the Prisma store on the dedicated admin fixture database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.hostname !== '127.0.0.1' || url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin DB tests require the dedicated loopback fixture cluster on port 55439');
  }
}

const id = () => randomUUID();
const newImage = (sha = 'a'.repeat(64)): NewSupportImage => {
  const imageId = randomUUID();
  return { id: imageId, storageKey: `uploads/owner/${imageId}/support-image.jpg`, contentType: 'image/jpeg',
    sizeBytes: 1234, width: 1200, height: 1600, sha256: sha };
};
type Setup = { store: SupportChatStore; member: () => Promise<string>; setTime: (time: Date) => void };

const media = (name: string, enabled: boolean, setup: () => Setup) => describe.skipIf(!enabled)(name, () => {
  const { store, member, setTime } = setup();
  const start = new Date('2026-12-03T03:00:00.000Z');

  it('stores a sticker as its own kind of message and replays only the same sticker', async () => {
    setTime(start);
    const userId = await member();
    const messageId = id();
    const sent = await store.postFromMemberWithReceipt({ userId, id: messageId, body: '',
      attachment: { kind: 'STICKER', stickerId: 'thanks' } });
    expect(sent.created).toBe(true);
    expect(sent.message).toMatchObject({ kind: 'STICKER', stickerId: 'thanks', body: '', image: null });
    expect(memberMessageView(sent.message)).toEqual({ id: messageId, sender: 'MEMBER', body: '🙏', kind: 'STICKER',
      sticker: 'thanks', createdAt: start.toISOString() });
    const again = await store.postFromMemberWithReceipt({ userId, id: messageId, body: '', attachment: { kind: 'STICKER', stickerId: 'thanks' } });
    expect(again).toMatchObject({ created: false, message: { id: messageId, stickerId: 'thanks' } });
    await expect(store.postFromMember({ userId, id: messageId, body: '', attachment: { kind: 'STICKER', stickerId: 'ok' } }))
      .rejects.toThrow('SUPPORT_MESSAGE_CONFLICT');
    await expect(store.postFromMember({ userId, id: messageId, body: 'thanks' })).rejects.toThrow('SUPPORT_MESSAGE_CONFLICT');
    expect((await store.readThread(userId))!.thread).toMatchObject({ lastPreview: '[สติกเกอร์]', status: 'WAITING_TEAM' });
    expect((await store.findMessage(messageId))?.stickerId).toBe('thanks');
    expect(await store.findMessage(id())).toBeNull();
  });

  it('stores a picture message with its file record, readable only by its member', async () => {
    setTime(start);
    const userId = await member();
    const other = await member();
    const messageId = id();
    const image = newImage();
    const sent = await store.postFromMemberWithReceipt({ userId, id: messageId, body: '', attachment: { kind: 'IMAGE', image } });
    expect(sent.message).toMatchObject({ kind: 'IMAGE', stickerId: null, body: '',
      image: { id: image.id, width: 1200, height: 1600, contentType: 'image/jpeg', sizeBytes: 1234, sha256: image.sha256, expired: false } });
    expect(memberMessageView(sent.message)).toEqual({ id: messageId, sender: 'MEMBER', body: '📷', kind: 'IMAGE',
      image: { id: image.id, width: 1200, height: 1600, expired: false }, createdAt: start.toISOString() });
    expect(await store.readImage({ userId, imageId: image.id })).toMatchObject({ storageKey: image.storageKey, messageId, purgedAt: null });
    expect(await store.readImage({ userId: other, imageId: image.id })).toBeNull();
    // A retry carries the same picture; a different picture under the same id is a conflict.
    expect((await store.postFromMemberWithReceipt({ userId, id: messageId, body: '',
      attachment: { kind: 'IMAGE', image: { ...newImage(), sha256: image.sha256 } } })).created).toBe(false);
    await expect(store.postFromMember({ userId, id: messageId, body: '', attachment: { kind: 'IMAGE', image: newImage('b'.repeat(64)) } }))
      .rejects.toThrow('SUPPORT_MESSAGE_CONFLICT');
    expect((await store.readForMember(userId, {})).messages.map(message => message.image?.id)).toEqual([image.id]);
    expect((await store.readThread(userId))!.thread.lastPreview).toBe('[รูปภาพ]');
  });

  it('allows a limited number of pictures per day per member', async () => {
    setTime(start);
    const userId = await member();
    for (let n = 0; n < maxMemberImagesPerDay; n += 1) {
      await store.postFromMember({ userId, id: id(), body: '', attachment: { kind: 'IMAGE', image: newImage() } });
    }
    expect(await store.countMemberImagesSince({ userId, since: new Date(start.getTime() - 86_400_000) })).toBe(maxMemberImagesPerDay);
    await expect(store.postFromMember({ userId, id: id(), body: '', attachment: { kind: 'IMAGE', image: newImage() } }))
      .rejects.toMatchObject({ code: 'SUPPORT_IMAGE_LIMIT', status: 429 });
    // Text and stickers still go through.
    await expect(store.postFromMember({ userId, id: id(), body: 'ยังพิมพ์ได้' })).resolves.toMatchObject({ kind: 'TEXT' });
    setTime(new Date(start.getTime() + 86_400_001));
    await expect(store.postFromMember({ userId, id: id(), body: '', attachment: { kind: 'IMAGE', image: newImage() } }))
      .resolves.toMatchObject({ kind: 'IMAGE' });
  });

  it('records typing signals and clears a side when it sends', async () => {
    setTime(start);
    const userId = await member();
    await store.setTyping({ userId, side: 'MEMBER' });
    expect(await store.readThreadState(userId)).toBeNull();
    await store.postFromMember({ userId, id: id(), body: 'สวัสดี' });
    setTime(new Date(start.getTime() + 1000));
    await store.setTyping({ userId, side: 'MEMBER' });
    await store.setTyping({ userId, side: 'TEAM' });
    const typing = (await store.readThreadState(userId))!;
    expect(typing).toMatchObject({ memberTypingAt: '2026-12-03T03:00:01.000Z', teamTypingAt: '2026-12-03T03:00:01.000Z' });
    expect(isSupportTyping(typing.teamTypingAt, new Date(start.getTime() + 1000 + supportTypingWindowMs - 1))).toBe(true);
    expect(isSupportTyping(typing.teamTypingAt, new Date(start.getTime() + 1000 + supportTypingWindowMs))).toBe(false);
    setTime(new Date(start.getTime() + 2000));
    await store.replyAsTeam({ userId, id: id(), actorId: 'admin', body: 'ทีมงานตอบ' });
    expect(await store.readThreadState(userId)).toMatchObject({ teamTypingAt: null, memberTypingAt: '2026-12-03T03:00:01.000Z' });
    await store.postFromMember({ userId, id: id(), body: '', attachment: { kind: 'STICKER', stickerId: 'ok' } });
    expect(await store.readThreadState(userId)).toMatchObject({ memberTypingAt: null });
  });

  it('lists pictures past the retention cutoff and marks them expired once their file is gone', async () => {
    setTime(start);
    const userId = await member();
    const old = newImage();
    await store.postFromMember({ userId, id: id(), body: '', attachment: { kind: 'IMAGE', image: old } });
    setTime(new Date(start.getTime() + 60_000));
    const fresh = newImage();
    await store.postFromMember({ userId, id: id(), body: '', attachment: { kind: 'IMAGE', image: fresh } });
    const due = await store.listImagesToPurge({ before: new Date(start.getTime() + 30_000), limit: 500 });
    expect(due.map(image => image.id)).toContain(old.id);
    expect(due.map(image => image.id)).not.toContain(fresh.id);
    await store.markImagePurged({ id: old.id });
    expect((await store.listImagesToPurge({ before: new Date(start.getTime() + 30_000), limit: 500 })).map(image => image.id))
      .not.toContain(old.id);
    expect((await store.readImage({ userId, imageId: old.id }))?.purgedAt).toEqual(expect.any(String));
    const read = await store.readForMember(userId, {});
    expect(read.messages.map(message => message.image?.expired)).toEqual([true, false]);
  });
});

{
  let time = new Date('2026-12-03T03:00:00.000Z');
  let count = 0;
  media('support chat media in the memory store', true, () => ({
    store: createMemorySupportChatStore({ now: () => time }),
    member: async () => `memory-member-${count++}`,
    setTime: next => { time = next; }
  }));
}

{
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  let time = new Date('2026-12-03T03:00:00.000Z');
  const userIds: string[] = [];
  media('support chat media in PostgreSQL', Boolean(databaseUrl), () => ({
    store: createPrismaSupportChatStore(prisma, () => time),
    member: async () => {
      const userId = `support-media-${randomUUID()}`; userIds.push(userId);
      await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.com` } });
      return userId;
    },
    setTime: next => { time = next; }
  }));
  describe.skipIf(!databaseUrl)('support message rules in PostgreSQL', () => {
    it('still refuses an empty text message and a sticker without a sticker', async () => {
      const userId = `support-media-${randomUUID()}`; userIds.push(userId);
      await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.com` } });
      await createPrismaSupportChatStore(prisma, () => time).postFromMember({ userId, id: id(), body: 'สวัสดี' });
      const row = (data: { body: string; kind?: string; stickerId?: string | null }) =>
        prisma.supportMessage.create({ data: { id: id(), userId, sender: 'MEMBER', createdAt: time, ...data } });
      await expect(row({ body: '' })).rejects.toThrow('SupportMessage_body_length');
      await expect(row({ body: 'x'.repeat(1001) })).rejects.toThrow('SupportMessage_body_length');
      await expect(row({ body: '', kind: 'STICKER' })).rejects.toThrow('SupportMessage_kind');
      await expect(row({ body: '', kind: 'IMAGE', stickerId: 'ok' })).rejects.toThrow('SupportMessage_kind');
      await expect(row({ body: '', kind: 'VIDEO' })).rejects.toThrow('SupportMessage_kind');
      await expect(row({ body: '', kind: 'STICKER', stickerId: 'ok' })).resolves.toMatchObject({ kind: 'STICKER' });
    });
  });
  afterAll(async () => {
    if (!databaseUrl) return;
    // The User cascade removes threads, messages and their picture rows.
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    expect(await prisma.supportImage.count({ where: { userId: { in: userIds } } })).toBe(0);
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });
}
