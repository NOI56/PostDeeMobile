import { captionLanguageCatalog } from './captionLanguages.generated.js';

// Script helpers for the caption checks that run after the AI answers. They
// are a script sanity check, not language identification: several supported
// languages share Latin, and Chinese and Japanese can share Han.

const scriptClass = (scripts: readonly string[]) => scripts.map((script) => `\\p{Script=${script}}`).join('|');

/** One character of a catalog language's own scripts. */
export const captionLanguageScripts = new Map<string, RegExp>(captionLanguageCatalog.map(({ code, scripts }) =>
  [code, new RegExp(scriptClass(scripts), 'u')]));

const letter = /\p{L}/u;
const latinLetter = /\p{Script=Latin}/u;
// One character of these scripts says about as much as two alphabet letters.
const denseScriptLetter = /\p{Script=Han}|\p{Script=Hiragana}|\p{Script=Katakana}|\p{Script=Hangul}/u;

/**
 * Letters of `text` split three ways: the caption language's own scripts,
 * Latin (brand and model names appear in any caption), and every other
 * script. `known` is false for a language outside the catalog.
 */
export const countCaptionLetters = (text: string, language: string | undefined) => {
  const own = language ? captionLanguageScripts.get(language) : undefined;
  const count = { known: own !== undefined, own: 0, latin: 0, foreign: 0 };
  for (const character of text) {
    if (!letter.test(character)) continue;
    if (own?.test(character)) count.own += 1;
    else if (latinLetter.test(character)) count.latin += 1;
    else count.foreign += 1;
  }
  return count;
};

// About one short sentence: 30 alphabet letters or 15 Han, kana or Hangul
// characters. A price tag, a product name or a few heading words stay under it.
const onScreenLanguageWeight = 30;

/**
 * True when the readable text holds enough letters of `language`'s scripts to
 * set the caption language for a clip without speech. The evidence stage
 * names the language; this only refuses a name the text does not support.
 */
export const onScreenTextCarriesLanguage = (visibleText: readonly string[], language: string) => {
  const own = captionLanguageScripts.get(language);
  if (!own) return false;
  let weight = 0;
  for (const character of visibleText.join(' ')) {
    if (letter.test(character) && own.test(character)) weight += denseScriptLetter.test(character) ? 2 : 1;
  }
  return weight >= onScreenLanguageWeight;
};

const betweenWords = /[^\p{L}\p{M}\p{N}]+/gu;

/**
 * The clip's own spelling of a hashtag or keyword that joins words the clip
 * shows apart, such as "#NovaSoundPro" for "NovaSound Pro" on screen. The
 * match must cover whole words. `label` is lowercase without the leading #.
 */
export const findJoinedSourceSpelling = (label: string, source: string) => {
  const wanted = label.replace(betweenWords, '');
  if (!wanted) return undefined;
  let joined = '';
  const startsWord: boolean[] = [];
  const endsWord: boolean[] = [];
  for (const word of source.normalize('NFC').split(betweenWords)) {
    for (let index = 0; index < word.length; index += 1) {
      startsWord.push(index === 0);
      endsWord.push(index === word.length - 1);
    }
    joined += word;
  }
  const lower = joined.toLowerCase();
  // A few letters change length in lowercase; positions would no longer line up.
  if (lower.length !== joined.length) return undefined;
  for (let index = lower.indexOf(wanted); index >= 0; index = lower.indexOf(wanted, index + 1)) {
    const last = index + wanted.length - 1;
    if (startsWord[index] && endsWord[last]) return joined.slice(index, last + 1);
  }
  return undefined;
};
