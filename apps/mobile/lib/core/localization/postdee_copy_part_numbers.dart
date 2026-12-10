/// App-owned copy for the part-number switch on a split set's caption step
/// (2026-12-10, `uploader_clip_part_numbers.dart`). Values are Vietnamese
/// and Filipino (Tagalog); `{example}` is the marker the parts get, such as
/// "(ตอน 1/3)", and stays verbatim. The Japanese, Spanish and Portuguese
/// text of the same English keys follows, spread into each language's
/// catalog.
const partNumbersUiTranslations = <String, (String, String)>{
  'Add part numbers to captions': (
    'Thêm số phần vào chú thích',
    'Lagyan ng numero ng bahagi ang mga caption'
  ),
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      (
    'Mỗi phần bắt đầu bằng {example}, để người xem biết thứ tự và các phần không giống bài đăng lặp lại.',
    'Nagsisimula ang bawat bahagi sa {example}, para alam ng mga manonood ang pagkakasunod-sunod at hindi magmukhang paulit-ulit ang mga post.'
  ),
  'Every part uses the same caption.': (
    'Mọi phần dùng cùng một chú thích.',
    'Iisang caption ang gamit ng bawat bahagi.'
  ),
};

/// Japanese for the keys of [partNumbersUiTranslations].
const partNumbersJapaneseUiTranslations = <String, String>{
  'Add part numbers to captions': 'キャプションにパート番号を付ける',
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      '各パートの先頭に{example}が付くので、視聴者が順番を分かり、同じ投稿の繰り返しに見えません。',
  'Every part uses the same caption.': 'すべてのパートで同じキャプションを使います。',
};

/// Latin-American Spanish for the keys of [partNumbersUiTranslations].
const partNumbersSpanishUiTranslations = <String, String>{
  'Add part numbers to captions':
      'Agregar el número de parte a las descripciones',
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      'Cada parte empieza con {example}, así el público sabe el orden y las partes no parecen repetidas.',
  'Every part uses the same caption.':
      'Todas las partes usan la misma descripción.',
};

/// Brazilian Portuguese for the keys of [partNumbersUiTranslations].
const partNumbersPortugueseUiTranslations = <String, String>{
  'Add part numbers to captions': 'Adicionar o número da parte às legendas',
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      'Cada parte começa com {example}, assim o público sabe a ordem e as partes não parecem repetidas.',
  'Every part uses the same caption.': 'Todas as partes usam a mesma legenda.',
};
