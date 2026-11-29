import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import type { Request, RequestHandler, Response, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import type { UserStore } from '../users/userStore.js';
import { maxProfileLinksByPlan, readPlanLabel } from '../subscriptions/subscriptionEntitlements.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { LinkInBioError, type LinkInBioLink, type LinkInBioProfile, type LinkInBioStore } from './linkInBioStore.js';
import { linkInBioFonts, linkInBioIcons, normalizeStoredLinkInBioAppearance, readLinkInBioAppearance, readLinkInBioColor, type LinkInBioAppearance, type LinkInBioFont, type LinkInBioIcon } from './linkInBioAppearance.js';
import { renderLinkInBioPage } from './linkInBioRenderer.js';
import { linkInBioLocalizations, type LinkInBioLanguage } from './linkInBioLocalizations.js';
import { APP_LANGUAGE_ALIASES, canonicalAppLanguage } from '../shared/appLanguage.js';
import { linkInBioPlatformLogoFiles } from './linkInBioPlatformLogos.js';
import { readLinkInBioUrl } from './linkInBioDestinations.js';
import { publicStoreLinkUrl } from './linkInBioPublicHost.js';
import { createTimedCache, publishedPageCacheMs } from './publicStoreCache.js';
import { getProfileTemplate, profileTemplateCatalogVersion, profileTemplates } from './profileTemplateCatalog.generated.js';
import { createFreeProfileThemeAppearance, hasPaidProfileThemeMembership, profileThemeRequiresMembership,
  readProfileThemePlan, samePremiumProfileStyling, type ProfileThemeSubscriptionStore } from './linkInBioThemeAccess.js';

export type LinkInBioRouteOptions = {
  subscriptionStore?: ProfileThemeSubscriptionStore;
  validateImages?: (userId: string, appearance: LinkInBioAppearance) => Promise<void | (() => Promise<void>)>;
  onPublished?: (userId: string, profile: LinkInBioProfile) => Promise<void>;
  withImageMutation?: (userId: string, operation: () => Promise<LinkInBioProfile>) => Promise<LinkInBioProfile>;
  // Clears the owner's leftover publication image references; runs inside
  // withImageMutation after an accepted write.
  releasePublicationGuards?: (userId: string) => Promise<void>;
  // Origin of the short store links (PUBLIC_STORE_LINK_BASE_URL). Unset keeps
  // responses exactly as before: publicPath only, no publicUrl field.
  publicStoreLinkBaseUrl?: string;
  // How long a public page keeps its owner's membership answer (default
  // publishedPageCacheMs; 0 reads it on every visit).
  publicPageCacheMs?: number;
  publicPageCacheNow?: () => number;
};

const slugPattern = /^(?=.{3,40}$)[a-z0-9]+(?:-[a-z0-9]+)*$/;
// A wildcard range falls back only to the languages the store page offered
// before Japanese; a visitor sees Japanese only after naming it.
const wildcardPageLanguages: readonly LinkInBioLanguage[] = ['en', 'th', 'vi', 'tl'];
const readPublicPageLanguage = (request: Request): LinkInBioLanguage => {
  const languageHeader = request.get('Accept-Language');
  let negotiationRequest = request;
  if (languageHeader !== undefined) {
    // The existing negotiator requires a bare `q` parameter name. Normalize
    // optional whitespace on a separate view, preserving the original headers.
    negotiationRequest = Object.create(request) as Request;
    negotiationRequest.headers = {
      ...request.headers,
      'accept-language': languageHeader.replace(/;\s*q\s*=\s*/gi, ';q=')
    };
  }
  // Fold explicit exclusions before negotiation as well as positive ranges.
  // Otherwise a wildcard or optional whitespace can restore an excluded alias.
  const qualities = new Map<string, number[]>();
  for (const range of (languageHeader ?? '').split(',')) {
    const [tag, ...parameters] = range.trim().toLowerCase().split(';');
    const language = canonicalAppLanguage(tag.trim().split('-')[0]);
    if (language === null) continue;
    const weight = parameters.find(value => /^\s*q\s*=/.test(value));
    const quality = weight === undefined ? 1 : Number(weight.split('=')[1].trim());
    qualities.set(language, [...(qualities.get(language) ?? []), quality]);
  }
  const excluded = new Set([...qualities]
    .filter(([, values]) => values.includes(0) && !values.some(value => value > 0))
    .map(([language]) => language));
  // Rank ranges before folding regional tags: a lower-q exact tag must not
  // override a higher-q regional preference for the same supported language.
  const preferences = negotiationRequest.acceptsLanguages();
  for (const preference of preferences) {
    const language = canonicalAppLanguage(preference.split('-')[0]);
    if (language !== null) {
      if (!excluded.has(language)) return language;
      continue;
    }
    // Keep the existing wildcard fallback, including explicit q=0 exclusions.
    if (preference === '*') {
      const candidates = [...wildcardPageLanguages, ...APP_LANGUAGE_ALIASES.keys()]
        .filter(value => !excluded.has(canonicalAppLanguage(value) ?? value));
      if (candidates.length === 0) return 'en';
      const fallback = negotiationRequest.acceptsLanguages(...candidates);
      return typeof fallback === 'string' ? canonicalAppLanguage(fallback) ?? 'en' : 'en';
    }
  }
  return 'en';
};
const readText = (value: unknown, maximum: number) => {
  if (typeof value !== 'string') return undefined;
  const trimmed = value.trim();
  return trimmed.length > 0 && trimmed.length <= maximum ? trimmed : undefined;
};

const readPublishInput = (body: unknown) => {
  if (typeof body !== 'object' || body === null) return undefined;
  const input = body as Record<string, unknown>;
  const storeName = readText(input.storeName, 80);
  const slug = readText(input.slug, 40)?.toLowerCase();
  if (!storeName || !slug || !slugPattern.test(slug) || !Array.isArray(input.links) || input.links.length < 1 || input.links.length > maxProfileLinksByPlan.BUSINESS) return undefined;
  const links: LinkInBioLink[] = [];
  const ids = new Set<string>();
  for (const item of input.links) {
    if (typeof item !== 'object' || item === null) return undefined;
    const id = readText(item.id, 80);
    const title = readText(item.title, 80);
    const url = readLinkInBioUrl(item.url);
    if (!id || !title || !url || ids.has(id)) return undefined;
    ids.add(id);
    const link: LinkInBioLink = { id, title, url };
    const custom = item as Record<string, unknown>;
    if (custom.category !== undefined) {
      if (typeof custom.category !== 'string' || custom.category.length > 60) return undefined;
      if (custom.category.trim()) link.category = custom.category.trim();
    }
    if (custom.icon !== undefined) {
      if (!linkInBioIcons.includes(custom.icon as LinkInBioIcon)) return undefined;
      link.icon = custom.icon as LinkInBioIcon;
    }
    if (custom.font !== undefined) {
      if (!linkInBioFonts.includes(custom.font as LinkInBioFont)) return undefined;
      link.font = custom.font as LinkInBioFont;
    }
    for (const field of ['textColor', 'buttonColor'] as const) {
      if (custom[field] !== undefined) {
        const color = readLinkInBioColor(custom[field]);
        if (!color) return undefined;
        link[field] = color;
      }
    }
    links.push(link);
  }
  const appearance = input.appearance === undefined ? undefined : readLinkInBioAppearance(input.appearance, links);
  if (input.appearance !== undefined && !appearance) return undefined;
  return { storeName, slug, links, appearance };
};

const respondError = (response: Response, error: unknown) => {
  const known = error instanceof LinkInBioError;
  response.status(known ? error.statusCode : 503).json({
    status: 'error',
    code: known ? error.code : 'LINK_IN_BIO_UNAVAILABLE',
    message: known ? error.message : 'ระบบหน้าเว็บร้านค้ายังไม่พร้อม กรุณาลองใหม่ภายหลัง'
  });
};

const profileCatalogHeader = 'X-PostDee-Profile-Catalog';
// Only an exact known release number counts. Missing, malformed and future
// values are treated as the original classic-only catalog (release 1).
const readProfileCatalog = (request: Request) => {
  const value = request.get(profileCatalogHeader);
  for (let release = profileTemplateCatalogVersion; release >= 2; release--) if (value === String(release)) return release;
  return 1;
};
// Classic templates shipped in release 1 and the first 3D set in release 2.
// Later templates carry the release that added them (second 3D set: 3,
// cartoon: 4, premium: 5).
const profileTemplateRelease = (templateId: string | null | undefined) => {
  const template = getProfileTemplate(templateId);
  return template ? template.since ?? (template.category === 'dimensional' ? 2 : 1) : 1;
};

// Older installed apps reject unknown template IDs. Give only those clients
// the same editable colors/content with the existing legacy theme as fallback.
// This is response serialization only; stored and public page styling is intact.
const profileForClient = (profile: LinkInBioProfile | null, catalog: number): LinkInBioProfile | null => {
  const appearance = profile?.appearance;
  if (!profile || !appearance || profileTemplateRelease(appearance.templateId) <= catalog) return profile;
  return { ...profile, appearance: { ...appearance, templateId: null } };
};

export const registerLinkInBioRoutes = (
  router: Router, authMiddleware: RequestHandler, store: LinkInBioStore, userStore?: UserStore,
  options: LinkInBioRouteOptions = {}
) => {
  // Premium store themes check the page owner's membership on every visit.
  // Keep that answer briefly, like the page itself, so a busy page does not
  // read the owner's plan for each visitor.
  const pageOwnerThemePlans = createTimedCache<SubscriptionPlan>({
    ttlMs: options.publicPageCacheMs ?? publishedPageCacheMs, maxEntries: 1_000, now: options.publicPageCacheNow
  });
  // The lookup answers undefined when it fails; that answer is not kept, so
  // the next visitor asks again instead of seeing the fallback theme for long.
  const readPageOwnerThemePlan = async (ownerId: string) => {
    try {
      return await pageOwnerThemePlans.read(ownerId, async () => {
        const plan = await readProfileThemePlan(options.subscriptionStore, { id: ownerId, provider: 'firebase' });
        if (plan === undefined) throw new Error('Page owner membership is unavailable');
        return plan;
      });
    } catch { return undefined; }
  };
  // publicPath stays /p/<slug> on the API host because installed apps accept
  // only that value. Newer apps prefer publicUrl when it is on a host they trust.
  const serialize = (profile: LinkInBioProfile | null, request: Request) => {
    const client = profileForClient(profile, readProfileCatalog(request));
    const baseUrl = options.publicStoreLinkBaseUrl;
    if (!client || !baseUrl) return client;
    return { ...client, publicUrl: client.publicPath ? publicStoreLinkUrl(baseUrl, client.slug) : null };
  };
  const decorationFiles = ['botanical-frame.png', 'forest.png', 'meadow.png', 'paper.png', 'letter-frame.png', 'collage-tape.png', 'gold-seal.png', 'tag-cord.png',
    ...profileTemplates.filter((template) => ['dimensional', 'cartoon', 'premium'].includes(template.category)).map((template) => `${template.id}.png`)];
  router.get('/profile-decorations/:file', (request, response) => {
    const file = request.params.file;
    if (typeof file !== 'string' || !decorationFiles.includes(file)) { response.status(404).end(); return; }
    response.set('Cache-Control', 'public, max-age=86400').set('X-Content-Type-Options', 'nosniff').type('image/png')
      .sendFile(fileURLToPath(new URL(`../../../assets/profile-decorations/${file}`, import.meta.url)), { dotfiles: 'allow' });
  });
  router.get('/profile-platforms/:file', (request, response) => {
    const file = request.params.file;
    if (typeof file !== 'string' || !Object.values(linkInBioPlatformLogoFiles).includes(file)) { response.status(404).end(); return; }
    response.set('Cache-Control', 'public, max-age=86400').set('X-Content-Type-Options', 'nosniff').type('image/png')
      .sendFile(fileURLToPath(new URL(`../../../assets/profile-platforms/${file}`, import.meta.url)), { dotfiles: 'allow' });
  });
  router.use('/link-in-bio', (_request, response, next) => {
    response.set('Cache-Control', 'no-store');
    response.vary(profileCatalogHeader);
    next();
  });
  router.get('/link-in-bio', authMiddleware, async (request, response) => {
    const user = readAuthUser(response.locals);
    if (!user) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    response.set('Cache-Control', 'no-store');
    try {
      response.json({ status: 'ok', profile: serialize(await store.getForUser(user.id), request) });
    } catch (error) { respondError(response, error); }
  });
  router.post('/link-in-bio/publish', authMiddleware, async (request, response) => {
    const user = readAuthUser(response.locals);
    if (!user) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    const input = readPublishInput(request.body);
    if (!input) {
      response.status(400).json({ status: 'error', code: 'LINK_IN_BIO_INVALID_INPUT', message: 'กรุณาตรวจชื่อร้าน ชื่อหน้าเว็บ และลิงก์ให้ถูกต้อง' });
      return;
    }
    response.set('Cache-Control', 'no-store');
    try {
      let plan: SubscriptionPlan | undefined;
      try { plan = await options.subscriptionStore?.getPlan(user); } catch { /* Fail closed below. */ }
      const maxProfileLinks = plan ? maxProfileLinksByPlan[plan] : undefined;
      if (!plan || typeof maxProfileLinks !== 'number') {
        throw new LinkInBioError(503, 'LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE', 'ตรวจสอบสิทธิ์ลิงก์ร้านไม่ได้ กรุณาลองใหม่ภายหลัง');
      }
      if (input.links.length > maxProfileLinks) {
        response.status(403).json({
          status: 'error', code: 'LINK_IN_BIO_LINK_LIMIT_EXCEEDED',
          message: `แพ็กเกจ ${readPlanLabel(plan)} เปิดใช้ลิงก์ร้านได้สูงสุด ${maxProfileLinks} ลิงก์ กรุณาเลือกเปิดใช้ไม่เกินสิทธิ์ก่อนเผยแพร่`,
          plan, maxProfileLinks, requestedLinks: input.links.length
        });
        return;
      }
      await userStore?.ensure(user);
      const imageGuard: { release?: () => Promise<void> } = {};
      const commit = async () => {
        let publishInput = input;
        const catalog = readProfileCatalog(request);
        const legacyFallback = catalog < profileTemplateCatalogVersion &&
          input.appearance?.themeId === 'minimal' && input.appearance.templateId === null;
        const requestedPremium = profileThemeRequiresMembership(input.appearance);
        const themePlan = requestedPremium ? await readProfileThemePlan(options.subscriptionStore, user) : undefined;
        const canSelectPremium = hasPaidProfileThemeMembership(themePlan);
        const previous = input.appearance === undefined || legacyFallback || (requestedPremium && !canSelectPremium)
          ? await store.getForUser(user.id) : null;
        const storedAppearance = normalizeStoredLinkInBioAppearance(previous?.appearance, input.links);
        // Only a saved template this client cannot see makes a null-template
        // snapshot ambiguous; templates it knows remain explicit replacements.
        if (legacyFallback && profileTemplateRelease(storedAppearance.templateId) > catalog) {
          if (JSON.stringify(input.appearance) !== JSON.stringify({ ...storedAppearance, templateId: null })) {
            // A legacy client cannot distinguish an edited fallback from a stale
            // snapshot. Refuse both rather than silently removing a newer theme.
            throw new LinkInBioError(409, 'LINK_IN_BIO_APPEARANCE_CONFLICT',
              'รูปแบบหน้าเว็บเปลี่ยนไป กรุณาโหลดข้อมูลใหม่หรืออัปเดตแอปก่อนบันทึกอีกครั้ง');
          }
          // Exact fallback replay is a no-op on styling. Omit it from the atomic
          // write just like a legacy request without appearance. Known classic
          // IDs and distinct legacy themes remain explicit replacements;
          // current-catalog clients can explicitly clear templateId with null.
          publishInput = { ...input, appearance: undefined };
        }
        const appearance = publishInput.appearance ?? storedAppearance;
        if (publishInput.appearance && profileThemeRequiresMembership(appearance) && !canSelectPremium &&
            (!previous || !samePremiumProfileStyling(storedAppearance, appearance))) {
          if (themePlan === undefined) {
            throw new LinkInBioError(503, 'LINK_IN_BIO_ENTITLEMENTS_UNAVAILABLE', 'ตรวจสอบสิทธิ์ธีมหน้าร้านไม่ได้ กรุณาลองใหม่ภายหลัง');
          }
          throw new LinkInBioError(403, 'LINK_IN_BIO_PREMIUM_THEME_REQUIRED', 'ธีมนี้ใช้ได้สำหรับสมาชิก Starter, Pro หรือ Business ที่ยังใช้งานอยู่');
        }
        if (appearance.logoKey || appearance.coverKey || appearance.background.imageKey) {
          if (!options.validateImages) throw new LinkInBioError(400, 'LINK_IN_BIO_IMAGE_INVALID', 'ระบบรูปหน้าโปรไฟล์ยังไม่พร้อม กรุณานำรูปออกก่อนเผยแพร่');
        }
        const releaseImages = await options.validateImages?.(user.id, appearance);
        imageGuard.release = typeof releaseImages === 'function' ? releaseImages : undefined;
        // Omitted appearance remains omitted at the atomic store update, so an
        // older client cannot overwrite a concurrent appearance customization.
        const validateCurrentAppearance = publishInput.appearance && profileThemeRequiresMembership(appearance) && !canSelectPremium
          ? (current: LinkInBioProfile | null): undefined => {
            const currentAppearance = normalizeStoredLinkInBioAppearance(current?.appearance, input.links);
            if (!current || !samePremiumProfileStyling(currentAppearance, appearance)) {
              throw new LinkInBioError(409, 'LINK_IN_BIO_APPEARANCE_CONFLICT', 'รูปแบบหน้าเว็บเปลี่ยนไป กรุณาโหลดข้อมูลล่าสุดก่อนเผยแพร่');
            }
            return undefined;
          } : undefined;
        const published = validateCurrentAppearance
          ? await store.publish({ ...publishInput, userId: user.id }, { validateCurrentAppearance })
          : await store.publish({ ...publishInput, userId: user.id });
        // One owner's validate and write run one at a time under the owner
        // image lock, so with this write confirmed no other publish of this
        // owner is between its validate and its write. Every older publication
        // reference belongs to a finished request: accepted, refused, or
        // uncertain but now superseded by this confirmed profile, which pruning
        // re-reads before it deletes anything.
        try { await options.releasePublicationGuards?.(user.id); } catch { /* The publication is already accepted. */ }
        return published;
      };
      // The same image-owner guard protects pruning and this validate/write
      // boundary. Cleanup below runs after release to avoid a nested lock.
      let profile: LinkInBioProfile;
      try {
        profile = options.withImageMutation
          ? await options.withImageMutation(user.id, commit)
          : await commit();
      } catch (error) {
        // A refusal (4xx) means nothing was written, so this publish needs no
        // image guard. Keep it for any other failure, which may be uncertain.
        if (error instanceof LinkInBioError && error.statusCode >= 400 && error.statusCode < 500) {
          try { await imageGuard.release?.(); } catch { /* Answer the original refusal. */ }
        }
        throw error;
      }
      // Keep guards after an uncertain write. After a confirmed commit, SQL
      // pruning also checks the persisted profile before claiming an image.
      try { await imageGuard.release?.(); } catch { /* Publication is already accepted. */ }
      // A cleanup failure after the commit cannot change publication success.
      try { await options.onPublished?.(user.id, profile); } catch { /* The page is already committed. */ }
      response.json({ status: 'ok', profile: serialize(profile, request) });
    } catch (error) { respondError(response, error); }
  });
  router.delete('/link-in-bio/publish', authMiddleware, async (request, response) => {
    const user = readAuthUser(response.locals);
    if (!user) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    response.set('Cache-Control', 'no-store');
    try {
      response.json({ status: 'ok', profile: serialize(await store.unpublish(user.id), request) });
    } catch (error) { respondError(response, error); }
  });
  router.get('/p/:slug', async (request, response) => {
    response.set('Cache-Control', 'no-store');
    response.vary('Accept-Language');
    const language = readPublicPageLanguage(request);
    const text = linkInBioLocalizations[language];
    const slug = request.params.slug;
    if (typeof slug !== 'string' || !slugPattern.test(slug)) { response.status(404).type('text').send(text.notFound); return; }
    try {
      const snapshot = store.getPublishedWithOwnerBySlug ? await store.getPublishedWithOwnerBySlug(slug) : undefined;
      const profile = store.getPublishedWithOwnerBySlug ? snapshot?.profile ?? null : await store.getPublishedBySlug(slug);
      if (!profile) { response.status(404).type('text').send(text.notFound); return; }
      let rendered = profile;
      if (profileThemeRequiresMembership(profile.appearance)) {
        const themePlan = snapshot?.userId ? await readPageOwnerThemePlan(snapshot.userId) : undefined;
        if (!hasPaidProfileThemeMembership(themePlan)) {
          rendered = { ...profile, appearance: createFreeProfileThemeAppearance(
            normalizeStoredLinkInBioAppearance(profile.appearance, profile.links)) };
        }
      }
      const nonce = randomBytes(18).toString('base64');
      response.set('Content-Security-Policy', `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'self'; font-src 'self'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`);
      response.type('html').send(renderLinkInBioPage(rendered, nonce, language));
    } catch (error) { respondError(response, error); }
  });
};
