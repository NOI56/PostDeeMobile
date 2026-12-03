/// App-owned copy for support chat stickers, pictures and typing dots
/// (2026-12-03). Values are Vietnamese and Filipino (Tagalog). The Japanese
/// copy is [supportMediaJapaneseUiTranslations], spread into
/// `japaneseUiTranslations`. Sticker names that other screens already use
/// (Hello, OK, Please wait) live in their own catalogs.
const supportMediaUiTranslations = <String, (String, String)>{
  'Send a sticker': ('Gửi nhãn dán', 'Magpadala ng sticker'),
  'Send a picture': ('Gửi ảnh', 'Magpadala ng larawan'),
  'Choose a sticker': ('Chọn nhãn dán', 'Pumili ng sticker'),
  'Thank you': ('Cảm ơn', 'Salamat'),
  'There is a problem': ('Có vấn đề', 'May problema'),
  'I have a question': ('Tôi có câu hỏi', 'May tanong ako'),
  'Please help': ('Giúp mình với', 'Pakitulungan ako'),
  'Yay': ('Tuyệt quá', 'Yehey'),
  'Sticker': ('Nhãn dán', 'Sticker'),
  'Picture': ('Ảnh', 'Larawan'),
  'Picture expired': ('Ảnh đã hết hạn', 'Nag-expire na ang larawan'),
  'Loading picture': ('Đang tải ảnh', 'Nilo-load ang larawan'),
  'Could not load the picture. Tap to retry.': (
    'Không tải được ảnh. Chạm để thử lại.',
    'Hindi ma-load ang larawan. I-tap para subukan ulit.'
  ),
  'The team is typing…': ('Đội hỗ trợ đang nhập…', 'Nagta-type ang team…'),
  'Could not open your photos. Please try again.': (
    'Không mở được ảnh. Vui lòng thử lại.',
    'Hindi mabuksan ang iyong mga larawan. Pakisubukan ulit.'
  ),
  "You have reached today's picture limit. Try again later.": (
    'Hôm nay bạn đã gửi đủ số ảnh. Vui lòng thử lại sau.',
    'Naabot mo na ang limit ng larawan ngayong araw. Subukan ulit mamaya.'
  ),
  'This picture cannot be sent. Please choose another one.': (
    'Không gửi được ảnh này. Vui lòng chọn ảnh khác.',
    'Hindi maipadala ang larawang ito. Pumili ng iba.'
  ),
  'This picture is too large. Please choose another one.': (
    'Ảnh này quá lớn. Vui lòng chọn ảnh khác.',
    'Masyadong malaki ang larawang ito. Pumili ng iba.'
  ),
  'Pictures cannot be sent right now. Please try again later.': (
    'Hiện chưa gửi được ảnh. Vui lòng thử lại sau.',
    'Hindi pa makakapagpadala ng larawan ngayon. Subukan ulit mamaya.'
  ),
};

/// Japanese for [supportMediaUiTranslations], with exactly its keys.
const supportMediaJapaneseUiTranslations = <String, String>{
  'Send a sticker': 'スタンプを送る',
  'Send a picture': '画像を送る',
  'Choose a sticker': 'スタンプを選ぶ',
  'Thank you': 'ありがとう',
  'There is a problem': '問題があります',
  'I have a question': '質問があります',
  'Please help': '助けてください',
  'Yay': 'やったー',
  'Sticker': 'スタンプ',
  'Picture': '画像',
  'Picture expired': '画像の保存期間が終了しました',
  'Loading picture': '画像を読み込み中',
  'Could not load the picture. Tap to retry.':
      '画像を読み込めませんでした。タップして再試行してください。',
  'The team is typing…': 'チームが入力中…',
  'Could not open your photos. Please try again.':
      '写真を開けませんでした。もう一度お試しください。',
  "You have reached today's picture limit. Try again later.":
      '本日送信できる画像の上限に達しました。しばらくしてからもう一度お試しください。',
  'This picture cannot be sent. Please choose another one.':
      'この画像は送信できません。別の画像を選んでください。',
  'This picture is too large. Please choose another one.':
      'この画像は大きすぎます。別の画像を選んでください。',
  'Pictures cannot be sent right now. Please try again later.':
      '現在、画像を送信できません。しばらくしてからもう一度お試しください。',
};
