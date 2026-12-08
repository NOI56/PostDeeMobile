import type { NextFunction, Request, Response } from 'express';

import { isLegalPagePath } from '../legal/legalPages.js';
import { sendOfficialWebsite } from '../legal/officialWebsite.js';
import { sendLinkInBioNotFoundPage } from './linkInBioNotFoundPage.js';

// Short public store links live on their own host (PUBLIC_STORE_LINK_BASE_URL,
// for example https://postdee.link/mina-shop). The same service also answers
// on the API host, where store pages keep their original /p/<slug> address.

// Any letter case: the store page answers a capitalized name with a redirect
// to the lowercase address (2026-12-08).
const slugPattern = /^(?=.{3,40}$)[a-z0-9]+(?:-[a-z0-9]+)*$/i;

export const publicStoreLinkUrl = (baseUrl: string, slug: string) => `${baseUrl}/${slug}`;

// What a store page needs on the short-link host: the page itself, its
// uploaded images, and the shared fonts, decorations and platform logos the
// page references by root-relative paths. A page name may carry capitals
// (redirected to lowercase); image addresses are always lowercase.
const publicStoreLinkAssetPattern =
  /^\/(?:p\/(?:[a-zA-Z0-9-]+|[a-z0-9-]+\/images\/[a-z]+)|profile-fonts\/[^/]+|profile-decorations\/[^/]+|profile-platforms\/[^/]+)\/?$/;

export const isPublicStoreLinkAssetPath = (path: string) => publicStoreLinkAssetPattern.test(path);

// The public account deletion request page, the address given to the stores
// (Google Play's Data safety form). Its name is a reserved store slug.
const accountDeletionPagePattern = /^\/account-deletion\/?$/;

// The direct TikTok Login Kit callback (TIKTOK_REDIRECT_URI), so the owner
// may register it on this host as well as on the API host. The route is
// public and exists only with TIKTOK_PUBLISHER=direct.
const tikTokCallbackPath = '/social-connections/tiktok/callback';

const readRequestHost = (request: Request) => {
  // The raw Host header, not X-Forwarded-Host: this only picks which routes
  // answer on which name. It is not an access control, because every route
  // stays reachable on the API host.
  const host = request.headers.host?.trim().toLowerCase() ?? '';
  return host.replace(/:\d+$/, '');
};

/**
 * Routes requests that arrive on the short-link host. The root serves the
 * official PostDee website. `/<slug>` is served as
 * the store page `/p/<slug>`; the store page assets, `/health`, the public
 * legal pages (`/privacy`, `/terms` and their `/en` versions), the account
 * deletion request page (`/account-deletion`) and the direct TikTok callback
 * (`/social-connections/tiktok/callback`) pass through unchanged (the
 * single-segment names are reserved store slugs); every other path answers 404
 * there, so API routes and the admin console never appear under the
 * customers' short-link name and a store name can never shadow one of them.
 * A single name that cannot be a store gets the styled not-found page, like a
 * missing store; a file name (favicon.ico) and deeper paths get a bare 404.
 */
export const createPublicStoreLinkHostRouter = (baseUrl: string) => {
  const publicHost = new URL(baseUrl).hostname;
  return (request: Request, response: Response, next: NextFunction) => {
    if (readRequestHost(request) !== publicHost) { next(); return; }
    if (request.method !== 'GET' && request.method !== 'HEAD') { response.status(404).end(); return; }
    const path = request.path;
    if (path === '/') { sendOfficialWebsite(response); return; }
    if (
      path === '/health' ||
      isPublicStoreLinkAssetPath(path) ||
      isLegalPagePath(path) ||
      accountDeletionPagePattern.test(path) ||
      path === tikTokCallbackPath
    ) { next(); return; }
    const slug = /^\/([^/]+)\/?$/.exec(path)?.[1];
    if (slug && slugPattern.test(slug)) {
      // Social apps append tracking parameters; keep them so the page
      // handler sees the same request it would see under /p/<slug>.
      const queryStart = request.url.indexOf('?');
      request.url = `/p/${slug}${queryStart === -1 ? '' : request.url.slice(queryStart)}`;
      next();
      return;
    }
    if (slug && !slug.includes('.')) { sendLinkInBioNotFoundPage(request, response); return; }
    response.status(404).end();
  };
};

/**
 * True for a store visitor's request: a store page or one of its assets on
 * the API host, or anything on the short-link host (which serves nothing
 * else). Used before routing, so it reads the path and host only.
 */
export const createPublicStorePageMatcher = (baseUrl?: string) => {
  const publicHost = baseUrl ? new URL(baseUrl).hostname : undefined;
  return (request: Request) =>
    isPublicStoreLinkAssetPath(request.path) ||
    (publicHost !== undefined && readRequestHost(request) === publicHost);
};
