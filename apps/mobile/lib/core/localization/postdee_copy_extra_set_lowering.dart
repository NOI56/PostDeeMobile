/// App-owned copy for a member who pays for more extra accounts than they
/// can use (release review 2026-12-10). Google Play's subscription page can
/// only cancel, so the number is lowered in PostDee when the server lists
/// lower quantities; otherwise the member is told where to cancel. Values are
/// Vietnamese and Filipino (Tagalog); the Japanese, Spanish and Portuguese
/// maps below are spread into their catalogs. Placeholders stay verbatim;
/// {store} is "Google Play" or "App Store".
const extraSetLoweringUiTranslations = <String, (String, String)>{
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. Lower the number in PostDee; it changes at your next renewal.':
      (
    'Bạn trả tiền cho {paid} tài khoản mua thêm nhưng chỉ dùng được {usable}, vì tối đa là {max} tài khoản. Hãy giảm số lượng ngay trong PostDee; thay đổi áp dụng từ kỳ thanh toán tiếp theo.',
    'Nagbabayad ka para sa {paid} dagdag na account pero {usable} lang ang magagamit, dahil hanggang {max} account lang ang puwede. Bawasan ang bilang sa PostDee; magbabago ito sa susunod mong renewal.'
  ),
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. To stop paying, cancel the extra-accounts subscription in your {store} subscriptions.':
      (
    'Bạn trả tiền cho {paid} tài khoản mua thêm nhưng chỉ dùng được {usable}, vì tối đa là {max} tài khoản. Để ngừng trả tiền, hãy hủy gói tài khoản mua thêm trong mục gói đăng ký {store} của bạn.',
    'Nagbabayad ka para sa {paid} dagdag na account pero {usable} lang ang magagamit, dahil hanggang {max} account lang ang puwede. Para tumigil sa pagbabayad, kanselahin ang subscription ng dagdag na account sa mga subscription mo sa {store}.'
  ),
};

const extraSetLoweringJapaneseUiTranslations = <String, String>{
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. Lower the number in PostDee; it changes at your next renewal.':
      '{paid}個の追加アカウントの料金を支払っていますが、上限が{max}アカウントのため、使えるのは{usable}個です。PostDeeで数を減らせます。変更は次回の更新から適用されます。',
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. To stop paying, cancel the extra-accounts subscription in your {store} subscriptions.':
      '{paid}個の追加アカウントの料金を支払っていますが、上限が{max}アカウントのため、使えるのは{usable}個です。支払いを止めるには、{store}のサブスクリプションで追加アカウントのサブスクリプションを解約してください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const extraSetLoweringSpanishUiTranslations = <String, String>{
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. Lower the number in PostDee; it changes at your next renewal.':
      'Pagas {paid} cuentas adicionales pero puedes usar {usable}, porque el máximo es de {max} cuentas. Reduce el número en PostDee; el cambio empieza en tu próxima renovación.',
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. To stop paying, cancel the extra-accounts subscription in your {store} subscriptions.':
      'Pagas {paid} cuentas adicionales pero puedes usar {usable}, porque el máximo es de {max} cuentas. Para dejar de pagar, cancela la suscripción de cuentas adicionales en tus suscripciones de {store}.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const extraSetLoweringPortugueseUiTranslations = <String, String>{
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. Lower the number in PostDee; it changes at your next renewal.':
      'Você paga por {paid} contas adicionais, mas pode usar {usable}, porque o máximo é {max} contas. Diminua o número na PostDee; a mudança começa na sua próxima renovação.',
  'You pay for {paid} extra accounts but can use {usable}, because the maximum is {max} accounts. To stop paying, cancel the extra-accounts subscription in your {store} subscriptions.':
      'Você paga por {paid} contas adicionais, mas pode usar {usable}, porque o máximo é {max} contas. Para parar de pagar, cancele a assinatura de contas adicionais nas suas assinaturas da {store}.',
};
