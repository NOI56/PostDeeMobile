/// App-owned copy for plans and extra accounts that are paused or full for
/// new members (2026-12-04). Values are Vietnamese and Filipino (Tagalog).
/// The Japanese, Spanish and Portuguese copy are the maps below, spread
/// into their catalogs.
const planSalesUiTranslations = <String, (String, String)>{
  'Full for now': ('Tạm thời đã đủ chỗ', 'Puno muna sa ngayon'),
  'Not taking new members on this plan yet': (
    'Gói này tạm chưa nhận thành viên mới',
    'Hindi pa tumatanggap ng bagong miyembro ang plan na ito'
  ),
  'This plan is full for now. You have not been charged. Try another plan or come back later.': (
    'Gói này tạm thời đã đủ chỗ. Bạn chưa bị tính tiền. Hãy thử gói khác hoặc quay lại sau.',
    'Puno muna ang plan na ito. Hindi ka siningil. Subukan ang ibang plan o bumalik mamaya.'
  ),
  'Extra accounts paused for now': (
    'Tạm ngừng mua thêm tài khoản',
    'Nakahinto muna ang dagdag na account'
  ),
  'Extra accounts are paused for now. You have not been charged.': (
    'Hiện tạm ngừng mua thêm tài khoản. Bạn chưa bị tính tiền.',
    'Nakahinto muna ang pagbili ng dagdag na account. Hindi ka siningil.'
  ),
};

const planSalesJapaneseUiTranslations = <String, String>{
  'Full for now': '現在満員です',
  'Not taking new members on this plan yet': 'このプランは現在、新規のお申し込みを受け付けていません',
  'This plan is full for now. You have not been charged. Try another plan or come back later.':
      'このプランは現在満員です。料金は請求されていません。別のプランをお試しいただくか、時間をおいて再度お試しください。',
  'Extra accounts paused for now': 'アカウントの追加購入は一時停止中です',
  'Extra accounts are paused for now. You have not been charged.':
      'アカウントの追加購入は現在一時停止しています。料金は請求されていません。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const planSalesSpanishUiTranslations = <String, String>{
  'Full for now': 'Lleno por ahora',
  'Not taking new members on this plan yet':
      'Este plan no acepta miembros nuevos por ahora',
  'This plan is full for now. You have not been charged. Try another plan or come back later.':
      'Este plan está lleno por ahora. No se te cobró nada. Prueba otro plan o vuelve más tarde.',
  'Extra accounts paused for now': 'Cuentas adicionales en pausa por ahora',
  'Extra accounts are paused for now. You have not been charged.':
      'La compra de cuentas adicionales está en pausa por ahora. No se te cobró nada.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const planSalesPortugueseUiTranslations = <String, String>{
  'Full for now': 'Lotado no momento',
  'Not taking new members on this plan yet':
      'Este plano não está aceitando novos membros no momento',
  'This plan is full for now. You have not been charged. Try another plan or come back later.':
      'Este plano está lotado no momento. Você não foi cobrado. Tente outro plano ou volte mais tarde.',
  'Extra accounts paused for now': 'Contas adicionais pausadas no momento',
  'Extra accounts are paused for now. You have not been charged.':
      'A compra de contas adicionais está pausada no momento. Você não foi cobrado.',
};
