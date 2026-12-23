import { readFile } from 'node:fs/promises';

import request from 'supertest';
import { describe, expect, it } from 'vitest';

import {
  buildLegalDocuments,
  generatedModulePath,
  renderGeneratedModule
} from '../../../scripts/legalPagesSource.js';
import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { isReservedLinkInBioSlug } from '../linkInBio/linkInBioSlugPolicy.js';
import { legalDocumentPages } from './legalDocuments.generated.js';
import { isLegalPagePath } from './legalPages.js';

const pages = [
  { path: '/privacy', lang: 'th', title: 'นโยบายความเป็นส่วนตัวของ PostDee', switchTo: '/privacy/en' },
  { path: '/privacy/en', lang: 'en', title: 'PostDee Privacy Policy', switchTo: '/privacy' },
  { path: '/terms', lang: 'th', title: 'ข้อกำหนดการใช้บริการ PostDee', switchTo: '/terms/en' },
  { path: '/terms/en', lang: 'en', title: 'PostDee Terms of Service', switchTo: '/terms' }
] as const;

describe('public legal pages', () => {
  it('stays in step with the Markdown in docs/', async () => {
    // Run `npm run legal:generate` after editing the Privacy Policy or Terms.
    const expected = renderGeneratedModule(await buildLegalDocuments());
    const committed = (await readFile(generatedModulePath, 'utf8')).replace(/\r\n/g, '\n');
    expect(committed).toBe(expected);
    expect(legalDocumentPages.map((page) => page.path)).toEqual(pages.map((page) => page.path));
  });

  it('serves each document without signing in, with its language and a switch to the other one', async () => {
    const app = createApp({
      config: readServerConfig({ AUTH_PROVIDER: 'firebase', FIREBASE_PROJECT_ID: 'postdee-test' })
    });
    for (const page of pages) {
      const response = await request(app).get(page.path).expect(200);
      expect(response.headers['content-type'], page.path).toMatch(/^text\/html/);
      expect(response.text, page.path).toContain(`<html lang="${page.lang}">`);
      expect(response.text, page.path).toContain(`<title>${page.title}</title>`);
      expect(response.text, page.path).toContain(`<h1>${page.title}</h1>`);
      expect(response.text, page.path).toContain(`<nav><a href="${page.switchTo}"`);
      // The PostDee name and a line under the document lead to the website.
      expect(response.text, page.path).toContain('<header><a class="brand" href="https://postdee.app/">PostDee</a><nav>');
      expect(response.text, page.path).toContain(`<footer><a href="https://postdee.app/">${page.lang === 'th'
        ? 'กลับไปหน้าแรกของ PostDee' : 'Back to the PostDee home page'}</a></footer>`);
      expect(response.text, page.path).toContain('postdee.support@gmail.com');
      expect(response.text, page.path).not.toMatch(/PLACEHOLDER|TODO|\.md"/);
    }
  });

  it('publishes the final header: effective date, version, provider address and link targets', async () => {
    const app = createApp();
    const thai = await request(app).get('/privacy').expect(200);
    expect(thai.text).toContain('วันที่มีผล: <strong>24 ธันวาคม 2026</strong>');
    expect(thai.text).toContain('เวอร์ชัน: <strong>1.5</strong>');
    expect(thai.text).toContain('เขตคันนายาว กรุงเทพมหานคร 10230');
    expect(thai.text).not.toContain('ร่าง 0.');
    expect(thai.text).toContain('<a href="/terms">ข้อกำหนดการใช้บริการ</a>');
    expect(thai.text).toContain('<a href="/privacy/en">Privacy Policy</a>');

    const thaiTerms = await request(app).get('/terms').expect(200);
    expect(thaiTerms.text).toContain('วันที่มีผล: <strong>24 ธันวาคม 2026</strong>');
    expect(thaiTerms.text).toContain('เวอร์ชัน: <strong>1.5</strong>');

    const english = await request(app).get('/terms/en').expect(200);
    expect(english.text).toContain('Effective date: <strong>24 December 2026</strong>');
    expect(english.text).toContain('Version: <strong>1.5</strong>');
    expect(english.text).toContain('Khan Na Yao, Bangkok 10230, Thailand');
    expect(english.text).not.toMatch(/Draft 0\./);
    expect(english.text).toContain('<a href="/privacy/en">Privacy Policy</a>');
  });

  it('version 1.1: one contact address, deletion on, public deletion page link', async () => {
    // Every document uses the Khan Na Yao address that Google Play shows, says
    // deletion is available, and links the deletion page on postdee.link.
    for (const page of legalDocumentPages) {
      expect(page.html, page.path).not.toMatch(/บางเขน|Bang Khen|10220/);
      expect(page.html, page.path).not.toContain('onrender.com');
      expect(page.html, page.path).not.toMatch(/ชั่วคราวจนกว่า|temporarily turned off/);
      expect(page.html, page.path).toContain('https://postdee.link/account-deletion');
      expect(page.html.match(/10230/g)?.length ?? 0, page.path).toBeGreaterThanOrEqual(2);
    }
  });

  it('privacy 1.2: the chat helper is called น้องดี in Thai and Dee in English', async () => {
    // Owner decision 2026-12-09: the helper's member-facing name replaces Dot.
    const app = createApp();
    const thai = await request(app).get('/privacy').expect(200);
    expect(thai.text).toContain('ผู้ช่วยตอบแชตอัตโนมัติ (น้องดี)');
    expect(thai.text).toContain('วันที่มีผล: <strong>24 ธันวาคม 2026</strong>');
    expect(thai.text).not.toMatch(/\bDot\)/);
    const english = await request(app).get('/privacy/en').expect(200);
    expect(english.text).toContain('automatic chat helper (Dee, called น้องดี in Thai)');
    expect(english.text).toContain('Version: <strong>1.5</strong>');
  });

  it('privacy 1.4: TikTok ad measurement in the Android app is disclosed in both languages', async () => {
    // Owner decision 2026-12-10: the Android app may send app events and the
    // advertising ID to TikTok to measure PostDee's own ads, only after
    // sign-in and the 18+ confirmation.
    const app = createApp();
    const thai = await request(app).get('/privacy').expect(200);
    expect(thai.text).toContain('TikTok ในฐานะแพลตฟอร์มโฆษณาที่ PostDee ลงโฆษณา');
    expect(thai.text).toContain('ในฐานะผู้ควบคุมข้อมูลของตนเอง');
    expect(thai.text).toContain('รหัสโฆษณาของอุปกรณ์ Android');
    expect(thai.text).toContain('เริ่มทำงานหลังผู้ใช้เข้าสู่ระบบและยืนยันเกณฑ์อายุแล้วเท่านั้น');
    expect(thai.text).toContain('สหรัฐอเมริกา สิงคโปร์');
    expect(thai.text).toContain('<strong>ฉบับ 1.4 (มีผล 11 ธันวาคม 2026):</strong>');
    expect(thai.text).toContain('PostDee ไม่ขายข้อมูลส่วนบุคคลของคุณ');
    const english = await request(app).get('/privacy/en').expect(200);
    expect(english.text).toContain('TikTok, as the advertising platform where PostDee runs ads');
    expect(english.text).toContain('as its own data controller');
    expect(english.text).toContain("the Android device&#39;s advertising ID");
    expect(english.text).toContain('starts only after a user has signed in and confirmed the age requirement');
    expect(english.text).toContain('the United States, Singapore');
    expect(english.text).toContain('<strong>Version 1.4 (effective 11 December 2026):</strong>');
    expect(english.text).toContain('PostDee does not sell your personal data');
    for (const page of [thai, english]) {
      // Customer text names TikTok, never the measurement SDK or its host.
      expect(page.text).not.toMatch(/JitPack|tiktok-business|com\.github\.tiktok/i);
    }
  });

  it('version 1.5: every post is public, and the old private and draft choices stay out', async () => {
    // Owner decision 2026-12-15. Installed older apps may still send the old
    // choices, so they may appear only in a sentence that says so.
    const app = createApp();
    const read = async (path: string) => (await request(app).get(path).expect(200)).text;
    const [terms, termsEn, privacy, privacyEn] = await Promise.all(
      ['/terms', '/terms/en', '/privacy', '/privacy/en'].map(read)
    );

    expect(terms).toContain('เผยแพร่แบบสาธารณะทุกช่องทาง');
    expect(terms).toContain('แพ็กเกจฟรี คุณเลือกเองทุกโพสต์ว่าใครดูได้');
    // memberPostingProvider.ts: BASIC keeps the paid connection for a while.
    expect(terms).toContain('ยกเว้นหลังแพ็กเกจที่ชำระเงินสิ้นสุด');
    expect(termsEn).toContain('The exception is after a paid plan ends');
    expect(terms).toContain('ในช่วงที่โพสต์ตรงปิดอยู่ แอปจะส่งคลิปเป็นร่างเข้า TikTok แทน');
    expect(terms).not.toMatch(/Private\/Unlisted|เผยแพร่หรือเก็บเป็นร่าง|เลือกส่งเป็นร่าง/);
    expect(termsEn).toContain('published publicly on every channel');
    expect(termsEn).toContain('On the free plan you choose for every post who can see it');
    expect(termsEn).toContain('While Direct post is turned off, the app sends the clip to TikTok as a draft instead');
    expect(termsEn).not.toMatch(/Private, Unlisted or Public|published, or saved as a draft|you choose <strong>Send as draft/);

    expect(privacy).not.toMatch(/สาธารณะ ส่วนตัว|การมองเห็น\/ร่าง|<strong>เก็บเป็นร่างบนเพจ/);
    expect(privacy.match(/สำหรับโพสต์ที่ส่งจากแอปเวอร์ชันเก่า|มีเฉพาะโพสต์จากแอปเวอร์ชันเก่า/g)).toHaveLength(2);
    expect(privacyEn).not.toMatch(/public, private|visibility\/draft|<strong>Save as Page draft/);
    expect(privacyEn.match(/for posts (?:sent )?from older versions of the app/g)).toHaveLength(2);
  });

  it('terms 1.4: scheduling ahead is 10 days on Starter, 15 on Pro and 30 on Business', async () => {
    // Owner decision 2026-12-09 (14 and 30 days before).
    const app = createApp();
    const thai = await request(app).get('/terms').expect(200);
    expect(thai.text).toContain('ไม่เกิน 10 วันสำหรับแพ็กเกจ Starter, 15 วันสำหรับ Pro หรือ 30 วันสำหรับ Business');
    expect(thai.text).not.toContain('ไม่เกิน 14 วันสำหรับแพ็กเกจ Starter');
    const english = await request(app).get('/terms/en').expect(200);
    expect(english.text).toContain('no more than 10 days ahead for the Starter plan, 15 days ahead for Pro, or 30 days ahead for Business');
    expect(english.text).not.toContain('no more than 14 days ahead');
  });

  it('terms 1.3: the in-app support chat is for paid plans and the free plan emails the team', async () => {
    // Owner decision 2026-12-09.
    const app = createApp();
    const thai = await request(app).get('/terms').expect(200);
    expect(thai.text).toContain('ส่งข้อความในแชตได้เฉพาะแพ็กเกจที่ชำระเงิน แพ็กเกจฟรีติดต่อทีมงานทางอีเมล');
    const english = await request(app).get('/terms/en').expect(200);
    expect(english.text).toContain('sending messages in the chat is part of the paid plans; on the free plan, contact the team by email');
  });

  it('terms 1.2: Business has a monthly post limit and extra account sets are capped per plan', async () => {
    // Owner decision 2026-12-09: Business 700 post credits a month, Pro may buy
    // 1 more set, Business 5, Starter and Basic none.
    const app = createApp();
    const thai = await request(app).get('/terms').expect(200);
    expect(thai.text).not.toContain('แพ็กเกจที่โพสต์ได้ไม่จำกัด');
    expect(thai.text).not.toContain('รวมได้สูงสุด 10 ชุด');
    expect(thai.text).toContain('Business ซื้อเพิ่มได้สูงสุด 5 ชุด');

    const english = await request(app).get('/terms/en').expect(200);
    expect(english.text).not.toContain('A plan with unlimited posts');
    expect(english.text).not.toContain('up to 10 sets in total');
    expect(english.text).toContain('members on the Business plan up to 5 more');
  });

  it('names provider categories, not the outside providers PostDee runs on', async () => {
    // Owner decision 2026-11-13, same rule as the account deletion page.
    const providerName =
      /\b(Firebase|PostPeer|PostProxy|RevenueCat|Cloudflare|R2|Render|Sentry|Gemini|OpenAI|ElevenLabs)\b/gi;
    for (const page of legalDocumentPages) {
      expect(page.html.match(providerName) ?? [], page.path).toEqual([]);
    }
  });

  it('locks each page down with a fresh nonce-only style policy and no scripts', async () => {
    const app = createApp();
    const first = await request(app).get('/privacy').expect(200);
    const second = await request(app).get('/privacy').expect(200);
    const policy = first.headers['content-security-policy'];
    expect(policy).toContain("default-src 'none'");
    expect(policy).toContain("script-src 'none'");
    expect(policy).toContain("form-action 'none'");
    const nonce = /style-src 'nonce-([^']+)'/.exec(policy)?.[1];
    expect(nonce).toBeTruthy();
    expect(first.text).toContain(`<style nonce="${nonce}">`);
    expect(first.text).not.toContain('<script');
    expect(first.headers['cache-control']).toBe('public, max-age=300');
    expect(second.headers['content-security-policy']).not.toBe(policy);
  });

  it('answers on the short-link host, whose store names can never take these paths', async () => {
    const app = createApp({
      config: readServerConfig({ PUBLIC_STORE_LINK_BASE_URL: 'https://postdee.link' })
    });
    for (const path of ['/privacy', '/privacy/', '/privacy/en', '/terms', '/terms/en/']) {
      const response = await request(app).get(path).set('Host', 'postdee.link').expect(200);
      expect(response.text, path).toContain('PostDee');
    }
    await request(app).head('/terms').set('Host', 'postdee.link').expect(200);
    await request(app).get('/privacy/th').set('Host', 'postdee.link').expect(404);
    await request(app).post('/privacy').set('Host', 'postdee.link').expect(404);
    expect(isReservedLinkInBioSlug('privacy')).toBe(true);
    expect(isReservedLinkInBioSlug('terms')).toBe(true);
    expect(isLegalPagePath('/privacy/en/')).toBe(true);
    expect(isLegalPagePath('/privacy-shop')).toBe(false);
  });
});
