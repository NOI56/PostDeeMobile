/// App-owned copy for a clip set part whose posting time passed (2026-12-15):
/// a part whose upload was kept may get a new time once PostDee says it was
/// not sent, and a passed time is named instead of the plan limit or "the
/// details do not match". Values are Vietnamese and Filipino (Tagalog); the
/// Japanese, Spanish and Portuguese maps below are spread into their
/// catalogs.
const clipGroupRetimeUiTranslations = <String, (String, String)>{
  'The posting time of some clips has passed. Choose a new time, then send again.':
      (
    'Giờ đăng của một số video đã qua. Hãy chọn giờ mới rồi gửi lại.',
    'Lumipas na ang oras ng pag-post ng ilang clip. Pumili ng bagong oras, saka ipadala muli.'
  ),
  'This clip’s posting time has passed. Choose a new time and send again. It will not be uploaded again.':
      (
    'Giờ đăng của video này đã qua. Hãy chọn giờ mới rồi gửi lại. Video sẽ không phải tải lên lần nữa.',
    'Lumipas na ang oras ng pag-post ng clip na ito. Pumili ng bagong oras at ipadala muli. Hindi na ito ia-upload ulit.'
  ),
  'Choose a new time': ('Chọn giờ mới', 'Pumili ng bagong oras'),
  'This clip was not sent. Choose a new date and time.': (
    'Video này chưa được gửi. Hãy chọn ngày và giờ mới.',
    'Hindi pa naipadala ang clip na ito. Pumili ng bagong petsa at oras.'
  ),
  'PostDee already has this clip. Tap “Send the rest” to continue.': (
    'PostDee đã nhận video này. Chạm “Gửi phần còn lại” để tiếp tục.',
    'Natanggap na ng PostDee ang clip na ito. I-tap ang “Ipadala ang natitira” para magpatuloy.'
  ),
};

const clipGroupRetimeJapaneseUiTranslations = <String, String>{
  'The posting time of some clips has passed. Choose a new time, then send again.':
      '一部のクリップの投稿時間が過ぎました。新しい時間を選んでから、もう一度送信してください。',
  'This clip’s posting time has passed. Choose a new time and send again. It will not be uploaded again.':
      'このクリップの投稿時間が過ぎました。新しい時間を選んで、もう一度送信してください。再アップロードはしません。',
  'Choose a new time': '新しい時間を選ぶ',
  'This clip was not sent. Choose a new date and time.':
      'このクリップはまだ送信されていません。新しい日付と時間を選んでください。',
  'PostDee already has this clip. Tap “Send the rest” to continue.':
      'PostDeeはこのクリップを受け付け済みです。「残りを送信」をタップして続けてください。',
};

/// Latin-American Spanish, spread into `spanishUiTranslations`.
const clipGroupRetimeSpanishUiTranslations = <String, String>{
  'The posting time of some clips has passed. Choose a new time, then send again.':
      'La hora de publicación de algunos clips ya pasó. Elige una nueva hora y vuelve a enviar.',
  'This clip’s posting time has passed. Choose a new time and send again. It will not be uploaded again.':
      'La hora de publicación de este clip ya pasó. Elige una nueva hora y vuelve a enviar. No se volverá a subir.',
  'Choose a new time': 'Elegir una nueva hora',
  'This clip was not sent. Choose a new date and time.':
      'Este clip no se envió. Elige una nueva fecha y hora.',
  'PostDee already has this clip. Tap “Send the rest” to continue.':
      'PostDee ya tiene este clip. Toca “Enviar el resto” para continuar.',
};

/// Brazilian Portuguese, spread into `portugueseUiTranslations`.
const clipGroupRetimePortugueseUiTranslations = <String, String>{
  'The posting time of some clips has passed. Choose a new time, then send again.':
      'O horário de alguns clipes já passou. Escolha um novo horário e envie de novo.',
  'This clip’s posting time has passed. Choose a new time and send again. It will not be uploaded again.':
      'O horário deste clipe já passou. Escolha um novo horário e envie de novo. Não é preciso fazer upload outra vez.',
  'Choose a new time': 'Escolher novo horário',
  'This clip was not sent. Choose a new date and time.':
      'Este clipe não foi enviado. Escolha uma nova data e um novo horário.',
  'PostDee already has this clip. Tap “Send the rest” to continue.':
      'A PostDee já recebeu este clipe. Toque em “Enviar o resto” para continuar.',
};
