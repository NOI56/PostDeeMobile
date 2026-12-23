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
  'es': {
    'Privacy policy': _privacySpanish,
    'Terms of service': _termsSpanish,
  },
  'pt': {
    'Privacy policy': _privacyPortuguese,
    'Terms of service': _termsPortuguese,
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
- Kênh nhắc đăng (khi được bật): tên bạn đặt cho kênh và loại kênh (tài khoản Instagram cá nhân, trang cá nhân Facebook hoặc nhóm Facebook), thời điểm gửi lời nhắc, câu trả lời của bạn là đã đăng hay chưa đăng và thời điểm trả lời, cùng danh sách tính năng mà ứng dụng trên thiết bị của bạn hỗ trợ, chẳng hạn có thể hoàn tất bài đăng nhắc nhở hay không.
- Gói dịch vụ và giao dịch mua: gói, trạng thái thành viên, ngày kết thúc kỳ và sự kiện mua từ App Store hoặc Google Play, cùng lượt đăng và tín dụng chú thích AI bạn sử dụng. PostDee không trực tiếp nhận thông tin thẻ thanh toán.
- Tin nhắn, nhãn dán và hình ảnh bạn gửi trong cuộc trò chuyện hỗ trợ (dữ liệu ẩn trong ảnh, như vị trí GPS, được xóa trước khi lưu), câu trả lời của đội ngũ và trạng thái cuộc trò chuyện, cùng mã thiết bị dùng để gửi thông báo, nền tảng thiết bị và ngôn ngữ ứng dụng khi bạn cho phép nhận thông báo.
- Dữ liệu đo lường việc sử dụng và báo cáo lỗi, như đăng nhập, chọn video, kết quả đăng và lỗi ứng dụng. Các sự kiện do ứng dụng tự định nghĩa không bao gồm nội dung video, chú thích hoặc địa chỉ email. Khi dịch vụ của Google được bật trong ứng dụng, chức năng này chạy tự động và hiện chưa có công tắc riêng trong ứng dụng để tắt.
- Phong cách viết chú thích AI: lựa chọn giọng điệu, độ dài và emoji, cùng tối đa 3 chú thích mẫu cho mỗi bộ tài khoản và ngôn ngữ chú thích, được ghi nhớ từ các chú thích AI bạn sửa hoặc do bạn tự thêm. Chúng được lưu cùng tài khoản PostDee để dùng trên mọi điện thoại. Ứng dụng xóa hashtag, liên kết, địa chỉ email và số điện thoại trước khi lưu, gửi các ví dụ đến nhà cung cấp AI bên ngoài cùng yêu cầu tạo chú thích khi bật ghi nhớ, cho phép bạn xóa chúng trên màn hình phong cách viết, và xóa chúng khi bạn xóa tài khoản. Ứng dụng cũng đếm mức độ bạn sửa chú thích AI mà không gửi nội dung chú thích.
- Địa chỉ IP và thông tin yêu cầu cần thiết để giới hạn tần suất yêu cầu, bảo mật và khắc phục sự cố.

Bản nháp trên thiết bị này
- Khi bạn lưu bản nháp, ứng dụng sao chép video, ảnh bìa và thông tin bản nháp vào vùng lưu trữ riêng, tách biệt theo từng tài khoản đã đăng nhập.
- Lưu bản nháp không tải lên máy chủ PostDee, không gửi đến nền tảng, không thêm vào hàng đợi và không dùng lượt đăng.
- Bản nháp không đồng bộ giữa các thiết bị, nhưng có thể nằm trong bản sao lưu của hệ điều hành tùy cài đặt: trên iOS có thể được sao lưu cùng thiết bị hoặc iCloud, còn ứng dụng Android đã tắt sao lưu dữ liệu ứng dụng.
- Ứng dụng lưu ảnh xem trước nhỏ của bài đăng và bản nháp (tạo từ ảnh bìa hoặc một khung hình của clip) trong bộ nhớ của ứng dụng trên thiết bị này, tách theo tài khoản, để danh sách hiển thị ngay mà không phải tải lại clip. Ảnh trên thiết bị này theo cùng quy tắc sao lưu như bản nháp và bị xóa khi bạn xóa tài khoản trong ứng dụng. Khi bạn xác nhận đăng, ứng dụng cũng tải lên một ảnh xem trước nhỏ của bài đăng đó (khoảng 288x512 điểm ảnh) để lưu cùng bài đăng; xem phần Lưu giữ và xóa dữ liệu. Ảnh của bản nháp không được gửi đi đâu.
- Ứng dụng cố gắng xóa bản nháp sau khi PostDee nhận bài đăng vào hàng đợi gửi. Nếu một bước thất bại trước khi bài đăng được nhận vào hàng đợi, bản nháp được giữ lại. Nếu không xóa được tệp, ứng dụng sẽ cảnh báo rằng tệp có thể vẫn còn trên thiết bị.
- Trong thời gian tính năng đăng trực tiếp lên TikTok đang tắt, ứng dụng gửi clip đến TikTok dưới dạng bản nháp. Đây không phải là bản nháp trong thiết bị. Sau khi bạn xác nhận, video được tải lên, đưa vào hàng đợi, tính vào hạn mức và gửi theo yêu cầu của bạn.

Cách chúng tôi sử dụng dữ liệu
- Để bạn đăng nhập, kiểm tra quyền lợi gói dịch vụ và ngăn truy cập trái phép.
- Để tải video lên, đăng và lên lịch bài đăng đến các nền tảng bạn chọn, theo dõi và thông báo kết quả gửi.
- Để nhắc bạn tự đăng lên các kênh nhắc đăng khi đến giờ, chuyển clip và chú thích sang ứng dụng trên thiết bị và ghi lại câu trả lời của bạn (khi được bật).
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
- Nhà cung cấp kết nối mạng xã hội bên ngoài nhận video, chú thích, ảnh bìa, thời gian đăng và cài đặt từng nền tảng để gửi đến tài khoản TikTok, YouTube, Instagram, Facebook hoặc Threads bạn chọn.
- Bài đăng lên kênh nhắc đăng (khi được bật) không được gửi đến nhà cung cấp kết nối mạng xã hội bên ngoài, Instagram hay Facebook. Bạn tự đăng trong ứng dụng đó.
- Nhà cung cấp quản lý thành viên và giao dịch mua, App Store và Google Play để xử lý giao dịch mua và khôi phục quyền lợi.
- Trên Android, sau khi bạn đăng nhập và xác nhận độ tuổi, ứng dụng có thể gửi các sự kiện ứng dụng (cài đặt, mở ứng dụng, đăng ký và giao dịch mua kèm sản phẩm và giá) cùng mã nhận dạng quảng cáo của thiết bị đến TikTok để đo lường quảng cáo của PostDee. TikTok sử dụng dữ liệu này theo điều khoản riêng. Tên, địa chỉ email, số điện thoại, video và chú thích của bạn không được gửi. Bạn có thể xóa mã nhận dạng quảng cáo trong phần cài đặt Android.
- Chúng tôi không bán thông tin cá nhân cho bên thứ ba, nhưng có thể tiết lộ dữ liệu khi cần tuân thủ pháp luật hoặc yêu cầu hợp pháp, ngăn thiệt hại hoặc thực thi điều khoản dịch vụ.

Lưu giữ và xóa dữ liệu
- Dữ liệu tài khoản, bài đăng, kết nối, gói và hạn mức được lưu khi tài khoản còn hoạt động hoặc trong thời gian dịch vụ cần. Tin nhắn hỗ trợ được lưu khi tài khoản còn hoạt động và bị xóa cùng tài khoản. Hình ảnh trong cuộc trò chuyện hỗ trợ bị xóa sau 30 ngày kể từ khi gửi, hoặc khi tài khoản bị xóa.
- Video và ảnh bìa đã tải lên được lưu tại nhà cung cấp lưu trữ tệp đám mây để dùng cho AI và đăng bài. Tệp video và ảnh bìa của bài đăng được tự động xóa khoảng 7 ngày sau khi bài đăng hoàn tất, dù thành công, thành công một phần hay thất bại. Thông tin bài đăng như chú thích và kết quả gửi vẫn được lưu như mô tả ở trên.
- Các tệp đã tải lên nhưng không bài đăng nào dùng (ví dụ video chưa từng được gửi thành bài đăng, hoặc tệp tải lên để viết chú thích bằng AI) được tự động xóa chậm nhất khoảng 8 ngày sau khi tải lên xong.
- Một ảnh xem trước nhỏ của mỗi bài đăng (khoảng 288x512 điểm ảnh) được lưu tại cùng nhà cung cấp lưu trữ tệp đám mây, để bài đăng vẫn hiển thị hình trên mọi thiết bị sau khi video và ảnh bìa bị xóa. Ảnh này chỉ hiển thị trong ứng dụng, không bao giờ được gửi đến các nền tảng mạng xã hội và được lưu cho đến khi tài khoản bị xóa.
- Khi bạn mở bài đăng nhắc nhở trong ứng dụng Android (khi được bật), ứng dụng tải clip về vùng lưu trữ của ứng dụng trong một thời gian, sao chép chú thích vào bộ nhớ tạm khi bạn nhấn, và chỉ kiểm tra trên thiết bị xem ứng dụng Instagram, Facebook hoặc Facebook Lite có được cài đặt hay không, mà không gửi kết quả đi đâu. Nếu không thể chuyển clip thẳng vào ứng dụng đích, ứng dụng lưu một bản sao vào thư viện của thiết bị (thư mục Movies/PostDee), bản sao này ở lại cho đến khi bạn tự xóa.
- Bạn có thể tự xóa tài khoản trong ứng dụng hoặc yêu cầu chúng tôi xóa (xem phần Quyền của bạn). Khi việc xóa thành công, bài đăng trong hàng đợi bị hủy, kết nối mạng xã hội bị gỡ, video và dữ liệu chúng tôi lưu về bạn bị xóa (trừ các hồ sơ nêu ở mục tiếp theo), sau đó tài khoản đăng nhập được xóa cuối cùng.
- Sau khi xóa tài khoản, mã tài khoản nội bộ và thời điểm xác nhận xóa được giữ làm hồ sơ. Nếu đội ngũ xóa tài khoản theo yêu cầu qua email, người thực hiện, lý do và kết quả cũng được lưu. Hồ sơ này không chứa địa chỉ email, tên hoặc nội dung của bạn. Khi thành viên gói miễn phí xác minh số điện thoại, hệ thống lưu một mã một chiều được tạo từ số đó (không phải chính số điện thoại) cùng với các ngày của tín dụng chào mừng miễn phí. Mã này vẫn được giữ sau khi xóa tài khoản, không còn liên kết với tài khoản đã xóa, chỉ để cùng một số không thể nhận lại tín dụng miễn phí, và được giữ chừng nào tín dụng chào mừng miễn phí còn được cung cấp.
- Xóa tài khoản không hủy đăng ký App Store hoặc Google Play. Bạn cần quản lý đăng ký riêng trong cửa hàng.

Quyền của bạn
- Bạn có thể chọn cho phép ứng dụng truy cập thư viện ảnh và gửi thông báo, sửa bản nháp hồ sơ trong ứng dụng và ngắt kết nối các tài khoản mạng xã hội được hỗ trợ.
- Gửi yêu cầu truy cập, chỉnh sửa dữ liệu cá nhân hoặc yêu cầu khác liên quan đến dữ liệu qua postdee.support@gmail.com. Hiện ứng dụng chưa có quy trình riêng để thực hiện các yêu cầu này.
- Bạn có thể xóa tài khoản trong ứng dụng tại thẻ Tài khoản (nhấn Xóa tài khoản) để xóa dữ liệu do dịch vụ lưu giữ, có thể cần đăng nhập lại, hoặc yêu cầu xóa mà không cần ứng dụng tại https://postdee.link/account-deletion hoặc qua email postdee.support@gmail.com. Việc này có thể không xóa tệp chỉ lưu trên thiết bị hoặc bản sao lưu, nên bạn cần xóa bản nháp hoặc dữ liệu ứng dụng riêng.
- Bạn có thể xóa từng bản nháp từ trang bản nháp và xóa dữ liệu trên thiết bị bằng cách xóa dữ liệu ứng dụng hoặc gỡ ứng dụng.
- Không hệ thống nào bảo đảm an toàn tuyệt đối. Nếu nghi ngờ tài khoản bị truy cập trái phép, hãy báo cho chúng tôi qua postdee.support@gmail.com.
- Bạn có thể khiếu nại với Văn phòng Ủy ban Bảo vệ Dữ liệu Cá nhân (PDPC) tại Thái Lan hoặc cơ quan bảo vệ dữ liệu tại quốc gia bạn sinh sống.

Độ tuổi và quốc gia
- PostDee chỉ dành cho người đã đủ tuổi thành niên theo pháp luật quốc gia nơi cư trú và ít nhất 18 tuổi, tại Thái Lan là 20 tuổi, và chỉ được cung cấp tại Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait, Sri Lanka, Nhật Bản, Hồng Kông, Bahamas, Quần đảo Solomon, Vanuatu, Liên bang Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, Cộng hòa Dominica, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, Maldives, Trinidad và Tobago, Bermuda, Quần đảo Cayman, Saint Kitts và Nevis, Dominica, Quần đảo Turks và Caicos, Antigua và Barbuda, Saint Lucia, Quần đảo Virgin thuộc Anh và Grenada, ở những nơi có thể tải ứng dụng từ App Store hoặc Google Play. Chúng tôi không có ý định thu thập dữ liệu của người chưa thành niên. Nếu phát hiện người chưa thành niên sử dụng dịch vụ, vui lòng báo qua email.

Thay đổi
- Chúng tôi có thể cập nhật chính sách khi tính năng, nhà cung cấp hoặc pháp luật thay đổi và sẽ thông báo hợp lý về những thay đổi quan trọng.

Liên hệ: postdee.support@gmail.com

Bản đầy đủ bằng tiếng Anh: https://postdee.link/privacy/en (có hiệu lực từ ngày 24 tháng 12 năm 2026)''';

const _privacyFilipino =
    '''Ipinapaliwanag ng maikling patakarang ito kung anong impormasyon ang ginagamit ng PostDee, bakit ito ginagamit, at sino ang tumatanggap nito kapag pumipili ka ng video, gumagawa ng caption gamit ang AI, nagkokonekta ng social account, nagpo-post o nagse-schedule, kumokontak sa team, at namamahala ng plan mo.

Ano ang kinokolekta namin
- Ang account at email address na ginagamit mong mag-sign in sa sign-in service ng Google: user ID, display name, profile photo, at kung verified ang email address at numero ng telepono mo. Ang sign-in service ng Google ang humahawak sa numero ng telepono at mga one-time code.
- Ang oras kung kailan mo kinumpirma na pasok ka sa kinakailangang edad. Hindi namin kinokolekta ang petsa ng iyong kapanganakan.
- Mga video at caption na ina-upload mo para i-post o i-schedule, kabilang ang audio o still frame mula sa video, hashtag, template, cover image, at mga setting ng watermark.
- Detalye ng post: mga platform at paraan ng pagpapadalang pinili mo, petsa at oras, status sa pila, at kung nagtagumpay ang post o nagkaroon ng error.
- Mga nakakonektang social account: platform, display name, account ID, at connection ID na ibinigay ng panlabas na provider ng social connection. Hindi nagtatago ang PostDee ng password ng mga social account. Kasama rito ang account set kung saan nakalagay ang bawat account at ang mga pangalang ibinigay mo sa mga set.
- Mga reminder channel (kapag naka-on): ang pangalang ibinigay mo sa channel at ang uri nito (personal na Instagram account, Facebook profile o Facebook group), ang oras na ipinadala ang paalala, ang sagot mo kung nai-post mo o hindi at ang oras ng iyong sagot, at ang listahan ng mga feature na sinusuportahan ng app sa device mo, gaya ng kung kaya nitong tapusin ang isang reminder post.
- Mga plan at pagbili: plan, status ng membership, petsa ng pagtatapos ng kasalukuyang subscription period, at mga purchase event mula sa App Store o Google Play, pati mga post credit at AI caption credit na ginagamit mo. Hindi direktang tumatanggap ang PostDee ng detalye ng payment card.
- Mga mensahe, sticker, at larawang ipinadala mo sa support chat (binubura muna ang nakatagong data sa larawan, gaya ng lokasyong GPS, bago ito itago), sagot ng team, at status ng pag-uusap, pati code ng device na ginagamit sa pagpapadala ng notification, platform ng device, at wika ng app kapag pinapayagan mo ang mga notification.
- Pagsukat ng paggamit at mga error report, gaya ng pag-sign in, pagpili ng video, resulta ng post, at error ng app. Hindi kasama sa mga event na tinutukoy mismo ng app ang nilalaman ng video, caption, o email address. Kapag naka-on ang mga serbisyo ng Google sa app, awtomatiko itong tumatakbo at wala pang hiwalay na switch sa app para i-off ito.
- Estilo ng pagsulat ng AI caption: ang mga pinili mong tono, haba at emoji, at hanggang 3 halimbawang caption bawat account set at wika ng caption, na natutunan mula sa mga AI caption na in-edit mo o idinagdag mo mismo. Naka-save ang mga ito sa iyong PostDee account para magamit sa anumang telepono. Inaalis ng app ang mga hashtag, link, email address at numero ng telepono bago i-save, ipinapadala ang mga halimbawa sa panlabas na AI provider kasama ng mga request sa paggawa ng caption habang naka-on ang pagtanda, puwede mong burahin ang mga ito sa screen ng estilo ng pagsulat, at binubura ang mga ito kapag binura mo ang iyong account. Binibilang din ng app kung gaano mo kalaki in-edit ang mga AI caption, nang hindi ipinapadala ang teksto ng caption.
- IP address at detalye ng request na kailangan sa paglilimita ng dami ng request, seguridad, at pag-aayos ng problema.

Mga draft sa device na ito
- Kapag nag-save ka ng draft, kinokopya ng app ang video, cover image, at detalye ng draft sa sarili nitong storage, na magkahiwalay para sa bawat naka-sign in na account.
- Kapag nag-save ka ng draft, hindi ito ina-upload sa server ng PostDee o ipinapadala sa platform, hindi ito idinaragdag sa pila, at wala itong ginagamit na post quota.
- Hindi nagsi-sync ang mga draft sa ibang device, pero maaaring maisama sa backup ng operating system depende sa mga setting mo: sa iOS, maaaring kasama sa backup ng device o iCloud, samantalang naka-off ang app backup sa Android app.
- Nag-iimbak ang app ng maliliit na preview image ng iyong mga post at draft (mula sa cover o isang frame ng clip) sa sarili nitong storage sa device na ito, hiwalay bawat account, para agad lumabas ang mga ito sa listahan nang hindi na muling nilo-load ang clip. Sumusunod ang mga image sa device na ito sa parehong patakaran sa backup gaya ng mga draft, at binubura kapag binura mo ang iyong account sa app. Kapag kinumpirma mo ang isang post, ina-upload din ng app ang isang maliit na preview image ng post na iyon (mga 288x512 pixel) para itago kasama ng post; tingnan ang Pag-iingat at pagbura ng data. Hindi ipinapadala kahit saan ang mga image ng draft.
- Sinusubukan ng app na burahin ang draft matapos tanggapin ng PostDee ang post sa pila ng pagpapadala. Kapag may hakbang na hindi nagtagumpay bago tanggapin sa pila ang post, mananatili ang draft. Kapag hindi mabura ang file, babalaan ka ng app na maaaring nasa device pa ito.
- Habang naka-off ang direktang pag-post sa TikTok, ipinapadala ng app ang clip sa TikTok bilang draft. Hindi ito lokal na draft. Kapag kinumpirma mo, ina-upload ang video, ipinipila, gumagamit ng quota, at ipinapadala ayon sa utos mo.

Paano namin ginagamit ang data mo
- Para makapag-sign in ka, masuri ang mga benepisyong kasama sa plan mo, at maiwasan ang paggamit nang walang pahintulot.
- Para i-upload ang mga video mo, mag-post at mag-schedule sa mga platform na pinili mo, subaybayan ang mga ito, at ipaalam ang resulta ng pagpapadala.
- Para paalalahanan kang mag-post mismo sa iyong mga reminder channel kapag oras na, ipasa ang clip at caption sa app sa device mo, at itala ang iyong sagot (kapag naka-on).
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
- Tumatanggap ang panlabas na social connection provider ng video, caption, cover, oras ng pag-post, at mga setting ng bawat platform para ipadala sa TikTok, YouTube, Instagram, Facebook, o Threads account na pinili mo.
- Hindi ipinapadala sa panlabas na social connection provider, sa Instagram o sa Facebook ang mga post sa reminder channel (kapag naka-on). Ikaw mismo ang nagpo-post sa app na iyon.
- Provider ng membership at pagbili, App Store, at Google Play para sa mga pagbili at pag-restore.
- Sa Android, matapos kang mag-sign in at kumpirmahin ang edad mo, maaaring ipadala ng app sa TikTok ang mga event ng app (pag-install, pagbukas ng app, pag-sign up, at mga pagbili kasama ang produkto at presyo) at ang advertising ID ng device mo para sukatin ang mga ad ng PostDee. Ginagamit ito ng TikTok ayon sa sarili nitong mga tuntunin. Hindi ipinapadala ang pangalan, email address, numero ng telepono, mga video, at caption mo. Maaari mong burahin ang advertising ID sa mga setting ng Android.
- Hindi kami nagbebenta ng personal na impormasyon sa mga third party, pero maaari kaming magbahagi ng data kapag kailangan para sumunod sa batas o legal na utos, maiwasan ang pinsala, o ipatupad ang mga tuntunin ng serbisyo.

Pag-iingat at pagbura ng data
- Iniingatan ang data ng account, post, koneksyon, plan, at quota habang aktibo ang account mo o hangga't kailangan ito ng serbisyo. Iniingatan ang mga mensahe sa support chat habang aktibo ang account at binubura kasama nito. Binubura ang mga larawan sa support chat 30 araw matapos ipadala, o kapag binura ang account.
- Nasa provider ng cloud file storage ang mga na-upload na video at cover para sa AI at pag-post. Awtomatikong binubura ang video at cover file ng isang post mga 7 araw matapos makumpleto ang post, nagtagumpay man ito, bahagyang nagtagumpay, o nabigo. Iniingatan pa rin ang mga detalye ng post gaya ng caption at resulta ng pagpapadala ayon sa nasa itaas.
- Awtomatikong binubura ang mga na-upload na file na walang post na gumagamit (halimbawa, isang clip na hindi kailanman naipadala bilang post, o file na in-upload para gumawa ng AI caption) nang hindi lalampas sa mga 8 araw matapos makumpleto ang upload.
- Iniingatan sa parehong provider ng cloud file storage ang isang maliit na preview image ng bawat post (mga 288x512 pixel), para may larawan pa rin ang post sa bawat device matapos mabura ang video at cover nito. Ipinapakita lang ito sa app, hindi kailanman ipinapadala sa mga social platform, at iniingatan hanggang mabura ang account.
- Kapag binuksan mo ang isang reminder post sa Android app (kapag naka-on), dina-download ng app ang clip sa sarili nitong storage nang ilang panahon, kinokopya ang caption sa clipboard kapag nag-tap ka, at sinusuri lang sa device kung naka-install ang Instagram, Facebook o Facebook Lite app, nang hindi ipinapadala kahit saan ang resulta. Kapag hindi maipasok nang direkta ang clip sa app na pupuntahan, nagse-save ang app ng kopya sa gallery ng device (folder na Movies/PostDee), na mananatili roon hanggang burahin mo ito.
- Maaari mong burahin mismo ang account mo sa app, o hilingin sa aming burahin ito (tingnan ang Mga karapatan mo). Kapag matagumpay ang pagbura, kinakansela ang mga post sa pila, inaalis ang mga social connection, binubura ang mga video mo at ang data na hawak namin tungkol sa iyo (maliban sa mga talang nasa susunod na punto), at huling binubura ang sign-in account.
- Pagkabura ng account, iniingatan bilang tala ang internal account ID at oras ng pagkumpirma ng pagbura. Kapag team ang nagbura batay sa kahilingan sa email, iniingatan din kung sino ang gumawa, ang dahilan, at resulta. Walang email address, pangalan, o nilalaman mo ang mga talang ito. Kapag na-verify ng miyembro sa libreng plan ang numero ng telepono, iniingatan ng system ang isang one-way code na ginawa mula sa numerong iyon (hindi ang numero mismo) kasama ang mga petsa ng libreng welcome credit. Iniingatan pa rin ang code na ito pagkabura ng account, nang walang ugnayan sa nabura nang account, para lang hindi na muling makatanggap ng libreng credit ang parehong numero, at iniingatan ito hangga't iniaalok ang libreng welcome credit.
- Hindi kinakansela ng pagbura ng account ang App Store o Google Play subscription mo. Pamahalaan ito nang hiwalay sa store.

Mga karapatan mo
- Maaari mong piliin kung maa-access ng app ang photo library at makakapagpadala ng notification, i-edit ang profile draft sa app, at idiskonekta ang mga sinusuportahang social account.
- I-email sa postdee.support@gmail.com ang kahilingang ma-access o maitama ang personal mong data, o iba pang kahilingan tungkol dito. Wala pang proseso sa app para sa mga kahilingang ito.
- Maaari mong burahin ang account sa app sa tab na Account (i-tap ang I-delete ang account) para burahin ang data na hawak ng serbisyo, at maaaring kailanganing mag-sign in muli, o humiling ng pagbura nang hindi ginagamit ang app sa https://postdee.link/account-deletion o sa email na postdee.support@gmail.com. Maaaring hindi nito mabura ang mga file na nasa device mo lamang o mga backup, kaya dapat hiwalay mong burahin ang mga draft o i-clear ang data ng app.
- Maaari mong burahin ang bawat draft mula sa pahina ng mga draft at alisin ang data sa device sa pamamagitan ng pag-clear ng app data o pag-uninstall ng app.
- Walang system na makakagarantiya ng ganap na seguridad. Kung sa tingin mo ay may nag-access sa account mo nang walang pahintulot, sabihin sa amin sa postdee.support@gmail.com.
- Maaari kang magreklamo sa Office of the Personal Data Protection Committee (PDPC) sa Thailand o sa ahensiya ng proteksyon ng data sa bansang tinitirhan mo.

Edad at mga bansa
- Para lamang ang PostDee sa mga umabot na sa legal na edad ayon sa batas ng bansang tinitirhan nila at hindi bababa sa 18, o 20 sa Thailand, at available lamang ito sa Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, Bahamas, Solomon Islands, Vanuatu, Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, Maldives, Trinidad and Tobago, Bermuda, Cayman Islands, Saint Kitts and Nevis, Dominica, Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, British Virgin Islands at Grenada, kung saan nada-download ang app mula sa App Store o Google Play. Hindi namin nilalayong mangolekta ng data mula sa mga menor de edad. Kung may makitang menor de edad na gumagamit ng serbisyo, ipaalam sa amin sa email.

Mga pagbabago
- Maaari naming i-update ang patakarang ito kapag nagbago ang mga feature, provider, o batas, at magbibigay kami ng makatuwirang abiso para sa mahahalagang pagbabago.

Makipag-ugnayan: postdee.support@gmail.com

Buong bersyon sa Ingles: https://postdee.link/privacy/en (may bisa mula 24 Disyembre 2026)''';

const _termsVietnamese =
    '''Khi sử dụng PostDee, bạn đồng ý với các điều khoản dưới đây và chính sách quyền riêng tư. Nếu không đồng ý, vui lòng không sử dụng dịch vụ.

Ai có thể sử dụng PostDee
- Bạn phải đủ tuổi thành niên theo pháp luật quốc gia nơi cư trú và ít nhất 18 tuổi, tại Thái Lan là 20 tuổi. PostDee không dành cho người chưa thành niên, và ứng dụng sẽ yêu cầu bạn xác nhận điều này trước khi bắt đầu sử dụng.
- Nếu sử dụng PostDee thay mặt cửa hàng, công ty hoặc người khác, bạn xác nhận có thẩm quyền đại diện cho họ.
- PostDee được cung cấp tại Thái Lan, các nước thành viên ASEAN khác, Úc, New Zealand, Các Tiểu vương quốc Ả Rập Thống nhất, Qatar, Kuwait, Sri Lanka, Nhật Bản, Hồng Kông, Bahamas, Quần đảo Solomon, Vanuatu, Liên bang Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, Cộng hòa Dominica, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, Maldives, Trinidad và Tobago, Bermuda, Quần đảo Cayman, Saint Kitts và Nevis, Dominica, Quần đảo Turks và Caicos, Antigua và Barbuda, Saint Lucia, Quần đảo Virgin thuộc Anh và Grenada, ở những nơi có thể tải ứng dụng từ App Store hoặc Google Play. Hiện chưa cung cấp tại các quốc gia khác.

Tài khoản và bảo mật
- Cung cấp thông tin chính xác, bảo vệ thiết bị, tài khoản đăng nhập và tài khoản mạng xã hội, không để người khác sử dụng phiên đăng nhập của bạn.
- Chỉ kết nối tài khoản mạng xã hội do bạn kiểm soát bằng cách đăng nhập và cấp quyền trên trang của chính nền tảng đó. PostDee không lưu mật khẩu tài khoản mạng xã hội.
- Một tài khoản mạng xã hội chỉ có thể kết nối với một tài khoản PostDee tại một thời điểm. Nếu thành viên khác kết nối cùng tài khoản và xác nhận chuyển, những bài đăng của bạn còn chờ gửi đến tài khoản đó sẽ bị hủy. Bạn sẽ nhận được thông báo nhưng thông báo không tiết lộ ai đã thực hiện việc chuyển. Nếu bạn không thực hiện việc chuyển, hãy kết nối lại tài khoản tại trang Kết nối kênh.
- Tài khoản mạng xã hội được xếp theo bộ tài khoản, ví dụ "Tài khoản 1" và "Tài khoản 2", mỗi bộ có một tài khoản cho mỗi nền tảng. Mỗi gói có 1 bộ. Gói Pro mua thêm được 1 bộ và gói Business mua thêm tối đa 5 bộ, theo tháng với giá cửa hàng hiển thị (khi được mở); gói Basic và Starter không mua thêm bộ được. Mỗi bài đăng chỉ gửi đến một bộ. Việc đăng lại cùng một clip lên nhiều tài khoản phải tuân theo quy định của từng nền tảng và thuộc trách nhiệm của bạn.
- Báo ngay cho postdee.support@gmail.com nếu nghi ngờ tài khoản bị sử dụng trái phép.

Sử dụng dịch vụ
- Chỉ dùng ứng dụng để đăng nội dung bạn có quyền công bố.
- Tuân thủ pháp luật và chính sách của từng nền tảng mạng xã hội đã kết nối.
- Bạn phải tự chọn kênh và kiểm tra chế độ gửi của từng kênh trước khi xác nhận. Ứng dụng không chọn kênh thay bạn.
- Bài đăng TikTok được đăng trực tiếp khi PostDee cho phép. Với gói trả phí, bài đăng ở chế độ công khai. Với gói miễn phí, bạn tự chọn ai có thể xem từng bài đăng vì TikTok yêu cầu như vậy. Sau khi gói trả phí kết thúc, bài đăng vẫn ở chế độ công khai cho đến khi bạn kết nối lại tài khoản. Bạn chọn việc cho phép bình luận, Duet, Stitch từ các tùy chọn TikTok cung cấp cho tài khoản tại thời điểm đó, cho biết nội dung có mang tính thương mại hay không và phải xác nhận quyền sử dụng nhạc cùng các điều khoản liên quan trước khi gửi. Kết quả đăng có thể cần thời gian trong khi TikTok xử lý bài đăng. Trong thời gian tính năng đăng trực tiếp đang tắt, ứng dụng gửi clip dưới dạng bản nháp để bạn tự hoàn tất trong TikTok.
- Bài đăng YouTube Shorts ở chế độ công khai. Bạn trả lời các câu hỏi về nội dung dành cho trẻ em và hình ảnh hoặc âm thanh do AI tạo trông như thật.
- Instagram, Facebook Page Reels và Threads (gói trả phí) đăng công khai lên tài khoản đã kết nối. Instagram có tùy chọn chia sẻ lên bảng tin. Nếu chưa xác định được chế độ gửi, đừng xác nhận bài đăng.
- Kênh nhắc đăng (khi được bật) dành cho tài khoản Instagram cá nhân, trang cá nhân Facebook và nhóm Facebook mà PostDee không thể tự động đăng, ở mọi gói. Khi đến giờ, PostDee chỉ nhắc bạn: bạn tự đăng trong ứng dụng đó và chịu trách nhiệm về nội dung đã đăng, rồi trả lời trong PostDee trong vòng 7 ngày là đã đăng hay chưa đăng. PostDee không kiểm tra bài đăng có thực sự lên hay không, và không thể đổi câu trả lời sau đó.
- Kết quả phụ thuộc vào tài khoản, nền tảng đích và sự phê duyệt mà nền tảng đó cấp cho PostDee. PostDee không bảo đảm nền tảng sẽ phê duyệt, hiển thị hoặc giữ nội dung của bạn.
- Bài đăng lên lịch phải có thời gian trong tương lai: Starter cho phép tối đa 10 ngày, Pro tối đa 15 ngày, Business tối đa 30 ngày. Đặt thời gian mới hoặc đổi lịch sử dụng quyền lợi của gói hiện tại. Bài đăng đã được nhận vào hàng đợi giữ thời gian ban đầu nếu quy định thay đổi hoặc bạn chuyển xuống gói thấp hơn.
- Bài đăng lên lịch có thể bị chậm hoặc thất bại. Kiểm tra trạng thái sau thời gian đã đặt, nhất là bài đăng thương mại hoặc cần đúng hạn.

AI
- Chú thích AI được nhà cung cấp AI bên ngoài viết, bao gồm Google, và có thể dùng nhà cung cấp chuyển giọng nói thành văn bản bên ngoài làm phương án dự phòng. Kết quả AI có thể sai, thiên lệch, thiếu hoặc không phù hợp.
- Bạn phải kiểm tra sự thật, độ chính xác, quyền nội dung và tính phù hợp trước khi đăng, và không được dựa vào kết quả AI như tư vấn chuyên môn khi sai sót có thể gây thiệt hại.

Bản nháp trong thiết bị
- Bản nháp bài đăng chỉ được lưu trong vùng lưu trữ của ứng dụng trên thiết bị. Đây không phải bài đăng trên máy chủ, không đồng bộ giữa thiết bị và không dùng lượt đăng.
- Trên iOS, hệ điều hành có thể sao lưu tệp bản nháp tùy cài đặt; ứng dụng Android đã tắt sao lưu ứng dụng. Xóa tài khoản có thể không xóa bản sao chỉ lưu trên thiết bị hoặc trong bản sao lưu.
- “Bản nháp” trên TikTok nghĩa là clip được gửi đến TikTok để lưu làm bản nháp sau khi bạn xác nhận, nên sẽ được tải lên, đưa vào hàng đợi, dùng hạn mức và gửi đến nhà cung cấp, khác với bản nháp PostDee trong thiết bị.

Gói dịch vụ và thanh toán
- PostDee cung cấp các gói Basic, Starter, Pro và Business. Quyền lợi, hạn mức và giá áp dụng được hiển thị trong ứng dụng hoặc cửa hàng tại thời điểm mua.
- Thành viên Basic đã xác minh số điện thoại nhận tín dụng chào mừng miễn phí (lượt đăng và tín dụng chú thích AI) một lần, dùng được trong 30 ngày và không được nạp lại hằng tháng. Mỗi số điện thoại chỉ nhận được một lần, kể cả khi xóa tài khoản rồi đăng ký lại. Số tín dụng được hiển thị trong ứng dụng.
- Giao dịch mua được thực hiện qua Apple App Store hoặc Google Play. PostDee không trực tiếp nhận thông tin thẻ thanh toán.
- Đăng ký có thể tự động gia hạn theo điều khoản của cửa hàng. Bạn có thể quản lý hoặc hủy đăng ký trong cài đặt tài khoản App Store hoặc Google Play.
- Gói trả phí được thanh toán theo tháng. Hiện chưa có gói thanh toán theo năm. Chuyển lên gói cao hơn có hiệu lực ngay; chuyển xuống gói thấp hơn có hiệu lực khi kỳ đã thanh toán kết thúc.
- Nếu số bộ tài khoản bạn được dùng giảm (ví dụ hủy các bộ đã mua thêm hoặc chuyển sang gói cho phép ít bộ hơn), các bộ vượt mức vẫn được kết nối nhưng bị khóa, không bị xóa. Bài đăng đã lên lịch cho bộ bị khóa sẽ không được gửi, và bộ đó dùng lại được khi bạn có đủ bộ. Cửa hàng vẫn tính tiền các bộ bạn đã mua cho đến khi bạn giảm hoặc hủy giao dịch mua tại đó.
- Hiện không có thời gian dùng thử miễn phí qua App Store hoặc Google Play.
- Hoàn tiền, thuế, kỳ thanh toán và giao dịch thu phí thất bại tuân theo quy định của cửa hàng và pháp luật áp dụng.
- Xóa tài khoản PostDee không hủy đăng ký trong cửa hàng. Hãy hủy đăng ký trước khi xóa tài khoản nếu không muốn gia hạn.
- Nếu giao dịch mua thành công nhưng gói chưa được cập nhật, dùng khôi phục giao dịch mua hoặc liên hệ hỗ trợ.
- Bài đăng lên kênh nhắc đăng (khi được bật) không dùng lượt đăng ở gói Pro và Business. Ở gói Basic và Starter, mỗi kênh dùng một lượt đăng như các bài đăng khác. Lượt đăng đã dùng không được hoàn lại khi bạn trả lời là chưa đăng hoặc không trả lời trong vòng 7 ngày, nhưng nếu PostDee không gửi được lời nhắc thì lượt đăng được hoàn lại. Bài đăng lên kênh nhắc đăng không tính vào giới hạn 15 bài mỗi ngày.
- Mỗi gói có thể giới hạn lượt đăng, chú thích AI, lên lịch và số liên kết trên Link cửa hàng. Lượt đăng được tính theo từng nền tảng khi bạn xác nhận bài đăng. Với mọi gói, kể cả Business, mỗi tài khoản đã kết nối đăng được tối đa 15 bài mỗi ngày trên mỗi nền tảng, và TikTok nhận tối đa 5 bản nháp mỗi tài khoản mỗi ngày.

Nội dung và trách nhiệm
- Bạn vẫn sở hữu quyền đối với nội dung tải lên và cho phép dịch vụ tạo bản sao tạm thời, chuyển đổi định dạng và gửi nội dung đến nhà cung cấp AI, nhà cung cấp kết nối mạng xã hội và các nền tảng bạn chọn, chỉ trong phạm vi cần thiết để thực hiện yêu cầu của bạn.
- Bạn xác nhận có quyền sử dụng và đăng nội dung, nội dung không vi phạm bản quyền, nhãn hiệu, quyền riêng tư hoặc quyền của người khác, và đã có sự đồng ý đối với dữ liệu cá nhân của người khác trong nội dung.
- Bạn chịu trách nhiệm về nội dung và hoạt động từ tài khoản trong phạm vi pháp luật cho phép.
- Không dùng ứng dụng để gửi nội dung rác, lừa đảo, quấy rối hoặc hoạt động trái pháp luật; không can thiệp hệ thống, vượt hạn mức hay biện pháp bảo mật, hoặc sử dụng thông tin đăng nhập hay tài khoản đã kết nối của người khác.
- Link cửa hàng ở chế độ công khai. Không đưa nội dung hoặc liên kết khiêu dâm, bạo lực, thù ghét, gây hiểu lầm hay trái pháp luật lên trang. Mỗi trang có liên kết "Báo cáo nội dung không phù hợp" và PostDee có thể gỡ ngay trang vi phạm các quy định này.
- Nếu cho rằng nội dung vi phạm bản quyền hoặc quyền sở hữu trí tuệ khác, hãy gửi thông tin về tác phẩm và vị trí nội dung đến postdee.support@gmail.com.

Khả năng cung cấp dịch vụ và xóa tài khoản
- Dịch vụ có thể gặp lỗi, chậm hoặc ngừng hoạt động do thiết bị, mạng và nhà cung cấp bên ngoài. Chúng tôi có thể bảo trì, thay đổi, tạm ngừng hoặc chấm dứt một số tính năng trong khi tôn trọng quyền người tiêu dùng và điều khoản cửa hàng.
- Hệ thống có thể từ chối hoặc giới hạn yêu cầu khi bạn không có quyền lợi, đã dùng hết hạn mức, gửi quá nhiều yêu cầu hoặc không vượt qua kiểm tra danh tính.
- Bạn có thể xóa tài khoản trong ứng dụng tại thẻ Tài khoản (nhấn Xóa tài khoản), hoặc yêu cầu xóa tại https://postdee.link/account-deletion hoặc qua email postdee.support@gmail.com.
- Không nội dung nào trong các điều khoản này tước bỏ quyền người tiêu dùng hoặc trách nhiệm mà pháp luật không cho phép miễn trừ.

Thay đổi
- Chúng tôi có thể cải thiện dịch vụ và cập nhật điều khoản khi dịch vụ, nhà cung cấp hoặc pháp luật thay đổi. Đối với thay đổi quan trọng, chúng tôi sẽ thông báo trước trong thời gian hợp lý khi pháp luật yêu cầu.

Liên hệ: postdee.support@gmail.com

Bản đầy đủ bằng tiếng Anh: https://postdee.link/terms/en (có hiệu lực từ ngày 24 tháng 12 năm 2026)''';

const _termsFilipino =
    '''Sa paggamit ng PostDee, sumasang-ayon ka sa mga sumusunod na tuntunin at sa patakaran sa privacy. Kung hindi ka sang-ayon, huwag gamitin ang serbisyo.

Sino ang maaaring gumamit ng PostDee
- Dapat umabot ka na sa legal na edad ayon sa batas ng bansang tinitirhan mo at hindi bababa sa 18, o 20 sa Thailand. Hindi bukas ang PostDee sa mga menor de edad, at hihilingin ng app na kumpirmahin mo ito bago ka magsimulang gumamit.
- Kung ginagamit mo ang PostDee para sa tindahan, kumpanya, o ibang tao, kinukumpirma mong may pahintulot kang kumilos para sa kanila.
- Available ang PostDee sa Thailand, iba pang bansang kasapi ng ASEAN, Australia, New Zealand, United Arab Emirates, Qatar, Kuwait, Sri Lanka, Japan, Hong Kong, Bahamas, Solomon Islands, Vanuatu, Federated States of Micronesia, Papua New Guinea, Belize, Mexico, Colombia, Chile, Dominican Republic, Panama, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brazil, Fiji, Tonga, Samoa, Maldives, Trinidad and Tobago, Bermuda, Cayman Islands, Saint Kitts and Nevis, Dominica, Turks and Caicos Islands, Antigua and Barbuda, Saint Lucia, British Virgin Islands at Grenada, kung saan nada-download ang app sa App Store o Google Play. Hindi pa ito bukas sa ibang bansa.

Account at seguridad
- Magbigay ng tamang impormasyon, panatilihing ligtas ang device, sign-in account, at mga social account, at huwag hayaang gamitin ng iba ang naka-sign in mong account.
- Ikonekta lamang ang mga social account na kontrolado mo, sa pamamagitan ng pag-sign in at pagbibigay ng pahintulot sa mismong pahina ng platform. Hindi nagtatago ang PostDee ng password ng mga social account.
- Isang PostDee account lamang ang maaaring konektado sa isang social account sa bawat pagkakataon. Kapag ikinonekta ng ibang miyembro ang parehong account at kinumpirma ang paglipat, makakansela ang mga post mo na naghihintay pa lamang ipadala sa account na iyon at aabisuhan ka nang hindi sinasabi kung sino ang naglipat. Kung hindi ikaw ang naglipat, ikonekta itong muli sa pahinang “Ikonekta ang mga channel”.
- Naka-grupo ang mga social account sa mga account set, gaya ng "Account 1" at "Account 2", at bawat set ay may isang account bawat platform. May 1 set ang bawat plan. Makakabili ang Pro ng 1 pang set at ang Business ng hanggang 5 pa, buwan-buwan sa presyong ipinapakita ng store (kapag available na); hindi makakabili ng set ang Basic at Starter. Isang set lang ang pinupuntahan ng bawat post. Ang muling pag-post ng parehong clip sa ilang account ay dapat sumunod sa patakaran ng bawat platform at ikaw ang mananagot dito.
- Ipaalam agad sa postdee.support@gmail.com kung sa tingin mo ay ginamit ang account mo nang walang pahintulot.

Paggamit ng serbisyo
- Gamitin lamang ang app para mag-post ng nilalamang may karapatan kang i-publish.
- Sundin ang batas at mga patakaran ng bawat nakakonektang social platform.
- Ikaw mismo ang dapat pumili ng mga channel at suriin ang paraan ng pagpapadala sa bawat channel bago magkumpirma. Hindi pumipili ng mga channel ang app para sa iyo.
- Direktang napo-post ang mga TikTok post kung ginawang available ng PostDee. Sa mga bayad na plan, pampubliko ang post. Sa libreng plan, ikaw ang pipili kung sino ang makakakita ng bawat post dahil hinihingi ito ng TikTok. Pagkatapos ng bayad na plan, mananatiling pampubliko ang mga post hanggang ikonekta mong muli ang account. Pipiliin mo kung papayagan ang comment, Duet, at Stitch mula sa mga opsyong ibinibigay ng TikTok sa account sa oras na iyon, sasabihin kung komersyal na content ito, at dapat kumpirmahin ang mga karapatan sa musika at kaugnay na tuntunin bago ipadala. Maaaring matagalan ang resulta habang pinoproseso ng TikTok ang post. Habang naka-off ang direktang pag-post, ipinapadala ng app ang clip bilang draft para ikaw ang tumapos sa TikTok.
- Pampubliko ang mga YouTube Shorts post. Sasagot ka sa mga tanong tungkol sa content para sa mga bata at mga larawan o audio na gawa ng AI na mukhang totoo.
- Pampublikong nagpo-post ang Instagram, Facebook Page Reels, at Threads (para sa mga bayad na plan) sa nakakonektang account. May opsyon ang Instagram na i-share sa feed. Kung hindi pa matukoy ang paraan ng pagpapadala, huwag kumpirmahin ang post.
- Ang mga reminder channel (kapag naka-on) ay para sa mga personal na Instagram account, Facebook profile at Facebook group na hindi kayang i-post ng PostDee nang awtomatiko, sa bawat plan. Kapag oras na, nagpapaalala lang ang PostDee: ikaw mismo ang magpo-post sa app na iyon at responsable ka sa ipino-post mo, saka sumagot sa PostDee sa loob ng 7 araw kung nai-post mo o hindi. Hindi sinusuri ng PostDee kung talagang lumabas ang post, at hindi na mababago ang sagot pagkatapos.
- Nakadepende ang resulta sa account, sa platform na patutunguhan, at sa mga pag-aprubang ibinibigay ng platform na iyon sa PostDee. Hindi ipinapangako ng PostDee na aaprubahan, ipapakita, o pananatilihin ng platform ang content mo.
- Dapat nasa hinaharap ang oras ng naka-iskedyul na post: hanggang 10 araw para sa Starter, hanggang 15 araw para sa Pro, at hanggang 30 araw para sa Business. Ang pagtatakda ng bagong oras o pagbabago ng iskedyul ay batay sa mga benepisyong kasama sa kasalukuyang plan mo. Mananatili ang orihinal na oras ng mga post na natanggap na sa pila kahit magbago ang mga tuntunin o lumipat ka sa mas mababang plan.
- Maaaring maantala o hindi maipadala ang mga naka-iskedyul na post. Suriin ang status matapos ang nakatakdang oras, lalo na para sa komersyal na post o post na kailangang maipadala sa tamang oras.

AI
- Ginagawa ang mga AI caption ng panlabas na AI provider, kabilang ang Google, at maaaring gumamit ng panlabas na transcription provider bilang alternatibo. Maaaring mali, may kinikilingan, kulang, o hindi angkop ang resulta ng AI.
- Dapat mong suriin ang mga katotohanan, katumpakan, mga karapatan sa content, at pagiging angkop bago i-publish. Huwag umasa sa resulta ng AI bilang propesyonal na payo kapag maaaring makapinsala ang pagkakamali.

Mga lokal na draft
- Nasa lokal na storage lamang ng app ang mga draft ng post. Hindi sila mga post sa server, hindi nagsi-sync sa ibang device, at hindi gumagamit ng post credit.
- Sa iOS, maaaring i-back up ng operating system ang mga draft file depende sa mga setting; naka-off ang app backup sa Android app. Maaaring hindi mabura ng pagbura ng account ang mga kopyang nasa device lamang o nasa backup.
- Ang “draft” sa TikTok ay nangangahulugang ipinapadala ang clip sa TikTok para itago bilang draft matapos mong kumpirmahin, kaya ina-upload ito, ipinipila, gumagamit ng quota, at ipinapadala sa mga provider, na iba sa lokal na PostDee draft.

Mga plan at pagbabayad
- May Basic, Starter, Pro, at Business plan ang PostDee. Ang mga benepisyo, quota, at presyong nalalapat ay makikita sa app o store sa oras ng pagbili.
- Ang miyembrong Basic na nag-verify ng numero ng telepono ay makakatanggap ng libreng welcome credit (post credit at AI caption credit) nang isang beses, magagamit sa loob ng 30 araw at hindi napupunan bawat buwan. Isang beses lang ito matatanggap ng bawat numero ng telepono, kahit burahin ang account at mag-sign up ulit. Makikita sa app ang dami ng credit.
- Sa Apple App Store o Google Play ginagawa ang mga pagbili. Hindi direktang tumatanggap ang PostDee ng detalye ng payment card.
- Maaaring awtomatikong mag-renew ang subscription ayon sa mga tuntunin ng store. Maaari mong pamahalaan o kanselahin ang subscription sa mga setting ng App Store o Google Play account mo.
- Buwanan ang singil ng mga bayad na plan. Wala pang taunang singil sa ngayon. Agad na nagkakabisa ang paglipat sa mas mataas na plan; ang paglipat sa mas mababang plan ay nagkakabisa kapag natapos ang panahong nabayaran mo na.
- Kapag bumaba ang bilang ng account set na magagamit mo (halimbawa, kinansela mo ang mga set na binili mo o lumipat ka sa plan na mas kaunti ang pinapayagang set), mananatiling konektado pero naka-lock ang mga sobrang set at hindi ito buburahin. Hindi ipapadala ang mga naka-schedule na post para sa naka-lock na set, at magagamit itong muli kapag sapat na ulit ang set mo. Patuloy na sisingilin ng store ang mga set na binili mo hanggang bawasan o kanselahin mo ang pagbili roon.
- Kasalukuyang walang libreng trial sa App Store o Google Play.
- Ang refund, buwis, panahon ng pagsingil, at hindi nagtagumpay na singil ay sumusunod sa mga patakaran ng store at sa naaangkop na batas.
- Hindi kinakansela ng pagbura ng PostDee account ang subscription sa store. Kanselahin muna ito bago burahin ang account kung ayaw mong mag-renew.
- Kung matagumpay ang pagbili pero hindi pa na-update ang plan, gamitin ang restore purchases o kumontak sa support.
- Walang ginagamit na post credit ang mga post sa reminder channel (kapag naka-on) sa Pro at Business. Sa Basic at Starter, gumagamit ito ng isang credit bawat channel, gaya ng ibang post. Hindi ibinabalik ang nagamit na credit kapag sumagot kang hindi mo nai-post o hindi ka sumagot sa loob ng 7 araw, pero kung hindi naipadala ng PostDee ang paalala, ibinabalik ang credit. Hindi kasama ang mga post sa reminder channel sa limitasyong 15 post bawat araw.
- Maaaring limitahan ng bawat plan ang post credit, AI caption, pag-schedule, at dami ng link sa Store link. Binibilang ang post credit sa bawat platform kapag kinumpirma mo ang post. Sa bawat plan, kasama ang Business, makakapag-post ang bawat nakakonektang account nang hanggang 15 beses bawat araw sa bawat platform, at hanggang 5 draft bawat account bawat araw lang ang tinatanggap ng TikTok.

Content at pananagutan
- Sa iyo pa rin ang mga karapatan sa content na ina-upload mo, at pinapayagan mo ang serbisyo na gumawa ng pansamantalang kopya, mag-convert ng format, at magpadala ng content sa mga AI provider, provider ng social connection, at mga platform na pinili mo, hanggang sa kailangan lamang para sa utos mo.
- Kinukumpirma mong may karapatan kang gamitin at i-publish ang content, na hindi ito lumalabag sa copyright, trademark, privacy, o mga karapatan ng iba, at may pahintulot ka para sa personal na data ng ibang tao na kasama rito.
- Ikaw ang responsable sa content at aktibidad mula sa account mo, sa loob ng mga hangganang pinapayagan ng batas.
- Huwag gamitin ang app sa spam, scam, panliligalig, o ilegal na gawain, panghimasukan ang system, lampasan ang quota o mga hakbang sa seguridad, o gamitin ang sign-in details o nakakonektang account ng ibang tao.
- Pampubliko ang mga Store link page. Huwag maglagay ng sekswal, marahas, mapoot, mapanlinlang o ilegal na nilalaman o link sa mga ito. May link na "Iulat ang hindi angkop na nilalaman" ang bawat pahina, at maaaring agad alisin ng PostDee ang pahinang lumalabag sa mga patakarang ito.
- Kung sa tingin mo ay lumalabag ang anumang content sa copyright o ibang karapatan sa intelektuwal na ari-arian, sabihin sa postdee.support@gmail.com ang detalye ng gawa at kung saan makikita ang content.

Availability at pagbura ng account
- Maaaring magka-error, maantala, o mawalan ng serbisyo dahil sa device, network, at panlabas na provider. Maaari kaming magsagawa ng maintenance, magbago, magsuspinde, o magwakas ng ilang feature habang iginagalang ang mga karapatan ng consumer at tuntunin ng store.
- Maaaring tanggihan o limitahan ng system ang mga request kapag wala kang karapatan sa serbisyo, naubos ang quota mo, masyadong maraming request ang ipinapadala, o hindi pumasa ang pag-verify ng pagkakakilanlan mo.
- Maaari mong burahin ang account sa app sa tab na Account (i-tap ang I-delete ang account), o humiling ng pagbura sa https://postdee.link/account-deletion o sa email na postdee.support@gmail.com.
- Walang anuman sa mga tuntuning ito ang nag-aalis ng mga karapatan ng consumer o pananagutang hindi pinapayagan ng batas na alisin.

Mga pagbabago
- Maaari naming pagbutihin ang serbisyo at i-update ang mga tuntuning ito kapag nagbago ang serbisyo, provider, o batas. Para sa mahahalagang pagbabago, magbibigay kami ng makatuwirang paunang abiso kapag hinihingi ng batas.

Makipag-ugnayan: postdee.support@gmail.com

Buong bersyon sa Ingles: https://postdee.link/terms/en (may bisa mula 24 Disyembre 2026)''';

const _privacyJapanese =
    '''この簡潔なポリシーでは、お客様が動画を選ぶとき、AIでキャプションを作成するとき、SNSアカウントを連携するとき、投稿や予約投稿を行うとき、チームに問い合わせるとき、プランを管理するときに、PostDeeがどのような情報を、なぜ使用し、誰がそれを受け取るのかを説明します。

収集する情報
- Googleのログインサービスを通じてログインに使用するアカウントとメールアドレス：ユーザーID、表示名、プロフィール写真、メールアドレスと電話番号が認証済みかどうか。電話番号とワンタイムコードは、Googleのログインサービスが取り扱います。
- お客様が年齢要件を満たしていることを確認した日時。生年月日は収集しません。
- 投稿または予約投稿のためにアップロードする動画とキャプション（動画から取り出した音声や静止画、ハッシュタグ、テンプレート、カバー画像、透かしの設定を含みます）
- 投稿の詳細：お客様が選択したプラットフォームと配信方法、日時、キューの状態、成功またはエラーの結果
- 連携済みのSNSアカウント：プラットフォーム、アカウントの表示名、アカウントID、外部のSNS連携事業者が発行する連携ID。PostDeeはSNSアカウントのパスワードを保存しません。これには、各アカウントが属するアカウントセットと、お客様がセットに付けた名前も含まれます。
- リマインダーチャンネル（有効な場合）：チャンネルに付けた名前と種類（Instagramの個人アカウント、Facebookのプロフィール、Facebookグループ）、リマインダーを送った時刻、投稿した・投稿しなかったというお客様の回答と回答した時刻、および端末のアプリが対応している機能の一覧（リマインダー投稿を完了できるかなど）
- プランと購入：お客様のプラン、メンバーシップの状態、期間の終了日、App StoreまたはGoogle Playからの購入イベント、さらにお客様が使用した投稿クレジットとAIキャプションクレジット。PostDeeは決済カードの情報を直接受け取りません。
- お客様がサポートチャットで送信したメッセージ、スタンプ、画像（画像に含まれるGPS位置情報などの付加情報は保存前に削除されます）、チームからの返信、会話の状態、さらに通知を許可した場合は通知の送信に使うデバイスのコード、デバイスのプラットフォーム、アプリの言語
- 利用状況の計測とエラーレポート（ログイン、動画の選択、投稿結果、アプリのエラーなど）。アプリが独自に定義するイベントには、動画の内容、キャプション、メールアドレスは含まれません。アプリでGoogleのサービスが有効な場合、これは自動的に行われ、現時点ではアプリにこれをオフにする個別のスイッチはありません。
- AIキャプションの文体：トーン、長さ、絵文字の選択、およびアカウントセットとキャプションの言語ごとに最大3件のキャプション例（お客様が編集したAIキャプションから学習したもの、またはお客様が追加したもの）。これらはお客様のPostDeeアカウントに保存されるため、どのスマートフォンでも使用できます。アプリは、保存前にハッシュタグ、リンク、メールアドレス、電話番号を取り除き、記憶機能がオンの間はキャプションのリクエストとともにキャプション例を外部のAI事業者に送信し、文体の画面でキャプション例を削除できるようにし、お客様がアカウントを削除するとキャプション例を削除します。また、アプリはキャプションの本文を送信せずに、お客様がAIキャプションをどの程度編集したかを数えます。
- 過剰なリクエストの制限、セキュリティ、トラブルシューティングに必要なお客様のIPアドレスとリクエストの詳細

このデバイス上の下書き
- 下書きを保存すると、アプリは動画、カバー画像、下書きの詳細を、ログイン中のアカウントごとに分けて、アプリ自身のストレージにコピーします。
- 下書きを保存しても、PostDeeのサーバーへのアップロード、プラットフォームへの送信、キューへの追加は行われず、投稿枠も一切消費しません。
- 下書きはデバイス間で同期されませんが、設定によってはオペレーティングシステムのバックアップに含まれる場合があります。iOSではデバイスまたはiCloudのバックアップに含まれる場合がありますが、Androidアプリではアプリのバックアップがオフになっています。
- アプリは、投稿と下書きの小さなプレビュー画像（カバーまたはクリップのフレームから作成）を、このデバイス上のアプリのストレージにアカウントごとに分けて保存します。これにより、クリップを再度読み込まなくても一覧にすぐ表示されます。このデバイス上の画像は下書きと同じバックアップのルールに従い、アプリでアカウントを削除すると削除されます。投稿を確定すると、アプリはその投稿の小さなプレビュー画像（約288x512ピクセル）も、投稿とともに保存するためにアップロードします。「データの保持と削除」をご覧ください。下書きの画像はどこにも送信されません。
- アプリは、PostDeeが投稿を送信キューに受け付けた後に下書きの削除を試みます。投稿がキューに受け付けられる前にいずれかの手順が失敗した場合、下書きは保持されます。ファイルを削除できない場合、アプリはそのファイルがデバイス上に残っている可能性があることを警告します。
- TikTokへの直接投稿がオフになっている間は、代わりにアプリが動画を下書きとしてTikTokに送信します。これはローカルの下書きではありません。お客様が確定すると、動画はアップロードされ、キューに追加され、利用枠を消費し、お客様の指示どおりに送信されます。

データの利用目的
- お客様のログイン、プランの利用権限の確認、不正アクセスの防止のため
- お客様の動画をアップロードし、お客様が選択したプラットフォームへの投稿と予約投稿を行い、それらを追跡して配信結果をお知らせするため
- 時間になったらリマインダーチャンネルにご自身で投稿するようお知らせし、クリップとキャプションを端末のアプリに渡し、お客様の回答を記録するため（有効な場合）
- お客様が選択したクリップからAIでキャプションを作成し、テンプレート、カレンダー、利用枠、配信状況を表示するため
- サポートチャットでのご質問への回答、サービスの状況に関するお知らせの表示、購入、購入の復元、更新、解約の処理のため
- アプリの安定性の測定、エラーの検出、過剰なリクエストの制限、サービスの安全の確保、アカウント削除のリクエストの処理のため

AIと外部事業者
- AIキャプション機能を使用すると、キャプション、ハッシュタグ、フックの作成を支援するために、クリップの音声とクリップから取り出した静止画が、Googleを含む外部のAI事業者に送信されます。スマートモードでは、オンになっている場合、クリップのプレビュー動画も送信されることがあります。
- キャプションを作成する予備の方法として、音声をテキストに変換するために、クリップの音声が外部の文字起こし事業者に送信されることがあります。
- 自動チャットヘルパーは初期設定ではオフです。チームがオンにした場合、返信の下書きを作成するために、お客様の直近最大20件のサポートチャットのメッセージ、お客様のプラン、直近5件の投稿の状態、有効なサービスのお知らせが外部のAI事業者に送信されることがあります。メッセージ内のメールアドレス、タイ形式の電話番号、長い数字は送信前に置き換えられますが、それ以外にお客様が入力した内容はそのまま送信されます。画像はこの事業者に送信されません。
- AIの結果は、誤っている、不完全である、または文脈に合わない場合があります。使用または投稿する前に必ず確認してください。

データの提供先
- Google：ログイン、利用状況の計測、エラーレポート、通知。外部のエラーレポート事業者（有効な場合）は、個人を識別できる情報やスクリーンショットを含まない、フィルター処理済みの技術的なエラーレポートのみを受け取ります。
- シンガポールのサーバーおよびデータベース事業者、ならびにアップロードされた動画のためのクラウドファイルストレージ事業者。その他の事業者は、他の国でデータを処理し、各事業者の規約に基づいてデータを保持する場合があります。現在の事業者の一覧は、postdee.support@gmail.comまでお問い合わせください。
- 外部のSNS連携事業者は、お客様が選択したTikTok、YouTube、Instagram、Facebook、またはThreadsのアカウントに送信するために、動画、キャプション、カバー、投稿日時、プラットフォームごとの設定を受け取ります。
- リマインダーチャンネルへの投稿（有効な場合）は、外部のSNS連携事業者、Instagram、Facebookのいずれにも送信されません。そのアプリでお客様ご自身が投稿します。
- 購入と購入の復元のための、メンバーシップおよび購入の事業者、App Store、Google Play
- Androidでは、ログインして年齢を確認した後、PostDeeの広告の効果を測定するために、アプリのイベント（インストール、アプリの起動、登録、商品と価格を含む購入）と端末の広告IDをTikTokに送信する場合があります。TikTokはこれらを自社の規約に基づいて利用します。お客様の氏名、メールアドレス、電話番号、動画、キャプションは送信されません。広告IDはAndroidの設定で削除できます。
- 当社は個人情報を第三者に販売しませんが、法令や適法な命令に従うため、危害を防ぐため、または利用規約を執行するために必要な場合は、データを開示することがあります。

データの保持と削除
- アカウント、投稿、連携、プラン、利用枠のデータは、お客様のアカウントが有効な間、またはサービスに必要な期間保持されます。サポートチャットのメッセージは、お客様のアカウントが有効な間保持され、アカウントとともに削除されます。サポートチャットの画像は、送信から30日後、またはアカウントの削除時に削除されます。
- アップロードされた動画とカバーは、AIと投稿のためにクラウドファイルストレージ事業者に保持されます。投稿の動画とカバーのファイルは、成功、一部成功、失敗のいずれの場合も、投稿の処理が終了してから約7日後に自動的に削除されます。キャプションや配信結果などの投稿の詳細は、上記のとおり保持されます。
- どの投稿にも使われていないアップロード済みファイル（投稿として送信されなかったクリップや、AIキャプション作成のためにアップロードしたファイルなど）は、アップロード完了から遅くとも約8日後に自動的に削除されます。
- 各投稿の小さなプレビュー画像（約288x512ピクセル）は同じクラウドファイルストレージ事業者に保持されるため、動画とカバーが削除された後も、どのデバイスでも投稿に画像が表示されます。この画像はアプリ内でのみ表示され、SNSプラットフォームに送信されることはなく、アカウントが削除されるまで保持されます。
- Androidアプリでリマインダー投稿を開くと（有効な場合）、アプリはクリップを一定期間アプリのストレージにダウンロードし、タップしたときにキャプションをクリップボードにコピーし、Instagram、Facebook、Facebook Liteのアプリがインストールされているかを端末上でのみ確認します。確認結果はどこにも送信されません。クリップを投稿先のアプリに直接渡せない場合、アプリは端末のギャラリー（Movies/PostDeeフォルダ）にコピーを保存し、そのコピーはお客様が削除するまで残ります。
- アカウントは、アプリ内でお客様ご自身が削除するか、当社に削除を依頼できます（「お客様の権利」を参照）。削除が成功すると、キュー内の投稿はキャンセルされ、SNSとの連携は解除され、お客様の動画と当社が保持するお客様のデータは削除され（次の項目の記録を除く）、最後にログイン用のアカウントが削除されます。
- アカウントの削除後、内部のアカウントIDと削除が確定した日時は記録として保持されます。メールでのリクエストに基づいてチームがアカウントを削除した場合は、実施者、理由、結果も保持されます。これらの記録には、お客様のメールアドレス、氏名、コンテンツは含まれません。無料プランのメンバーが電話番号を認証すると、システムはその番号から作った一方向のコード（電話番号そのものではありません）と、無料ウェルカムクレジットの日付を保存します。このコードは、同じ番号が無料クレジットを再び受け取れないようにするためだけに、削除されたアカウントとの紐付けを外したうえでアカウントの削除後も保持され、無料ウェルカムクレジットを提供している間保持されます。
- アカウントを削除しても、App StoreまたはGoogle Playのサブスクリプションは解約されません。ストアで別途管理してください。

お客様の権利
- アプリに写真ライブラリへのアクセスと通知の送信を許可するかどうかを選択でき、アプリ内でプロフィールの下書きを編集でき、対応しているSNSアカウントの連携を解除できます。
- 個人データへのアクセスや訂正のリクエスト、または個人データに関するその他のリクエストは、postdee.support@gmail.comまでメールでお送りください。現時点では、これらのリクエストをアプリ内で行う手順はありません。
- アプリの「アカウント」タブで「アカウントを削除」をタップすると、アカウントを削除して、サービスが保持するデータを削除できます（再度ログインが必要な場合があります）。また、アプリを使わずに https://postdee.link/account-deletion またはメール（postdee.support@gmail.com）で削除をリクエストすることもできます。これにより、デバイスにのみ保存されたファイルやバックアップ内のコピーは削除されない場合があるため、下書きの削除やアプリのデータの消去を別途行ってください。
- 下書きページから個々の下書きを削除できます。また、アプリのデータを消去するか、アプリをアンインストールすることで、このデバイスに保存されたデータを消去できます。
- 完全なセキュリティを保証できるシステムはありません。第三者が許可なくお客様のアカウントにアクセスしたと思われる場合は、postdee.support@gmail.comまでお知らせください。
- タイの個人情報保護委員会事務局（PDPC）、またはお住まいの国のデータ保護当局に苦情を申し立てることができます。

年齢と対象国
- PostDeeは、お住まいの国の法律に基づき成年に達しており、かつ18歳以上（タイでは20歳以上）の方のみを対象としており、タイ、その他のASEAN加盟国、オーストラリア、ニュージーランド、アラブ首長国連邦、カタール、クウェート、スリランカ、日本、香港、バハマ、ソロモン諸島、バヌアツ、ミクロネシア連邦、パプアニューギニア、ベリーズ、メキシコ、コロンビア、チリ、ドミニカ共和国、パナマ、グアテマラ、ホンジュラス、エルサルバドル、ボリビア、パラグアイ、エクアドル、ニカラグア、ブラジル、フィジー、トンガ、サモア、モルディブ、トリニダード・トバゴ、バミューダ、ケイマン諸島、セントクリストファー・ネービス、ドミニカ国、タークス・カイコス諸島、アンティグア・バーブーダ、セントルシア、英領ヴァージン諸島、グレナダで、いずれもApp StoreまたはGoogle Playからアプリをダウンロードできる場合に限りご利用いただけます。当社は未成年者からデータを収集することを意図していません。未成年者がサービスを利用していることに気付いた場合は、メールでお知らせください。

変更
- 機能、事業者、または法律が変わった場合、当社は本ポリシーを更新することがあります。重要な変更については、合理的な方法でお知らせします。

お問い合わせ：postdee.support@gmail.com

ポリシー全文：https://postdee.link/privacy/en（2026年12月24日発効）''';

const _termsJapanese =
    '''PostDeeを利用することにより、お客様は以下の規約およびプライバシーポリシーに同意するものとします。同意されない場合は、サービスを利用しないでください。

PostDeeを利用できる方
- お住まいの国の法律に基づき成年に達しており、かつ18歳以上（タイでは20歳以上）である必要があります。PostDeeは未成年者にはご利用いただけません。また、アプリの利用を開始する前に、アプリでこの点を確認していただきます。
- ショップ、会社、または他の人のためにPostDeeを利用する場合、お客様はその相手のために行動する権限を有していることを確認するものとします。
- PostDeeは、タイ、その他のASEAN加盟国、オーストラリア、ニュージーランド、アラブ首長国連邦、カタール、クウェート、スリランカ、日本、香港、バハマ、ソロモン諸島、バヌアツ、ミクロネシア連邦、パプアニューギニア、ベリーズ、メキシコ、コロンビア、チリ、ドミニカ共和国、パナマ、グアテマラ、ホンジュラス、エルサルバドル、ボリビア、パラグアイ、エクアドル、ニカラグア、ブラジル、フィジー、トンガ、サモア、モルディブ、トリニダード・トバゴ、バミューダ、ケイマン諸島、セントクリストファー・ネービス、ドミニカ国、タークス・カイコス諸島、アンティグア・バーブーダ、セントルシア、英領ヴァージン諸島、グレナダで、いずれもApp StoreまたはGoogle Playからアプリをダウンロードできる場合にご利用いただけます。その他の国では、まだ提供していません。

アカウントとセキュリティ
- 正確な情報を提供し、デバイス、ログイン用アカウント、SNSアカウントを安全に保ち、他人にログイン中のお客様のアカウントを使用させないでください。
- 連携するSNSアカウントは、お客様が管理しているものに限り、そのプラットフォーム自身のページでログインして許可を与えることで連携してください。PostDeeはSNSアカウントのパスワードを保存しません。
- 1つのSNSアカウントは、同時に1つのPostDeeアカウントにのみ連携できます。別のメンバーが同じアカウントを連携して移動を確定した場合、そのアカウントへの送信を待っているお客様の投稿はキャンセルされ、お客様には誰が移動したかは知らされずに通知が届きます。お客様が移動していない場合は、チャンネルの連携ページで再度連携してください。
- SNSアカウントは「アカウント1」「アカウント2」などのアカウントセットにまとめられ、各セットにはプラットフォームごとに1つのアカウントが含まれます。すべてのプランに1セットが含まれます。Proプランでは1セット、Businessプランでは最大5セットまで、ストアに表示される価格で月単位で追加購入できます（提供開始後）。BasicプランとStarterプランではセットを追加購入できません。1つの投稿は1つのセットにのみ送信されます。同じクリップを複数のアカウントに再度投稿する場合は、各プラットフォームのルールに従う必要があり、お客様の責任となります。
- アカウントが許可なく使用されたと思われる場合は、速やかにpostdee.support@gmail.comまでお知らせください。

サービスの利用
- アプリは、お客様が公開する権利を有するコンテンツの投稿にのみ使用してください。
- 法令および連携している各SNSプラットフォームのポリシーに従ってください。
- チャンネルはお客様自身が選択し、確定する前に各チャンネルの配信方法を確認する必要があります。アプリがお客様の代わりにチャンネルを選択することはありません。
- TikTokへの投稿は、PostDeeが提供している場合、直接投稿されます。有料プランでは公開で投稿されます。無料プランでは、TikTokの要件により、投稿ごとに誰が見られるかをお客様が選択します。有料プランの終了後は、アカウントを再度連携するまで、投稿は公開のままです。お客様は、その時点でTikTokがそのアカウントに提供する選択肢の中から、コメント、デュエット、スティッチを許可するかどうかを選択し、商用コンテンツかどうかを示し、送信前に音楽の権利と関連する規約を確認する必要があります。TikTokが投稿を処理している間、投稿結果が出るまでに時間がかかる場合があります。直接投稿がオフになっている間は、アプリが動画を下書きとして送信し、お客様がTikTokで投稿を完了します。
- YouTube Shortsへの投稿は公開されます。お客様は、子ども向けのコンテンツと、本物のように見えるAI生成の画像や音声に関する質問に回答します。
- Instagram、Facebook Reels（Facebookページ）、Threads（有料プラン）では、連携済みのアカウントに公開で投稿されます。Instagramには、フィードにもシェアするオプションがあります。配信方法がまだ確定できない場合は、投稿を確定しないでください。
- リマインダーチャンネル（有効な場合）は、PostDeeが自動で投稿できないInstagramの個人アカウント、Facebookのプロフィール、Facebookグループ向けで、すべてのプランで使えます。時間になるとPostDeeはお知らせするだけで、お客様がそのアプリでご自身で投稿し、投稿内容に責任を負います。その後、リマインダーから7日以内に、投稿したか投稿しなかったかをPostDeeで回答してください。PostDeeは投稿が実際に公開されたかを確認せず、回答は後から変更できません。
- 結果は、アカウント、投稿先のプラットフォーム、そのプラットフォームがPostDeeに与える承認によって異なります。PostDeeは、プラットフォームがお客様のコンテンツを承認、表示、または保持することを約束するものではありません。
- 予約投稿は将来の日時に設定する必要があります。Starterでは最大10日先まで、Proでは最大15日先まで、Businessでは最大30日先まで設定できます。新しい日時の設定や予約の変更には、現在のプランの利用権限が適用されます。すでにキューに受け付けられた投稿は、ルールが変わった場合や下位のプランに移行した場合でも、元の日時が維持されます。
- 予約投稿は遅延したり失敗したりすることがあります。特に商用の投稿や時間が重要な投稿は、設定した日時の後に状態を確認してください。

AI
- AIキャプションはGoogleを含む外部のAI事業者によって作成され、予備として外部の文字起こし事業者が使用される場合があります。AIの結果は、誤っている、偏っている、不完全である、または不適切である場合があります。
- 投稿する前に、事実、正確性、コンテンツの権利、適切さを確認する必要があり、誤りによって害が生じるおそれがある場合に、AIの結果を専門的な助言として頼ってはなりません。

ローカルの下書き
- 投稿の下書きは、端末内のアプリのストレージにのみ保存されます。下書きはサーバー上の投稿ではなく、デバイス間で同期されず、投稿クレジットも消費しません。
- iOSでは、設定によってはオペレーティングシステムが下書きファイルをバックアップする場合があります。Androidアプリではアプリのバックアップがオフになっています。アカウントを削除しても、デバイスにのみ保存されたコピーやバックアップ内のコピーは削除されない場合があります。
- TikTokでの「下書き」とは、お客様が確定した後に動画がTikTokに送信され、下書きとして保管されることを意味します。そのため、PostDeeのローカルの下書きとは異なり、アップロードされ、キューに追加され、利用枠を消費し、事業者に送信されます。

プランと支払い
- PostDeeはBasic、Starter、Pro、Businessのプランを提供しています。適用される利用権限、利用枠、価格は、購入時にアプリまたはストアに表示されます。
- 電話番号を認証したBasicメンバーは、無料ウェルカムクレジット（投稿クレジットとAIキャプションクレジット）を1回だけ受け取れます。有効期間は30日間で、毎月補充されることはありません。1つの電話番号で受け取れるのは1回だけで、アカウントを削除して登録し直した場合も同じです。クレジットの数はアプリに表示されます。
- 購入はApple App StoreまたはGoogle Playを通じて行われます。PostDeeは決済カードの情報を直接受け取りません。
- サブスクリプションは、ストアの規約に基づいて自動的に更新される場合があります。サブスクリプションの管理や解約は、App StoreまたはGoogle Playのアカウント設定で行えます。
- 有料プランは月単位で請求されます。現時点では年単位の請求はありません。上位のプランへの変更は直ちに適用され、下位のプランへの変更は支払い済みの期間が終了した時点で適用されます。
- 利用できるアカウントセットの数が減った場合（たとえば、購入したセットを解約した場合や、利用できるセット数が少ないプランに変更した場合）、超過分のセットは削除されず、連携されたままロックされます。ロックされたセットの予約投稿は送信されず、十分なセット数を確保すると、そのセットは再び利用できるようになります。購入したセットの料金は、ストアで数を減らすか解約するまで請求され続けます。
- 現在、App StoreまたはGoogle Playを通じた無料トライアルはありません。
- 返金、税金、請求期間、請求の失敗は、ストアのルールと適用される法律に従います。
- PostDeeアカウントを削除しても、ストアのサブスクリプションは解約されません。更新を望まない場合は、アカウントを削除する前に解約してください。
- 購入が成功したのにプランが更新されない場合は、購入の復元を行うか、サポートにお問い合わせください。
- リマインダーチャンネルへの投稿（有効な場合）は、ProとBusinessでは投稿クレジットを消費しません。BasicとStarterでは、ほかの投稿と同じくチャンネルごとに1クレジットを消費します。投稿しなかったと回答した場合や7日以内に回答しなかった場合、消費したクレジットは戻りませんが、PostDeeがリマインダーを送れなかった場合はクレジットが戻ります。リマインダーチャンネルへの投稿は、1日15件の上限に含まれません。
- 各プランでは、投稿クレジット、AIキャプション、予約投稿、ストアリンクページのリンク数が制限される場合があります。投稿クレジットは、投稿を確定した時点でプラットフォームごとに計算されます。Businessを含むすべてのプランで、連携済みの各アカウントはプラットフォームごとに1日あたり最大15回まで投稿でき、TikTokはアカウントごとに1日あたり最大5件の下書きを受け付けます。

コンテンツと責任
- アップロードしたコンテンツの権利は引き続きお客様が保有し、お客様は、お客様の指示に必要な範囲に限り、サービスが一時的な複製を作成し、形式を変換し、コンテンツをAI事業者、SNS連携事業者、およびお客様が選択したプラットフォームに送信することを許可するものとします。
- お客様は、コンテンツを使用および公開する権利を有すること、コンテンツが著作権、商標、プライバシー、その他の他者の権利を侵害しないこと、およびコンテンツに含まれる他者の個人データについて同意を得ていることを確認するものとします。
- お客様は、法律で認められる範囲内で、お客様のアカウントからのコンテンツと活動について責任を負います。
- スパム、詐欺、嫌がらせ、違法行為にアプリを使用すること、システムを妨害すること、利用枠やセキュリティ対策を回避すること、他人のログイン情報や連携済みアカウントを使用することはしないでください。
- ストアリンクのページは一般に公開されます。性的、暴力的、憎悪的、誤解を招く、または違法なコンテンツやリンクを掲載しないでください。すべてのページに「不適切なコンテンツを報告」リンクがあり、PostDeeはこれらのルールに違反するページを直ちに削除することがあります。
- コンテンツが著作権その他の知的財産権を侵害していると思われる場合は、対象の著作物とコンテンツの所在の詳細を添えて、postdee.support@gmail.comまでお知らせください。

サービスの提供とアカウントの削除
- サービスでは、デバイス、ネットワーク、外部事業者に起因するエラー、遅延、停止が発生することがあります。当社は、消費者の権利とストアの規約を尊重したうえで、一部の機能の保守、変更、一時停止、または終了を行うことがあります。
- 利用権限がない場合、利用枠を使い切った場合、リクエストが多すぎる場合、または本人確認に失敗した場合、システムはリクエストを拒否または制限することがあります。
- アカウントは、アプリの「アカウント」タブで「アカウントを削除」をタップして削除できます。また、https://postdee.link/account-deletion またはメール（postdee.support@gmail.com）で削除をリクエストすることもできます。
- 本規約のいかなる規定も、法律上除外することが認められない消費者の権利または責任を排除するものではありません。

変更
- 当社は、サービスを改善することがあり、サービス、事業者、または法律が変わった場合に本規約を更新することがあります。重要な変更については、法律で求められる場合、合理的な期間をもって事前にお知らせします。

お問い合わせ：postdee.support@gmail.com

規約全文：https://postdee.link/terms/en（2026年12月24日発効）''';

const _privacySpanish =
    '''Esta política resumida explica qué información usa PostDee, por qué y quién la recibe cuando eliges videos, escribes descripciones con IA, conectas cuentas de redes sociales, publicas o programas publicaciones, contactas al equipo y administras tu plan.

Qué información recopilamos
- La cuenta y el correo electrónico que usas para iniciar sesión mediante el servicio de inicio de sesión de Google: tu ID de usuario, tu nombre visible, tu foto de perfil y si tu correo electrónico y tu número de teléfono están verificados. Tu número de teléfono y los códigos de un solo uso los gestiona el servicio de inicio de sesión de Google.
- El momento en que confirmaste que cumples el requisito de edad. No recopilamos tu fecha de nacimiento.
- Los videos y las descripciones que subes para publicar o programar, incluidos el audio o los fotogramas tomados del video, los hashtags, las plantillas, las imágenes de portada y la configuración de marca de agua
- Detalles de las publicaciones: las plataformas y los modos de envío que eliges, las fechas y horas, el estado en la cola y los resultados de éxito o error
- Cuentas de redes sociales conectadas: la plataforma, el nombre visible de la cuenta, los ID de la cuenta y el ID de conexión que emite el proveedor externo de conexión con redes sociales. PostDee no guarda las contraseñas de las cuentas de redes sociales. Esto incluye el conjunto de cuentas al que pertenece cada cuenta y los nombres que les das a tus conjuntos.
- Canales de recordatorio (cuando están activados): el nombre que le das al canal y su tipo (cuenta personal de Instagram, perfil de Facebook o grupo de Facebook), la hora en que se envió el recordatorio, tu respuesta de que publicaste o no publicaste y la hora en que respondiste, y la lista de funciones que admite la app en tu dispositivo, como si puede terminar una publicación con recordatorio
- Planes y compras: tu plan, el estado de tu membresía, la fecha de fin del período y los eventos de compra de la App Store o Google Play, además de los créditos de publicación y los créditos de descripciones con IA que usas. PostDee no recibe directamente los datos de tu tarjeta de pago.
- Mensajes, stickers e imágenes que envías en el chat de soporte (los datos adicionales de una imagen, como su ubicación GPS, se eliminan antes de guardarla), las respuestas del equipo y el estado de la conversación, además de un código del dispositivo para enviarte notificaciones, la plataforma de tu dispositivo y el idioma de la app cuando permites las notificaciones
- Medición de uso e informes de errores, como el inicio de sesión, la selección de videos, los resultados de las publicaciones y los errores de la app. Los eventos que define la propia app no incluyen el contenido de los videos, las descripciones ni las direcciones de correo electrónico. Cuando los servicios de Google están activados en la app, esto funciona automáticamente y la app todavía no tiene un interruptor aparte para desactivarlo.
- Estilo de escritura de las descripciones con IA: tus opciones de tono, longitud y emojis, y hasta 3 descripciones de ejemplo por conjunto de cuentas e idioma de la descripción, aprendidas de descripciones con IA que editas o que agregas tú. Se guardan con tu cuenta de PostDee para que puedas usarlas en cualquier teléfono. La app quita los hashtags, enlaces, direcciones de correo electrónico y números de teléfono antes de guardarlas, envía los ejemplos al proveedor externo de IA con las solicitudes de descripciones mientras la función de recordar está activada, te permite eliminarlos en la pantalla de estilo de escritura y los elimina cuando eliminas tu cuenta. La app también cuenta cuánto editas las descripciones con IA, sin enviar el texto de la descripción.
- Tu dirección IP y los detalles de las solicitudes necesarios para los límites de solicitudes, la seguridad y la solución de problemas

Borradores en este dispositivo
- Cuando guardas un borrador, la app copia el video, la imagen de portada y los detalles del borrador en su propio almacenamiento, por separado para cada cuenta con sesión iniciada.
- Guardar un borrador no lo sube a los servidores de PostDee, no lo envía a ninguna plataforma, no lo agrega a la cola ni usa cuota de publicaciones.
- Los borradores no se sincronizan entre dispositivos, pero pueden incluirse en las copias de seguridad del sistema operativo según tu configuración: en iOS pueden formar parte de una copia de seguridad del dispositivo o de iCloud, mientras que la app de Android tiene desactivada la copia de seguridad de la app.
- La app guarda imágenes de vista previa pequeñas de tus publicaciones y borradores (hechas a partir de la portada o de un fotograma del clip) en su almacenamiento en este dispositivo, separadas por cuenta, para que las listas las muestren de inmediato sin volver a cargar el clip. Las imágenes en este dispositivo siguen las mismas reglas de copia de seguridad que los borradores y se eliminan cuando eliminas tu cuenta en la app. Cuando confirmas una publicación, la app también sube una imagen de vista previa pequeña de esa publicación (de unos 288x512 píxeles) para guardarla con la publicación; consulta Conservación y eliminación de datos. Las imágenes de los borradores no se envían a ningún lado.
- La app intenta eliminar el borrador después de que PostDee acepta la publicación en la cola de envío. Si un paso falla antes de que la publicación se acepte en la cola, el borrador se conserva. Si no se puede eliminar un archivo, la app te avisa que puede seguir en el dispositivo.
- Mientras la publicación directa en TikTok está desactivada, la app envía el clip a TikTok como borrador. No es un borrador local. Una vez que confirmas, el video se sube, entra en la cola, usa cuota y se envía según tus instrucciones.

Cómo usamos tus datos
- Para iniciar tu sesión, verificar los beneficios de tu plan y evitar accesos no autorizados
- Para subir tus videos, publicar y programar publicaciones en las plataformas que elijas, darles seguimiento e informarte los resultados del envío
- Para recordarte que publiques tú mismo en tus canales de recordatorio cuando sea la hora, pasar el clip y la descripción a la app de tu dispositivo y registrar tu respuesta (cuando está activado)
- Para escribir descripciones con IA a partir de los clips que elijas, y mostrar plantillas, el calendario, las cuotas y el estado de envío
- Para responder preguntas en el chat de soporte, mostrar avisos sobre el estado del servicio y gestionar compras, restauraciones, renovaciones y cancelaciones
- Para medir la estabilidad de la app, detectar errores, aplicar límites de solicitudes, mantener seguro el servicio y atender las solicitudes de eliminación de cuenta

IA y proveedores externos
- Cuando usas el asistente de descripciones con IA, el audio del clip y los fotogramas tomados de él se envían a un proveedor externo de IA, incluido Google, para ayudar a escribir descripciones, hashtags y ganchos. En el modo Smart, cuando está activado, también se puede enviar un video de vista previa del clip.
- El audio del clip puede enviarse a un proveedor externo de transcripción para convertir la voz en texto como forma alternativa de escribir descripciones.
- El asistente automático del chat está desactivado de forma predeterminada. Si el equipo lo activa, hasta tus últimos 20 mensajes del chat de soporte, tu plan, el estado de tus últimas 5 publicaciones y los avisos de servicio activos pueden enviarse a un proveedor externo de IA para redactar una respuesta. Las direcciones de correo electrónico, los números de teléfono con formato de Tailandia y los números largos de los mensajes se reemplazan antes del envío, pero todo lo demás que escribiste se envía tal como lo escribiste. Las imágenes del chat no se le envían.
- Los resultados de la IA pueden ser incorrectos, incompletos o inadecuados para el contexto. Revísalos siempre antes de usarlos o publicarlos.

Quién recibe tus datos
- Google: inicio de sesión, medición de uso, informes de errores y notificaciones. Un proveedor externo de informes de errores (cuando está activado) recibe solo informes técnicos de errores filtrados, sin datos que te identifiquen ni capturas de pantalla.
- Un proveedor de servidores y bases de datos en Singapur, y un proveedor de almacenamiento de archivos en la nube para los videos subidos. Otros proveedores pueden procesar datos en otros países y conservarlos según sus propios términos. Puedes pedir la lista actual de proveedores en postdee.support@gmail.com.
- Un proveedor externo de conexión con redes sociales recibe el video, la descripción, la portada, la hora de publicación y la configuración de cada plataforma para enviarlos a la cuenta de TikTok, YouTube, Instagram, Facebook o Threads que elijas.
- Las publicaciones en canales de recordatorio (cuando están activados) no se envían al proveedor externo de conexión con redes sociales, a Instagram ni a Facebook. Tú las publicas en esa app.
- Un proveedor de membresías y compras, la App Store y Google Play, para compras y restauraciones
- En Android, después de que inicies sesión y confirmes tu edad, la app puede enviar a TikTok eventos de la app (instalación, apertura de la app, registro y compras con el producto y el precio) y el ID de publicidad de tu dispositivo para medir los anuncios de PostDee. TikTok los usa según sus propios términos. No se envían tu nombre, correo electrónico, número de teléfono, videos ni descripciones. Puedes eliminar el ID de publicidad en la configuración de Android.
- No vendemos información personal a terceros, pero podemos divulgar datos cuando sea necesario para cumplir la ley o una orden legal, evitar daños o hacer cumplir los términos del servicio.

Conservación y eliminación de datos
- Los datos de la cuenta, las publicaciones, las conexiones, el plan y la cuota se conservan mientras tu cuenta esté activa o mientras el servicio los necesite. Los mensajes del chat de soporte se conservan mientras tu cuenta esté activa y se eliminan con ella. Las imágenes del chat se eliminan 30 días después de enviarse, o cuando se elimina tu cuenta.
- Los videos y las portadas subidos se guardan con el proveedor de almacenamiento de archivos en la nube para la IA y la publicación. Los archivos de video y portada de una publicación se eliminan automáticamente unos 7 días después de que la publicación termina, ya sea que haya tenido éxito, éxito parcial o haya fallado. Los detalles de la publicación, como la descripción y los resultados del envío, se conservan como se describe arriba.
- Los archivos subidos que ninguna publicación usa (por ejemplo, un clip que nunca se envió como publicación o un archivo subido para escribir descripciones con IA) se eliminan automáticamente a más tardar unos 8 días después de que terminó la subida.
- Una imagen de vista previa pequeña de cada publicación (de unos 288x512 píxeles) se guarda con el mismo proveedor de almacenamiento de archivos en la nube, para que la publicación siga mostrando una imagen en todos los dispositivos después de que se eliminen su video y su portada. Solo se muestra en la app, nunca se envía a las plataformas sociales y se conserva hasta que se elimina la cuenta.
- Cuando abres una publicación con recordatorio en la app de Android (cuando está activado), la app descarga el clip en su almacenamiento por un tiempo, copia la descripción al portapapeles cuando tocas y comprueba solo en el dispositivo si la app de Instagram, Facebook o Facebook Lite está instalada, sin enviar el resultado a ningún lado. Si el clip no puede ir directo a la app de destino, la app guarda una copia en la galería del dispositivo (la carpeta Movies/PostDee), que queda ahí hasta que la elimines.
- Puedes eliminar tu cuenta tú mismo en la app o pedirnos que la eliminemos (consulta Tus derechos). Cuando una eliminación se completa, se cancelan las publicaciones en cola, se quitan las conexiones con redes sociales, se eliminan tus videos y los datos que guardamos sobre ti (excepto los registros del punto siguiente), y la cuenta de inicio de sesión se elimina al final.
- Después de eliminar una cuenta, el ID interno de la cuenta y la hora en que se confirmó la eliminación se conservan como registro. Cuando el equipo elimina una cuenta por una solicitud por correo electrónico, también se conserva quién lo hizo, el motivo y el resultado. Estos registros no contienen tu dirección de correo electrónico, tu nombre ni tu contenido. Cuando un miembro del plan gratuito verifica un número de teléfono, el sistema guarda un código de un solo sentido creado a partir de ese número (no el número en sí) junto con las fechas de los créditos de bienvenida gratuitos. Este código se conserva después de eliminar la cuenta, sin vínculo con la cuenta eliminada, solo para que el mismo número no pueda recibir de nuevo los créditos gratuitos, y se conserva mientras se ofrezcan los créditos de bienvenida gratuitos.
- Eliminar tu cuenta no cancela tu suscripción de la App Store o Google Play. Adminístrala por separado en la tienda.

Tus derechos
- Puedes elegir si la app puede acceder a tu galería de fotos y enviarte notificaciones, editar el borrador de tu perfil en la app y desconectar las cuentas de redes sociales compatibles.
- Envía por correo electrónico a postdee.support@gmail.com tus solicitudes para acceder a tus datos personales o corregirlos, u otras solicitudes sobre ellos. Todavía no hay pasos dentro de la app para estas solicitudes.
- Puedes eliminar tu cuenta en la app, en la pestaña Cuenta (toca Eliminar cuenta), para eliminar los datos que guarda el servicio (es posible que debas iniciar sesión de nuevo), o solicitar la eliminación sin la app en https://postdee.link/account-deletion o por correo a postdee.support@gmail.com. Esto puede no eliminar los archivos guardados solo en tu dispositivo ni las copias en copias de seguridad, así que deberías eliminar los borradores o borrar los datos de la app por separado.
- Puedes eliminar borradores individuales desde la página de borradores, y borrar los datos guardados en este dispositivo borrando los datos de la app o desinstalándola.
- Ningún sistema puede garantizar una seguridad total. Si crees que alguien accedió a tu cuenta sin permiso, avísanos en postdee.support@gmail.com.
- Puedes presentar una queja ante la Oficina del Comité de Protección de Datos Personales (PDPC) de Tailandia, o ante la autoridad de protección de datos del país donde vives.

Edad y países
- PostDee es solo para personas que hayan alcanzado la mayoría de edad según la ley del país donde viven y tengan al menos 18 años (20 en Tailandia), y solo está disponible en Tailandia, otros países miembros de la ASEAN, Australia, Nueva Zelanda, los Emiratos Árabes Unidos, Catar, Kuwait, Sri Lanka, Japón, Hong Kong, las Bahamas, las Islas Salomón, Vanuatu, los Estados Federados de Micronesia, Papúa Nueva Guinea, Belice, México, Colombia, Chile, la República Dominicana, Panamá, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brasil, Fiyi, Tonga, Samoa, Maldivas, Trinidad y Tobago, Bermudas, las Islas Caimán, San Cristóbal y Nieves, Dominica, las Islas Turcas y Caicos, Antigua y Barbuda, Santa Lucía, las Islas Vírgenes Británicas y Granada, en cada caso donde la app se pueda descargar de la App Store o Google Play. No tenemos la intención de recopilar datos de menores. Si descubres que un menor está usando el servicio, avísanos por correo electrónico.

Cambios
- Podemos actualizar esta política cuando cambien las funciones, los proveedores o la ley, y daremos un aviso razonable sobre los cambios importantes.

Contacto: postdee.support@gmail.com

Política completa (en inglés): https://postdee.link/privacy/en (vigente desde el 24 de diciembre de 2026)''';

const _termsSpanish =
    '''Al usar PostDee, aceptas los siguientes términos y la política de privacidad. Si no estás de acuerdo, por favor no uses el servicio.

Quién puede usar PostDee
- Debes haber alcanzado la mayoría de edad según la ley del país donde vives y tener al menos 18 años (20 en Tailandia). PostDee no está disponible para menores, y la app te pide que lo confirmes antes de empezar a usarla.
- Si usas PostDee para una tienda, una empresa u otra persona, confirmas que tienes la autoridad para actuar en su nombre.
- PostDee está disponible en Tailandia, otros países miembros de la ASEAN, Australia, Nueva Zelanda, los Emiratos Árabes Unidos, Catar, Kuwait, Sri Lanka, Japón, Hong Kong, las Bahamas, las Islas Salomón, Vanuatu, los Estados Federados de Micronesia, Papúa Nueva Guinea, Belice, México, Colombia, Chile, la República Dominicana, Panamá, Guatemala, Honduras, El Salvador, Bolivia, Paraguay, Ecuador, Nicaragua, Brasil, Fiyi, Tonga, Samoa, Maldivas, Trinidad y Tobago, Bermudas, las Islas Caimán, San Cristóbal y Nieves, Dominica, las Islas Turcas y Caicos, Antigua y Barbuda, Santa Lucía, las Islas Vírgenes Británicas y Granada, en cada caso donde la app se pueda descargar de la App Store o Google Play. Todavía no está disponible en otros países.

Cuenta y seguridad
- Proporciona información correcta, mantén seguros tu dispositivo, tu cuenta de inicio de sesión y tus cuentas de redes sociales, y no permitas que otras personas usen tu sesión.
- Conecta solo cuentas de redes sociales que controles, iniciando sesión y dando permiso en la propia página de esa plataforma. PostDee no guarda las contraseñas de las cuentas de redes sociales.
- Una cuenta de red social solo puede estar conectada a una cuenta de PostDee a la vez. Si otro miembro conecta la misma cuenta y confirma el traslado, se cancelan tus publicaciones que todavía esperan enviarse a esa cuenta, y recibes un aviso sin que se te diga quién la trasladó. Si no la trasladaste tú, vuelve a conectarla en la página Conectar canales.
- Las cuentas de redes sociales se agrupan en conjuntos de cuentas, como "Cuenta 1" y "Cuenta 2", cada uno con una cuenta por plataforma. Todos los planes incluyen 1 conjunto. Pro puede comprar 1 conjunto más y Business hasta 5 más, de forma mensual al precio que muestra la tienda (cuando esté disponible); Basic y Starter no pueden comprar conjuntos. Una publicación va a un solo conjunto. Publicar el mismo clip de nuevo en varias cuentas debe cumplir las reglas de cada plataforma y es tu responsabilidad.
- Avisa rápidamente a postdee.support@gmail.com si crees que tu cuenta se usó sin permiso.

Uso del servicio
- Usa la app solo para publicar contenido que tengas derecho a publicar.
- Cumple la ley y las políticas de cada plataforma social conectada.
- Debes elegir tú los canales y revisar el modo de envío de cada canal antes de confirmar. La app no elige los canales por ti.
- Las publicaciones de TikTok salen directamente cuando PostDee lo haya habilitado. En los planes de pago son públicas. En el plan gratis, eliges quién puede ver cada publicación, porque TikTok lo exige. Cuando termina un plan de pago, las publicaciones siguen siendo públicas hasta que vuelvas a conectar la cuenta. Eliges si se permiten los comentarios, Dúo y Stitch entre las opciones que TikTok le da a esa cuenta en ese momento, indicas si es contenido comercial y debes confirmar los derechos de la música y los términos correspondientes antes de enviar. Los resultados de la publicación pueden tardar mientras TikTok la procesa. Mientras la publicación directa está desactivada, la app envía el clip como borrador para que termines de publicarlo en TikTok.
- Las publicaciones de YouTube Shorts son públicas. Respondes preguntas sobre contenido para niños y sobre imágenes o audio hechos con IA que parecen reales.
- Instagram, los Reels de una página de Facebook y Threads (planes de pago) publican de forma pública en la cuenta conectada. Instagram tiene la opción de compartir en el feed. Si todavía no se puede determinar el modo de envío, no confirmes la publicación.
- Los canales de recordatorio (cuando están activados) son para cuentas personales de Instagram, perfiles de Facebook y grupos de Facebook en los que PostDee no puede publicar automáticamente, en todos los planes. Cuando es la hora, PostDee solo te lo recuerda: tú publicas en esa app y eres responsable de lo que publicas, y luego respondes en PostDee dentro de los 7 días si publicaste o no. PostDee no comprueba si la publicación salió, y la respuesta no se puede cambiar después.
- Los resultados dependen de la cuenta, la plataforma de destino y las aprobaciones que esa plataforma da a PostDee. PostDee no promete que una plataforma vaya a aprobar, mostrar o conservar tu contenido.
- Las publicaciones programadas deben configurarse para una hora futura: Starter permite hasta 10 días de anticipación, Pro hasta 15 días y Business hasta 30 días. Configurar una nueva hora o reprogramar usa los beneficios de tu plan actual. Las publicaciones ya aceptadas en la cola conservan su hora original si las reglas cambian o si cambias a un plan inferior.
- Las publicaciones programadas pueden retrasarse o fallar. Revisa su estado después de la hora configurada, sobre todo en publicaciones comerciales o con horario crítico.

IA
- Las descripciones con IA las escribe un proveedor externo de IA, incluido Google, y se puede usar un proveedor externo de transcripción como respaldo. Los resultados de la IA pueden ser incorrectos, sesgados, incompletos o inadecuados.
- Debes verificar los hechos, la exactitud, los derechos sobre el contenido y su idoneidad antes de publicar, y no debes basarte en los resultados de la IA como asesoramiento profesional cuando un error podría causar daños.

Borradores locales
- Los borradores de publicaciones se guardan solo en el almacenamiento local de la app. No son publicaciones en el servidor, no se sincronizan entre dispositivos y no usan créditos de publicación.
- En iOS, el sistema operativo puede hacer copias de seguridad de los archivos de borradores según tu configuración; la app de Android tiene desactivada la copia de seguridad de la app. Eliminar tu cuenta puede no eliminar las copias guardadas solo en tu dispositivo o en copias de seguridad.
- Un "borrador" en TikTok significa que el clip se envía a TikTok para guardarse como borrador después de que confirmas, así que se sube, entra en la cola, usa cuota y se envía a proveedores, a diferencia de un borrador local de PostDee.

Planes y pagos
- PostDee ofrece los planes Basic, Starter, Pro y Business. Los beneficios, las cuotas y los precios que aplican se muestran en la app o en la tienda al momento de la compra.
- Un miembro de Basic que verifica un número de teléfono recibe créditos de bienvenida gratuitos (créditos de publicación y créditos de descripciones con IA) una sola vez, válidos por 30 días y sin renovación mensual. Cada número de teléfono puede recibirlos solo una vez, incluso si eliminas la cuenta y te registras de nuevo. La cantidad de créditos se muestra en la app.
- Las compras se hacen a través de la Apple App Store o Google Play. PostDee no recibe directamente los datos de tu tarjeta de pago.
- Las suscripciones pueden renovarse automáticamente según los términos de la tienda. Puedes administrar o cancelar tu suscripción en la configuración de tu cuenta de App Store o Google Play.
- Los planes de pago se cobran mensualmente. Por ahora no hay facturación anual. Cambiar a un plan superior se aplica de inmediato; cambiar a un plan inferior se aplica cuando termina tu período pagado.
- Si la cantidad de conjuntos de cuentas que puedes usar disminuye (por ejemplo, si cancelas conjuntos que compraste o cambias a un plan que permite menos), los conjuntos que sobran siguen conectados pero bloqueados, no se eliminan. Las publicaciones programadas para un conjunto bloqueado no se envían, y el conjunto vuelve a funcionar cuando tienes suficientes conjuntos. La tienda sigue cobrando los conjuntos que compraste hasta que reduzcas o canceles la compra allí.
- Actualmente no hay prueba gratis a través de la App Store o Google Play.
- Los reembolsos, impuestos, períodos de facturación y cobros fallidos siguen las reglas de la tienda y la ley aplicable.
- Eliminar tu cuenta de PostDee no cancela tu suscripción en la tienda. Cancélala antes de eliminar tu cuenta si no quieres que se renueve.
- Si una compra se completó pero tu plan no se actualizó, usa restaurar compras o contacta al soporte.
- Las publicaciones en canales de recordatorio (cuando están activados) no usan créditos de publicación en Pro y Business. En Basic y Starter usan un crédito por canal, como cualquier otra publicación. El crédito usado no se devuelve si respondes que no publicaste o no respondes dentro de los 7 días, pero si PostDee no pudo enviar el recordatorio, el crédito se devuelve. Las publicaciones en canales de recordatorio no cuentan para el límite de 15 publicaciones al día.
- Cada plan puede limitar los créditos de publicación, las descripciones con IA, la programación y la cantidad de enlaces en tu página de Store link. Los créditos de publicación se cuentan por plataforma cuando confirmas una publicación. En todos los planes, incluido Business, cada cuenta conectada puede publicar hasta 15 veces al día por plataforma, y TikTok acepta hasta 5 borradores por cuenta al día.

Contenido y responsabilidad
- Sigues siendo titular de los derechos del contenido que subes, y permites que el servicio haga copias temporales, convierta formatos y envíe el contenido a proveedores de IA, al proveedor de conexión con redes sociales y a las plataformas que elijas, solo en la medida en que lo requieran tus instrucciones.
- Confirmas que tienes derecho a usar y publicar el contenido, que no infringe derechos de autor, marcas, privacidad ni otros derechos de otras personas, y que cuentas con el consentimiento para los datos personales de otras personas que contiene.
- Eres responsable del contenido y la actividad de tu cuenta, dentro de los límites que permite la ley.
- No uses la app para spam, estafas, acoso o actividades ilegales, no interfieras con el sistema, no evadas las cuotas ni las medidas de seguridad, ni uses los datos de inicio de sesión o las cuentas conectadas de otra persona.
- Las páginas de Store link son públicas. No pongas en ellas contenido ni enlaces sexuales, violentos, de odio, engañosos o ilegales. Cada página tiene un enlace "Reportar contenido inapropiado", y PostDee puede retirar de inmediato una página que incumpla estas reglas.
- Si crees que algún contenido infringe derechos de autor u otra propiedad intelectual, avisa a postdee.support@gmail.com con los detalles de la obra y dónde está el contenido.

Disponibilidad y eliminación de cuenta
- El servicio puede tener errores, retrasos o interrupciones causados por dispositivos, redes y proveedores externos. Podemos mantener, cambiar, suspender o finalizar algunas funciones, respetando los derechos de los consumidores y los términos de la tienda.
- El sistema puede rechazar o limitar solicitudes cuando no tienes el beneficio correspondiente, ya usaste tu cuota, envías demasiadas solicitudes o no pasas las verificaciones de identidad.
- Puedes eliminar tu cuenta en la app, en la pestaña Cuenta (toca Eliminar cuenta), o solicitar la eliminación en https://postdee.link/account-deletion o por correo a postdee.support@gmail.com.
- Nada en estos términos elimina derechos de los consumidores ni responsabilidades que la ley no permite excluir.

Cambios
- Podemos mejorar el servicio y actualizar estos términos cuando cambien el servicio, los proveedores o la ley. En caso de cambios importantes, daremos un aviso previo razonable cuando la ley lo exija.

Contacto: postdee.support@gmail.com

Términos completos (en inglés): https://postdee.link/terms/en (vigentes desde el 24 de diciembre de 2026)''';

const _privacyPortuguese =
    '''Esta política resumida explica quais informações a PostDee usa, por quê e quem as recebe quando você escolhe vídeos, escreve legendas com IA, conecta contas de redes sociais, publica ou agenda posts, fala com a equipe e gerencia seu plano.

O que coletamos
- A conta e o endereço de e-mail que você usa para entrar pelo serviço de login do Google: seu ID de usuário, nome de exibição, foto de perfil e se seu endereço de e-mail e seu número de telefone estão verificados. Seu número de telefone e os códigos de uso único são tratados pelo serviço de login do Google.
- O momento em que você confirmou que atende ao requisito de idade. Não coletamos sua data de nascimento.
- Vídeos e legendas que você envia para publicar ou agendar, incluindo áudio ou quadros extraídos do vídeo, hashtags, modelos, imagens de capa e configurações de marca d'água
- Detalhes dos posts: as plataformas e os modos de envio que você escolhe, datas e horários, status na fila e resultados de sucesso ou erro
- Contas de redes sociais conectadas: a plataforma, o nome de exibição da conta, os IDs da conta e o ID de conexão emitido pelo provedor externo de conexão com redes sociais. A PostDee não armazena senhas de contas de redes sociais. Isso inclui o conjunto de contas em que cada conta está e os nomes que você dá aos seus conjuntos.
- Canais de lembrete (quando ativados): o nome que você dá ao canal e o tipo (conta pessoal do Instagram, perfil do Facebook ou grupo do Facebook), a hora em que o lembrete foi enviado, sua resposta de que publicou ou não publicou e a hora da resposta, e a lista de recursos que o app no seu dispositivo suporta, como se ele consegue concluir um post com lembrete
- Planos e compras: seu plano, status da assinatura, data de fim do período e eventos de compra da App Store ou do Google Play, além dos créditos de post e dos créditos de legendas com IA que você usa. A PostDee não recebe diretamente os dados do cartão de pagamento.
- Mensagens, figurinhas e imagens que você envia no chat de suporte (dados extras de uma imagem, como a localização GPS, são removidos antes de ela ser armazenada), respostas da equipe e o status da conversa, além de um código do dispositivo usado para enviar notificações, a plataforma do seu dispositivo e o idioma do app quando você permite notificações
- Medição de uso e relatórios de erro, como login, seleção de vídeo, resultados de posts e erros do app. Os eventos que o próprio app define não incluem conteúdo de vídeo, legendas nem endereços de e-mail. Quando os serviços do Google estão ativados no app, isso funciona automaticamente e o app ainda não tem uma opção separada para desativar.
- Estilo de escrita das legendas com IA: suas escolhas de tom, tamanho e emojis, e até 3 legendas de exemplo por conjunto de contas e idioma da legenda, aprendidas com legendas com IA que você edita ou adicionadas por você. Elas ficam salvas com sua conta PostDee para que qualquer celular possa usá-las. O app remove hashtags, links, endereços de e-mail e números de telefone antes de salvá-las, envia os exemplos ao provedor externo de IA junto com os pedidos de legenda enquanto a memorização estiver ativada, permite que você os exclua na tela de estilo de escrita e os exclui quando você exclui sua conta. O app também conta o quanto você edita as legendas com IA, sem enviar o texto da legenda.
- Seu endereço IP e os detalhes das solicitações necessários para limites de solicitações, segurança e solução de problemas

Rascunhos neste dispositivo
- Quando você salva um rascunho, o app copia o vídeo, a imagem de capa e os detalhes do rascunho para o próprio armazenamento, separadamente para cada conta com a qual você entrou.
- Salvar um rascunho não o envia aos servidores da PostDee, não o manda para nenhuma plataforma, não o adiciona à fila e não usa a cota de posts.
- Os rascunhos não são sincronizados entre dispositivos, mas podem ser incluídos nos backups do sistema operacional, dependendo das suas configurações: no iOS, podem fazer parte de um backup do dispositivo ou do iCloud, enquanto o app para Android desativa o backup do app.
- O app guarda pequenas imagens de prévia dos seus posts e rascunhos (feitas a partir da capa ou de um quadro do clipe) no armazenamento dele neste dispositivo, separadas por conta, para que as listas as mostrem na hora sem carregar o clipe de novo. As imagens neste dispositivo seguem as mesmas regras de backup dos rascunhos e são excluídas quando você exclui sua conta no app. Quando você confirma um post, o app também envia uma pequena imagem de prévia desse post (cerca de 288x512 pixels) para ser guardada com o post; veja Retenção e exclusão de dados. As imagens dos rascunhos não são enviadas para lugar nenhum.
- O app tenta excluir o rascunho depois que a PostDee aceita o post na fila de envio. Se uma etapa falhar antes de o post ser aceito na fila, o rascunho é mantido. Se um arquivo não puder ser excluído, o app avisa que ele ainda pode estar no dispositivo.
- Enquanto a postagem direta no TikTok está desativada, o app envia o clipe para o TikTok como rascunho. Isso não é um rascunho local. Depois que você confirma, o vídeo é enviado, entra na fila, usa cota e é enviado conforme você instruiu.

Como usamos seus dados
- Para fazer seu login, verificar os benefícios do seu plano e impedir acessos não autorizados
- Para enviar seus vídeos, publicar e agendar posts nas plataformas que você escolher, acompanhá-los e informar os resultados do envio
- Para lembrar você de publicar por conta própria nos seus canais de lembrete na hora certa, passar o clipe e a legenda para o app do seu dispositivo e registrar sua resposta (quando ativado)
- Para escrever legendas com IA a partir dos clipes que você escolher e mostrar modelos, o calendário, cotas e o status de envio
- Para responder perguntas no chat de suporte, mostrar avisos de status do serviço e cuidar de compras, restaurações, renovações e cancelamentos
- Para medir a estabilidade do app, detectar erros, aplicar limites de solicitações, manter o serviço seguro e atender pedidos de exclusão de conta

IA e provedores externos
- Quando você usa o assistente de legendas com IA, o áudio do clipe e os quadros extraídos dele são enviados a um provedor externo de IA, incluindo o Google, para ajudar a escrever legendas, hashtags e ganchos. No modo Smart, quando ativado, um vídeo de prévia do clipe também pode ser enviado.
- O áudio do clipe pode ser enviado a um provedor externo de transcrição para transformar a fala em texto, como forma alternativa de escrever legendas.
- O assistente automático do chat vem desativado por padrão. Se a equipe ativá-lo, até suas últimas 20 mensagens do chat de suporte, seu plano, o status dos seus últimos 5 posts e os avisos de serviço ativos podem ser enviados a um provedor externo de IA para redigir uma resposta. Endereços de e-mail, números de telefone no formato da Tailândia e números longos nas mensagens são substituídos antes do envio, mas todo o resto que você digitou é enviado como foi escrito. As imagens do chat não são enviadas a ele.
- Os resultados da IA podem estar errados, incompletos ou inadequados ao contexto. Sempre confira antes de usar ou publicar.

Quem recebe seus dados
- Google: login, medição de uso, relatórios de erro e notificações. Um provedor externo de relatórios de erro (quando ativado) recebe apenas relatórios técnicos de erro filtrados, sem dados que identifiquem você nem capturas de tela.
- Um provedor de servidor e banco de dados em Singapura e um provedor de armazenamento de arquivos na nuvem para os vídeos enviados. Outros provedores podem processar dados em outros países e guardá-los conforme os próprios termos. Você pode pedir a lista atual de provedores em postdee.support@gmail.com.
- Um provedor externo de conexão com redes sociais recebe o vídeo, a legenda, a capa, o horário do post e as configurações de cada plataforma para enviá-los à conta do TikTok, YouTube, Instagram, Facebook ou Threads que você escolher.
- Os posts para canais de lembrete (quando ativados) não são enviados ao provedor externo de conexão com redes sociais, ao Instagram nem ao Facebook. Você mesmo publica nesse app.
- Um provedor de assinaturas e compras, a App Store e o Google Play, para compras e restaurações
- No Android, depois que você fizer login e confirmar sua idade, o app pode enviar ao TikTok eventos do app (instalação, abertura do app, cadastro e compras com o produto e o preço) e o ID de publicidade do seu dispositivo para medir os anúncios do PostDee. O TikTok os usa conforme os próprios termos. Seu nome, e-mail, número de telefone, vídeos e legendas não são enviados. Você pode excluir o ID de publicidade nas configurações do Android.
- Não vendemos informações pessoais a terceiros, mas podemos divulgar dados quando necessário para cumprir a lei ou uma ordem legal, evitar danos ou fazer valer os termos de serviço.

Retenção e exclusão de dados
- Os dados de conta, posts, conexões, plano e cota são mantidos enquanto sua conta estiver ativa ou pelo tempo que o serviço precisar deles. As mensagens do chat de suporte são mantidas enquanto sua conta estiver ativa e são excluídas junto com ela. As imagens do chat são excluídas 30 dias depois de enviadas, ou quando sua conta é excluída.
- Os vídeos e capas enviados ficam com o provedor de armazenamento de arquivos na nuvem para a IA e a publicação. Os arquivos de vídeo e capa de um post são excluídos automaticamente cerca de 7 dias depois que o post termina, seja com sucesso, sucesso parcial ou falha. Os detalhes do post, como a legenda e os resultados do envio, são mantidos conforme descrito acima.
- Os arquivos enviados que nenhum post usa (por exemplo, um clipe que nunca foi enviado como post ou um arquivo enviado para escrever legendas com IA) são excluídos automaticamente em no máximo cerca de 8 dias depois que o envio terminou.
- Uma pequena imagem de prévia de cada post (cerca de 288x512 pixels) fica guardada no mesmo provedor de armazenamento de arquivos na nuvem, para que o post continue mostrando uma imagem em todos os dispositivos depois que o vídeo e a capa forem excluídos. Ela só aparece no app, nunca é enviada às plataformas sociais e é mantida até a conta ser excluída.
- Quando você abre um post com lembrete no app para Android (quando ativado), o app baixa o clipe para o armazenamento dele por um tempo, copia a legenda para a área de transferência quando você toca e verifica só no dispositivo se o app do Instagram, do Facebook ou do Facebook Lite está instalado, sem enviar o resultado a lugar nenhum. Se o clipe não puder ir direto para o app de destino, o app salva uma cópia na galeria do dispositivo (a pasta Movies/PostDee), que fica lá até você excluí-la.
- Você pode excluir sua conta no próprio app ou pedir que a excluamos (veja Seus direitos). Quando uma exclusão é concluída, os posts na fila são cancelados, as conexões com redes sociais são removidas, seus vídeos e os dados que mantemos sobre você são excluídos (exceto os registros do item seguinte) e a conta de login é excluída por último.
- Depois que uma conta é excluída, o ID interno da conta e o horário em que a exclusão foi confirmada são mantidos como registro. Quando a equipe exclui uma conta a pedido por e-mail, também ficam registrados quem fez a exclusão, o motivo e o resultado. Esses registros não contêm seu endereço de e-mail, nome nem conteúdo. Quando um membro do plano gratuito verifica um número de telefone, o sistema guarda um código de mão única criado a partir desse número (não o próprio número) junto com as datas dos créditos de boas-vindas gratuitos. Esse código é mantido depois que a conta é excluída, sem vínculo com a conta excluída, apenas para que o mesmo número não possa receber os créditos gratuitos de novo, e é mantido enquanto os créditos de boas-vindas gratuitos forem oferecidos.
- Excluir sua conta não cancela sua assinatura da App Store ou do Google Play. Gerencie a assinatura separadamente na loja.

Seus direitos
- Você pode escolher se o app pode acessar sua galeria de fotos e enviar notificações, editar o rascunho do seu perfil no app e desconectar as contas de redes sociais compatíveis.
- Envie por e-mail para postdee.support@gmail.com pedidos de acesso ou correção dos seus dados pessoais, ou outros pedidos sobre eles. O app ainda não tem etapas próprias para esses pedidos.
- Você pode excluir sua conta no app, na aba Conta (toque em Excluir conta), para excluir os dados mantidos pelo serviço (talvez seja preciso entrar de novo), ou pedir a exclusão sem o app em https://postdee.link/account-deletion ou pelo e-mail postdee.support@gmail.com. Isso pode não excluir arquivos guardados só no seu dispositivo nem cópias em backups, então você deve excluir os rascunhos ou limpar os dados do app separadamente.
- Você pode excluir rascunhos individualmente na página de rascunhos e limpar os dados guardados neste dispositivo limpando os dados do app ou desinstalando o app.
- Nenhum sistema pode garantir segurança total. Se você acha que alguém acessou sua conta sem permissão, avise a gente em postdee.support@gmail.com.
- Você pode fazer uma reclamação ao Escritório do Comitê de Proteção de Dados Pessoais (PDPC) da Tailândia ou à autoridade de proteção de dados do país onde você mora.

Idade e países
- A PostDee é apenas para pessoas que atingiram a maioridade segundo a lei do país onde moram e têm pelo menos 18 anos (20 na Tailândia), e só está disponível na Tailândia, em outros países-membros da ASEAN, na Austrália, na Nova Zelândia, nos Emirados Árabes Unidos, no Catar, no Kuwait, no Sri Lanka, no Japão, em Hong Kong, nas Bahamas, nas Ilhas Salomão, em Vanuatu, nos Estados Federados da Micronésia, em Papua-Nova Guiné, em Belize, no México, na Colômbia, no Chile, na República Dominicana, no Panamá, na Guatemala, em Honduras, em El Salvador, na Bolívia, no Paraguai, no Equador, na Nicarágua, no Brasil, em Fiji, em Tonga, em Samoa, nas Maldivas, em Trinidad e Tobago, nas Bermudas, nas Ilhas Cayman, em São Cristóvão e Névis, na Dominica, nas Ilhas Turcas e Caicos, em Antígua e Barbuda, em Santa Lúcia, nas Ilhas Virgens Britânicas e em Granada, em cada caso onde o app puder ser baixado da App Store ou do Google Play. Não temos a intenção de coletar dados de menores de idade. Se você souber que um menor de idade está usando o serviço, avise a gente por e-mail.

Alterações
- Podemos atualizar esta política quando recursos, provedores ou a lei mudarem, e daremos um aviso razoável sobre mudanças importantes.

Contato: postdee.support@gmail.com

Política completa (em inglês): https://postdee.link/privacy/en (em vigor desde 24 de dezembro de 2026)''';

const _termsPortuguese =
    '''Ao usar a PostDee, você concorda com os termos a seguir e com a política de privacidade. Se você não concorda, não use o serviço.

Quem pode usar a PostDee
- Você precisa ter atingido a maioridade segundo a lei do país onde mora e ter pelo menos 18 anos (20 na Tailândia). A PostDee não está disponível para menores de idade, e o app pede que você confirme isso antes de começar a usá-lo.
- Se você usa a PostDee para uma loja, uma empresa ou outra pessoa, você confirma que tem autoridade para agir em nome dela.
- A PostDee está disponível na Tailândia, em outros países-membros da ASEAN, na Austrália, na Nova Zelândia, nos Emirados Árabes Unidos, no Catar, no Kuwait, no Sri Lanka, no Japão, em Hong Kong, nas Bahamas, nas Ilhas Salomão, em Vanuatu, nos Estados Federados da Micronésia, em Papua-Nova Guiné, em Belize, no México, na Colômbia, no Chile, na República Dominicana, no Panamá, na Guatemala, em Honduras, em El Salvador, na Bolívia, no Paraguai, no Equador, na Nicarágua, no Brasil, em Fiji, em Tonga, em Samoa, nas Maldivas, em Trinidad e Tobago, nas Bermudas, nas Ilhas Cayman, em São Cristóvão e Névis, na Dominica, nas Ilhas Turcas e Caicos, em Antígua e Barbuda, em Santa Lúcia, nas Ilhas Virgens Britânicas e em Granada, em cada caso onde o app puder ser baixado da App Store ou do Google Play. Ainda não está disponível em outros países.

Conta e segurança
- Forneça informações corretas, mantenha seguros seu dispositivo, sua conta de login e suas contas de redes sociais, e não deixe outras pessoas usarem sua sessão.
- Conecte apenas contas de redes sociais que você controla, entrando e dando permissão na própria página dessa plataforma. A PostDee não armazena senhas de contas de redes sociais.
- Uma conta de rede social só pode estar conectada a uma conta PostDee por vez. Se outro membro conectar a mesma conta e confirmar a transferência, seus posts que ainda aguardam envio para essa conta são cancelados, e você recebe um aviso sem saber quem fez a transferência. Se não foi você, reconecte a conta na página Conectar canais.
- As contas de redes sociais são agrupadas em conjuntos de contas, como "Conta 1" e "Conta 2", cada um com uma conta por plataforma. Todo plano inclui 1 conjunto. O Pro pode comprar mais 1 conjunto e o Business até mais 5, mensalmente pelo preço exibido na loja (quando estiver disponível); o Basic e o Starter não podem comprar conjuntos. Um post vai para apenas um conjunto. Postar o mesmo clipe de novo em várias contas precisa seguir as regras de cada plataforma e é responsabilidade sua.
- Escreva rapidamente para postdee.support@gmail.com se você acha que sua conta foi usada sem permissão.

Uso do serviço
- Use o app apenas para postar conteúdo que você tem o direito de publicar.
- Siga a lei e as políticas de cada plataforma social conectada.
- É você quem precisa escolher os canais e revisar o modo de envio de cada canal antes de confirmar. O app não escolhe os canais por você.
- Os posts do TikTok saem diretamente quando a PostDee tiver disponibilizado essa opção. Nos planos pagos, eles são públicos. No plano grátis, você escolhe quem pode ver cada post, porque o TikTok exige isso. Quando um plano pago termina, os posts continuam públicos até você conectar a conta de novo. Você escolhe se comentários, Dueto e Costura são permitidos, entre as opções que o TikTok oferece para essa conta no momento, informa se é conteúdo comercial e precisa confirmar os direitos da música e os termos relacionados antes de enviar. Os resultados da publicação podem demorar enquanto o TikTok processa o post. Enquanto a postagem direta está desativada, o app envia o clipe como rascunho para você terminar de postar no TikTok.
- Os posts do YouTube Shorts são públicos. Você responde a perguntas sobre conteúdo para crianças e sobre imagens ou áudio feitos com IA que parecem reais.
- O Instagram, os Reels de uma página do Facebook e o Threads (planos pagos) postam de forma pública na conta conectada. O Instagram tem uma opção de compartilhar no feed. Se o modo de envio ainda não puder ser determinado, não confirme o post.
- Os canais de lembrete (quando ativados) são para contas pessoais do Instagram, perfis do Facebook e grupos do Facebook em que a PostDee não consegue publicar automaticamente, em todos os planos. Na hora certa, a PostDee só lembra você: você mesmo publica nesse app e é responsável pelo que publica, depois responde na PostDee em até 7 dias se publicou ou não. A PostDee não verifica se o post foi ao ar, e a resposta não pode ser mudada depois.
- Os resultados dependem da conta, da plataforma de destino e das aprovações que essa plataforma dá à PostDee. A PostDee não promete que uma plataforma vai aprovar, mostrar ou manter seu conteúdo.
- Os posts agendados precisam ser definidos para um horário futuro: o Starter permite até 10 dias de antecedência, o Pro até 15 dias e o Business até 30 dias. Definir um novo horário ou reagendar usa os benefícios do seu plano atual. Os posts já aceitos na fila mantêm o horário original se as regras mudarem ou se você mudar para um plano inferior.
- Os posts agendados podem atrasar ou falhar. Confira o status depois do horário definido, principalmente em posts comerciais ou com horário crítico.

IA
- As legendas com IA são escritas por um provedor externo de IA, incluindo o Google, e um provedor externo de transcrição pode ser usado como alternativa. Os resultados da IA podem estar errados, ser tendenciosos, incompletos ou inadequados.
- Você precisa verificar os fatos, a precisão, os direitos sobre o conteúdo e a adequação antes de publicar, e não deve usar os resultados da IA como aconselhamento profissional quando um erro puder causar danos.

Rascunhos locais
- Os rascunhos de posts ficam guardados apenas no armazenamento local do app. Eles não são posts no servidor, não são sincronizados entre dispositivos e não usam créditos de post.
- No iOS, o sistema operacional pode fazer backup dos arquivos de rascunho, dependendo das suas configurações; o app para Android desativa o backup do app. Excluir sua conta pode não excluir cópias guardadas só no seu dispositivo ou em backups.
- Um "rascunho" no TikTok significa que o clipe é enviado para o TikTok para ser guardado como rascunho depois que você confirma, então ele é enviado, entra na fila, usa cota e é enviado aos provedores, diferente de um rascunho local da PostDee.

Planos e pagamentos
- A PostDee oferece os planos Basic, Starter, Pro e Business. Os benefícios, cotas e preços que valem são mostrados no app ou na loja no momento da compra.
- Um membro do Basic que verifica um número de telefone recebe créditos de boas-vindas gratuitos (créditos de post e créditos de legendas com IA) uma única vez, válidos por 30 dias e sem renovação mensal. Cada número de telefone pode recebê-los só uma vez, mesmo se você excluir a conta e se cadastrar de novo. A quantidade de créditos aparece no app.
- As compras são feitas pela Apple App Store ou pelo Google Play. A PostDee não recebe diretamente os dados do cartão de pagamento.
- As assinaturas podem ser renovadas automaticamente conforme os termos da loja. Você pode gerenciar ou cancelar sua assinatura nas configurações da sua conta da App Store ou do Google Play.
- Os planos pagos são cobrados mensalmente. No momento, não há cobrança anual. Mudar para um plano superior vale na hora; mudar para um plano inferior vale quando o período pago terminar.
- Se o número de conjuntos de contas que você pode usar diminuir (por exemplo, se você cancelar conjuntos que comprou ou mudar para um plano que permite menos), os conjuntos excedentes continuam conectados, mas bloqueados, sem serem excluídos. Os posts agendados para um conjunto bloqueado não são enviados, e o conjunto volta a funcionar quando você tiver conjuntos suficientes. A loja continua cobrando pelos conjuntos que você comprou até você reduzir ou cancelar a compra lá.
- No momento, não há teste grátis pela App Store ou pelo Google Play.
- Reembolsos, impostos, períodos de cobrança e cobranças que falharam seguem as regras da loja e a lei aplicável.
- Excluir sua conta PostDee não cancela sua assinatura na loja. Cancele a assinatura antes de excluir sua conta se não quiser que ela seja renovada.
- Se uma compra foi concluída, mas seu plano não foi atualizado, use restaurar compras ou entre em contato com o suporte.
- Os posts para canais de lembrete (quando ativados) não usam créditos de post no Pro e no Business. No Basic e no Starter, usam um crédito por canal, como qualquer outro post. O crédito usado não é devolvido quando você responde que não publicou ou não responde em até 7 dias, mas, se a PostDee não conseguiu enviar o lembrete, o crédito é devolvido. Os posts para canais de lembrete não contam para o limite de 15 posts por dia.
- Cada plano pode limitar os créditos de post, as legendas com IA, o agendamento e o número de links na sua página do Store link. Os créditos de post são contados por plataforma quando você confirma um post. Em todos os planos, incluindo o Business, cada conta conectada pode postar até 15 vezes por dia em cada plataforma, e o TikTok aceita até 5 rascunhos por conta por dia.

Conteúdo e responsabilidade
- Você continua titular dos direitos sobre o conteúdo que envia e permite que o serviço faça cópias temporárias, converta formatos e envie o conteúdo a provedores de IA, ao provedor de conexão com redes sociais e às plataformas que você escolher, somente na medida necessária para cumprir suas instruções.
- Você confirma que tem o direito de usar e publicar o conteúdo, que ele não viola direitos autorais, marcas, privacidade ou outros direitos de outras pessoas, e que tem consentimento para os dados pessoais de outras pessoas que ele contém.
- Você é responsável pelo conteúdo e pela atividade da sua conta, dentro dos limites permitidos por lei.
- Não use o app para spam, golpes, assédio ou atividades ilegais, não interfira no sistema, não contorne cotas ou medidas de segurança e não use os dados de login ou as contas conectadas de outra pessoa.
- As páginas do Store link são públicas. Não coloque nelas conteúdo ou links sexuais, violentos, de ódio, enganosos ou ilegais. Toda página tem um link "Denunciar conteúdo impróprio", e a PostDee pode tirar do ar na hora uma página que viole essas regras.
- Se você acha que algum conteúdo viola direitos autorais ou outra propriedade intelectual, escreva para postdee.support@gmail.com com os detalhes da obra e onde o conteúdo está.

Disponibilidade e exclusão de conta
- O serviço pode ter erros, atrasos ou ficar fora do ar por causa de dispositivos, redes e provedores externos. Podemos manter, alterar, suspender ou encerrar alguns recursos, respeitando os direitos do consumidor e os termos da loja.
- O sistema pode recusar ou limitar solicitações quando você não tem o benefício correspondente, já usou sua cota, envia solicitações demais ou não passa nas verificações de identidade.
- Você pode excluir sua conta no app, na aba Conta (toque em Excluir conta), ou pedir a exclusão em https://postdee.link/account-deletion ou pelo e-mail postdee.support@gmail.com.
- Nada nestes termos remove direitos do consumidor ou responsabilidades que a lei não permite excluir.

Alterações
- Podemos melhorar o serviço e atualizar estes termos quando o serviço, os provedores ou a lei mudarem. Em caso de mudanças importantes, daremos um aviso prévio razoável quando a lei exigir.

Contato: postdee.support@gmail.com

Termos completos (em inglês): https://postdee.link/terms/en (em vigor desde 24 de dezembro de 2026)''';
