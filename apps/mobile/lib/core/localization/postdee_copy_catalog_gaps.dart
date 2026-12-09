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
  // Launch polish, group C (2026-12-08).
  'Store link: up to {count} links':
      (
    'Link cửa hàng: tối đa {count} liên kết',
    'Store link: hanggang {count} link'
  ),
  'A lower plan starts when your paid period ends. Upgrades apply at once.':
      (
    'Chuyển xuống gói thấp hơn sẽ bắt đầu khi kỳ đã thanh toán kết thúc. Nâng cấp có hiệu lực ngay.',
    'Ang paglipat sa mas mababang plan ay magsisimula kapag natapos ang nabayaran mong billing period. Agad na epektibo ang pag-upgrade.'
  ),
  'Each account holds one TikTok, one YouTube, one Instagram, one Facebook and one Threads channel.':
      (
    'Mỗi tài khoản gồm một kênh TikTok, một YouTube, một Instagram, một Facebook và một Threads.',
    'Bawat account ay may tig-isang TikTok, YouTube, Instagram, Facebook at Threads na channel.'
  ),
  'Buy another account to connect another TikTok, YouTube, Instagram, Facebook and Threads.':
      (
    'Mua thêm tài khoản để kết nối thêm TikTok, YouTube, Instagram, Facebook và Threads.',
    'Bumili ng isa pang account para makapagkonekta ng isa pang TikTok, YouTube, Instagram, Facebook at Threads.'
  ),
  'More accounts can be bought on Pro or higher. Each account connects TikTok, YouTube, Instagram, Facebook and Threads.':
      (
    'Có thể mua thêm tài khoản khi dùng gói Pro trở lên. Mỗi tài khoản kết nối TikTok, YouTube, Instagram, Facebook và Threads.',
    'Puwedeng bumili ng dagdag na account sa Pro pataas. Bawat account ay nakakapagkonekta ng TikTok, YouTube, Instagram, Facebook at Threads.'
  ),
  'Copy post ID':
      (
    'Sao chép mã bài đăng',
    'Kopyahin ang post ID'
  ),
  'Could not copy the post ID. Please try again.':
      (
    'Không sao chép được mã bài đăng. Vui lòng thử lại.',
    'Hindi makopya ang post ID. Subukan muli.'
  ),
  'Create your Store link with PostDee':
      (
    'Tạo Link cửa hàng với PostDee',
    'Gumawa ng Store link gamit ang PostDee'
  ),
  // Launch polish, group C: create post and publishing (2026-12-08).
  ' No AI credits used.':
      (
    ' Không bị trừ lượt AI.',
    ' Walang nagamit na AI credit.'
  ),
  'No cover selected. This channel will pick a picture from the video.':
      (
    'Chưa chọn ảnh bìa. Kênh này sẽ tự chọn một hình trong video.',
    'Walang napiling cover. Ang channel na ito ang pipili ng larawan mula sa video.'
  ),
  'Connected, but can\'t confirm posting yet':
      (
    'Đã kết nối nhưng chưa kiểm tra được việc đăng',
    'Nakakonekta pero hindi pa matiyak kung makakapag-post'
  ),
  'The entire set is saved as a draft. No post credits used.':
      (
    'Đã lưu cả bộ thành bản nháp. Chưa dùng lượt đăng.',
    'Na-save bilang draft ang buong set. Walang post credit na nagamit.'
  ),
  'Sending started before. We check first so it is not sent twice.':
      (
    'Đã bắt đầu gửi trước đó. Sẽ kiểm tra trước để không gửi trùng.',
    'Nasimulan nang ipadala. Titingnan muna para hindi madoble.'
  ),
  'Received by PostDee. No need to send again.':
      (
    'PostDee đã nhận. Không cần gửi lại.',
    'Natanggap ng PostDee. Hindi na kailangang ipadala ulit.'
  ),
  'Not received by PostDee yet. Check your post list before trying again.':
      (
    'PostDee chưa nhận. Xem danh sách bài đăng trước khi thử lại.',
    'Hindi pa natatanggap ng PostDee. Tingnan muna ang mga post bago ulitin.'
  ),
  'Preview before sending. Appearance may vary by platform.':
      (
    'Xem trước khi gửi. Giao diện có thể khác theo nền tảng.',
    'Preview bago ipadala. Maaaring mag-iba ang hitsura sa bawat platform.'
  ),
  'Received by PostDee: {done} of {total} channels. Trying again sends only the remaining channels.':
      (
    'PostDee đã nhận {done}/{total} kênh. Thử lại sẽ chỉ gửi các kênh còn lại.',
    'Natanggap ng PostDee ang {done} sa {total} channel. Sa muling pagsubok, ang natitirang mga channel lang ang ipapadala.'
  ),
  'Received by PostDee: {done} of {total} channels. The other channels were not sent.':
      (
    'PostDee đã nhận {done}/{total} kênh. Các kênh còn lại chưa được gửi.',
    'Natanggap ng PostDee ang {done} sa {total} channel. Hindi pa naipapadala ang iba.'
  ),
  'Already sent earlier for {found} of {total} channels, so it was not sent again. The draft is still on this device.':
      (
    'Đã gửi trước đó cho {found}/{total} kênh nên không gửi lại. Bản nháp vẫn trên thiết bị này.',
    'Naipadala na dati sa {found} sa {total} channel kaya hindi na ipinadala ulit. Nasa device pa ang draft.'
  ),
  'This post was already sent earlier. ':
      (
    'Bài này đã được gửi trước đó. ',
    'Naipadala na dati ang post na ito. '
  ),
  'This post was already sent earlier. {result}':
      (
    'Bài này đã được gửi trước đó. {result}',
    'Naipadala na dati ang post na ito. {result}'
  ),
  'This post was already sent earlier, so it was not sent again. The draft is still on this device.':
      (
    'Bài này đã được gửi trước đó nên không gửi lại. Bản nháp vẫn trên thiết bị này.',
    'Naipadala na dati ang post na ito kaya hindi na ipinadala ulit. Nasa device pa ang draft.'
  ),
  'Draft deleted, but the draft list could not be refreshed.':
      (
    'Đã xóa bản nháp nhưng chưa làm mới được danh sách.',
    'Nabura ang draft pero hindi ma-refresh ang listahan.'
  ),
  'The post was queued, but the draft on this device could not be deleted.':
      (
    'Bài đăng đã được đưa vào hàng đợi nhưng không xóa được bản nháp trên thiết bị.',
    'Naisama sa pila ang post pero hindi mabura ang draft sa device.'
  ),
  'Optional. One topic, without # and without . or &\nIt cannot be changed after posting.':
      (
    'Không bắt buộc. Một chủ đề, không có # và không có . hoặc &\nKhông thể đổi sau khi đăng.',
    'Opsyonal. Isang paksa, walang # at walang . o &\nHindi na ito mababago pagkatapos mag-post.'
  ),
  'Videos up to 5 minutes. Captions up to 500 characters.':
      (
    'Video tối đa 5 phút. Chú thích tối đa 500 ký tự.',
    'Video hanggang 5 minuto. Caption hanggang 500 character.'
  ),
  'Draft saved on this phone. Not posted, and no post credits used.':
      (
    'Đã lưu bản nháp trên điện thoại. Chưa đăng và chưa dùng lượt đăng.',
    'Na-save ang draft sa phone. Hindi pa na-post at walang nagamit na post credit.'
  ),
  'Saving the original as a draft. Nothing is uploaded or posted, and no post credits are used.':
      (
    'Đang lưu bản gốc thành bản nháp. Chưa tải lên, chưa đăng và chưa dùng lượt đăng.',
    'Sine-save ang orihinal bilang draft. Walang na-upload o na-post, at walang nagamit na post credit.'
  ),
  'Original saved as a draft. Nothing is uploaded or posted, and no post credits are used.':
      (
    'Đã lưu bản gốc thành bản nháp. Chưa tải lên, chưa đăng và chưa dùng lượt đăng.',
    'Na-save ang orihinal bilang draft. Walang na-upload o na-post, at walang nagamit na post credit.'
  ),
  'Will post on {when}':
      (
    'Sẽ đăng lúc {when}',
    'Ipo-post sa {when}'
  ),
  'This clip: 1 second':
      (
    'Clip này: 1 giây',
    'Clip na ito: 1 segundo'
  ),
  // Launch audit group B, items B6-B24 (2026-12-08).
  'View post details':
      (
    'Xem chi tiết bài đăng',
    'Tingnan ang detalye ng post'
  ),
  'You\'re out of post credits':
      (
    'Bạn đã hết lượt đăng',
    'Ubos na ang post credits mo'
  ),
  'Not enough post credits':
      (
    'Không đủ lượt đăng',
    'Kulang ang post credits'
  ),
  'Upgrade your plan to keep posting, or wait for next month\'s credits.':
      (
    'Hãy nâng cấp gói để tiếp tục đăng, hoặc chờ lượt đăng của tháng sau.',
    'Mag-upgrade ng plan para makapag-post pa, o hintayin ang credits sa susunod na buwan.'
  ),
  'You can\'t schedule posts yet':
      (
    'Bạn chưa thể lên lịch bài đăng',
    'Hindi ka pa makakapag-iskedyul ng post'
  ),
  'Your phone is out of space. Delete files you don\'t need, then try again.':
      (
    'Điện thoại đã hết dung lượng. Hãy xóa các tệp không cần rồi thử lại.',
    'Puno na ang storage ng phone mo. Burahin ang mga file na hindi mo kailangan, saka subukang muli.'
  ),
  'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or upgrade your plan.':
      (
    'Không đủ lượt đăng cho các kênh đã chọn. Mỗi kênh dùng 1 lượt. Hãy giảm số kênh hoặc nâng cấp gói.',
    'Kulang ang post credits para sa mga napiling channel. Bawat channel ay gumagamit ng 1 credit. Bawasan ang mga channel o mag-upgrade ng plan.'
  ),
  'Didn\'t get the SMS?':
      (
    'Không nhận được SMS?',
    'Hindi natanggap ang SMS?'
  ),
  'Check the phone number and the country code':
      (
    'Kiểm tra lại số điện thoại và mã quốc gia',
    'Suriin ang numero ng telepono at ang country code'
  ),
  'Wait 1–2 minutes. An SMS can be late':
      (
    'Chờ 1–2 phút. SMS có thể đến chậm',
    'Maghintay ng 1–2 minuto. Minsan nahuhuli ang SMS'
  ),
  'Make sure your phone does not block the SMS or filter it as spam':
      (
    'Kiểm tra điện thoại không chặn SMS hoặc lọc vào thư rác',
    'Tiyaking hindi bina-block ng telepono mo ang SMS o hindi ito napupunta sa spam'
  ),
  'If it still does not come, try again later':
      (
    'Nếu vẫn chưa nhận được, hãy thử lại sau',
    'Kung wala pa rin, subukan ulit mamaya'
  ),
  'Contact us at postdee.support@gmail.com':
      (
    'Liên hệ với chúng tôi qua postdee.support@gmail.com',
    'Makipag-ugnayan sa amin sa postdee.support@gmail.com'
  ),
  'Waiting for the app store to confirm your payment. Your plan starts once it is paid. No need to buy again.':
      (
    'Đang chờ cửa hàng ứng dụng xác nhận thanh toán. Gói sẽ bắt đầu khi bạn thanh toán xong. Không cần mua lại.',
    'Hinihintay ang kumpirmasyon ng app store sa bayad mo. Magsisimula ang plan kapag nabayaran na. Hindi na kailangang bumili ulit.'
  ),
  'The app store has not received your payment yet. Your plan starts once it is paid.':
      (
    'Cửa hàng ứng dụng chưa nhận được thanh toán của bạn. Gói sẽ bắt đầu khi bạn thanh toán xong.',
    'Hindi pa natatanggap ng app store ang bayad mo. Magsisimula ang plan kapag nabayaran na.'
  ),
  'PostDee notifications are off':
      (
    'Thông báo của PostDee đang tắt',
    'Naka-off ang mga notification ng PostDee'
  ),
  'Post results will not reach this phone until you turn them on.':
      (
    'Kết quả đăng bài sẽ không gửi đến điện thoại này cho đến khi bạn bật thông báo.',
    'Hindi darating sa teleponong ito ang resulta ng mga post hangga\'t hindi mo ito ino-on.'
  ),
  'Turn on in Settings':
      (
    'Bật trong Cài đặt',
    'I-on sa Settings'
  ),
  'Could not open Settings. Turn on PostDee notifications in your phone\'s settings.':
      (
    'Không mở được Cài đặt. Hãy bật thông báo của PostDee trong phần cài đặt của điện thoại.',
    'Hindi mabuksan ang Settings. I-on ang mga notification ng PostDee sa settings ng telepono mo.'
  ),
  'TikTok\'s permission page may show the name of a partner company that connects PostDee. This is expected.':
      (
    'Trang cấp quyền của TikTok có thể hiển thị tên công ty đối tác kết nối PostDee. Điều này là bình thường.',
    'Maaaring ipakita ng permission page ng TikTok ang pangalan ng partner company na nagkokonekta sa PostDee. Normal ito.'
  ),
  'Renews on {date}':
      (
    'Tự động gia hạn vào {date}',
    'Magre-renew sa {date}'
  ),
  'Renewal is off. Your plan ends on {date}':
      (
    'Đã tắt gia hạn. Gói kết thúc vào {date}',
    'Naka-off ang renewal. Matatapos ang plan mo sa {date}'
  ),
  'Trial ends on {date}':
      (
    'Dùng thử kết thúc vào {date}',
    'Matatapos ang trial sa {date}'
  ),
  'Payment failed. Your plan stays until {date}':
      (
    'Thanh toán không thành công. Gói vẫn dùng được đến {date}',
    'Hindi natuloy ang bayad. Magagamit pa ang plan mo hanggang {date}'
  ),
  'Update your payment in {store}':
      (
    'Cập nhật thanh toán trong {store}',
    'I-update ang bayad mo sa {store}'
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
  'Store link: up to {count} links':
      'ストアリンク：最大{count}件のリンク',
  'A lower plan starts when your paid period ends. Upgrades apply at once.':
      '下位プランへの変更は、支払い済み期間の終了時に適用されます。アップグレードはすぐに適用されます。',
  'Each account holds one TikTok, one YouTube, one Instagram, one Facebook and one Threads channel.':
      '各アカウントにTikTok、YouTube、Instagram、Facebook、Threadsのチャンネルを1つずつ連携できます。',
  'Buy another account to connect another TikTok, YouTube, Instagram, Facebook and Threads.':
      'アカウントを追加購入すると、別のTikTok、YouTube、Instagram、Facebook、Threadsを連携できます。',
  'More accounts can be bought on Pro or higher. Each account connects TikTok, YouTube, Instagram, Facebook and Threads.':
      'Pro以上のプランではアカウントを追加購入できます。各アカウントでTikTok、YouTube、Instagram、Facebook、Threadsを連携できます。',
  'Copy post ID':
      '投稿IDをコピー',
  'Could not copy the post ID. Please try again.':
      '投稿IDをコピーできませんでした。もう一度お試しください。',
  'Create your Store link with PostDee':
      'PostDeeでストアリンクを作成',
  ' No AI credits used.':
      ' AIクレジットは使用されていません。',
  'No cover selected. This channel will pick a picture from the video.':
      'カバー未選択です。このチャンネルが動画から画像を選びます。',
  'Connected, but can\'t confirm posting yet':
      '連携済みですが、投稿できるかまだ確認できません',
  'The entire set is saved as a draft. No post credits used.':
      'セット全体を下書きとして保存しました。投稿クレジットは使用されていません。',
  'Sending started before. We check first so it is not sent twice.':
      '以前に送信を開始済みです。二重送信を防ぐため先に確認します。',
  'Received by PostDee. No need to send again.':
      'PostDee受付済みです。再送信は不要です。',
  'Not received by PostDee yet. Check your post list before trying again.':
      'PostDeeはまだ受け付けていません。もう一度試す前に投稿一覧を確認してください。',
  'Preview before sending. Appearance may vary by platform.':
      '送信前のプレビューです。表示はプラットフォームによって異なる場合があります。',
  'Received by PostDee: {done} of {total} channels. Trying again sends only the remaining channels.':
      'PostDee受付済み：{done} / {total}チャンネル。もう一度試すと、残りのチャンネルにのみ送信されます。',
  'Received by PostDee: {done} of {total} channels. The other channels were not sent.':
      'PostDee受付済み：{done} / {total}チャンネル。残りのチャンネルは送信されていません。',
  'Already sent earlier for {found} of {total} channels, so it was not sent again. The draft is still on this device.':
      '{found} / {total}チャンネルは以前に送信済みのため、再送信していません。下書きはこの端末に残っています。',
  'This post was already sent earlier. ':
      'この投稿は以前に送信済みです。',
  'This post was already sent earlier. {result}':
      'この投稿は以前に送信済みです。{result}',
  'This post was already sent earlier, so it was not sent again. The draft is still on this device.':
      'この投稿は以前に送信済みのため、再送信していません。下書きはこの端末に残っています。',
  'Draft deleted, but the draft list could not be refreshed.':
      '下書きは削除しましたが、下書き一覧を更新できませんでした。',
  'The post was queued, but the draft on this device could not be deleted.':
      '投稿は送信待ちに追加されましたが、この端末の下書きを削除できませんでした。',
  'Optional. One topic, without # and without . or &\nIt cannot be changed after posting.':
      '任意です。トピックは1つ、#は不要で、.や&は使えません\n投稿後は変更できません。',
  'Videos up to 5 minutes. Captions up to 500 characters.':
      '動画は最長5分、キャプションは500文字までです。',
  'Draft saved on this phone. Not posted, and no post credits used.':
      '下書きをこの端末に保存しました。未投稿で、投稿クレジットは使っていません。',
  'Saving the original as a draft. Nothing is uploaded or posted, and no post credits are used.':
      '元の動画を下書きとして保存中です。アップロードや投稿はされず、投稿クレジットも使用されません。',
  'Original saved as a draft. Nothing is uploaded or posted, and no post credits are used.':
      '元の動画を下書きとして保存しました。アップロードや投稿はされず、投稿クレジットも使用されません。',
  'Will post on {when}':
      '{when}に投稿されます',
  'This clip: 1 second':
      'このクリップ：1秒',
  'View post details':
      '投稿の詳細を見る',
  'You\'re out of post credits':
      '投稿クレジットがなくなりました',
  'Not enough post credits':
      '投稿クレジットが足りません',
  'Upgrade your plan to keep posting, or wait for next month\'s credits.':
      '投稿を続けるにはプランをアップグレードするか、来月のクレジットをお待ちください。',
  'You can\'t schedule posts yet':
      'まだ予約投稿はできません',
  'Your phone is out of space. Delete files you don\'t need, then try again.':
      'スマートフォンの空き容量が足りません。不要なファイルを削除してから、もう一度お試しください。',
  'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or upgrade your plan.':
      '選択したチャンネルに対して投稿クレジットが足りません。1チャンネルにつき1クレジットを使います。チャンネルを減らすか、プランをアップグレードしてください。',
  'Didn\'t get the SMS?':
      'SMSが届きませんか？',
  'Check the phone number and the country code':
      '電話番号と国番号を確認してください',
  'Wait 1–2 minutes. An SMS can be late':
      '1–2分お待ちください。SMSが遅れて届くことがあります',
  'Make sure your phone does not block the SMS or filter it as spam':
      'スマートフォンがSMSをブロックしたり、迷惑メッセージに振り分けたりしていないか確認してください',
  'If it still does not come, try again later':
      'それでも届かない場合は、しばらくしてからもう一度お試しください',
  'Contact us at postdee.support@gmail.com':
      'postdee.support@gmail.com までお問い合わせください',
  'Waiting for the app store to confirm your payment. Your plan starts once it is paid. No need to buy again.':
      'アプリストアでの支払い確認を待っています。支払いが完了するとプランが始まります。もう一度購入する必要はありません。',
  'The app store has not received your payment yet. Your plan starts once it is paid.':
      'アプリストアはまだ支払いを受け取っていません。支払いが完了するとプランが始まります。',
  'PostDee notifications are off':
      'PostDeeの通知がオフになっています',
  'Post results will not reach this phone until you turn them on.':
      '通知をオンにするまで、投稿の結果はこのスマートフォンに届きません。',
  'Turn on in Settings':
      '設定でオンにする',
  'Could not open Settings. Turn on PostDee notifications in your phone\'s settings.':
      '設定を開けませんでした。スマートフォンの設定でPostDeeの通知をオンにしてください。',
  'TikTok\'s permission page may show the name of a partner company that connects PostDee. This is expected.':
      'TikTokの許可画面に、PostDeeと連携するパートナー企業の名前が表示されることがあります。これは正常です。',
  'Renews on {date}':
      '{date}に自動更新',
  'Renewal is off. Your plan ends on {date}':
      '自動更新はオフです。プランは{date}に終了します',
  'Trial ends on {date}':
      '無料体験は{date}に終了します',
  'Payment failed. Your plan stays until {date}':
      '支払いに失敗しました。プランは{date}まで使えます',
  'Update your payment in {store}':
      '{store}で支払い方法を更新',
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
  'Store link: up to {count} links':
      'Store link: hasta {count} enlaces',
  'A lower plan starts when your paid period ends. Upgrades apply at once.':
      'El cambio a un plan inferior empieza cuando termina tu periodo pagado. Las mejoras se aplican de inmediato.',
  'Each account holds one TikTok, one YouTube, one Instagram, one Facebook and one Threads channel.':
      'Cada cuenta incluye un canal de TikTok, uno de YouTube, uno de Instagram, uno de Facebook y uno de Threads.',
  'Buy another account to connect another TikTok, YouTube, Instagram, Facebook and Threads.':
      'Compra otra cuenta para conectar otro TikTok, YouTube, Instagram, Facebook y Threads.',
  'More accounts can be bought on Pro or higher. Each account connects TikTok, YouTube, Instagram, Facebook and Threads.':
      'Puedes comprar más cuentas con Pro o superior. Cada cuenta conecta TikTok, YouTube, Instagram, Facebook y Threads.',
  'Copy post ID':
      'Copiar ID de la publicación',
  'Could not copy the post ID. Please try again.':
      'No se pudo copiar el ID de la publicación. Intenta de nuevo.',
  'Create your Store link with PostDee':
      'Crea tu Store link con PostDee',
  ' No AI credits used.':
      ' No se usaron créditos de IA.',
  'No cover selected. This channel will pick a picture from the video.':
      'No hay portada seleccionada. Este canal elegirá una imagen del video.',
  'Connected, but can\'t confirm posting yet':
      'Conectado, pero aún no se pudo confirmar el permiso para publicar',
  'The entire set is saved as a draft. No post credits used.':
      'Todo el conjunto se guardó como borrador. No se usaron créditos de publicación.',
  'Sending started before. We check first so it is not sent twice.':
      'El envío ya había empezado. Revisamos primero para que no se envíe dos veces.',
  'Received by PostDee. No need to send again.':
      'Recibido por PostDee. No hace falta enviarlo de nuevo.',
  'Not received by PostDee yet. Check your post list before trying again.':
      'Aún no recibido por PostDee. Revisa tu lista de publicaciones antes de volver a intentarlo.',
  'Preview before sending. Appearance may vary by platform.':
      'Vista previa antes de enviar. El aspecto puede variar según la plataforma.',
  'Received by PostDee: {done} of {total} channels. Trying again sends only the remaining channels.':
      'Recibido por PostDee: {done} de {total} canales. Al reintentar se envían solo los canales restantes.',
  'Received by PostDee: {done} of {total} channels. The other channels were not sent.':
      'Recibido por PostDee: {done} de {total} canales. Los demás canales no se enviaron.',
  'Already sent earlier for {found} of {total} channels, so it was not sent again. The draft is still on this device.':
      'Ya se envió antes a {found} de {total} canales, así que no se envió de nuevo. El borrador sigue en este dispositivo.',
  'This post was already sent earlier. ':
      'Esta publicación ya se envió antes. ',
  'This post was already sent earlier. {result}':
      'Esta publicación ya se envió antes. {result}',
  'This post was already sent earlier, so it was not sent again. The draft is still on this device.':
      'Esta publicación ya se envió antes, así que no se envió de nuevo. El borrador sigue en este dispositivo.',
  'Draft deleted, but the draft list could not be refreshed.':
      'Borrador eliminado, pero no se pudo actualizar la lista de borradores.',
  'The post was queued, but the draft on this device could not be deleted.':
      'La publicación quedó en cola, pero no se pudo eliminar el borrador de este dispositivo.',
  'Optional. One topic, without # and without . or &\nIt cannot be changed after posting.':
      'Opcional. Un tema, sin # y sin . ni &\nNo se puede cambiar después de publicar.',
  'Videos up to 5 minutes. Captions up to 500 characters.':
      'Videos de hasta 5 minutos. Descripciones de hasta 500 caracteres.',
  'Draft saved on this phone. Not posted, and no post credits used.':
      'Borrador guardado en este celular. No se publicó ni se usaron créditos de publicación.',
  'Saving the original as a draft. Nothing is uploaded or posted, and no post credits are used.':
      'Guardando el original como borrador. No se sube ni se publica nada, y no se usan créditos de publicación.',
  'Original saved as a draft. Nothing is uploaded or posted, and no post credits are used.':
      'Original guardado como borrador. No se sube ni se publica nada, y no se usan créditos de publicación.',
  'Will post on {when}':
      'Se publicará el {when}',
  'This clip: 1 second':
      'Este clip: 1 segundo',
  'View post details':
      'Ver detalles de la publicación',
  'You\'re out of post credits':
      'Te quedaste sin créditos de publicación',
  'Not enough post credits':
      'No tienes suficientes créditos de publicación',
  'Upgrade your plan to keep posting, or wait for next month\'s credits.':
      'Mejora tu plan para seguir publicando o espera los créditos del próximo mes.',
  'You can\'t schedule posts yet':
      'Aún no puedes programar publicaciones',
  'Your phone is out of space. Delete files you don\'t need, then try again.':
      'Tu teléfono no tiene espacio. Borra los archivos que no necesites e intenta de nuevo.',
  'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or upgrade your plan.':
      'No tienes suficientes créditos de publicación para los canales elegidos. Cada canal usa 1 crédito. Elige menos canales o mejora tu plan.',
  'Didn\'t get the SMS?':
      '¿No recibiste el SMS?',
  'Check the phone number and the country code':
      'Revisa el número de teléfono y el código de país',
  'Wait 1–2 minutes. An SMS can be late':
      'Espera 1–2 minutos. El SMS puede tardar',
  'Make sure your phone does not block the SMS or filter it as spam':
      'Asegúrate de que tu teléfono no bloquee el SMS ni lo mande a spam',
  'If it still does not come, try again later':
      'Si aún no llega, inténtalo más tarde',
  'Contact us at postdee.support@gmail.com':
      'Escríbenos a postdee.support@gmail.com',
  'Waiting for the app store to confirm your payment. Your plan starts once it is paid. No need to buy again.':
      'Esperando que la tienda de apps confirme tu pago. Tu plan empieza cuando se complete el pago. No hace falta comprar de nuevo.',
  'The app store has not received your payment yet. Your plan starts once it is paid.':
      'La tienda de apps aún no recibió tu pago. Tu plan empieza cuando se complete el pago.',
  'PostDee notifications are off':
      'Las notificaciones de PostDee están desactivadas',
  'Post results will not reach this phone until you turn them on.':
      'Los resultados de tus publicaciones no llegarán a este teléfono hasta que las actives.',
  'Turn on in Settings':
      'Activar en Ajustes',
  'Could not open Settings. Turn on PostDee notifications in your phone\'s settings.':
      'No se pudo abrir Ajustes. Activa las notificaciones de PostDee en los ajustes de tu teléfono.',
  'TikTok\'s permission page may show the name of a partner company that connects PostDee. This is expected.':
      'La página de permisos de TikTok puede mostrar el nombre de una empresa asociada que conecta PostDee. Es normal.',
  'Renews on {date}':
      'Se renueva el {date}',
  'Renewal is off. Your plan ends on {date}':
      'La renovación está desactivada. Tu plan termina el {date}',
  'Trial ends on {date}':
      'La prueba termina el {date}',
  'Payment failed. Your plan stays until {date}':
      'El pago no se completó. Tu plan sigue activo hasta el {date}',
  'Update your payment in {store}':
      'Actualiza tu pago en {store}',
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
  'Store link: up to {count} links':
      'Store link: até {count} links',
  'A lower plan starts when your paid period ends. Upgrades apply at once.':
      'A troca para um plano inferior começa quando o período pago termina. Os upgrades valem na hora.',
  'Each account holds one TikTok, one YouTube, one Instagram, one Facebook and one Threads channel.':
      'Cada conta tem um canal do TikTok, um do YouTube, um do Instagram, um do Facebook e um do Threads.',
  'Buy another account to connect another TikTok, YouTube, Instagram, Facebook and Threads.':
      'Compre outra conta para conectar outro TikTok, YouTube, Instagram, Facebook e Threads.',
  'More accounts can be bought on Pro or higher. Each account connects TikTok, YouTube, Instagram, Facebook and Threads.':
      'É possível comprar mais contas no Pro ou superior. Cada conta conecta TikTok, YouTube, Instagram, Facebook e Threads.',
  'Copy post ID':
      'Copiar ID do post',
  'Could not copy the post ID. Please try again.':
      'Não foi possível copiar o ID do post. Tente de novo.',
  'Create your Store link with PostDee':
      'Crie seu Store link com a PostDee',
  ' No AI credits used.':
      ' Nenhum crédito de IA usado.',
  'No cover selected. This channel will pick a picture from the video.':
      'Nenhuma capa selecionada. Este canal vai escolher uma imagem do vídeo.',
  'Connected, but can\'t confirm posting yet':
      'Conectado, mas a permissão para postar ainda não foi confirmada',
  'The entire set is saved as a draft. No post credits used.':
      'O conjunto inteiro foi salvo como rascunho. Nenhum crédito de post usado.',
  'Sending started before. We check first so it is not sent twice.':
      'O envio já tinha começado. Conferimos primeiro para não enviar duas vezes.',
  'Received by PostDee. No need to send again.':
      'Recebido pela PostDee. Não precisa enviar de novo.',
  'Not received by PostDee yet. Check your post list before trying again.':
      'Ainda não recebido pela PostDee. Confira sua lista de posts antes de tentar de novo.',
  'Preview before sending. Appearance may vary by platform.':
      'Prévia antes de enviar. A aparência pode variar conforme a plataforma.',
  'Received by PostDee: {done} of {total} channels. Trying again sends only the remaining channels.':
      'Recebido pela PostDee: {done} de {total} canais. Ao tentar de novo, só os canais restantes são enviados.',
  'Received by PostDee: {done} of {total} channels. The other channels were not sent.':
      'Recebido pela PostDee: {done} de {total} canais. Os outros canais não foram enviados.',
  'Already sent earlier for {found} of {total} channels, so it was not sent again. The draft is still on this device.':
      'Já enviado antes para {found} de {total} canais, por isso não foi enviado de novo. O rascunho continua neste dispositivo.',
  'This post was already sent earlier. ':
      'Este post já foi enviado antes. ',
  'This post was already sent earlier. {result}':
      'Este post já foi enviado antes. {result}',
  'This post was already sent earlier, so it was not sent again. The draft is still on this device.':
      'Este post já foi enviado antes, por isso não foi enviado de novo. O rascunho continua neste dispositivo.',
  'Draft deleted, but the draft list could not be refreshed.':
      'Rascunho excluído, mas não foi possível atualizar a lista de rascunhos.',
  'The post was queued, but the draft on this device could not be deleted.':
      'O post entrou na fila, mas não foi possível excluir o rascunho deste dispositivo.',
  'Optional. One topic, without # and without . or &\nIt cannot be changed after posting.':
      'Opcional. Um tópico, sem # e sem . ou &\nNão pode ser alterado depois de postar.',
  'Videos up to 5 minutes. Captions up to 500 characters.':
      'Vídeos de até 5 minutos. Legendas de até 500 caracteres.',
  'Draft saved on this phone. Not posted, and no post credits used.':
      'Rascunho salvo neste celular. Não foi postado e nenhum crédito de post foi usado.',
  'Saving the original as a draft. Nothing is uploaded or posted, and no post credits are used.':
      'Salvando o original como rascunho. Nada é enviado nem postado, e nenhum crédito de post é usado.',
  'Original saved as a draft. Nothing is uploaded or posted, and no post credits are used.':
      'Original salvo como rascunho. Nada é enviado nem postado, e nenhum crédito de post é usado.',
  'Will post on {when}':
      'Será postado em {when}',
  'This clip: 1 second':
      'Este clipe: 1 segundo',
  'View post details':
      'Ver detalhes do post',
  'You\'re out of post credits':
      'Seus créditos de post acabaram',
  'Not enough post credits':
      'Créditos de post insuficientes',
  'Upgrade your plan to keep posting, or wait for next month\'s credits.':
      'Faça upgrade do seu plano para continuar postando ou espere os créditos do próximo mês.',
  'You can\'t schedule posts yet':
      'Você ainda não pode agendar posts',
  'Your phone is out of space. Delete files you don\'t need, then try again.':
      'Seu celular está sem espaço. Apague os arquivos de que não precisa e tente de novo.',
  'Not enough post credits for the selected channels. Each channel uses 1 credit. Choose fewer channels or upgrade your plan.':
      'Créditos de post insuficientes para os canais selecionados. Cada canal usa 1 crédito. Escolha menos canais ou faça upgrade do seu plano.',
  'Didn\'t get the SMS?':
      'Não recebeu o SMS?',
  'Check the phone number and the country code':
      'Confira o número de telefone e o código do país',
  'Wait 1–2 minutes. An SMS can be late':
      'Aguarde 1–2 minutos. O SMS pode atrasar',
  'Make sure your phone does not block the SMS or filter it as spam':
      'Verifique se o celular não bloqueia o SMS nem o filtra como spam',
  'If it still does not come, try again later':
      'Se ainda não chegar, tente novamente mais tarde',
  'Contact us at postdee.support@gmail.com':
      'Fale com a gente em postdee.support@gmail.com',
  'Waiting for the app store to confirm your payment. Your plan starts once it is paid. No need to buy again.':
      'Aguardando a loja de apps confirmar seu pagamento. Seu plano começa quando o pagamento for concluído. Não precisa comprar de novo.',
  'The app store has not received your payment yet. Your plan starts once it is paid.':
      'A loja de apps ainda não recebeu seu pagamento. Seu plano começa quando o pagamento for concluído.',
  'PostDee notifications are off':
      'As notificações do PostDee estão desativadas',
  'Post results will not reach this phone until you turn them on.':
      'Os resultados das publicações não chegarão a este celular até você ativá-las.',
  'Turn on in Settings':
      'Ativar nos Ajustes',
  'Could not open Settings. Turn on PostDee notifications in your phone\'s settings.':
      'Não foi possível abrir os Ajustes. Ative as notificações do PostDee nas configurações do celular.',
  'TikTok\'s permission page may show the name of a partner company that connects PostDee. This is expected.':
      'A página de permissão do TikTok pode mostrar o nome de uma empresa parceira que conecta o PostDee. Isso é normal.',
  'Renews on {date}':
      'Renova em {date}',
  'Renewal is off. Your plan ends on {date}':
      'A renovação está desativada. Seu plano termina em {date}',
  'Trial ends on {date}':
      'O teste termina em {date}',
  'Payment failed. Your plan stays until {date}':
      'O pagamento falhou. Seu plano continua até {date}',
  'Update your payment in {store}':
      'Atualize seu pagamento em {store}',
};
