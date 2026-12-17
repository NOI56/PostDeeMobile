import '../../core/network/postdee_api_client.dart';

/// Posts that one tap of Send created as one post per channel (a clip trimmed
/// for some channels, or channels given their own times) share a
/// `sendGroupId`. Lists show the ones that go at the same time as one row,
/// the way a send that was one post reads (owner decision 2026-12-08). Clip
/// set parts are separate clips and never share a group; channels with their
/// own times stay separate rows because their times differ.
class PostSendGroup<T extends PostSummaryResult> {
  PostSendGroup(List<T> posts)
      : assert(posts.isNotEmpty),
        posts = List.unmodifiable(posts);

  /// The posts of the row, in list order; one for an ordinary post.
  final List<T> posts;

  bool get isGroup => posts.length > 1;

  /// The row's first post: its id keys the row and its clip is the picture.
  T get lead => posts.first;

  /// [posts] in the app's channel order, the order the row names them in.
  List<T> get postsInChannelOrder => [...posts]
    ..sort((a, b) => _postRank(a).compareTo(_postRank(b)));

  /// What the row shows: [lead] itself for one post, else one post that
  /// carries every channel, every channel's result and one combined status.
  /// Only for drawing a row; open the posts themselves for details.
  late final PostSummaryResult display =
      isGroup ? combinePostsForDisplay(posts) : lead;
}

/// The key that ties posts into one row, or null for a post that stands
/// alone. Posts of one send that go at different times stay apart.
String? postSendGroupKey(PostSummaryResult post) {
  final group = post.sendGroupId;
  if (group == null || group.isEmpty) return null;
  final time = post.scheduledAt?.toUtc().millisecondsSinceEpoch;
  return '$group|${time ?? ''}';
}

/// Groups [posts] into rows, keeping the order of each row's first post.
List<PostSendGroup<T>> groupPostsBySend<T extends PostSummaryResult>(
    Iterable<T> posts) {
  final rows = <List<T>>[];
  final byKey = <String, List<T>>{};
  for (final post in posts) {
    final key = postSendGroupKey(post);
    final existing = key == null ? null : byKey[key];
    if (existing != null) {
      existing.add(post);
      continue;
    }
    final row = <T>[post];
    rows.add(row);
    if (key != null) byKey[key] = row;
  }
  return [for (final row in rows) PostSendGroup<T>(row)];
}

/// The order channels are listed in everywhere in the app: each reminder
/// kind right after its brand (2026-12-17).
const _platformOrder = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'INSTAGRAM_PERSONAL',
  'FACEBOOK_REELS',
  'FACEBOOK_PROFILE',
  'FACEBOOK_GROUP',
  'THREADS',
];

int _platformRank(String platform) {
  final index = _platformOrder.indexOf(platform);
  return index < 0 ? _platformOrder.length : index;
}

int _postRank(PostSummaryResult post) => post.platforms
    .map(_platformRank)
    .fold(_platformOrder.length, (best, rank) => rank < best ? rank : best);

const _waitingStatuses = {'DRAFT', 'QUEUED'};
const _finishedStatuses = {'PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED'};

/// One status for posts sent together: the same words a single post with
/// those channels would get. Every post done the same way keeps that status;
/// a mix of delivered and failed reads "partly delivered"; any post still
/// sending, or a mix of waiting and finished posts, reads "sending".
String combinedPostSendStatus(Iterable<String> statuses) {
  final normalized = [for (final status in statuses) status.trim().toUpperCase()];
  if (normalized.isEmpty) return '';
  if (normalized.every((status) => status == normalized.first)) {
    return normalized.first;
  }
  if (normalized.contains('PUBLISHING')) return 'PUBLISHING';
  final waiting = normalized.where(_waitingStatuses.contains).length;
  final finished = normalized.where(_finishedStatuses.contains).length;
  if (waiting == normalized.length) return 'QUEUED';
  if (finished == normalized.length) return 'PARTIAL_PUBLISHED';
  if (waiting > 0 && finished > 0) return 'PUBLISHING';
  return normalized.first;
}

DateTime? _latest(Iterable<DateTime?> times) {
  DateTime? latest;
  for (final time in times) {
    if (time != null && (latest == null || time.isAfter(latest))) {
      latest = time;
    }
  }
  return latest;
}

/// One post that stands for [posts] in a list row. The clip, cover and
/// caption come from the first post; channels, results, account names and
/// per-channel settings come from all of them.
CalendarPostResult combinePostsForDisplay(List<PostSummaryResult> posts) {
  final lead = posts.first;
  final platforms = <String>{
    for (final post in posts)
      for (final platform in post.platforms) platform,
  }.toList()
    ..sort((a, b) => _platformRank(a).compareTo(_platformRank(b)));
  return CalendarPostResult(
    id: lead.id,
    caption: lead.caption,
    videoS3Key: lead.videoS3Key,
    platforms: platforms,
    status: combinedPostSendStatus(posts.map((post) => post.status)),
    createdAt: _latest(posts.map((post) => post.createdAt)) ?? lead.createdAt,
    updatedAt: _latest(posts.map((post) => post.updatedAt)),
    platformSettings: {
      for (final post in posts) ...post.platformSettings,
    },
    scheduledAt: lead.scheduledAt,
    publishedAt: _latest(posts.map((post) => post.publishedAt)),
    platformResults: [
      for (final post in posts) ...post.platformResults,
    ],
    videoUrl: lead.videoUrl,
    coverImageUrl: lead.coverImageUrl,
    coverImageS3Key: lead.coverImageS3Key,
    coverFrameTimeMs: lead.coverFrameTimeMs,
    platformAccountNames: {
      for (final post in posts) ...post.platformAccountNames,
    },
    thumbnailUrl: lead.thumbnailUrl,
    mediaDeletedAt: lead.mediaDeletedAt,
    changeRules: lead.changeRules,
    accountSet: lead.accountSet,
    sendGroupId: lead.sendGroupId,
    userId: lead is CalendarPostResult ? lead.userId : null,
  );
}
