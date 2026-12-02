/// App-owned copy for post stats (Home stats card, its free-plan teaser, the
/// channel warning bar and the stats screen), added 2026-12-01. Values are
/// Vietnamese and Filipino (Tagalog); placeholders stay verbatim. The
/// Japanese text of the same English keys is [postStatsJapaneseTranslations]
/// below, spread into `japaneseUiTranslations`.
const postStatsUiTranslations = <String, (String, String)>{
  // Home stats card.
  'Views in the last 7 days': (
    'Lượt xem 7 ngày qua',
    'Views sa nakaraang 7 araw'
  ),
  'Views in the last 30 days': (
    'Lượt xem 30 ngày qua',
    'Views sa nakaraang 30 araw'
  ),
  'Views in the last 90 days': (
    'Lượt xem 90 ngày qua',
    'Views sa nakaraang 90 araw'
  ),
  'Post through PostDee and your numbers will show up here': (
    'Đăng bài qua PostDee để số liệu hiện ở đây',
    'Mag-post sa PostDee at lalabas dito ang mga numero mo'
  ),
  'Loading post stats...': (
    'Đang tải số liệu bài đăng...',
    'Nilo-load ang stats ng post...'
  ),
  'Could not load post stats': (
    'Không tải được số liệu bài đăng',
    'Hindi ma-load ang stats ng post'
  ),
  'Up {percent} from the period before': (
    'Tăng {percent} so với kỳ trước',
    'Tumaas nang {percent} mula sa nakaraang panahon'
  ),
  'Down {percent} from the period before': (
    'Giảm {percent} so với kỳ trước',
    'Bumaba nang {percent} mula sa nakaraang panahon'
  ),
  'Same as the period before': (
    'Bằng kỳ trước',
    'Kapareho ng nakaraang panahon'
  ),
  'Views': ('Lượt xem', 'Views'),
  'Likes': ('Lượt thích', 'Likes'),
  'Comments': ('Bình luận', 'Comments'),
  'Shares': ('Lượt chia sẻ', 'Shares'),
  '{metric}: not available': (
    '{metric}: không có số liệu',
    '{metric}: walang datos'
  ),
  // Free-plan teaser.
  'See which posts take off': (
    'Xem bài nào bùng nổ',
    'Tingnan kung aling post ang sumisikat'
  ),
  'Views, likes, comments and shares of every post in one place': (
    'Lượt xem, thích, bình luận và chia sẻ của mọi bài đăng ở một nơi',
    'Views, likes, comments at shares ng bawat post sa iisang lugar'
  ),
  'Included with paid plans': (
    'Có trong các gói trả phí',
    'Kasama sa mga bayad na plan'
  ),
  // Channel warning bar.
  'Reconnect {channels} to keep posting': (
    'Kết nối lại {channels} để tiếp tục đăng',
    'Ikonekta muli ang {channels} para makapag-post'
  ),
  'No channel connected yet': (
    'Chưa kết nối kênh nào',
    'Wala pang nakakonektang channel'
  ),
  'Some channels will be disconnected soon': (
    'Một số kênh sắp bị ngắt kết nối',
    'May mga channel na madidiskonekta na'
  ),
  // Stats screen.
  'Post stats': ('Số liệu bài đăng', 'Stats ng post'),
  '7 days': ('7 ngày', '7 araw'),
  '30 days': ('30 ngày', '30 araw'),
  '90 days': ('90 ngày', '90 araw'),
  'By app': ('Theo ứng dụng', 'Ayon sa app'),
  'Top posts by views': (
    'Bài đăng nhiều lượt xem nhất',
    'Mga post na may pinakamaraming views'
  ),
  'Each app counts views in its own way': (
    'Mỗi ứng dụng đếm lượt xem theo cách riêng',
    'Iba-iba ang paraan ng bawat app sa pagbilang ng views'
  ),
  'No posts with stats in this period yet': (
    'Chưa có bài đăng nào có số liệu trong khoảng này',
    'Wala pang post na may stats sa panahong ito'
  ),
  'Post stats come with paid plans': (
    'Số liệu bài đăng có trong các gói trả phí',
    'Kasama ang stats ng post sa mga bayad na plan'
  ),
  'Post stats are not available yet': (
    'Số liệu bài đăng chưa có',
    'Hindi pa available ang stats ng post'
  ),
  // Stats screen per account set, 2026-12-02.
  'All accounts': ('Tất cả tài khoản', 'Lahat ng account'),
  'Show stats for': ('Xem số liệu của', 'Ipakita ang stats ng'),
  // What the numbers count, 2026-12-02.
  'Counts posts sent through PostDee only. Numbers may be a little behind each app.':
      (
    'Chỉ tính các bài đăng gửi qua PostDee. Số liệu có thể chậm hơn một chút so với trong từng ứng dụng.',
    'Mga post lang na ipinadala sa PostDee ang binibilang. Puwedeng bahagyang mahuli ang bilang kumpara sa bawat app.'
  ),
  // The 90-day view, 2026-12-02.
  "Each post's numbers are counted up to 30 days after posting.": (
    'Số liệu của mỗi bài đăng được tính đến 30 ngày sau khi đăng.',
    'Binibilang ang mga numero ng bawat post hanggang 30 araw matapos itong i-post.'
  ),
};

/// Japanese for the keys of [postStatsUiTranslations].
const postStatsJapaneseTranslations = <String, String>{
  'Views in the last 7 days': '過去7日間の再生数',
  'Views in the last 30 days': '過去30日間の再生数',
  'Views in the last 90 days': '過去90日間の再生数',
  'Post through PostDee and your numbers will show up here':
      'PostDeeで投稿すると、ここに数字が表示されます',
  'Loading post stats...': '投稿の統計を読み込み中...',
  'Could not load post stats': '投稿の統計を読み込めませんでした',
  'Up {percent} from the period before': '前の期間より{percent}増加',
  'Down {percent} from the period before': '前の期間より{percent}減少',
  'Same as the period before': '前の期間と同じ',
  'Views': '再生数',
  'Likes': 'いいね',
  'Comments': 'コメント',
  'Shares': 'シェア',
  '{metric}: not available': '{metric}：データなし',
  'See which posts take off': 'どの投稿が伸びているか確認',
  'Views, likes, comments and shares of every post in one place':
      'すべての投稿の再生数・いいね・コメント・シェアをひとつの場所で',
  'Included with paid plans': '有料プランに含まれます',
  'Reconnect {channels} to keep posting': '投稿を続けるには{channels}を再接続してください',
  'No channel connected yet': 'まだチャンネルが接続されていません',
  'Some channels will be disconnected soon': '一部のチャンネルがまもなく接続解除されます',
  'Post stats': '投稿の統計',
  '7 days': '7日間',
  '30 days': '30日間',
  '90 days': '90日間',
  'By app': 'アプリ別',
  'Top posts by views': '再生数の多い投稿',
  'Each app counts views in its own way': '再生数の数え方はアプリごとに異なります',
  'No posts with stats in this period yet': 'この期間に統計のある投稿はまだありません',
  'Post stats come with paid plans': '投稿の統計は有料プランで利用できます',
  'Post stats are not available yet': '投稿の統計はまだ利用できません',
  'All accounts': 'すべてのアカウント',
  'Show stats for': '表示するアカウント',
  'Counts posts sent through PostDee only. Numbers may be a little behind each app.':
      'PostDeeから送った投稿のみを集計します。数字は各アプリより少し遅れることがあります。',
  "Each post's numbers are counted up to 30 days after posting.":
      '各投稿の数字は投稿後30日までを集計します。',
};
