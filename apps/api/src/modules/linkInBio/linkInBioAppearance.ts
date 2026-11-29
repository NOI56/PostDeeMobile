import { profilePlatformIds, type ProfilePlatformId } from './profilePlatformCatalog.generated.js';
import { getProfileTemplate } from './profileTemplateCatalog.generated.js';

export type LinkInBioFont = 'anuphan' | 'prompt' | 'system';
export type LinkInBioIcon = 'auto' | 'link' | 'website' | 'email' | 'phone' | ProfilePlatformId;
export type LinkInBioTheme = 'minimal' | 'shop' | 'pastel' | 'dark' | 'pink' | 'garden' | 'cards';
export type LinkInBioEffects = { background: boolean; entrance: boolean; featured: boolean; stickers: 'none' | 'hearts' | 'flowers' | 'sparkles' };
export type LinkInBioTextStyle = { color: string; font: LinkInBioFont };
export type LinkInBioAppearance = {
  version: 1;
  themeId: LinkInBioTheme;
  templateId?: string | null;
  description: string;
  logoKey: string | null;
  coverKey: string | null;
  background: { mode: 'solid' | 'gradient' | 'image'; color: string; gradientColor: string; imageKey: string | null; overlay: number };
  surfaceColor: string;
  buttonColor: string;
  buttonRadius: 'rounded' | 'pill' | 'square';
  nameStyle: LinkInBioTextStyle;
  descriptionStyle: LinkInBioTextStyle;
  categoryStyle: LinkInBioTextStyle;
  buttonStyle: LinkInBioTextStyle;
  brandStyle: LinkInBioTextStyle;
  featuredLinkId: string | null;
  featuredLabel: string;
  effects: LinkInBioEffects;
};

export const linkInBioFonts: readonly LinkInBioFont[] = ['anuphan', 'prompt', 'system'];
export const linkInBioIcons: readonly LinkInBioIcon[] = ['auto', 'link', 'website', 'email', 'phone', ...profilePlatformIds];
const themes: readonly LinkInBioTheme[] = ['minimal', 'shop', 'pastel', 'dark', 'pink', 'garden', 'cards'];
const palettes = {
  minimal: ['#fff8ef', '#f4e3c7', '#ffffff', '#305d36', '#253529', '#687065', '#537844', '#ffffff', '#687065'],
  shop: ['#fff5e8', '#ffe0b2', '#ffffff', '#e85d24', '#3a2418', '#765a49', '#c44918', '#ffffff', '#765a49'],
  pastel: ['#f8f0fc', '#e6f1ff', '#ffffff', '#8b5fbf', '#473258', '#766185', '#8b5fbf', '#ffffff', '#766185'],
  dark: ['#111827', '#263449', '#1f2937', '#34d399', '#f9fafb', '#cbd5e1', '#a7f3d0', '#102a22', '#cbd5e1'],
  pink: ['#fff1f6', '#fde6ee', '#fff9fc', '#b94f78', '#67364d', '#8d6576', '#67364d', '#ffffff', '#8d6576'],
  garden: ['#fffaf0', '#f5f0dc', '#fffef8', '#718852', '#35472c', '#68765d', '#35472c', '#ffffff', '#68765d'],
  cards: ['#eee8f7', '#e4d8f5', '#f7f3fc', '#ffffff', '#40364e', '#796b87', '#40364e', '#40364e', '#796b87']
} as const;

export const createDefaultLinkInBioAppearance = (themeId: LinkInBioTheme = 'minimal'): LinkInBioAppearance => {
  const [color, gradientColor, surfaceColor, buttonColor, name, description, category, button, brand] = palettes[themeId];
  const modern = ['pink', 'garden', 'cards'].includes(themeId);
  return {
    version: 1, themeId, templateId: null, description: '', logoKey: null, coverKey: null,
    background: { mode: modern && themeId !== 'garden' ? 'gradient' : 'solid', color, gradientColor, imageKey: null, overlay: 30 },
    surfaceColor, buttonColor, buttonRadius: themeId === 'pastel' || themeId === 'pink' ? 'pill' : 'rounded',
    nameStyle: { color: name, font: themeId === 'shop' || themeId === 'dark' ? 'prompt' : 'anuphan' },
    descriptionStyle: { color: description, font: 'anuphan' },
    categoryStyle: { color: category, font: 'anuphan' },
    buttonStyle: { color: button, font: 'anuphan' },
    brandStyle: { color: brand, font: 'anuphan' },
    featuredLinkId: null, featuredLabel: 'โปรวันนี้',
    effects: { background: modern && themeId !== 'garden', entrance: modern, featured: false,
      stickers: themeId === 'pink' ? 'hearts' : themeId === 'garden' ? 'flowers' : themeId === 'cards' ? 'sparkles' : 'none' }
  };
};

export const defaultLinkInBioAppearance = createDefaultLinkInBioAppearance;

export const createDefaultLinkInBioTemplateAppearance = (templateId: string): LinkInBioAppearance => {
  const template = getProfileTemplate(templateId);
  if (!template) throw new Error('Invalid profile template');
  const result = createDefaultLinkInBioAppearance(template.themeId);
  const palette = template.palette;
  result.templateId = template.id;
  result.background = { ...result.background, mode: template.effects.background ? 'gradient' : 'solid', color: palette.background, gradientColor: palette.gradient };
  result.surfaceColor = palette.surface;
  result.buttonColor = palette.button;
  result.buttonRadius = template.buttonRadius;
  result.nameStyle = { color: palette.name, font: template.font };
  result.descriptionStyle = { color: palette.description, font: template.font };
  result.categoryStyle = { color: palette.category, font: template.font };
  result.buttonStyle = { color: palette.buttonText, font: template.font };
  result.brandStyle = { color: palette.brand, font: template.font };
  result.effects = { ...template.effects };
  return result;
};

const isRecord = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null && !Array.isArray(value);
export const readLinkInBioColor = (value: unknown) => typeof value === 'string' && /^#[a-f\d]{6}$/i.test(value) ? value.toLowerCase() : undefined;
const readImageKey = (value: unknown): string | null | undefined => {
  if (value === null) return null;
  // eslint-disable-next-line no-control-regex -- rejects control characters in image keys
  if (typeof value !== 'string' || value.length < 1 || value.length > 512 || /[\s\u0000-\u001f\u007f\\]/.test(value) || value.startsWith('/') || value.includes(':')) return undefined;
  if (value.split('/').some((part) => !part || part === '.' || part === '..')) return undefined;
  return value;
};

// Every value interpolated into CSS comes from these enums or an exact hex
// color. Image keys are storage identifiers, never browser URLs.
export const readLinkInBioAppearance = (value: unknown, links: readonly { id: string }[]): LinkInBioAppearance | undefined => {
  if (!isRecord(value)) return undefined;
  if (value.version !== undefined && value.version !== 1) return undefined;
  const templateId = value.templateId ?? null;
  if (templateId !== null && typeof templateId !== 'string') return undefined;
  const template = getProfileTemplate(templateId);
  if (templateId !== null && !template) return undefined;
  const themeId = value.themeId ?? template?.themeId ?? 'minimal';
  if (!themes.includes(themeId as LinkInBioTheme)) return undefined;
  if (template && (template.themeId !== themeId || (value.themeId !== undefined && value.themeId !== template.themeId))) return undefined;
  const result = template ? createDefaultLinkInBioTemplateAppearance(template.id) : createDefaultLinkInBioAppearance(themeId as LinkInBioTheme);
  if (value.effects !== undefined) {
    if (!isRecord(value.effects)) return undefined;
    for (const field of ['background', 'entrance', 'featured'] as const) {
      if (value.effects[field] !== undefined) {
        if (typeof value.effects[field] !== 'boolean') return undefined;
        result.effects[field] = value.effects[field];
      }
    }
    if (value.effects.stickers !== undefined) {
      if (!['none', 'hearts', 'flowers', 'sparkles'].includes(value.effects.stickers as string)) return undefined;
      result.effects.stickers = value.effects.stickers as LinkInBioEffects['stickers'];
    }
  }
  for (const field of ['description', 'featuredLabel'] as const) {
    if (value[field] !== undefined) {
      if (typeof value[field] !== 'string' || value[field].length > (field === 'description' ? 280 : 40)) return undefined;
      result[field] = value[field].trim();
    }
  }
  for (const field of ['logoKey', 'coverKey'] as const) {
    if (value[field] !== undefined) {
      const key = readImageKey(value[field]);
      if (key === undefined) return undefined;
      result[field] = key;
    }
  }
  for (const field of ['surfaceColor', 'buttonColor'] as const) {
    if (value[field] !== undefined) {
      const color = readLinkInBioColor(value[field]);
      if (!color) return undefined;
      result[field] = color;
    }
  }
  if (value.buttonRadius !== undefined) {
    if (!['rounded', 'pill', 'square'].includes(value.buttonRadius as string)) return undefined;
    result.buttonRadius = value.buttonRadius as LinkInBioAppearance['buttonRadius'];
  }
  for (const field of ['nameStyle', 'descriptionStyle', 'categoryStyle', 'buttonStyle', 'brandStyle'] as const) {
    if (value[field] !== undefined) {
      const style = value[field];
      if (!isRecord(style)) return undefined;
      if (style.color !== undefined) {
        const color = readLinkInBioColor(style.color);
        if (!color) return undefined;
        result[field].color = color;
      }
      if (style.font !== undefined) {
        if (!linkInBioFonts.includes(style.font as LinkInBioFont)) return undefined;
        result[field].font = style.font as LinkInBioFont;
      }
    }
  }
  if (value.background !== undefined) {
    const background = value.background;
    if (!isRecord(background)) return undefined;
    if (background.mode !== undefined) {
      if (!['solid', 'gradient', 'image'].includes(background.mode as string)) return undefined;
      result.background.mode = background.mode as LinkInBioAppearance['background']['mode'];
    }
    for (const field of ['color', 'gradientColor'] as const) {
      if (background[field] !== undefined) {
        const color = readLinkInBioColor(background[field]);
        if (!color) return undefined;
        result.background[field] = color;
      }
    }
    if (background.imageKey !== undefined) {
      const key = readImageKey(background.imageKey);
      if (key === undefined) return undefined;
      result.background.imageKey = key;
    }
    if (background.overlay !== undefined) {
      if (typeof background.overlay !== 'number' || !Number.isInteger(background.overlay) || background.overlay < 0 || background.overlay > 80) return undefined;
      result.background.overlay = background.overlay;
    }
  }
  if (value.featuredLinkId !== undefined && value.featuredLinkId !== null) {
    if (typeof value.featuredLinkId !== 'string' || !links.some(({ id }) => id === value.featuredLinkId)) return undefined;
    result.featuredLinkId = value.featuredLinkId;
  }
  return result;
};

export const normalizeStoredLinkInBioAppearance = (value: unknown, links: readonly { id: string }[]): LinkInBioAppearance => {
  // A legacy publish can remove its previously featured link. Preserve the
  // remaining appearance, while no longer featuring a missing destination.
  if (isRecord(value)) {
    const featuredLinkId = value.featuredLinkId;
    if (typeof featuredLinkId === 'string' && !links.some(({ id }) => id === featuredLinkId)) {
      value = { ...value, featuredLinkId: null };
    }
  }
  return readLinkInBioAppearance(value, links) ?? createDefaultLinkInBioAppearance();
};
