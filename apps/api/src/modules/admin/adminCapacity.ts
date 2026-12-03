// The admin "capacity and sales" page, pure parts: the plan rows (mode, cap,
// paying members, admin trials, overshoot), the list of changed fields an
// owner's save is logged with, and the capacity checks as Thai health page
// rows. Routes live in adminCapacityRoutes.ts; the checks themselves are built
// in modules/capacity.
import { salesPlans, type CapacitySettings, type PlanSalesMode, type SalesPlan } from '../capacity/capacitySettings.js';
import type { SalesCounts } from '../capacity/planSales.js';
import type { CapacityCheck, CapacityReport } from '../capacity/capacityReport.js';
import { healthPlatformLabel, healthPlatforms, type HealthCheck, type HealthPlatform } from './adminHealth.js';

export type CapacityPlanRow = { plan: SalesPlan; mode: PlanSalesMode; cap: number | null; paying: number; trials: number;
  /** Paying members above the cap; 0 unless the plan is capped. */
  overshoot: number };

export const capacityPlanRows = (settings: CapacitySettings, counts: SalesCounts): CapacityPlanRow[] =>
  salesPlans.map(plan => {
    const { mode, cap } = settings.sales[plan];
    const paying = counts.paying[plan];
    return { plan, mode, cap, paying, trials: counts.trials[plan],
      overshoot: mode === 'CAPPED' && cap !== null ? Math.max(0, paying - cap) : 0 };
  });

export type CapacitySettingsChange = { field: string; from: unknown; to: unknown };
const isRecord = (value: unknown): value is Record<string, unknown> => !!value && typeof value === 'object' && !Array.isArray(value);
/** Every leaf that differs, as a dotted path in the order of the saved settings ("sales.PRO.mode", "alerts.youtubePaid.watch"). */
export const capacitySettingsChanges = (before: CapacitySettings, after: CapacitySettings): CapacitySettingsChange[] => {
  const changes: CapacitySettingsChange[] = [];
  const walk = (from: unknown, to: unknown, path: string) => {
    if (isRecord(to)) {
      for (const key of Object.keys(to)) walk(isRecord(from) ? from[key] : undefined, to[key], path ? `${path}.${key}` : key);
      return;
    }
    if (from !== to) changes.push({ field: path, from: from ?? null, to });
  };
  walk(before, after, '');
  return changes;
};

// ---- Health page rows
const platformName = (platform: string | null) =>
  platform && (healthPlatforms as readonly string[]).includes(platform) ? healthPlatformLabel(platform as HealthPlatform) : 'ช่องทางอื่น';
const planNames: Record<SalesPlan, string> = { STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
const count = (value: number | null) => value === null ? '—' : new Intl.NumberFormat('th-TH').format(value);
const PAID = 'ผู้ให้บริการโพสต์ของลูกค้าเสียเงิน';
const FREE = 'ผู้ให้บริการโพสต์ของสมาชิกฟรี';
const PAGE = 'ดูตัวเลขทั้งหมดได้ที่หน้า "ความจุและการขาย"';

/** The Thai name of a capacity check (the capacity page has the same names in web/admin-capacity.js). */
export const capacityCheckTitle = (check: CapacityCheck): string => {
  const channel = platformName(check.platform);
  switch (check.kind) {
    case 'POSTS':
      return check.provider === 'PAID' ? `โพสต์ ${channel} ผ่าน${PAID} ใน 24 ชั่วโมง`
        : check.provider === 'FREE' ? `โพสต์ ${channel} ผ่าน${FREE} ใน 24 ชั่วโมง` : `โพสต์ ${channel} ใน 24 ชั่วโมง`;
    case 'FREE_CREDITS': return `เครดิตของ${FREE}ที่ใช้เดือนนี้ (UTC)`;
    case 'FAILURES': return `ส่งไม่สำเร็จบน ${channel} ใน 24 ชั่วโมง`;
    case 'LIMIT_FAILURE': return `ส่งไม่สำเร็จเพราะติดโควตาหรือจำกัดจำนวนบน ${channel}`;
    case 'PLAN_CAP': return `สมาชิกที่จ่ายเงินแพ็กเกจ ${check.plan ? planNames[check.plan] : 'อื่น'} เทียบกับจำนวนสูงสุดที่ตั้งไว้`;
    default: return 'ตัวเลขความจุ';
  }
};

const capacityValue = (check: CapacityCheck): string => {
  const levels = check.watchAt === null && check.problemAt === null ? ''
    : ` (ควรดูที่ ${count(check.watchAt)}${check.problemAt === null ? '' : ` · มีปัญหาที่ ${count(check.problemAt)}`})`;
  switch (check.kind) {
    case 'POSTS': return `${count(check.value)} โพสต์${levels}`;
    case 'FREE_CREDITS': return `${count(check.value)} เครดิต${levels}`;
    case 'FAILURES': return `ไม่สำเร็จ ${count(check.value)} จาก ${count(check.attempts)} ครั้ง`;
    case 'LIMIT_FAILURE': return `${count(check.value)} ครั้ง`;
    case 'PLAN_CAP': return `${count(check.value)} คน${levels}`;
    default: return count(check.value);
  }
};

const capacityDetail = (check: CapacityCheck): string => {
  const problem = check.level === 'PROBLEM';
  switch (check.kind) {
    case 'POSTS':
      if (check.platform === 'YOUTUBE_SHORTS' && check.provider === 'PAID') {
        return problem ? 'YouTube Shorts ของลูกค้าเสียเงินใกล้ขีดที่ผู้ให้บริการยืนยันว่ารับได้ เร่งขอเพิ่มโควตากับ Google และพิจารณาปิดหรือจำกัดการขายแพ็กเกจใหม่'
          : 'ถึงระดับที่ควรเริ่มยื่นขอเพิ่มโควตา YouTube กับ Google แล้ว';
      }
      if (check.provider === 'FREE') {
        return problem ? 'โควตาต่อวันของสมาชิกฟรีเต็มแล้ว โพสต์ของสมาชิกฟรีบนช่องทางนี้จะส่งไม่ได้จนกว่าโควตาจะเริ่มใหม่'
          : 'โควตาต่อวันของสมาชิกฟรีใกล้เต็ม โควตานี้ใช้ร่วมกันทุกคน';
      }
      return 'จำนวนโพสต์บนช่องทางนี้เพิ่มขึ้นมาก ตรวจว่าระบบส่งยังรับไหว';
    case 'FREE_CREDITS':
      return problem ? 'เครดิตของเดือนนี้หมดแล้ว สมาชิกฟรีจะโพสต์ไม่ได้จนถึงเดือนถัดไป หรือจนกว่าจะเพิ่มเครดิต'
        : 'เครดิตของเดือนนี้ใกล้หมด เมื่อหมดสมาชิกฟรีจะโพสต์ไม่ได้';
    case 'FAILURES': return 'ส่งไม่สำเร็จมากผิดปกติ ดูสาเหตุในหัวข้อ "สาเหตุที่ส่งไม่สำเร็จบ่อยที่สุดใน 24 ชั่วโมง"';
    case 'LIMIT_FAILURE': return 'มีโพสต์ที่ส่งไม่สำเร็จเพราะติดโควตาหรือถูกจำกัดจำนวนใน 24 ชั่วโมงที่ผ่านมา ตรวจรายละเอียดในหน้าโพสต์';
    case 'PLAN_CAP':
      return problem ? 'เต็มจำนวนที่ตั้งไว้แล้ว สมาชิกใหม่ซื้อแพ็กเกจนี้ไม่ได้ สมาชิกเดิมไม่กระทบ'
        : 'ใกล้เต็มจำนวนที่ตั้งไว้ เพิ่มจำนวนหรือคงไว้ตามเดิม';
    default: return '';
  }
};

/** WATCH and PROBLEM capacity checks as health page rows (id "capacity:<check id>"); OK checks are left out. */
export const capacityHealthChecks = (report: CapacityReport): HealthCheck[] =>
  report.checks.filter(check => check.level === 'WATCH' || check.level === 'PROBLEM').map(check => ({
    id: `capacity:${check.id}`, title: capacityCheckTitle(check), level: check.level, value: capacityValue(check),
    detail: `${capacityDetail(check)} ${PAGE}`.trim(), items: [] }));

/** The row the health page shows when the capacity numbers could not be read. */
export const capacityUnavailableHealthCheck = (): HealthCheck => ({ id: 'capacity:unavailable', title: 'ตัวเลขความจุและการขาย',
  level: 'WATCH', value: 'อ่านไม่ได้', detail: 'อ่านตัวเลขความจุไม่ได้ในรอบนี้ จึงไม่รู้ว่ามีอะไรใกล้เต็มหรือไม่ ถ้ายังอ่านไม่ได้ ให้ตรวจระบบ', items: [] });
