import '../../core/localization/postdee_ui_languages.dart';

/// Translations of the in-app legal summaries, per interface language
/// (canonical codes), keyed by the document's English title. Thai and English
/// keep their original document content, and a language without an entry
/// shows English; see `docs/ADDING_A_UI_LANGUAGE.md`.
const Map<String, Map<String, String>> postDeeLegalBodiesByLanguage = {
  'vi': {
    'Privacy policy': _privacyVietnamese,
    'Terms of service': _termsVietnamese,
  },
  'tl': {
    'Privacy policy': _privacyFilipino,
    'Terms of service': _termsFilipino,
  },
  'ja': {
    'Privacy policy': _privacyJapanese,
    'Terms of service': _termsJapanese,
  },
};

/// Unknown documents and Thai/English are deliberately left to their original
/// document content.
String? postDeeLegalBody(String englishTitle, String languageCode) =>
    postDeeLegalBodiesByLanguage[postDeeCanonicalLanguageCode(languageCode)]
        ?[englishTitle];

const _privacyVietnamese =
    '''Bản tóm tắt chính sách này giải thích PostDee sử dụng thông tin gì, vì sao và ai nhận được thông tin khi bạn chọn video, viết chú thích bằng AI, kết nối tài khoản mạng xã hội, đăng hoặc lên lịch bài đăng, liên hệ đội ngũ hỗ trợ và quản lý gói dịch vụ.

Thông tin chúng tôi thu thập
- Tài khoản và địa chỉ email bạn dùng để đăng nhập qua dịch vụ đăng nhập của Google: mã người dùng, tên hiển thị, ảnh hồ sơ và trạng thái xác minh của địa chỉ email và số điện thoại. Số điện thoại và mã dùng một lần được dịch vụ đăng nhập của Google xử lý.
- Thời điểm bạn xác nhận mình đáp ứng yêu cầu về độ tuổi. Chúng tôi không thu thập ngày sinh của bạn.
- Video và chú thích bạn tải lên để đăng hoặc lên lịch, bao gồm âm thanh hoặc khung hình trích từ video, hashtag, mẫu văn bản, ảnh bìa và cài đặt hình mờ.
- Thông tin bài đăng: nền tảng và chế độ gửi bạn chọn, ngày giờ, trạng thái hàng đợi và kết quả thành công hoặc lỗi.
- Tài khoản mạng xã hội đã kết nối: nền tảng, tên hiển thị, mã tài khoản và mã kết nối do nhà cung cấp kết nối mạng xã hội bên ngoài cấp. PostDee không lưu mật khẩu tài khoản mạng xã hội. Bao gồm cả bộ tài khoản mà mỗi tài khoản thuộc về và tên bạn đặt cho các bộ.
- Gói dịch vụ và giao dịch mua: gói, trạng thái thành viên, ngày kết thúc kỳ và sự kiện mua từ App Store hoặc Google Play, cùng lượt đăng và tín dụng chú thích AI bạn sử dụng. PostDee không trực tiếp nhận thông tin thẻ thanh toán.
- Tin nhắn, nhãn dán và hình ảnh bạn gửi trong cuộc trò chuyện hỗ trợ (dữ liệu ẩn trong ảnh, như vị trí GPS, được xóa trước khi lưu), câu trả lời của đội ngũ và trạng thái cuộc trò chuyện, cùng mã thông báo, nền tảng thiết bị và ngôn ngữ ứng dụng khi bạn cho phép nhận thông báo.
- Dữ liệu đo lường việc sử dụng và báo cáo lỗi, như đăng nhập, chọn video, kết quả đăng và lỗi ứng dụng. Các sự kiện do ứng dụng tự định nghĩa không bao gồm nội dung video, chú thích hoặc địa chỉ email. Khi dịch vụ của Google được bật trong ứng dụng, chức năng này chạy tự động và hiện chưa có công tắc riêng trong ứng dụng để tắt.
- Phong cách viết chú thích AI: lựa chọn giọng điệu, độ dài và emoji, cùng tối đa 3 chú thích mẫu cho mỗi bộ tài khoản và ngôn ngữ chú thích, được ghi nhớ từ các chú thích AI bạn sửa hoặc do bạn tự thêm. Chúng được lưu cùng tài khoản PostDee để dùng trên mọi điện thoại. Ứng dụng xóa hashtag, liên kết, địa chỉ email và số điện thoại trước khi lưu, gửi các ví dụ đến nhà cung cấp AI bên ngoài cùng yêu cầu tạo chú thích khi bật ghi nhớ, cho phép bạn xóa chúng trên màn hình phong cách viết, và xóa chúng khi bạn xóa tài khoản. Ứng dụng cũng đếm mức độ bạn sửa chú thích AI mà không gửi nội dung chú thích.
- Địa chỉ IP và thông tin yêu cầu cần thiết để giới hạn tần suất yêu cầu, bảo mật và khắc phục sự cố.

Bản nháp trên thiết bị này
- Khi bạn lưu bản nháp, ứng dụng sao chép video, ảnh bìa và thông tin bản nháp vào vùng lưu trữ riêng, tách biệt theo từng tài khoản đã đăng nhập.
- Lưu bản nháp không tải lên máy chủ PostDee, không gửi đến nền tảng, không thêm vào hàng đợi và không dùng lượt đăng.
- Bản nháp không đồng bộ giữa các thiết bị, nhưng có thể nằm trong bản sao lưu của hệ điều hành tùy cài đặt: trên iOS có thể được sao lưu cùng thiết bị hoặc iCloud, còn ứng dụng Android đã tắt sao lưu dữ liệu ứng dụng.
- Ứng dụng lưu ảnh xem trước nhỏ của bài đăng và bản nháp (tạo từ ảnh bìa hoặc một khung hình của clip) trong bộ nhớ của ứng dụng trên thiết bị này, tách theo tài khoản, để danh sách hiển thị ngay mà không phải tải lại clip. Ảnh trên thiết bị này theo cùng quy tắc sao lưu như bản nháp và bị xóa khi bạn xóa tài khoản trong ứng dụng. Khi bạn xác nhận đăng, ứng dụng cũng tải lên một ảnh xem trước nhỏ của bài đăng đó (khoảng 288x512 điểm ảnh) để lưu cùng bài đăng; xem phần Lưu giữ và xóa dữ liệu. Ảnh của bản nháp không được gửi đi đâu.
- Ứng dụng cố gắng xóa bản nháp sau khi API nhận bài đăng vào hàng đợi. Nếu một bước thất bại trước khi bài đăng được nhận vào hàng đợi, bản nháp được giữ lại. Nếu không xóa được tệp, ứng dụng sẽ cảnh báo rằng tệp có thể vẫn còn trên thiết bị.
- Gửi bản nháp đến TikTok hoặc lưu bản nháp trên Trang Facebook không phải là lưu bản nháp trong thiết bị. Sau khi bạn xác nhận, video được tải lên, đưa vào hàng đợi, tính vào hạn mức và gửi theo yêu cầu của bạn.

Cách chúng tôi sử dụng dữ liệu
- Để bạn đăng nhập, kiểm tra quyền lợi gói dịch vụ và ngăn truy cập trái phép.
- Để tải video lên, đăng và lên lịch bài đăng đến các nền tảng bạn chọn, theo dõi và thông báo kết quả gửi.
- Để viết chú thích bằng AI từ clip bạn chọn và hiển thị mẫu văn bản, lịch, hạn mức cùng trạng thái gửi.
- Để trả lời câu hỏi trong cuộc trò chuyện hỗ trợ, hiển thị thông báo tình trạng dịch vụ và xử lý giao dịch mua, khôi phục quyền lợi, gia hạn hoặc hủy gói.
- Để đo độ ổn định của ứng dụng, phát hiện lỗi, giới hạn tần suất yêu cầu, bảo vệ dịch vụ và xử lý yêu cầu xóa tài khoản.

AI và các nhà cung cấp bên ngoài
- Khi bạn dùng trợ lý chú thích AI, âm thanh từ clip và khung hình trích từ clip được gửi đến nhà cung cấp AI bên ngoài, bao gồm Google, để giúp viết chú thích, hashtag và câu mở đầu. Trong chế độ Smart, khi được bật, video xem trước của clip cũng có thể được gửi đi.
- Âm thanh từ clip có thể được gửi đến nhà cung cấp chuyển giọng nói thành văn bản bên ngoài như một phương án dự phòng để viết chú thích.
- Trợ lý trò chuyện tự động được tắt theo mặc định. Nếu đội ngũ bật chức năng này, tối đa 20 tin nhắn hỗ trợ gần nhất, gói dịch vụ, trạng thái của 5 bài đăng gần nhất và các thông báo dịch vụ đang có hiệu lực có thể được gửi đến nhà cung cấp AI bên ngoài để soạn câu trả lời. Địa chỉ email, số điện thoại theo định dạng Thái Lan và chuỗi số dài trong tin nhắn được thay thế trước khi gửi, nhưng các nội dung khác bạn nhập được gửi nguyên văn. Hình ảnh trong cuộc trò chuyện không được gửi đến nhà cung cấp này.
- Kết quả AI có thể sai, thiếu hoặc không phù hợp với ngữ cảnh. Luôn kiểm tra trước khi sử dụng hoặc đăng.

Ai nhận dữ liệu của bạn
- Google: đăng nhập, đo lường việc sử dụng, báo cáo lỗi và thông báo. Nhà cung cấp báo cáo lỗi bên ngoài, khi được bật, chỉ nhận báo cáo lỗi kỹ thuật đã lọc, không bao gồm thông tin nhận dạng hoặc ảnh chụp màn hình.
- Nhà cung cấp máy chủ và cơ sở dữ liệu tại Singapore, cùng nhà cung cấp lưu trữ tệp đám mây cho video đã tải lên. Các nhà cung cấp khác có thể xử lý dữ liệu tại những quốc gia khác và lưu giữ theo điều khoản riêng. Bạn có thể yêu cầu danh sách nhà cung cấp hiện tại qua postdee.support@gmail.com.
- Nhà cung cấp kết nối mạng xã hội bên ngoài nhận video, chú thích, ảnh bìa, thời gian đăng và cài đặt từng nền tảng để gửi đến tài khoản TikTok, YouTube, Instagram hoặc Facebook bạn chọn.
- Nhà cung cấp quản lý thành viên và giao dịch mua, App Store và Google Play để xử lý giao dịch mua và khôi phục quyền lợi.
- Chúng tôi không bán thông tin cá nhân cho bên thứ ba, nhưng có thể tiết lộ dữ liệu khi cần tuân thủ pháp luật hoặc yêu cầu hợp pháp, ngăn thiệt hại hoặc thực thi điều khoản dịch vụ.

Lưu giữ và xóa dữ liệu
- Dữ liệu tài khoản, bài đăng, kết nối, gói và hạn mức được lưu khi tài khoản còn hoạt động hoặc trong thời gian dịch vụ cần. Tin nhắn hỗ trợ được lưu khi tài khoản còn hoạt động và bị xóa cùng tài khoản. Hình ảnh trong cuộc trò chuyện hỗ trợ bị xóa sau 30 ngày kể từ khi gửi, hoặc khi tài khoản bị xóa.
- Video và ảnh bìa đã tải lên được lưu tại nhà cung cấp lưu trữ tệp đám mây để dùng cho AI và đăng bài. Tệp video và ảnh bìa của bài đăng được tự động xóa khoảng 7 ngày sau khi bài đăng hoàn tất, dù thành công, thành công một phần hay thất bại. Thông tin bài đăng như chú thích và kết quả gửi vẫn được lưu như mô tả ở trên.
- Các tệp đã tải lên nhưng không bài đăng nào dùng (ví dụ video chưa từng được gửi thành bài đăng, hoặc tệp tải lên để viết chú thích bằng AI) được tự động xóa chậm nhất khoảng 8 ngày sau khi tải lên xong.
- Một ảnh xem trước nhỏ của mỗi bài đăng (khoảng 288x512 điểm ảnh) được lưu tại cùng nhà cung cấp lưu trữ tệp đám mây, để bài đăng vẫn hiển thị hình trên mọi thiết bị sau khi video và ảnh bìa bị xóa. Ảnh này chỉ hiển thị trong ứng dụng, không bao giờ được gửi đến các nền tảng mạng xã hội và được lưu cho đến khi tài khoản bị xóa.
- Chức năng xóa tài khoản phía dịch vụ tạm thời bị tắt cho đến khi vượt qua kiểm thử với các dịch vụ thực tế. Khi được bật và việc xóa thành công, bài đăng trong hàng đợi bị hủy, kết nối mạng xã hội bị gỡ, video và bản ghi cơ sở dữ liệu của bạn bị xóa, sau đó tài khoản đăng nhập được xóa cuối cùng.
- Sau khi xóa tài khoản, mã tài khoản nội bộ và thời điểm xác nhận xóa được giữ làm hồ sơ. Nếu đội ngũ xóa tài khoản theo yêu cầu qua email, người thực hiện, lý do và kết quả cũng được lưu. Hồ sơ này không chứa địa chỉ email, tên hoặc nội dung của bạn.
- Xóa tài khoản không hủy đăng ký App Store hoặc Google Play. Bạn cần quản lý đăng ký riêng trong cửa hàng.

Quyền của bạn
- Bạn có thể chọn cho phép ứng dụng truy cập thư viện ảnh và gửi thông báo, sửa bản nháp hồ sơ trong ứng dụng và ngắt kết nối các tài khoản mạng xã hội được hỗ trợ.
- Gửi yêu cầu truy cập, chỉnh sửa dữ liệu cá nhân hoặc yêu cầu khác liên quan đến dữ liệu qua postdee.support@gmail.com. Hiện ứng dụng chưa có quy trình riêng để thực hiện các yêu cầu này.
- Khi chức năng xóa phía dịch vụ được bật, bạn có thể xóa tài khoản từ trang Tài khoản để xóa dữ liệu do dịch vụ lưu giữ, có thể cần đăng nhập lại, hoặc yêu cầu xóa mà không cần ứng dụng qua postdee.support@gmail.com. Việc này có thể không xóa tệp chỉ lưu trên thiết bị hoặc bản sao lưu, nên bạn cần xóa bản nháp hoặc dữ liệu ứng dụng riêng.
- Bạn có thể xóa từng bản nháp từ trang bản nháp và xóa dữ liệu trên thiết bị bằng cách xóa dữ liệu ứng dụng hoặc gỡ ứng dụng.
- Không hệ thống nào bảo đảm an toàn tuyệt đối. Nếu nghi ngờ tài khoản bị truy cập trái phép, hãy báo cho chúng tôi qua postdee.support@gmail.com.
- Bạn có thể khiếu nại với Văn phòng Ủy ban Bảo vệ Dữ liệu Cá nhân (PDPC) tại Thái Lan hoặc cơ quan bảo vệ dữ liệu tại quốc gia bạn sinh sống.

Độ tuổi và quốc gia
- PostDee chỉ dành cho người đã đủ tuổi thành niên theo pháp luật quốc gia nơi cư trú và ít nhất 18 tuổi, tại Thái Lan là 20 tuổi, và chỉ được cung cấp tại Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait, Sri Lanka và Nhật Bản, ở những nơi có thể tải ứng dụng từ App Store hoặc Google Play. Chúng tôi không có ý định thu thập dữ liệu của người chưa thành niên. Nếu phát hiện người chưa thành niên sử dụng dịch vụ, vui lòng báo qua email.

Thay đổi
- Chúng tôi có thể cập nhật chính sách khi tính năng, nhà cung cấp hoặc pháp luật thay đổi và sẽ thông báo hợp lý về những thay đổi quan trọng.

Liên hệ: postdee.support@gmail.com

Bản đầy đủ bằng tiếng Anh: https://postdee.link/privacy/en (có hiệu lực từ ngày 24 tháng 11 năm 2026)''';

const _privacyFilipino =
    '''Ipinapaliwanag ng maikling patakarang ito kung anong impormasyon ang ginagamit ng PostDee, bakit ito ginagamit, at sino ang tumatanggap nito kapag pumipili ka ng video, gumagawa ng caption gamit ang AI, nagkokonekta ng social account, nagpo-post o nagse-schedule, kumokontak sa team, at namamahala ng plan mo.

Ano ang kinokolekta namin
- Ang account at email address na ginagamit mong mag-sign in sa sign-in service ng Google: user ID, display name, profile photo, at kung verified ang email address at numero ng telepono mo. Ang sign-in service ng Google ang humahawak sa numero ng telepono at mga one-time code.
- Ang oras kung kailan mo kinumpirma na pasok ka sa kinakailangang edad. Hindi namin kinokolekta ang petsa ng iyong kapanganakan.
- Mga video at caption na ina-upload mo para i-post o i-schedule, kabilang ang audio o still frame mula sa video, hashtag, template, cover image, at mga setting ng watermark.
- Detalye ng post: mga platform at paraan ng pagpapadalang pinili mo, petsa at oras, status sa pila, at kung nagtagumpay ang post o nagkaroon ng error.
- Mga nakakonektang social account: platform, display name, account ID, at connection ID na ibinigay ng panlabas na provider ng social connection. Hindi nagtatago ang PostDee ng password ng mga social account. Kasama rito ang account set kung saan nakalagay ang bawat account at ang mga pangalang ibinigay mo sa mga set.
- Mga plan at pagbili: plan, status ng membership, petsa ng pagtatapos ng kasalukuyang subscription period, at mga purchase event mula sa App Store o Google Play, pati mga post credit at AI caption credit na ginagamit mo. Hindi direktang tumatanggap ang PostDee ng detalye ng payment card.
- Mga mensahe, sticker, at larawang ipinadala mo sa support chat (binubura muna ang nakatagong data sa larawan, gaya ng lokasyong GPS, bago ito itago), sagot ng team, at status ng pag-uusap, pati notification token, platform ng device, at wika ng app kapag pinapayagan mo ang mga notification.
- Pagsukat ng paggamit at mga error report, gaya ng pag-sign in, pagpili ng video, resulta ng post, at error ng app. Hindi kasama sa mga event na tinutukoy mismo ng app ang nilalaman ng video, caption, o email address. Kapag naka-on ang mga serbisyo ng Google sa app, awtomatiko itong tumatakbo at wala pang hiwalay na switch sa app para i-off ito.
- Estilo ng pagsulat ng AI caption: ang mga pinili mong tono, haba at emoji, at hanggang 3 halimbawang caption bawat account set at wika ng caption, na natutunan mula sa mga AI caption na in-edit mo o idinagdag mo mismo. Naka-save ang mga ito sa iyong PostDee account para magamit sa anumang telepono. Inaalis ng app ang mga hashtag, link, email address at numero ng telepono bago i-save, ipinapadala ang mga halimbawa sa panlabas na AI provider kasama ng mga request sa paggawa ng caption habang naka-on ang pagtanda, puwede mong burahin ang mga ito sa screen ng estilo ng pagsulat, at binubura ang mga ito kapag binura mo ang iyong account. Binibilang din ng app kung gaano mo kalaki in-edit ang mga AI caption, nang hindi ipinapadala ang teksto ng caption.
- IP address at detalye ng request na kailangan sa paglilimita ng dami ng request, seguridad, at pag-aayos ng problema.

Mga draft sa device na ito
- Kapag nag-save ka ng draft, kinokopya ng app ang video, cover image, at detalye ng draft sa sarili nitong storage, na magkahiwalay para sa bawat naka-sign in na account.
- Kapag nag-save ka ng draft, hindi ito ina-upload sa server ng PostDee o ipinapadala sa platform, hindi ito idinaragdag sa pila, at wala itong ginagamit na post quota.
- Hindi nagsi-sync ang mga draft sa ibang device, pero maaaring maisama sa backup ng operating system depende sa mga setting mo: sa iOS, maaaring kasama sa backup ng device o iCloud, samantalang naka-off ang app backup sa Android app.
- Nag-iimbak ang app ng maliliit na preview image ng iyong mga post at draft (mula sa cover o isang frame ng clip) sa sarili nitong storage sa device na ito, hiwalay bawat account, para agad lumabas ang mga ito sa listahan nang hindi na muling nilo-load ang clip. Sumusunod ang mga image sa device na ito sa parehong patakaran sa backup gaya ng mga draft, at binubura kapag binura mo ang iyong account sa app. Kapag kinumpirma mo ang isang post, ina-upload din ng app ang isang maliit na preview image ng post na iyon (mga 288x512 pixel) para itago kasama ng post; tingnan ang Pag-iingat at pagbura ng data. Hindi ipinapadala kahit saan ang mga image ng draft.
- Sinusubukan ng app na burahin ang draft matapos tanggapin ng API ang post sa pila. Kapag may hakbang na hindi nagtagumpay bago tanggapin sa pila ang post, mananatili ang draft. Kapag hindi mabura ang file, babalaan ka ng app na maaaring nasa device pa ito.
- Ang pagpapadala ng draft sa TikTok o pag-save ng draft sa Facebook Page ay hindi lokal na draft. Kapag kinumpirma mo, ina-upload ang video, ipinipila, gumagamit ng quota, at ipinapadala ayon sa utos mo.

Paano namin ginagamit ang data mo
- Para makapag-sign in ka, masuri ang mga benepisyong kasama sa plan mo, at maiwasan ang paggamit nang walang pahintulot.
- Para i-upload ang mga video mo, mag-post at mag-schedule sa mga platform na pinili mo, subaybayan ang mga ito, at ipaalam ang resulta ng pagpapadala.
- Para gumawa ng AI caption mula sa mga clip na pinili mo at ipakita ang mga template, kalendaryo, quota, at status ng pagpapadala.
- Para sagutin ang mga tanong sa support chat, magpakita ng abiso sa status ng serbisyo, at pangasiwaan ang pagbili, pag-restore, pag-renew, at pagkansela.
- Para masukat ang katatagan ng app, matukoy ang mga error, malimitahan ang dami ng request, mapanatiling ligtas ang serbisyo, at maproseso ang mga kahilingang burahin ang account.

AI at mga panlabas na provider
- Kapag ginagamit mo ang AI caption helper, ipinapadala ang audio at mga still frame mula sa clip sa panlabas na AI provider, kabilang ang Google, para makatulong sa paggawa ng caption, hashtag, at pambungad na linya. Sa Smart mode, kapag naka-on ito, maaari ring ipadala ang preview video ng clip.
- Maaaring ipadala ang audio mula sa clip sa panlabas na transcription provider para gawing teksto ang pagsasalita bilang alternatibong paraan ng paggawa ng caption.
- Naka-off bilang default ang awtomatikong chat helper. Kapag ini-on ito ng team, maaaring ipadala sa panlabas na AI provider ang hanggang 20 pinakahuling mensahe mo sa support chat, plan mo, status ng 5 pinakahuling post mo, at mga aktibong abiso ng serbisyo para gumawa ng draft na sagot. Pinapalitan bago ipadala ang email address, numerong pangtelepono sa format ng Thailand, at mahahabang numero sa mga mensahe, pero ang iba pang itinipa mo ay ipinapadala gaya ng pagkakasulat. Hindi ipinapadala sa provider na ito ang mga larawan sa chat.
- Maaaring mali, kulang, o hindi angkop sa konteksto ang resulta ng AI. Palaging suriin bago gamitin o i-publish.

Sino ang tumatanggap ng data mo
- Google: pag-sign in, pagsukat ng paggamit, error report, at notification. Ang panlabas na error reporting provider, kapag naka-on, ay tumatanggap lamang ng mga nasalang teknikal na error report, nang walang detalyeng nakakakilala sa iyo o screenshot.
- Provider ng server at database sa Singapore, at provider ng cloud file storage para sa mga na-upload na video. Maaaring magproseso ng data sa ibang bansa ang ibang provider at magtago nito ayon sa sarili nilang mga tuntunin. Maaari mong hingin ang kasalukuyang listahan ng provider sa postdee.support@gmail.com.
- Tumatanggap ang panlabas na social connection provider ng video, caption, cover, oras ng pag-post, at mga setting ng bawat platform para ipadala sa TikTok, YouTube, Instagram, o Facebook account na pinili mo.
- Provider ng membership at pagbili, App Store, at Google Play para sa mga pagbili at pag-restore.
- Hindi kami nagbebenta ng personal na impormasyon sa mga third party, pero maaari kaming magbahagi ng data kapag kailangan para sumunod sa batas o legal na utos, maiwasan ang pinsala, o ipatupad ang mga tuntunin ng serbisyo.

Pag-iingat at pagbura ng data
- Iniingatan ang data ng account, post, koneksyon, plan, at quota habang aktibo ang account mo o hangga't kailangan ito ng serbisyo. Iniingatan ang mga mensahe sa support chat habang aktibo ang account at binubura kasama nito. Binubura ang mga larawan sa support chat 30 araw matapos ipadala, o kapag binura ang account.
- Nasa provider ng cloud file storage ang mga na-upload na video at cover para sa AI at pag-post. Awtomatikong binubura ang video at cover file ng isang post mga 7 araw matapos makumpleto ang post, nagtagumpay man ito, bahagyang nagtagumpay, o nabigo. Iniingatan pa rin ang mga detalye ng post gaya ng caption at resulta ng pagpapadala ayon sa nasa itaas.
- Awtomatikong binubura ang mga na-upload na file na walang post na gumagamit (halimbawa, isang clip na hindi kailanman naipadala bilang post, o file na in-upload para gumawa ng AI caption) nang hindi lalampas sa mga 8 araw matapos makumpleto ang upload.
- Iniingatan sa parehong provider ng cloud file storage ang isang maliit na preview image ng bawat post (mga 288x512 pixel), para may larawan pa rin ang post sa bawat device matapos mabura ang video at cover nito. Ipinapakita lang ito sa app, hindi kailanman ipinapadala sa mga social platform, at iniingatan hanggang mabura ang account.
- Pansamantalang naka-off ang pagbura ng account sa panig ng serbisyo hanggang pumasa ito sa pagsusuri gamit ang mga totoong serbisyo. Kapag naka-on na at matagumpay ang pagbura, kinakansela ang mga post sa pila, inaalis ang mga social connection, binubura ang mga video at tala sa database mo, at huling binubura ang sign-in account.
- Pagkabura ng account, iniingatan bilang tala ang internal account ID at oras ng pagkumpirma ng pagbura. Kapag team ang nagbura batay sa kahilingan sa email, iniingatan din kung sino ang gumawa, ang dahilan, at resulta. Walang email address, pangalan, o nilalaman mo ang mga talang ito.
- Hindi kinakansela ng pagbura ng account ang App Store o Google Play subscription mo. Pamahalaan ito nang hiwalay sa store.

Mga karapatan mo
- Maaari mong piliin kung maa-access ng app ang photo library at makakapagpadala ng notification, i-edit ang profile draft sa app, at idiskonekta ang mga sinusuportahang social account.
- I-email sa postdee.support@gmail.com ang kahilingang ma-access o maitama ang personal mong data, o iba pang kahilingan tungkol dito. Wala pang proseso sa app para sa mga kahilingang ito.
- Kapag naka-on na ang pagbura sa panig ng serbisyo, maaari mong burahin ang account sa pahina ng Account para burahin ang data na hawak ng serbisyo, at maaaring kailanganing mag-sign in muli, o humiling ng pagbura nang hindi ginagamit ang app sa postdee.support@gmail.com. Maaaring hindi nito mabura ang mga file na nasa device mo lamang o mga backup, kaya dapat hiwalay mong burahin ang mga draft o i-clear ang data ng app.
- Maaari mong burahin ang bawat draft mula sa pahina ng mga draft at alisin ang data sa device sa pamamagitan ng pag-clear ng app data o pag-uninstall ng app.
- Walang system na makakagarantiya ng ganap na seguridad. Kung sa tingin mo ay may nag-access sa account mo nang walang pahintulot, sabihin sa amin sa postdee.support@gmail.com.
- Maaari kang magreklamo sa Office of the Personal Data Protection Committee (PDPC) sa Thailand o sa ahensiya ng proteksyon ng data sa bansang tinitirhan mo.

Edad at mga bansa
- Para lamang ang PostDee sa mga umabot na sa legal na edad ayon sa batas ng bansang tinitirhan nila at hindi bababa sa 18, o 20 sa Thailand, at available lamang ito sa Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait, Sri Lanka at Japan, kung saan nada-download ang app mula sa App Store o Google Play. Hindi namin nilalayong mangolekta ng data mula sa mga menor de edad. Kung may makitang menor de edad na gumagamit ng serbisyo, ipaalam sa amin sa email.

Mga pagbabago
- Maaari naming i-update ang patakarang ito kapag nagbago ang mga feature, provider, o batas, at magbibigay kami ng makatuwirang abiso para sa mahahalagang pagbabago.

Makipag-ugnayan: postdee.support@gmail.com

Buong bersyon sa Ingles: https://postdee.link/privacy/en (may bisa mula 24 Nobyembre 2026)''';

const _termsVietnamese =
    '''Khi sử dụng PostDee, bạn đồng ý với các điều khoản dưới đây và chính sách quyền riêng tư. Nếu không đồng ý, vui lòng không sử dụng dịch vụ.

Ai có thể sử dụng PostDee
- Bạn phải đủ tuổi thành niên theo pháp luật quốc gia nơi cư trú và ít nhất 18 tuổi, tại Thái Lan là 20 tuổi. PostDee không dành cho người chưa thành niên, và ứng dụng sẽ yêu cầu bạn xác nhận điều này trước khi bắt đầu sử dụng.
- Nếu sử dụng PostDee thay mặt cửa hàng, công ty hoặc người khác, bạn xác nhận có thẩm quyền đại diện cho họ.
- PostDee được cung cấp tại Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait, Sri Lanka và Nhật Bản, ở những nơi có thể tải ứng dụng từ App Store hoặc Google Play. Hiện chưa cung cấp tại các quốc gia khác.

Tài khoản và bảo mật
- Cung cấp thông tin chính xác, bảo vệ thiết bị, tài khoản đăng nhập và tài khoản mạng xã hội, không để người khác sử dụng phiên đăng nhập của bạn.
- Chỉ kết nối tài khoản mạng xã hội do bạn kiểm soát bằng cách đăng nhập và cấp quyền trên trang của chính nền tảng đó. PostDee không lưu mật khẩu tài khoản mạng xã hội.
- Một tài khoản mạng xã hội chỉ có thể kết nối với một tài khoản PostDee tại một thời điểm. Nếu thành viên khác kết nối cùng tài khoản và xác nhận chuyển, những bài đăng của bạn còn chờ gửi đến tài khoản đó sẽ bị hủy. Bạn sẽ nhận được thông báo nhưng thông báo không tiết lộ ai đã thực hiện việc chuyển. Nếu bạn không thực hiện việc chuyển, hãy kết nối lại tài khoản tại trang Kết nối kênh.
- Tài khoản mạng xã hội được xếp theo bộ tài khoản, ví dụ "Tài khoản 1" và "Tài khoản 2", mỗi bộ có một tài khoản cho mỗi nền tảng. Mỗi gói có 1 bộ, gói trả phí có thể mua thêm bộ theo tháng, tối đa 10 bộ (khi được mở). Mỗi bài đăng chỉ gửi đến một bộ. Việc đăng lại cùng một clip lên nhiều tài khoản phải tuân theo quy định của từng nền tảng và thuộc trách nhiệm của bạn.
- Báo ngay cho postdee.support@gmail.com nếu nghi ngờ tài khoản bị sử dụng trái phép.

Sử dụng dịch vụ
- Chỉ dùng ứng dụng để đăng nội dung bạn có quyền công bố.
- Tuân thủ pháp luật và chính sách của từng nền tảng mạng xã hội đã kết nối.
- Bạn phải tự chọn kênh và kiểm tra chế độ gửi của từng kênh trước khi xác nhận. Ứng dụng không chọn kênh thay bạn.
- Với TikTok, bạn có thể gửi bản nháp để tiếp tục sửa trong TikTok hoặc, khi PostDee cho phép, đăng trực tiếp theo các tùy chọn đối tượng mới nhất của tài khoản. Khi đăng trực tiếp, bạn chọn đối tượng và việc cho phép bình luận, Duet, Stitch từ các tùy chọn TikTok cung cấp cho tài khoản tại thời điểm đó, cho biết nội dung có mang tính thương mại hay không và phải xác nhận quyền sử dụng nhạc cùng các điều khoản liên quan trước khi gửi. Kết quả đăng có thể cần thời gian trong khi TikTok xử lý bài đăng.
- Với YouTube Shorts, bạn chọn chế độ hiển thị Private, Unlisted hoặc Public và trả lời các câu hỏi về nội dung dành cho trẻ em và hình ảnh hoặc âm thanh do AI tạo trông như thật.
- Instagram đăng lên tài khoản đã kết nối, với tùy chọn chia sẻ lên bảng tin. Với Facebook Page Reels, bạn có thể chọn đăng hoặc lưu làm bản nháp. Nếu chưa xác định được chế độ gửi, đừng xác nhận bài đăng.
- Kết quả phụ thuộc vào tài khoản, việc xét duyệt API và nền tảng đích. PostDee không bảo đảm nền tảng sẽ phê duyệt, hiển thị hoặc giữ nội dung của bạn.
- Bài đăng lên lịch phải có thời gian trong tương lai: Starter cho phép tối đa 14 ngày, Pro tối đa 30 ngày, Business giống Pro. Đặt thời gian mới hoặc đổi lịch sử dụng quyền lợi của gói hiện tại. Bài đăng đã được nhận vào hàng đợi giữ thời gian ban đầu nếu quy định thay đổi hoặc bạn chuyển xuống gói thấp hơn.
- Bài đăng lên lịch có thể bị chậm hoặc thất bại. Kiểm tra trạng thái sau thời gian đã đặt, nhất là bài đăng thương mại hoặc cần đúng hạn.

AI
- Chú thích AI được nhà cung cấp AI bên ngoài viết, bao gồm Google, và có thể dùng nhà cung cấp chuyển giọng nói thành văn bản bên ngoài làm phương án dự phòng. Kết quả AI có thể sai, thiên lệch, thiếu hoặc không phù hợp.
- Bạn phải kiểm tra sự thật, độ chính xác, quyền nội dung và tính phù hợp trước khi đăng, và không được dựa vào kết quả AI như tư vấn chuyên môn khi sai sót có thể gây thiệt hại.

Bản nháp trong thiết bị
- Bản nháp bài đăng chỉ được lưu trong vùng lưu trữ của ứng dụng trên thiết bị. Đây không phải bài đăng trên máy chủ, không đồng bộ giữa thiết bị và không dùng lượt đăng.
- Trên iOS, hệ điều hành có thể sao lưu tệp bản nháp tùy cài đặt; ứng dụng Android đã tắt sao lưu ứng dụng. Xóa tài khoản có thể không xóa bản sao chỉ lưu trên thiết bị hoặc trong bản sao lưu.
- “Bản nháp” trên TikTok hoặc Facebook nghĩa là bài đăng được gửi đến nền tảng để lưu làm bản nháp sau khi bạn xác nhận, nên sẽ được tải lên, đưa vào hàng đợi, dùng hạn mức và gửi đến nhà cung cấp, khác với bản nháp PostDee trong thiết bị.

Gói dịch vụ và thanh toán
- PostDee cung cấp các gói Basic, Starter và Pro. Quyền lợi, hạn mức và giá áp dụng được hiển thị trong ứng dụng hoặc cửa hàng tại thời điểm mua. Business chỉ được cung cấp để mua khi bắt đầu mở bán.
- Giao dịch mua được thực hiện qua Apple App Store hoặc Google Play. PostDee không trực tiếp nhận thông tin thẻ thanh toán.
- Đăng ký có thể tự động gia hạn theo điều khoản của cửa hàng. Bạn có thể quản lý hoặc hủy đăng ký trong cài đặt tài khoản App Store hoặc Google Play.
- Gói trả phí được thanh toán theo tháng. Hiện chưa có gói thanh toán theo năm. Chuyển lên gói cao hơn có hiệu lực ngay; chuyển xuống gói thấp hơn có hiệu lực khi kỳ đã thanh toán kết thúc.
- Nếu số bộ tài khoản bạn được dùng giảm (ví dụ hủy các bộ đã mua thêm), các bộ vượt mức vẫn được kết nối nhưng bị khóa, không bị xóa. Bài đăng đã lên lịch cho bộ bị khóa sẽ không được gửi, và bộ đó dùng lại được khi bạn có đủ bộ.
- Hiện không có thời gian dùng thử miễn phí qua App Store hoặc Google Play.
- Hoàn tiền, thuế, kỳ thanh toán và giao dịch thu phí thất bại tuân theo quy định của cửa hàng và pháp luật áp dụng.
- Xóa tài khoản PostDee không hủy đăng ký trong cửa hàng. Hãy hủy đăng ký trước khi xóa tài khoản nếu không muốn gia hạn.
- Nếu giao dịch mua thành công nhưng gói chưa được cập nhật, dùng khôi phục giao dịch mua hoặc liên hệ hỗ trợ.
- Mỗi gói có thể giới hạn lượt đăng, chú thích AI, lên lịch và số liên kết trên trang cửa hàng. Lượt đăng được tính theo từng nền tảng khi bạn xác nhận bài đăng. Với mọi gói, kể cả gói đăng không giới hạn, mỗi tài khoản đã kết nối đăng được tối đa 15 bài mỗi ngày trên mỗi nền tảng, và TikTok nhận tối đa 5 bản nháp mỗi tài khoản mỗi ngày.

Nội dung và trách nhiệm
- Bạn vẫn sở hữu quyền đối với nội dung tải lên và cho phép dịch vụ tạo bản sao tạm thời, chuyển đổi định dạng và gửi nội dung đến nhà cung cấp AI, nhà cung cấp kết nối mạng xã hội và các nền tảng bạn chọn, chỉ trong phạm vi cần thiết để thực hiện yêu cầu của bạn.
- Bạn xác nhận có quyền sử dụng và đăng nội dung, nội dung không vi phạm bản quyền, nhãn hiệu, quyền riêng tư hoặc quyền của người khác, và đã có sự đồng ý đối với dữ liệu cá nhân của người khác trong nội dung.
- Bạn chịu trách nhiệm về nội dung và hoạt động từ tài khoản trong phạm vi pháp luật cho phép.
- Không dùng ứng dụng để gửi nội dung rác, lừa đảo, quấy rối hoặc hoạt động trái pháp luật; không can thiệp hệ thống, vượt hạn mức hay biện pháp bảo mật, hoặc sử dụng mã thông báo hay kết nối của người khác.
- Trang cửa hàng ở chế độ công khai. Không đưa nội dung hoặc liên kết khiêu dâm, bạo lực, thù ghét, gây hiểu lầm hay trái pháp luật lên trang. Mỗi trang có liên kết "Báo cáo nội dung không phù hợp" và PostDee có thể gỡ ngay trang vi phạm các quy định này.
- Nếu cho rằng nội dung vi phạm bản quyền hoặc quyền sở hữu trí tuệ khác, hãy gửi thông tin về tác phẩm và vị trí nội dung đến postdee.support@gmail.com.

Khả năng cung cấp dịch vụ và xóa tài khoản
- Dịch vụ có thể gặp lỗi, chậm hoặc ngừng hoạt động do thiết bị, mạng và nhà cung cấp bên ngoài. Chúng tôi có thể bảo trì, thay đổi, tạm ngừng hoặc chấm dứt một số tính năng trong khi tôn trọng quyền người tiêu dùng và điều khoản cửa hàng.
- Hệ thống có thể từ chối hoặc giới hạn yêu cầu khi bạn không có quyền lợi, đã dùng hết hạn mức, gửi quá nhiều yêu cầu hoặc không vượt qua kiểm tra danh tính.
- Ứng dụng có chức năng xóa tài khoản, nhưng tạm thời bị tắt cho đến khi vượt qua kiểm thử với các dịch vụ thực tế.
- Không nội dung nào trong các điều khoản này tước bỏ quyền người tiêu dùng hoặc trách nhiệm mà pháp luật không cho phép miễn trừ.

Thay đổi
- Chúng tôi có thể cải thiện dịch vụ và cập nhật điều khoản khi dịch vụ, nhà cung cấp hoặc pháp luật thay đổi. Đối với thay đổi quan trọng, chúng tôi sẽ thông báo trước trong thời gian hợp lý khi pháp luật yêu cầu.

Liên hệ: postdee.support@gmail.com

Bản đầy đủ bằng tiếng Anh: https://postdee.link/terms/en (có hiệu lực từ ngày 24 tháng 11 năm 2026)''';

const _termsFilipino =
    '''Sa paggamit ng PostDee, sumasang-ayon ka sa mga sumusunod na tuntunin at sa patakaran sa privacy. Kung hindi ka sang-ayon, huwag gamitin ang serbisyo.

Sino ang maaaring gumamit ng PostDee
- Dapat umabot ka na sa legal na edad ayon sa batas ng bansang tinitirhan mo at hindi bababa sa 18, o 20 sa Thailand. Hindi bukas ang PostDee sa mga menor de edad, at hihilingin ng app na kumpirmahin mo ito bago ka magsimulang gumamit.
- Kung ginagamit mo ang PostDee para sa tindahan, kumpanya, o ibang tao, kinukumpirma mong may pahintulot kang kumilos para sa kanila.
- Available ang PostDee sa Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait, Sri Lanka at Japan, kung saan nada-download ang app sa App Store o Google Play. Hindi pa ito bukas sa ibang bansa.

Account at seguridad
- Magbigay ng tamang impormasyon, panatilihing ligtas ang device, sign-in account, at mga social account, at huwag hayaang gamitin ng iba ang session mo.
- Ikonekta lamang ang mga social account na kontrolado mo, sa pamamagitan ng pag-sign in at pagbibigay ng pahintulot sa mismong pahina ng platform. Hindi nagtatago ang PostDee ng password ng mga social account.
- Isang PostDee account lamang ang maaaring konektado sa isang social account sa bawat pagkakataon. Kapag ikinonekta ng ibang miyembro ang parehong account at kinumpirma ang paglipat, makakansela ang mga post mo na naghihintay pa lamang ipadala sa account na iyon at aabisuhan ka nang hindi sinasabi kung sino ang naglipat. Kung hindi ikaw ang naglipat, ikonekta itong muli sa pahinang “Ikonekta ang mga channel”.
- Naka-grupo ang mga social account sa mga account set, gaya ng "Account 1" at "Account 2", at bawat set ay may isang account bawat platform. May 1 set ang bawat plan, at puwedeng bumili ng dagdag na set buwan-buwan ang mga bayad na plan, hanggang 10 set lahat (kapag available na). Isang set lang ang pinupuntahan ng bawat post. Ang muling pag-post ng parehong clip sa ilang account ay dapat sumunod sa patakaran ng bawat platform at ikaw ang mananagot dito.
- Ipaalam agad sa postdee.support@gmail.com kung sa tingin mo ay ginamit ang account mo nang walang pahintulot.

Paggamit ng serbisyo
- Gamitin lamang ang app para mag-post ng nilalamang may karapatan kang i-publish.
- Sundin ang batas at mga patakaran ng bawat nakakonektang social platform.
- Ikaw mismo ang dapat pumili ng mga channel at suriin ang paraan ng pagpapadala sa bawat channel bago magkumpirma. Hindi pumipili ng mga channel ang app para sa iyo.
- Para sa TikTok, maaari kang magpadala ng draft para ipagpatuloy ang pag-edit sa TikTok o, kung ginawang available ng PostDee, direktang mag-post gamit ang pinakabagong pagpipilian ng audience para sa account mo. Para sa direktang post, pipiliin mo ang audience at kung papayagan ang comment, Duet, at Stitch mula sa mga opsyong ibinibigay ng TikTok sa account sa oras na iyon, sasabihin kung komersyal na content ito, at dapat kumpirmahin ang mga karapatan sa musika at kaugnay na tuntunin bago ipadala. Maaaring matagalan ang resulta habang pinoproseso ng TikTok ang post.
- Para sa YouTube Shorts, pipili ka ng Private, Unlisted, o Public na visibility at sasagot sa mga tanong tungkol sa content para sa mga bata at mga larawan o audio na gawa ng AI na mukhang totoo.
- Nagpo-post ang Instagram sa nakakonektang account at may opsyong i-share sa feed. Para sa Facebook Page Reels, maaari mong piliing i-publish o i-save bilang draft. Kung hindi pa matukoy ang paraan ng pagpapadala, huwag kumpirmahin ang post.
- Nakadepende ang resulta sa account, pagsusuri ng API, at platform na patutunguhan. Hindi ipinapangako ng PostDee na aaprubahan, ipapakita, o pananatilihin ng platform ang content mo.
- Dapat nasa hinaharap ang oras ng naka-iskedyul na post: hanggang 14 na araw para sa Starter at hanggang 30 araw para sa Pro, at katulad ng Pro ang Business. Ang pagtatakda ng bagong oras o pagbabago ng iskedyul ay batay sa mga benepisyong kasama sa kasalukuyang plan mo. Mananatili ang orihinal na oras ng mga post na natanggap na sa pila kahit magbago ang mga tuntunin o lumipat ka sa mas mababang plan.
- Maaaring maantala o hindi maipadala ang mga naka-iskedyul na post. Suriin ang status matapos ang nakatakdang oras, lalo na para sa komersyal na post o post na kailangang maipadala sa tamang oras.

AI
- Ginagawa ang mga AI caption ng panlabas na AI provider, kabilang ang Google, at maaaring gumamit ng panlabas na transcription provider bilang alternatibo. Maaaring mali, may kinikilingan, kulang, o hindi angkop ang resulta ng AI.
- Dapat mong suriin ang mga katotohanan, katumpakan, mga karapatan sa content, at pagiging angkop bago i-publish. Huwag umasa sa resulta ng AI bilang propesyonal na payo kapag maaaring makapinsala ang pagkakamali.

Mga lokal na draft
- Nasa lokal na storage lamang ng app ang mga draft ng post. Hindi sila mga post sa server, hindi nagsi-sync sa ibang device, at hindi gumagamit ng post credit.
- Sa iOS, maaaring i-back up ng operating system ang mga draft file depende sa mga setting; naka-off ang app backup sa Android app. Maaaring hindi mabura ng pagbura ng account ang mga kopyang nasa device lamang o nasa backup.
- Ang “draft” sa TikTok o Facebook ay nangangahulugang ipinapadala ang post sa platform para itago bilang draft matapos mong kumpirmahin, kaya ina-upload ito, ipinipila, gumagamit ng quota, at ipinapadala sa mga provider, na iba sa lokal na PostDee draft.

Mga plan at pagbabayad
- May Basic, Starter, at Pro plan ang PostDee. Ang mga benepisyo, quota, at presyong nalalapat ay makikita sa app o store sa oras ng pagbili. Magiging available lang bilhin ang Business kapag sinimulan nang ibenta ito.
- Sa Apple App Store o Google Play ginagawa ang mga pagbili. Hindi direktang tumatanggap ang PostDee ng detalye ng payment card.
- Maaaring awtomatikong mag-renew ang subscription ayon sa mga tuntunin ng store. Maaari mong pamahalaan o kanselahin ang subscription sa mga setting ng App Store o Google Play account mo.
- Buwanan ang singil ng mga bayad na plan. Wala pang taunang singil sa ngayon. Agad na nagkakabisa ang paglipat sa mas mataas na plan; ang paglipat sa mas mababang plan ay nagkakabisa kapag natapos ang panahong nabayaran mo na.
- Kapag bumaba ang bilang ng account set na magagamit mo (halimbawa, kinansela mo ang mga set na binili mo), mananatiling konektado pero naka-lock ang mga sobrang set at hindi ito buburahin. Hindi ipapadala ang mga naka-schedule na post para sa naka-lock na set, at magagamit itong muli kapag sapat na ulit ang set mo.
- Kasalukuyang walang libreng trial sa App Store o Google Play.
- Ang refund, buwis, panahon ng pagsingil, at hindi nagtagumpay na singil ay sumusunod sa mga patakaran ng store at sa naaangkop na batas.
- Hindi kinakansela ng pagbura ng PostDee account ang subscription sa store. Kanselahin muna ito bago burahin ang account kung ayaw mong mag-renew.
- Kung matagumpay ang pagbili pero hindi pa na-update ang plan, gamitin ang restore purchases o kumontak sa support.
- Maaaring limitahan ng bawat plan ang post credit, AI caption, pag-schedule, at dami ng link sa pahina ng tindahan. Binibilang ang post credit sa bawat platform kapag kinumpirma mo ang post. Sa bawat plan, kahit walang limitasyon sa pag-post, makakapag-post ang bawat nakakonektang account nang hanggang 15 beses bawat araw sa bawat platform, at hanggang 5 draft bawat account bawat araw lang ang tinatanggap ng TikTok.

Content at pananagutan
- Sa iyo pa rin ang mga karapatan sa content na ina-upload mo, at pinapayagan mo ang serbisyo na gumawa ng pansamantalang kopya, mag-convert ng format, at magpadala ng content sa mga AI provider, provider ng social connection, at mga platform na pinili mo, hanggang sa kailangan lamang para sa utos mo.
- Kinukumpirma mong may karapatan kang gamitin at i-publish ang content, na hindi ito lumalabag sa copyright, trademark, privacy, o mga karapatan ng iba, at may pahintulot ka para sa personal na data ng ibang tao na kasama rito.
- Ikaw ang responsable sa content at aktibidad mula sa account mo, sa loob ng mga hangganang pinapayagan ng batas.
- Huwag gamitin ang app sa spam, scam, panliligalig, o ilegal na gawain, panghimasukan ang system, lampasan ang quota o mga hakbang sa seguridad, o gamitin ang token o koneksyon ng ibang tao.
- Pampubliko ang mga pahina ng tindahan. Huwag maglagay ng sekswal, marahas, mapoot, mapanlinlang o ilegal na nilalaman o link sa mga ito. May link na "Iulat ang hindi angkop na nilalaman" ang bawat pahina, at maaaring agad alisin ng PostDee ang pahinang lumalabag sa mga patakarang ito.
- Kung sa tingin mo ay lumalabag ang anumang content sa copyright o ibang karapatan sa intelektuwal na ari-arian, sabihin sa postdee.support@gmail.com ang detalye ng gawa at kung saan makikita ang content.

Availability at pagbura ng account
- Maaaring magka-error, maantala, o mawalan ng serbisyo dahil sa device, network, at panlabas na provider. Maaari kaming magsagawa ng maintenance, magbago, magsuspinde, o magwakas ng ilang feature habang iginagalang ang mga karapatan ng consumer at tuntunin ng store.
- Maaaring tanggihan o limitahan ng system ang mga request kapag wala kang karapatan sa serbisyo, naubos ang quota mo, masyadong maraming request ang ipinapadala, o hindi pumasa ang pag-verify ng pagkakakilanlan mo.
- May pagbura ng account sa app, pero pansamantala itong naka-off hanggang pumasa sa pagsusuri gamit ang mga totoong serbisyo.
- Walang anuman sa mga tuntuning ito ang nag-aalis ng mga karapatan ng consumer o pananagutang hindi pinapayagan ng batas na alisin.

Mga pagbabago
- Maaari naming pagbutihin ang serbisyo at i-update ang mga tuntuning ito kapag nagbago ang serbisyo, provider, o batas. Para sa mahahalagang pagbabago, magbibigay kami ng makatuwirang paunang abiso kapag hinihingi ng batas.

Makipag-ugnayan: postdee.support@gmail.com

Buong bersyon sa Ingles: https://postdee.link/terms/en (may bisa mula 24 Nobyembre 2026)''';

const _privacyJapanese =
    '''この簡潔なポリシーでは、お客様が動画を選ぶとき、AIでキャプションを作成するとき、SNSアカウントを連携するとき、投稿や予約投稿を行うとき、チームに問い合わせるとき、プランを管理するときに、PostDeeがどのような情報を、なぜ使用し、誰がそれを受け取るのかを説明します。

収集する情報
- Googleのログインサービスを通じてログインに使用するアカウントとメールアドレス：ユーザーID、表示名、プロフィール写真、メールアドレスと電話番号が認証済みかどうか。電話番号とワンタイムコードは、Googleのログインサービスが取り扱います。
- お客様が年齢要件を満たしていることを確認した日時。生年月日は収集しません。
- 投稿または予約投稿のためにアップロードする動画とキャプション（動画から取り出した音声や静止画、ハッシュタグ、テンプレート、カバー画像、透かしの設定を含みます）
- 投稿の詳細：お客様が選択したプラットフォームと配信方法、日時、キューの状態、成功またはエラーの結果
- 連携済みのSNSアカウント：プラットフォーム、アカウントの表示名、アカウントID、外部のSNS連携事業者が発行する連携ID。PostDeeはSNSアカウントのパスワードを保存しません。これには、各アカウントが属するアカウントセットと、お客様がセットに付けた名前も含まれます。
- プランと購入：お客様のプラン、メンバーシップの状態、期間の終了日、App StoreまたはGoogle Playからの購入イベント、さらにお客様が使用した投稿クレジットとAIキャプションクレジット。PostDeeは決済カードの情報を直接受け取りません。
- お客様がサポートチャットで送信したメッセージ、スタンプ、画像（画像に含まれるGPS位置情報などの付加情報は保存前に削除されます）、チームからの返信、会話の状態、さらに通知を許可した場合は通知トークン、デバイスのプラットフォーム、アプリの言語
- 利用状況の計測とエラーレポート（ログイン、動画の選択、投稿結果、アプリのエラーなど）。アプリが独自に定義するイベントには、動画の内容、キャプション、メールアドレスは含まれません。アプリでGoogleのサービスが有効な場合、これは自動的に行われ、現時点ではアプリにこれをオフにする個別のスイッチはありません。
- AIキャプションの文体：トーン、長さ、絵文字の選択、およびアカウントセットとキャプションの言語ごとに最大3件のキャプション例（お客様が編集したAIキャプションから学習したもの、またはお客様が追加したもの）。これらはお客様のPostDeeアカウントに保存されるため、どのスマートフォンでも使用できます。アプリは、保存前にハッシュタグ、リンク、メールアドレス、電話番号を取り除き、記憶機能がオンの間はキャプションのリクエストとともにキャプション例を外部のAI事業者に送信し、文体の画面でキャプション例を削除できるようにし、お客様がアカウントを削除するとキャプション例を削除します。また、アプリはキャプションの本文を送信せずに、お客様がAIキャプションをどの程度編集したかを数えます。
- レート制限、セキュリティ、トラブルシューティングに必要なお客様のIPアドレスとリクエストの詳細

このデバイス上の下書き
- 下書きを保存すると、アプリは動画、カバー画像、下書きの詳細を、ログイン中のアカウントごとに分けて、アプリ自身のストレージにコピーします。
- 下書きを保存しても、PostDeeのサーバーへのアップロード、プラットフォームへの送信、キューへの追加は行われず、投稿枠も一切消費しません。
- 下書きはデバイス間で同期されませんが、設定によってはオペレーティングシステムのバックアップに含まれる場合があります。iOSではデバイスまたはiCloudのバックアップに含まれる場合がありますが、Androidアプリではアプリのバックアップがオフになっています。
- アプリは、投稿と下書きの小さなプレビュー画像（カバーまたはクリップのフレームから作成）を、このデバイス上のアプリのストレージにアカウントごとに分けて保存します。これにより、クリップを再度読み込まなくても一覧にすぐ表示されます。このデバイス上の画像は下書きと同じバックアップのルールに従い、アプリでアカウントを削除すると削除されます。投稿を確定すると、アプリはその投稿の小さなプレビュー画像（約288x512ピクセル）も、投稿とともに保存するためにアップロードします。「データの保持と削除」をご覧ください。下書きの画像はどこにも送信されません。
- アプリは、APIが投稿をキューに受け付けた後に下書きの削除を試みます。投稿がキューに受け付けられる前にいずれかの手順が失敗した場合、下書きは保持されます。ファイルを削除できない場合、アプリはそのファイルがデバイス上に残っている可能性があることを警告します。
- TikTokに下書きを送ることや、Facebookページに下書きを保存することは、ローカルの下書きではありません。お客様が確定すると、動画はアップロードされ、キューに追加され、利用枠を消費し、お客様の指示どおりに送信されます。

データの利用目的
- お客様のログイン、プランの利用権限の確認、不正アクセスの防止のため
- お客様の動画をアップロードし、お客様が選択したプラットフォームへの投稿と予約投稿を行い、それらを追跡して配信結果をお知らせするため
- お客様が選択したクリップからAIでキャプションを作成し、テンプレート、カレンダー、利用枠、配信状況を表示するため
- サポートチャットでのご質問への回答、サービスの状況に関するお知らせの表示、購入、購入の復元、更新、解約の処理のため
- アプリの安定性の測定、エラーの検出、レート制限の適用、サービスの安全の確保、アカウント削除のリクエストの処理のため

AIと外部事業者
- AIキャプション機能を使用すると、キャプション、ハッシュタグ、フックの作成を支援するために、クリップの音声とクリップから取り出した静止画が、Googleを含む外部のAI事業者に送信されます。スマートモードでは、オンになっている場合、クリップのプレビュー動画も送信されることがあります。
- キャプションを作成する予備の方法として、音声をテキストに変換するために、クリップの音声が外部の文字起こし事業者に送信されることがあります。
- 自動チャットヘルパーは初期設定ではオフです。チームがオンにした場合、返信の下書きを作成するために、お客様の直近最大20件のサポートチャットのメッセージ、お客様のプラン、直近5件の投稿の状態、有効なサービスのお知らせが外部のAI事業者に送信されることがあります。メッセージ内のメールアドレス、タイ形式の電話番号、長い数字は送信前に置き換えられますが、それ以外にお客様が入力した内容はそのまま送信されます。画像はこの事業者に送信されません。
- AIの結果は、誤っている、不完全である、または文脈に合わない場合があります。使用または投稿する前に必ず確認してください。

データの提供先
- Google：ログイン、利用状況の計測、エラーレポート、通知。外部のエラーレポート事業者（有効な場合）は、個人を識別できる情報やスクリーンショットを含まない、フィルター処理済みの技術的なエラーレポートのみを受け取ります。
- シンガポールのサーバーおよびデータベース事業者、ならびにアップロードされた動画のためのクラウドファイルストレージ事業者。その他の事業者は、他の国でデータを処理し、各事業者の規約に基づいてデータを保持する場合があります。現在の事業者の一覧は、postdee.support@gmail.comまでお問い合わせください。
- 外部のSNS連携事業者は、お客様が選択したTikTok、YouTube、Instagram、またはFacebookのアカウントに送信するために、動画、キャプション、カバー、投稿日時、プラットフォームごとの設定を受け取ります。
- 購入と購入の復元のための、メンバーシップおよび購入の事業者、App Store、Google Play
- 当社は個人情報を第三者に販売しませんが、法令や適法な命令に従うため、危害を防ぐため、または利用規約を執行するために必要な場合は、データを開示することがあります。

データの保持と削除
- アカウント、投稿、連携、プラン、利用枠のデータは、お客様のアカウントが有効な間、またはサービスに必要な期間保持されます。サポートチャットのメッセージは、お客様のアカウントが有効な間保持され、アカウントとともに削除されます。サポートチャットの画像は、送信から30日後、またはアカウントの削除時に削除されます。
- アップロードされた動画とカバーは、AIと投稿のためにクラウドファイルストレージ事業者に保持されます。投稿の動画とカバーのファイルは、成功、一部成功、失敗のいずれの場合も、投稿の処理が終了してから約7日後に自動的に削除されます。キャプションや配信結果などの投稿の詳細は、上記のとおり保持されます。
- どの投稿にも使われていないアップロード済みファイル（投稿として送信されなかったクリップや、AIキャプション作成のためにアップロードしたファイルなど）は、アップロード完了から遅くとも約8日後に自動的に削除されます。
- 各投稿の小さなプレビュー画像（約288x512ピクセル）は同じクラウドファイルストレージ事業者に保持されるため、動画とカバーが削除された後も、どのデバイスでも投稿に画像が表示されます。この画像はアプリ内でのみ表示され、SNSプラットフォームに送信されることはなく、アカウントが削除されるまで保持されます。
- サービス側でのアカウント削除は、実際のサービスでのテストに合格するまで一時的にオフになっています。オンになった後に削除が成功すると、キュー内の投稿はキャンセルされ、SNSとの連携は解除され、お客様の動画とデータベースの記録は削除され、最後にログイン用のアカウントが削除されます。
- アカウントの削除後、内部のアカウントIDと削除が確定した日時は記録として保持されます。メールでのリクエストに基づいてチームがアカウントを削除した場合は、実施者、理由、結果も保持されます。これらの記録には、お客様のメールアドレス、氏名、コンテンツは含まれません。
- アカウントを削除しても、App StoreまたはGoogle Playのサブスクリプションは解約されません。ストアで別途管理してください。

お客様の権利
- アプリに写真ライブラリへのアクセスと通知の送信を許可するかどうかを選択でき、アプリ内でプロフィールの下書きを編集でき、対応しているSNSアカウントの連携を解除できます。
- 個人データへのアクセスや訂正のリクエスト、または個人データに関するその他のリクエストは、postdee.support@gmail.comまでメールでお送りください。現時点では、これらのリクエストをアプリ内で行う手順はありません。
- サービス側の削除がオンになった場合、「アカウント」ページからアカウントを削除して、サービスが保持するデータを削除できます（再度ログインが必要な場合があります）。また、アプリを使わずにpostdee.support@gmail.comで削除をリクエストすることもできます。これにより、デバイスにのみ保存されたファイルやバックアップ内のコピーは削除されない場合があるため、下書きの削除やアプリのデータの消去を別途行ってください。
- 下書きページから個々の下書きを削除できます。また、アプリのデータを消去するか、アプリをアンインストールすることで、このデバイスに保存されたデータを消去できます。
- 完全なセキュリティを保証できるシステムはありません。第三者が許可なくお客様のアカウントにアクセスしたと思われる場合は、postdee.support@gmail.comまでお知らせください。
- タイの個人情報保護委員会事務局（PDPC）、またはお住まいの国のデータ保護当局に苦情を申し立てることができます。

年齢と対象国
- PostDeeは、お住まいの国の法律に基づき成年に達しており、かつ18歳以上（タイでは20歳以上）の方のみを対象としており、タイ、その他のASEAN加盟国、オーストラリア、ニュージーランド、アラブ首長国連邦、カタール、クウェート、スリランカ、日本で、いずれもApp StoreまたはGoogle Playからアプリをダウンロードできる場合に限りご利用いただけます。当社は未成年者からデータを収集することを意図していません。未成年者がサービスを利用していることに気付いた場合は、メールでお知らせください。

変更
- 機能、事業者、または法律が変わった場合、当社は本ポリシーを更新することがあります。重要な変更については、合理的な方法でお知らせします。

お問い合わせ：postdee.support@gmail.com

ポリシー全文：https://postdee.link/privacy/en（2026年11月24日発効）''';

const _termsJapanese =
    '''PostDeeを利用することにより、お客様は以下の規約およびプライバシーポリシーに同意するものとします。同意されない場合は、サービスを利用しないでください。

PostDeeを利用できる方
- お住まいの国の法律に基づき成年に達しており、かつ18歳以上（タイでは20歳以上）である必要があります。PostDeeは未成年者にはご利用いただけません。また、アプリの利用を開始する前に、アプリでこの点を確認していただきます。
- ショップ、会社、または他の人のためにPostDeeを利用する場合、お客様はその相手のために行動する権限を有していることを確認するものとします。
- PostDeeは、タイ、その他のASEAN加盟国、オーストラリア、ニュージーランド、アラブ首長国連邦、カタール、クウェート、スリランカ、日本で、いずれもApp StoreまたはGoogle Playからアプリをダウンロードできる場合にご利用いただけます。その他の国では、まだ提供していません。

アカウントとセキュリティ
- 正確な情報を提供し、デバイス、ログイン用アカウント、SNSアカウントを安全に保ち、他人にお客様のセッションを使用させないでください。
- 連携するSNSアカウントは、お客様が管理しているものに限り、そのプラットフォーム自身のページでログインして許可を与えることで連携してください。PostDeeはSNSアカウントのパスワードを保存しません。
- 1つのSNSアカウントは、同時に1つのPostDeeアカウントにのみ連携できます。別のメンバーが同じアカウントを連携して移動を確定した場合、そのアカウントへの送信を待っているお客様の投稿はキャンセルされ、お客様には誰が移動したかは知らされずに通知が届きます。お客様が移動していない場合は、チャンネルの連携ページで再度連携してください。
- SNSアカウントは「アカウント1」「アカウント2」などのアカウントセットにまとめられ、各セットにはプラットフォームごとに1つのアカウントが含まれます。すべてのプランに1セットが含まれ、有料プランでは月単位でセットを追加購入でき、合計10セットまで利用できます（提供開始後）。1つの投稿は1つのセットにのみ送信されます。同じクリップを複数のアカウントに再度投稿する場合は、各プラットフォームのルールに従う必要があり、お客様の責任となります。
- アカウントが許可なく使用されたと思われる場合は、速やかにpostdee.support@gmail.comまでお知らせください。

サービスの利用
- アプリは、お客様が公開する権利を有するコンテンツの投稿にのみ使用してください。
- 法令および連携している各SNSプラットフォームのポリシーに従ってください。
- チャンネルはお客様自身が選択し、確定する前に各チャンネルの配信方法を確認する必要があります。アプリがお客様の代わりにチャンネルを選択することはありません。
- TikTokでは、TikTokで編集を続けるために下書きを送信するか、PostDeeが提供している場合は、お客様のアカウントで利用できる最新の公開範囲の選択肢を使って直接投稿することができます。直接投稿の場合、お客様は、その時点でTikTokがそのアカウントに提供する選択肢の中から、公開範囲と、コメント、デュエット、スティッチを許可するかどうかを選択し、商用コンテンツかどうかを示し、送信前に音楽の権利と関連する規約を確認する必要があります。TikTokが投稿を処理している間、投稿結果が出るまでに時間がかかる場合があります。
- YouTube Shortsでは、非公開、限定公開、公開のいずれかの公開設定を選択し、子ども向けのコンテンツと、本物のように見えるAI生成の画像や音声に関する質問に回答します。
- Instagramでは、連携済みのアカウントに投稿され、フィードにもシェアするオプションがあります。Facebook Reels（Facebookページ）では、公開するか下書きとして保存するかを選択できます。配信方法がまだ確定できない場合は、投稿を確定しないでください。
- 結果は、アカウント、APIの審査、投稿先のプラットフォームによって異なります。PostDeeは、プラットフォームがお客様のコンテンツを承認、表示、または保持することを約束するものではありません。
- 予約投稿は将来の日時に設定する必要があります。Starterでは最大14日先まで、Proでは最大30日先まで設定できます（BusinessはProと同じです）。新しい日時の設定や予約の変更には、現在のプランの利用権限が適用されます。すでにキューに受け付けられた投稿は、ルールが変わった場合や下位のプランに移行した場合でも、元の日時が維持されます。
- 予約投稿は遅延したり失敗したりすることがあります。特に商用の投稿や時間が重要な投稿は、設定した日時の後に状態を確認してください。

AI
- AIキャプションはGoogleを含む外部のAI事業者によって作成され、予備として外部の文字起こし事業者が使用される場合があります。AIの結果は、誤っている、偏っている、不完全である、または不適切である場合があります。
- 投稿する前に、事実、正確性、コンテンツの権利、適切さを確認する必要があり、誤りによって害が生じるおそれがある場合に、AIの結果を専門的な助言として頼ってはなりません。

ローカルの下書き
- 投稿の下書きは、端末内のアプリのストレージにのみ保存されます。下書きはサーバー上の投稿ではなく、デバイス間で同期されず、投稿クレジットも消費しません。
- iOSでは、設定によってはオペレーティングシステムが下書きファイルをバックアップする場合があります。Androidアプリではアプリのバックアップがオフになっています。アカウントを削除しても、デバイスにのみ保存されたコピーやバックアップ内のコピーは削除されない場合があります。
- TikTokまたはFacebookでの「下書き」とは、お客様が確定した後に投稿がそのプラットフォームに送信され、下書きとして保管されることを意味します。そのため、PostDeeのローカルの下書きとは異なり、アップロードされ、キューに追加され、利用枠を消費し、事業者に送信されます。

プランと支払い
- PostDeeはBasic、Starter、Proのプランを提供しています。適用される利用権限、利用枠、価格は、購入時にアプリまたはストアに表示されます。Businessは、販売開始後に限り購入できるようになります。
- 購入はApple App StoreまたはGoogle Playを通じて行われます。PostDeeは決済カードの情報を直接受け取りません。
- サブスクリプションは、ストアの規約に基づいて自動的に更新される場合があります。サブスクリプションの管理や解約は、App StoreまたはGoogle Playのアカウント設定で行えます。
- 有料プランは月単位で請求されます。現時点では年単位の請求はありません。上位のプランへの変更は直ちに適用され、下位のプランへの変更は支払い済みの期間が終了した時点で適用されます。
- 利用できるアカウントセットの数が減った場合（たとえば、購入したセットを解約した場合）、超過分のセットは削除されず、連携されたままロックされます。ロックされたセットの予約投稿は送信されず、十分なセット数を確保すると、そのセットは再び利用できるようになります。
- 現在、App StoreまたはGoogle Playを通じた無料トライアルはありません。
- 返金、税金、請求期間、請求の失敗は、ストアのルールと適用される法律に従います。
- PostDeeアカウントを削除しても、ストアのサブスクリプションは解約されません。更新を望まない場合は、アカウントを削除する前に解約してください。
- 購入が成功したのにプランが更新されない場合は、購入の復元を行うか、サポートにお問い合わせください。
- 各プランでは、投稿クレジット、AIキャプション、予約投稿、ストアリンクページのリンク数が制限される場合があります。投稿クレジットは、投稿を確定した時点でプラットフォームごとに計算されます。投稿数無制限を含むすべてのプランで、連携済みの各アカウントはプラットフォームごとに1日あたり最大15回まで投稿でき、TikTokはアカウントごとに1日あたり最大5件の下書きを受け付けます。

コンテンツと責任
- アップロードしたコンテンツの権利は引き続きお客様が保有し、お客様は、お客様の指示に必要な範囲に限り、サービスが一時的な複製を作成し、形式を変換し、コンテンツをAI事業者、SNS連携事業者、およびお客様が選択したプラットフォームに送信することを許可するものとします。
- お客様は、コンテンツを使用および公開する権利を有すること、コンテンツが著作権、商標、プライバシー、その他の他者の権利を侵害しないこと、およびコンテンツに含まれる他者の個人データについて同意を得ていることを確認するものとします。
- お客様は、法律で認められる範囲内で、お客様のアカウントからのコンテンツと活動について責任を負います。
- スパム、詐欺、嫌がらせ、違法行為にアプリを使用すること、システムを妨害すること、利用枠やセキュリティ対策を回避すること、他人のトークンや連携を使用することはしないでください。
- ストアリンクのページは一般に公開されます。性的、暴力的、憎悪的、誤解を招く、または違法なコンテンツやリンクを掲載しないでください。すべてのページに「不適切なコンテンツを報告」リンクがあり、PostDeeはこれらのルールに違反するページを直ちに削除することがあります。
- コンテンツが著作権その他の知的財産権を侵害していると思われる場合は、対象の著作物とコンテンツの所在の詳細を添えて、postdee.support@gmail.comまでお知らせください。

サービスの提供とアカウントの削除
- サービスでは、デバイス、ネットワーク、外部事業者に起因するエラー、遅延、停止が発生することがあります。当社は、消費者の権利とストアの規約を尊重したうえで、一部の機能の保守、変更、一時停止、または終了を行うことがあります。
- 利用権限がない場合、利用枠を使い切った場合、リクエストが多すぎる場合、または本人確認に失敗した場合、システムはリクエストを拒否または制限することがあります。
- アカウントの削除機能はアプリ内にありますが、実際のサービスでのテストに合格するまで一時的にオフになっています。
- 本規約のいかなる規定も、法律上除外することが認められない消費者の権利または責任を排除するものではありません。

変更
- 当社は、サービスを改善することがあり、サービス、事業者、または法律が変わった場合に本規約を更新することがあります。重要な変更については、法律で求められる場合、合理的な期間をもって事前にお知らせします。

お問い合わせ：postdee.support@gmail.com

規約全文：https://postdee.link/terms/en（2026年11月24日発効）''';
