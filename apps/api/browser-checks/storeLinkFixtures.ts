// Fixture pages for the Store link browser checks. The local preview server
// (scripts/store-link-preview.ts) publishes these pages and the Playwright
// checks (storeLinkPages.check.ts) open them, so both read this one list.
// Fixture content only: no real member, shop or account.
import type { LinkInBioTheme } from '../src/modules/linkInBio/linkInBioAppearance.js';
import type { LinkInBioLink } from '../src/modules/linkInBio/linkInBioStore.js';
import { profileTemplates } from '../src/modules/linkInBio/profileTemplateCatalog.generated.js';

export const storeLinkPreviewPort = 4178;
export const storeLinkPreviewReadyPath = '/__store-link-fixtures/ready';

export type StoreLinkFixturePage = {
  slug: string;
  // Test title: the template or theme id plus its category.
  label: string;
  group: string;
  themeId: LinkInBioTheme;
  templateId: string | null;
  // Uploaded logo, cover and background image instead of the initial letter.
  images: boolean;
};

// Thai seller content with the things that break layouts: a long store name,
// a long unbroken Thai title, a phone number, mail and several categories.
export const fixtureStoreName = 'ร้านผ้าไหมบ้านนา by แม่มะลิ';
export const fixtureDescription = 'ผ้าไหมทอมือจากอุบลฯ ส่งทุกวัน สั่งได้ทุกช่องทาง สอบถาม 081-234-5678';
export const fixtureLinks: LinkInBioLink[] = [
  { id: 'shopee', title: 'ช้อปใน Shopee ลดทั้งร้าน 20%', url: 'https://shopee.co.th/postdee-demo', category: 'ช้อปออนไลน์' },
  { id: 'tiktok', title: 'TikTok Shop', url: 'https://www.tiktok.com/@postdee-demo', category: 'ช้อปออนไลน์' },
  { id: 'line', title: 'แชทสั่งซื้อทาง LINE', url: 'https://line.me/R/ti/p/@postdee-demo', category: 'ติดต่อร้าน' },
  { id: 'phone', title: 'โทร 081-234-5678', url: 'tel:0812345678', category: 'ติดต่อร้าน' },
  { id: 'mail', title: 'อีเมลสอบถามราคาส่ง', url: 'mailto:shop@example.com', category: 'ติดต่อร้าน' },
  { id: 'care', title: 'อ่านวิธีดูแลผ้าไหมให้สีสดนานหลายปีโดยไม่ต้องส่งซักแห้งที่ร้าน', url: 'https://example.com/care-guide-for-handwoven-silk' }
];

const simpleThemes: LinkInBioTheme[] = ['minimal', 'shop', 'pastel', 'dark', 'pink', 'garden', 'cards'];

const templatePage = (template: (typeof profileTemplates)[number], images: boolean): StoreLinkFixturePage => ({
  slug: images ? `img-${template.category}` : template.id,
  label: images ? `${template.id} + images` : template.id,
  group: template.category,
  themeId: template.themeId as LinkInBioTheme,
  templateId: template.id,
  images
});

const firstTemplateOfEachCategory = profileTemplates.filter((template, index, all) =>
  all.findIndex((other) => other.category === template.category) === index);

export const storeLinkFixturePages: StoreLinkFixturePage[] = [
  ...simpleThemes.map((themeId) => ({
    slug: `theme-${themeId}`, label: `theme ${themeId}`, group: 'simple-theme', themeId, templateId: null, images: false
  })),
  { slug: 'img-simple-theme', label: 'theme minimal + images', group: 'simple-theme', themeId: 'minimal', templateId: null, images: true },
  ...profileTemplates.map((template) => templatePage(template, false)),
  ...firstTemplateOfEachCategory.map((template) => templatePage(template, true))
];
