/// App-owned copy for a send that goes on while the member is in another app
/// (owner decision 2026-12-11): the send page's notices and the sending
/// notification (publish_background_send.dart). Values are Vietnamese and
/// Filipino (Tagalog); the Japanese, Spanish and Portuguese maps below are
/// spread into their catalogs.
const backgroundSendUiTranslations = <String, (String, String)>{
  'You can leave the app. PostDee keeps preparing and sending until it finishes. You can cancel until PostDee starts creating the post.':
      (
    'Bạn có thể rời ứng dụng. PostDee sẽ tiếp tục chuẩn bị và gửi đến khi xong. Bạn có thể hủy cho đến khi PostDee bắt đầu tạo bài đăng.',
    'Puwede kang umalis sa app. Itutuloy ng PostDee ang paghahanda at pagpapadala hanggang matapos. Puwede kang magkansela hanggang simulan ng PostDee ang paggawa ng post.'
  ),
  'You can leave the app. PostDee keeps preparing and sending until it finishes. This step cannot be cancelled.':
      (
    'Bạn có thể rời ứng dụng. PostDee sẽ tiếp tục chuẩn bị và gửi đến khi xong. Chưa thể hủy ở bước này.',
    'Puwede kang umalis sa app. Itutuloy ng PostDee ang paghahanda at pagpapadala hanggang matapos. Hindi makakansela sa hakbang na ito.'
  ),
  'PostDee has started creating the post, so it cannot be cancelled. You can leave the app; PostDee will finish sending it.':
      (
    'PostDee đã bắt đầu tạo bài đăng nên không thể hủy. Bạn có thể rời ứng dụng; PostDee sẽ gửi đến khi xong.',
    'Sinimulan na ng PostDee ang paggawa ng post kaya hindi na makakansela. Puwede kang umalis sa app; tatapusin ng PostDee ang pagpapadala.'
  ),
  'You can leave the app. PostDee keeps preparing and sending the clips until it finishes.':
      (
    'Bạn có thể rời ứng dụng. PostDee sẽ tiếp tục chuẩn bị và gửi các video đến khi xong.',
    'Puwede kang umalis sa app. Itutuloy ng PostDee ang paghahanda at pagpapadala ng mga clip hanggang matapos.'
  ),
  'PostDee is sending your post': (
    'PostDee đang gửi bài đăng của bạn',
    'Ipinapadala ng PostDee ang post mo'
  ),
  'Tap to see the result.': (
    'Chạm để xem kết quả.',
    'I-tap para makita ang resulta.'
  ),
  'Your draft is still on this device. Tap to open PostDee and try again.': (
    'Bản nháp vẫn còn trên thiết bị này. Chạm để mở PostDee và thử lại.',
    'Nasa device na ito pa rin ang iyong draft. I-tap para buksan ang PostDee at subukang muli.'
  ),
  'PostDee stopped sending this post': (
    'PostDee đã dừng gửi bài đăng này',
    'Itinigil ng PostDee ang pagpapadala ng post na ito'
  ),
  'Tap to open PostDee and see why.': (
    'Chạm để mở PostDee và xem lý do.',
    'I-tap para buksan ang PostDee at makita kung bakit.'
  ),
};

const backgroundSendJapaneseUiTranslations = <String, String>{
  'You can leave the app. PostDee keeps preparing and sending until it finishes. You can cancel until PostDee starts creating the post.':
      'アプリを離れても大丈夫です。PostDeeが準備と送信を最後まで続けます。PostDeeが投稿の作成を始めるまではキャンセルできます。',
  'You can leave the app. PostDee keeps preparing and sending until it finishes. This step cannot be cancelled.':
      'アプリを離れても大丈夫です。PostDeeが準備と送信を最後まで続けます。この手順はキャンセルできません。',
  'PostDee has started creating the post, so it cannot be cancelled. You can leave the app; PostDee will finish sending it.':
      'PostDeeが投稿の作成を始めたため、キャンセルできません。アプリを離れても、PostDeeが送信を最後まで行います。',
  'You can leave the app. PostDee keeps preparing and sending the clips until it finishes.':
      'アプリを離れても大丈夫です。PostDeeがクリップの準備と送信を最後まで続けます。',
  'PostDee is sending your post': 'PostDeeが投稿を送信しています',
  'Tap to see the result.': 'タップして結果を確認できます。',
  'Your draft is still on this device. Tap to open PostDee and try again.':
      '下書きはこの端末に残っています。タップしてPostDeeを開き、もう一度お試しください。',
  'PostDee stopped sending this post': 'PostDeeはこの投稿の送信を止めました',
  'Tap to open PostDee and see why.': 'タップしてPostDeeを開くと、理由を確認できます。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const backgroundSendSpanishUiTranslations = <String, String>{
  'You can leave the app. PostDee keeps preparing and sending until it finishes. You can cancel until PostDee starts creating the post.':
      'Puedes salir de la app. PostDee sigue preparando y enviando hasta terminar. Puedes cancelar hasta que PostDee empiece a crear la publicación.',
  'You can leave the app. PostDee keeps preparing and sending until it finishes. This step cannot be cancelled.':
      'Puedes salir de la app. PostDee sigue preparando y enviando hasta terminar. Este paso no se puede cancelar.',
  'PostDee has started creating the post, so it cannot be cancelled. You can leave the app; PostDee will finish sending it.':
      'PostDee ya empezó a crear la publicación, así que no se puede cancelar. Puedes salir de la app; PostDee terminará de enviarla.',
  'You can leave the app. PostDee keeps preparing and sending the clips until it finishes.':
      'Puedes salir de la app. PostDee sigue preparando y enviando los clips hasta terminar.',
  'PostDee is sending your post': 'PostDee está enviando tu publicación',
  'Tap to see the result.': 'Toca para ver el resultado.',
  'Your draft is still on this device. Tap to open PostDee and try again.':
      'Tu borrador sigue en este dispositivo. Toca para abrir PostDee e intentarlo de nuevo.',
  'PostDee stopped sending this post': 'PostDee dejó de enviar esta publicación',
  'Tap to open PostDee and see why.': 'Toca para abrir PostDee y ver el motivo.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const backgroundSendPortugueseUiTranslations = <String, String>{
  'You can leave the app. PostDee keeps preparing and sending until it finishes. You can cancel until PostDee starts creating the post.':
      'Você pode sair do app. A PostDee continua preparando e enviando até terminar. Você pode cancelar até a PostDee começar a criar o post.',
  'You can leave the app. PostDee keeps preparing and sending until it finishes. This step cannot be cancelled.':
      'Você pode sair do app. A PostDee continua preparando e enviando até terminar. Esta etapa não pode ser cancelada.',
  'PostDee has started creating the post, so it cannot be cancelled. You can leave the app; PostDee will finish sending it.':
      'A PostDee já começou a criar o post, então não é possível cancelar. Você pode sair do app; a PostDee termina de enviá-lo.',
  'You can leave the app. PostDee keeps preparing and sending the clips until it finishes.':
      'Você pode sair do app. A PostDee continua preparando e enviando os clipes até terminar.',
  'PostDee is sending your post': 'A PostDee está enviando seu post',
  'Tap to see the result.': 'Toque para ver o resultado.',
  'Your draft is still on this device. Tap to open PostDee and try again.':
      'Seu rascunho continua neste dispositivo. Toque para abrir a PostDee e tentar de novo.',
  'PostDee stopped sending this post': 'A PostDee parou de enviar este post',
  'Tap to open PostDee and see why.': 'Toque para abrir a PostDee e ver o motivo.',
};
