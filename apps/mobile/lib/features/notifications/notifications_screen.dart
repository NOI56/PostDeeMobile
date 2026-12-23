import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_ui_languages.dart';
import '../../core/platform/notification_settings.dart';
import '../../core/theme/app_theme.dart';
import '../posts/post_detail_screen.dart';
import '../posts/posts_screen.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_motion.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_spring_motion.dart';
import '../shared/postdee_toast.dart';
import 'notification_permission_card.dart';
import 'notification_permission_state.dart';
import 'push_notification.dart';

class NotificationItem {
  const NotificationItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.body,
    required this.time,
    this.isUnread = false,
    this.postId,
    this.sourceNotification,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String body;
  final String time;
  final bool isUnread;
  final String? postId;
  final PostDeeNotification? sourceNotification;
}

/// How a notification row reads, so a sent post, one that needs a look, a
/// failed one and plain news no longer all show the same green bell (launch
/// audit 2026-12-08, C6). Icons and inks match the post status pills.
enum NotificationTone {
  success(Icons.check_circle_outline),
  attention(Icons.info_outline),
  failure(Icons.error_outline),
  info(Icons.notifications_none);

  const NotificationTone(this.icon);

  final IconData icon;

  Color get color => switch (this) {
        NotificationTone.success => AppTheme.statusDoneInk,
        NotificationTone.attention => AppTheme.statusWaitingInk,
        NotificationTone.failure => AppTheme.statusProblemInk,
        NotificationTone.info => AppTheme.statusNeutralInk,
      };
}

/// The "post not confirmed" titles the API sends in each language
/// (`publishNotifier.ts`, `unconfirmedTitles`). Matched only, never shown
/// from here.
const _unconfirmedPostTitles = {
  'ยังยืนยันผลโพสต์ไม่ได้',
  'Post not confirmed',
  'Chưa xác nhận được bài đăng',
  'Hindi pa makumpirma ang post',
  '投稿を確認できませんでした',
  'No pudimos confirmar la publicación',
  'Não foi possível confirmar a publicação',
};

/// The tone of a stored notification. The saved push keeps its type and
/// text but not the post's outcome, so a post result is read from its
/// title in any interface language; an unknown title reads as plain news.
@visibleForTesting
NotificationTone notificationToneFor(PostDeeNotification notification) {
  switch (notification.type) {
    case supportReplyPushType:
      return NotificationTone.info;
    case socialAccountSetCleanupPushType:
    case socialConnectionDisconnectedPushType:
    case teamCapacityAlertPushType:
    case firstCommentUnconfirmedPushType:
      return NotificationTone.attention;
    case firstCommentNotPostedPushType:
      return NotificationTone.failure;
  }
  final title = notification.title.trim();
  bool isTitle(String thai, String english) => postDeeUiLanguages.any(
      (language) =>
          postDeeTextForLocale(language.code, thai, english) == title);
  if (isTitle('ส่งคลิปสำเร็จ', 'Video delivered')) {
    return NotificationTone.success;
  }
  if (isTitle('ส่งคลิปสำเร็จบางช่องทาง', 'Video partially delivered') ||
      _unconfirmedPostTitles.contains(title)) {
    return NotificationTone.attention;
  }
  if (isTitle('ส่งคลิปไม่สำเร็จ', 'Video delivery failed')) {
    return NotificationTone.failure;
  }
  // "Your account was connected to another PostDee account".
  if (socialConnectionMovedCopy(
          (title: notification.title, body: notification.body),
          languageCode: 'en') !=
      null) {
    return NotificationTone.attention;
  }
  return NotificationTone.info;
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen(
      {super.key,
      this.items,
      this.center,
      this.onOpenPost,
      this.onOpenReminder,
      this.onOpenSupportChat,
      this.onOpenConnectChannels,
      this.onOpenAdminConsole,
      this.onOpenAllPosts,
      this.onPostAgain,
      this.permission,
      this.openNotificationSettings});
  final ValueChanged<String>? onOpenPost;

  /// Opens where the member finishes a due reminder post; without it the
  /// post's details open.
  final ValueChanged<String>? onOpenReminder;

  /// Opens the support chat from a "the team replied" notification.
  final VoidCallback? onOpenSupportChat;

  /// Opens Connect channels from an account-set cleanup notification.
  final VoidCallback? onOpenConnectChannels;

  /// Opens the admin console from a capacity alert (administrators only).
  final VoidCallback? onOpenAdminConsole;
  final VoidCallback? onOpenAllPosts;
  final PostAgainHandler? onPostAgain;

  /// Explicit list override (used by tests). When null the screen shows the
  /// live notifications from [center].
  final List<NotificationItem>? items;

  /// Live notification store. Defaults to the shared app instance.
  final PostDeeNotificationCenter? center;

  /// Whether the phone blocks notifications. Defaults to the shared app
  /// instance the push gateway reports to.
  final PostDeeNotificationPermission? permission;

  /// Opens the phone's notification settings for PostDee; tests pass their
  /// own.
  final NotificationSettingsOpener? openNotificationSettings;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with WidgetsBindingObserver {
  late final PostDeeNotificationCenter _center =
      widget.center ?? PostDeeNotificationCenter.instance;
  late final PostDeeNotificationPermission _permission =
      widget.permission ?? PostDeeNotificationPermission.instance;

  bool get _usesLiveCenter => widget.items == null;

  String _text(String thai, String english) =>
      _notificationsText(context, thai, english);

  @override
  void initState() {
    super.initState();
    if (_usesLiveCenter) {
      _center.addListener(_handleCenterChanged);
    }
    _permission.addListener(_handleCenterChanged);
    WidgetsBinding.instance.addObserver(this);
    unawaited(_permission.refresh());
  }

  @override
  void dispose() {
    if (_usesLiveCenter) {
      _center.removeListener(_handleCenterChanged);
    }
    _permission.removeListener(_handleCenterChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Settings: notifications may be on (or off) now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_permission.refresh());
  }

  Future<void> _openNotificationSettings() async {
    final opened = await (widget.openNotificationSettings ??
        PostDeeNotificationSettings.open)();
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(postDeeToast(
      Text(_text(
          'เปิดการตั้งค่าไม่ได้ กรุณาเปิดการแจ้งเตือนของ PostDee ในการตั้งค่าของเครื่อง',
          "Could not open Settings. Turn on PostDee notifications in your phone's settings.")),
      icon: Icons.notifications_rounded,
      tone: PostDeeToastTone.error,
    ));
  }

  void _handleCenterChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  List<NotificationItem> _resolveItems() {
    if (widget.items != null) {
      return widget.items!;
    }

    return _center.items.map(_toItem).toList();
  }

  bool get _hasUnread => _usesLiveCenter
      ? _center.hasUnread
      : _resolveItems().any((item) => item.isUnread);

  NotificationItem _toItem(PostDeeNotification notification) {
    final copy = _notificationMessageCopy(notification,
        languageCode: _notificationsLanguageCode(context));
    final tone = notificationToneFor(notification);
    return NotificationItem(
      icon: tone.icon,
      color: tone.color,
      title: copy.title,
      body: copy.body,
      time: _relativeTime(notification.receivedAt),
      isUnread: _center.isUnread(notification),
      postId: notification.postId,
      sourceNotification: notification,
    );
  }

  void _markRead(NotificationItem item) {
    final source = item.sourceNotification;
    if (_usesLiveCenter && source != null) _center.markRead(source);
  }

  /// A post result opens its post; a team reply opens the support chat; an
  /// account-set cleanup notice opens Connect channels; a capacity alert opens
  /// the admin console.
  VoidCallback? _tapAction(NotificationItem item) {
    final postId = item.postId;
    final openReminder = widget.onOpenReminder;
    if (postId != null &&
        openReminder != null &&
        (item.sourceNotification?.opensReminder ?? false)) {
      return () {
        _markRead(item);
        openReminder(postId);
      };
    }
    final openPost = widget.onOpenPost;
    if (postId != null && openPost != null) {
      return () {
        _markRead(item);
        openPost(postId);
      };
    }
    final openChat = widget.onOpenSupportChat;
    if (postId == null &&
        openChat != null &&
        (item.sourceNotification?.opensSupportChat ?? false)) {
      return () {
        _markRead(item);
        openChat();
      };
    }
    final openConnections = widget.onOpenConnectChannels;
    if (postId == null &&
        openConnections != null &&
        (item.sourceNotification?.opensConnectChannels ?? false)) {
      return () {
        _markRead(item);
        openConnections();
      };
    }
    final openAdmin = widget.onOpenAdminConsole;
    if (postId == null &&
        openAdmin != null &&
        (item.sourceNotification?.opensAdminConsole ?? false)) {
      return () {
        _markRead(item);
        openAdmin();
      };
    }
    return null;
  }

  void _openAllPosts() {
    final callback = widget.onOpenAllPosts;
    if (callback != null) {
      callback();
      return;
    }
    Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PostsScreen(onPostAgain: widget.onPostAgain)));
  }

  String _relativeTime(DateTime time) {
    final diff = DateTime.now().difference(time.toLocal());

    if (diff.inDays >= 1) {
      return _text('${diff.inDays} วันก่อน',
          '${diff.inDays} day${diff.inDays == 1 ? '' : 's'} ago');
    }
    if (diff.inHours >= 1) {
      return _text('${diff.inHours} ชม.ก่อน',
          '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago');
    }
    if (diff.inMinutes >= 1) {
      return _text('${diff.inMinutes} นาทีก่อน',
          '${diff.inMinutes} minute${diff.inMinutes == 1 ? '' : 's'} ago');
    }
    return _text('เมื่อสักครู่', 'Just now');
  }

  @override
  Widget build(BuildContext context) {
    final data = _resolveItems();
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    final canMarkAllRead = _hasUnread && _usesLiveCenter;
    // The website has no phone notification setting to open.
    final blockedCard = _permission.isBlocked && !PostDeeLayout.isWeb
        ? NotificationsBlockedCard(onOpenSettings: _openNotificationSettings)
        : null;
    final markAllRead = TextButton(
      onPressed: _center.markAllRead,
      style: TextButton.styleFrom(
        foregroundColor: AppTheme.accentCyanInk,
        textStyle: AppTheme.uiFont(
            fontSize: AppTheme.fontLabel, fontWeight: FontWeight.w600),
      ),
      child: PostDeeBalancedWrap(child: Text(_text('อ่านทั้งหมด', 'Mark all as read'))),
    );

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: largeText
            ? kToolbarHeight * MediaQuery.textScalerOf(context).scale(16) / 16
            : null,
        title: Text(
          _text('การแจ้งเตือน', 'Notifications'),
          maxLines: largeText ? 2 : 1,
          softWrap: largeText,
          overflow: largeText ? TextOverflow.visible : TextOverflow.ellipsis,
          style: const TextStyle(
              fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
        actions: [
          if (canMarkAllRead && !largeText) markAllRead,
        ],
      ),
      body: SafeArea(
        child: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: Column(
            children: [
              if (canMarkAllRead && largeText)
                Align(alignment: Alignment.centerRight, child: markAllRead),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                // One quiet row; with large text the link moves under the note.
                child: Flex(
                  direction: largeText ? Axis.vertical : Axis.horizontal,
                  crossAxisAlignment: largeText
                      ? CrossAxisAlignment.end
                      : CrossAxisAlignment.center,
                  children: [
                    // The website receives none; the empty list says so.
                    if (PostDeeLayout.isWeb)
                      if (largeText) const SizedBox.shrink() else const Spacer()
                    else if (largeText)
                      const SizedBox(
                          width: double.infinity,
                          child: _NotificationSessionNotice())
                    else
                      const Expanded(child: _NotificationSessionNotice()),
                    TextButton(
                      key: const ValueKey('notifications-open-posts'),
                      onPressed: _openAllPosts,
                      child: PostDeeBalancedWrap(child: Text(_text('ดูโพสต์ทั้งหมด', 'View all posts'))),
                    ),
                  ],
                ),
              ),
              Expanded(
                // The blocked card scrolls with the list, so large text on a
                // small phone never pushes the list off the screen.
                child: data.isEmpty
                    ? SingleChildScrollView(
                        child: Column(children: [
                        if (blockedCard != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                            child: blockedCard,
                          ),
                        const _NotificationsEmptyState(),
                      ]))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                        itemCount: data.length + (blockedCard == null ? 0 : 1),
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          if (blockedCard != null) {
                            if (index == 0) return blockedCard;
                            index -= 1;
                          }
                          return _NotificationTile(
                            item: data[index],
                            onTap: _tapAction(data[index]),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationSessionNotice extends StatelessWidget {
  const _NotificationSessionNotice();

  // Owner decision 2026-12-01: a one-line hint is text only, without a
  // small icon in front of it.
  @override
  Widget build(BuildContext context) {
    return PostDeeBalancedWrap(child: Text(
      keepWordsTogether(_notificationsText(
          context,
          'แสดงแจ้งเตือนที่เครื่องนี้ได้รับในช่วง 30 วันล่าสุด',
          'Notifications this phone received in the last 30 days')),
      style: AppTheme.captionText,
    ));
  }
}

class _NotificationTile extends StatefulWidget {
  const _NotificationTile({required this.item, this.onTap});

  final NotificationItem item;
  final VoidCallback? onTap;

  @override
  State<_NotificationTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<_NotificationTile>
    with SingleTickerProviderStateMixin {
  /// 1 while the row looks unread; runs to 0 when it is read on screen.
  late final AnimationController _unread = AnimationController(
    vsync: this,
    duration: PostDeeMotion.stateChange,
    value: widget.item.isUnread ? 1 : 0,
  );

  NotificationItem get item => widget.item;

  /// The same notification as before, not another one reusing this row.
  bool _sameNotification(NotificationItem old, NotificationItem next) {
    final source = old.sourceNotification;
    if (source != null || next.sourceNotification != null) {
      return identical(source, next.sourceNotification);
    }
    return old.title == next.title &&
        old.body == next.body &&
        old.time == next.time;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!postDeeMotionAllowed(context)) _settle();
  }

  @override
  void didUpdateWidget(covariant _NotificationTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasUnread = oldWidget.item.isUnread;
    if (wasUnread == item.isUnread) return;
    if (wasUnread &&
        _sameNotification(oldWidget.item, item) &&
        postDeeMotionAllowed(context)) {
      _unread.reverse(from: 1);
    } else {
      _settle();
    }
  }

  void _settle() {
    _unread.stop();
    _unread.value = item.isUnread ? 1 : 0;
  }

  @override
  void dispose() {
    _unread.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    // From 1.2x text the time moves under the title: beside it, a long
    // relative time (Filipino) left the title a few letters per line.
    final stackTime = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    // Read rows have no marker slot; while a row is read on screen the
    // marker shrinks out and the title moves into its place.
    final title = AnimatedBuilder(
      animation: _unread,
      builder: (context, _) {
        final shown = PostDeeMotion.enter.transform(_unread.value);
        final unread = shown > 0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (unread)
              ClipRect(
                clipBehavior: shown < 1 ? Clip.hardEdge : Clip.none,
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: shown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Transform.scale(
                      scale: shown,
                      child: PostDeeFade(
                        key: const ValueKey('notifications-unread-marker'),
                        opacity: shown,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppTheme.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                  ]),
                ),
              ),
            Expanded(
              // Two lines: the time beside it leaves a longer title in
              // English, Vietnamese or Filipino too little room for one.
              child: PostDeeBalancedWrap(child: Text(
                item.title,
                maxLines: largeText ? null : 2,
                overflow: largeText ? null : TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppTheme.fontLabel,
                  fontWeight: shown >= .5 ? FontWeight.w700 : FontWeight.w600,
                  color: Color.lerp(
                      AppTheme.textSecondary, AppTheme.textPrimary, shown),
                ),
              )),
            ),
          ],
        );
      },
    );
    final time = Text(
      item.time,
      style: TextStyle(fontSize: AppTheme.fontMicro, color: AppTheme.textMuted),
    );
    return PostDeePressFeedback(child: InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.glass,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The icon says what kind of news this is (sent, needs a look,
            // failed, or plain news), so it is drawn bare, without a tinted
            // tile behind it.
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(item.icon,
                  key: const ValueKey('notifications-row-icon'),
                  color: item.color,
                  size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (stackTime)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, const SizedBox(height: 4), time],
                    )
                  else
                    Row(children: [
                      Expanded(child: title),
                      const SizedBox(width: 8),
                      time,
                    ]),
                  const SizedBox(height: 4),
                  PostDeeBalancedWrap(child: Text(
                    item.body,
                    style: TextStyle(
                      fontSize: AppTheme.fontCaption,
                      height: 1.45,
                      color: AppTheme.textSecondary,
                    ),
                  )),
                ],
              ),
            ),
          ],
        ),
      ),
    ));
  }
}

class _NotificationsEmptyState extends StatelessWidget {
  const _NotificationsEmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 50, 24, 50),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          // Owner decision 2026-12-01: text only, no decorative icon chip.
          children: [
            PostDeeBalancedWrap(child: Text(
              _notificationsText(
                  context, 'ไม่มีการแจ้งเตือน', 'No notifications'),
              style: TextStyle(
                fontSize: AppTheme.fontBody,
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            )),
            const SizedBox(height: 6),
            PostDeeBalancedWrap(child: Text(
              PostDeeLayout.isWeb
                  ? _notificationsText(
                      context,
                      'เว็บไซต์ไม่ส่งการแจ้งเตือน ดูผลการโพสต์ได้ที่ "โพสต์ทั้งหมด"',
                      'The website does not send notifications. See post results in All posts.')
                  : _notificationsText(
                      context,
                      'ผลการส่งโพสต์ที่เครื่องนี้ได้รับจะแสดงที่นี่',
                      'Post delivery results received on this device will appear here.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTheme.fontCaption,
                height: 1.5,
                color: AppTheme.textMuted,
              ),
            )),
          ],
        ),
      ),
    );
  }
}

String _notificationsLanguageCode(BuildContext context) =>
    postDeeLanguageCode(context);

String _notificationsText(BuildContext context, String thai, String english) =>
    postDeeText(context, thai, english);

({String title, String body}) _notificationMessageCopy(
  PostDeeNotification notification, {
  required String languageCode,
}) {
  // Translate exact known templates in any supported language, retaining the
  // original payload and read identity. Unknown/user-written copy stays intact.
  const templates = [
    (
      thai: (
        title: 'ส่งคลิปสำเร็จ',
        body: 'ระบบส่งคลิปไปยังช่องทางที่เลือกเรียบร้อยแล้ว แตะเพื่อดูผลลัพธ์'
      ),
      english: (
        title: 'Video delivered',
        body:
            'Your video was sent to the selected channels. Tap to view the result.'
      ),
    ),
    (
      thai: (
        title: 'ส่งคลิปสำเร็จบางช่องทาง',
        body: 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'
      ),
      english: (
        title: 'Video partially delivered',
        body: 'Your video could not be sent to some channels. Tap for details.'
      ),
    ),
    (
      thai: (
        title: 'ส่งคลิปไม่สำเร็จ',
        body: 'ส่งคลิปไปยังช่องทางที่เลือกไม่สำเร็จ แตะเพื่อดูรายละเอียด'
      ),
      english: (
        title: 'Video delivery failed',
        body:
            'Your video could not be sent to the selected channels. Tap for details.'
      ),
    ),
    (
      thai: (
        title: 'ทีมงาน PostDee ตอบกลับแล้ว',
        body: 'แตะเพื่ออ่านคำตอบในแชทกับทีมงาน'
      ),
      english: (
        title: 'The PostDee team replied',
        body: 'Tap to read the reply in your support chat.'
      ),
    ),
    (
      thai: (
        title: 'มีข้อความใหม่ถึงทีมงาน PostDee',
        body: 'เปิดเว็บแอดมินเพื่ออ่านและตอบกลับ'
      ),
      english: (
        title: 'New message for the PostDee team',
        body: 'Open the admin console to read and reply.'
      ),
    ),
  ];
  final received = (title: notification.title, body: notification.body);
  for (final template in templates) {
    final variants = postDeeUiLanguages.map((language) => language.code).map(
        (code) => (
          title: postDeeTextForLocale(
              code, template.thai.title, template.english.title),
          body: postDeeTextForLocale(
              code, template.thai.body, template.english.body),
        ));
    if (variants.contains(received)) {
      return (
        title: postDeeTextForLocale(
            languageCode, template.thai.title, template.english.title),
        body: postDeeTextForLocale(
            languageCode, template.thai.body, template.english.body),
      );
    }
  }
  final moved = socialConnectionMovedCopy(received, languageCode: languageCode);
  if (moved != null) return moved;
  return (
    title: received.title.isEmpty
        ? postDeeTextForLocale(languageCode, 'การแจ้งเตือน', 'Notification')
        : received.title,
    body: received.body,
  );
}

const _movedPlatformLabels = 'TikTok|YouTube|Instagram|Facebook|Threads';
final _movedThaiTitle = RegExp('^ย้ายบัญชี ($_movedPlatformLabels) ไปแล้ว\$');
final _movedEnglishTitle = RegExp('^($_movedPlatformLabels) account moved\$');
final _movedThaiBody = RegExp(
    '^บัญชี ($_movedPlatformLabels)(?: "(.*)")? ถูกเชื่อมกับบัญชี PostDee อื่นแล้ว '
    'โพสต์ \\1 ที่ตั้งเวลาไว้ถูกยกเลิก หากไม่ได้ทำเอง ให้เชื่อมต่อใหม่ในหน้าเชื่อมต่อช่องทาง\$');
final _movedEnglishBody = RegExp(
    '^Your ($_movedPlatformLabels) account(?: "(.*)")? was connected to another PostDee account\\. '
    "Your scheduled \\1 posts were cancelled\\. If this wasn't you, reconnect it on the Connect channels page\\.\$");
final _movedVietnameseTitle =
    RegExp('^Tài khoản ($_movedPlatformLabels) đã được chuyển\$');
final _movedVietnameseBody = RegExp(
    '^Tài khoản ($_movedPlatformLabels)(?: "(.*)")? đã được kết nối với một tài khoản PostDee khác\\. '
    'Các bài đăng \\1 đã lên lịch của bạn đã bị hủy\\. Nếu bạn không thực hiện việc này, hãy kết nối lại tại trang Kết nối kênh\\.\$');
final _movedFilipinoTitle =
    RegExp('^Nailipat ang ($_movedPlatformLabels) account\$');
final _movedFilipinoBody = RegExp(
    '^Ang ($_movedPlatformLabels) account mo(?: "(.*)")? ay nakakonekta na sa ibang PostDee account\\. '
    'Nakansela ang mga naka-iskedyul mong \\1 post\\. Kung hindi ikaw ang gumawa nito, ikonekta itong muli sa pahinang “Ikonekta ang mga channel”\\.\$');
final _movedJapaneseTitle =
    RegExp('^($_movedPlatformLabels)アカウントが移動されました\$');
final _movedJapaneseBody = RegExp(
    '^($_movedPlatformLabels)アカウント(?:「(.*)」)?が別のPostDeeアカウントに連携されました。'
    '予約していた\\1の投稿はキャンセルされました。心当たりがない場合は、「チャンネルを連携」ページで再連携してください。\$');
final _movedSpanishTitle =
    RegExp('^Se movió la cuenta de ($_movedPlatformLabels)\$');
final _movedSpanishBody = RegExp(
    '^Tu cuenta de ($_movedPlatformLabels)(?: "(.*)")? se conectó a otra cuenta de PostDee\\. '
    'Se cancelaron tus publicaciones programadas de \\1\\. Si no fuiste tú, vuelve a conectarla en la página Conectar canales\\.\$');
final _movedPortugueseTitle =
    RegExp('^A conta do ($_movedPlatformLabels) foi movida\$');
final _movedPortugueseBody = RegExp(
    '^Sua conta do ($_movedPlatformLabels)(?: "(.*)")? foi conectada a outra conta PostDee\\. '
    'Seus posts agendados no \\1 foram cancelados\\. Se não foi você, reconecte-a na página Conectar canais\\.\$');
// Notices received before the copy revision must still switch languages.
final _legacyMovedFilipinoBody = RegExp(
    '^Ang ($_movedPlatformLabels) account mo(?: "(.*)")? ay nakakonekta na sa ibang PostDee account\\. '
    'Nakansela ang mga naka-schedule mong \\1 post\\. Kung hindi ikaw ang gumawa nito, ikonekta itong muli sa pahina ng Ikonekta ang mga channel\\.\$');

/// Translates the "social account moved" push (API
/// `socialConnectionMovedNotifier`) between the UI languages, keeping the
/// account name. Returns null for any other notification.
@visibleForTesting
({String title, String body})? socialConnectionMovedCopy(
  ({String title, String body}) received, {
  required String languageCode,
}) {
  RegExpMatch? title;
  RegExpMatch? body;
  for (final patterns in [
    (_movedThaiTitle, _movedThaiBody),
    (_movedEnglishTitle, _movedEnglishBody),
    (_movedVietnameseTitle, _movedVietnameseBody),
    (_movedFilipinoTitle, _movedFilipinoBody),
    (_movedFilipinoTitle, _legacyMovedFilipinoBody),
    (_movedJapaneseTitle, _movedJapaneseBody),
    (_movedSpanishTitle, _movedSpanishBody),
    (_movedPortugueseTitle, _movedPortugueseBody),
  ]) {
    final candidateTitle = patterns.$1.firstMatch(received.title);
    final candidateBody = patterns.$2.firstMatch(received.body);
    if (candidateTitle != null &&
        candidateBody != null &&
        candidateTitle.end == received.title.length &&
        candidateBody.end == received.body.length &&
        candidateTitle.group(1) == candidateBody.group(1)) {
      title = candidateTitle;
      body = candidateBody;
      break;
    }
  }
  final label = title?.group(1);
  if (label == null || body == null) return null;
  final name = body.group(2);
  final quoted = name == null || name.trim().isEmpty ? '' : ' "$name"';
  if (languageCode == 'th') {
    return (
      title: 'ย้ายบัญชี $label ไปแล้ว',
      body: 'บัญชี $label$quoted ถูกเชื่อมกับบัญชี PostDee อื่นแล้ว '
          'โพสต์ $label ที่ตั้งเวลาไว้ถูกยกเลิก หากไม่ได้ทำเอง ให้เชื่อมต่อใหม่ในหน้าเชื่อมต่อช่องทาง',
    );
  }
  if (languageCode == 'vi') {
    return (
      title: 'Tài khoản $label đã được chuyển',
      body:
          'Tài khoản $label$quoted đã được kết nối với một tài khoản PostDee khác. '
          'Các bài đăng $label đã lên lịch của bạn đã bị hủy. Nếu bạn không thực hiện việc này, hãy kết nối lại tại trang Kết nối kênh.',
    );
  }
  if (languageCode == 'ja') {
    return (
      title: '$labelアカウントが移動されました',
      body: '$labelアカウント${name == null || name.trim().isEmpty ? '' : '「$name」'}'
          'が別のPostDeeアカウントに連携されました。'
          '予約していた$labelの投稿はキャンセルされました。心当たりがない場合は、「チャンネルを連携」ページで再連携してください。',
    );
  }
  if (languageCode == 'es') {
    return (
      title: 'Se movió la cuenta de $label',
      body: 'Tu cuenta de $label$quoted se conectó a otra cuenta de PostDee. '
          'Se cancelaron tus publicaciones programadas de $label. Si no fuiste tú, vuelve a conectarla en la página Conectar canales.',
    );
  }
  if (languageCode == 'pt') {
    return (
      title: 'A conta do $label foi movida',
      body: 'Sua conta do $label$quoted foi conectada a outra conta PostDee. '
          'Seus posts agendados no $label foram cancelados. Se não foi você, reconecte-a na página Conectar canais.',
    );
  }
  if (languageCode == 'tl' || languageCode == 'fil') {
    return (
      title: 'Nailipat ang $label account',
      body:
          'Ang $label account mo$quoted ay nakakonekta na sa ibang PostDee account. '
          'Nakansela ang mga naka-iskedyul mong $label post. Kung hindi ikaw ang gumawa nito, ikonekta itong muli sa pahinang “Ikonekta ang mga channel”.',
    );
  }
  return (
    title: '$label account moved',
    body:
        'Your $label account$quoted was connected to another PostDee account. '
        "Your scheduled $label posts were cancelled. If this wasn't you, reconnect it on the Connect channels page.",
  );
}
