import type { Response } from 'express';

// The PostDee website: every interface language, the logo, all five
// channels, plans and sign-in. Legal pages link to it as the home page.
export const postDeeWebsiteUrl = 'https://postdee.app/';

/**
 * The root of the short-link host (postdee.link). It used to serve a small
 * Thai-only page of its own; since 2026-12-08 it sends visitors to the
 * website instead, so there is one front page. Store pages, the legal pages
 * and `/account-deletion` on the same host are unchanged. The redirect is
 * permanent, but browsers keep it for one hour only, so the root can serve
 * something else again without visitors being stuck on an old answer.
 */
export const sendOfficialWebsite = (response: Response) => {
  response.set('Cache-Control', 'public, max-age=3600');
  response.set('Content-Security-Policy', "default-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'");
  response.redirect(301, postDeeWebsiteUrl);
};
