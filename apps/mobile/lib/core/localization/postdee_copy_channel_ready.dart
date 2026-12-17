/// App-owned copy for channels that are ready the moment they are chosen
/// (owner decision 2026-12-17): choosing TikTok, YouTube or Facebook on the
/// channels step sets it up at once and a short toast says so, and the free
/// plan's TikTok asks only who can view the video. Values are Vietnamese
/// and Filipino (Tagalog). The Japanese, Spanish and Portuguese copy are the
/// maps below, spread into their catalogs.
const channelReadyUiTranslations = <String, (String, String)>{
  'TikTok is set up.': (
    'Đã thiết lập TikTok.',
    'Naka-set up na ang TikTok.'
  ),
  'YouTube is set up.': (
    'Đã thiết lập YouTube.',
    'Naka-set up na ang YouTube.'
  ),
  'Facebook is set up.': (
    'Đã thiết lập Facebook.',
    'Naka-set up na ang Facebook.'
  ),
  'Your chosen channels are set up. Change them with “Channel settings”.': (
    'Đã thiết lập các kênh bạn chọn. Thay đổi bằng “Cài đặt kênh”.',
    'Naka-set up na ang mga napili mong channel. Baguhin ang mga ito sa “Mga setting ng channel”.'
  ),
  'Choose once. TikTok’s other options are set for you, and you can change them later.': (
    'Chỉ cần chọn một lần. Các tùy chọn khác của TikTok đã được thiết lập sẵn và bạn có thể đổi sau.',
    'Pumili nang isang beses. Naka-set na ang iba pang opsyon ng TikTok, at mababago mo ang mga ito mamaya.'
  ),
};

const channelReadyJapaneseUiTranslations = <String, String>{
  'TikTok is set up.': 'TikTokの設定が完了しました。',
  'YouTube is set up.': 'YouTubeの設定が完了しました。',
  'Facebook is set up.': 'Facebookの設定が完了しました。',
  'Your chosen channels are set up. Change them with “Channel settings”.':
      '選んだチャンネルの設定が完了しました。「チャンネル設定」から変更できます。',
  'Choose once. TikTok’s other options are set for you, and you can change them later.':
      '選ぶのは1回だけです。TikTokのほかの項目は設定済みで、あとから変更できます。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const channelReadySpanishUiTranslations = <String, String>{
  'TikTok is set up.': 'TikTok ya está configurado.',
  'YouTube is set up.': 'YouTube ya está configurado.',
  'Facebook is set up.': 'Facebook ya está configurado.',
  'Your chosen channels are set up. Change them with “Channel settings”.':
      'Los canales que elegiste ya están configurados. Cámbialos en “Configuración del canal”.',
  'Choose once. TikTok’s other options are set for you, and you can change them later.':
      'Elige una sola vez. Las demás opciones de TikTok ya están configuradas y puedes cambiarlas después.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const channelReadyPortugueseUiTranslations = <String, String>{
  'TikTok is set up.': 'O TikTok já está configurado.',
  'YouTube is set up.': 'O YouTube já está configurado.',
  'Facebook is set up.': 'O Facebook já está configurado.',
  'Your chosen channels are set up. Change them with “Channel settings”.':
      'Os canais que você escolheu já estão configurados. Altere em “Configurações do canal”.',
  'Choose once. TikTok’s other options are set for you, and you can change them later.':
      'Escolha uma vez só. As outras opções do TikTok já estão configuradas, e você pode mudar depois.',
};
