import { describe, expect, it } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import {
  captionSlotsFallback,
  captionSlotsMax,
  readCaptionSlots,
  readContainerMemoryLimit
} from './captionCapacity.js';

const mib = (value: number) => value * 1024 * 1024;

describe('AI caption slots from the instance memory', () => {
  it.each([
    ['the 512 MB Starter instance', mib(512), 3],
    ['a 1 GB instance', mib(1024), 9],
    ['the 2 GB Standard instance', mib(2048), 22],
    ['the 4 GB Pro instance', mib(4096), 48],
    ['an 8 GB instance, held at the maximum', mib(8192), captionSlotsMax],
    ['an instance too small for even one, which still gets one', mib(256), 1]
  ])('gives %s its slots', (_label, memoryLimitBytes, slots) => {
    expect(readCaptionSlots({ memoryLimitBytes })).toEqual({ slots, source: 'memory', memoryLimitMb: memoryLimitBytes / mib(1) });
  });

  it('stops at 64, which the Gemini Tier 1 per-minute quota still carries', () => {
    expect(captionSlotsMax).toBe(64);
  });

  it('keeps the former default when the memory limit is unknown', () => {
    expect(captionSlotsFallback).toBe(3);
    expect(readCaptionSlots({})).toEqual({ slots: 3, source: 'fallback' });
  });

  it('uses AI_CAPTION_MAX_CONCURRENT when it is set, whatever the memory', () => {
    expect(readCaptionSlots({ configured: 2, memoryLimitBytes: mib(2048) })).toEqual({ slots: 2, source: 'setting' });
    expect(readCaptionSlots({ configured: 12 })).toEqual({ slots: 12, source: 'setting' });
  });
});

describe('container memory limit', () => {
  const total = () => mib(32 * 1024);

  it('reads the cgroup limit Node reports', () => {
    expect(readContainerMemoryLimit({ constrainedMemory: () => mib(512), totalMemory: total })).toBe(mib(512));
  });

  it.each([
    ['no limit (0)', () => 0],
    ['a limit above the machine memory (cgroup "max")', () => mib(64 * 1024 * 1024)],
    ['a Node without the call', undefined],
    ['a call that fails', () => { throw new Error('unsupported'); }]
  ])('treats %s as unknown', (_label, constrainedMemory) => {
    expect(readContainerMemoryLimit({ constrainedMemory, totalMemory: total })).toBeUndefined();
  });
});

describe('AI_CAPTION_MAX_CONCURRENT', () => {
  it('is left unset unless configured, so the app sizes the slots itself', () => {
    expect(readServerConfig({}).aiCaptionMaxConcurrent).toBeUndefined();
    expect(readServerConfig({ AI_CAPTION_MAX_CONCURRENT: '6' }).aiCaptionMaxConcurrent).toBe(6);
    expect(readServerConfig({ AI_CAPTION_MAX_CONCURRENT: '64' }).aiCaptionMaxConcurrent).toBe(64);
    expect(() => readServerConfig({ AI_CAPTION_MAX_CONCURRENT: '65' })).toThrow('AI_CAPTION_MAX_CONCURRENT must be at most 64');
  });

  it('lets the app report the slots it chose', () => {
    const sized = createApp({ config: readServerConfig({}), readContainerMemoryLimit: () => mib(2048) });
    expect(sized.locals.aiCaptionCapacity).toEqual({ slots: 22, source: 'memory', memoryLimitMb: 2048 });
    const configured = createApp({
      config: readServerConfig({ AI_CAPTION_MAX_CONCURRENT: '2' }), readContainerMemoryLimit: () => mib(2048)
    });
    expect(configured.locals.aiCaptionCapacity).toEqual({ slots: 2, source: 'setting' });
    const unknown = createApp({ config: readServerConfig({}), readContainerMemoryLimit: () => undefined });
    expect(unknown.locals.aiCaptionCapacity).toEqual({ slots: 3, source: 'fallback' });
  });
});
