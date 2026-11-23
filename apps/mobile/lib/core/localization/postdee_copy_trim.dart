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
  'Keeps the start of the video up to each limit; the extra at the end is cut.':
      (
    'Giữ phần đầu video vừa với giới hạn của từng kênh; phần dư ở cuối sẽ bị cắt.',
    'Itinatabi ang simula ng video hanggang sa limit ng bawat channel; puputulin ang sobra sa dulo.'
  ),
  'Choose the part yourself': ('Tự chọn đoạn', 'Ikaw ang pumili ng bahagi'),
  'Split into parts instead': (
    'Chia thành nhiều phần',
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
    'I-trim ang video para umakma'
  ),
  'How to trim': ('Cách cắt', 'Paano i-trim'),
  'Slide to pick the part you want to post.': (
    'Kéo để chọn đoạn bạn muốn đăng.',
    'I-slide para piliin ang bahaging gusto mong i-post.'
  ),

  // Trimmer screen.
  'Choose video part': ('Chọn đoạn video', 'Pumili ng bahagi ng video'),
  'Your account has changed. Reopen the video.': (
    'Tài khoản đã thay đổi. Mở lại video.',
    'Nagbago ang account. Buksan muli ang video.'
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
  'Selected part': ('Đoạn đã chọn', 'Napiling bahagi'),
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
  'This part does not fit {channel} yet. Adjust it and try again.': (
    'Đoạn này chưa phù hợp với {channel}. Hãy điều chỉnh rồi thử lại.',
    'Hindi pa akma ang bahaging ito sa {channel}. Ayusin ito at subukan muli.'
  ),
  'Use this part': ('Dùng đoạn này', 'Gamitin ang bahaging ito'),
  'Could not open the preview. You can still choose the part from the frames below.':
      (
    'Không mở được bản xem trước. Bạn vẫn có thể chọn đoạn từ các khung hình bên dưới.',
    'Hindi mabuksan ang preview. Maaari ka pa ring pumili ng bahagi mula sa mga frame sa ibaba.'
  ),
  'Pause preview': ('Tạm dừng xem trước', 'I-pause ang preview'),
  'Play this part': ('Phát đoạn này', 'I-play ang bahaging ito'),
  'Use the same part for every channel': (
    'Dùng cùng một đoạn cho mọi kênh',
    'Gamitin ang parehong bahagi sa bawat channel'
  ),
  'These channels cannot share one part.': (
    'Các kênh này không thể dùng chung một đoạn.',
    'Hindi puwedeng gumamit ng iisang bahagi ang mga channel na ito.'
  ),

  // Create-post wizard: clip step guide, channel rows and review.
  'Trimmed to {length}': ('Đã cắt còn {length}', 'Na-trim sa {length}'),
  'Trimmed to {length} ({start}–{end})': (
    'Đã cắt còn {length} ({start}–{end})',
    'Na-trim sa {length} ({start}–{end})'
  ),
  'Edit part': ('Sửa đoạn', 'Baguhin ang bahagi'),
  'Tap to trim to fit': (
    'Chạm để cắt cho vừa',
    'I-tap para i-trim nang umakma'
  ),
  'Sends {start}–{end}': (
    'Gửi đoạn {start}–{end}',
    'Ipapadala ang {start}–{end}'
  ),
  'Sends {start}–{end} ({length})': (
    'Gửi đoạn {start}–{end} ({length})',
    'Ipapadala ang {start}–{end} ({length})'
  ),
  'The cover frame is outside this part; the nearest frame in the part is used.':
      (
    'Khung ảnh bìa nằm ngoài đoạn đã cắt; sẽ dùng khung hình gần nhất trong đoạn.',
    'Nasa labas ng bahaging ito ang frame ng cover; gagamitin ang pinakamalapit na frame sa bahagi.'
  ),

  // Sending a trimmed part.
  'Could not trim the video. Nothing was uploaded. Try again.': (
    'Không cắt được video. Chưa có gì được tải lên. Hãy thử lại.',
    'Hindi na-trim ang video. Walang na-upload. Subukan muli.'
  ),
  'Could not prepare the video. Please try again.': (
    'Không chuẩn bị được video. Vui lòng thử lại.',
    'Hindi maihanda ang video. Pakisubukan muli.'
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
  'The prepared video did not pass the checks. Please try again.': (
    'Video đã chuẩn bị chưa vượt qua bước kiểm tra. Vui lòng thử lại.',
    'Hindi pumasa sa pagsusuri ang inihandang video. Pakisubukan muli.'
  ),
};
