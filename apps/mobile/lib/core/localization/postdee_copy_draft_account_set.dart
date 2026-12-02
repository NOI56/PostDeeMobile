/// App-owned copy for drafts and clip sets that remember their account set
/// (2026-12-03): the line shown when that set can no longer post. Values are
/// Vietnamese and Filipino (Tagalog); placeholders stay verbatim. The
/// Japanese text of the same English keys is
/// [draftAccountSetJapaneseTranslations] below, spread into
/// `japaneseUiTranslations`.
const draftAccountSetUiTranslations = <String, (String, String)>{
  '{set}, saved with this post, can no longer be used to post. Choose the account to post to.':
      (
    '{set} đã lưu cùng bài đăng này không còn dùng để đăng được nữa. Hãy chọn tài khoản để đăng.',
    'Hindi na magagamit sa pag-post ang {set} na naka-save sa post na ito. Pumili ng account na pagpo-post-an.'
  ),
  '{set} can no longer be used to post. This clip set goes to that account as a whole, so check it in Connect channels before sending.':
      (
    '{set} không còn dùng để đăng được nữa. Cả bộ video này phải gửi đến tài khoản đó, nên hãy kiểm tra trong Kết nối kênh trước khi gửi.',
    'Hindi na magagamit sa pag-post ang {set}. Sa account na iyon pupunta ang buong set ng mga clip na ito, kaya suriin ito sa Ikonekta ang mga channel bago ipadala.'
  ),
  "This clip set's account can no longer be used to post. Check it in Connect channels before sending.":
      (
    'Tài khoản của bộ video này không còn dùng để đăng được nữa. Hãy kiểm tra trong Kết nối kênh trước khi gửi.',
    'Hindi na magagamit sa pag-post ang account ng set ng mga clip na ito. Suriin ito sa Ikonekta ang mga channel bago ipadala.'
  ),
};

/// Japanese for the keys of [draftAccountSetUiTranslations].
const draftAccountSetJapaneseTranslations = <String, String>{
  '{set}, saved with this post, can no longer be used to post. Choose the account to post to.':
      'この投稿に保存された{set}は、投稿に使えなくなりました。投稿先のアカウントを選んでください。',
  '{set} can no longer be used to post. This clip set goes to that account as a whole, so check it in Connect channels before sending.':
      '{set}は投稿に使えなくなりました。このクリップセットはまとめてそのアカウントに送られるため、送信前に「チャンネルを連携」で確認してください。',
  "This clip set's account can no longer be used to post. Check it in Connect channels before sending.":
      'このクリップセットのアカウントは投稿に使えなくなりました。送信前に「チャンネルを連携」で確認してください。',
};
