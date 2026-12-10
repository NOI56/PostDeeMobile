/// App-owned copy for buying a plan while an earlier pay-later purchase may
/// still be paid (outside review 2026-12-10; owner: warn, never block).
/// Values are Vietnamese and Filipino (Tagalog); the Japanese, Spanish and
/// Portuguese maps below are spread into their catalogs. {plan} is the plan
/// name ("Starter", "Pro" or "Business") and stays verbatim.
const paymentPendingUiTranslations = <String, (String, String)>{
  'A plan is waiting for payment': (
    'Có gói đang chờ thanh toán',
    'May plan na naghihintay ng bayad'
  ),
  'Your {plan} plan is still waiting for a pay-later payment. If you buy now and also pay the first one later, you may be charged twice.':
      (
    'Gói {plan} bạn chọn trả sau vẫn đang chờ thanh toán. Nếu bạn mua bây giờ và sau đó vẫn thanh toán giao dịch đầu tiên, bạn có thể bị tính tiền hai lần.',
    'Naghihintay pa ng bayad ang {plan} plan na pinili mong bayaran mamaya. Kung bibili ka ngayon at babayaran mo rin ang una mamaya, puwede kang masingil nang dalawang beses.'
  ),
  'Buy anyway': ('Vẫn mua', 'Bilhin pa rin'),
};

const paymentPendingJapaneseUiTranslations = <String, String>{
  'A plan is waiting for payment': '支払い待ちのプランがあります',
  'Your {plan} plan is still waiting for a pay-later payment. If you buy now and also pay the first one later, you may be charged twice.':
      '後払いを選んだ{plan}プランはまだ支払い待ちです。今購入して、あとで最初の分も支払うと、二重に請求される場合があります。',
  'Buy anyway': 'このまま購入',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const paymentPendingSpanishUiTranslations = <String, String>{
  'A plan is waiting for payment': 'Hay un plan esperando el pago',
  'Your {plan} plan is still waiting for a pay-later payment. If you buy now and also pay the first one later, you may be charged twice.':
      'Tu plan {plan} sigue esperando un pago posterior. Si compras ahora y después también pagas el primero, se te podría cobrar dos veces.',
  'Buy anyway': 'Comprar de todos modos',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const paymentPendingPortugueseUiTranslations = <String, String>{
  'A plan is waiting for payment': 'Há um plano aguardando pagamento',
  'Your {plan} plan is still waiting for a pay-later payment. If you buy now and also pay the first one later, you may be charged twice.':
      'Seu plano {plan} ainda aguarda um pagamento posterior. Se você comprar agora e depois também pagar o primeiro, poderá ser cobrado duas vezes.',
  'Buy anyway': 'Comprar mesmo assim',
};
