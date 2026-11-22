// Six attempts spread a same-owner startup burst without retrying indefinitely.
// Positive jitter waits 25–49, 50–99, 100–199, 200–399, then 200–399ms
// outside failed transactions (at most 1,145ms of added backoff).
// Only wrap database transactions: a failed admission must never replay the
// caller's provider request, queue acknowledgement, or other external action.
// ORM statements report a lost serialization race as P2034. Raw queries
// report PostgreSQL's own code through P2010: 40001 (serialization failure)
// or 40P01 (deadlock). Both rolled the whole transaction back.
const isSerializationConflict = (error: unknown) => {
  if (typeof error !== 'object' || error === null || !('code' in error)) return false;
  if (error.code === 'P2034') return true;
  if (error.code !== 'P2010' || !('meta' in error) || typeof error.meta !== 'object' || error.meta === null) return false;
  const meta = error.meta as { code?: unknown };
  return meta.code === '40001' || meta.code === '40P01';
};

export const retryOwnerSerializationConflict = async <T>(operation: () => Promise<T>): Promise<T> => {
  for (let attempt = 0; ; attempt += 1) {
    try {
      return await operation();
    } catch (error) {
      if (!isSerializationConflict(error) || attempt === 5) throw error;
      const delayMs = Math.min(200, 25 * 2 ** attempt);
      await new Promise((resolve) => setTimeout(resolve, delayMs + Math.floor(Math.random() * delayMs)));
    }
  }
};
