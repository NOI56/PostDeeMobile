import { describe, expect, it, vi } from 'vitest';

import { retryOwnerSerializationConflict } from './ownerSerializationRetry.js';

describe('owner serialization conflict retry', () => {
  it('caps exponential jitter and propagates the last database conflict within the backoff budget', async () => {
    vi.useFakeTimers();
    vi.spyOn(Math, 'random').mockReturnValue(0.999999);
    try {
      const conflicts = Array.from({ length: 6 }, (_, index) => Object.assign(new Error(`write conflict ${index}`), { code: 'P2034' }));
      const operation = vi.fn(async () => { throw conflicts[operation.mock.calls.length - 1]; });
      const startedAt = Date.now();
      const result = retryOwnerSerializationConflict(operation);
      const assertion = expect(result).rejects.toBe(conflicts[5]);
      await vi.advanceTimersByTimeAsync(48);
      expect(operation).toHaveBeenCalledTimes(1);
      await vi.advanceTimersByTimeAsync(1);
      expect(operation).toHaveBeenCalledTimes(2);
      await vi.runAllTimersAsync();
      await assertion;
      expect(operation).toHaveBeenCalledTimes(6);
      expect(Date.now() - startedAt).toBe(1145);
    } finally { vi.useRealTimers(); vi.restoreAllMocks(); }
  });

  it.each([
    { code: 'P2010', meta: { code: '40001', message: 'could not serialize access' } },
    { code: 'P2010', meta: { code: '40P01', message: 'deadlock detected' } }
  ])('retries a raw query that lost the same serialization race: %j', async (conflict) => {
    vi.useFakeTimers();
    try {
      const operation = vi.fn(async () => {
        // eslint-disable-next-line @typescript-eslint/only-throw-error -- mimics a Prisma error shape, not an Error
        if (operation.mock.calls.length === 1) throw conflict;
        return 'done';
      });
      const result = retryOwnerSerializationConflict(operation);
      await vi.runAllTimersAsync();
      await expect(result).resolves.toBe('done');
      expect(operation).toHaveBeenCalledTimes(2);
    } finally { vi.useRealTimers(); }
  });

  it.each([
    new Error('database unavailable'), { code: 'P2002' }, null, 'P2034',
    { code: 'P2010', meta: { code: '23505', message: 'duplicate key' } }, { code: 'P2010' }
  ])(
    'does not retry other database failures: %j', async (error) => {
      // eslint-disable-next-line @typescript-eslint/only-throw-error -- covers non-Error failures on purpose
      const operation = vi.fn(async () => { throw error; });
      await expect(retryOwnerSerializationConflict(operation)).rejects.toBe(error);
      expect(operation).toHaveBeenCalledTimes(1);
    }
  );
});
