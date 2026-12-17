/// App-owned copy for reminder channels (2026-12-16): Instagram personal
/// accounts and Facebook profiles or groups that PostDee cannot post to, so
/// it reminds the member to post them by hand (`features/reminders/`, the
/// account type sheet, the channels page, the create-post channels step and
/// the website composer). Values are Vietnamese and Filipino (Tagalog). The
/// Japanese, Spanish and Portuguese copy are the maps below, spread into
/// their catalogs.
const remindersUiTranslations = <String, (String, String)>{
  // Server answers (api_error_message.dart).
  'Reminder channels are not available right now. Please try again later.': (
    'Hiện chưa dùng được kênh nhắc đăng. Vui lòng thử lại sau.',
    'Hindi pa magagamit ang mga reminder channel ngayon. Pakisubukang muli mamaya.'
  ),
  'Reminder channels must be posted separately from automatic channels. Choose channels of one kind only.': (
    'Kênh nhắc đăng phải đăng riêng với kênh đăng tự động. Chỉ chọn các kênh cùng một loại.',
    'Dapat i-post nang hiwalay ang mga reminder channel sa mga automatic channel. Pumili lang ng mga channel na iisang uri.'
  ),
  'Update PostDee to post to reminder channels.': (
    'Hãy cập nhật PostDee để đăng lên kênh nhắc đăng.',
    'I-update ang PostDee para makapag-post sa mga reminder channel.'
  ),
  'This account already has this kind of channel. Remove it first, or add it to another account.': (
    'Tài khoản này đã có loại kênh này. Hãy xóa kênh cũ trước, hoặc thêm vào tài khoản khác.',
    'May ganitong uri ng channel na ang account na ito. Alisin muna ito, o idagdag sa ibang account.'
  ),
  'Use a name of 1 to 60 characters.': (
    'Hãy đặt tên dài từ 1 đến 60 ký tự.',
    'Gumamit ng pangalang may 1 hanggang 60 character.'
  ),
  'This reminder channel is gone. Refresh and try again.': (
    'Kênh nhắc đăng này không còn nữa. Hãy làm mới rồi thử lại.',
    'Wala na ang reminder channel na ito. I-refresh at subukang muli.'
  ),
  'This post could not be found.': (
    'Không tìm thấy bài đăng này.',
    'Hindi makita ang post na ito.'
  ),
  "It isn't time for this post yet. Wait for the reminder.": (
    'Chưa đến giờ đăng bài này. Hãy chờ lời nhắc.',
    'Hindi pa oras para sa post na ito. Hintayin ang paalala.'
  ),
  'This post already has a result. See the latest one above.': (
    'Bài đăng này đã có kết quả. Xem kết quả mới nhất ở trên.',
    'May resulta na ang post na ito. Tingnan ang pinakabago sa itaas.'
  ),
  // Account type sheet.
  "Instagram personal accounts can't post automatically": (
    'Tài khoản Instagram cá nhân không đăng tự động được',
    'Hindi makakapag-post nang awtomatiko sa personal na Instagram account'
  ),
  "Personal profiles can't post automatically": (
    'Trang cá nhân không đăng tự động được',
    'Hindi makakapag-post nang awtomatiko sa personal na profile'
  ),
  "Facebook groups can't post automatically": (
    'Nhóm Facebook không đăng tự động được',
    'Hindi makakapag-post nang awtomatiko sa mga Facebook group'
  ),
  'PostDee can remind you when it is time to post and hand the clip and caption to the {app} app. You post it there yourself.': (
    'PostDee có thể nhắc bạn khi đến giờ đăng và chuyển clip cùng chú thích sang ứng dụng {app}. Bạn tự đăng ở đó.',
    'Kaya kang paalalahanan ng PostDee kapag oras na para mag-post at ipasa ang clip at caption sa {app} app. Ikaw mismo ang magpo-post doon.'
  ),
  'Works on every plan. When it is time, open the PostDee app on an Android phone.': (
    'Dùng được với mọi gói. Khi đến giờ, hãy mở ứng dụng PostDee trên điện thoại Android.',
    'Gumagana sa bawat plan. Kapag oras na, buksan ang PostDee app sa Android phone.'
  ),
  'Use reminders to post': (
    'Dùng lời nhắc để đăng',
    'Gumamit ng paalala para mag-post'
  ),
  'Switch to a professional account instead': (
    'Chuyển sang tài khoản chuyên nghiệp thay vào đó',
    'Lumipat na lang sa professional account'
  ),
  "Can't post automatically. Reminders to post work.": (
    'Không đăng tự động được. Có thể dùng lời nhắc để đăng.',
    'Hindi makakapag-post nang awtomatiko. Gumagana ang mga paalala para mag-post.'
  ),
  // Channels page.
  'Reminder channel added. PostDee will remind you when it is time to post.': (
    'Đã thêm kênh nhắc đăng. PostDee sẽ nhắc bạn khi đến giờ đăng.',
    'Naidagdag ang reminder channel. Paaalalahanan ka ng PostDee kapag oras na para mag-post.'
  ),
  'Remove reminder channel {name}?': (
    'Xóa kênh nhắc đăng {name}?',
    'Alisin ang reminder channel na {name}?'
  ),
  'Posts still waiting for a reminder on this channel will not be reminded, and their credit comes back. Posts you already made stay as they are.': (
    'Các bài đăng còn chờ nhắc trên kênh này sẽ không được nhắc và được hoàn lại lượt đăng. Các bài bạn đã đăng vẫn giữ nguyên.',
    'Hindi na ipapaalala ang mga post na naghihintay pa ng paalala sa channel na ito, at ibabalik ang credit nila. Mananatili ang mga post na nagawa mo na.'
  ),
  'Remove': ('Xóa', 'Alisin'),
  'Could not remove the channel. Please try again.': (
    'Không xóa được kênh. Vui lòng thử lại.',
    'Hindi maalis ang channel. Pakisubukang muli.'
  ),
  'Notifications are off. Turn them on in phone settings to get reminders.': (
    'Thông báo đang tắt. Hãy bật trong cài đặt điện thoại để nhận lời nhắc.',
    'Naka-off ang mga notification. I-on ang mga ito sa settings ng phone para makatanggap ng paalala.'
  ),
  'Reminder': ('Nhắc đăng', 'Paalala'),
  // Name sheet.
  'Enter a name first.': ('Hãy nhập tên trước.', 'Maglagay muna ng pangalan.'),
  '{kind} is already in this account. Each account can have one of each. To add another, use another account.': (
    '{kind} đã có trong tài khoản này. Mỗi tài khoản có được một kênh mỗi loại. Để thêm kênh khác, hãy dùng tài khoản khác.',
    'Nasa account na ito na ang {kind}. Isa lang sa bawat uri ang puwede sa bawat account. Para magdagdag ng isa pa, gumamit ng ibang account.'
  ),
  'This account is over your plan, so no channel can be added. Choose another account or upgrade.': (
    'Tài khoản này vượt quá gói của bạn nên không thể thêm kênh. Hãy chọn tài khoản khác hoặc nâng cấp.',
    'Lampas na sa plan mo ang account na ito kaya hindi makakapagdagdag ng channel. Pumili ng ibang account o mag-upgrade.'
  ),
  'Could not save. Please try again.': (
    'Không lưu được. Vui lòng thử lại.',
    'Hindi ma-save. Pakisubukang muli.'
  ),
  'Rename reminder channel': (
    'Đổi tên kênh nhắc đăng',
    'Palitan ang pangalan ng reminder channel'
  ),
  'Name your reminder channel': (
    'Đặt tên cho kênh nhắc đăng',
    'Pangalanan ang reminder channel mo'
  ),
  'Only PostDee shows this name. No sign-in needed.': (
    'Tên này chỉ hiển thị trong PostDee. Không cần đăng nhập.',
    'Sa PostDee lang makikita ang pangalang ito. Hindi kailangang mag-sign in.'
  ),
  'Channel name': ('Tên kênh', 'Pangalan ng channel'),
  // Finish screen.
  "Confirm you didn't post?": (
    'Xác nhận bạn chưa đăng?',
    'Kumpirmahing hindi ka nag-post?'
  ),
  "PostDee will record that this post didn't go up on {app}. You can't change this later, and the credit used does not come back.": (
    'PostDee sẽ ghi nhận bài này không được đăng lên {app}. Bạn không thể đổi câu trả lời sau này, và lượt đăng đã dùng sẽ không được hoàn lại.',
    'Itatala ng PostDee na hindi na-post ito sa {app}. Hindi mo na ito mababago mamaya, at hindi na babalik ang nagamit na credit.'
  ),
  "Yes, I didn't post": (
    'Đúng, tôi chưa đăng',
    'Oo, hindi ako nag-post'
  ),
  'Saved: you posted it.': (
    'Đã lưu: bạn đã đăng.',
    'Na-save: nai-post mo na.'
  ),
  "Saved: you didn't post it.": (
    'Đã lưu: bạn chưa đăng.',
    'Na-save: hindi mo ito nai-post.'
  ),
  'Post your reminder': ('Đăng theo lời nhắc', 'I-post ang paalala mo'),
  'Loading': ('Đang tải', 'Naglo-load'),
  "PostDee can't post to these channels automatically. Send the clip and caption to the app, post it yourself, then come back and tell PostDee.": (
    'PostDee không thể tự động đăng lên các kênh này. Hãy gửi clip và chú thích sang ứng dụng, tự đăng, rồi quay lại báo cho PostDee.',
    'Hindi makakapag-post ang PostDee sa mga channel na ito nang awtomatiko. Ipadala ang clip at caption sa app, ikaw ang mag-post, saka bumalik at sabihan ang PostDee.'
  ),
  'Open the PostDee app on an Android phone to post. The clip and caption are waiting there.': (
    'Mở ứng dụng PostDee trên điện thoại Android để đăng. Clip và chú thích đang chờ ở đó.',
    'Buksan ang PostDee app sa Android phone para mag-post. Naghihintay doon ang clip at caption.'
  ),
  'This post has no reminder channels.': (
    'Bài đăng này không có kênh nhắc đăng.',
    'Walang reminder channel ang post na ito.'
  ),
  'PostDee will remind you when it is time to post.': (
    'PostDee sẽ nhắc bạn khi đến giờ đăng.',
    'Paaalalahanan ka ng PostDee kapag oras na para mag-post.'
  ),
  'PostDee will remind you at {time}.': (
    'PostDee sẽ nhắc bạn lúc {time}.',
    'Paaalalahanan ka ng PostDee sa {time}.'
  ),
  'You posted it.': ('Bạn đã đăng.', 'Nai-post mo na.'),
  'You posted it on {time}.': (
    'Bạn đã đăng lúc {time}.',
    'Nai-post mo ito noong {time}.'
  ),
  'Answer by {time}.': ('Trả lời trước {time}.', 'Sumagot bago ang {time}.'),
  'PostDee no longer keeps this clip. Copy the caption and post the clip from your phone.': (
    'PostDee không còn lưu clip này. Hãy sao chép chú thích và đăng clip có trong điện thoại của bạn.',
    'Hindi na itinatago ng PostDee ang clip na ito. Kopyahin ang caption at i-post ang clip mula sa phone mo.'
  ),
  'Copy caption and open {app}': (
    'Sao chép chú thích và mở {app}',
    'Kopyahin ang caption at buksan ang {app}'
  ),
  'Open {app} again': ('Mở lại {app}', 'Buksan muli ang {app}'),
  'Could not get the clip. Check your internet and try again.': (
    'Không tải được clip. Hãy kiểm tra kết nối mạng rồi thử lại.',
    'Hindi makuha ang clip. Tingnan ang internet mo at subukang muli.'
  ),
  'Did you post it on {app}?': (
    'Bạn đã đăng lên {app} chưa?',
    'Nai-post mo na ba ito sa {app}?'
  ),
  'I posted it': ('Tôi đã đăng', 'Nai-post ko na'),
  "I didn't post": ('Tôi chưa đăng', 'Hindi ako nag-post'),
  'The clip is in {app}.': ('Clip đã ở trong {app}.', 'Nasa {app} na ang clip.'),
  'The clip is saved to your gallery. In {app}, pick the newest clip from your gallery.': (
    'Clip đã được lưu vào thư viện. Trong {app}, hãy chọn clip mới nhất từ thư viện.',
    'Naka-save na ang clip sa gallery mo. Sa {app}, piliin ang pinakabagong clip mula sa gallery.'
  ),
  'Choose {app} from the list of apps.': (
    'Hãy chọn {app} trong danh sách ứng dụng.',
    'Piliin ang {app} mula sa listahan ng mga app.'
  ),
  'The caption is copied. Paste it in the caption box, then post.': (
    'Đã sao chép chú thích. Hãy dán vào ô chú thích rồi đăng.',
    'Nakopya na ang caption. I-paste ito sa caption box, saka mag-post.'
  ),
  'Copy the caption above, paste it in the caption box, then post.': (
    'Hãy sao chép chú thích ở trên, dán vào ô chú thích rồi đăng.',
    'Kopyahin ang caption sa itaas, i-paste sa caption box, saka mag-post.'
  ),
  'Then come back and tap "I posted it".': (
    'Sau đó quay lại và nhấn "Tôi đã đăng".',
    'Pagkatapos, bumalik at i-tap ang "Nai-post ko na".'
  ),
  "Couldn't send the clip to an app. Try again, or copy the caption and post it yourself.": (
    'Không gửi được clip sang ứng dụng. Hãy thử lại, hoặc sao chép chú thích và tự đăng.',
    'Hindi maipadala ang clip sa isang app. Subukang muli, o kopyahin ang caption at ikaw ang mag-post.'
  ),
  // Home and post details.
  '1 post is waiting for you to post': (
    'Có 1 bài đang chờ bạn đăng',
    'May 1 post na naghihintay na i-post mo'
  ),
  '{count} posts are waiting for you to post': (
    'Có {count} bài đang chờ bạn đăng',
    'May {count} post na naghihintay na i-post mo'
  ),
  'Tap to send the clip and caption to the app, then post it yourself.': (
    'Nhấn để gửi clip và chú thích sang ứng dụng, rồi tự đăng.',
    'I-tap para ipadala ang clip at caption sa app, saka ikaw ang mag-post.'
  ),
  'Waiting for you to post': ('Đang chờ bạn đăng', 'Naghihintay na i-post mo'),
  'Reminder scheduled': ('Đã hẹn giờ nhắc', 'Nakaiskedyul ang paalala'),
  'It is time to post to the reminder channels. Open to send the clip and caption to the app, then post it yourself.': (
    'Đã đến giờ đăng lên kênh nhắc đăng. Mở để gửi clip và chú thích sang ứng dụng, rồi tự đăng.',
    'Oras na para mag-post sa mga reminder channel. Buksan para ipadala ang clip at caption sa app, saka ikaw ang mag-post.'
  ),
  'PostDee will remind you when it is time to post to the reminder channels.': (
    'PostDee sẽ nhắc bạn khi đến giờ đăng lên kênh nhắc đăng.',
    'Paaalalahanan ka ng PostDee kapag oras na para mag-post sa mga reminder channel.'
  ),
  'See caption and how to post': (
    'Xem chú thích và cách đăng',
    'Tingnan ang caption at kung paano mag-post'
  ),
  // Status words.
  'Instagram personal account': (
    'Instagram cá nhân',
    'Personal na Instagram account'
  ),
  'Facebook profile': ('Trang cá nhân Facebook', 'Facebook profile'),
  'Facebook group': ('Nhóm Facebook', 'Facebook group'),
  'You posted': ('Bạn đã đăng', 'Nai-post mo na'),
  'Not posted': ('Chưa đăng', 'Hindi nai-post'),
  'Time ran out': ('Đã hết thời gian', 'Naubos ang oras'),
  'Reminder not sent': ('Không gửi được lời nhắc', 'Hindi naipadala ang paalala'),
  'You said you did not post it.': (
    'Bạn đã báo là chưa đăng.',
    'Sinabi mong hindi mo ito nai-post.'
  ),
  'No answer within 7 days of the reminder.': (
    'Không có câu trả lời trong 7 ngày sau lời nhắc.',
    'Walang sagot sa loob ng 7 araw mula sa paalala.'
  ),
  'This reminder channel was removed before its time, so no reminder was sent.': (
    'Kênh nhắc đăng này đã bị xóa trước giờ hẹn nên không có lời nhắc nào được gửi.',
    'Inalis ang reminder channel na ito bago ang oras nito, kaya walang paalalang naipadala.'
  ),
  'PostDee could not send the reminder.': (
    'PostDee không gửi được lời nhắc.',
    'Hindi naipadala ng PostDee ang paalala.'
  ),
  'Reminder pending': ('Đang chờ nhắc', 'Naghihintay ang paalala'),
  'Posted to some': ('Đã đăng một phần', 'Nai-post sa ilan'),
  // Create post and the website composer.
  'Reminds you to post': ('Nhắc bạn tự đăng', 'Pinapaalalahanan kang mag-post'),
  'PostDee reminds you when it is time, then you post it in the app yourself.': (
    'PostDee nhắc bạn khi đến giờ, rồi bạn tự đăng trong ứng dụng.',
    'Pinapaalalahanan ka ng PostDee kapag oras na, saka ikaw ang magpo-post sa app.'
  ),
  'Reminds you to post. When it is time, open the PostDee app on an Android phone to post.': (
    'Nhắc bạn tự đăng. Khi đến giờ, hãy mở ứng dụng PostDee trên điện thoại Android để đăng.',
    'Pinapaalalahanan kang mag-post. Kapag oras na, buksan ang PostDee app sa Android phone para mag-post.'
  ),
  'On the free plan, use reminders to post. Automatic posting needs a paid plan.': (
    'Gói miễn phí dùng được nhắc đăng bài. Tự động đăng cần gói trả phí.',
    'Sa libreng plan, gumamit ng paalala para mag-post. Kailangan ng bayad na plan para sa awtomatikong pag-post.'
  ),
  'Needs a paid plan. Tap to see plans.': (
    'Cần gói trả phí. Chạm để xem các gói.',
    'Kailangan ng bayad na plan. I-tap para makita ang mga plan.'
  ),
  'Automatic posting needs a paid plan. See plans': (
    'Tự động đăng cần gói trả phí. Xem các gói',
    'Kailangan ng bayad na plan para sa awtomatikong pag-post. Tingnan ang mga plan'
  ),
  'Automatic posting needs a paid plan. Reminders to post are free.': (
    'Tự động đăng cần gói trả phí. Nhắc đăng bài thì miễn phí.',
    'Kailangan ng bayad na plan para sa awtomatikong pag-post. Libre ang mga paalala para mag-post.'
  ),
  // Owner's emulator walk, 2026-12-17: review, the send result, the
  // finish screen and the clip step's credit line.
  'PostDee will remind you when it is time. Then you post it in the {app} app yourself.': (
    'PostDee sẽ nhắc bạn khi đến giờ. Sau đó bạn tự đăng trong ứng dụng {app}.',
    'Paaalalahanan ka ng PostDee kapag oras na. Pagkatapos, ikaw ang mag-post sa {app} app.'
  ),
  'Ready for you to post': ('Sẵn sàng để bạn đăng', 'Handa na para i-post mo'),
  'PostDee will remind you to post to {count} channel.': (
    'PostDee sẽ nhắc bạn đăng lên {count} kênh.',
    'Paaalalahanan ka ng PostDee na mag-post sa {count} channel.'
  ),
  'PostDee will remind you to post to {count} channels.': (
    'PostDee sẽ nhắc bạn đăng lên {count} kênh.',
    'Paaalalahanan ka ng PostDee na mag-post sa {count} channel.'
  ),
  'Send the clip and caption to the app, then post it yourself.': (
    'Gửi clip và chú thích sang ứng dụng, rồi tự đăng.',
    'Ipadala ang clip at caption sa app, saka ikaw ang mag-post.'
  ),
  'Will remind you on {when}': (
    'Sẽ nhắc bạn lúc {when}',
    'Paaalalahanan ka sa {when}'
  ),
  'PostDee will remind you to post to {apps} yourself when it is time.': (
    'PostDee sẽ nhắc bạn tự đăng lên {apps} khi đến giờ.',
    'Paaalalahanan ka ng PostDee na ikaw mismo ang mag-post sa {apps} kapag oras na.'
  ),
  'PostDee is getting your post ready. One moment.': (
    'PostDee đang chuẩn bị bài đăng của bạn. Vui lòng chờ một chút.',
    'Inihahanda ng PostDee ang post mo. Sandali lang.'
  ),
  "PostDee will record that this post didn't go up on {app}. You can't change this later.": (
    'PostDee sẽ ghi nhận bài này không được đăng lên {app}. Bạn không thể đổi câu trả lời sau này.',
    'Itatala ng PostDee na hindi na-post ito sa {app}. Hindi mo na ito mababago mamaya.'
  ),
  "{app} isn't on this phone. Install {app} and try again, or send the clip to another app.": (
    'Không tìm thấy ứng dụng {app} trên điện thoại này. Hãy cài {app} rồi thử lại, hoặc gửi clip sang ứng dụng khác.',
    'Walang {app} app sa phone na ito. I-install ang {app} at subukang muli, o ipadala ang clip sa ibang app.'
  ),
  'Send the clip again': ('Gửi lại clip', 'Ipadala muli ang clip'),
  // Several Instagram and Facebook kinds in one account (2026-12-18): the
  // channels page's brand groups and the account type sheet.
  'Add': ('Thêm', 'Magdagdag'),
  'Added': ('Đã thêm', 'Naidagdag na'),
  'Each account can have one of each. To add another, use another account.': (
    'Mỗi tài khoản có được một kênh mỗi loại. Để thêm kênh khác, hãy dùng tài khoản khác.',
    'Isa lang sa bawat uri ang puwede sa bawat account. Para magdagdag ng isa pa, gumamit ng ibang account.'
  ),
  '· Reminder channels use no post credits': (
    '· Kênh nhắc đăng không dùng lượt đăng',
    '· Walang post credit na nagagamit ang mga reminder channel'
  ),
  // First comment and note to self (reminder channels, 2026-12-17).
  'For reminder channels': (
    'Cho kênh nhắc đăng',
    'Para sa mga reminder channel'
  ),
  'First comment': (
    'Bình luận đầu tiên',
    'Unang komento'
  ),
  'Optional, for example a price, a contact or a shop link': (
    'Không bắt buộc, ví dụ giá, cách liên hệ hoặc link cửa hàng',
    'Opsyonal, halimbawa ang presyo, paraan ng pag-contact o link ng shop'
  ),
  'After you post, you can copy this comment and paste it under your post.': (
    'Sau khi đăng, bạn có thể sao chép bình luận này và dán dưới bài đăng.',
    'Pagkatapos mag-post, puwede mong kopyahin ang komentong ito at i-paste sa ilalim ng post mo.'
  ),
  'Note to self': (
    'Ghi chú cho bản thân',
    'Paalala sa sarili'
  ),
  'Optional, for example which song to use or what text to put on the clip': (
    'Không bắt buộc, ví dụ dùng bài nhạc nào hoặc ghi chữ gì lên clip',
    'Opsyonal, halimbawa kung anong kanta ang gagamitin o anong text ang ilalagay sa clip'
  ),
  'Only you see this note. It is never posted.': (
    'Chỉ bạn thấy ghi chú này. Ghi chú không bao giờ được đăng.',
    'Ikaw lang ang nakakakita ng paalalang ito. Hindi ito kailanman ipo-post.'
  ),
  'Your note': (
    'Ghi chú của bạn',
    'Ang paalala mo'
  ),
  'Copy first comment': (
    'Sao chép bình luận đầu tiên',
    'Kopyahin ang unang komento'
  ),
  'Once it is posted, paste this comment under your post.': (
    'Đăng xong, hãy dán bình luận này dưới bài đăng của bạn.',
    'Kapag na-post na, i-paste ang komentong ito sa ilalim ng post mo.'
  ),
  // Automatic first comments on Instagram professional and Facebook Pages (2026-12-17).
  'PostDee posts this comment for you right after the post goes up.': (
    'PostDee tự đăng bình luận này ngay sau khi bài đăng lên.',
    'Ipo-post ng PostDee ang komentong ito para sa iyo pagkatapos ma-post ang post.'
  ),
  'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.': (
    'Ở kênh đăng tự động, PostDee tự đăng giúp bạn. Ở kênh nhắc đăng, hãy tự sao chép và dán sau khi đăng.',
    'Sa mga automatic channel, ipo-post ito ng PostDee para sa iyo. Sa mga reminder channel, kopyahin at i-paste mo ito pagkatapos mag-post.'
  ),
  'Automatic first comments are not available for this account yet. Remove the first comment and try again.': (
    'Tài khoản này chưa dùng được bình luận đầu tiên tự động. Hãy xóa bình luận đầu tiên rồi thử lại.',
    'Hindi pa magagamit ang automatic na unang komento sa account na ito. Alisin ang unang komento at subukang muli.'
  ),
  // Automatic first comments on TikTok, YouTube and Threads (2026-12-17).
  'A first comment for TikTok can be at most 150 characters.': (
    'Bình luận đầu tiên cho TikTok dài tối đa 150 ký tự.',
    'Hanggang 150 character lang ang unang komento para sa TikTok.'
  ),
  'A first comment for Threads can be at most 500 characters.': (
    'Bình luận đầu tiên cho Threads dài tối đa 500 ký tự.',
    'Hanggang 500 character lang ang unang komento para sa Threads.'
  ),
  'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.': (
    'Trên TikTok, bình luận sẽ hiện sau khi TikTok kiểm tra xong clip, có thể mất từ vài phút đến vài giờ.',
    'Sa TikTok, lalabas ang komento kapag tapos nang suriin ng TikTok ang clip, na maaaring tumagal nang ilang minuto hanggang ilang oras.'
  ),
  // First comment results on the post (checks and TikTok pin, 2026-12-18).
  'First comment is up': (
    'Bình luận đầu tiên đã được đăng',
    'Naka-post na ang unang komento'
  ),
  'First comment is up and pinned': (
    'Bình luận đầu tiên đã được đăng và ghim',
    'Naka-post at naka-pin na ang unang komento'
  ),
  'Waiting for the first comment to go up': (
    'Đang chờ bình luận đầu tiên được đăng',
    'Hinihintay na ma-post ang unang komento'
  ),
  'The first comment did not go up. You can copy it and paste it under the post yourself.': (
    'Bình luận đầu tiên chưa được đăng. Bạn có thể sao chép và tự dán bên dưới bài đăng.',
    'Hindi na-post ang unang komento. Puwede mo itong kopyahin at i-paste sa ilalim ng post.'
  ),
  'The first comment is up, but it could not be pinned.': (
    'Bình luận đầu tiên đã được đăng nhưng không ghim được.',
    'Naka-post na ang unang komento, pero hindi ito ma-pin.'
  ),
  'We could not find the first comment under the post. If it is missing, you can copy it and paste it yourself.': (
    'Không tìm thấy bình luận đầu tiên dưới bài đăng. Nếu không có, bạn có thể sao chép và tự dán.',
    'Hindi makita ang unang komento sa ilalim ng post. Kung wala, puwede mo itong kopyahin at i-paste.'
  ),
};

const remindersJapaneseUiTranslations = <String, String>{
  'Reminder channels are not available right now. Please try again later.':
      'リマインダーチャンネルは現在使えません。しばらくしてからもう一度お試しください。',
  'Reminder channels must be posted separately from automatic channels. Choose channels of one kind only.':
      'リマインダーチャンネルは自動投稿のチャンネルと別々に投稿する必要があります。同じ種類のチャンネルだけを選んでください。',
  'Update PostDee to post to reminder channels.':
      'リマインダーチャンネルに投稿するには、PostDeeを更新してください。',
  'This account already has this kind of channel. Remove it first, or add it to another account.':
      'このアカウントにはこの種類のチャンネルがすでにあります。先に削除するか、別のアカウントに追加してください。',
  'Use a name of 1 to 60 characters.': '名前は1〜60文字にしてください。',
  'This reminder channel is gone. Refresh and try again.':
      'このリマインダーチャンネルはなくなりました。更新してからもう一度お試しください。',
  'This post could not be found.': 'この投稿が見つかりません。',
  "It isn't time for this post yet. Wait for the reminder.":
      'この投稿の時間はまだです。リマインダーをお待ちください。',
  'This post already has a result. See the latest one above.':
      'この投稿にはすでに結果があります。上の最新の結果をご確認ください。',
  "Instagram personal accounts can't post automatically":
      'Instagramの個人アカウントには自動投稿できません',
  "Personal profiles can't post automatically": '個人プロフィールには自動投稿できません',
  "Facebook groups can't post automatically": 'Facebookグループには自動投稿できません',
  'PostDee can remind you when it is time to post and hand the clip and caption to the {app} app. You post it there yourself.':
      '投稿の時間になるとPostDeeがお知らせし、動画とキャプションを{app}アプリに渡します。投稿はそちらでご自身で行います。',
  'Works on every plan. When it is time, open the PostDee app on an Android phone.':
      'すべてのプランで使えます。時間になったら、AndroidスマホでPostDeeアプリを開いてください。',
  'Use reminders to post': 'リマインダーで投稿する',
  'Switch to a professional account instead': '代わりにプロアカウントに切り替える',
  "Can't post automatically. Reminders to post work.":
      '自動投稿はできません。リマインダーで投稿できます。',
  'Reminder channel added. PostDee will remind you when it is time to post.':
      'リマインダーチャンネルを追加しました。投稿の時間になるとPostDeeがお知らせします。',
  'Remove reminder channel {name}?': 'リマインダーチャンネル「{name}」を削除しますか？',
  'Posts still waiting for a reminder on this channel will not be reminded, and their credit comes back. Posts you already made stay as they are.':
      'このチャンネルでリマインダーを待っている投稿はお知らせされず、クレジットが戻ります。投稿済みのものはそのままです。',
  'Remove': '削除',
  'Could not remove the channel. Please try again.':
      'チャンネルを削除できませんでした。もう一度お試しください。',
  'Notifications are off. Turn them on in phone settings to get reminders.':
      '通知がオフになっています。リマインダーを受け取るには、スマホの設定で通知をオンにしてください。',
  'Reminder': 'リマインダー',
  'Enter a name first.': '先に名前を入力してください。',
  '{kind} is already in this account. Each account can have one of each. To add another, use another account.':
      '{kind}はすでにこのアカウントにあります。各アカウントに追加できるのは種類ごとに1つです。もう1つ追加するには、別のアカウントを使ってください。',
  'This account is over your plan, so no channel can be added. Choose another account or upgrade.':
      'このアカウントはプランの上限を超えているため、チャンネルを追加できません。別のアカウントを選ぶか、アップグレードしてください。',
  'Could not save. Please try again.': '保存できませんでした。もう一度お試しください。',
  'Rename reminder channel': 'リマインダーチャンネルの名前を変更',
  'Name your reminder channel': 'リマインダーチャンネルに名前を付ける',
  'Only PostDee shows this name. No sign-in needed.':
      'この名前はPostDeeの中だけで表示されます。ログインは不要です。',
  'Channel name': 'チャンネル名',
  "Confirm you didn't post?": '投稿しなかったことを確定しますか？',
  "PostDee will record that this post didn't go up on {app}. You can't change this later, and the credit used does not come back.":
      'この投稿は{app}に投稿されなかったとPostDeeに記録されます。あとから変更できず、使ったクレジットは戻りません。',
  "Yes, I didn't post": 'はい、投稿しませんでした',
  'Saved: you posted it.': '保存しました：投稿済み',
  "Saved: you didn't post it.": '保存しました：未投稿',
  'Post your reminder': 'リマインダーの投稿',
  'Loading': '読み込み中',
  "PostDee can't post to these channels automatically. Send the clip and caption to the app, post it yourself, then come back and tell PostDee.":
      'これらのチャンネルにはPostDeeが自動投稿できません。動画とキャプションをアプリに送ってご自身で投稿し、戻ってPostDeeに結果を教えてください。',
  'Open the PostDee app on an Android phone to post. The clip and caption are waiting there.':
      '投稿するには、AndroidスマホでPostDeeアプリを開いてください。動画とキャプションがそちらで待っています。',
  'This post has no reminder channels.': 'この投稿にはリマインダーチャンネルがありません。',
  'PostDee will remind you when it is time to post.': '投稿の時間になるとPostDeeがお知らせします。',
  'PostDee will remind you at {time}.': '{time}にPostDeeがお知らせします。',
  'You posted it.': '投稿済みです。',
  'You posted it on {time}.': '{time}に投稿しました。',
  'Answer by {time}.': '{time}までに回答してください。',
  'PostDee no longer keeps this clip. Copy the caption and post the clip from your phone.':
      'PostDeeにはこの動画がもう保存されていません。キャプションをコピーして、スマホ内の動画を投稿してください。',
  'Copy caption and open {app}': 'キャプションをコピーして{app}を開く',
  'Open {app} again': '{app}をもう一度開く',
  'Could not get the clip. Check your internet and try again.':
      '動画を取得できませんでした。インターネット接続を確認して、もう一度お試しください。',
  'Did you post it on {app}?': '{app}に投稿しましたか？',
  'I posted it': '投稿しました',
  "I didn't post": '投稿しなかった',
  'The clip is in {app}.': '動画は{app}に渡しました。',
  'The clip is saved to your gallery. In {app}, pick the newest clip from your gallery.':
      '動画をギャラリーに保存しました。{app}でギャラリーから一番新しい動画を選んでください。',
  'Choose {app} from the list of apps.': 'アプリの一覧から{app}を選んでください。',
  'The caption is copied. Paste it in the caption box, then post.':
      'キャプションはコピー済みです。キャプション欄に貼り付けてから投稿してください。',
  'Copy the caption above, paste it in the caption box, then post.':
      '上のキャプションをコピーし、キャプション欄に貼り付けてから投稿してください。',
  'Then come back and tap "I posted it".': 'その後、戻って「投稿しました」をタップしてください。',
  "Couldn't send the clip to an app. Try again, or copy the caption and post it yourself.":
      '動画をアプリに送れませんでした。もう一度試すか、キャプションをコピーしてご自身で投稿してください。',
  '1 post is waiting for you to post': 'あなたの投稿を待っている投稿が1件あります',
  '{count} posts are waiting for you to post': 'あなたの投稿を待っている投稿が{count}件あります',
  'Tap to send the clip and caption to the app, then post it yourself.':
      'タップして動画とキャプションをアプリに送り、ご自身で投稿してください。',
  'Waiting for you to post': 'あなたの投稿待ち',
  'Reminder scheduled': 'リマインダー予約済み',
  'It is time to post to the reminder channels. Open to send the clip and caption to the app, then post it yourself.':
      'リマインダーチャンネルに投稿する時間です。開いて動画とキャプションをアプリに送り、ご自身で投稿してください。',
  'PostDee will remind you when it is time to post to the reminder channels.':
      'リマインダーチャンネルに投稿する時間になるとPostDeeがお知らせします。',
  'See caption and how to post': 'キャプションと投稿方法を見る',
  'Instagram personal account': 'Instagram個人アカウント',
  'Facebook profile': 'Facebookプロフィール',
  'Facebook group': 'Facebookグループ',
  'You posted': '投稿済み',
  'Not posted': '未投稿',
  'Time ran out': '期限切れ',
  'Reminder not sent': 'リマインダー未送信',
  'You said you did not post it.': '投稿しなかったと回答しました。',
  'No answer within 7 days of the reminder.': 'リマインダーから7日以内に回答がありませんでした。',
  'This reminder channel was removed before its time, so no reminder was sent.':
      'このリマインダーチャンネルが時間前に削除されたため、リマインダーは送られませんでした。',
  'PostDee could not send the reminder.': 'PostDeeはリマインダーを送れませんでした。',
  'Reminder pending': 'リマインダー待ち',
  'Posted to some': '一部に投稿済み',
  'Reminds you to post': '投稿をお知らせ',
  'PostDee reminds you when it is time, then you post it in the app yourself.':
      '時間になるとPostDeeがお知らせし、アプリでご自身で投稿します。',
  'Reminds you to post. When it is time, open the PostDee app on an Android phone to post.':
      '投稿をお知らせします。時間になったら、AndroidスマホでPostDeeアプリを開いて投稿してください。',
  'On the free plan, use reminders to post. Automatic posting needs a paid plan.':
      '無料プランでは投稿のお知らせを使えます。自動投稿には有料プランが必要です。',
  'Needs a paid plan. Tap to see plans.': '有料プランが必要です。タップしてプランを見る。',
  'Automatic posting needs a paid plan. See plans':
      '自動投稿には有料プランが必要です。プランを見る',
  'Automatic posting needs a paid plan. Reminders to post are free.':
      '自動投稿には有料プランが必要です。投稿のお知らせは無料です。',
  'PostDee will remind you when it is time. Then you post it in the {app} app yourself.':
      '時間になるとPostDeeがお知らせします。そのあと{app}アプリでご自身で投稿してください。',
  'Ready for you to post': '投稿の準備ができました',
  'PostDee will remind you to post to {count} channel.':
      'PostDeeが{count}件のチャンネルへの投稿をお知らせします。',
  'PostDee will remind you to post to {count} channels.':
      'PostDeeが{count}件のチャンネルへの投稿をお知らせします。',
  'Send the clip and caption to the app, then post it yourself.':
      '動画とキャプションをアプリに送り、ご自身で投稿してください。',
  'Will remind you on {when}': '{when}にお知らせします',
  'PostDee will remind you to post to {apps} yourself when it is time.':
      '時間になると、{apps}にご自身で投稿するようPostDeeがお知らせします。',
  'PostDee is getting your post ready. One moment.':
      'PostDeeが投稿を準備しています。少々お待ちください。',
  "PostDee will record that this post didn't go up on {app}. You can't change this later.":
      'この投稿は{app}に投稿されなかったとPostDeeに記録されます。あとから変更できません。',
  "{app} isn't on this phone. Install {app} and try again, or send the clip to another app.":
      'このスマホに{app}アプリが見つかりません。{app}をインストールしてもう一度試すか、動画を別のアプリに送ってください。',
  'Send the clip again': '動画をもう一度送る',
  'Add': '追加',
  'Added': '追加済み',
  'Each account can have one of each. To add another, use another account.':
      '各アカウントに追加できるのは種類ごとに1つです。もう1つ追加するには、別のアカウントを使ってください。',
  '· Reminder channels use no post credits':
      '・リマインダーチャンネルはクレジットを使いません',
  // First comment and note to self (reminder channels, 2026-12-17).
  'For reminder channels':
      'リマインダーチャンネル用',
  'First comment':
      '最初のコメント',
  'Optional, for example a price, a contact or a shop link':
      '任意。例：価格、連絡先、ショップのリンク',
  'After you post, you can copy this comment and paste it under your post.':
      '投稿したあと、このコメントをコピーして投稿の下に貼り付けられます。',
  'Note to self':
      '自分用メモ',
  'Optional, for example which song to use or what text to put on the clip':
      '任意。例：使う曲や、クリップに入れる文字',
  'Only you see this note. It is never posted.':
      'このメモはあなただけに表示され、投稿されることはありません。',
  'Your note':
      'あなたのメモ',
  'Copy first comment':
      '最初のコメントをコピー',
  'Once it is posted, paste this comment under your post.':
      '投稿したら、このコメントを投稿の下に貼り付けてください。',
  // Automatic first comments on Instagram professional and Facebook Pages (2026-12-17).
  'PostDee posts this comment for you right after the post goes up.':
      '投稿が公開されたらすぐに、PostDeeがこのコメントを代わりに投稿します。',
  'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.':
      '自動投稿のチャンネルではPostDeeが代わりに投稿します。リマインダーチャンネルでは、投稿後にご自身でコピーして貼り付けてください。',
  'Automatic first comments are not available for this account yet. Remove the first comment and try again.':
      'このアカウントでは、最初のコメントの自動投稿はまだ使えません。最初のコメントを削除してもう一度お試しください。',
  // Automatic first comments on TikTok, YouTube and Threads (2026-12-17).
  'A first comment for TikTok can be at most 150 characters.':
      'TikTokの最初のコメントは150文字までです。',
  'A first comment for Threads can be at most 500 characters.':
      'Threadsの最初のコメントは500文字までです。',
  'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.':
      'TikTokでは、TikTokがクリップの確認を終えてからコメントが表示されます。数分から数時間かかることがあります。',
  // First comment results on the post (checks and TikTok pin, 2026-12-18).
  'First comment is up':
      '最初のコメントが投稿されました',
  'First comment is up and pinned':
      '最初のコメントが投稿され、固定されました',
  'Waiting for the first comment to go up':
      '最初のコメントの投稿を待っています',
  'The first comment did not go up. You can copy it and paste it under the post yourself.':
      '最初のコメントは投稿されませんでした。コピーして、ご自身で投稿の下に貼り付けられます。',
  'The first comment is up, but it could not be pinned.':
      '最初のコメントは投稿されましたが、固定できませんでした。',
  'We could not find the first comment under the post. If it is missing, you can copy it and paste it yourself.':
      '投稿の下に最初のコメントが見つかりませんでした。ない場合は、コピーしてご自身で貼り付けられます。',
};

const remindersSpanishUiTranslations = <String, String>{
  'Reminder channels are not available right now. Please try again later.':
      'Los canales de recordatorio no están disponibles ahora. Inténtalo más tarde.',
  'Reminder channels must be posted separately from automatic channels. Choose channels of one kind only.':
      'Los canales de recordatorio se publican aparte de los canales automáticos. Elige canales de un solo tipo.',
  'Update PostDee to post to reminder channels.':
      'Actualiza PostDee para publicar en canales de recordatorio.',
  'This account already has this kind of channel. Remove it first, or add it to another account.':
      'Esta cuenta ya tiene un canal de este tipo. Elimínalo primero o agrégalo a otra cuenta.',
  'Use a name of 1 to 60 characters.': 'Usa un nombre de 1 a 60 caracteres.',
  'This reminder channel is gone. Refresh and try again.':
      'Este canal de recordatorio ya no existe. Actualiza e inténtalo de nuevo.',
  'This post could not be found.': 'No se encontró esta publicación.',
  "It isn't time for this post yet. Wait for the reminder.":
      'Aún no es hora de esta publicación. Espera el recordatorio.',
  'This post already has a result. See the latest one above.':
      'Esta publicación ya tiene un resultado. Mira el más reciente arriba.',
  "Instagram personal accounts can't post automatically":
      'Las cuentas personales de Instagram no publican automáticamente',
  "Personal profiles can't post automatically":
      'Los perfiles personales no publican automáticamente',
  "Facebook groups can't post automatically":
      'Los grupos de Facebook no publican automáticamente',
  'PostDee can remind you when it is time to post and hand the clip and caption to the {app} app. You post it there yourself.':
      'PostDee puede avisarte cuando sea hora de publicar y pasar el clip y la descripción a la app de {app}. Tú lo publicas ahí.',
  'Works on every plan. When it is time, open the PostDee app on an Android phone.':
      'Funciona en todos los planes. Cuando sea la hora, abre la app de PostDee en un teléfono Android.',
  'Use reminders to post': 'Usar recordatorios para publicar',
  'Switch to a professional account instead':
      'Mejor cambiar a una cuenta profesional',
  "Can't post automatically. Reminders to post work.":
      'No publica automáticamente. Los recordatorios para publicar sí funcionan.',
  'Reminder channel added. PostDee will remind you when it is time to post.':
      'Canal de recordatorio agregado. PostDee te avisará cuando sea hora de publicar.',
  'Remove reminder channel {name}?': '¿Quitar el canal de recordatorio {name}?',
  'Posts still waiting for a reminder on this channel will not be reminded, and their credit comes back. Posts you already made stay as they are.':
      'Las publicaciones que aún esperan un recordatorio en este canal no se recordarán y se devolverá su crédito. Lo que ya publicaste se queda igual.',
  'Remove': 'Quitar',
  'Could not remove the channel. Please try again.':
      'No se pudo quitar el canal. Inténtalo de nuevo.',
  'Notifications are off. Turn them on in phone settings to get reminders.':
      'Las notificaciones están desactivadas. Actívalas en la configuración del teléfono para recibir recordatorios.',
  'Reminder': 'Recordatorio',
  'Enter a name first.': 'Primero escribe un nombre.',
  '{kind} is already in this account. Each account can have one of each. To add another, use another account.':
      '{kind} ya está en esta cuenta. Cada cuenta puede tener uno de cada tipo. Para agregar otro, usa otra cuenta.',
  'This account is over your plan, so no channel can be added. Choose another account or upgrade.':
      'Esta cuenta supera tu plan, así que no se pueden agregar canales. Elige otra cuenta o mejora tu plan.',
  'Could not save. Please try again.': 'No se pudo guardar. Inténtalo de nuevo.',
  'Rename reminder channel': 'Cambiar nombre del canal de recordatorio',
  'Name your reminder channel': 'Ponle nombre a tu canal de recordatorio',
  'Only PostDee shows this name. No sign-in needed.':
      'Este nombre solo se muestra en PostDee. No necesitas iniciar sesión.',
  'Channel name': 'Nombre del canal',
  "Confirm you didn't post?": '¿Confirmas que no publicaste?',
  "PostDee will record that this post didn't go up on {app}. You can't change this later, and the credit used does not come back.":
      'PostDee registrará que esta publicación no salió en {app}. No podrás cambiarlo después y el crédito usado no se devuelve.',
  "Yes, I didn't post": 'Sí, no publiqué',
  'Saved: you posted it.': 'Guardado: lo publicaste.',
  "Saved: you didn't post it.": 'Guardado: no lo publicaste.',
  'Post your reminder': 'Publica tu recordatorio',
  'Loading': 'Cargando',
  "PostDee can't post to these channels automatically. Send the clip and caption to the app, post it yourself, then come back and tell PostDee.":
      'PostDee no puede publicar en estos canales automáticamente. Envía el clip y la descripción a la app, publícalo tú y luego vuelve para avisarle a PostDee.',
  'Open the PostDee app on an Android phone to post. The clip and caption are waiting there.':
      'Abre la app de PostDee en un teléfono Android para publicar. El clip y la descripción te esperan ahí.',
  'This post has no reminder channels.':
      'Esta publicación no tiene canales de recordatorio.',
  'PostDee will remind you when it is time to post.':
      'PostDee te avisará cuando sea hora de publicar.',
  'PostDee will remind you at {time}.': 'PostDee te avisará el {time}.',
  'You posted it.': 'Ya lo publicaste.',
  'You posted it on {time}.': 'Lo publicaste el {time}.',
  'Answer by {time}.': 'Responde antes del {time}.',
  'PostDee no longer keeps this clip. Copy the caption and post the clip from your phone.':
      'PostDee ya no guarda este clip. Copia la descripción y publica el clip desde tu teléfono.',
  'Copy caption and open {app}': 'Copiar descripción y abrir {app}',
  'Open {app} again': 'Abrir {app} de nuevo',
  'Could not get the clip. Check your internet and try again.':
      'No se pudo obtener el clip. Revisa tu conexión a internet e inténtalo de nuevo.',
  'Did you post it on {app}?': '¿Lo publicaste en {app}?',
  'I posted it': 'Ya lo publiqué',
  "I didn't post": 'No lo publiqué',
  'The clip is in {app}.': 'El clip ya está en {app}.',
  'The clip is saved to your gallery. In {app}, pick the newest clip from your gallery.':
      'El clip se guardó en tu galería. En {app}, elige el clip más reciente de tu galería.',
  'Choose {app} from the list of apps.': 'Elige {app} de la lista de apps.',
  'The caption is copied. Paste it in the caption box, then post.':
      'La descripción ya está copiada. Pégala en el campo de descripción y publica.',
  'Copy the caption above, paste it in the caption box, then post.':
      'Copia la descripción de arriba, pégala en el campo de descripción y publica.',
  'Then come back and tap "I posted it".':
      'Luego vuelve y toca "Ya lo publiqué".',
  "Couldn't send the clip to an app. Try again, or copy the caption and post it yourself.":
      'No se pudo enviar el clip a una app. Inténtalo de nuevo, o copia la descripción y publícalo tú.',
  '1 post is waiting for you to post': '1 publicación espera que la publiques',
  '{count} posts are waiting for you to post':
      '{count} publicaciones esperan que las publiques',
  'Tap to send the clip and caption to the app, then post it yourself.':
      'Toca para enviar el clip y la descripción a la app, y publícalo tú.',
  'Waiting for you to post': 'Esperando que publiques',
  'Reminder scheduled': 'Recordatorio programado',
  'It is time to post to the reminder channels. Open to send the clip and caption to the app, then post it yourself.':
      'Es hora de publicar en los canales de recordatorio. Abre para enviar el clip y la descripción a la app, y publícalo tú.',
  'PostDee will remind you when it is time to post to the reminder channels.':
      'PostDee te avisará cuando sea hora de publicar en los canales de recordatorio.',
  'See caption and how to post': 'Ver descripción y cómo publicar',
  'Instagram personal account': 'Cuenta personal de Instagram',
  'Facebook profile': 'Perfil de Facebook',
  'Facebook group': 'Grupo de Facebook',
  'You posted': 'Publicaste',
  'Not posted': 'No publicado',
  'Time ran out': 'Se acabó el tiempo',
  'Reminder not sent': 'Recordatorio no enviado',
  'You said you did not post it.': 'Dijiste que no lo publicaste.',
  'No answer within 7 days of the reminder.':
      'No hubo respuesta en los 7 días posteriores al recordatorio.',
  'This reminder channel was removed before its time, so no reminder was sent.':
      'Este canal de recordatorio se quitó antes de la hora, así que no se envió ningún recordatorio.',
  'PostDee could not send the reminder.': 'PostDee no pudo enviar el recordatorio.',
  'Reminder pending': 'Recordatorio pendiente',
  'Posted to some': 'Publicado en algunos',
  'Reminds you to post': 'Te recuerda publicar',
  'PostDee reminds you when it is time, then you post it in the app yourself.':
      'PostDee te avisa cuando sea la hora y tú lo publicas en la app.',
  'Reminds you to post. When it is time, open the PostDee app on an Android phone to post.':
      'Te recuerda publicar. Cuando sea la hora, abre la app de PostDee en un teléfono Android para publicar.',
  'On the free plan, use reminders to post. Automatic posting needs a paid plan.':
      'Con el plan gratis, usa recordatorios para publicar. Publicar automáticamente requiere un plan de pago.',
  'Needs a paid plan. Tap to see plans.':
      'Requiere un plan de pago. Toca para ver los planes.',
  'Automatic posting needs a paid plan. See plans':
      'Publicar automáticamente requiere un plan de pago. Ver planes',
  'Automatic posting needs a paid plan. Reminders to post are free.':
      'Publicar automáticamente requiere un plan de pago. Los recordatorios para publicar son gratis.',
  'PostDee will remind you when it is time. Then you post it in the {app} app yourself.':
      'PostDee te avisará cuando sea la hora. Luego publícalo tú en la app de {app}.',
  'Ready for you to post': 'Listo para que publiques',
  'PostDee will remind you to post to {count} channel.':
      'PostDee te recordará publicar en {count} canal.',
  'PostDee will remind you to post to {count} channels.':
      'PostDee te recordará publicar en {count} canales.',
  'Send the clip and caption to the app, then post it yourself.':
      'Envía el clip y la descripción a la app, y publícalo tú.',
  'Will remind you on {when}': 'Te avisará el {when}',
  'PostDee will remind you to post to {apps} yourself when it is time.':
      'PostDee te avisará cuando sea la hora de publicar tú en {apps}.',
  'PostDee is getting your post ready. One moment.':
      'PostDee está preparando tu publicación. Un momento.',
  "PostDee will record that this post didn't go up on {app}. You can't change this later.":
      'PostDee registrará que esta publicación no salió en {app}. No podrás cambiarlo después.',
  "{app} isn't on this phone. Install {app} and try again, or send the clip to another app.":
      '{app} no está en este teléfono. Instala {app} e inténtalo de nuevo, o envía el clip a otra app.',
  'Send the clip again': 'Enviar el clip de nuevo',
  'Add': 'Agregar',
  'Added': 'Agregado',
  'Each account can have one of each. To add another, use another account.':
      'Cada cuenta puede tener uno de cada tipo. Para agregar otro, usa otra cuenta.',
  '· Reminder channels use no post credits':
      '· Los canales de recordatorio no usan créditos',
  // First comment and note to self (reminder channels, 2026-12-17).
  'For reminder channels':
      'Para canales de recordatorio',
  'First comment':
      'Primer comentario',
  'Optional, for example a price, a contact or a shop link':
      'Opcional, por ejemplo un precio, un contacto o el enlace de tu tienda',
  'After you post, you can copy this comment and paste it under your post.':
      'Después de publicar, puedes copiar este comentario y pegarlo debajo de tu publicación.',
  'Note to self':
      'Nota para ti',
  'Optional, for example which song to use or what text to put on the clip':
      'Opcional, por ejemplo qué canción usar o qué texto poner en el clip',
  'Only you see this note. It is never posted.':
      'Solo tú ves esta nota. Nunca se publica.',
  'Your note':
      'Tu nota',
  'Copy first comment':
      'Copiar primer comentario',
  'Once it is posted, paste this comment under your post.':
      'Cuando esté publicado, pega este comentario debajo de tu publicación.',
  // Automatic first comments on Instagram professional and Facebook Pages (2026-12-17).
  'PostDee posts this comment for you right after the post goes up.':
      'PostDee publica este comentario por ti justo después de que se publique la publicación.',
  'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.':
      'En los canales automáticos, PostDee lo publica por ti. En los canales de recordatorio, cópialo y pégalo tú después de publicar.',
  'Automatic first comments are not available for this account yet. Remove the first comment and try again.':
      'Los primeros comentarios automáticos aún no están disponibles para esta cuenta. Quita el primer comentario e inténtalo de nuevo.',
  // Automatic first comments on TikTok, YouTube and Threads (2026-12-17).
  'A first comment for TikTok can be at most 150 characters.':
      'Un primer comentario para TikTok puede tener como máximo 150 caracteres.',
  'A first comment for Threads can be at most 500 characters.':
      'Un primer comentario para Threads puede tener como máximo 500 caracteres.',
  'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.':
      'En TikTok, el comentario aparece cuando TikTok termina de revisar el clip, lo que puede tardar de minutos a horas.',
  // First comment results on the post (checks and TikTok pin, 2026-12-18).
  'First comment is up':
      'El primer comentario ya está publicado',
  'First comment is up and pinned':
      'El primer comentario está publicado y fijado',
  'Waiting for the first comment to go up':
      'Esperando a que se publique el primer comentario',
  'The first comment did not go up. You can copy it and paste it under the post yourself.':
      'El primer comentario no se publicó. Puedes copiarlo y pegarlo tú debajo de la publicación.',
  'The first comment is up, but it could not be pinned.':
      'El primer comentario está publicado, pero no se pudo fijar.',
  'We could not find the first comment under the post. If it is missing, you can copy it and paste it yourself.':
      'No encontramos el primer comentario debajo de la publicación. Si falta, puedes copiarlo y pegarlo tú.',
};

const remindersPortugueseUiTranslations = <String, String>{
  'Reminder channels are not available right now. Please try again later.':
      'Os canais de lembrete não estão disponíveis agora. Tente de novo mais tarde.',
  'Reminder channels must be posted separately from automatic channels. Choose channels of one kind only.':
      'Os canais de lembrete são publicados separados dos canais automáticos. Escolha canais de um só tipo.',
  'Update PostDee to post to reminder channels.':
      'Atualize o PostDee para publicar em canais de lembrete.',
  'This account already has this kind of channel. Remove it first, or add it to another account.':
      'Esta conta já tem um canal deste tipo. Remova primeiro ou adicione em outra conta.',
  'Use a name of 1 to 60 characters.': 'Use um nome de 1 a 60 caracteres.',
  'This reminder channel is gone. Refresh and try again.':
      'Este canal de lembrete não existe mais. Atualize e tente de novo.',
  'This post could not be found.': 'Não encontramos esta publicação.',
  "It isn't time for this post yet. Wait for the reminder.":
      'Ainda não é hora desta publicação. Aguarde o lembrete.',
  'This post already has a result. See the latest one above.':
      'Esta publicação já tem um resultado. Veja o mais recente acima.',
  "Instagram personal accounts can't post automatically":
      'Contas pessoais do Instagram não publicam automaticamente',
  "Personal profiles can't post automatically":
      'Perfis pessoais não publicam automaticamente',
  "Facebook groups can't post automatically":
      'Grupos do Facebook não publicam automaticamente',
  'PostDee can remind you when it is time to post and hand the clip and caption to the {app} app. You post it there yourself.':
      'O PostDee pode avisar quando for hora de publicar e passar o clipe e a legenda para o app do {app}. Você mesmo publica lá.',
  'Works on every plan. When it is time, open the PostDee app on an Android phone.':
      'Funciona em todos os planos. Na hora, abra o app PostDee em um celular Android.',
  'Use reminders to post': 'Usar lembretes para publicar',
  'Switch to a professional account instead':
      'Mudar para uma conta profissional',
  "Can't post automatically. Reminders to post work.":
      'Não publica automaticamente. Lembretes para publicar funcionam.',
  'Reminder channel added. PostDee will remind you when it is time to post.':
      'Canal de lembrete adicionado. O PostDee vai avisar quando for hora de publicar.',
  'Remove reminder channel {name}?': 'Remover o canal de lembrete {name}?',
  'Posts still waiting for a reminder on this channel will not be reminded, and their credit comes back. Posts you already made stay as they are.':
      'As publicações que ainda esperam um lembrete neste canal não serão lembradas, e o crédito delas volta. O que você já publicou continua igual.',
  'Remove': 'Remover',
  'Could not remove the channel. Please try again.':
      'Não foi possível remover o canal. Tente de novo.',
  'Notifications are off. Turn them on in phone settings to get reminders.':
      'As notificações estão desativadas. Ative nas configurações do celular para receber lembretes.',
  'Reminder': 'Lembrete',
  'Enter a name first.': 'Digite um nome primeiro.',
  '{kind} is already in this account. Each account can have one of each. To add another, use another account.':
      '{kind} já está nesta conta. Cada conta pode ter um de cada tipo. Para adicionar outro, use outra conta.',
  'This account is over your plan, so no channel can be added. Choose another account or upgrade.':
      'Esta conta passou do seu plano, então não dá para adicionar canais. Escolha outra conta ou faça upgrade.',
  'Could not save. Please try again.': 'Não foi possível salvar. Tente de novo.',
  'Rename reminder channel': 'Renomear canal de lembrete',
  'Name your reminder channel': 'Dê um nome ao seu canal de lembrete',
  'Only PostDee shows this name. No sign-in needed.':
      'Este nome aparece só no PostDee. Não precisa entrar na conta.',
  'Channel name': 'Nome do canal',
  "Confirm you didn't post?": 'Confirmar que você não publicou?',
  "PostDee will record that this post didn't go up on {app}. You can't change this later, and the credit used does not come back.":
      'O PostDee vai registrar que esta publicação não foi para o {app}. Não dá para mudar depois, e o crédito usado não volta.',
  "Yes, I didn't post": 'Sim, não publiquei',
  'Saved: you posted it.': 'Salvo: você publicou.',
  "Saved: you didn't post it.": 'Salvo: você não publicou.',
  'Post your reminder': 'Publique seu lembrete',
  'Loading': 'Carregando',
  "PostDee can't post to these channels automatically. Send the clip and caption to the app, post it yourself, then come back and tell PostDee.":
      'O PostDee não consegue publicar nesses canais automaticamente. Envie o clipe e a legenda para o app, publique você mesmo e depois volte para avisar o PostDee.',
  'Open the PostDee app on an Android phone to post. The clip and caption are waiting there.':
      'Abra o app PostDee em um celular Android para publicar. O clipe e a legenda estão esperando lá.',
  'This post has no reminder channels.':
      'Esta publicação não tem canais de lembrete.',
  'PostDee will remind you when it is time to post.':
      'O PostDee vai avisar quando for hora de publicar.',
  'PostDee will remind you at {time}.': 'O PostDee vai avisar em {time}.',
  'You posted it.': 'Você publicou.',
  'You posted it on {time}.': 'Você publicou em {time}.',
  'Answer by {time}.': 'Responda até {time}.',
  'PostDee no longer keeps this clip. Copy the caption and post the clip from your phone.':
      'O PostDee não guarda mais este clipe. Copie a legenda e publique o clipe do seu celular.',
  'Copy caption and open {app}': 'Copiar legenda e abrir o {app}',
  'Open {app} again': 'Abrir o {app} de novo',
  'Could not get the clip. Check your internet and try again.':
      'Não foi possível obter o clipe. Verifique sua internet e tente de novo.',
  'Did you post it on {app}?': 'Você publicou no {app}?',
  'I posted it': 'Já publiquei',
  "I didn't post": 'Não publiquei',
  'The clip is in {app}.': 'O clipe já está no {app}.',
  'The clip is saved to your gallery. In {app}, pick the newest clip from your gallery.':
      'O clipe foi salvo na sua galeria. No {app}, escolha o clipe mais recente da galeria.',
  'Choose {app} from the list of apps.': 'Escolha o {app} na lista de apps.',
  'The caption is copied. Paste it in the caption box, then post.':
      'A legenda já foi copiada. Cole no campo de legenda e publique.',
  'Copy the caption above, paste it in the caption box, then post.':
      'Copie a legenda acima, cole no campo de legenda e publique.',
  'Then come back and tap "I posted it".':
      'Depois volte e toque em "Já publiquei".',
  "Couldn't send the clip to an app. Try again, or copy the caption and post it yourself.":
      'Não foi possível enviar o clipe para um app. Tente de novo, ou copie a legenda e publique você mesmo.',
  '1 post is waiting for you to post': '1 publicação espera você publicar',
  '{count} posts are waiting for you to post':
      '{count} publicações esperam você publicar',
  'Tap to send the clip and caption to the app, then post it yourself.':
      'Toque para enviar o clipe e a legenda para o app e publique você mesmo.',
  'Waiting for you to post': 'Esperando você publicar',
  'Reminder scheduled': 'Lembrete agendado',
  'It is time to post to the reminder channels. Open to send the clip and caption to the app, then post it yourself.':
      'É hora de publicar nos canais de lembrete. Abra para enviar o clipe e a legenda para o app e publique você mesmo.',
  'PostDee will remind you when it is time to post to the reminder channels.':
      'O PostDee vai avisar quando for hora de publicar nos canais de lembrete.',
  'See caption and how to post': 'Ver legenda e como publicar',
  'Instagram personal account': 'Conta pessoal do Instagram',
  'Facebook profile': 'Perfil do Facebook',
  'Facebook group': 'Grupo do Facebook',
  'You posted': 'Você publicou',
  'Not posted': 'Não publicado',
  'Time ran out': 'O tempo acabou',
  'Reminder not sent': 'Lembrete não enviado',
  'You said you did not post it.': 'Você disse que não publicou.',
  'No answer within 7 days of the reminder.':
      'Sem resposta nos 7 dias depois do lembrete.',
  'This reminder channel was removed before its time, so no reminder was sent.':
      'Este canal de lembrete foi removido antes da hora, então nenhum lembrete foi enviado.',
  'PostDee could not send the reminder.': 'O PostDee não conseguiu enviar o lembrete.',
  'Reminder pending': 'Lembrete pendente',
  'Posted to some': 'Publicado em alguns',
  'Reminds you to post': 'Lembra você de publicar',
  'PostDee reminds you when it is time, then you post it in the app yourself.':
      'O PostDee avisa na hora e você mesmo publica no app.',
  'Reminds you to post. When it is time, open the PostDee app on an Android phone to post.':
      'Lembra você de publicar. Na hora, abra o app PostDee em um celular Android para publicar.',
  'On the free plan, use reminders to post. Automatic posting needs a paid plan.':
      'No plano grátis, use lembretes para publicar. Publicar automaticamente exige um plano pago.',
  'Needs a paid plan. Tap to see plans.':
      'Exige um plano pago. Toque para ver os planos.',
  'Automatic posting needs a paid plan. See plans':
      'Publicar automaticamente exige um plano pago. Ver planos',
  'Automatic posting needs a paid plan. Reminders to post are free.':
      'Publicar automaticamente exige um plano pago. Os lembretes para publicar são grátis.',
  'PostDee will remind you when it is time. Then you post it in the {app} app yourself.':
      'O PostDee vai avisar quando for a hora. Depois, publique você mesmo no app do {app}.',
  'Ready for you to post': 'Pronto para você publicar',
  'PostDee will remind you to post to {count} channel.':
      'O PostDee vai lembrar você de publicar em {count} canal.',
  'PostDee will remind you to post to {count} channels.':
      'O PostDee vai lembrar você de publicar em {count} canais.',
  'Send the clip and caption to the app, then post it yourself.':
      'Envie o clipe e a legenda para o app e publique você mesmo.',
  'Will remind you on {when}': 'Vai avisar em {when}',
  'PostDee will remind you to post to {apps} yourself when it is time.':
      'O PostDee vai lembrar você de publicar em {apps} na hora certa.',
  'PostDee is getting your post ready. One moment.':
      'O PostDee está preparando sua publicação. Só um momento.',
  "PostDee will record that this post didn't go up on {app}. You can't change this later.":
      'O PostDee vai registrar que esta publicação não foi para o {app}. Não dá para mudar depois.',
  "{app} isn't on this phone. Install {app} and try again, or send the clip to another app.":
      'O {app} não está neste celular. Instale o {app} e tente de novo, ou envie o clipe para outro app.',
  'Send the clip again': 'Enviar o clipe de novo',
  'Add': 'Adicionar',
  'Added': 'Adicionado',
  'Each account can have one of each. To add another, use another account.':
      'Cada conta pode ter um de cada tipo. Para adicionar outro, use outra conta.',
  '· Reminder channels use no post credits':
      '· Canais de lembrete não usam créditos',
  // First comment and note to self (reminder channels, 2026-12-17).
  'For reminder channels':
      'Para canais de lembrete',
  'First comment':
      'Primeiro comentário',
  'Optional, for example a price, a contact or a shop link':
      'Opcional, por exemplo um preço, um contato ou o link da sua loja',
  'After you post, you can copy this comment and paste it under your post.':
      'Depois de publicar, você pode copiar este comentário e colar abaixo da sua publicação.',
  'Note to self':
      'Nota para você',
  'Optional, for example which song to use or what text to put on the clip':
      'Opcional, por exemplo qual música usar ou que texto colocar no clipe',
  'Only you see this note. It is never posted.':
      'Só você vê esta nota. Ela nunca é publicada.',
  'Your note':
      'Sua nota',
  'Copy first comment':
      'Copiar primeiro comentário',
  'Once it is posted, paste this comment under your post.':
      'Quando estiver publicado, cole este comentário abaixo da sua publicação.',
  // Automatic first comments on Instagram professional and Facebook Pages (2026-12-17).
  'PostDee posts this comment for you right after the post goes up.':
      'O PostDee publica este comentário por você logo depois que a publicação entrar no ar.',
  'PostDee posts it for you on automatic channels. On reminder channels, copy and paste it yourself after posting.':
      'Nos canais automáticos, o PostDee publica por você. Nos canais de lembrete, copie e cole você mesmo depois de publicar.',
  'Automatic first comments are not available for this account yet. Remove the first comment and try again.':
      'Os primeiros comentários automáticos ainda não estão disponíveis para esta conta. Remova o primeiro comentário e tente de novo.',
  // Automatic first comments on TikTok, YouTube and Threads (2026-12-17).
  'A first comment for TikTok can be at most 150 characters.':
      'Um primeiro comentário para o TikTok pode ter no máximo 150 caracteres.',
  'A first comment for Threads can be at most 500 characters.':
      'Um primeiro comentário para o Threads pode ter no máximo 500 caracteres.',
  'On TikTok the comment appears once TikTok has finished checking the clip, which can take from minutes to hours.':
      'No TikTok, o comentário aparece quando o TikTok termina de verificar o clipe, o que pode levar de minutos a horas.',
  // First comment results on the post (checks and TikTok pin, 2026-12-18).
  'First comment is up':
      'O primeiro comentário já foi publicado',
  'First comment is up and pinned':
      'O primeiro comentário foi publicado e fixado',
  'Waiting for the first comment to go up':
      'Aguardando a publicação do primeiro comentário',
  'The first comment did not go up. You can copy it and paste it under the post yourself.':
      'O primeiro comentário não foi publicado. Você pode copiá-lo e colar embaixo da publicação.',
  'The first comment is up, but it could not be pinned.':
      'O primeiro comentário foi publicado, mas não foi possível fixá-lo.',
  'We could not find the first comment under the post. If it is missing, you can copy it and paste it yourself.':
      'Não encontramos o primeiro comentário embaixo da publicação. Se estiver faltando, você pode copiá-lo e colar.',
};
