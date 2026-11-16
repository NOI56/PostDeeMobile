import { afterEach, describe, expect, it, vi } from 'vitest';

vi.mock('./publishScheduler.js', async (importOriginal) => {
  const actual = await importOriginal<typeof import('./publishScheduler.js')>();
  return { ...actual, createPublishScheduler: vi.fn(actual.createPublishScheduler) };
});

const { createApp } = await import('../app.js');
const { readServerConfig } = await import('../config/env.js');
const { createPublishScheduler } = await import('./publishScheduler.js');

describe('publish concurrency from configuration', () => {
  afterEach(() => {
    vi.mocked(createPublishScheduler).mockClear();
  });

  it('gives the in-process scheduler the PUBLISH_MAX_CONCURRENT limit', () => {
    createApp({ config: readServerConfig({ PUBLISH_MAX_CONCURRENT: '9' }) });

    expect(createPublishScheduler).toHaveBeenCalledExactlyOnceWith(
      expect.objectContaining({ maxConcurrentPublishes: 9 })
    );
  });

  it('keeps four posts at a time when the limit is not set', () => {
    createApp({ config: readServerConfig({}) });

    expect(createPublishScheduler).toHaveBeenCalledExactlyOnceWith(
      expect.objectContaining({ maxConcurrentPublishes: 4 })
    );
  });
});
