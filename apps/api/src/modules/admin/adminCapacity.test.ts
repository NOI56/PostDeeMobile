import { describe, expect, it } from 'vitest';
import { capacityCheckTitle, capacityHealthChecks, capacityPlanRows, capacitySettingsChanges } from './adminCapacity.js';
import { cloneCapacitySettings, defaultCapacitySettings } from '../capacity/capacitySettings.js';
import type { CapacityCheck } from '../capacity/capacityReport.js';

const check = (change: Partial<CapacityCheck>): CapacityCheck => ({ id: 'x', kind: 'POSTS', platform: null, provider: null, plan: null, value: 0,
  attempts: null, watchAt: null, problemAt: null, level: 'WATCH', lastSentLevel: null, lastSentAt: null, ...change });

describe('capacity page helpers', () => {
  it('builds one row per paid plan with the overshoot only above a cap', () => {
    const settings = cloneCapacitySettings(defaultCapacitySettings);
    settings.sales.STARTER = { mode: 'CAPPED', cap: 5 }; settings.sales.PRO = { mode: 'CLOSED', cap: null };
    expect(capacityPlanRows(settings, { paying: { STARTER: 7, PRO: 9, BUSINESS: 0 }, trials: { STARTER: 1, PRO: 0, BUSINESS: 2 } })).toEqual([
      { plan: 'STARTER', mode: 'CAPPED', cap: 5, paying: 7, trials: 1, overshoot: 2 },
      { plan: 'PRO', mode: 'CLOSED', cap: null, paying: 9, trials: 0, overshoot: 0 },
      { plan: 'BUSINESS', mode: 'OPEN', cap: null, paying: 0, trials: 2, overshoot: 0 }]);
  });

  it('lists every changed leaf as a dotted path in settings order', () => {
    const after = cloneCapacitySettings(defaultCapacitySettings);
    after.alerts.failures.problemPercent = 30; after.sales.BUSINESS = { mode: 'CAPPED', cap: 3 }; after.alerts.freeCredits.monthlyCredits = 100;
    expect(capacitySettingsChanges(defaultCapacitySettings, after)).toEqual([
      { field: 'sales.BUSINESS.mode', from: 'OPEN', to: 'CAPPED' }, { field: 'sales.BUSINESS.cap', from: null, to: 3 },
      { field: 'alerts.freeCredits.monthlyCredits', from: 20, to: 100 }, { field: 'alerts.failures.problemPercent', from: 25, to: 30 }]);
    expect(capacitySettingsChanges(defaultCapacitySettings, cloneCapacitySettings(defaultCapacitySettings))).toEqual([]);
  });

  it('names every kind of check in Thai without provider names', () => {
    const titles = [check({ platform: 'YOUTUBE_SHORTS', provider: 'PAID' }), check({ platform: 'YOUTUBE_SHORTS', provider: 'FREE' }),
      check({ platform: 'THREADS' }), check({ kind: 'FREE_CREDITS', provider: 'FREE' }), check({ kind: 'FAILURES', platform: 'INSTAGRAM_REELS', attempts: 40 }),
      check({ kind: 'LIMIT_FAILURE', platform: 'TIKTOK' }), check({ kind: 'PLAN_CAP', plan: 'BUSINESS' })].map(capacityCheckTitle);
    expect(titles).toEqual(['โพสต์ YouTube Shorts ผ่านผู้ให้บริการโพสต์ของลูกค้าเสียเงิน ใน 24 ชั่วโมง',
      'โพสต์ YouTube Shorts ผ่านผู้ให้บริการโพสต์ของสมาชิกฟรี ใน 24 ชั่วโมง', 'โพสต์ Threads ใน 24 ชั่วโมง',
      'เครดิตของผู้ให้บริการโพสต์ของสมาชิกฟรีที่ใช้เดือนนี้ (UTC)', 'ส่งไม่สำเร็จบน Instagram Reels ใน 24 ชั่วโมง',
      'ส่งไม่สำเร็จเพราะติดโควตาหรือจำกัดจำนวนบน TikTok', 'สมาชิกที่จ่ายเงินแพ็กเกจ Business เทียบกับจำนวนสูงสุดที่ตั้งไว้']);
  });

  it('turns only WATCH and PROBLEM checks into health rows', () => {
    const rows = capacityHealthChecks({ checkedAt: '2026-12-04T08:00:00.000Z', windowHours: 24, checks: [
      check({ id: 'posts:TIKTOK', platform: 'TIKTOK', level: 'OK', value: 5, watchAt: 1000, problemAt: 3000 }),
      check({ id: 'failures:TIKTOK', kind: 'FAILURES', platform: 'TIKTOK', level: 'PROBLEM', value: 31, attempts: 100, watchAt: 10, problemAt: 30 }),
      check({ id: 'limitFailure:THREADS', kind: 'LIMIT_FAILURE', platform: 'THREADS', level: 'WATCH', value: 1, watchAt: 1 }),
      check({ id: 'credits:FREE', kind: 'FREE_CREDITS', provider: 'FREE', level: 'PROBLEM', value: 20, watchAt: 16, problemAt: 20 })] });
    expect(rows.map(row => [row.id, row.level, row.value])).toEqual([
      ['capacity:failures:TIKTOK', 'PROBLEM', 'ไม่สำเร็จ 31 จาก 100 ครั้ง'],
      ['capacity:limitFailure:THREADS', 'WATCH', '1 ครั้ง'],
      ['capacity:credits:FREE', 'PROBLEM', '20 เครดิต (ควรดูที่ 16 · มีปัญหาที่ 20)']]);
    for (const row of rows) {
      expect(row.items).toEqual([]);
      expect(`${row.title} ${row.value} ${row.detail}`).not.toMatch(/PostProxy|PostPeer|undefined|null|NaN/);
    }
  });
});
