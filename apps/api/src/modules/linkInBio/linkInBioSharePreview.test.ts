import { describe, expect, it } from 'vitest';

import { createDefaultLinkInBioAppearance, type LinkInBioAppearance } from './linkInBioAppearance.js';
import { linkInBioLocalizations, type LinkInBioLanguage } from './linkInBioLocalizations.js';
import { linkInBioPageContentSecurityPolicy, renderLinkInBioNotFoundPage } from './linkInBioNotFoundPage.js';
import { renderLinkInBioPage } from './linkInBioRenderer.js';
import type { LinkInBioProfile } from './linkInBioStore.js';

const profile = (appearance: Partial<LinkInBioAppearance> = {}, storeName = 'ร้าน "ดี" <Shop> & Co'): LinkInBioProfile => ({
  storeName, slug: 'good-shop', isPublished: true, publicPath: '/p/good-shop', publishedAt: '2026-12-08T00:00:00.000Z',
  updatedAt: '2026-12-08T00:00:00.000Z',
  links: [{ id: 'shop', title: 'เลือกซื้อสินค้า', url: 'https://example.com/shop' }],
  appearance: { ...createDefaultLinkInBioAppearance(), ...appearance }
});
const head = (html: string) => html.slice(0, html.indexOf('<style'));
const metaContent = (html: string, attribute: string, key: string) =>
  new RegExp(`<meta ${attribute}="${key.replace(/[.:]/g, '\\$&')}" content="([^"]*)">`).exec(html)?.[1];

// Store links shared in LINE or Facebook showed no picture or description
// (2026-12-08). These tags give the preview the store's own words.
describe('store page share preview', () => {
  it('names the store and its description, escaped, with the public address', () => {
    const html = head(renderLinkInBioPage(profile({ description: 'ของดี\nส่งไว  "ทุกวัน"' }), 'nonce', 'th',
      { publicBaseUrl: 'https://postdee.link' }));
    expect(metaContent(html, 'property', 'og:title')).toBe('ร้าน &quot;ดี&quot; &lt;Shop&gt; &amp; Co');
    expect(metaContent(html, 'name', 'twitter:title')).toBe('ร้าน &quot;ดี&quot; &lt;Shop&gt; &amp; Co');
    expect(metaContent(html, 'property', 'og:description')).toBe('ของดี ส่งไว &quot;ทุกวัน&quot;');
    expect(metaContent(html, 'name', 'description')).toBe('ของดี ส่งไว &quot;ทุกวัน&quot;');
    expect(metaContent(html, 'property', 'og:type')).toBe('website');
    expect(metaContent(html, 'property', 'og:url')).toBe('https://postdee.link/good-shop');
    expect(html).toContain('<link rel="canonical" href="https://postdee.link/good-shop">');
    expect(html).not.toContain('<Shop>');
    // No picture on the page, so none in the preview.
    expect(html).not.toContain('og:image');
    expect(html).not.toContain('twitter:image');
    expect(metaContent(html, 'name', 'twitter:card')).toBe('summary');
  });

  it.each(Object.keys(linkInBioLocalizations) as LinkInBioLanguage[])(
    'uses the default description in %s when the seller wrote none', (language) => {
      const html = head(renderLinkInBioPage(profile(), 'nonce', language, { publicBaseUrl: 'https://postdee.link' }));
      expect(metaContent(html, 'property', 'og:description')).toBe(linkInBioLocalizations[language].defaultDescription);
    });

  it('uses the page cover, else the logo, at its public address and never a storage key', () => {
    const withCover = head(renderLinkInBioPage(profile({ coverKey: 'profiles/owner/cover.png', logoKey: 'profiles/owner/logo.png' }),
      'nonce', 'en', { publicBaseUrl: 'https://postdee.link' }));
    expect(metaContent(withCover, 'property', 'og:image')).toBe('https://postdee.link/p/good-shop/images/cover');
    expect(metaContent(withCover, 'name', 'twitter:image')).toBe('https://postdee.link/p/good-shop/images/cover');
    expect(metaContent(withCover, 'property', 'og:image:type')).toBe('image/png');
    expect(metaContent(withCover, 'property', 'og:image:alt')).toBe('Cover image for ร้าน &quot;ดี&quot; &lt;Shop&gt; &amp; Co');
    expect(metaContent(withCover, 'name', 'twitter:card')).toBe('summary_large_image');
    expect(withCover).not.toContain('profiles/owner');

    const withLogo = head(renderLinkInBioPage(profile({ logoKey: 'profiles/owner/logo.png' }), 'nonce', 'en',
      { publicBaseUrl: 'https://postdee.link' }));
    expect(metaContent(withLogo, 'property', 'og:image')).toBe('https://postdee.link/p/good-shop/images/logo');
    expect(metaContent(withLogo, 'name', 'twitter:card')).toBe('summary');
    expect(withLogo).not.toContain('profiles/owner');
  });

  it('leaves out addresses when the short-link host is not configured', () => {
    const html = head(renderLinkInBioPage(profile({ coverKey: 'profiles/owner/cover.png' }), 'nonce', 'en'));
    expect(metaContent(html, 'property', 'og:title')).toBeDefined();
    expect(html).not.toContain('og:url');
    expect(html).not.toContain('og:image');
    expect(html).not.toContain('rel="canonical"');
  });
});

describe('store link not-found page', () => {
  it.each(Object.keys(linkInBioLocalizations) as LinkInBioLanguage[])('speaks %s and links to the website', (language) => {
    const text = linkInBioLocalizations[language];
    const html = renderLinkInBioNotFoundPage('abc', language);
    expect(html).toContain(`<html lang="${language}">`);
    expect(html).toContain(`<title>${text.notFound} | PostDee</title>`);
    expect(html).toContain(`<h1>${text.notFound}</h1>`);
    expect(html).toContain(`<p class="hint">${text.notFoundHint}</p>`);
    expect(html).toContain(`<a class="home" href="https://postdee.app/">${text.notFoundAction}</a>`);
    expect(html).toContain('<meta name="robots" content="noindex">');
    expect(html).toContain('<style nonce="abc">');
    expect(html).not.toContain('<script');
  });

  it('keeps the store page security policy', () => {
    expect(linkInBioPageContentSecurityPolicy('abc')).toBe("default-src 'none'; script-src 'none'; style-src 'nonce-abc'; "
      + "img-src 'self'; font-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'");
  });
});
