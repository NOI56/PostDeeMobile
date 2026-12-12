/// App-owned copy for accounts that must be connected again before they can
/// post, which the create-post channels step names on its status card
/// instead of listing them as connected (owner request 2026-12-13). Values
/// are Vietnamese and Filipino (Tagalog). The Japanese, Spanish and
/// Portuguese copy are the maps below, spread into their catalogs.
const connectAgainUiTranslations = <String, (String, String)>{
  'Tap to connect {channels} again before posting.': (
    'Chạm để kết nối lại {channels} trước khi đăng.',
    'I-tap para ikonekta muli ang {channels} bago mag-post.'
  ),
};

const connectAgainJapaneseUiTranslations = <String, String>{
  'Tap to connect {channels} again before posting.':
      '投稿する前に、タップして{channels}を再連携してください。',
};

const connectAgainSpanishUiTranslations = <String, String>{
  'Tap to connect {channels} again before posting.':
      'Toca para volver a conectar {channels} antes de publicar.',
};

const connectAgainPortugueseUiTranslations = <String, String>{
  'Tap to connect {channels} again before posting.':
      'Toque para conectar {channels} de novo antes de postar.',
};
