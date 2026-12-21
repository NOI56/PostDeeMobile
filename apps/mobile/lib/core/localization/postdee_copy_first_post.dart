/// App-owned copy for a shorter first post (Codex review 2026-12-18, owner
/// go-ahead 2026-12-21): review names the post credits a single post uses
/// next to its confirm button, a free member whose phone is not verified is
/// asked to verify when sending or asking AI, and the first step's phone
/// box says the post can be prepared first. Values are Vietnamese and
/// Filipino (Tagalog). The Japanese, Spanish and Portuguese copy are the
/// maps below, spread into their catalogs.
const firstPostUiTranslations = <String, (String, String)>{
  'This send uses {count} of your {total} post credits': (
    'Lần gửi này dùng {count} trong {total} lượt đăng của bạn',
    'Gagamit ang pagpapadalang ito ng {count} sa {total} mong post credit'
  ),
  'This send uses your last post credit': (
    'Lần gửi này dùng lượt đăng cuối cùng của bạn',
    'Gagamitin ng pagpapadalang ito ang huli mong post credit'
  ),
  'Not enough post credits: this send needs {count} and you have {total}': (
    'Không đủ lượt đăng: lần gửi này cần {count}, bạn còn {total}',
    'Kulang ang post credit: kailangan ng {count} ang pagpapadalang ito at {total} ang mayroon ka'
  ),
  'Get your free credits': (
    'Nhận lượt miễn phí',
    'Kunin ang libreng credit mo'
  ),
  'Everything you prepared stays here.': (
    'Mọi thứ bạn đã chuẩn bị vẫn còn ở đây.',
    'Nandito pa rin ang lahat ng inihanda mo.'
  ),
  'Verify your phone to use AI free': (
    'Xác minh số điện thoại để dùng AI miễn phí',
    'I-verify ang phone mo para magamit ang AI nang libre'
  ),
  'Basic needs this before sending. You can prepare your post first.': (
    'Gói Basic cần xác minh trước khi gửi. Bạn có thể chuẩn bị bài đăng trước.',
    'Kailangan ito ng Basic bago magpadala. Puwede mong ihanda muna ang post mo.'
  ),
};

const firstPostJapaneseUiTranslations = <String, String>{
  'This send uses {count} of your {total} post credits':
      'この送信で投稿クレジット{total}のうち{count}を使います',
  'This send uses your last post credit': 'この送信で最後の投稿クレジットを使います',
  'Not enough post credits: this send needs {count} and you have {total}':
      '投稿クレジットが足りません。この送信には{count}必要で、残りは{total}です',
  'Get your free credits': '無料クレジットを受け取る',
  'Everything you prepared stays here.': '準備した内容はそのまま残ります。',
  'Verify your phone to use AI free': '電話番号を認証してAIを無料で使う',
  'Basic needs this before sending. You can prepare your post first.':
      'Basicでは送信前に認証が必要です。投稿の準備は先にできます。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const firstPostSpanishUiTranslations = <String, String>{
  'This send uses {count} of your {total} post credits':
      'Este envío usa {count} de tus {total} créditos de publicación',
  'This send uses your last post credit':
      'Este envío usa tu último crédito de publicación',
  'Not enough post credits: this send needs {count} and you have {total}':
      'No tienes suficientes créditos de publicación: este envío necesita {count} y tienes {total}',
  'Get your free credits': 'Obtén tus créditos gratis',
  'Everything you prepared stays here.': 'Todo lo que preparaste sigue aquí.',
  'Verify your phone to use AI free':
      'Verifica tu teléfono para usar la IA gratis',
  'Basic needs this before sending. You can prepare your post first.':
      'Basic lo necesita antes de enviar. Puedes preparar tu publicación primero.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const firstPostPortugueseUiTranslations = <String, String>{
  'This send uses {count} of your {total} post credits':
      'Este envio usa {count} dos seus {total} créditos de post',
  'This send uses your last post credit':
      'Este envio usa seu último crédito de post',
  'Not enough post credits: this send needs {count} and you have {total}':
      'Créditos de post insuficientes: este envio precisa de {count} e você tem {total}',
  'Get your free credits': 'Pegue seus créditos grátis',
  'Everything you prepared stays here.':
      'Tudo o que você preparou continua aqui.',
  'Verify your phone to use AI free':
      'Verifique seu telefone para usar a IA grátis',
  'Basic needs this before sending. You can prepare your post first.':
      'O Basic precisa disso antes de enviar. Você pode preparar seu post primeiro.',
};
