// Opt-in real-PostgreSQL check of the caption style memory repository: SQL
// types, the optimistic updatedAt writes under concurrency, the one-time
// import and the User cascade. Run against a disposable local database with
// every migration applied (see the postdee-api-schema-change skill):
//   POSTDEE_CAPTION_STYLE_DB_TEST_URL=postgresql://...@127.0.0.1:<port>/<db>
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import { createPrismaCaptionStyleMemoryRepository } from './prismaCaptionStyleMemoryRepository.js';

const url = process.env.POSTDEE_CAPTION_STYLE_DB_TEST_URL;

// Never a hosted database: this suite creates and deletes users.
if (url && !/@(127\.0\.0\.1|localhost)(:\d+)?\//.test(url)) {
  throw new Error('POSTDEE_CAPTION_STYLE_DB_TEST_URL must point at a local database');
}

describe.skipIf(!url)('caption style memory on real PostgreSQL', () => {
  // Created only when the suite runs: a skipped describe body still executes.
  const prisma = url ? new PrismaClient({ datasources: { db: { url } } }) : (undefined as never as PrismaClient);
  afterAll(() => prisma?.$disconnect());

  it('writes slots, imports once, survives races and cascades on user delete', async () => {
    const repo = createPrismaCaptionStyleMemoryRepository({ prisma: prisma as never });
    const userId = `style-${Date.now()}`;
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } as never });

    expect(await repo.read(userId)).toBeUndefined();
    const slot = (accountSet: number, captionLanguage: string, examples: string[]) => ({
      accountSet,
      captionLanguage,
      tone: 'friendly' as const,
      length: 'auto' as const,
      emoji: 'none' as const,
      examples,
      pinnedExamples: examples.slice(0, 1)
    });

    const imported = await repo.importOnce({ userId, rememberEdits: false, slot: slot(1, 'auto', ['เก่า']) });
    expect(imported.imported).toBe(true);
    const again = await repo.importOnce({ userId, rememberEdits: true, slot: slot(1, 'auto', ['อื่น']) });
    expect(again.imported).toBe(false);

    // Concurrent writes to different slots must all land.
    const writes = await Promise.all(
      Array.from({ length: 8 }, (_, index) => repo.upsertSlot({ userId, slot: slot(1 + (index % 3), ['th', 'en', 'vi', 'tl', 'ja', 'ko', 'fr', 'de'][index], [`ตัวอย่าง ${index}`]) }))
    );
    expect(writes.every((result) => result.ok)).toBe(true);
    const memory = await repo.read(userId);
    expect(memory?.slots).toHaveLength(9);
    expect(memory?.rememberEdits).toBe(false);
    expect(memory?.slots.find((s) => s.captionLanguage === 'auto')?.pinnedExamples).toEqual(['เก่า']);

    await repo.setRememberEdits({ userId, rememberEdits: true });
    expect((await repo.read(userId))?.rememberEdits).toBe(true);

    await prisma.user.delete({ where: { id: userId } });
    expect(await repo.read(userId)).toBeUndefined();
  });
});
