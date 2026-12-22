/// App-owned copy for the failure notices of the 2026-12-22 audit: what
/// went wrong and what to do next, in place of a generic line or silence.
/// Values are Vietnamese and Filipino (Tagalog). The Japanese, Spanish and
/// Portuguese copy are the maps below, spread into their catalogs.
const clearFailureUiTranslations = <String, (String, String)>{
  '{platform} is not connected yet. Press Connect to try again.': (
    'Chưa kết nối {platform}. Nhấn Kết nối để thử lại.',
    'Hindi pa nakakonekta ang {platform}. Pindutin ang Ikonekta para subukan muli.'
  ),
  'Could not connect {platform}. Press Connect to try again.': (
    'Không kết nối được {platform}. Nhấn Kết nối để thử lại.',
    'Hindi nakonekta ang {platform}. Pindutin ang Ikonekta para subukan muli.'
  ),
  'The cover file is no longer on this device. Choose a cover again, then try once more.': (
    'Tệp ảnh bìa không còn trên thiết bị này. Hãy chọn lại ảnh bìa rồi thử lại.',
    'Wala na sa device na ito ang file ng cover. Pumili ulit ng cover, saka subukan muli.'
  ),
  'Could not copy. Please try again.': (
    'Không sao chép được. Vui lòng thử lại.',
    'Hindi nakopya. Subukan muli.'
  ),
  'Could not check this post. Check your internet connection and try again.': (
    'Không kiểm tra được bài đăng này. Kiểm tra kết nối internet rồi thử lại.',
    'Hindi masuri ang post na ito. Tingnan ang internet connection mo at subukan muli.'
  ),
  'We could not tell if this post was sent. Refresh when you are online before trying again.': (
    'Chưa biết bài đăng này đã được gửi hay chưa. Khi có mạng, hãy làm mới trước khi thử lại.',
    'Hindi namin alam kung naipadala na ang post na ito. Kapag online ka na, mag-refresh muna bago subukan muli.'
  ),
  'Your automatic channels were sent, but the reminder channels were not. Press the same button again to send only the rest.': (
    'Các kênh tự động đã được gửi, nhưng các kênh nhắc đăng thì chưa. Nhấn lại nút đó để chỉ gửi phần còn lại.',
    'Naipadala na sa mga automatic na channel, pero hindi pa sa mga channel na may paalala. Pindutin ulit ang parehong button para ipadala lang ang natitira.'
  ),
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.": (
    'Tài khoản này đã đạt giới hạn đăng trong ngày của TikTok nên video này chưa được đăng. Đây không phải lỗi của video. Hãy thử lại vào ngày mai.',
    'Naabot na ng account na ito ang limitasyon ng TikTok sa pag-post sa isang araw kaya hindi na-post ang video na ito. Walang problema sa video mo. Subukan muli bukas.'
  ),
  'PostDee is being updated, so it cannot post right now. Please try again later.': (
    'PostDee đang được cập nhật nên hiện chưa thể đăng bài. Vui lòng thử lại sau.',
    'Ina-update ang PostDee kaya hindi pa makapag-post ngayon. Subukan muli mamaya.'
  ),
  'Instagram did not accept this video file. Save it again from your editing app, then try again.': (
    'Instagram không nhận tệp video này. Hãy lưu lại video từ ứng dụng chỉnh sửa rồi thử lại.',
    'Hindi tinanggap ng Instagram ang video file na ito. I-save ito ulit mula sa editing app mo, saka subukan muli.'
  ),
};

const clearFailureJapaneseUiTranslations = <String, String>{
  '{platform} is not connected yet. Press Connect to try again.':
      '{platform}はまだ連携されていません。「連携する」を押してもう一度お試しください。',
  'Could not connect {platform}. Press Connect to try again.':
      '{platform}を連携できませんでした。「連携する」を押してもう一度お試しください。',
  'The cover file is no longer on this device. Choose a cover again, then try once more.':
      'カバー画像のファイルがこの端末に見つかりません。カバーを選び直してから、もう一度お試しください。',
  'Could not copy. Please try again.':
      'コピーできませんでした。もう一度お試しください。',
  'Could not check this post. Check your internet connection and try again.':
      'この投稿を確認できませんでした。インターネット接続を確認して、もう一度お試しください。',
  'We could not tell if this post was sent. Refresh when you are online before trying again.':
      'この投稿が送信されたかどうかを確認できませんでした。オンラインになったら、もう一度試す前に更新してください。',
  'Your automatic channels were sent, but the reminder channels were not. Press the same button again to send only the rest.':
      '自動投稿のチャンネルには送信しましたが、リマインダーのチャンネルにはまだ送信できていません。同じボタンをもう一度押すと、残りだけを送信します。',
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.":
      'このアカウントはTikTokの1日の投稿上限に達したため、この動画は投稿されていません。動画に問題があるわけではありません。明日もう一度お試しください。',
  'PostDee is being updated, so it cannot post right now. Please try again later.':
      'PostDeeを更新しているため、現在は投稿できません。しばらくしてからもう一度お試しください。',
  'Instagram did not accept this video file. Save it again from your editing app, then try again.':
      'Instagramがこの動画ファイルを受け付けませんでした。編集アプリで保存し直してから、もう一度お試しください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const clearFailureSpanishUiTranslations = <String, String>{
  '{platform} is not connected yet. Press Connect to try again.':
      '{platform} aún no está conectado. Presiona Conectar para intentar de nuevo.',
  'Could not connect {platform}. Press Connect to try again.':
      'No se pudo conectar {platform}. Presiona Conectar para intentar de nuevo.',
  'The cover file is no longer on this device. Choose a cover again, then try once more.':
      'El archivo de la portada ya no está en este dispositivo. Elige la portada de nuevo y vuelve a intentar.',
  'Could not copy. Please try again.':
      'No se pudo copiar. Intenta de nuevo.',
  'Could not check this post. Check your internet connection and try again.':
      'No se pudo revisar esta publicación. Revisa tu conexión a internet e intenta de nuevo.',
  'We could not tell if this post was sent. Refresh when you are online before trying again.':
      'No pudimos saber si esta publicación se envió. Cuando tengas internet, actualiza antes de intentar de nuevo.',
  'Your automatic channels were sent, but the reminder channels were not. Press the same button again to send only the rest.':
      'Se envió a tus canales automáticos, pero no a los canales con recordatorio. Presiona el mismo botón de nuevo para enviar solo lo que falta.',
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.":
      'Esta cuenta llegó al límite diario de publicaciones de TikTok, así que este video no se publicó. No es un problema de tu video. Intenta de nuevo mañana.',
  'PostDee is being updated, so it cannot post right now. Please try again later.':
      'PostDee se está actualizando, así que ahora no se puede publicar. Intenta de nuevo más tarde.',
  'Instagram did not accept this video file. Save it again from your editing app, then try again.':
      'Instagram no aceptó este archivo de video. Vuelve a guardarlo desde tu app de edición y luego intenta de nuevo.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const clearFailurePortugueseUiTranslations = <String, String>{
  '{platform} is not connected yet. Press Connect to try again.':
      '{platform} ainda não está conectado. Toque em Conectar para tentar de novo.',
  'Could not connect {platform}. Press Connect to try again.':
      'Não foi possível conectar {platform}. Toque em Conectar para tentar de novo.',
  'The cover file is no longer on this device. Choose a cover again, then try once more.':
      'O arquivo da capa não está mais neste dispositivo. Escolha a capa de novo e tente outra vez.',
  'Could not copy. Please try again.':
      'Não foi possível copiar. Tente de novo.',
  'Could not check this post. Check your internet connection and try again.':
      'Não foi possível verificar este post. Confira sua conexão com a internet e tente de novo.',
  'We could not tell if this post was sent. Refresh when you are online before trying again.':
      'Não deu para saber se este post foi enviado. Quando estiver online, atualize antes de tentar de novo.',
  'Your automatic channels were sent, but the reminder channels were not. Press the same button again to send only the rest.':
      'Seus canais automáticos foram enviados, mas os canais com lembrete não. Toque no mesmo botão de novo para enviar só o restante.',
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.":
      'Esta conta atingiu o limite diário de posts do TikTok, então este vídeo não foi postado. Não é um problema do seu vídeo. Tente de novo amanhã.',
  'PostDee is being updated, so it cannot post right now. Please try again later.':
      'O PostDee está sendo atualizado, então não dá para postar agora. Tente de novo mais tarde.',
  'Instagram did not accept this video file. Save it again from your editing app, then try again.':
      'O Instagram não aceitou este arquivo de vídeo. Salve o vídeo de novo no seu app de edição e depois tente de novo.',
};
