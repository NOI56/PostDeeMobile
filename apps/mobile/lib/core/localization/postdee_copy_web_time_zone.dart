/// App-owned copy for the time zone line on the website's Calendar, create
/// post and Account pages (`postDeeLocalTimeZoneNote`). Values are Vietnamese
/// and Filipino (Tagalog), keyed by the English message. The Japanese,
/// Spanish and Portuguese copy are the maps below, spread into their
/// catalogs.
const webTimeZoneUiTranslations = <String, (String, String)>{
  'Times in your time zone ({zone})': (
    'Giờ theo múi giờ của bạn ({zone})',
    'Oras ayon sa time zone mo ({zone})'
  ),
};

const webTimeZoneJapaneseUiTranslations = <String, String>{
  'Times in your time zone ({zone})': 'お使いのタイムゾーンの時刻（{zone}）',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const webTimeZoneSpanishUiTranslations = <String, String>{
  'Times in your time zone ({zone})': 'Horas en tu zona horaria ({zone})',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const webTimeZonePortugueseUiTranslations = <String, String>{
  'Times in your time zone ({zone})': 'Horários no seu fuso horário ({zone})',
};
