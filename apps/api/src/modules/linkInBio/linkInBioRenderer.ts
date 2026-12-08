import { linkInBioFonts, normalizeStoredLinkInBioAppearance, readLinkInBioColor, type LinkInBioAppearance, type LinkInBioFont, type LinkInBioTextStyle } from './linkInBioAppearance.js';
import type { LinkInBioProfile } from './linkInBioStore.js';
import { getLinkInBioPlatformLogoGeometry, linkInBioPlatformLogoFiles, type LinkInBioBrandIcon } from './linkInBioPlatformLogos.js';
import { readLinkInBioUrl, resolveLinkInBioIcon } from './linkInBioDestinations.js';
import { isDecoratedLinkInBioTheme, linkInBioThemeStyles, renderLinkInBioDecorations } from './linkInBioThemeStyles.js';
import { getProfileTemplate } from './profileTemplateCatalog.generated.js';
import { linkInBioTemplateStyles } from './linkInBioTemplateStyles.js';
import { fillsLastLinkRow, hasCustomProfileTemplateBackground, isDefaultPortraitSecondaryLink, profileTemplateLinkFill } from './linkInBioCompositionStyles.js';
import { linkInBioLocalizations, type LinkInBioLanguage } from './linkInBioLocalizations.js';
import { accountDeletionSupportEmail as supportEmail } from '../account/accountDeletionPage.js';
import { postDeeWebsiteUrl } from '../legal/officialWebsite.js';

const escapeHtml = (value: string) => value.replace(/[&<>"']/g, (character) => ({
  '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
})[character]!);
// Phone numbers wrap as one unit, splitting only when wider than the whole line.
const phoneNumber = /(\+?\d[\d -]{6,}\d)/;
const escapeText = (value: string) => value.split(phoneNumber)
  .map((part, index) => index % 2 ? `<span class="keep-together">${escapeHtml(part)}</span>` : escapeHtml(part)).join('');
// Most Thai shop names start with "ร้าน" and a lone ร reads like a Latin S in
// loopless fonts, so the initial comes from the name itself. A leading vowel
// (เ แ โ ใ ไ) is skipped in favor of the consonant it belongs to.
export const linkInBioAvatarInitial = (storeName: string) => {
  const name = storeName.trim();
  const characters = Array.from(name.replace(/^ร้าน\s*/u, '') || name);
  return characters.find((character) => /[\p{L}\p{N}]/u.test(character) && !/[\u0e40-\u0e44]/u.test(character))
    ?? characters[0] ?? 'ร';
};
const fontFamily = (font: LinkInBioFont) => font === 'system' ? 'system-ui,-apple-system,sans-serif' : `"${font === 'prompt' ? 'Prompt' : 'Anuphan'}",system-ui,sans-serif`;
const textStyle = (style: LinkInBioTextStyle) => `color:${style.color};font-family:${fontFamily(style.font)}`;
const cssNumber = (value: number) => Number(value.toFixed(6));
const platformLogoStyles = (Object.keys(linkInBioPlatformLogoFiles) as LinkInBioBrandIcon[]).map((icon) => {
  const geometry = getLinkInBioPlatformLogoGeometry(icon);
  return `.platform-icon[data-icon="${icon}"] img{width:${cssNumber(geometry.width)}px;height:${cssNumber(geometry.height)}px;left:${cssNumber(geometry.left)}px;top:${cssNumber(geometry.top)}px}`;
}).join('\n');
const contactVectors = {
  website: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a16 16 0 0 1 0 18 16 16 0 0 1 0-18Z"/>',
  email: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 6 9 7 9-7"/>',
  phone: '<path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72c.13.96.36 1.9.69 2.79a2 2 0 0 1-.45 2.11L8.09 9.89a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45c.9.33 1.84.56 2.8.69A2 2 0 0 1 22 16.92Z"/>'
} as const;
const contactVector = (icon: keyof typeof contactVectors) => `<svg width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" focusable="false">${contactVectors[icon]}</svg>`;
const outboundArrow = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" focusable="false"><path d="M7 17 17 7M7 7h10v10"/></svg>';

// Every public page carries a way to report it (App Store guideline 1.2).
// Themes style bare links as buttons with selectors of up to three attributes,
// so the report link resets every property through an id selector, which
// outranks any of them, and it is the last rule in the sheet.
const reportLinkStyles = '#report-link{all:unset;display:block;margin-top:6px;color:inherit;font:inherit;'
  + 'text-decoration:underline;cursor:pointer}#report-link::before,#report-link::after{content:none}'
  + '#report-link:focus-visible{outline:2px solid currentColor;outline-offset:2px}';
// The footer line names PostDee and opens the website in a new tab, so the
// shopper keeps the seller's page (2026-12-08). It is reset like the report
// link, and its padding keeps the two small links far enough apart to tap.
const postDeeLinkStyles = '#postdee-link{all:unset;display:block;padding:4px 0;color:inherit;font:inherit;'
  + 'text-decoration:underline;cursor:pointer}#postdee-link::before,#postdee-link::after{content:none}'
  + '#postdee-link:focus-visible{outline:2px solid currentColor;outline-offset:2px}';
const postDeeLink = (label: string) =>
  `<a id="postdee-link" href="${postDeeWebsiteUrl}" target="_blank" rel="noopener">${escapeHtml(label)}</a>`;
const reportLink = (slug: string, label: string) => {
  const subject = encodeURIComponent(`PostDee store page report: ${slug}`);
  const body = encodeURIComponent(`Page: /p/${slug}
What is wrong with this page:
`);
  return `<a id="report-link" href="mailto:${supportEmail}?subject=${subject}&amp;body=${body}">${escapeHtml(label)}</a>`;
};

export type LinkInBioPageOptions = {
  // Origin of the short store links (PUBLIC_STORE_LINK_BASE_URL). Link
  // previews need absolute addresses, so og:url and og:image need it.
  publicBaseUrl?: string;
};

// Open Graph and Twitter card tags, so a store link shared in LINE, Facebook
// or X shows the store name, its description and its picture (2026-12-08).
// The picture is the page's own public cover (else logo) address, never a
// storage key, and only when the page shows that picture.
const renderShareMeta = (profile: LinkInBioProfile, appearance: LinkInBioAppearance,
  text: (typeof linkInBioLocalizations)[LinkInBioLanguage], publicBaseUrl: string | undefined) => {
  const description = (appearance.description || text.defaultDescription).replace(/\s+/g, ' ').trim();
  const pageUrl = publicBaseUrl ? `${publicBaseUrl}/${encodeURIComponent(profile.slug)}` : undefined;
  const slot = appearance.coverKey ? 'cover' : appearance.logoKey ? 'logo' : undefined;
  const image = publicBaseUrl && slot ? {
    url: `${publicBaseUrl}/p/${encodeURIComponent(profile.slug)}/images/${slot}`,
    alt: slot === 'cover' ? text.coverAlt(profile.storeName) : text.logoAlt(profile.storeName)
  } : undefined;
  const meta = (attribute: 'name' | 'property', key: string, value: string) =>
    `<meta ${attribute}="${key}" content="${escapeHtml(value)}">`;
  return [
    meta('name', 'description', description),
    meta('property', 'og:type', 'website'),
    meta('property', 'og:site_name', 'PostDee'),
    meta('property', 'og:title', profile.storeName),
    meta('property', 'og:description', description),
    ...(pageUrl ? [meta('property', 'og:url', pageUrl), `<link rel="canonical" href="${escapeHtml(pageUrl)}">`] : []),
    ...(image ? [meta('property', 'og:image', image.url), meta('property', 'og:image:type', 'image/png'),
      meta('property', 'og:image:alt', image.alt)] : []),
    meta('name', 'twitter:card', slot === 'cover' && image ? 'summary_large_image' : 'summary'),
    meta('name', 'twitter:title', profile.storeName),
    meta('name', 'twitter:description', description),
    ...(image ? [meta('name', 'twitter:image', image.url), meta('name', 'twitter:image:alt', image.alt)] : [])
  ].join('\n');
};

export const renderLinkInBioPage = (profile: LinkInBioProfile, nonce: string, language: LinkInBioLanguage = 'en',
  options: LinkInBioPageOptions = {}) => {
  const text = linkInBioLocalizations[language];
  const appearance = normalizeStoredLinkInBioAppearance(profile.appearance, profile.links);
  const template = getProfileTemplate(appearance.templateId);
  const decorated = Boolean(template) || isDecoratedLinkInBioTheme(appearance.themeId);
  const effects = appearance.effects;
  const imagePath = (slot: 'logo' | 'cover' | 'background') => `/p/${encodeURIComponent(profile.slug)}/images/${slot}`;
  const radius = { rounded: '14px', pill: '999px', square: '4px' }[appearance.buttonRadius];
  let background = `background:${appearance.background.color}`;
  if (appearance.background.mode === 'gradient') {
    background = `background:linear-gradient(135deg,${appearance.background.color},${appearance.background.gradientColor});background-attachment:fixed`;
  } else if (appearance.background.mode === 'image' && appearance.background.imageKey) {
    const color = appearance.background.color;
    background = `background-color:${color};background-image:linear-gradient(rgba(0,0,0,${appearance.background.overlay / 100}),rgba(0,0,0,${appearance.background.overlay / 100})),url("${imagePath('background')}");background-size:cover;background-position:center;background-attachment:fixed`;
  }
  let styleCategory: string | undefined;
  let stylePosition = 0;
  const railOutlineLinks = new Set<number>();
  const filledHairlineLinks = new Set<number>();
  const hairline = template && ['editorial', 'scallop', 'botanical', 'seal', 'rail', 'notebook'].includes(template.layout.composition);
  const linkStyles = profile.links.map((link, index) => {
    const category = link.category?.trim() ?? '';
    if (category && category !== styleCategory) stylePosition = 0;
    const rhythm = stylePosition++ % 4;
    styleCategory = category;
    const customButtonColor = readLinkInBioColor(link.buttonColor);
    const customTextColor = readLinkInBioColor(link.textColor);
    const secondaryPortrait = isDefaultPortraitSecondaryLink(appearance, customButtonColor, Boolean(customTextColor), index);
    const color = customTextColor ?? (secondaryPortrait ? appearance.nameStyle.color : appearance.buttonStyle.color);
    const buttonColor = customButtonColor ?? appearance.buttonColor;
    const fill = profileTemplateLinkFill(appearance, color, customButtonColor, Boolean(customTextColor), rhythm, index);
    if (template?.layout.composition === 'rail' && fill === 'transparent') railOutlineLinks.add(index);
    if (hairline && fill !== 'transparent') filledHairlineLinks.add(index);
    const font = linkInBioFonts.includes(link.font as LinkInBioFont) ? link.font! : appearance.buttonStyle.font;
    return `.link-${index}{color:${color};background:${fill};font-family:${fontFamily(font)}${template ? `;--pd-link-button:${buttonColor};--pd-link-text:${color}` : ''}}`;
  }).join('\n');
  // A heading starts a new grid run, so count each run to find a lone last tile.
  const runLengths: number[] = [];
  profile.links.forEach((link, index) => {
    const category = link.category?.trim() ?? '';
    if (index === 0 || (category && category !== (profile.links[index - 1]!.category?.trim() ?? ''))) runLengths.push(0);
    runLengths[runLengths.length - 1]!++;
  });
  let currentCategory: string | undefined;
  let categoryPosition = 0;
  let run = -1;
  const links = profile.links.map((link, index) => {
    const category = link.category?.trim() ?? '';
    const heading = category && category !== currentCategory ? `<li class="category">${escapeHtml(category)}</li>` : '';
    if (heading || index === 0) run++;
    if (heading) categoryPosition = 0;
    const fillRow = Boolean(template) && fillsLastLinkRow(template!.layout.composition, categoryPosition, runLengths[run]!);
    const rhythm = categoryPosition++ % 4;
    currentCategory = category;
    const featured = link.id === appearance.featuredLinkId;
    const icon = resolveLinkInBioIcon(link);
    // The transparent YouTube replacement must not reuse the old one-day image cache.
    const revision = icon === 'youtube' ? '?v=2' : '';
    const isBrand = Object.hasOwn(linkInBioPlatformLogoFiles, icon);
    const logo = isBrand ? `<img src="/profile-platforms/${linkInBioPlatformLogoFiles[icon as LinkInBioBrandIcon]}${revision}" width="40" height="40" alt="">`
      : icon === 'link' ? '↗' : contactVector(icon as keyof typeof contactVectors);
    const destination = readLinkInBioUrl(link.url);
    const target = destination?.startsWith('mailto:') || destination?.startsWith('tel:') ? '' : ' target="_blank" rel="noopener noreferrer"';
    const animateFeatured = effects.featured && (featured || (!appearance.featuredLinkId && index === 0));
    return `${heading}<li class="link-item${effects.entrance ? ' entrance' : ''}${fillRow ? ' fill-row' : ''}"${template ? ` data-position="${index + 1}" data-rhythm="${rhythm}"` : ''}><a class="link-${index}${featured ? ' featured' : ''}${animateFeatured ? ' motion-featured' : ''}${template && readLinkInBioColor(link.buttonColor) ? ' custom-button' : ''}${railOutlineLinks.has(index) ? ' rail-outline' : ''}${filledHairlineLinks.has(index) ? ' filled-button' : ''}" href="${escapeHtml(destination ?? link.url)}"${target}>${template ? `<span class="link-number" aria-hidden="true">${String(index + 1).padStart(2, '0')}</span>` : ''}<span class="platform-icon${isBrand ? ' brand-logo' : ''}" data-icon="${icon}" aria-hidden="true">${logo}</span><span class="link-copy">${featured && appearance.featuredLabel ? `<span class="featured-label">${escapeHtml(appearance.featuredLabel)}</span>` : ''}<span>${escapeText(link.title)}</span>${!template && appearance.themeId === 'cards' ? `<span class="link-cta">${text.openLink}</span>` : ''}</span><span class="arrow" aria-hidden="true">${decorated ? outboundArrow : '↗'}</span></a></li>`;
  }).join('');
  const customBackground = hasCustomProfileTemplateBackground(appearance);
  const dimensional = template?.category === 'dimensional';
  const cartoon = template?.category === 'cartoon';
  const premium = template?.category === 'premium';
  // A shop sign or a pinned photo holds the cartoon avatar in two layouts.
  const cartoonFrame = cartoon && template ? ({ signboard: 'profile-cartoon-sign', pinboard: 'profile-cartoon-photo' } as Record<string, string>)[template.layout.composition] : undefined;
  const templateAttributes = template ? ` data-template="${template.id}"${dimensional || cartoon || premium ? ` data-template-category="${template.category}"` : ''} data-custom-background="${customBackground}"${(['header', 'links', 'button', 'decoration', 'avatar', 'composition'] as const).map((field) => ` data-${field}="${template.layout[field]}"`).join('')}` : '';
  const cover = appearance.coverKey ? `<img class="cover${dimensional ? ' profile-3d-cover' : cartoon ? ' profile-cartoon-cover' : premium ? ' profile-premium-cover' : ''}" src="${imagePath('cover')}" alt="${escapeHtml(text.coverAlt(profile.storeName))}">`
    : template?.layout.composition === 'torn' ? '<div class="cover cover-fallback" aria-hidden="true"></div>' : '';
  const avatar = appearance.logoKey ? `<img class="logo" src="${imagePath('logo')}" alt="${escapeHtml(text.logoAlt(profile.storeName))}">`
    : decorated ? `<div class="logo avatar-initial" aria-hidden="true">${escapeHtml(linkInBioAvatarInitial(profile.storeName))}</div>` : '';
  const arch = template?.layout.composition === 'arch';
  // Premium pictures sit in an arched window or a framed panel in two layouts.
  const premiumFrame = premium && template ? ({ portal: 'profile-premium-arch', vitrine: 'profile-premium-frame' } as Record<string, string>)[template.layout.composition] : undefined;
  const premiumPicture = premium && template ? cover || `<img class="profile-premium-art" src="/profile-decorations/${template.id}.png" alt="" aria-hidden="true">` : '';
  // Artwork is catalog-owned decoration. The owner's avatar and all text stay
  // native HTML, so changing a logo or theme never bakes content into an image.
  const profileAvatar = dimensional
    ? `<div class="profile-3d-hero">${cover || `<img class="profile-3d-art" src="/profile-decorations/${template.id}.png" alt="" aria-hidden="true">`}${avatar}</div>`
    : cartoon ? `<div class="profile-cartoon-hero">${cover || `<img class="profile-cartoon-art" src="/profile-decorations/${template.id}.png" alt="" aria-hidden="true">`}${cartoonFrame ? `<span class="${cartoonFrame}">${avatar}</span>` : avatar}</div>`
      : premium ? `<div class="profile-premium-hero">${premiumFrame ? `<span class="${premiumFrame}">${premiumPicture}</span>` : premiumPicture}${avatar}</div>`
      : arch ? `<div class="arch-hero">${cover}${avatar}</div>` : avatar;
  return `<!doctype html>
<html lang="${language}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer"><title>${escapeHtml(profile.storeName)} | PostDee</title>
${renderShareMeta(profile, appearance, text, options.publicBaseUrl)}
<style nonce="${nonce}">
@font-face{font-family:Anuphan;font-style:normal;font-weight:400;font-display:swap;src:url('/profile-fonts/anuphan-regular.ttf') format('truetype')}
@font-face{font-family:Anuphan;font-style:normal;font-weight:600;font-display:swap;src:url('/profile-fonts/anuphan-semibold.ttf') format('truetype')}
@font-face{font-family:Prompt;font-style:normal;font-weight:400;font-display:swap;src:url('/profile-fonts/prompt-regular.ttf') format('truetype')}
@font-face{font-family:Prompt;font-style:normal;font-weight:600;font-display:swap;src:url('/profile-fonts/prompt-semibold.ttf') format('truetype')}
*{box-sizing:border-box}body{margin:0;${background};font-family:Anuphan,system-ui,sans-serif;line-height:1.6;min-height:100vh;isolation:isolate}
main{position:relative;z-index:1;width:min(100% - 32px,520px);margin:48px auto;padding:32px 24px;border:1px solid rgba(128,128,128,.18);border-radius:24px;background:${appearance.surfaceColor};box-shadow:0 12px 32px rgba(0,0,0,.06);overflow:hidden}
.brand{${textStyle(appearance.brandStyle)};font-size:13px;font-weight:600;letter-spacing:1px}.cover{display:block;width:calc(100% + 48px);margin:-32px -24px 24px;max-height:220px;object-fit:cover}.logo{display:block;width:88px;height:88px;object-fit:cover;border-radius:24px;margin:0 0 18px}
h1{${textStyle(appearance.nameStyle)};font-size:28px;font-weight:600;line-height:1.4;overflow-wrap:anywhere;margin:16px 0 8px}.description{${textStyle(appearance.descriptionStyle)};white-space:pre-line;overflow-wrap:anywhere;margin:0 0 28px}
ul{list-style:none;padding:0;margin:0;display:grid;gap:12px}.category{${textStyle(appearance.categoryStyle)};font-size:14px;font-weight:600;overflow-wrap:anywhere;margin:12px 0 0}a{display:flex;align-items:center;gap:12px;border-radius:${radius};padding:16px 20px;text-decoration:none;font-weight:600;overflow-wrap:anywhere;min-width:0}
a:hover .link-copy{text-decoration:underline}a:focus-visible{outline:3px solid #d5a22f;outline-offset:4px}.platform-icon{display:flex;align-items:center;justify-content:center;flex-shrink:0;width:40px;height:40px;border-radius:10px;background:rgba(255,255,255,.14);font-family:system-ui,sans-serif;font-size:18px}.platform-icon.brand-logo{background:transparent;position:relative;overflow:hidden;border-radius:0}.platform-icon img{position:absolute;display:block;max-width:none;object-fit:contain;pointer-events:none}.link-copy{display:flex;flex-direction:column;min-width:0;flex:1}.arrow{flex-shrink:0}.featured{box-shadow:inset 0 0 0 2px currentColor}.featured-label{font-size:11px;font-weight:400}.keep-together{display:inline-block;max-width:100%}footer{${textStyle(appearance.brandStyle)};text-align:center;font-size:12px;margin-top:28px}
${platformLogoStyles}
${linkStyles}
@media(max-width:400px){main{margin:24px auto;padding:24px 18px}h1{font-size:24px}.cover{width:calc(100% + 36px);margin:-24px -18px 24px}a{padding:14px 16px}}
${linkInBioThemeStyles(appearance)}
${linkInBioTemplateStyles(appearance)}
.background-motion{${background}}
${postDeeLinkStyles}
${reportLinkStyles}
</style></head><body data-theme="${appearance.themeId}"${templateAttributes}>${effects.background ? '<div class="background-motion"></div>' : ''}${renderLinkInBioDecorations(effects.stickers)}<main>${arch || dimensional || cartoon || premium ? '' : cover}<header class="profile-header">${template ? '' : '<div class="brand">PostDee</div>'}${profileAvatar}${template ? '<div class="profile-copy">' : ''}<h1>${escapeHtml(profile.storeName)}</h1>
<p class="description">${escapeText(appearance.description || text.defaultDescription)}</p>${template ? '</div>' : ''}</header><ul>${links}</ul>
<footer>${postDeeLink(text.footer)}${reportLink(profile.slug, text.report)}</footer></main></body></html>`;
};
