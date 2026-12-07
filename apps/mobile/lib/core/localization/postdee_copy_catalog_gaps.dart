/// App-owned copy that every language other than Thai showed in English
/// until 2026-12-08: the call sites were bilingual, but these English
/// messages had no catalog entry (pre-launch audit), plus the AI caption
/// credit-shortage message that replaced the retired "add credits" advice.
/// Values are Vietnamese and Filipino (Tagalog). The Japanese, Spanish and
/// Portuguese text of the same English keys is in the maps below, spread
/// into each language's catalog. `test/ui_copy_catalog_coverage_test.dart`
/// keeps new call sites from slipping past the catalogs again.
const catalogGapUiTranslations = <String, (String, String)>{
  // AI caption credits.
  'Not enough AI credits. {count} credits required. Use Standard mode or upgrade your plan.':
      (
    'Không đủ lượt AI. Cần {count} lượt. Hãy dùng chế độ Tiêu chuẩn hoặc nâng cấp gói.',
    'Kulang ang AI credit. Kailangan ng {count} credit. Gamitin ang Standard mode o mag-upgrade ng plan.'
  ),
  '{count} credit was used to generate these results. Viewing or applying them costs no more.':
      (
    'Đã dùng {count} lượt AI để tạo các kết quả này. Xem hoặc áp dụng không tốn thêm lượt.',
    'Gumamit ng {count} credit para mabuo ang mga resultang ito. Walang dagdag na bawas kapag tiningnan o ginamit mo ang mga ito.'
  ),
  '{count} credits were used to generate these results. Viewing or applying them costs no more.':
      (
    'Đã dùng {count} lượt AI để tạo các kết quả này. Xem hoặc áp dụng không tốn thêm lượt.',
    'Gumamit ng {count} credit para mabuo ang mga resultang ito. Walang dagdag na bawas kapag tiningnan o ginamit mo ang mga ito.'
  ),
  'No credits were used for these results. Viewing or applying them costs no more.':
      (
    'Các kết quả này không tốn lượt AI. Xem hoặc áp dụng cũng không tốn thêm lượt.',
    'Walang credit na nagamit sa mga resultang ito. Walang dagdag na bawas kapag tiningnan o ginamit mo ang mga ito.'
  ),
  'Wait for the clip to finish preparing, then ask AI for a caption.': (
    'Đợi video chuẩn bị xong rồi nhờ AI viết chú thích.',
    'Hintaying matapos ihanda ang clip, saka ipasulat sa AI ang caption.'
  ),
  // Clip set review.
  'Use the shared caption?': (
    'Dùng lại chú thích chung?',
    'Gamitin ulit ang caption ng set?'
  ),
  'Choose a date and time for every clip.': (
    'Chọn ngày và giờ cho mọi video.',
    'Pumili ng petsa at oras para sa bawat clip.'
  ),
  'Review each clip': ('Kiểm tra từng video', 'Suriin ang bawat clip'),
  'Uses the shared caption': (
    'Dùng chú thích chung',
    'Gumagamit ng caption ng set'
  ),
  'Custom caption': ('Chú thích riêng', 'Custom na caption'),
  'Write a caption': ('Viết chú thích', 'Sumulat ng caption'),
  'Next: Choose posting times': (
    'Tiếp theo: Chọn giờ đăng',
    'Susunod: Piliin ang oras ng pag-post'
  ),
  'Next: Review and confirm': (
    'Tiếp theo: Kiểm tra và xác nhận',
    'Susunod: Suriin at kumpirmahin'
  ),
  'This send uses {count} post credit': (
    'Lần gửi này dùng {count} lượt đăng',
    'Gagamit ng {count} post credit ang pagpapadalang ito'
  ),
  // Create post.
  'Preparing clip...': ('Đang chuẩn bị video...', 'Inihahanda ang clip...'),
  'Preparing clip': ('Đang chuẩn bị video', 'Inihahanda ang clip'),
  'Preparing clip {percent}%': (
    'Đang chuẩn bị video {percent}%',
    'Inihahanda ang clip {percent}%'
  ),
  'Wait for the clip to finish preparing, then tap Next again.': (
    'Đợi video chuẩn bị xong rồi nhấn Tiếp theo lần nữa.',
    'Hintaying matapos ihanda ang clip, saka i-tap ulit ang Susunod.'
  ),
  'Wait for the clip to finish preparing, then save the draft.': (
    'Đợi video chuẩn bị xong rồi lưu bản nháp.',
    'Hintaying matapos ihanda ang clip, saka i-save ang draft.'
  ),
  'Stop preparation': ('Dừng chuẩn bị', 'Itigil ang paghahanda'),
  'Stopping...': ('Đang dừng...', 'Humihinto...'),
  'Only you and people you explicitly share with can watch this video.': (
    'Chỉ bạn và những người bạn chọn chia sẻ mới xem được video này.',
    'Ikaw lang at ang mga taong pinili mong bahagian ang makakapanood ng video na ito.'
  ),
  'Anyone with the link can watch and share the link.': (
    'Ai có liên kết đều xem được và có thể chia sẻ liên kết.',
    'Puwedeng manood at magbahagi ng link ang sinumang may link.'
  ),
  'Anyone can watch. This video may appear in search or recommendations.': (
    'Ai cũng xem được. Video này có thể xuất hiện trong tìm kiếm hoặc đề xuất.',
    'Puwedeng manood ang lahat. Maaaring lumabas ang video na ito sa search o sa mga rekomendasyon.'
  ),
  '{seconds} second too long': ('Thừa {seconds} giây', 'Sobra ng {seconds} segundo'),
  // Post details: sending again after an unconfirmed result.
  'Check the channel first': ('Kiểm tra kênh trước', 'Tingnan muna ang channel'),
  'The earlier result could not be confirmed. If the video is already posted, sending again creates a duplicate.':
      (
    'Chưa xác nhận được kết quả trước đó. Nếu video đã được đăng, gửi lại sẽ tạo bài trùng.',
    'Hindi pa makumpirma ang naunang resulta. Kung naka-post na ang video, magkakaroon ng duplicate kapag ipinadala ulit.'
  ),
  'Post again': ('Gửi lại', 'Ipadala ulit'),
  // Store link.
  '1 link': ('1 liên kết', '1 link'),
  '{count} links': ('{count} liên kết', '{count} link'),
  'Anuphan • Sample text': ('Anuphan • Văn bản mẫu', 'Anuphan • Halimbawang text'),
  'Prompt • Sample text': ('Prompt • Văn bản mẫu', 'Prompt • Halimbawang text'),
  'System • Sample text': ('Hệ thống • Văn bản mẫu', 'System • Halimbawang text'),
  'Add cover image': ('Thêm ảnh bìa', 'Magdagdag ng cover image'),
  'Change cover image': ('Đổi ảnh bìa', 'Palitan ang cover image'),
  'Remove cover image': ('Xóa ảnh bìa', 'Alisin ang cover image'),
  'Add background image': ('Thêm ảnh nền', 'Magdagdag ng background image'),
  'Change background image': ('Đổi ảnh nền', 'Palitan ang background image'),
  'Remove background image': ('Xóa ảnh nền', 'Alisin ang background image'),
  // Account deletion: confirming the member's identity first.
  'Your account was not deleted': (
    'Tài khoản của bạn chưa bị xóa',
    'Hindi na-delete ang account mo'
  ),
  'Not confirmed yet. Your account has not been deleted.': (
    'Chưa xác nhận. Tài khoản của bạn chưa bị xóa.',
    'Hindi pa nakumpirma. Hindi pa na-delete ang account mo.'
  ),
  'That Google account does not match this account. Please choose again.': (
    'Tài khoản Google đó không khớp với tài khoản này. Vui lòng chọn lại.',
    'Hindi tugma ang Google account na iyon sa account na ito. Pumili ulit.'
  ),
  'Wrong password. Please try again.': (
    'Sai mật khẩu. Vui lòng thử lại.',
    'Mali ang password. Subukan muli.'
  ),
  'Could not confirm your identity. Your account has not been deleted. Please try again.':
      (
    'Không thể xác minh danh tính của bạn. Tài khoản của bạn chưa bị xóa. Vui lòng thử lại.',
    'Hindi makumpirma ang pagkakakilanlan mo. Hindi pa na-delete ang account mo. Subukan muli.'
  ),
  'Enter your password first.': (
    'Hãy nhập mật khẩu trước.',
    'Ilagay muna ang password mo.'
  ),
  'Confirm your identity': (
    'Xác minh danh tính',
    'Kumpirmahin ang pagkakakilanlan mo'
  ),
  'For your safety, choose the Google account you sign in with again. Your account is deleted right after.':
      (
    'Để bảo mật, hãy chọn lại tài khoản Google bạn dùng để đăng nhập. Tài khoản sẽ bị xóa ngay sau đó.',
    'Para sa seguridad mo, piliin muli ang Google account na ginagamit mo sa pag-sign in. Ide-delete agad ang account pagkatapos.'
  ),
  'For your safety, enter the password for this account again. Your account is deleted right after.':
      (
    'Để bảo mật, hãy nhập lại mật khẩu của tài khoản này. Tài khoản sẽ bị xóa ngay sau đó.',
    'Para sa seguridad mo, ilagay muli ang password ng account na ito. Ide-delete agad ang account pagkatapos.'
  ),
  'Confirm with Google': ('Xác nhận với Google', 'Kumpirmahin sa Google'),
  'Confirm and delete': ('Xác nhận và xóa', 'Kumpirmahin at i-delete'),
  'Account deletion is not finished': (
    'Chưa xóa xong tài khoản',
    'Hindi pa tapos ang pag-delete ng account'
  ),
  'For your safety, confirm your identity again. Tap Delete account again and follow the steps.':
      (
    'Để bảo mật, hãy xác minh danh tính lại. Nhấn Xóa tài khoản lần nữa và làm theo các bước.',
    'Para sa seguridad, kumpirmahin muli ang pagkakakilanlan mo. I-tap muli ang I-delete ang account at sundin ang mga hakbang.'
  ),
};

/// Japanese for the keys of [catalogGapUiTranslations].
const catalogGapJapaneseTranslations = <String, String>{
  'Not enough AI credits. {count} credits required. Use Standard mode or upgrade your plan.':
      'AIクレジットが足りません。{count}クレジットが必要です。スタンダードモードを使うか、プランをアップグレードしてください。',
  '{count} credit was used to generate these results. Viewing or applying them costs no more.':
      'これらの結果の生成に{count}クレジットを使いました。表示や適用では追加のクレジットは使いません。',
  '{count} credits were used to generate these results. Viewing or applying them costs no more.':
      'これらの結果の生成に{count}クレジットを使いました。表示や適用では追加のクレジットは使いません。',
  'No credits were used for these results. Viewing or applying them costs no more.':
      'これらの結果ではクレジットを使っていません。表示や適用でもクレジットは使いません。',
  'Wait for the clip to finish preparing, then ask AI for a caption.':
      'クリップの準備が終わるまで待ってから、AIにキャプションを頼んでください。',
  'Use the shared caption?': '共通キャプションに戻しますか？',
  'Choose a date and time for every clip.': 'すべてのクリップの日付と時間を選んでください。',
  'Review each clip': 'クリップごとに確認',
  'Uses the shared caption': '共通キャプションを使用',
  'Custom caption': '個別キャプション',
  'Write a caption': 'キャプションを書く',
  'Next: Choose posting times': '次へ：投稿時間を選択',
  'Next: Review and confirm': '次へ：確認して確定',
  'This send uses {count} post credit': 'この送信で投稿クレジットを{count}使います',
  'Preparing clip...': 'クリップを準備中...',
  'Preparing clip': 'クリップを準備中',
  'Preparing clip {percent}%': 'クリップを準備中 {percent}%',
  'Wait for the clip to finish preparing, then tap Next again.':
      'クリップの準備が終わるまで待ってから、もう一度「次へ」をタップしてください。',
  'Wait for the clip to finish preparing, then save the draft.':
      'クリップの準備が終わるまで待ってから、下書きを保存してください。',
  'Stop preparation': '準備を中止',
  'Stopping...': '停止中...',
  'Only you and people you explicitly share with can watch this video.':
      'この動画を見られるのは、あなたと共有相手として選んだ人だけです。',
  'Anyone with the link can watch and share the link.':
      'リンクを知っている人は誰でも視聴でき、リンクを共有することもできます。',
  'Anyone can watch. This video may appear in search or recommendations.':
      '誰でも視聴できます。この動画は検索結果やおすすめに表示されることがあります。',
  '{seconds} second too long': '{seconds}秒オーバー',
  'Check the channel first': '先にチャンネルを確認',
  'The earlier result could not be confirmed. If the video is already posted, sending again creates a duplicate.':
      '前回の結果を確認できませんでした。動画がすでに投稿されている場合、再送信すると重複して投稿されます。',
  'Post again': '再送信',
  '1 link': 'リンク1件',
  '{count} links': 'リンク{count}件',
  'Anuphan • Sample text': 'Anuphan • サンプルテキスト',
  'Prompt • Sample text': 'Prompt • サンプルテキスト',
  'System • Sample text': 'システム • サンプルテキスト',
  'Add cover image': 'カバー画像を追加',
  'Change cover image': 'カバー画像を変更',
  'Remove cover image': 'カバー画像を削除',
  'Add background image': '背景画像を追加',
  'Change background image': '背景画像を変更',
  'Remove background image': '背景画像を削除',
  'Your account was not deleted': 'アカウントは削除されていません',
  'Not confirmed yet. Your account has not been deleted.':
      'まだ確認されていません。アカウントは削除されていません。',
  'That Google account does not match this account. Please choose again.':
      '選んだGoogleアカウントはこのアカウントと一致しません。もう一度選んでください。',
  'Wrong password. Please try again.': 'パスワードが違います。もう一度お試しください。',
  'Could not confirm your identity. Your account has not been deleted. Please try again.':
      '本人確認ができませんでした。アカウントは削除されていません。もう一度お試しください。',
  'Enter your password first.': '先にパスワードを入力してください。',
  'Confirm your identity': '本人確認',
  'For your safety, choose the Google account you sign in with again. Your account is deleted right after.':
      '安全のため、ログインに使っているGoogleアカウントをもう一度選んでください。選ぶとすぐにアカウントが削除されます。',
  'For your safety, enter the password for this account again. Your account is deleted right after.':
      '安全のため、このアカウントのパスワードをもう一度入力してください。入力するとすぐにアカウントが削除されます。',
  'Confirm with Google': 'Googleで確認',
  'Confirm and delete': '確認して削除',
  'Account deletion is not finished': 'アカウントの削除が完了していません',
  'For your safety, confirm your identity again. Tap Delete account again and follow the steps.':
      '安全のため、もう一度本人確認が必要です。「アカウントを削除」をもう一度タップして、手順に従ってください。',
};

/// Latin-American Spanish for the keys of [catalogGapUiTranslations].
const catalogGapSpanishTranslations = <String, String>{
  'Not enough AI credits. {count} credits required. Use Standard mode or upgrade your plan.':
      'No tienes suficientes créditos de IA. Se necesitan {count} créditos. Usa el modo Standard o mejora tu plan.',
  '{count} credit was used to generate these results. Viewing or applying them costs no more.':
      'Se usó {count} crédito para generar estos resultados. Verlos o aplicarlos no cuesta más.',
  '{count} credits were used to generate these results. Viewing or applying them costs no more.':
      'Se usaron {count} créditos para generar estos resultados. Verlos o aplicarlos no cuesta más.',
  'No credits were used for these results. Viewing or applying them costs no more.':
      'Estos resultados no usaron créditos. Verlos o aplicarlos no cuesta más.',
  'Wait for the clip to finish preparing, then ask AI for a caption.':
      'Espera a que el clip termine de prepararse y pide a la IA una descripción.',
  'Use the shared caption?': '¿Volver a la descripción compartida?',
  'Choose a date and time for every clip.':
      'Elige una fecha y hora para cada clip.',
  'Review each clip': 'Revisa cada clip',
  'Uses the shared caption': 'Usa la descripción compartida',
  'Custom caption': 'Descripción personalizada',
  'Write a caption': 'Escribe una descripción',
  'Next: Choose posting times': 'Siguiente: elige las horas de publicación',
  'Next: Review and confirm': 'Siguiente: revisa y confirma',
  'This send uses {count} post credit':
      'Este envío usa {count} crédito de publicación',
  'Preparing clip...': 'Preparando el clip...',
  'Preparing clip': 'Preparando el clip',
  'Preparing clip {percent}%': 'Preparando el clip {percent}%',
  'Wait for the clip to finish preparing, then tap Next again.':
      'Espera a que el clip termine de prepararse y toca Siguiente otra vez.',
  'Wait for the clip to finish preparing, then save the draft.':
      'Espera a que el clip termine de prepararse y guarda el borrador.',
  'Stop preparation': 'Detener preparación',
  'Stopping...': 'Deteniendo...',
  'Only you and people you explicitly share with can watch this video.':
      'Solo tú y las personas con quienes lo compartas pueden ver este video.',
  'Anyone with the link can watch and share the link.':
      'Cualquier persona con el enlace puede verlo y compartir el enlace.',
  'Anyone can watch. This video may appear in search or recommendations.':
      'Cualquiera puede verlo. Este video puede aparecer en búsquedas o recomendaciones.',
  '{seconds} second too long': '{seconds} segundo de más',
  'Check the channel first': 'Revisa el canal primero',
  'The earlier result could not be confirmed. If the video is already posted, sending again creates a duplicate.':
      'No se pudo confirmar el resultado anterior. Si el video ya se publicó, enviarlo de nuevo creará un duplicado.',
  'Post again': 'Enviar de nuevo',
  '1 link': '1 enlace',
  '{count} links': '{count} enlaces',
  'Anuphan • Sample text': 'Anuphan • Texto de ejemplo',
  'Prompt • Sample text': 'Prompt • Texto de ejemplo',
  'System • Sample text': 'Sistema • Texto de ejemplo',
  'Add cover image': 'Agregar imagen de portada',
  'Change cover image': 'Cambiar imagen de portada',
  'Remove cover image': 'Quitar imagen de portada',
  'Add background image': 'Agregar imagen de fondo',
  'Change background image': 'Cambiar imagen de fondo',
  'Remove background image': 'Quitar imagen de fondo',
  'Your account was not deleted': 'Tu cuenta no se eliminó',
  'Not confirmed yet. Your account has not been deleted.':
      'Aún no se confirmó. Tu cuenta no se eliminó.',
  'That Google account does not match this account. Please choose again.':
      'Esa cuenta de Google no coincide con esta cuenta. Elige de nuevo.',
  'Wrong password. Please try again.':
      'Contraseña incorrecta. Intenta de nuevo.',
  'Could not confirm your identity. Your account has not been deleted. Please try again.':
      'No se pudo confirmar tu identidad. Tu cuenta no se eliminó. Intenta de nuevo.',
  'Enter your password first.': 'Primero escribe tu contraseña.',
  'Confirm your identity': 'Confirma tu identidad',
  'For your safety, choose the Google account you sign in with again. Your account is deleted right after.':
      'Por tu seguridad, vuelve a elegir la cuenta de Google con la que inicias sesión. Tu cuenta se eliminará justo después.',
  'For your safety, enter the password for this account again. Your account is deleted right after.':
      'Por tu seguridad, vuelve a escribir la contraseña de esta cuenta. Tu cuenta se eliminará justo después.',
  'Confirm with Google': 'Confirmar con Google',
  'Confirm and delete': 'Confirmar y eliminar',
  'Account deletion is not finished': 'La eliminación de la cuenta no terminó',
  'For your safety, confirm your identity again. Tap Delete account again and follow the steps.':
      'Por tu seguridad, confirma tu identidad de nuevo. Toca Eliminar cuenta otra vez y sigue los pasos.',
};

/// Brazilian Portuguese for the keys of [catalogGapUiTranslations].
const catalogGapPortugueseTranslations = <String, String>{
  'Not enough AI credits. {count} credits required. Use Standard mode or upgrade your plan.':
      'Créditos de IA insuficientes. São necessários {count} créditos. Use o modo Standard ou faça upgrade do plano.',
  '{count} credit was used to generate these results. Viewing or applying them costs no more.':
      'Foi usado {count} crédito para gerar estes resultados. Ver ou aplicar os resultados não custa mais.',
  '{count} credits were used to generate these results. Viewing or applying them costs no more.':
      'Foram usados {count} créditos para gerar estes resultados. Ver ou aplicar os resultados não custa mais.',
  'No credits were used for these results. Viewing or applying them costs no more.':
      'Nenhum crédito foi usado nestes resultados. Ver ou aplicar os resultados não custa mais.',
  'Wait for the clip to finish preparing, then ask AI for a caption.':
      'Aguarde o clipe terminar de ser preparado e peça uma legenda à IA.',
  'Use the shared caption?': 'Voltar para a legenda compartilhada?',
  'Choose a date and time for every clip.':
      'Escolha uma data e um horário para cada clipe.',
  'Review each clip': 'Revise cada clipe',
  'Uses the shared caption': 'Usa a legenda compartilhada',
  'Custom caption': 'Legenda personalizada',
  'Write a caption': 'Escreva uma legenda',
  'Next: Choose posting times': 'Próximo: escolha os horários dos posts',
  'Next: Review and confirm': 'Próximo: revise e confirme',
  'This send uses {count} post credit': 'Este envio usa {count} crédito de post',
  'Preparing clip...': 'Preparando o clipe...',
  'Preparing clip': 'Preparando o clipe',
  'Preparing clip {percent}%': 'Preparando o clipe {percent}%',
  'Wait for the clip to finish preparing, then tap Next again.':
      'Aguarde o clipe terminar de ser preparado e toque em Avançar de novo.',
  'Wait for the clip to finish preparing, then save the draft.':
      'Aguarde o clipe terminar de ser preparado e salve o rascunho.',
  'Stop preparation': 'Parar preparação',
  'Stopping...': 'Parando...',
  'Only you and people you explicitly share with can watch this video.':
      'Só você e as pessoas com quem você compartilhar podem assistir a este vídeo.',
  'Anyone with the link can watch and share the link.':
      'Qualquer pessoa com o link pode assistir e compartilhar o link.',
  'Anyone can watch. This video may appear in search or recommendations.':
      'Qualquer pessoa pode assistir. Este vídeo pode aparecer em buscas ou recomendações.',
  '{seconds} second too long': '{seconds} segundo a mais',
  'Check the channel first': 'Confira o canal primeiro',
  'The earlier result could not be confirmed. If the video is already posted, sending again creates a duplicate.':
      'Não foi possível confirmar o resultado anterior. Se o vídeo já foi postado, enviar de novo vai criar um post duplicado.',
  'Post again': 'Enviar de novo',
  '1 link': '1 link',
  '{count} links': '{count} links',
  'Anuphan • Sample text': 'Anuphan • Texto de exemplo',
  'Prompt • Sample text': 'Prompt • Texto de exemplo',
  'System • Sample text': 'Sistema • Texto de exemplo',
  'Add cover image': 'Adicionar imagem da capa',
  'Change cover image': 'Trocar imagem da capa',
  'Remove cover image': 'Remover imagem da capa',
  'Add background image': 'Adicionar imagem de fundo',
  'Change background image': 'Trocar imagem de fundo',
  'Remove background image': 'Remover imagem de fundo',
  'Your account was not deleted': 'Sua conta não foi excluída',
  'Not confirmed yet. Your account has not been deleted.':
      'Ainda não confirmado. Sua conta não foi excluída.',
  'That Google account does not match this account. Please choose again.':
      'Essa conta do Google não corresponde a esta conta. Escolha de novo.',
  'Wrong password. Please try again.': 'Senha incorreta. Tente de novo.',
  'Could not confirm your identity. Your account has not been deleted. Please try again.':
      'Não foi possível confirmar sua identidade. Sua conta não foi excluída. Tente de novo.',
  'Enter your password first.': 'Primeiro digite sua senha.',
  'Confirm your identity': 'Confirme sua identidade',
  'For your safety, choose the Google account you sign in with again. Your account is deleted right after.':
      'Para sua segurança, escolha de novo a conta do Google que você usa para entrar. Sua conta será excluída logo em seguida.',
  'For your safety, enter the password for this account again. Your account is deleted right after.':
      'Para sua segurança, digite de novo a senha desta conta. Sua conta será excluída logo em seguida.',
  'Confirm with Google': 'Confirmar com o Google',
  'Confirm and delete': 'Confirmar e excluir',
  'Account deletion is not finished': 'A exclusão da conta não terminou',
  'For your safety, confirm your identity again. Tap Delete account again and follow the steps.':
      'Para sua segurança, confirme sua identidade de novo. Toque em Excluir conta outra vez e siga as etapas.',
};
