/// App-owned copy for a Business member who runs out of monthly credits
/// (release review 2026-12-10). Business is the top plan and credit packs
/// are not sold, so these say the credits come back next month instead of
/// telling the member to upgrade. Values are Vietnamese and Filipino
/// (Tagalog); the Japanese, Spanish and Portuguese maps below are spread into
/// their catalogs. Placeholders stay verbatim.
const businessCreditsUiTranslations = <String, (String, String)>{
  "You've used all of this month's post credits. New credits arrive next month.":
      (
    'Bạn đã dùng hết lượt đăng của tháng này. Lượt mới sẽ có vào tháng sau.',
    'Nagamit mo na ang lahat ng post credits ngayong buwan. Darating ang bagong credits sa susunod na buwan.'
  ),
  "Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or wait for next month's credits.":
      (
    'Không đủ lượt đăng cho các kênh đã chọn. Mỗi kênh dùng 1 lượt. Hãy giảm số kênh hoặc chờ lượt đăng của tháng sau.',
    'Kulang ang post credits para sa mga napiling channel. Bawat channel ay gumagamit ng 1 credit. Bawasan ang mga channel o hintayin ang credits sa susunod na buwan.'
  ),
  "This month's AI credits are used up. New credits arrive next month.": (
    'Đã dùng hết lượt AI của tháng này. Lượt mới sẽ có vào tháng sau.',
    'Naubos na ang AI credit mo ngayong buwan. Darating ang bagong credits sa susunod na buwan.'
  ),
  'Not enough AI credits. {count} credits required. Use Standard mode.': (
    'Không đủ lượt AI. Cần {count} lượt. Hãy dùng chế độ Tiêu chuẩn.',
    'Kulang ang AI credit. Kailangan ng {count} credit. Gamitin ang Standard mode.'
  ),
};

const businessCreditsJapaneseUiTranslations = <String, String>{
  "You've used all of this month's post credits. New credits arrive next month.":
      '今月の投稿クレジットをすべて使いました。新しいクレジットは来月付与されます。',
  "Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or wait for next month's credits.":
      '選択したチャンネルに対して投稿クレジットが足りません。1チャンネルにつき1クレジットを使います。チャンネルを減らすか、来月のクレジットをお待ちください。',
  "This month's AI credits are used up. New credits arrive next month.":
      '今月のAIクレジットを使い切りました。新しいクレジットは来月付与されます。',
  'Not enough AI credits. {count} credits required. Use Standard mode.':
      'AIクレジットが足りません。{count}クレジットが必要です。スタンダードモードを使ってください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const businessCreditsSpanishUiTranslations = <String, String>{
  "You've used all of this month's post credits. New credits arrive next month.":
      'Ya usaste todos los créditos de publicación de este mes. Los nuevos créditos llegan el próximo mes.',
  "Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or wait for next month's credits.":
      'No tienes suficientes créditos de publicación para los canales elegidos. Cada canal usa 1 crédito. Elige menos canales o espera los créditos del próximo mes.',
  "This month's AI credits are used up. New credits arrive next month.":
      'Ya usaste los créditos de IA de este mes. Los nuevos créditos llegan el próximo mes.',
  'Not enough AI credits. {count} credits required. Use Standard mode.':
      'No tienes suficientes créditos de IA. Se necesitan {count} créditos. Usa el modo Standard.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const businessCreditsPortugueseUiTranslations = <String, String>{
  "You've used all of this month's post credits. New credits arrive next month.":
      'Você usou todos os créditos de post deste mês. Os novos créditos chegam no próximo mês.',
  "Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or wait for next month's credits.":
      'Créditos de post insuficientes para os canais selecionados. Cada canal usa 1 crédito. Escolha menos canais ou espere os créditos do próximo mês.',
  "This month's AI credits are used up. New credits arrive next month.":
      'Os créditos de IA deste mês acabaram. Os novos créditos chegam no próximo mês.',
  'Not enough AI credits. {count} credits required. Use Standard mode.':
      'Créditos de IA insuficientes. São necessários {count} créditos. Use o modo Standard.',
};
