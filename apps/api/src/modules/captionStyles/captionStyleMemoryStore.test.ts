import { describe, expect, it } from 'vitest';

import {
  createCaptionStyleMemoryStore,
  toCaptionStyleMemoryResponse,
  type CaptionStyleSlotInput
} from './captionStyleMemoryStore.js';

const slot = (overrides: Partial<CaptionStyleSlotInput> = {}): CaptionStyleSlotInput => ({
  accountSet: 1,
  captionLanguage: 'th',
  tone: 'auto',
  length: 'auto',
  emoji: 'none',
  examples: ['ตัวอย่าง'],
  pinnedExamples: [],
  ...overrides
});

const clock = () => {
  let time = Date.parse('2026-11-22T01:00:00.000Z');
  return () => new Date((time += 1000));
};

describe('createCaptionStyleMemoryStore', () => {
  it('reads nothing for a new account and answers the default memory', async () => {
    const store = createCaptionStyleMemoryStore();

    expect(await store.read('user-1')).toBeUndefined();
    expect(toCaptionStyleMemoryResponse(undefined)).toEqual({
      stored: false, rememberEdits: true, slots: [], updatedAt: null
    });
  });

  it('creates the row on the first slot write and replaces only that slot later', async () => {
    const store = createCaptionStyleMemoryStore({ now: clock() });

    const first = await store.upsertSlot({ userId: 'user-1', slot: slot() });
    expect(first).toEqual({
      ok: true,
      memory: {
        rememberEdits: true,
        slots: [{ ...slot(), updatedAt: '2026-11-22T01:00:01.000Z' }],
        updatedAt: '2026-11-22T01:00:01.000Z'
      }
    });

    await store.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'en', examples: ['Hello'] }) });
    const third = await store.upsertSlot({ userId: 'user-1', slot: slot({ tone: 'playful', examples: [] }) });

    expect(third.ok && third.memory.slots).toEqual([
      { ...slot({ tone: 'playful', examples: [] }), updatedAt: '2026-11-22T01:00:03.000Z' },
      { ...slot({ captionLanguage: 'en', examples: ['Hello'] }), updatedAt: '2026-11-22T01:00:02.000Z' }
    ]);
  });

  it('refuses a new slot past 30 but still updates an existing one', async () => {
    const store = createCaptionStyleMemoryStore();

    for (let index = 0; index < 30; index += 1) {
      const result = await store.upsertSlot({
        userId: 'user-1',
        slot: slot({ accountSet: (index % 10) + 1, captionLanguage: ['th', 'en', 'vi'][Math.floor(index / 10)] })
      });
      expect(result.ok).toBe(true);
    }

    expect(await store.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'auto' }) }))
      .toEqual({ ok: false, reason: 'slot_limit' });
    const update = await store.upsertSlot({ userId: 'user-1', slot: slot({ accountSet: 10, captionLanguage: 'vi', tone: 'direct_review' }) });
    expect(update.ok && update.memory.slots).toHaveLength(30);
    expect((await store.read('user-1'))?.slots.find((entry) => entry.accountSet === 10 && entry.captionLanguage === 'vi')?.tone)
      .toBe('direct_review');
  });

  it('keeps rememberEdits across slot writes and slots across setting changes', async () => {
    const store = createCaptionStyleMemoryStore();

    const created = await store.setRememberEdits({ userId: 'user-1', rememberEdits: false });
    expect(created).toMatchObject({ rememberEdits: false, slots: [] });

    const written = await store.upsertSlot({ userId: 'user-1', slot: slot() });
    expect(written.ok && written.memory.rememberEdits).toBe(false);

    const toggled = await store.setRememberEdits({ userId: 'user-1', rememberEdits: true });
    expect(toggled.rememberEdits).toBe(true);
    expect(toggled.slots).toHaveLength(1);
  });

  it('imports only once, and exactly one of two concurrent imports wins', async () => {
    const store = createCaptionStyleMemoryStore();

    const results = await Promise.all([
      store.importOnce({ userId: 'user-1', rememberEdits: false, slot: slot({ examples: ['phone A'] }) }),
      store.importOnce({ userId: 'user-1', rememberEdits: true, slot: slot({ examples: ['phone B'] }) })
    ]);

    expect(results.map((result) => result.imported).sort()).toEqual([false, true]);
    const stored = await store.read('user-1');
    expect(results[0].memory).toEqual(stored);
    expect(results[1].memory).toEqual(stored);
    expect(stored).toMatchObject({ rememberEdits: false, slots: [{ examples: ['phone A'] }] });

    const later = await store.importOnce({ userId: 'user-1', rememberEdits: true, slot: slot({ captionLanguage: 'en' }) });
    expect(later).toEqual({ imported: false, memory: stored });
  });

  it('does not import over a row created by a slot write or a setting change', async () => {
    const store = createCaptionStyleMemoryStore();
    await store.setRememberEdits({ userId: 'user-1', rememberEdits: true });

    expect((await store.importOnce({ userId: 'user-1', rememberEdits: false, slot: slot() })).imported).toBe(false);
    expect(await store.read('user-1')).toMatchObject({ rememberEdits: true, slots: [] });
  });

  it('keeps accounts apart and deletes only the requested account', async () => {
    const store = createCaptionStyleMemoryStore();
    await store.upsertSlot({ userId: 'user-1', slot: slot() });
    await store.upsertSlot({ userId: 'user-2', slot: slot({ examples: ['ของคนอื่น'] }) });

    await store.deleteAllForUser?.('user-1');

    expect(await store.read('user-1')).toBeUndefined();
    expect((await store.read('user-2'))?.slots[0].examples).toEqual(['ของคนอื่น']);
  });

  it('returns copies so callers cannot change the stored memory', async () => {
    const store = createCaptionStyleMemoryStore();
    const result = await store.upsertSlot({ userId: 'user-1', slot: slot() });
    if (result.ok) {
      result.memory.slots[0].examples.push('mutated');
    }

    expect((await store.read('user-1'))?.slots[0].examples).toEqual(['ตัวอย่าง']);
  });

  it('sorts response slots by account set, then caption language', () => {
    const at = '2026-11-22T01:00:00.000Z';
    const response = toCaptionStyleMemoryResponse({
      rememberEdits: true,
      updatedAt: at,
      slots: [
        { ...slot({ accountSet: 2, captionLanguage: 'en' }), updatedAt: at },
        { ...slot({ accountSet: 1, captionLanguage: 'th' }), updatedAt: at },
        { ...slot({ accountSet: 1, captionLanguage: 'auto' }), updatedAt: at },
        { ...slot({ accountSet: 10, captionLanguage: 'en' }), updatedAt: at }
      ]
    });

    expect(response.stored).toBe(true);
    expect(response.slots.map(({ accountSet, captionLanguage }) => `${accountSet}:${captionLanguage}`))
      .toEqual(['1:auto', '1:th', '2:en', '10:en']);
  });
});
