/// App-owned copy for the post result card that drops down at the top
/// (owner's pick 2026-12-22, the "clip card"): its title counts the channels
/// that received the post, and its action names what a tap opens. Values are
/// Vietnamese and Filipino (Tagalog). The Japanese, Spanish and Portuguese
/// copy are the maps below, spread into their catalogs.
const noticeCardUiTranslations = <String, (String, String)>{
  'Sent to all {count} channels': (
    'Đã gửi đến cả {count} kênh',
    'Naipadala sa lahat ng {count} channel'
  ),
  'Sent to {sent} of {count} channels': (
    'Đã gửi đến {sent}/{count} kênh',
    'Naipadala sa {sent} sa {count} channel'
  ),
  'See the result': ('Xem kết quả', 'Tingnan ang resulta'),
  'See details': ('Xem chi tiết', 'Tingnan ang detalye'),
};

const noticeCardJapaneseUiTranslations = <String, String>{
  'Sent to all {count} channels': '{count}チャンネルすべてに送信しました',
  'Sent to {sent} of {count} channels': '{count}チャンネル中{sent}チャンネルに送信しました',
  'See the result': '結果を見る',
  'See details': '詳細を見る',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const noticeCardSpanishUiTranslations = <String, String>{
  'Sent to all {count} channels': 'Enviado a los {count} canales',
  'Sent to {sent} of {count} channels': 'Enviado a {sent} de {count} canales',
  'See the result': 'Ver el resultado',
  'See details': 'Ver detalles',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const noticeCardPortugueseUiTranslations = <String, String>{
  'Sent to all {count} channels': 'Enviado para os {count} canais',
  'Sent to {sent} of {count} channels': 'Enviado para {sent} de {count} canais',
  'See the result': 'Ver o resultado',
  'See details': 'Ver detalhes',
};
