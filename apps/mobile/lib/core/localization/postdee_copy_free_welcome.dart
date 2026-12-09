/// App-owned copy for the free plan's one-time welcome credits (owner
/// decision 2026-12-07): after verifying a phone number a Basic member gets
/// post and AI caption credits once, for a fixed number of days. Values are
/// Vietnamese and Filipino (Tagalog); placeholders stay verbatim. The
/// Japanese, Spanish and Portuguese text of the same English keys follows,
/// spread into each language's catalog.
const freeWelcomeUiTranslations = <String, (String, String)>{
  // The country picker's group of sale-only countries.
  'Plans only, no free credits': (
    'Chỉ có gói trả phí, không có lượt miễn phí',
    'Plan lang, walang libreng credit'
  ),
  'Free credits are not offered in your country yet, but you can still post with a plan.':
      (
    'Quốc gia của bạn chưa có lượt miễn phí, nhưng bạn vẫn có thể đăng bài khi đăng ký gói.',
    'Wala pang libreng credit sa bansa mo, pero makakapag-post ka pa rin kapag nag-subscribe ka sa plan.'
  ),
  'Verify your phone to get {posts} free post credits and {captions} free AI caption credits for {days} days':
      (
    'Xác minh số điện thoại để nhận miễn phí {posts} lượt đăng và {captions} lượt AI viết chú thích, dùng trong {days} ngày',
    'I-verify ang phone number para makakuha ng {posts} libreng post credit at {captions} libreng AI caption credit, magagamit sa loob ng {days} araw'
  ),
  'Free: {posts} posts + {captions} AI captions for {days} days after phone verification':
      (
    'Miễn phí {posts} bài đăng + {captions} chú thích AI, dùng trong {days} ngày sau khi xác minh số điện thoại',
    'Libre: {posts} post + {captions} AI caption sa loob ng {days} araw pagkatapos i-verify ang phone number'
  ),
  'Free credits received. Use them by {date}.': (
    'Đã nhận lượt miễn phí. Dùng được đến {date}.',
    'Natanggap na ang libreng credit. Magagamit hanggang {date}.'
  ),
  'Free post credits left: {count}': (
    'Lượt đăng miễn phí còn lại: {count}',
    'Natitirang libreng post credit: {count}'
  ),
  'Free post credits left: {count}, until {date}': (
    'Lượt đăng miễn phí còn lại: {count}, dùng đến {date}',
    'Natitirang libreng post credit: {count}, hanggang {date}'
  ),
  'Free caption credits last until {date}': (
    'Lượt AI miễn phí dùng được đến {date}',
    'Magagamit ang libreng AI caption credit hanggang {date}'
  ),
  'No scheduling': ('Không lên lịch', 'Walang pag-iskedyul'),
  'You have used all your free credits. Subscribe to a plan to keep posting.':
      (
    'Bạn đã dùng hết lượt miễn phí. Hãy đăng ký gói để tiếp tục đăng bài.',
    'Nagamit mo na ang lahat ng libreng credit. Mag-subscribe sa plan para makapag-post pa.'
  ),
  'Your free credits have expired. Subscribe to a plan to keep posting.': (
    'Lượt miễn phí đã hết hạn. Hãy đăng ký gói để tiếp tục đăng bài.',
    'Nag-expire na ang libreng credit mo. Mag-subscribe sa plan para makapag-post pa.'
  ),
  'This phone number already received free credits. Subscribe to a plan to keep posting.':
      (
    'Số điện thoại này đã nhận lượt miễn phí trước đây. Hãy đăng ký gói để tiếp tục đăng bài.',
    'Nakatanggap na ng libreng credit ang phone number na ito. Mag-subscribe sa plan para makapag-post pa.'
  ),
  'Verify your phone number to use your free credits.': (
    'Hãy xác minh số điện thoại để dùng lượt miễn phí.',
    'I-verify ang phone number mo para magamit ang libreng credit.'
  ),
  'How do the free credits work?': (
    'Lượt miễn phí hoạt động thế nào?',
    'Paano gumagana ang libreng credit?'
  ),
  'Verify your phone number to get {posts} post credits and {captions} AI caption credits, once. They last {days} days from the day you get them. Whatever is left then expires, and nothing refills each month. Each phone number gets them only once. To keep posting, subscribe to a plan. Each channel uses 1 post credit.':
      (
    'Xác minh số điện thoại để nhận {posts} lượt đăng và {captions} lượt AI viết chú thích, chỉ một lần. Lượt dùng được {days} ngày kể từ ngày nhận. Phần còn lại sau đó sẽ hết hạn và không được cấp lại mỗi tháng. Mỗi số điện thoại chỉ nhận được một lần. Để tiếp tục đăng bài, hãy đăng ký gói. Mỗi kênh dùng 1 lượt đăng.',
    'I-verify ang phone number mo para makakuha ng {posts} post credit at {captions} AI caption credit, isang beses lang. Magagamit ang mga ito sa loob ng {days} araw mula nang matanggap mo. Mag-e-expire ang matitira pagkatapos nito, at walang dagdag bawat buwan. Isang beses lang makakatanggap ang bawat phone number. Para makapag-post pa, mag-subscribe sa plan. Bawat channel ay gumagamit ng 1 post credit.'
  ),
};

const freeWelcomeJapaneseUiTranslations = <String, String>{
  'Plans only, no free credits':
      'プランのみ（無料クレジットなし）',
  'Free credits are not offered in your country yet, but you can still post with a plan.':
      'お住まいの国では無料クレジットをまだ提供していませんが、プランに登録すると投稿できます。',
  'Verify your phone to get {posts} free post credits and {captions} free AI caption credits for {days} days':
      '電話番号を認証すると、{posts}投稿クレジットとAIキャプション{captions}回分のクレジットを無料でもらえます（{days}日間有効）',
  'Free: {posts} posts + {captions} AI captions for {days} days after phone verification':
      '無料：電話番号の認証後{days}日間、{posts}投稿＋AIキャプション{captions}回',
  'Free credits received. Use them by {date}.':
      '無料クレジットを受け取りました。{date}まで使えます。',
  'Free post credits left: {count}':
      '無料投稿クレジット残り{count}',
  'Free post credits left: {count}, until {date}':
      '無料投稿クレジット残り{count}（{date}まで）',
  'Free caption credits last until {date}':
      '無料キャプションクレジットは{date}まで使えます',
  'No scheduling':
      '予約投稿なし',
  'You have used all your free credits. Subscribe to a plan to keep posting.':
      '無料クレジットをすべて使いました。投稿を続けるにはプランに登録してください。',
  'Your free credits have expired. Subscribe to a plan to keep posting.':
      '無料クレジットの有効期限が切れました。投稿を続けるにはプランに登録してください。',
  'This phone number already received free credits. Subscribe to a plan to keep posting.':
      'この電話番号はすでに無料クレジットを受け取っています。投稿を続けるにはプランに登録してください。',
  'Verify your phone number to use your free credits.':
      '無料クレジットを使うには電話番号を認証してください。',
  'How do the free credits work?':
      '無料クレジットのしくみは？',
  'Verify your phone number to get {posts} post credits and {captions} AI caption credits, once. They last {days} days from the day you get them. Whatever is left then expires, and nothing refills each month. Each phone number gets them only once. To keep posting, subscribe to a plan. Each channel uses 1 post credit.':
      '電話番号を認証すると、{posts}投稿クレジットとAIキャプション{captions}回分のクレジットを1回だけもらえます。受け取った日から{days}日間使えます。残りはその後失効し、毎月の追加はありません。1つの電話番号で受け取れるのは1回だけです。投稿を続けるにはプランに登録してください。1チャンネルにつき1投稿クレジットを使います。',
};

const freeWelcomeSpanishUiTranslations = <String, String>{
  'Plans only, no free credits':
      'Solo planes, sin créditos gratis',
  'Free credits are not offered in your country yet, but you can still post with a plan.':
      'Los créditos gratis aún no están disponibles en tu país, pero puedes publicar con un plan.',
  'Verify your phone to get {posts} free post credits and {captions} free AI caption credits for {days} days':
      'Verifica tu teléfono para obtener gratis {posts} créditos de publicación y {captions} créditos de descripciones con IA durante {days} días',
  'Free: {posts} posts + {captions} AI captions for {days} days after phone verification':
      'Gratis: {posts} publicaciones + {captions} descripciones con IA durante {days} días después de verificar tu teléfono',
  'Free credits received. Use them by {date}.':
      'Recibiste los créditos gratis. Úsalos antes del {date}.',
  'Free post credits left: {count}':
      'Créditos de publicación gratis restantes: {count}',
  'Free post credits left: {count}, until {date}':
      'Créditos de publicación gratis restantes: {count}, hasta el {date}',
  'Free caption credits last until {date}':
      'Los créditos gratis de descripciones duran hasta el {date}',
  'No scheduling':
      'Sin programación',
  'You have used all your free credits. Subscribe to a plan to keep posting.':
      'Ya usaste todos tus créditos gratis. Suscríbete a un plan para seguir publicando.',
  'Your free credits have expired. Subscribe to a plan to keep posting.':
      'Tus créditos gratis vencieron. Suscríbete a un plan para seguir publicando.',
  'This phone number already received free credits. Subscribe to a plan to keep posting.':
      'Este número de teléfono ya recibió créditos gratis. Suscríbete a un plan para seguir publicando.',
  'Verify your phone number to use your free credits.':
      'Verifica tu número de teléfono para usar tus créditos gratis.',
  'How do the free credits work?':
      '¿Cómo funcionan los créditos gratis?',
  'Verify your phone number to get {posts} post credits and {captions} AI caption credits, once. They last {days} days from the day you get them. Whatever is left then expires, and nothing refills each month. Each phone number gets them only once. To keep posting, subscribe to a plan. Each channel uses 1 post credit.':
      'Verifica tu número de teléfono para obtener {posts} créditos de publicación y {captions} créditos de descripciones con IA, una sola vez. Duran {days} días desde el día en que los recibes. Lo que quede después vence y no se recarga cada mes. Cada número de teléfono los recibe una sola vez. Para seguir publicando, suscríbete a un plan. Cada canal usa 1 crédito de publicación.',
};

const freeWelcomePortugueseUiTranslations = <String, String>{
  'Plans only, no free credits':
      'Só planos, sem créditos grátis',
  'Free credits are not offered in your country yet, but you can still post with a plan.':
      'Os créditos grátis ainda não estão disponíveis no seu país, mas você pode postar com um plano.',
  'Verify your phone to get {posts} free post credits and {captions} free AI caption credits for {days} days':
      'Verifique seu celular para ganhar {posts} créditos de post e {captions} créditos de legendas com IA grátis por {days} dias',
  'Free: {posts} posts + {captions} AI captions for {days} days after phone verification':
      'Grátis: {posts} posts + {captions} legendas com IA por {days} dias após verificar o celular',
  'Free credits received. Use them by {date}.':
      'Créditos grátis recebidos. Use até {date}.',
  'Free post credits left: {count}':
      'Créditos de post grátis restantes: {count}',
  'Free post credits left: {count}, until {date}':
      'Créditos de post grátis restantes: {count}, até {date}',
  'Free caption credits last until {date}':
      'Os créditos grátis de legendas valem até {date}',
  'No scheduling':
      'Sem agendamento',
  'You have used all your free credits. Subscribe to a plan to keep posting.':
      'Você usou todos os seus créditos grátis. Assine um plano para continuar postando.',
  'Your free credits have expired. Subscribe to a plan to keep posting.':
      'Seus créditos grátis expiraram. Assine um plano para continuar postando.',
  'This phone number already received free credits. Subscribe to a plan to keep posting.':
      'Este número de celular já recebeu créditos grátis. Assine um plano para continuar postando.',
  'Verify your phone number to use your free credits.':
      'Verifique seu número de celular para usar seus créditos grátis.',
  'How do the free credits work?':
      'Como funcionam os créditos grátis?',
  'Verify your phone number to get {posts} post credits and {captions} AI caption credits, once. They last {days} days from the day you get them. Whatever is left then expires, and nothing refills each month. Each phone number gets them only once. To keep posting, subscribe to a plan. Each channel uses 1 post credit.':
      'Verifique seu número de celular para ganhar {posts} créditos de post e {captions} créditos de legendas com IA, uma única vez. Eles valem por {days} dias a partir do dia em que você os recebe. O que sobrar depois expira, e nada é renovado a cada mês. Cada número de celular recebe só uma vez. Para continuar postando, assine um plano. Cada canal usa 1 crédito de post.',
};
