// Opens every Store link theme and template the way a shopper does and checks
// what unit tests on the HTML cannot: the page loads in each browser engine
// without blocked or missing files, nothing spills sideways on a phone, every
// link is on screen and big enough to tap, and axe-core finds no WCAG 2.2 A/AA
// problem. Fixture pages come from scripts/store-link-preview.ts.
import AxeBuilder from '@axe-core/playwright';
import { expect, test as base, type Page } from '@playwright/test';

import { linkInBioLocalizations } from '../src/modules/linkInBio/linkInBioLocalizations.js';
import { fixtureLinks, fixtureStoreName, storeLinkFixturePages } from './storeLinkFixtures.js';

export type StoreLinkCheckOptions = { runAxe: boolean };
const test = base.extend<StoreLinkCheckOptions>({ runAxe: [false, { option: true }] });

// Apple and Google both ask for about 44 px; WCAG 2.2 AA itself asks for 24.
const minimumTapHeight = 44;
const axeTags = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22aa'];

// Problems found on the first run (2026-12-01) that wait for an owner decision
// on colours. A listed rule on that page is reported, not failed. Any other
// rule still fails, and the check fails once a listed rule passes, so the entry
// is removed together with the fix.
const knownAxeViolations: Record<string, string[]> = {
  // White link text 3.48:1 on the orange button; "featured" label 2.94:1.
  'theme-shop': ['color-contrast'],
  // White link text 3.92:1 on the olive button; "featured" label 3.35:1.
  'theme-garden': ['color-contrast'],
  // "featured" label 3.93:1.
  'theme-pastel': ['color-contrast'],
  // "featured" label 3.91:1.
  'theme-pink': ['color-contrast'],
  // Description 4.49:1; "featured" label 3.44:1.
  'theme-cards': ['color-contrast'],
  // Description 4.29:1.
  'minimal-side-lines': ['color-contrast']
};

// Collects anything the browser reports as broken while the page loads.
const watchProblems = (page: Page) => {
  const problems: string[] = [];
  page.on('console', (message) => { if (message.type() === 'error') problems.push(`console error: ${message.text()}`); });
  page.on('pageerror', (error) => problems.push(`page error: ${error.message}`));
  page.on('requestfailed', (request) => problems.push(`request failed: ${request.url()} (${request.failure()?.errorText ?? 'unknown'})`));
  page.on('response', (response) => { if (response.status() >= 400) problems.push(`HTTP ${response.status()}: ${response.url()}`); });
  return problems;
};

// Waits for fonts and for one-off entrance animations, so checks see the
// settled page rather than a half-faded one. Endless decorative loops are left running.
const settle = (page: Page) => page.evaluate(async () => {
  await document.fonts.ready;
  const finite = document.getAnimations().filter((animation) => animation.effect?.getComputedTiming().endTime !== Infinity);
  await Promise.all(finite.map((animation) => animation.finished.catch(() => undefined)));
});

for (const fixture of storeLinkFixturePages) {
  test(`${fixture.group} · ${fixture.label}`, async ({ page, runAxe }, testInfo) => {
    const problems = watchProblems(page);
    const response = await page.goto(`/p/${fixture.slug}`);
    expect(response?.status(), 'page answers 200').toBe(200);
    await settle(page);

    await expect(page.locator('html')).toHaveAttribute('lang', 'th');
    await expect(page.getByRole('heading', { level: 1, name: fixtureStoreName })).toBeVisible();

    const viewportWidth = page.viewportSize()!.width;
    const pageWidth = await page.evaluate(() => document.documentElement.scrollWidth);
    expect(pageWidth, `nothing spills sideways at ${viewportWidth} px`).toBeLessThanOrEqual(viewportWidth + 1);

    const brokenImages = await page.locator('img').evaluateAll((images) =>
      (images as HTMLImageElement[]).filter((image) => !image.complete || image.naturalWidth === 0).map((image) => image.src));
    expect(brokenImages, 'every image shows').toEqual([]);

    for (const link of fixtureLinks) {
      const anchor = page.locator(`main a[href="${link.url}"]`).first();
      await expect(anchor, `link "${link.title}" is shown`).toBeVisible();
      const box = (await anchor.boundingBox())!;
      expect(box.x, `link "${link.title}" starts on screen`).toBeGreaterThanOrEqual(-1);
      expect(box.x + box.width, `link "${link.title}" ends on screen`).toBeLessThanOrEqual(viewportWidth + 1);
      expect(box.height, `link "${link.title}" is tall enough to tap`).toBeGreaterThanOrEqual(minimumTapHeight);
    }

    expect(problems, 'no blocked, missing or failing files').toEqual([]);

    if (runAxe) {
      const results = await new AxeBuilder({ page }).withTags(axeTags).analyze();
      // "Incomplete" results (for example text over a photo) need a person to look.
      if (results.incomplete.length) {
        testInfo.annotations.push({ type: 'axe needs review', description: results.incomplete.map((rule) => `${rule.id} (${rule.nodes.length})`).join(', ') });
      }
      // For contrast, name the colours and the ratio so the fix is obvious.
      const describe = (node: (typeof results.violations)[number]['nodes'][number]) => {
        const data = node.any.find((check) => check.id === 'color-contrast')?.data as
          { fgColor?: string; bgColor?: string; contrastRatio?: number; expectedContrastRatio?: string } | undefined;
        const where = node.target.join(' ');
        return data?.contrastRatio ? `${where} ${data.fgColor} on ${data.bgColor} = ${data.contrastRatio}:1, needs ${data.expectedContrastRatio}` : where;
      };
      const summarize = (rule: (typeof results.violations)[number]) =>
        `${rule.id} [${rule.impact}] ${rule.help} — ${rule.nodes.length}× e.g. ${rule.nodes.slice(0, 3).map(describe).join(' | ')}`;
      if (results.violations.length) await testInfo.attach('axe-violations.json', { body: JSON.stringify(results.violations, null, 2), contentType: 'application/json' });
      const known = knownAxeViolations[fixture.slug] ?? [];
      for (const rule of results.violations.filter((violation) => known.includes(violation.id))) {
        testInfo.annotations.push({ type: 'known axe issue', description: summarize(rule) });
      }
      expect(results.violations.filter((rule) => !known.includes(rule.id)).map(summarize), 'axe-core WCAG 2.2 A/AA violations').toEqual([]);
      const fixed = known.filter((id) => !results.violations.some((rule) => rule.id === id));
      expect(fixed, 'known issue now passes: remove it from knownAxeViolations').toEqual([]);
    }
  });
}

test('known issue list names real fixture pages', () => {
  const slugs = new Set(storeLinkFixturePages.map((page) => page.slug));
  expect(Object.keys(knownAxeViolations).filter((slug) => !slugs.has(slug))).toEqual([]);
});

// The page chrome (footer, report link, image descriptions) follows the
// visitor's phone language as browsers send it; the seller's own text is never
// translated. Filipino phones send fil-PH, which the page serves as tl.
const phoneLanguages: [string, keyof typeof linkInBioLocalizations][] = [
  ['th-TH', 'th'], ['en-US', 'en'], ['vi-VN', 'vi'], ['fil-PH', 'tl'], ['ja-JP', 'ja']
];
for (const [locale, language] of phoneLanguages) {
  test.describe(`language · ${locale}`, () => {
    test.use({ locale, extraHTTPHeaders: { 'Accept-Language': locale } });
    test(`serves the ${language} page chrome`, async ({ page }) => {
      await page.goto(`/p/${storeLinkFixturePages[0].slug}`);
      await expect(page.locator('html')).toHaveAttribute('lang', language);
      await expect(page.locator('#report-link')).toHaveText(linkInBioLocalizations[language].report);
      await expect(page.getByRole('heading', { level: 1, name: fixtureStoreName })).toBeVisible();
    });
  });
}
