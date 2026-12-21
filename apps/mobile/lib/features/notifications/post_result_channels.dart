import '../../core/localization/postdee_text.dart';
import '../../core/network/postdee_api_client.dart';
import '../platforms/social_platform.dart';
import '../platforms/social_platform_kinds.dart';
import '../shared/post_delivery_outcome.dart';
import '../shared/postdee_line_breaks.dart';
import 'firebase_push_messaging_gateway.dart';

/// How one channel of a finished post went.
enum PostResultChannelState {
  sent,
  failed,

  /// Still sending, or the result could not be confirmed: the clip may be
  /// there, so it is never shown as sent or failed.
  unknown,
}

typedef PostResultChannel = ({
  SocialPlatform platform,
  PostResultChannelState state,
});

/// The channels PostDee posted [post] to and how each went, in the post's
/// own order. Reminder channels are left out: the member posts those.
List<PostResultChannel> postResultChannels(PostSummaryResult post) => [
      for (final code in {...post.platforms})
        if (socialPlatformFromApiValue(code) case final platform?
            when !platform.isReminder)
          (platform: platform, state: _stateOf(_resultFor(post, code))),
    ];

PostPlatformResult? _resultFor(PostSummaryResult post, String code) =>
    post.platformResults.where((result) => result.platform == code).firstOrNull;

PostResultChannelState _stateOf(PostPlatformResult? result) {
  switch (result?.status.trim().toUpperCase()) {
    case 'PUBLISHED':
      final outcome = result!.deliveryOutcome;
      return outcome == null || isKnownDeliveryOutcome(outcome)
          ? PostResultChannelState.sent
          : PostResultChannelState.unknown;
    case 'FAILED':
      return result!.errorMessage?.trim() == publishResultUnconfirmedError
          ? PostResultChannelState.unknown
          : PostResultChannelState.failed;
  }
  return PostResultChannelState.unknown;
}

/// What the post result card says.
class PostResultSummary {
  const PostResultSummary({
    required this.title,
    required this.detail,
    this.detailIsCaption = false,
    this.channels = const [],
    this.actionLabel,
  });

  final String title;

  /// The post's caption, or the push's own text.
  final String detail;
  final bool detailIsCaption;

  /// Empty while the post is not known, and for news that is not a result.
  final List<PostResultChannel> channels;

  /// What a tap opens, in words; null without [channels].
  final String? actionLabel;
}

/// [keepWordsTogether] plus "รายละเอียด" (details), which the line breaker
/// split as "ดูราย|ละเอียด" in the failed post push at 390 dp (2026-12-22).
/// Kept to this card: adding it to [postDeeThaiCompounds] would change the
/// drawn text of every screen that says it.
String _keepPushWords(String text) => keepWordsTogether(text)
    .replaceAll('รายละเอียด', 'ราย${postDeeWordJoiner}ละเอียด');

/// The words and channels for [message], with [post] once it was read.
///
/// The title counts the channels and the second line is the post's caption,
/// because the channel marks already say what went where. The push's own
/// words stay whenever they say more than the marks can, or when the post
/// and the push do not agree yet:
/// - a channel's result is not known ("check it before posting again");
/// - TikTok has the clip as a draft the member still has to post;
/// - the news is not a post result (a due reminder, a first comment).
PostResultSummary postResultSummaryFor(
  PushNotificationMessage message,
  PostSummaryResult? post, {
  required String languageCode,
}) {
  final pushTitle = _keepPushWords(message.title.trim());
  final pushBody = _keepPushWords(message.body.trim());
  final channels = post == null || message.type != publishResultPushType
      ? const <PostResultChannel>[]
      : postResultChannels(post);
  if (post == null || channels.isEmpty) {
    return PostResultSummary(title: pushTitle, detail: pushBody);
  }
  String text(String thai, String english) =>
      postDeeTextForLocale(languageCode, thai, english);
  int count(PostResultChannelState state) =>
      channels.where((channel) => channel.state == state).length;
  final total = channels.length;
  final sent = count(PostResultChannelState.sent);
  final failed = count(PostResultChannelState.failed);
  final outcome = message.outcome?.trim().toUpperCase();
  final settled = switch (outcome) {
    'PUBLISHED' => sent == total,
    'PARTIAL_PUBLISHED' => sent > 0 && failed > 0 && sent + failed == total,
    'FAILED' => failed == total,
    _ => false,
  };
  final actionLabel = outcome == 'PUBLISHED'
      ? text('ดูผลลัพธ์', 'See the result')
      : text('ดูรายละเอียด', 'See details');
  if (!settled) {
    return PostResultSummary(
        title: pushTitle,
        detail: pushBody,
        channels: channels,
        actionLabel: actionLabel);
  }
  final title = switch (outcome) {
    'PUBLISHED' when total > 1 =>
      text('ส่งครบ {count} ช่องทางแล้ว', 'Sent to all {count} channels'),
    'PARTIAL_PUBLISHED' => text('ส่งได้ {sent} จาก {count} ช่องทาง',
        'Sent to {sent} of {count} channels'),
    _ => null,
  };
  final tikTokDraft = isProviderDraftOutcome(
      _resultFor(post, SocialPlatform.tiktok.apiValue)?.deliveryOutcome);
  return PostResultSummary(
    title: title == null
        ? pushTitle
        : keepWordsTogether(title
            .replaceAll('{sent}', '$sent')
            .replaceAll('{count}', '$total')),
    detail: tikTokDraft
        ? pushBody
        : post.captionPreview.replaceAll(RegExp(r'\s+'), ' ').trim(),
    detailIsCaption: !tikTokDraft,
    channels: channels,
    actionLabel: actionLabel,
  );
}

/// What a screen reader says for one channel's logo and mark.
String postResultChannelLabel(PostResultChannel channel, String languageCode) {
  final state = switch (channel.state) {
    PostResultChannelState.sent =>
      postDeeTextForLocale(languageCode, 'ส่งสำเร็จ', 'Delivered'),
    PostResultChannelState.failed =>
      postDeeTextForLocale(languageCode, 'ส่งไม่สำเร็จ', 'Failed'),
    PostResultChannelState.unknown =>
      postDeeTextForLocale(languageCode, 'ไม่ทราบผล', 'Result unknown'),
  };
  return '${channel.platform.label}: $state';
}
