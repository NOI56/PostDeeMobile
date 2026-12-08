import type { AppLanguage } from '../shared/appLanguage.js';

export type LinkInBioLanguage = AppLanguage;

export const linkInBioLocalizations = {
  th: {
    defaultDescription: 'เลือกช่องทางที่ต้องการได้เลย',
    footer: 'สร้างลิงก์ร้านด้วย PostDee',
    report: 'แจ้งเนื้อหาไม่เหมาะสม',
    openLink: 'เปิดลิงก์',
    coverAlt: (storeName: string) => `ภาพปกของ ${storeName}`,
    logoAlt: (storeName: string) => `โลโก้ ${storeName}`,
    notFound: 'ไม่พบลิงก์ร้านนี้',
    notFoundHint: 'ลิงก์อาจพิมพ์ผิด หรือร้านปิดหน้านี้แล้ว',
    notFoundAction: 'ไปที่เว็บไซต์ PostDee'
  },
  vi: {
    defaultDescription: 'Chọn một kênh bên dưới',
    footer: 'Tạo Link cửa hàng với PostDee',
    report: 'Báo cáo nội dung không phù hợp',
    openLink: 'Mở liên kết',
    coverAlt: (storeName: string) => `Ảnh bìa của ${storeName}`,
    logoAlt: (storeName: string) => `Logo của ${storeName}`,
    notFound: 'Không tìm thấy Link cửa hàng này',
    notFoundHint: 'Có thể liên kết bị gõ sai, hoặc cửa hàng đã gỡ trang này.',
    notFoundAction: 'Truy cập PostDee'
  },
  tl: {
    defaultDescription: 'Pumili ng channel sa ibaba',
    footer: 'Gumawa ng Store link gamit ang PostDee',
    report: 'Iulat ang hindi angkop na nilalaman',
    openLink: 'Buksan ang link',
    coverAlt: (storeName: string) => `Cover image para sa ${storeName}`,
    logoAlt: (storeName: string) => `Logo para sa ${storeName}`,
    notFound: 'Hindi nakita ang Store link na ito',
    notFoundHint: 'Maaaring mali ang pagkaka-type ng link, o inalis na ng tindahan ang page na ito.',
    notFoundAction: 'Bisitahin ang PostDee'
  },
  en: {
    defaultDescription: 'Choose a channel below',
    footer: 'Create your Store link with PostDee',
    report: 'Report inappropriate content',
    openLink: 'Open link',
    coverAlt: (storeName: string) => `Cover image for ${storeName}`,
    logoAlt: (storeName: string) => `Logo for ${storeName}`,
    notFound: 'Store link not found',
    notFoundHint: 'The link may be mistyped, or the store has removed this page.',
    notFoundAction: 'Visit PostDee'
  },
  ja: {
    defaultDescription: '下のチャンネルから選んでください',
    footer: 'PostDeeでストアリンクを作成',
    report: '不適切なコンテンツを報告',
    openLink: 'リンクを開く',
    coverAlt: (storeName: string) => `${storeName}のカバー画像`,
    logoAlt: (storeName: string) => `${storeName}のロゴ`,
    notFound: 'ストアリンクが見つかりません',
    notFoundHint: 'リンクが間違っているか、ストアがこのページを削除した可能性があります。',
    notFoundAction: 'PostDeeのサイトへ'
  },
  es: {
    defaultDescription: 'Elige un canal abajo',
    footer: 'Crea tu Store link con PostDee',
    report: 'Reportar contenido inapropiado',
    openLink: 'Abrir enlace',
    coverAlt: (storeName: string) => `Imagen de portada de ${storeName}`,
    logoAlt: (storeName: string) => `Logo de ${storeName}`,
    notFound: 'No se encontró este Store link',
    notFoundHint: 'Puede que el enlace esté mal escrito o que la tienda haya quitado esta página.',
    notFoundAction: 'Visita PostDee'
  },
  pt: {
    defaultDescription: 'Escolha um canal abaixo',
    footer: 'Crie seu Store link com a PostDee',
    report: 'Denunciar conteúdo impróprio',
    openLink: 'Abrir link',
    coverAlt: (storeName: string) => `Imagem de capa de ${storeName}`,
    logoAlt: (storeName: string) => `Logo de ${storeName}`,
    notFound: 'Store link não encontrado',
    notFoundHint: 'O link pode estar digitado errado, ou a loja removeu esta página.',
    notFoundAction: 'Visite a PostDee'
  }
} as const;
