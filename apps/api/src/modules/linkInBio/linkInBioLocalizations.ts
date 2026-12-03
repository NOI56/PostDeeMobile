import type { AppLanguage } from '../shared/appLanguage.js';

export type LinkInBioLanguage = AppLanguage;

export const linkInBioLocalizations = {
  th: {
    defaultDescription: 'เลือกช่องทางที่ต้องการได้เลย',
    footer: 'สร้างหน้าเว็บร้านค้าด้วย PostDee',
    report: 'แจ้งเนื้อหาไม่เหมาะสม',
    openLink: 'เปิดลิงก์',
    coverAlt: (storeName: string) => `ภาพปกของ ${storeName}`,
    logoAlt: (storeName: string) => `โลโก้ ${storeName}`,
    notFound: 'ไม่พบหน้าเว็บร้านค้า'
  },
  vi: {
    defaultDescription: 'Chọn một kênh bên dưới',
    footer: 'Tạo trang cửa hàng với PostDee',
    report: 'Báo cáo nội dung không phù hợp',
    openLink: 'Mở liên kết',
    coverAlt: (storeName: string) => `Ảnh bìa của ${storeName}`,
    logoAlt: (storeName: string) => `Logo của ${storeName}`,
    notFound: 'Không tìm thấy trang cửa hàng'
  },
  tl: {
    defaultDescription: 'Pumili ng channel sa ibaba',
    footer: 'Gumawa ng pahina ng tindahan gamit ang PostDee',
    report: 'Iulat ang hindi angkop na nilalaman',
    openLink: 'Buksan ang link',
    coverAlt: (storeName: string) => `Cover image para sa ${storeName}`,
    logoAlt: (storeName: string) => `Logo para sa ${storeName}`,
    notFound: 'Hindi nakita ang pahina ng tindahan'
  },
  en: {
    defaultDescription: 'Choose a channel below',
    footer: 'Create your store page with PostDee',
    report: 'Report inappropriate content',
    openLink: 'Open link',
    coverAlt: (storeName: string) => `Cover image for ${storeName}`,
    logoAlt: (storeName: string) => `Logo for ${storeName}`,
    notFound: 'Store page not found'
  },
  ja: {
    defaultDescription: '下のチャンネルから選んでください',
    footer: 'PostDeeでショップページを作成',
    report: '不適切なコンテンツを報告',
    openLink: 'リンクを開く',
    coverAlt: (storeName: string) => `${storeName}のカバー画像`,
    logoAlt: (storeName: string) => `${storeName}のロゴ`,
    notFound: 'ショップページが見つかりません'
  },
  es: {
    defaultDescription: 'Elige un canal abajo',
    footer: 'Crea la página de tu tienda con PostDee',
    report: 'Reportar contenido inapropiado',
    openLink: 'Abrir enlace',
    coverAlt: (storeName: string) => `Imagen de portada de ${storeName}`,
    logoAlt: (storeName: string) => `Logo de ${storeName}`,
    notFound: 'No se encontró la página de la tienda'
  },
  pt: {
    defaultDescription: 'Escolha um canal abaixo',
    footer: 'Crie a página da sua loja com a PostDee',
    report: 'Denunciar conteúdo impróprio',
    openLink: 'Abrir link',
    coverAlt: (storeName: string) => `Imagem de capa de ${storeName}`,
    logoAlt: (storeName: string) => `Logo de ${storeName}`,
    notFound: 'Página da loja não encontrada'
  }
} as const;
