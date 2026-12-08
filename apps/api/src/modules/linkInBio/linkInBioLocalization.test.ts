import express from 'express';
import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createDefaultLinkInBioAppearance } from './linkInBioAppearance.js';
import { renderLinkInBioPage } from './linkInBioRenderer.js';
import { registerLinkInBioRoutes } from './linkInBioRoutes.js';
import { createInMemoryLinkInBioStore } from './linkInBioStore.js';

const page = {
  storeName: 'ร้านชา & Tea', slug: 'tea-shop',
  links: [{ id: 'shop', title: 'เปิดลิงก์ของร้าน', category: 'ช่องทางร้าน', url: 'https://example.com/shop' }]
};
const appearance = () => ({
  ...createDefaultLinkInBioAppearance('cards'),
  logoKey: 'profiles/owner/logo.png', coverKey: 'profiles/owner/cover.png'
});
const fixture = async (onResponseFinished?: (request: express.Request) => void) => {
  const store = createInMemoryLinkInBioStore();
  const profile = await store.publish({ ...page, userId: 'owner', appearance: appearance() });
  const app = express();
  if (onResponseFinished) {
    app.use((incoming, response, next) => {
      response.on('finish', () => onResponseFinished(incoming));
      next();
    });
  }
  registerLinkInBioRoutes(app, (_request, _response, next) => next(), store, undefined, {
    subscriptionStore: { getPlan: async () => 'STARTER', getPurchasedPlan: async () => 'STARTER' }
  });
  return { app, store, profile };
};
const expectLanguage = (html: string, language: 'th' | 'en') => {
  expect(html).toContain(`<html lang="${language}">`);
  if (language === 'th') {
    expect(html).toContain('<p class="description">เลือกช่องทางที่ต้องการได้เลย</p>');
    expect(html).toMatch(/<footer><a id="postdee-link" href="https:\/\/postdee\.app\/" target="_blank" rel="noopener">สร้างลิงก์ร้านด้วย PostDee<\/a><a id="report-link" href="mailto:[^"]+">แจ้งเนื้อหาไม่เหมาะสม<\/a><\/footer>/);
    expect(html).toContain('<span class="link-cta">เปิดลิงก์</span>');
    expect(html).toContain('alt="ภาพปกของ ร้านชา &amp; Tea"');
    expect(html).toContain('alt="โลโก้ ร้านชา &amp; Tea"');
  } else {
    expect(html).toContain('<p class="description">Choose a channel below</p>');
    expect(html).toMatch(/<footer><a id="postdee-link" href="https:\/\/postdee\.app\/" target="_blank" rel="noopener">Create your Store link with PostDee<\/a><a id="report-link" href="mailto:[^"]+">Report inappropriate content<\/a><\/footer>/);
    expect(html).toContain('<span class="link-cta">Open link</span>');
    expect(html).toContain('alt="Cover image for ร้านชา &amp; Tea"');
    expect(html).toContain('alt="Logo for ร้านชา &amp; Tea"');
  }
};
// Missing, hidden and invalid pages answer a styled page in the visitor's
// language (2026-12-08); it used to be the message alone as plain text.
const expectNotFoundPage = (result: { text: string; headers: Record<string, string> }, message: string) => {
  expect(result.headers['content-type']).toMatch(/text\/html/);
  expect(result.text).toContain(`<h1>${message}</h1>`);
  expect(result.text).toContain('<a class="home" href="https://postdee.app/">');
  const nonce = result.text.match(/<style nonce="([^"]+)"/)?.[1];
  expect(nonce).toBeTruthy();
  expect(result.headers['content-security-policy']).toContain(`style-src 'nonce-${nonce}'`);
  expect(result.headers['content-security-policy']).toContain("script-src 'none'");
};

describe('public store page language', () => {
  it.each([
    ['vi; q=0.0, *; q=1.0, en; q=0.8, th; q=0.7', 'tl', 'Hindi nakita ang Store link na ito'],
    ['VI; q=0.0, *; q=1.0, en; q=0.8, th; q=0.7', 'tl', 'Hindi nakita ang Store link na ito'],
    ['vi ; q=0.2, en ; q=0.9', 'en', 'Store link not found'],
    ['en ; q=0.2, vi ; q=0.9', 'vi', 'Không tìm thấy Link cửa hàng này'],
    ['en-US ; q=0.2, vi-VN ; q=0.9', 'vi', 'Không tìm thấy Link cửa hàng này'],
    ['vi ; q=0.8, en ; q=0.8', 'vi', 'Không tìm thấy Link cửa hàng này'],
    ['en ; q=0.8, vi ; q=0.8', 'en', 'Store link not found'],
    ['EN ; Q=0.2, VI ; Q=0.9', 'vi', 'Không tìm thấy Link cửa hàng này'],
    ['en;\tq\t=\t0.2,vi;\tq\t=\t0.9', 'vi', 'Không tìm thấy Link cửa hàng này'],
    ['fil-PH ; q=0.0,tl ; q=0.0,* ; q=1.0,en ; q=0.8,th ; q=0.7,vi ; q=0.6', 'en', 'Store link not found'],
    ['* ; q=0.2, vi ; q=0.8, en ; q=0.5', 'vi', 'Không tìm thấy Link cửa hàng này'],
    ['ja-JP, en ; q=0.5', 'ja', 'ストアリンクが見つかりません'],
    ['th ; q=0.1, ja ; q=0.9', 'ja', 'ストアリンクが見つかりません'],
    ['es-MX, en ; q=0.5', 'es', 'No se encontró este Store link'],
    ['pt-BR, es ; q=0.5', 'pt', 'Store link não encontrado'],
  ])('honors quality weights with optional header whitespace: %s', async (header, language, notFound) => {
    const { app, store } = await fixture();
    const result = await request(app).get('/p/tea-shop').set('Accept-Language', header).expect(200);
    expect(result.text).toContain(`<html lang="${language}">`);
    expect(result.text).toContain('ร้านชา &amp; Tea');
    expect(result.text).toContain('เปิดลิงก์ของร้าน');
    expect(result.headers.vary).toContain('Accept-Language');
    expect(result.headers['cache-control']).toBe('no-store');
    const nonce = result.text.match(/<style nonce="([^"]+)"/)?.[1];
    expect(nonce).toBeTruthy();
    expect(result.headers['content-security-policy']).toContain(`style-src 'nonce-${nonce}'`);
    expect(result.headers['content-security-policy']).toContain("script-src 'none'");
    await store.unpublish('owner');
    for (const path of ['/p/tea-shop', '/p/missing', '/p/-invalid']) {
      const hidden = await request(app).get(path).set('Accept-Language', header).expect(404);
      expectNotFoundPage(hidden, notFound);
      expect(hidden.text).toContain(`<html lang="${language}">`);
      expect(hidden.headers['cache-control']).toBe('no-store');
      expect(hidden.headers.vary).toContain('Accept-Language');
    }
  });

  it('preserves the incoming header after language negotiation', async () => {
    const header = 'vi; q=0.0, *; q=1.0, en; q=0.8, th; q=0.7';
    const observed: string[] = [];
    const { app } = await fixture(incoming => observed.push(incoming.get('Accept-Language') ?? ''));
    await request(app).get('/p/tea-shop').set('Accept-Language', header).expect(200);
    await request(app).get('/p/missing').set('Accept-Language', header).expect(404);
    expect(observed).toEqual([header, header]);
  });

  it.each([
    ['en;q=0,th;q=0,vi;q=0,fil;q=0,*;q=1', 'en'],
    ['en;q=0,th;q=0,vi;q=0,tl;q=0,*;q=1', 'en'],
    ['fil-PH;q=0,*;q=1,en;q=0.8,th;q=0.7,vi;q=0.6', 'en'],
    ['en;q=0,th;q=0,vi;q=0,tl-PH;q=0,*;q=1', 'en'],
    ['fil ; q=0,*;q=1,en;q=0.8,th;q=0.7,vi;q=0.6', 'en'],
    ['tl ; q=0,*;q=1,en;q=0.8,th;q=0.7,vi;q=0.6', 'en'],
    ['vi ; q=0,*;q=1,en;q=0.8,th;q=0.7', 'tl'],
    ['en;q=0,th;q=0,vi;q=0,fil;q=0,tl;q=0.7,*;q=1', 'tl'],
    ['en;q=0,th;q=0,vi;q=0,tl;q=0,fil;q=0.7,*;q=1', 'tl'],
  ])('respects explicit exclusions, regional tags and Filipino aliases: %s', async (header, language) => {
    const { app } = await fixture();
    const result = await request(app).get('/p/tea-shop').set('Accept-Language', header).expect(200);
    expect(result.text).toContain(`<html lang="${language}">`);
    const missing = await request(app).get('/p/missing').set('Accept-Language', header).expect(404);
    expectNotFoundPage(missing, language === 'tl'
      ? 'Hindi nakita ang Store link na ito' : 'Store link not found');
  });

  it.each([
    ['vi-VN,en;q=0.8', 'vi', 'Chọn một kênh bên dưới', 'Không tìm thấy Link cửa hàng này'],
    ['fil-PH,en;q=0.8', 'tl', 'Pumili ng channel sa ibaba', 'Hindi nakita ang Store link na ito'],
    ['tl-PH,vi;q=0.8', 'tl', 'Pumili ng channel sa ibaba', 'Hindi nakita ang Store link na ito'],
    ['en;q=0.7,vi-VN;q=0.9', 'vi', 'Chọn một kênh bên dưới', 'Không tìm thấy Link cửa hàng này']
  ])('localizes Vietnamese/Filipino public pages for %s without changing owner content', async (header, language, description, notFound) => {
    const { app, store } = await fixture();
    const result = await request(app).get('/p/tea-shop').set('Accept-Language', header).expect(200);
    expect(result.text).toContain(`<html lang="${language}">`);
    expect(result.text).toContain(description);
    expect(result.text).toContain('ร้านชา &amp; Tea');
    expect(result.text).toContain('เปิดลิงก์ของร้าน');
    expect(result.headers.vary).toContain('Accept-Language');
    expect(result.headers['cache-control']).toBe('no-store');
    expect(result.headers['content-security-policy']).toContain("script-src 'none'");
    await store.unpublish('owner');
    for (const path of ['/p/tea-shop', '/p/missing', '/p/-invalid']) {
      const hidden = await request(app).get(path).set('Accept-Language', header).expect(404);
      expectNotFoundPage(hidden, notFound);
    }
  });

  it.each(['th', 'en'] as const)('localizes the renderer fixed strings in %s', async (language) => {
    const { profile } = await fixture();
    expectLanguage(renderLinkInBioPage(profile, 'test-nonce', language), language);
  });

  it('defaults the optional renderer language to English', async () => {
    const { profile } = await fixture();
    expectLanguage(renderLinkInBioPage(profile, 'test-nonce'), 'en');
  });

  it.each([
    [undefined, 'en'], ['', 'en'], ['ko-KR,fr;q=0.9', 'en'],
    ['th', 'th'], ['en', 'en'], ['TH-th,en;q=0.8', 'th'], ['en-GB,th;q=0.8', 'en'],
    ['th;q=0.3,en;q=0.9', 'en'], ['en;q=0.2,th;q=0.9', 'th'],
    ['ko;q=1,th;q=0.8,en;q=0.4', 'th'], ['th;q=0,en;q=0.5', 'en'],
    ['en;q=0,th;q=0.5', 'th'], ['th,en', 'th'], ['en,th', 'en'], ['*', 'en'],
    ['en-US,th;q=0.9,en;q=0.8', 'en'], ['th-TH,en;q=0.9,th;q=0.8', 'th'],
    ['en;q=0.8,th;q=0.9,en-US', 'en'], ['th;q=0.8,en;q=0.9,th-TH', 'th'],
    ['en-US,th;q=1,en;q=0.8', 'en'], ['th-TH,en;q=1,th;q=0.8', 'th'],
    ['EN-us,th;q=0.9,EN;q=0.8', 'en'],
    ['en-US;q=0,th;q=0.6', 'th'], ['th-TH;q=0,en;q=0.6', 'en'],
    ['th;q=0,en;q=0', 'en'], ['th;q=invalid,en;q=0.5', 'en'],
    ['*;q=1,th;q=0.5', 'en'], ['en;q=0,*;q=1', 'th'], ['th;q=0,*;q=1', 'en'],
    ['ko-KR,*;q=0.9,th;q=0.5', 'en'], ['th-TH,*;q=0.5', 'th']
  ] as const)('negotiates Accept-Language %s as %s', async (header, language) => {
    const { app } = await fixture();
    const visit = request(app).get('/p/tea-shop');
    if (header !== undefined) visit.set('Accept-Language', header);
    const result = await visit.expect(200).expect('Content-Type', /html/);
    expectLanguage(result.text, language);
    expect(result.headers.vary.toLowerCase().split(/,\s*/)).toContain('accept-language');
    expect(result.headers['cache-control']).toBe('no-store');
    const nonce = result.text.match(/<style nonce="([^"]+)"/)?.[1];
    expect(nonce).toBeTruthy();
    expect(result.headers['content-security-policy']).toContain(`style-src 'nonce-${nonce}'`);
    expect(result.headers['content-security-policy']).toContain("script-src 'none'");
  });

  it.each(['th', 'en'] as const)('keeps owner content unchanged for %s visitors', async (language) => {
    const { app, store } = await fixture();
    const authored = { ...appearance(), description: 'เลือกช่องทางที่ต้องการได้เลย',
      featuredLinkId: 'shop', featuredLabel: 'โปรของร้าน' };
    await store.publish({ ...page, userId: 'owner', appearance: authored });
    const { text } = await request(app).get('/p/tea-shop').set('Accept-Language', language).expect(200);
    expect(text).toContain('<h1>ร้านชา &amp; Tea</h1>');
    expect(text).toContain('<p class="description">เลือกช่องทางที่ต้องการได้เลย</p>');
    expect(text).toContain('<li class="category">ช่องทางร้าน</li>');
    expect(text).toContain('<span>เปิดลิงก์ของร้าน</span>');
    expect(text).toContain('<span class="featured-label">โปรของร้าน</span>');
    expect(text).toContain('href="https://example.com/shop"');
    expect((await store.getForUser('owner'))?.appearance).toEqual(authored);
  });

  it.each([
    ['th', 'ไม่พบลิงก์ร้านนี้'], ['en', 'Store link not found'],
    [undefined, 'Store link not found'], ['ko-KR', 'Store link not found'],
    ['ja-JP', 'ストアリンクが見つかりません'],
    ['es-419', 'No se encontró este Store link'], ['pt-BR', 'Store link não encontrado'],
    ['th;q=0.2,en;q=0.8', 'Store link not found'],
    ['en-US,th;q=0.9,en;q=0.8', 'Store link not found'],
    ['th-TH,en;q=0.9,th;q=0.8', 'ไม่พบลิงก์ร้านนี้']
  ] as const)('localizes absent, hidden and invalid pages for %s', async (header, message) => {
    const { app, store } = await fixture();
    await store.unpublish('owner');
    for (const path of ['/p/missing', '/p/tea-shop', '/p/-invalid']) {
      const visit = request(app).get(path);
      if (header !== undefined) visit.set('Accept-Language', header);
      const result = await visit.expect(404).expect('Content-Type', /text\/html/);
      expectNotFoundPage(result, message);
      expect(result.headers.vary.toLowerCase().split(/,\s*/)).toContain('accept-language');
      expect(result.headers['cache-control']).toBe('no-store');
    }
  });
});
