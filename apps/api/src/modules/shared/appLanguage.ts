/**
 * Interface languages the API writes copy in (push notifications, the
 * public store page). Keep this list in step with the app's language
 * registry (`apps/mobile/lib/core/localization/postdee_ui_languages.dart`).
 * The order is the public page's wildcard fallback order, English first.
 * To add a language, see `docs/ADDING_A_UI_LANGUAGE.md`: adding it here makes
 * TypeScript point at every per-language copy table that needs a translation.
 */
export const APP_LANGUAGES = ['en', 'th', 'vi', 'tl', 'ja', 'es', 'pt'] as const;

export type AppLanguage = (typeof APP_LANGUAGES)[number];

/** Older or regional codes that mean an interface language. */
export const APP_LANGUAGE_ALIASES: ReadonlyMap<string, AppLanguage> = new Map([['fil', 'tl']]);

/** The interface language for a bare language code or alias, else null. */
export const canonicalAppLanguage = (code: string): AppLanguage | null => {
  const lower = code.toLowerCase();
  const language = APP_LANGUAGE_ALIASES.get(lower) ?? lower;
  return (APP_LANGUAGES as readonly string[]).includes(language) ? (language as AppLanguage) : null;
};

/** Missing language preserves old clients; unsupported languages use English. */
export const normalizeAppLanguage = (value: unknown): AppLanguage | null => {
  if (value === undefined || value === null) return null;
  const language = typeof value === 'string' ? value.trim().toLowerCase().split(/[-_]/)[0] : '';
  return canonicalAppLanguage(language) ?? 'en';
};
