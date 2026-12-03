import { readFile } from 'node:fs/promises';
import { describe, expect, it } from 'vitest';
import { isSupportStickerId, supportStickerIds, supportStickerSvgs } from './supportStickers.generated.js';

const shared = (path: string) => new URL(`../../../../../shared/${path}`, import.meta.url);

describe('support stickers', () => {
  it('match shared/support-stickers (run node scripts/generate-support-stickers.mjs after editing them)', async () => {
    const manifest = JSON.parse(await readFile(shared('support-stickers.json'), 'utf8')) as { stickers: string[] };
    expect([...supportStickerIds]).toEqual(manifest.stickers);
    for (const id of supportStickerIds) {
      const svg = (await readFile(shared(`support-stickers/${id}.svg`), 'utf8')).replace(/\r?\n\s*/g, '').trim();
      expect(supportStickerSvgs[id]).toBe(svg);
    }
  });

  it('are plain filled shapes without words, links or scripts', () => {
    for (const id of supportStickerIds) {
      const svg = supportStickerSvgs[id];
      expect(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120"')).toBe(true);
      expect(svg).not.toMatch(/stroke|<text|<image|href|<script|<style|\son[a-z]+=/i);
    }
  });

  it('accepts only listed sticker ids', () => {
    expect(isSupportStickerId('thanks')).toBe(true);
    for (const value of ['THANKS', 'thanks ', '../thanks', '', 7, null, 'line-brown']) expect(isSupportStickerId(value)).toBe(false);
  });
});
