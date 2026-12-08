import { describe, expect, it } from 'vitest';

import { accountDeletionSupportEmail } from '../account/accountDeletionPage.js';
import { createDefaultLinkInBioAppearance, createDefaultLinkInBioTemplateAppearance, type LinkInBioTheme } from './linkInBioAppearance.js';
import { renderLinkInBioPage } from './linkInBioRenderer.js';
import type { LinkInBioProfile } from './linkInBioStore.js';
import { profileTemplates } from './profileTemplateCatalog.generated.js';

const themes: LinkInBioTheme[] = ['minimal', 'shop', 'pastel', 'dark', 'pink', 'garden', 'cards'];
const links = [{ id: 'buy', title: 'Buy', url: 'https://shopee.co.th/shop', icon: 'shopee' as const }];
const profile = (appearance: LinkInBioProfile['appearance']): LinkInBioProfile => ({
  storeName: 'Tea shop', slug: 'tea-shop', links, appearance,
  isPublished: true, publishedAt: null, updatedAt: '', publicPath: '/p/tea-shop'
});
const reportLink = (html: string) => html.match(/<footer>[\s\S]*?<a id="report-link" href="([^"]+)">([^<]+)<\/a><\/footer>/);
const styleSheet = (html: string) => html.match(/<style nonce="[^"]+">([\s\S]*?)<\/style>/)![1]!;

// App Store guideline 1.2: anyone viewing a public store page can report it.
describe('store page report link', () => {
  it('mails the support address with the page slug in the subject', () => {
    const html = renderLinkInBioPage(profile(createDefaultLinkInBioAppearance()), 'nonce', 'en');
    const match = reportLink(html);
    expect(match?.[2]).toBe('Report inappropriate content');
    const href = match![1]!.replaceAll('&amp;', '&');
    expect(href.startsWith(`mailto:${accountDeletionSupportEmail}?`)).toBe(true);
    const query = new URLSearchParams(href.slice(href.indexOf('?') + 1));
    expect(query.get('subject')).toBe('PostDee store page report: tea-shop');
    expect(query.get('body')).toContain('/p/tea-shop');
  });

  it('is translated for every page language', () => {
    const labels = { th: 'แจ้งเนื้อหาไม่เหมาะสม', vi: 'Báo cáo nội dung không phù hợp',
      tl: 'Iulat ang hindi angkop na nilalaman', en: 'Report inappropriate content' } as const;
    for (const [language, label] of Object.entries(labels)) {
      const html = renderLinkInBioPage(profile(createDefaultLinkInBioAppearance()), 'nonce', language as keyof typeof labels);
      expect(reportLink(html)?.[2], language).toBe(label);
    }
  });

  it('appears on every theme and template, with its reset as the last style rule', () => {
    const appearances = [
      ...themes.map((theme) => createDefaultLinkInBioAppearance(theme)),
      ...profileTemplates.map((template) => createDefaultLinkInBioTemplateAppearance(template.id))
    ];
    expect(appearances.length).toBeGreaterThan(themes.length);
    for (const appearance of appearances) {
      const html = renderLinkInBioPage(profile(appearance), 'nonce', 'en');
      const name = appearance.templateId ?? appearance.themeId;
      expect(reportLink(html), name).not.toBeNull();
      // Themes style bare links as buttons; the reset must come after them.
      expect(styleSheet(html).trimEnd().endsWith(
        '#report-link:focus-visible{outline:2px solid currentColor;outline-offset:2px}'), name).toBe(true);
      expect(styleSheet(html)).toContain('#report-link{all:unset;display:block;');
      expect(styleSheet(html)).toContain('#report-link::before,#report-link::after{content:none}');
      // The footer's PostDee link (2026-12-08) is reset the same way.
      expect(styleSheet(html)).toContain('#postdee-link{all:unset;display:block;');
      expect(styleSheet(html)).toContain('#postdee-link::before,#postdee-link::after{content:none}');
      // Only the two footer links use id selectors, so no theme rule outranks them.
      const idSelectors = styleSheet(html).replace(/#[0-9a-fA-F]{3,8}\b/g, '').match(/#[a-z][\w-]*/g) ?? [];
      expect(new Set(idSelectors), name).toEqual(new Set(['#postdee-link', '#report-link']));
    }
  });

  // The footer line leads to the PostDee website in a new tab (2026-12-08).
  it('links the footer line to the PostDee website', () => {
    const html = renderLinkInBioPage(profile(createDefaultLinkInBioAppearance()), 'nonce', 'th');
    expect(html).toContain('<footer><a id="postdee-link" href="https://postdee.app/" target="_blank" rel="noopener">'
      + 'สร้างลิงก์ร้านด้วย PostDee</a><a id="report-link"');
  });
});
