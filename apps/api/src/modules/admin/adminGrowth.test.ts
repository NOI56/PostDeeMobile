import { describe, expect, it } from 'vitest';
import { computeGrowthReport, emptyGrowthSnapshot, growthReportNotes, growthSteps, growthWindow, readGrowthDays,
  type GrowthSnapshot } from './adminGrowth.js';

const asOf = new Date('2026-12-02T08:00:00.000Z'); // a Wednesday
const sample = (): GrowthSnapshot => {
  const snapshot = emptyGrowthSnapshot({ asOf, days: 30 });
  snapshot.totals = { signedUp: 12, ageConfirmed: 9, connected: 6, posted: 4, delivered: 3, paying: 2, onTrial: 1 };
  snapshot.signups = { last7: 5, previous7: 4, last30: 6, previous30: 9 };
  snapshot.active = { last24Hours: 2, last7Days: 4, last30Days: 7, tracked: 10 };
  snapshot.cohort = { signedUp: 3, ageConfirmed: 3, connected: 1, posted: 1, delivered: 0, paying: 0 };
  snapshot.series[0] = { ...snapshot.series[0], signups: 2, posts: 1, captions: 7 };
  snapshot.series[29] = { ...snapshot.series[29], signups: 1, posts: 4, deliveries: 3 };
  snapshot.weeks[7] = { ...snapshot.weeks[7], signedUp: 3, activeLast7Days: 1, posted: 2, paying: 0 };
  snapshot.plans = { BASIC: 10, STARTER: 1, PRO: 0, BUSINESS: 1 };
  snapshot.channels = [{ platform: 'TIKTOK', connections: 5, members: 4 }];
  snapshot.devices = [{ platform: null, members: 3 }];
  snapshot.languages = [{ language: 'th', members: 2 }, { language: null, members: 1 }];
  snapshot.membersWithDevice = 3;
  return snapshot;
};

describe('admin growth period', () => {
  it('defaults to 30 days and accepts only 30 or 90', () => {
    expect(readGrowthDays(undefined)).toBe(30);
    expect(readGrowthDays(30)).toBe(30);
    expect(readGrowthDays(90)).toBe(90);
    for (const value of [null, 0, 7, 60, 30.5, '30', '90', [30], { days: 30 }, true, Number.NaN]) {
      expect(() => readGrowthDays(value), JSON.stringify(value)).toThrow(expect.objectContaining({ code: 'ADMIN_FILTER_INVALID', status: 400 }));
    }
  });
});

describe('admin growth UTC calendar', () => {
  it('ends the series on the UTC day of asOf and the weeks on its Monday', () => {
    const w = growthWindow(asOf, 30);
    expect(w.seriesDays).toHaveLength(30);
    expect(w.seriesDays[0]).toBe('2026-11-03');
    expect(w.seriesDays[29]).toBe('2026-12-02');
    expect(new Set(w.seriesDays).size).toBe(30);
    expect(w.seriesFrom.toISOString()).toBe('2026-11-03T00:00:00.000Z');
    expect(w.lastDay.toISOString()).toBe('2026-12-02T00:00:00.000Z');
    expect(w.weekStarts).toEqual(['2026-10-12', '2026-10-19', '2026-10-26', '2026-11-02', '2026-11-09', '2026-11-16', '2026-11-23', '2026-11-30']);
    expect(w.weeksFrom.toISOString()).toBe('2026-10-12T00:00:00.000Z');
    expect(w.lastWeek.toISOString()).toBe('2026-11-30T00:00:00.000Z');
    expect(w.ago).toEqual({ hours24: new Date('2026-12-01T08:00:00.000Z'), days7: new Date('2026-11-25T08:00:00.000Z'),
      days14: new Date('2026-11-18T08:00:00.000Z'), days30: new Date('2026-11-02T08:00:00.000Z'), days60: new Date('2026-10-03T08:00:00.000Z') });
  });
  it('handles 90 days across a month and year boundary', () => {
    const w = growthWindow(new Date('2027-01-15T12:00:00.000Z'), 90);
    expect(w.seriesDays).toHaveLength(90);
    expect(w.seriesDays[0]).toBe('2026-10-18');
    expect(w.seriesDays.at(-1)).toBe('2027-01-15');
    expect(w.seriesDays).toContain('2026-12-31');
    expect(w.seriesDays).toContain('2027-01-01');
    expect(w.weekStarts.at(-1)).toBe('2027-01-11');
  });
  it('puts a Monday midnight in its own week and day, and Sunday night in the week before', () => {
    const monday = growthWindow(new Date('2026-11-30T00:00:00.000Z'), 30);
    expect(monday.seriesDays.at(-1)).toBe('2026-11-30');
    expect(monday.weekStarts.at(-1)).toBe('2026-11-30');
    const sunday = growthWindow(new Date('2026-11-29T23:59:59.999Z'), 30);
    expect(sunday.seriesDays.at(-1)).toBe('2026-11-29');
    expect(sunday.weekStarts.at(-1)).toBe('2026-11-23');
    expect(sunday.weekStarts[0]).toBe('2026-10-05');
  });
  it('refuses an invalid asOf', () => {
    expect(() => growthWindow(new Date('nope'), 30)).toThrow();
  });
});

describe('admin growth report arithmetic', () => {
  it('reports an empty service with zeros and null percents', () => {
    const figures = computeGrowthReport(emptyGrowthSnapshot({ asOf, days: 90 }));
    expect(figures.days).toBe(90);
    expect(figures.series).toHaveLength(90);
    expect(figures.series.every(d => d.signups === 0 && d.posts === 0 && d.deliveries === 0 && d.captions === 0)).toBe(true);
    expect(figures.seriesTotals).toEqual({ signups: 0, posts: 0, deliveries: 0, captions: 0 });
    expect(figures.seriesPeaks).toEqual({ signups: 0, posts: 0, deliveries: 0, captions: 0 });
    expect(figures.signups).toEqual({ last7: 0, previous7: 0, last30: 0, previous30: 0, change7: 0, change7Percent: null, change30: 0, change30Percent: null });
    expect(figures.active).toMatchObject({ last7DaysPercent: null, last30DaysPercent: null });
    expect(figures.funnel.map(f => f.step)).toEqual([...growthSteps]);
    expect(figures.funnel.every(f => f.cohort === 0 && f.all === 0 && f.cohortPercent === null && f.allPercent === null)).toBe(true);
    expect(figures.weeks).toHaveLength(8);
    expect(figures.weeks.every(w => w.activePercent === null && w.postedPercent === null && w.payingPercent === null)).toBe(true);
    expect(figures.plans).toEqual({ BASIC: 0, STARTER: 0, PRO: 0, BUSINESS: 0 });
    expect(figures).toMatchObject({ channels: [], devices: [], languages: [], membersWithDevice: 0 });
    expect(figures.notes).toEqual([...growthReportNotes]);
    expect(JSON.stringify(figures)).not.toMatch(/NaN|Infinity/);
  });
  it('computes changes, shares, totals, peaks and the funnel', () => {
    const snapshot = sample();
    const figures = computeGrowthReport(snapshot);
    expect(Object.keys(figures)).toEqual(['days', 'totals', 'signups', 'active', 'series', 'seriesTotals', 'seriesPeaks', 'funnel', 'weeks',
      'plans', 'channels', 'devices', 'languages', 'membersWithDevice', 'notes']);
    expect(figures.signups).toEqual({ last7: 5, previous7: 4, last30: 6, previous30: 9, change7: 1, change7Percent: 25, change30: -3, change30Percent: -33.3 });
    expect(figures.active).toEqual({ last24Hours: 2, last7Days: 4, last30Days: 7, tracked: 10, last7DaysPercent: 33.3, last30DaysPercent: 58.3 });
    expect(figures.seriesTotals).toEqual({ signups: 3, posts: 5, deliveries: 3, captions: 7 });
    expect(figures.seriesPeaks).toEqual({ signups: 2, posts: 4, deliveries: 3, captions: 7 });
    expect(figures.funnel).toEqual([
      { step: 'signedUp', cohort: 3, cohortPercent: 100, all: 12, allPercent: 100 },
      { step: 'ageConfirmed', cohort: 3, cohortPercent: 100, all: 9, allPercent: 75 },
      { step: 'connected', cohort: 1, cohortPercent: 33.3, all: 6, allPercent: 50 },
      { step: 'posted', cohort: 1, cohortPercent: 33.3, all: 4, allPercent: 33.3 },
      { step: 'delivered', cohort: 0, cohortPercent: 0, all: 3, allPercent: 25 },
      { step: 'paying', cohort: 0, cohortPercent: 0, all: 2, allPercent: 16.7 }]);
    expect(figures.weeks[7]).toEqual({ weekStart: '2026-11-30', signedUp: 3, activeLast7Days: 1, posted: 2, paying: 0,
      activePercent: 33.3, postedPercent: 66.7, payingPercent: 0 });
    expect(figures.weeks[0]).toMatchObject({ weekStart: '2026-10-12', signedUp: 0, activePercent: null });
    expect(figures.totals).toEqual(snapshot.totals);
    expect(figures).toMatchObject({ plans: snapshot.plans, channels: snapshot.channels, devices: snapshot.devices,
      languages: snapshot.languages, membersWithDevice: 3 });
    // The figures are copies: changing them never changes the snapshot.
    figures.series[0].signups = 99; figures.channels[0].connections = 99; figures.notes.push('x');
    expect(snapshot.series[0].signups).toBe(2);
    expect(snapshot.channels[0].connections).toBe(5);
    expect(growthReportNotes).toHaveLength(5);
  });
  it('reports a drop to zero as -100% and growth from zero as a null percent', () => {
    const snapshot = sample();
    snapshot.signups = { last7: 0, previous7: 3, last30: 4, previous30: 0 };
    expect(computeGrowthReport(snapshot).signups).toMatchObject({ change7: -3, change7Percent: -100, change30: 4, change30Percent: null });
  });
  it('refuses a snapshot that does not match its period or holds an invalid count', () => {
    const short = sample(); short.series.pop();
    const weeks = sample(); weeks.weeks.pop();
    const period = sample(); (period as { days: number }).days = 60;
    const negative = sample(); negative.totals.posted = -1;
    const fraction = sample(); fraction.series[3].captions = 0.5;
    const notNumber = sample(); notNumber.membersWithDevice = Number.NaN;
    for (const bad of [short, weeks, period, negative, fraction, notNumber]) expect(() => computeGrowthReport(bad)).toThrow();
  });
  it('has the five Thai notes without provider names or English jargon', () => {
    expect(growthReportNotes).toHaveLength(5);
    for (const note of growthReportNotes) expect(note).not.toMatch(/PostProxy|PostPeer|Firebase|Gemini|MRR|DAU|MAU/);
    expect(Object.isFrozen(growthReportNotes)).toBe(true);
  });
});
