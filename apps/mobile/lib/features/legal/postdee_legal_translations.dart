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
- Tin nhắn bạn gửi trong cuộc trò chuyện hỗ trợ, câu trả lời của đội ngũ và trạng thái cuộc trò chuyện, cùng mã thông báo, nền tảng thiết bị và ngôn ngữ ứng dụng khi bạn cho phép nhận thông báo.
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
- Trợ lý trò chuyện tự động được tắt theo mặc định. Nếu đội ngũ bật chức năng này, tối đa 20 tin nhắn hỗ trợ gần nhất, gói dịch vụ, trạng thái của 5 bài đăng gần nhất và các thông báo dịch vụ đang có hiệu lực có thể được gửi đến nhà cung cấp AI bên ngoài để soạn câu trả lời. Địa chỉ email, số điện thoại theo định dạng Thái Lan và chuỗi số dài trong tin nhắn được thay thế trước khi gửi, nhưng các nội dung khác bạn nhập được gửi nguyên văn.
- Kết quả AI có thể sai, thiếu hoặc không phù hợp với ngữ cảnh. Luôn kiểm tra trước khi sử dụng hoặc đăng.

Ai nhận dữ liệu của bạn
- Google: đăng nhập, đo lường việc sử dụng, báo cáo lỗi và thông báo. Nhà cung cấp báo cáo lỗi bên ngoài, khi được bật, chỉ nhận báo cáo lỗi kỹ thuật đã lọc, không bao gồm thông tin nhận dạng hoặc ảnh chụp màn hình.
- Nhà cung cấp máy chủ và cơ sở dữ liệu tại Singapore, cùng nhà cung cấp lưu trữ tệp đám mây cho video đã tải lên. Các nhà cung cấp khác có thể xử lý dữ liệu tại những quốc gia khác và lưu giữ theo điều khoản riêng. Bạn có thể yêu cầu danh sách nhà cung cấp hiện tại qua postdee.support@gmail.com.
- Nhà cung cấp kết nối mạng xã hội bên ngoài nhận video, chú thích, ảnh bìa, thời gian đăng và cài đặt từng nền tảng để gửi đến tài khoản TikTok, YouTube, Instagram hoặc Facebook bạn chọn.
- Nhà cung cấp quản lý thành viên và giao dịch mua, App Store và Google Play để xử lý giao dịch mua và khôi phục quyền lợi.
- Chúng tôi không bán thông tin cá nhân cho bên thứ ba, nhưng có thể tiết lộ dữ liệu khi cần tuân thủ pháp luật hoặc yêu cầu hợp pháp, ngăn thiệt hại hoặc thực thi điều khoản dịch vụ.

Lưu giữ và xóa dữ liệu
- Dữ liệu tài khoản, bài đăng, kết nối, gói và hạn mức được lưu khi tài khoản còn hoạt động hoặc trong thời gian dịch vụ cần. Tin nhắn hỗ trợ được lưu khi tài khoản còn hoạt động và bị xóa cùng tài khoản.
- Video và ảnh bìa đã tải lên được lưu tại nhà cung cấp lưu trữ tệp đám mây để dùng cho AI và đăng bài. Tệp video và ảnh bìa của bài đăng được tự động xóa khoảng 7 ngày sau khi bài đăng hoàn tất, dù thành công, thành công một phần hay thất bại. Thông tin bài đăng như chú thích và kết quả gửi vẫn được lưu như mô tả ở trên.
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
- PostDee chỉ dành cho người đã đủ tuổi thành niên theo pháp luật quốc gia nơi cư trú và ít nhất 18 tuổi, tại Thái Lan là 20 tuổi, và chỉ được cung cấp tại Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait và Sri Lanka, ở những nơi có thể tải ứng dụng từ App Store hoặc Google Play. Chúng tôi không có ý định thu thập dữ liệu của người chưa thành niên. Nếu phát hiện người chưa thành niên sử dụng dịch vụ, vui lòng báo qua email.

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
- Mga mensahe mo sa support chat, sagot ng team, at status ng pag-uusap, pati notification token, platform ng device, at wika ng app kapag pinapayagan mo ang mga notification.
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
- Naka-off bilang default ang awtomatikong chat helper. Kapag ini-on ito ng team, maaaring ipadala sa panlabas na AI provider ang hanggang 20 pinakahuling mensahe mo sa support chat, plan mo, status ng 5 pinakahuling post mo, at mga aktibong abiso ng serbisyo para gumawa ng draft na sagot. Pinapalitan bago ipadala ang email address, numerong pangtelepono sa format ng Thailand, at mahahabang numero sa mga mensahe, pero ang iba pang itinipa mo ay ipinapadala gaya ng pagkakasulat.
- Maaaring mali, kulang, o hindi angkop sa konteksto ang resulta ng AI. Palaging suriin bago gamitin o i-publish.

Sino ang tumatanggap ng data mo
- Google: pag-sign in, pagsukat ng paggamit, error report, at notification. Ang panlabas na error reporting provider, kapag naka-on, ay tumatanggap lamang ng mga nasalang teknikal na error report, nang walang detalyeng nakakakilala sa iyo o screenshot.
- Provider ng server at database sa Singapore, at provider ng cloud file storage para sa mga na-upload na video. Maaaring magproseso ng data sa ibang bansa ang ibang provider at magtago nito ayon sa sarili nilang mga tuntunin. Maaari mong hingin ang kasalukuyang listahan ng provider sa postdee.support@gmail.com.
- Tumatanggap ang panlabas na social connection provider ng video, caption, cover, oras ng pag-post, at mga setting ng bawat platform para ipadala sa TikTok, YouTube, Instagram, o Facebook account na pinili mo.
- Provider ng membership at pagbili, App Store, at Google Play para sa mga pagbili at pag-restore.
- Hindi kami nagbebenta ng personal na impormasyon sa mga third party, pero maaari kaming magbahagi ng data kapag kailangan para sumunod sa batas o legal na utos, maiwasan ang pinsala, o ipatupad ang mga tuntunin ng serbisyo.

Pag-iingat at pagbura ng data
- Iniingatan ang data ng account, post, koneksyon, plan, at quota habang aktibo ang account mo o hangga't kailangan ito ng serbisyo. Iniingatan ang mga mensahe sa support chat habang aktibo ang account at binubura kasama nito.
- Nasa provider ng cloud file storage ang mga na-upload na video at cover para sa AI at pag-post. Awtomatikong binubura ang video at cover file ng isang post mga 7 araw matapos makumpleto ang post, nagtagumpay man ito, bahagyang nagtagumpay, o nabigo. Iniingatan pa rin ang mga detalye ng post gaya ng caption at resulta ng pagpapadala ayon sa nasa itaas.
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
- Para lamang ang PostDee sa mga umabot na sa legal na edad ayon sa batas ng bansang tinitirhan nila at hindi bababa sa 18, o 20 sa Thailand, at available lamang ito sa Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait at Sri Lanka, kung saan nada-download ang app mula sa App Store o Google Play. Hindi namin nilalayong mangolekta ng data mula sa mga menor de edad. Kung may makitang menor de edad na gumagamit ng serbisyo, ipaalam sa amin sa email.

Mga pagbabago
- Maaari naming i-update ang patakarang ito kapag nagbago ang mga feature, provider, o batas, at magbibigay kami ng makatuwirang abiso para sa mahahalagang pagbabago.

Makipag-ugnayan: postdee.support@gmail.com

Buong bersyon sa Ingles: https://postdee.link/privacy/en (may bisa mula 24 Nobyembre 2026)''';

const _termsVietnamese =
    '''Khi sử dụng PostDee, bạn đồng ý với các điều khoản dưới đây và chính sách quyền riêng tư. Nếu không đồng ý, vui lòng không sử dụng dịch vụ.

Ai có thể sử dụng PostDee
- Bạn phải đủ tuổi thành niên theo pháp luật quốc gia nơi cư trú và ít nhất 18 tuổi, tại Thái Lan là 20 tuổi. PostDee không dành cho người chưa thành niên, và ứng dụng sẽ yêu cầu bạn xác nhận điều này trước khi bắt đầu sử dụng.
- Nếu sử dụng PostDee thay mặt cửa hàng, công ty hoặc người khác, bạn xác nhận có thẩm quyền đại diện cho họ.
- PostDee được cung cấp tại Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait và Sri Lanka, ở những nơi có thể tải ứng dụng từ App Store hoặc Google Play. Hiện chưa cung cấp tại các quốc gia khác.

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
- Available ang PostDee sa Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait at Sri Lanka, kung saan nada-download ang app sa App Store o Google Play. Hindi pa ito bukas sa ibang bansa.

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
