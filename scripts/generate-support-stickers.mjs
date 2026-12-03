// Support chat stickers: shared/support-stickers.json lists them in order and
// shared/support-stickers/<id>.svg holds each one's artwork. This writes the
// API's sticker list and artwork (the admin console shows the SVGs) and the
// app's sticker list. With --render it also draws each sticker as a 360 px
// PNG for the app with the Playwright Chromium of apps/api, and records which
// SVG each PNG came from in rendered-from.json; tests compare that record
// with the SVGs, so a changed sticker cannot ship with an old picture.
//
//   node scripts/generate-support-stickers.mjs            write generated files
//   node scripts/generate-support-stickers.mjs --render   also redraw the PNGs
//   node scripts/generate-support-stickers.mjs --check    fail if anything is stale
//
// --render needs Playwright's Chromium (npx playwright install chromium in
// apps/api), or SUPPORT_STICKER_CHROMIUM set to another Chromium's chrome.exe.
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const manifestFile = resolve(root, 'shared/support-stickers.json');
const artDirectory = resolve(root, 'shared/support-stickers');
const generatedFiles = {
  api: resolve(root, 'apps/api/src/modules/supportChat/supportStickers.generated.ts'),
  mobile: resolve(root, 'apps/mobile/lib/features/support/support_stickers.generated.dart'),
};
const pngDirectory = resolve(root, 'apps/mobile/assets/images/support_stickers');
const renderedFromFile = resolve(pngDirectory, 'rendered-from.json');
const pngSize = 360;
const allowedElements = new Set(['svg', 'g', 'path', 'rect', 'circle', 'ellipse']);
const svgStart = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 120" width="120" height="120">';

const requireValue = (condition, message) => { if (!condition) throw new Error(message); };
export const sha256 = (text) => createHash('sha256').update(text, 'utf8').digest('hex');
// One line, so the generated sources stay small and diffable.
export const compactSvg = (svg) => svg.replace(/\r?\n\s*/g, '').trim();

/** Checks the sticker list and that each artwork is plain solid shapes. */
export function validateSupportStickers(manifest, svgs) {
  requireValue(manifest?.version === 1, 'Expected version 1 sticker list');
  requireValue(Array.isArray(manifest.stickers) && manifest.stickers.length >= 1 && manifest.stickers.length <= 24,
    'Expected 1 to 24 stickers');
  requireValue(new Set(manifest.stickers).size === manifest.stickers.length, 'Duplicate sticker id');
  for (const id of manifest.stickers) {
    requireValue(typeof id === 'string' && /^[a-z]{2,16}$/.test(id), `Invalid sticker id: ${id}`);
    const svg = svgs[id];
    requireValue(typeof svg === 'string', `${id}: missing shared/support-stickers/${id}.svg`);
    const compact = compactSvg(svg);
    requireValue(compact.startsWith(svgStart) && compact.endsWith('</svg>'), `${id}: must start with ${svgStart}`);
    requireValue(compact.length <= 8192, `${id}: artwork is too large`);
    // Solid shapes only: no lines, text, pictures, links, styles or scripts.
    requireValue(!/stroke|<text|<image|href|url\(|<style|style=|<script|<foreignObject|\son[a-z]+=|<!|&/i.test(compact),
      `${id}: only filled shapes are allowed`);
    for (const [, name] of compact.matchAll(/<\/?([a-zA-Z]+)/g)) {
      requireValue(allowedElements.has(name), `${id}: element <${name}> is not allowed`);
    }
  }
  return manifest;
}

export function generateSupportStickerTypeScript(manifest, svgs) {
  const ids = manifest.stickers;
  return `// Generated from shared/support-stickers.json and shared/support-stickers/*.svg
// by scripts/generate-support-stickers.mjs. Do not edit.
export const supportStickerIds = [${ids.map((id) => `'${id}'`).join(', ')}] as const;
export type SupportStickerId = typeof supportStickerIds[number];
export const isSupportStickerId = (value: unknown): value is SupportStickerId =>
  typeof value === 'string' && (supportStickerIds as readonly string[]).includes(value);
// Each sticker's artwork, shown by the admin console.
export const supportStickerSvgs: Record<SupportStickerId, string> = {
${ids.map((id) => `  ${id}: ${JSON.stringify(compactSvg(svgs[id]))}`).join(',\n')}
};
`;
}

export function generateSupportStickerDart(manifest, svgs) {
  const ids = manifest.stickers;
  return `// Generated from shared/support-stickers.json and shared/support-stickers/*.svg
// by scripts/generate-support-stickers.mjs. Do not edit.

/// The support chat stickers in picker order.
const supportStickerIds = <String>[${ids.map((id) => `'${id}'`).join(', ')}];

/// SHA-256 of each sticker's SVG, matched against
/// assets/images/support_stickers/rendered-from.json by the tests.
const supportStickerSourceHashes = <String, String>{
${ids.map((id) => `  '${id}': '${sha256(compactSvg(svgs[id]))}',`).join('\n')}
};

String supportStickerAsset(String id) => 'assets/images/support_stickers/$id.png';
`;
}

const readSources = async () => {
  const manifest = JSON.parse(await readFile(manifestFile, 'utf8'));
  const svgs = {};
  for (const id of Array.isArray(manifest.stickers) ? manifest.stickers : []) {
    try { svgs[id] = await readFile(resolve(artDirectory, `${id}.svg`), 'utf8'); } catch { /* reported by validate */ }
  }
  return { manifest: validateSupportStickers(manifest, svgs), svgs };
};

const renderPngs = async (manifest, svgs) => {
  const require = createRequire(resolve(root, 'apps/api/package.json'));
  const { chromium } = require('@playwright/test');
  // SUPPORT_STICKER_CHROMIUM may name another installed Chromium when
  // Playwright's own build is not downloaded.
  const executablePath = process.env.SUPPORT_STICKER_CHROMIUM || undefined;
  const browser = await chromium.launch(executablePath ? { executablePath } : {});
  try {
    const page = await browser.newPage({ viewport: { width: pngSize, height: pngSize }, deviceScaleFactor: 1 });
    await mkdir(pngDirectory, { recursive: true });
    const renderedFrom = {};
    for (const id of manifest.stickers) {
      const svg = compactSvg(svgs[id]).replace('width="120" height="120"', `width="${pngSize}" height="${pngSize}"`);
      await page.setContent(`<!doctype html><html><body style="margin:0;background:transparent">${svg}</body></html>`);
      await writeFile(resolve(pngDirectory, `${id}.png`), await page.locator('svg').screenshot({ omitBackground: true }));
      renderedFrom[id] = sha256(compactSvg(svgs[id]));
    }
    await writeFile(renderedFromFile, `${JSON.stringify(renderedFrom, null, 2)}\n`);
  } finally {
    await browser.close();
  }
};

export async function runSupportStickerGenerator({ check = false, render = false } = {}) {
  const { manifest, svgs } = await readSources();
  const outputs = { api: generateSupportStickerTypeScript(manifest, svgs), mobile: generateSupportStickerDart(manifest, svgs) };
  if (check) {
    const stale = [];
    for (const [name, file] of Object.entries(generatedFiles)) {
      let current = '';
      try { current = (await readFile(file, 'utf8')).replace(/\r\n/g, '\n'); } catch { /* missing counts as stale */ }
      if (current !== outputs[name]) stale.push(file);
    }
    let renderedFrom = {};
    try { renderedFrom = JSON.parse(await readFile(renderedFromFile, 'utf8')); } catch { /* missing counts as stale */ }
    for (const id of manifest.stickers) {
      if (renderedFrom[id] !== sha256(compactSvg(svgs[id]))) stale.push(`${id}.png (run with --render)`);
    }
    if (stale.length) throw new Error(`Support stickers are stale:\n${stale.join('\n')}`);
    return;
  }
  for (const [name, file] of Object.entries(generatedFiles)) await writeFile(file, outputs[name]);
  if (render) await renderPngs(manifest, svgs);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  runSupportStickerGenerator({ check: process.argv.includes('--check'), render: process.argv.includes('--render') })
    .catch((error) => { console.error(error.message); process.exitCode = 1; });
}
