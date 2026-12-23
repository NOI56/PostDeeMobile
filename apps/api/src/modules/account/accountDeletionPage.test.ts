import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';

describe('public account deletion page', () => {
  it('serves the deletion request steps without signing in', async () => {
    const app = createApp({
      config: readServerConfig({
        AUTH_PROVIDER: 'firebase',
        FIREBASE_PROJECT_ID: 'postdee-test'
      })
    });

    const response = await request(app).get('/account-deletion').expect(200);

    expect(response.headers['content-type']).toMatch(/^text\/html/);
    expect(response.text).toContain('<html lang="th">');
    expect(response.text).toContain('PostDee');
    // In-app path uses the current Account tab and dialog labels.
    expect(response.text).toContain('บัญชี');
    expect(response.text).toContain('ลบบัญชีถาวร');
    // Web path works without reinstalling the app.
    expect(response.text).toContain('postdee.support@gmail.com');
    expect(response.text).toContain('href="mailto:postdee.support@gmail.com?subject=');
    expect(response.text).toContain('ข้อมูลที่ถูกลบ');
    expect(response.text).toContain('ข้อมูลที่อาจเก็บไว้');
    expect(response.text).toContain('30 วัน');
    expect(response.text).toContain('Delete your PostDee account');
  });

  it('describes provider categories in both languages without naming providers', async () => {
    // Owner decision 2026-11-13: customer-facing text names provider
    // categories, not the outside providers or products PostDee runs on.
    const response = await request(createApp()).get('/account-deletion').expect(200);
    const providerName =
      /\b(Firebase|PostPeer|PostProxy|RevenueCat|Cloudflare|R2|Render|Sentry|Gemini|OpenAI|ElevenLabs)\b/gi;
    const english = response.text.slice(response.text.indexOf('<section lang="en">'));
    const thai = response.text.slice(0, response.text.indexOf('<section lang="en">'));

    expect(english).toContain('<h2>Delete your PostDee account</h2>');
    expect(thai.match(providerName) ?? []).toEqual([]);
    expect(english.match(providerName) ?? []).toEqual([]);

    // Each category is still disclosed, and the stores stay named.
    expect(thai).toContain('บัญชีและการเข้าสู่ระบบ PostDee (ระบบเข้าสู่ระบบซึ่งเป็นบริการของ Google)');
    expect(thai).toContain(
      'ลบโปรไฟล์ของคุณที่ผู้ให้บริการเชื่อมต่อและส่งโพสต์ไปยังแพลตฟอร์มโซเชียล'
    );
    expect(thai).toContain(
      'Google Play, App Store และผู้ให้บริการจัดการสถานะสมาชิกและการซื้อ'
    );
    expect(english).toContain(
      'our provider that connects accounts and sends posts to social platforms'
    );
    expect(english).toContain(
      'Google Play, the App Store and\nour provider that manages membership status and purchases under their policies'
    );
  });

  it('discloses the kept phone number code and uses the app name for Store link', async () => {
    // Privacy Policy 1.1, sections 2 and 8: a one-way code of a verified phone
    // number outlives the account so free welcome credits are claimed once.
    const response = await request(createApp()).get('/account-deletion').expect(200);
    const english = response.text.slice(response.text.indexOf('<section lang="en">'));
    const thai = response.text.slice(0, response.text.indexOf('<section lang="en">'));

    expect(thai).toContain('รหัสทางเดียวของเบอร์โทรที่ยืนยันแล้ว');
    expect(thai).toContain('เพื่อให้เบอร์หนึ่งรับเครดิตฟรีได้ครั้งเดียว');
    expect(english).toContain('a one-way code made from that number (not the number itself)');
    // One name per language (2026-12-08): ลิงก์ร้าน in Thai, Store link in English.
    expect(thai).toContain('<li>ลิงก์ร้านและรูปภาพที่ใส่ไว้</li>');
    expect(thai).toContain('ชื่อลิงก์ร้านเดิม');
    expect(thai).not.toMatch(/หน้าลิงก์ร้าน|ลิงก์ร้านค้า|หน้าเว็บร้านค้า/);
    expect(english).toContain('Store link page and images');
    expect(english).toContain('your old Store link name');
    expect(response.text).not.toContain('Link in Bio');
  });

  it('says deletion evidence is kept for at most 3 years, as the Privacy Policy does', async () => {
    const response = await request(createApp()).get('/account-deletion').expect(200);
    const [thai, english] = response.text.split('<section lang="en">');

    expect(thai).toContain('เก็บไม่เกิน 3 ปีหลังการลบ');
    expect(thai).not.toContain('เก็บไว้ต่อไป');
    expect(english).toContain('kept for no longer than 3 years after the deletion');
  });

  it('locks the page down with a nonce-only style policy and no scripts', async () => {
    const response = await request(createApp()).get('/account-deletion').expect(200);

    const policy = response.headers['content-security-policy'];
    expect(policy).toContain("default-src 'none'");
    expect(policy).toContain("script-src 'none'");
    expect(policy).toContain("form-action 'none'");
    const nonce = /style-src 'nonce-([^']+)'/.exec(policy)?.[1];
    expect(nonce).toBeTruthy();
    expect(response.text).toContain(`<style nonce="${nonce}">`);
    expect(response.text).not.toContain('<script');
    expect(response.headers['cache-control']).toBe('public, max-age=300');
  });

  it('uses a fresh style nonce for every response', async () => {
    const app = createApp();
    const first = await request(app).get('/account-deletion').expect(200);
    const second = await request(app).get('/account-deletion').expect(200);

    expect(first.headers['content-security-policy'])
      .not.toBe(second.headers['content-security-policy']);
  });
});
