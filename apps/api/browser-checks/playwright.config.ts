// Store link browser checks: every theme and template opened in real browser
// engines at phone and desktop sizes, plus axe-core accessibility rules.
// Run from apps/api: npm run check:store-link-pages
// First time only:   npm run check:store-link-pages:install
import { defineConfig, devices } from '@playwright/test';

import type { StoreLinkCheckOptions } from './storeLinkPages.check.js';
import { storeLinkPreviewPort, storeLinkPreviewReadyPath } from './storeLinkFixtures.js';

const baseURL = `http://127.0.0.1:${storeLinkPreviewPort}`;
// Seller pages are Thai first; the language test switches per request.
const thai = { locale: 'th-TH', extraHTTPHeaders: { 'Accept-Language': 'th' } };

export default defineConfig<StoreLinkCheckOptions>({
  testDir: '.',
  testMatch: '*.check.ts',
  outputDir: './test-results',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: 0,
  reporter: [['list'], ['html', { outputFolder: './report', open: 'never' }]],
  use: { baseURL, trace: 'retain-on-failure', screenshot: 'only-on-failure', ...thai },
  webServer: {
    command: 'npx tsx scripts/store-link-preview.ts',
    cwd: '..',
    url: `${baseURL}${storeLinkPreviewReadyPath}`,
    reuseExistingServer: !process.env.CI,
    timeout: 180_000
  },
  projects: [
    // Android phone in Chrome: layout checks plus the axe-core rules.
    { name: 'android-chrome', use: { ...devices['Pixel 7'], ...thai, runAxe: true } },
    // iPhone Safari engine, which also runs inside the TikTok/Instagram/LINE
    // in-app browsers on iPhone.
    { name: 'iphone-safari', use: { ...devices['iPhone 13'], ...thai } },
    { name: 'android-firefox', use: { browserName: 'firefox', viewport: { width: 360, height: 800 }, ...thai } },
    // Smallest phone width still in use (iPhone SE first generation).
    { name: 'small-phone', use: { browserName: 'chromium', viewport: { width: 320, height: 640 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true, ...thai } },
    { name: 'desktop-chrome', use: { ...devices['Desktop Chrome'], ...thai } }
  ]
});
