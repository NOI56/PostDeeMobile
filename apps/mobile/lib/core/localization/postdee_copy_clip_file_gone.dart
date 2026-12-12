/// App-owned copy for a composer whose clip file is no longer on the phone
/// (2026-12-12): saving a draft, asking AI for a caption or sending then
/// tells the seller to choose the same clip again, and that what they wrote
/// stays. Values are Vietnamese and Filipino (Tagalog); the Japanese, Spanish
/// and Portuguese maps below are spread into their catalogs.
const clipFileGoneUiTranslations = <String, (String, String)>{
  'The clip file is no longer on this device. Choose the same clip again; your text is kept.':
      (
    'Tệp video không còn trên thiết bị này. Hãy chọn lại đúng video đó; nội dung bạn đã viết vẫn được giữ.',
    'Wala na sa device na ito ang file ng clip. Piliin muli ang parehong clip; mananatili ang isinulat mo.'
  ),
};

const clipFileGoneJapaneseUiTranslations = <String, String>{
  'The clip file is no longer on this device. Choose the same clip again; your text is kept.':
      'この端末にクリップのファイルがなくなりました。同じクリップをもう一度選んでください。入力した文章はそのまま残ります。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const clipFileGoneSpanishUiTranslations = <String, String>{
  'The clip file is no longer on this device. Choose the same clip again; your text is kept.':
      'El archivo del clip ya no está en este dispositivo. Vuelve a elegir el mismo clip; lo que escribiste se conserva.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const clipFileGonePortugueseUiTranslations = <String, String>{
  'The clip file is no longer on this device. Choose the same clip again; your text is kept.':
      'O arquivo do clipe não está mais neste dispositivo. Escolha o mesmo clipe de novo; o que você escreveu continua salvo.',
};
