/// App-owned copy that is new on the plan cards of the plans page
/// (2026-12-09): the one-line "who it is for" under each plan name, the same
/// lines as the website's `plan.*.who` in `web/site/copy.js`. Values are
/// Vietnamese and Filipino (Tagalog). The Japanese, Spanish and Portuguese
/// copy are the maps below, spread into their catalogs. The card rows reuse
/// templates kept in the account and catalog-gap copy files.
const planCardsUiTranslations = <String, (String, String)>{
  'Try it out': ('Dùng thử trước', 'Subukan muna'),
  'Shops posting every day': (
    'Shop bắt đầu đăng video mỗi ngày',
    'Mga shop na nagpo-post araw-araw'
  ),
  'Shops posting several clips a day': (
    'Shop đăng nhiều video mỗi ngày',
    'Mga shop na nagpo-post ng ilang clip bawat araw'
  ),
  'Shops posting a lot every day': (
    'Shop đăng rất nhiều mỗi ngày',
    'Mga shop na maraming post araw-araw'
  ),
};

const planCardsJapaneseUiTranslations = <String, String>{
  'Try it out': 'まずはお試し',
  'Shops posting every day': '毎日動画を投稿するショップに',
  'Shops posting several clips a day': '1日に何本も投稿するショップに',
  'Shops posting a lot every day': '毎日たくさん投稿するショップに',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const planCardsSpanishUiTranslations = <String, String>{
  'Try it out': 'Para probar',
  'Shops posting every day': 'Tiendas que publican todos los días',
  'Shops posting several clips a day':
      'Tiendas que publican varios clips al día',
  'Shops posting a lot every day': 'Tiendas que publican mucho todos los días',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const planCardsPortugueseUiTranslations = <String, String>{
  'Try it out': 'Para experimentar',
  'Shops posting every day': 'Lojas que postam todo dia',
  'Shops posting several clips a day': 'Lojas que postam vários clipes por dia',
  'Shops posting a lot every day': 'Lojas que postam muito todo dia',
};
