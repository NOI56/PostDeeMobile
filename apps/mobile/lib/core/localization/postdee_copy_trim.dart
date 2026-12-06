/// App-owned copy for trimming a clip to a channel's time limit. Values are
/// Vietnamese and Filipino (Tagalog); placeholders stay verbatim.
const trimUiTranslations = <String, (String, String)>{
  // Choice sheet.
  'Video too long for some channels': (
    'Video quá dài với một số kênh',
    'Masyadong mahaba ang video para sa ilang channel'
  ),
  'This video is {duration} min long': (
    'Video này dài {duration} phút',
    'Ang video na ito ay {duration} min ang haba'
  ),
  '{channel} accepts up to {limit} min': (
    '{channel} nhận tối đa {limit} phút',
    'Tumatanggap ang {channel} ng hanggang {limit} min'
  ),
  '{channels} can use the full video': (
    '{channels} có thể dùng toàn bộ video',
    'Magagamit ng {channels} ang buong video'
  ),
  'Trim automatically': ('Tự động cắt', 'Awtomatikong i-trim'),
  'Keeps the start. The extra at the end is cut when you post.': (
    'Giữ phần đầu. Phần dư ở cuối được cắt khi bạn đăng.',
    'Pinapanatili ang simula. Puputulin ang sobra sa dulo kapag nag-post ka.'
  ),
  'Choose the section yourself': ('Tự chọn đoạn', 'Ikaw ang pumili ng range'),
  'Split into parts instead': (
    'Chia thành nhiều phần thay vì cắt',
    'Hatiin na lang sa mga bahagi'
  ),
  'Not now': ('Để sau', 'Hindi ngayon'),
  'Your original stays. Only the copy sent to these channels is trimmed.': (
    'Video gốc vẫn được giữ. Chỉ bản gửi đến các kênh này bị cắt.',
    'Mananatili ang orihinal mo. Ang kopyang ipapadala lang sa mga channel na ito ang ita-trim.'
  ),
  'Close': ('Đóng', 'Isara'),
  'Trim video to fit': (
    'Cắt video cho vừa',
    'I-trim ang video para magkasya'
  ),
  'How to trim': ('Cách cắt', 'Paano i-trim'),
  'Slide to pick the section you want to post.': (
    'Kéo để chọn đoạn bạn muốn đăng.',
    'I-slide para piliin ang range na gusto mong i-post.'
  ),

  // Trimmer screen.
  'Choose video section': ('Chọn đoạn video', 'Pumili ng range ng video'),
  'You switched PostDee accounts. Please reopen the video.': (
    'Bạn đã đổi tài khoản PostDee. Hãy mở lại video.',
    'Nagpalit ka ng PostDee account. Buksan muli ang video.'
  ),
  'Start {start} · End {end}': (
    'Bắt đầu {start} · Kết thúc {end}',
    'Simula {start} · Dulo {end}'
  ),
  'Using {length} of {limit} max': (
    'Dùng {length} trên tối đa {limit}',
    'Gamit ang {length} sa max na {limit}'
  ),
  'Start point': ('Điểm bắt đầu', 'Simula'),
  'End point': ('Điểm kết thúc', 'Dulo'),
  'Selected section': ('Đoạn đã chọn', 'Napiling range'),
  'Move start 1 frame earlier': (
    'Lùi điểm bắt đầu 1 khung hình',
    'Iurong pabalik ang simula nang 1 frame'
  ),
  'Move start 1 frame later': (
    'Đẩy điểm bắt đầu tới 1 khung hình',
    'Iusog pasulong ang simula nang 1 frame'
  ),
  'Move end 1 frame earlier': (
    'Lùi điểm kết thúc 1 khung hình',
    'Iurong pabalik ang dulo nang 1 frame'
  ),
  'Move end 1 frame later': (
    'Đẩy điểm kết thúc tới 1 khung hình',
    'Iusog pasulong ang dulo nang 1 frame'
  ),
  'This section does not fit {channel} yet. Adjust it and try again.': (
    'Đoạn này chưa phù hợp với {channel}. Điều chỉnh rồi thử lại.',
    'Hindi pa pasok sa {channel} ang range na ito. Ayusin ito at subukan muli.'
  ),
  'Use this section': ('Dùng đoạn này', 'Gamitin ang range na ito'),
  'Could not open the preview. You can still choose the section from the frames below.': (
    'Không mở được bản xem trước. Bạn vẫn có thể chọn đoạn từ các khung hình bên dưới.',
    'Hindi mabuksan ang preview. Maaari ka pa ring pumili ng range mula sa mga frame sa ibaba.'
  ),
  'Pause preview': ('Tạm dừng xem trước', 'I-pause ang preview'),
  'Play this part': ('Phát đoạn này', 'I-play ang bahaging ito'),
  'Play this section': ('Phát đoạn này', 'I-play ang range na ito'),
  'Use the same section for every channel': (
    'Dùng cùng một đoạn cho mọi kênh',
    'Gamitin ang parehong range sa bawat channel'
  ),
  'These channels cannot share one section.': (
    'Các kênh này không thể dùng chung một đoạn.',
    'Hindi puwedeng gumamit ng iisang range ang mga channel na ito.'
  ),

  // Create-post wizard: clip step guide, channel rows and review.
  'Trimmed to {length}': ('Đã cắt còn {length}', 'Na-trim sa {length}'),
  'Trimmed to {length} ({start}–{end})': (
    'Đã cắt còn {length} ({start}–{end})',
    'Na-trim sa {length} ({start}–{end})'
  ),
  'Edit trim': ('Sửa đoạn cắt', 'I-edit ang trim'),
  'Tap to trim to fit': (
    'Chạm để cắt cho vừa',
    'I-tap para i-trim at magkasya'
  ),
  'Sends {start}–{end}': (
    'Gửi đoạn {start}–{end}',
    'Ipapadala ang {start}–{end}'
  ),
  'Sends {start}–{end} ({length})': (
    'Gửi đoạn {start}–{end} ({length})',
    'Ipapadala ang {start}–{end} ({length})'
  ),
  'The cover frame is outside this section; the nearest frame in the section is used.': (
    'Khung ảnh bìa nằm ngoài đoạn đã cắt; sẽ dùng khung hình gần nhất trong đoạn.',
    'Nasa labas ng range na ito ang frame ng cover; gagamitin ang pinakamalapit na frame sa range.'
  ),

  // Clip step: long-clip actions box and its first-time guide.
  'This video is too long for 1 channel': (
    'Video này quá dài với 1 kênh',
    'Masyadong mahaba ang video na ito para sa 1 channel'
  ),
  'This video is too long for {count} channels': (
    'Video này quá dài với {count} kênh',
    'Masyadong mahaba ang video na ito para sa {count} channel'
  ),
  'Post one section': ('Đăng một đoạn', 'I-post ang isang range'),
  'Post the whole video': ('Đăng toàn bộ video', 'I-post ang buong video'),
  'Video too long? You have two options': (
    'Video quá dài? Bạn có hai cách',
    'Masyadong mahaba ang video? May dalawang pagpipilian ka'
  ),
  'Keeps one section that fits the channel.': (
    'Giữ lại một đoạn vừa với kênh đó.',
    'Nagtitira ng isang range na kasya sa channel.'
  ),
  'Cuts the video into parts and sets up a post for every part in one go.': (
    'Chia video thành nhiều phần và tạo bài đăng cho tất cả các phần cùng lúc.',
    'Hinahati ang video sa mga bahagi at inihahanda ang post ng bawat bahagi nang sabay-sabay.'
  ),
  'Your original video stays as it is.': (
    'Video gốc vẫn giữ nguyên.',
    'Mananatili ang orihinal mong video gaya ng dati.'
  ),

  // Sending a trimmed part.
  'Could not trim the video. Nothing was uploaded. Try again.': (
    'Không cắt được video. Chưa có gì được tải lên. Hãy thử lại.',
    'Hindi na-trim ang video. Walang na-upload. Subukan muli.'
  ),
  'Could not prepare the video. Please try again.': (
    'Không chuẩn bị được video. Vui lòng thử lại.',
    'Hindi maihanda ang video. Subukan muli.'
  ),
  'The chosen times are invalid. Choose them again.': (
    'Thời điểm đã chọn không hợp lệ. Hãy chọn lại.',
    'Hindi wasto ang mga napiling oras. Piliin muli.'
  ),
  'The original video has changed. Choose the video again.': (
    'Video gốc đã thay đổi. Hãy chọn lại video.',
    'Nagbago ang orihinal na video. Piliin muli ang video.'
  ),
  'Could not check the original video. Choose the video again.': (
    'Không kiểm tra được video gốc. Hãy chọn lại video.',
    'Hindi masuri ang orihinal na video. Piliin muli ang video.'
  ),
  'The cut video came out faulty. Please try again.': (
    'Video sau khi cắt bị lỗi. Vui lòng thử lại.',
    'May sira ang nahating video. Subukan muli.'
  ),
};
