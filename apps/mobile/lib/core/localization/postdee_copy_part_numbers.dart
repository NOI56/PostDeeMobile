/// App-owned copy for the part-number switch and the per-part opening lines
/// on a split set's caption step (2026-12-10, `uploader_clip_part_numbers.dart`
/// and `uploader_clip_part_openings.dart`). Values are Vietnamese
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
  'Opening line for each part': (
    'Câu mở đầu cho từng phần',
    'Pambungad na linya ng bawat bahagi'
  ),
  'Follows the part number so each part opens differently. AI fills these in when it writes the caption, or type your own.':
      (
    'Đứng sau số phần để mỗi phần mở đầu khác nhau. AI điền giúp khi viết chú thích, hoặc bạn tự nhập.',
    'Kasunod ng numero ng bahagi para magkakaiba ang simula ng bawat bahagi. Pupunan ito ng AI kapag isinulat nito ang caption, o i-type ang sarili mo.'
  ),
};

/// Japanese for the keys of [partNumbersUiTranslations].
const partNumbersJapaneseUiTranslations = <String, String>{
  'Add part numbers to captions': 'キャプションにパート番号を付ける',
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      '各パートの先頭に{example}が付くので、視聴者が順番を分かり、同じ投稿の繰り返しに見えません。',
  'Every part uses the same caption.': 'すべてのパートで同じキャプションを使います。',
  'Opening line for each part': '各パートの書き出し',
  'Follows the part number so each part opens differently. AI fills these in when it writes the caption, or type your own.':
      'パート番号の後に続き、パートごとに書き出しが変わります。AIがキャプションと一緒に書くほか、自分で入力もできます。',
};

/// Latin-American Spanish for the keys of [partNumbersUiTranslations].
const partNumbersSpanishUiTranslations = <String, String>{
  'Add part numbers to captions':
      'Agregar el número de parte a las descripciones',
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      'Cada parte empieza con {example}, así el público sabe el orden y las partes no parecen repetidas.',
  'Every part uses the same caption.':
      'Todas las partes usan la misma descripción.',
  'Opening line for each part': 'Frase inicial de cada parte',
  'Follows the part number so each part opens differently. AI fills these in when it writes the caption, or type your own.':
      'Va después del número de parte para que cada parte empiece distinto. La IA las completa al escribir la descripción, o puedes escribir la tuya.',
};

/// Brazilian Portuguese for the keys of [partNumbersUiTranslations].
const partNumbersPortugueseUiTranslations = <String, String>{
  'Add part numbers to captions': 'Adicionar o número da parte às legendas',
  'Each part starts with {example}, so viewers know the order and the parts do not look like repeats.':
      'Cada parte começa com {example}, assim o público sabe a ordem e as partes não parecem repetidas.',
  'Every part uses the same caption.': 'Todas as partes usam a mesma legenda.',
  'Opening line for each part': 'Frase de abertura de cada parte',
  'Follows the part number so each part opens differently. AI fills these in when it writes the caption, or type your own.':
      'Vem depois do número da parte para que cada parte comece diferente. A IA preenche ao escrever a legenda, ou você pode escrever a sua.',
};
