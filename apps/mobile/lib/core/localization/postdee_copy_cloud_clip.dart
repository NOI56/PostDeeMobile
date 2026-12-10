/// App-owned copy for a picked clip kept only online (owner request
/// 2026-12-10): while the phone downloads it, the preparing card names where
/// it comes from and the bar says it is downloading, with the percentage.
/// Google Photos keeps the name Google uses in each language. Values are
/// Vietnamese and Filipino (Tagalog). The Japanese, Spanish and Portuguese
/// copy are the maps below, spread into their catalogs.
const cloudClipUiTranslations = <String, (String, String)>{
  'Google Photos': ('Google Photos', 'Google Photos'),
  'Online clip': ('Video trực tuyến', 'Online na clip'),
  'Downloading the clip from Google Photos...': (
    'Đang tải video từ Google Photos...',
    'Dina-download ang clip mula sa Google Photos...'
  ),
  'Downloading the clip from Google Photos {percent}%': (
    'Đang tải video từ Google Photos {percent}%',
    'Dina-download ang clip mula sa Google Photos {percent}%'
  ),
  'Downloading the clip from online storage...': (
    'Đang tải video từ bộ nhớ trực tuyến...',
    'Dina-download ang clip mula sa online storage...'
  ),
  'Downloading the clip from online storage {percent}%': (
    'Đang tải video từ bộ nhớ trực tuyến {percent}%',
    'Dina-download ang clip mula sa online storage {percent}%'
  ),
};

const cloudClipJapaneseUiTranslations = <String, String>{
  'Google Photos': 'Google フォト',
  'Online clip': 'オンラインのクリップ',
  'Downloading the clip from Google Photos...':
      'Google フォトからクリップをダウンロード中...',
  'Downloading the clip from Google Photos {percent}%':
      'Google フォトからクリップをダウンロード中 {percent}%',
  'Downloading the clip from online storage...':
      'オンラインの保存先からクリップをダウンロード中...',
  'Downloading the clip from online storage {percent}%':
      'オンラインの保存先からクリップをダウンロード中 {percent}%',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const cloudClipSpanishUiTranslations = <String, String>{
  'Google Photos': 'Google Fotos',
  'Online clip': 'Clip en línea',
  'Downloading the clip from Google Photos...':
      'Descargando el clip de Google Fotos...',
  'Downloading the clip from Google Photos {percent}%':
      'Descargando el clip de Google Fotos {percent}%',
  'Downloading the clip from online storage...':
      'Descargando el clip del almacenamiento en línea...',
  'Downloading the clip from online storage {percent}%':
      'Descargando el clip del almacenamiento en línea {percent}%',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const cloudClipPortugueseUiTranslations = <String, String>{
  'Google Photos': 'Google Fotos',
  'Online clip': 'Clipe on-line',
  'Downloading the clip from Google Photos...':
      'Baixando o clipe do Google Fotos...',
  'Downloading the clip from Google Photos {percent}%':
      'Baixando o clipe do Google Fotos {percent}%',
  'Downloading the clip from online storage...':
      'Baixando o clipe do armazenamento on-line...',
  'Downloading the clip from online storage {percent}%':
      'Baixando o clipe do armazenamento on-line {percent}%',
};
