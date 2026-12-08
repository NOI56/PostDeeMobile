import { randomBytes } from 'node:crypto';
import type { Request, Response } from 'express';

import { postDeeWebsiteUrl } from '../legal/officialWebsite.js';
import { linkInBioLocalizations, type LinkInBioLanguage } from './linkInBioLocalizations.js';
import { readPublicPageLanguage } from './linkInBioPageLanguage.js';

// Store pages and this page allow only their own nonce-tagged style sheet and
// same-origin images and fonts. They never run scripts.
export const linkInBioPageContentSecurityPolicy = (nonce: string) =>
  `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'self'; font-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`;

export const createLinkInBioPageNonce = () => randomBytes(18).toString('base64');

const escapeHtml = (value: string) => value.replace(/[&<>"']/g, (character) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
})[character]!);

/**
 * The page a visitor sees for a store link that does not exist, is not
 * published, or is not a valid store name (2026-12-08; it used to be one line
 * of plain text). It names the problem in the visitor's language and links to
 * the PostDee website. It is not indexed.
 */
export const renderLinkInBioNotFoundPage = (nonce: string, language: LinkInBioLanguage = 'en') => {
  const text = linkInBioLocalizations[language];
  return `<!doctype html>
<html lang="${language}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer"><meta name="robots" content="noindex"><title>${escapeHtml(text.notFound)} | PostDee</title>
<style nonce="${nonce}">
@font-face{font-family:Anuphan;font-style:normal;font-weight:400;font-display:swap;src:url('/profile-fonts/anuphan-regular.ttf') format('truetype')}
@font-face{font-family:Anuphan;font-style:normal;font-weight:600;font-display:swap;src:url('/profile-fonts/anuphan-semibold.ttf') format('truetype')}
:root{--bg:#f6f8f7;--card:#ffffff;--text:#101812;--muted:#4b5a52;--line:#dfe6e2;--accent:#087f5b;--on-accent:#ffffff}
@media(prefers-color-scheme:dark){:root{--bg:#0e1411;--card:#16201b;--text:#f5f5f5;--muted:#a7b3ad;--line:#26342d;--accent:#36d6a0;--on-accent:#0e1411}}
*{box-sizing:border-box}
body{margin:0;min-height:100vh;display:grid;place-items:center;padding:24px 16px;background:var(--bg);color:var(--text);font:16px/1.6 Anuphan,system-ui,-apple-system,"Segoe UI",sans-serif}
main{width:min(100%,440px);padding:32px 24px;border:1px solid var(--line);border-radius:24px;background:var(--card);text-align:center}
.brand{margin:0 0 12px;color:var(--accent);font-size:13px;font-weight:600;letter-spacing:1px}
h1{margin:0 0 8px;font-size:24px;font-weight:600;line-height:1.4;overflow-wrap:anywhere}
.hint{margin:0 0 24px;color:var(--muted);overflow-wrap:anywhere}
.home{display:inline-block;min-height:44px;padding:10px 22px;border-radius:999px;background:var(--accent);color:var(--on-accent);font-weight:600;text-decoration:none}
.home:hover{text-decoration:underline}.home:focus-visible{outline:3px solid var(--text);outline-offset:3px}
</style></head><body><main><p class="brand">PostDee</p><h1>${escapeHtml(text.notFound)}</h1>
<p class="hint">${escapeHtml(text.notFoundHint)}</p><a class="home" href="${postDeeWebsiteUrl}">${escapeHtml(text.notFoundAction)}</a></main></body></html>`;
};

/** Answers 404 with the not-found page, never cached, with the store page's security policy. */
export const sendLinkInBioNotFoundPage = (request: Request, response: Response) => {
  response.set('Cache-Control', 'no-store');
  response.vary('Accept-Language');
  const nonce = createLinkInBioPageNonce();
  response.set('Content-Security-Policy', linkInBioPageContentSecurityPolicy(nonce));
  response.status(404).type('html').send(renderLinkInBioNotFoundPage(nonce, readPublicPageLanguage(request)));
};
