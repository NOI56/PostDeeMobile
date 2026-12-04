/// App-owned copy for the clip editor and its crop screen. Values are
/// Vietnamese and Filipino (Tagalog); placeholders stay verbatim.
const clipEditUiTranslations = <String, (String, String)>{
  // The scissors on the composer's preview.
  'Edit clip': ('Chỉnh sửa clip', 'I-edit ang clip'),

  // Editor.
  "Too close to the clip's edge to split": (
    'Quá sát mép clip, không thể tách',
    'Masyadong malapit sa gilid ng clip para hatiin'
  ),
  'Clip split': ('Đã tách clip', 'Nahati na ang clip'),
  'Clip deleted': ('Đã xóa clip', 'Nabura na ang clip'),
  'Could not read the clip size, so it cannot be cropped': (
    'Không đọc được kích thước clip nên không thể cắt khung',
    'Hindi mabasa ang laki ng clip kaya hindi ito ma-crop'
  ),
  'Crop · clip {number}': (
    'Cắt khung · clip {number}',
    'I-crop · clip {number}'
  ),
  'Full frame restored': (
    'Đã dùng lại khung hình đầy đủ',
    'Ibinalik ang buong frame'
  ),
  'Crop applied': ('Đã cắt khung', 'Na-crop na'),
  'You can add up to {count} clips': (
    'Bạn có thể thêm tối đa {count} clip',
    'Hanggang {count} clip lang ang puwedeng idagdag'
  ),
  'Could not add the clip. Try another clip.': (
    'Không thêm được clip. Hãy thử clip khác.',
    'Hindi naidagdag ang clip. Subukan ang ibang clip.'
  ),
  'Clip added': ('Đã thêm clip', 'Naidagdag na ang clip'),
  'Discard these edits?': (
    'Bỏ các chỉnh sửa này?',
    'Itapon ang mga edit na ito?'
  ),
  'The clip stays as it was.': (
    'Clip sẽ giữ nguyên như ban đầu.',
    'Mananatili ang clip gaya ng dati.'
  ),
  'Discard': ('Bỏ', 'Itapon'),
  'Could not read the clip length. Try choosing it again.': (
    'Không đọc được độ dài clip. Hãy chọn lại.',
    'Hindi mabasa ang haba ng clip. Subukang piliin ulit.'
  ),
  'Use the edited clip': (
    'Dùng clip đã chỉnh sửa',
    'Gamitin ang na-edit na clip'
  ),
  'Redo': ('Làm lại', 'Ulitin'),
  'Add clip': ('Thêm clip', 'Magdagdag ng clip'),
  'Clip {number}, {length} long': (
    'Clip {number}, dài {length}',
    'Clip {number}, {length} ang haba'
  ),
  'Start of clip {number}': (
    'Điểm đầu clip {number}',
    'Simula ng clip {number}'
  ),
  'End of clip {number}': ('Điểm cuối clip {number}', 'Dulo ng clip {number}'),
  'Tap a clip in the strip to trim, split, crop or delete it': (
    'Chạm vào clip trên dải để cắt đầu cuối, tách, cắt khung hoặc xóa',
    'I-tap ang clip sa strip para i-trim, hatiin, i-crop o burahin ito'
  ),
  'Slide the strip to see any moment': (
    'Kéo dải hình để xem bất kỳ đoạn nào',
    'I-slide ang strip para makita ang kahit anong bahagi'
  ),
  'Clip {number} · {length} long': (
    'Clip {number} · dài {length}',
    'Clip {number} · {length} ang haba'
  ),
  'Drag the clip edges to trim the start or end': (
    'Kéo mép clip để cắt phần đầu hoặc cuối',
    'I-drag ang gilid ng clip para i-trim ang simula o dulo'
  ),
  'Move the middle line onto this clip to split it': (
    'Di chuyển vạch ở giữa vào clip này để tách',
    'Ilipat ang linya sa gitna sa clip na ito para hatiin'
  ),
  'Deselect': ('Bỏ chọn', 'Alisin ang pagpili'),
  'Split': ('Tách', 'Hatiin'),
  'Crop': ('Cắt khung', 'I-crop'),
  'Could not prepare the clip. Please try again.': (
    'Không chuẩn bị được clip. Vui lòng thử lại.',
    'Hindi naihanda ang clip. Pakisubukang muli.'
  ),
  'Preparing your clip {percent}%': (
    'Đang chuẩn bị clip {percent}%',
    'Inihahanda ang clip mo {percent}%'
  ),
  'Keep the app open meanwhile': (
    'Hãy giữ ứng dụng mở trong lúc này',
    'Panatilihing bukas ang app habang naghihintay'
  ),

  // Crop screen.
  'Drag the frame to choose what to keep': (
    'Kéo khung để chọn phần muốn giữ',
    'I-drag ang frame para piliin ang itatabi'
  ),
  'Original': ('Gốc', 'Orihinal'),
  'Crop frame': ('Khung cắt', 'Frame ng crop'),

  // Adjusting one part of a split clip in the editor.
  'A part keeps only one section. Delete the extra piece first.': (
    'Mỗi phần chỉ giữ một đoạn. Hãy xóa đoạn thừa trước.',
    'Isang seksiyon lang ang puwede sa bawat bahagi. Burahin muna ang sobrang piraso.'
  ),

  // Choosing a channel's part in the editor.
  'Fits {channels} (up to {limit})': (
    'Vừa với {channels} (tối đa {limit})',
    'Kasya sa {channels} (hanggang {limit})'
  ),
  '{over} too long · {channels} takes up to {limit}': (
    'Dài quá {over} · {channels} nhận tối đa {limit}',
    'Sobra nang {over} · hanggang {limit} lang ang {channels}'
  ),
  'Too short · needs at least {minimum}': (
    'Quá ngắn · cần ít nhất {minimum}',
    'Masyadong maikli · kailangan ng hindi bababa sa {minimum}'
  ),
  '{over} too long. Trim a little more.': (
    'Dài quá {over}. Hãy cắt bớt thêm.',
    'Sobra nang {over}. Bawasan pa nang kaunti.'
  ),
  'Too short. It needs at least {minimum}.': (
    'Quá ngắn. Cần ít nhất {minimum}.',
    'Masyadong maikli. Kailangan ng hindi bababa sa {minimum}.'
  ),
  'With these edits, the new clip goes to every channel': (
    'Với các chỉnh sửa này, clip mới sẽ dùng cho mọi kênh',
    'Sa mga edit na ito, mapupunta ang bagong clip sa bawat channel'
  ),
  'Use this clip on every channel?': (
    'Dùng clip này cho mọi kênh?',
    'Gamitin ang clip na ito sa bawat channel?'
  ),
  'Splitting, deleting, cropping or adding clips makes a new clip. It replaces the original on every channel in this post, not only {channels}.':
      (
    'Tách, xóa, cắt khung hoặc thêm clip sẽ tạo ra clip mới. Clip này thay cho clip gốc trên mọi kênh của bài đăng này, không chỉ {channels}.',
    'Ang paghahati, pagbura, pag-crop o pagdagdag ng clip ay gagawa ng bagong clip. Papalitan nito ang orihinal sa bawat channel ng post na ito, hindi lang sa {channels}.'
  ),
  'Use on every channel': ('Dùng cho mọi kênh', 'Gamitin sa bawat channel'),
};
