/// App-owned copy for plans and extra accounts that are paused or full for
/// new members (2026-12-04). Values are Vietnamese and Filipino (Tagalog).
/// The Japanese copy is [planSalesJapaneseUiTranslations], spread into
/// `japaneseUiTranslations`.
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
