import { readFile } from 'node:fs/promises';
import { describe, expect, it } from 'vitest';
import { APP_LANGUAGES, APP_LANGUAGE_ALIASES, canonicalAppLanguage, normalizeAppLanguage } from './appLanguage.js';

describe('app language normalization', () => {
  it.each([
    ['th', 'th'], ['en', 'en'], ['en-US', 'en'], ['TH-th', 'th'],
    ['th_TH', 'th'], ['ja', 'ja'], ['ja-JP', 'ja'], ['ko', 'en'], [' fr-FR ', 'en'], ['', 'en'],
    [undefined, null], [null, null], [42, 'en'],
    ['vi-VN', 'vi'], ['fil-PH', 'tl'], ['TL', 'tl'], ['constructor', 'en'],
    ['es-419', 'es'], ['ES_mx', 'es'], ['pt-BR', 'pt'], ['pt-PT', 'pt']
  ])('normalizes %s to %s', (input, expected) => {
    expect(normalizeAppLanguage(input)).toBe(expected);
  });

  it('maps bare codes and aliases, and nothing else', () => {
    expect(canonicalAppLanguage('fil')).toBe('tl');
    expect(canonicalAppLanguage('VI')).toBe('vi');
    expect(canonicalAppLanguage('JA')).toBe('ja');
    expect(canonicalAppLanguage('es')).toBe('es');
    expect(canonicalAppLanguage('PT')).toBe('pt');
    expect(canonicalAppLanguage('ko')).toBeNull();
    expect(canonicalAppLanguage('*')).toBeNull();
  });
});

describe('language registry stays in step with the app', () => {
  it('lists the same languages and aliases as the app registry', async () => {
    const dart = await readFile(
      new URL('../../../../mobile/lib/core/localization/postdee_ui_languages.dart', import.meta.url),
      'utf8'
    );
    const registry = dart.slice(dart.indexOf('const postDeeUiLanguages'));
    // Comment lines between entries are allowed.
    const entries = [...registry.matchAll(/PostDeeUiLanguage\(([\s\S]*?)\)(?=,\s*(?:\/\/[^\n]*\n\s*)*(?:PostDeeUiLanguage|\]))/g)]
      .map(match => match[1]);
    const appCodes = entries.map(entry => /code:\s*'([^']+)'/.exec(entry)?.[1]);
    const appAliases = entries.flatMap(entry => {
      const code = /code:\s*'([^']+)'/.exec(entry)?.[1];
      const list = /aliases:\s*\[([^\]]*)\]/.exec(entry)?.[1] ?? '';
      return [...list.matchAll(/'([^']+)'/g)].map(alias => [alias[1], code]);
    });

    expect([...appCodes].sort()).toEqual([...APP_LANGUAGES].sort());
    expect(Object.fromEntries(appAliases)).toEqual(Object.fromEntries(APP_LANGUAGE_ALIASES));
  });
});
