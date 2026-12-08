import { randomBytes } from 'node:crypto';

import type { Router } from 'express';

import { legalDocumentPages, type LegalDocumentPage } from './legalDocuments.generated.js';
import { postDeeWebsiteUrl } from './officialWebsite.js';

// Public Privacy Policy and Terms of Service pages. Google Play and the App
// Store need an HTTPS address that opens without signing in; the app links
// here too. The text comes from docs/ through legalDocuments.generated.ts.

const legalPagePathPattern = /^\/(?:privacy|terms)(?:\/en)?\/?$/;

/** True for the four legal page paths, with or without a trailing slash. */
export const isLegalPagePath = (path: string) => legalPagePathPattern.test(path);

const counterpartPath = (page: LegalDocumentPage) =>
  page.lang === 'th' ? `${page.path}/en` : page.path.replace(/\/en$/, '');

const languageSwitch = (page: LegalDocumentPage) =>
  page.lang === 'th'
    ? `<a href="${counterpartPath(page)}" hreflang="en" lang="en">English</a>`
    : `<a href="${counterpartPath(page)}" hreflang="th" lang="th">ภาษาไทย</a>`;

// A visitor who opened a document from a store listing or a shared link has
// no way back to PostDee otherwise: the name in the header and the line under
// the document both lead to the website.
const homeLink = (page: LegalDocumentPage) =>
  page.lang === 'th' ? 'กลับไปหน้าแรกของ PostDee' : 'Back to the PostDee home page';

const escapeHtml = (text: string) =>
  text.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');

export const renderLegalPage = (page: LegalDocumentPage, nonce: string): string => `<!doctype html>
<html lang="${page.lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="index, follow">
<title>${escapeHtml(page.title)}</title>
<link rel="alternate" hreflang="${page.lang === 'th' ? 'en' : 'th'}" href="${counterpartPath(page)}">
<style nonce="${nonce}">
:root { --bg: #f6f8f7; --card: #ffffff; --text: #101812; --muted: #4b5a52;
  --line: #dfe6e2; --accent: #087f5b; --head: #eef3f0; }
@media (prefers-color-scheme: dark) {
  :root { --bg: #0e1411; --card: #16201b; --text: #f5f5f5; --muted: #a7b3ad;
    --line: #26342d; --accent: #36d6a0; --head: #1c2822; }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--text);
  font: 16px/1.7 system-ui, -apple-system, "Segoe UI", "Noto Sans Thai", sans-serif; }
header { max-width: 820px; margin: 0 auto; padding: 16px 16px 12px; display: flex; flex-wrap: wrap;
  align-items: center; justify-content: space-between; gap: 8px 16px; }
.brand { font-size: 1.25rem; font-weight: 700; text-decoration: none; }
main { max-width: 820px; margin: 0 auto 16px; padding: 24px 20px; background: var(--card);
  border: 1px solid var(--line); border-radius: 16px; }
footer { max-width: 820px; margin: 0 auto 48px; padding: 0 20px; }
h1 { font-size: 1.75rem; line-height: 1.3; margin: 0 0 16px; }
h2 { font-size: 1.25rem; line-height: 1.4; margin: 32px 0 12px; padding-top: 16px; border-top: 1px solid var(--line); }
h3 { font-size: 1.05rem; margin: 24px 0 8px; }
p, ul, ol, blockquote { margin: 0 0 12px; }
ul, ol { padding-left: 1.4em; }
li { margin-bottom: 6px; }
blockquote { color: var(--muted); border-left: 3px solid var(--line); padding: 4px 0 4px 12px; }
a { color: var(--accent); font-weight: 600; overflow-wrap: anywhere; }
code { font-size: 0.95em; overflow-wrap: anywhere; }
table { display: block; overflow-x: auto; border-collapse: collapse; margin: 0 0 16px; font-size: 0.95rem; }
th, td { border: 1px solid var(--line); padding: 8px 10px; text-align: left; vertical-align: top; min-width: 9em; }
th { background: var(--head); }
</style>
</head>
<body>
<header><a class="brand" href="${postDeeWebsiteUrl}">PostDee</a><nav>${languageSwitch(page)}</nav></header>
<main>
${page.html}</main>
<footer><a href="${postDeeWebsiteUrl}">${homeLink(page)}</a></footer>
</body>
</html>
`;

export const registerLegalPageRoutes = (router: Router) => {
  for (const page of legalDocumentPages) {
    router.get(page.path, (_request, response) => {
      const nonce = randomBytes(18).toString('base64');
      response.set('Cache-Control', 'public, max-age=300');
      response.set(
        'Content-Security-Policy',
        `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`
      );
      response.type('html').send(renderLegalPage(page, nonce));
    });
  }
};
