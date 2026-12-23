/// App-owned copy added with the fixes of the full check (2026-12-23): the
/// choice between two versions of the store page, a website post whose answer
/// got lost, and what disconnecting a channel does. Values are Vietnamese and
/// Filipino (Tagalog). The Japanese, Spanish and Portuguese copy are the maps
/// below, spread into their catalogs.
const fullCheckUiTranslations = <String, (String, String)>{
  'The page published last is different from the copy on this device. It may have been changed on another device or on the website. Choose which one to continue with. If you choose the published page, the changes on this device are lost.':
      (
    'Trang xuất bản gần nhất khác với bản trên thiết bị này. Có thể trang đã được sửa trên thiết bị khác hoặc trên trang web. Hãy chọn bản để dùng tiếp. Nếu chọn trang đã xuất bản, các thay đổi trên thiết bị này sẽ mất.',
    'Iba ang huling na-publish na page sa kopya sa device na ito. Maaaring binago ito sa ibang device o sa website. Piliin kung alin ang itutuloy. Kapag pinili ang na-publish na page, mawawala ang mga pagbabago sa device na ito.'
  ),
  'Use the published page': (
    'Dùng trang đã xuất bản',
    'Gamitin ang na-publish na page'
  ),
  'Use the copy on this device': (
    'Dùng bản trên thiết bị này',
    'Gamitin ang kopya sa device na ito'
  ),
  'Choose which version of the page to use first, then publish.': (
    'Hãy chọn bản trang muốn dùng trước, rồi xuất bản.',
    'Piliin muna kung aling bersyon ng page ang gagamitin, saka mag-publish.'
  ),
  'The page was changed on another device or on the website. Check it, then publish again.':
      (
    'Trang đã được thay đổi trên thiết bị khác hoặc trên trang web. Hãy kiểm tra rồi xuất bản lại.',
    'Binago ang page sa ibang device o sa website. Tingnan muna, saka mag-publish ulit.'
  ),
  'Now using the published page.': (
    'Đang dùng trang đã xuất bản.',
    'Ginagamit na ang na-publish na page.'
  ),
  'Your last post reached PostDee. See its result in Calendar.': (
    'PostDee đã nhận bài đăng trước của bạn. Xem kết quả trong Lịch.',
    'Natanggap ng PostDee ang huli mong post. Tingnan ang resulta sa Kalendaryo.'
  ),
  'Could not check whether this clip was already sent. Check your internet connection and try again.': (
    'Không kiểm tra được clip này đã được gửi hay chưa. Kiểm tra kết nối internet rồi thử lại.',
    'Hindi masuri kung naipadala na ang clip na ito. Tingnan ang internet connection mo at subukan muli.'
  ),
  'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.': (
    'PostDee đã nhận bài đăng trước của bạn. Bài này chưa được gửi. Nhấn lại nút đó để gửi.',
    'Natanggap ng PostDee ang huli mong post. Hindi pa naipapadala ang isang ito. Pindutin ulit ang parehong button para ipadala.'
  ),
  'Your last post reached PostDee, but posting failed. See why in Calendar.': (
    'PostDee đã nhận bài đăng trước của bạn nhưng đăng không thành công. Xem lý do trong Lịch.',
    'Natanggap ng PostDee ang huli mong post, pero hindi ito na-post. Tingnan ang dahilan sa Kalendaryo.'
  ),
  'Your last post reached PostDee, but it was not sent to: {platforms}': (
    'PostDee đã nhận bài đăng trước của bạn, nhưng bài chưa được gửi đến: {platforms}',
    'Natanggap ng PostDee ang huli mong post, pero hindi ito naipadala sa: {platforms}'
  ),
  'PostDee cannot post to this channel until you connect it again. Posts scheduled on this channel will not be sent, and their credits come back. If you connect it again later, check Calendar and schedule again the posts that were not sent.':
      (
    'PostDee không thể đăng lên kênh này cho đến khi bạn kết nối lại. Các bài đã lên lịch trên kênh này sẽ không được gửi và được hoàn lại lượt đăng. Nếu sau này bạn kết nối lại, hãy xem Lịch và lên lịch lại những bài chưa được gửi.',
    'Hindi makakapag-post ang PostDee sa channel na ito hangga’t hindi mo ito ikinokonekta muli. Hindi na ipapadala ang mga post na naka-iskedyul sa channel na ito, at ibabalik ang credit nila. Kung ikokonekta mo ito ulit, tingnan ang Kalendaryo at i-iskedyul muli ang mga post na hindi naipadala.'
  ),
};

const fullCheckJapaneseUiTranslations = <String, String>{
  'The page published last is different from the copy on this device. It may have been changed on another device or on the website. Choose which one to continue with. If you choose the published page, the changes on this device are lost.':
      '最後に公開されたページは、この端末のコピーと異なります。別の端末またはウェブサイトで変更された可能性があります。どちらを使うか選んでください。公開済みのページを選ぶと、この端末での変更は失われます。',
  'Use the published page': '公開済みのページを使う',
  'Use the copy on this device': 'この端末のコピーを使う',
  'Choose which version of the page to use first, then publish.':
      '先にどちらのページを使うか選んでから、公開してください。',
  'The page was changed on another device or on the website. Check it, then publish again.':
      'ページが別の端末またはウェブサイトで変更されました。確認してから、もう一度公開してください。',
  'Now using the published page.': '公開済みのページに切り替えました。',
  'Your last post reached PostDee. See its result in Calendar.':
      '前回の投稿はPostDeeに届いています。結果はカレンダーで確認できます。',
  'Could not check whether this clip was already sent. Check your internet connection and try again.':
      'このクリップがすでに送信されたかどうかを確認できませんでした。インターネット接続を確認して、もう一度お試しください。',
  'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.':
      '前回の投稿はPostDeeに届いています。この投稿はまだ送信していません。同じボタンをもう一度押すと送信します。',
  'Your last post reached PostDee, but posting failed. See why in Calendar.':
      '前回の投稿はPostDeeに届いていますが、投稿に失敗しました。理由はカレンダーで確認できます。',
  'Your last post reached PostDee, but it was not sent to: {platforms}':
      '前回の投稿はPostDeeに届いていますが、{platforms}には送信されていません。',
  'PostDee cannot post to this channel until you connect it again. Posts scheduled on this channel will not be sent, and their credits come back. If you connect it again later, check Calendar and schedule again the posts that were not sent.':
      '再連携するまで、PostDeeはこのチャンネルに投稿できません。このチャンネルの予約投稿は送信されず、クレジットが戻ります。あとで再連携した場合は、カレンダーを確認し、送信されなかった投稿をもう一度予約してください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const fullCheckSpanishUiTranslations = <String, String>{
  'The page published last is different from the copy on this device. It may have been changed on another device or on the website. Choose which one to continue with. If you choose the published page, the changes on this device are lost.':
      'La última página publicada es distinta de la copia en este dispositivo. Es posible que se haya cambiado en otro dispositivo o en el sitio web. Elige con cuál continuar. Si eliges la página publicada, se perderán los cambios de este dispositivo.',
  'Use the published page': 'Usar la página publicada',
  'Use the copy on this device': 'Usar la copia de este dispositivo',
  'Choose which version of the page to use first, then publish.':
      'Primero elige qué versión de la página usar y luego publica.',
  'The page was changed on another device or on the website. Check it, then publish again.':
      'La página se cambió en otro dispositivo o en el sitio web. Revísala y vuelve a publicar.',
  'Now using the published page.': 'Ahora usas la página publicada.',
  'Your last post reached PostDee. See its result in Calendar.':
      'Tu última publicación llegó a PostDee. Mira el resultado en el Calendario.',
  'Could not check whether this clip was already sent. Check your internet connection and try again.':
      'No se pudo revisar si este clip ya se envió. Revisa tu conexión a internet e intenta de nuevo.',
  'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.':
      'Tu última publicación llegó a PostDee. Esta todavía no se ha enviado. Presiona el mismo botón de nuevo para enviarla.',
  'Your last post reached PostDee, but posting failed. See why in Calendar.':
      'Tu última publicación llegó a PostDee, pero no se pudo publicar. Mira el motivo en el Calendario.',
  'Your last post reached PostDee, but it was not sent to: {platforms}':
      'Tu última publicación llegó a PostDee, pero no se envió a: {platforms}',
  'PostDee cannot post to this channel until you connect it again. Posts scheduled on this channel will not be sent, and their credits come back. If you connect it again later, check Calendar and schedule again the posts that were not sent.':
      'PostDee no podrá publicar en este canal hasta que lo vuelvas a conectar. Las publicaciones programadas en este canal no se enviarán y se devolverán sus créditos. Si lo vuelves a conectar más tarde, revisa el Calendario y programa de nuevo las publicaciones que no se enviaron.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const fullCheckPortugueseUiTranslations = <String, String>{
  'The page published last is different from the copy on this device. It may have been changed on another device or on the website. Choose which one to continue with. If you choose the published page, the changes on this device are lost.':
      'A última página publicada é diferente da cópia neste dispositivo. Ela pode ter sido alterada em outro dispositivo ou no site. Escolha com qual continuar. Se você escolher a página publicada, as alterações neste dispositivo serão perdidas.',
  'Use the published page': 'Usar a página publicada',
  'Use the copy on this device': 'Usar a cópia deste dispositivo',
  'Choose which version of the page to use first, then publish.':
      'Primeiro escolha qual versão da página usar e depois publique.',
  'The page was changed on another device or on the website. Check it, then publish again.':
      'A página foi alterada em outro dispositivo ou no site. Confira e publique de novo.',
  'Now using the published page.': 'Agora você está usando a página publicada.',
  'Your last post reached PostDee. See its result in Calendar.':
      'Seu último post chegou ao PostDee. Veja o resultado no Calendário.',
  'Could not check whether this clip was already sent. Check your internet connection and try again.':
      'Não foi possível verificar se este clipe já foi enviado. Confira sua conexão com a internet e tente de novo.',
  'Your last post reached PostDee. This one has not been sent yet. Press the same button again to send it.':
      'Seu último post chegou ao PostDee. Este ainda não foi enviado. Toque no mesmo botão de novo para enviar.',
  'Your last post reached PostDee, but posting failed. See why in Calendar.':
      'Seu último post chegou ao PostDee, mas não foi publicado. Veja o motivo no Calendário.',
  'Your last post reached PostDee, but it was not sent to: {platforms}':
      'Seu último post chegou ao PostDee, mas não foi enviado para: {platforms}',
  'PostDee cannot post to this channel until you connect it again. Posts scheduled on this channel will not be sent, and their credits come back. If you connect it again later, check Calendar and schedule again the posts that were not sent.':
      'O PostDee não vai conseguir postar neste canal até você conectá-lo de novo. Os posts agendados neste canal não serão enviados, e os créditos deles voltam. Se você conectar de novo mais tarde, confira o Calendário e agende outra vez os posts que não foram enviados.',
};
