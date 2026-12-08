import type { Request } from 'express';

import { APP_LANGUAGE_ALIASES, canonicalAppLanguage } from '../shared/appLanguage.js';
import type { LinkInBioLanguage } from './linkInBioLocalizations.js';

// A wildcard range falls back only to the languages the store page offered
// before Japanese; a visitor sees Japanese only after naming it.
const wildcardPageLanguages: readonly LinkInBioLanguage[] = ['en', 'th', 'vi', 'tl'];

/**
 * The language of a public store page (and its not-found page) from the
 * visitor's Accept-Language header; English when nothing supported is named.
 */
export const readPublicPageLanguage = (request: Request): LinkInBioLanguage => {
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
