import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/layout/postdee_layout.dart';
import '../../core/localization/postdee_text.dart';
import '../../core/localization/postdee_localizations.dart';
import '../../core/network/api_error_message.dart';
import '../../core/network/postdee_api_client.dart';
import '../../core/theme/app_theme.dart';
import '../home/home_service_status_banner.dart';
import '../shared/postdee_date_format.dart';
import '../shared/postdee_line_breaks.dart';
import '../shared/postdee_notice.dart';
import '../shared/postdee_press_feedback.dart';
import '../shared/postdee_skeleton.dart';
import 'support_chat_email_panel.dart';
import 'support_chat_media.dart';
import 'support_chat_motion.dart';
import 'support_picture.dart';

typedef SupportChatLoader = Future<SupportChatResult> Function({String? after});
typedef SupportMessageSender = Future<SupportMessageResult> Function({
  required String id,
  required String body,
});
typedef SupportTeamRequester = Future<void> Function();
typedef SupportStickerSender = Future<SupportMessageResult> Function({
  required String id,
  required String sticker,
});
typedef SupportImageSender = Future<SupportMessageResult> Function({
  required String id,
  required Uint8List bytes,
  required String contentType,
});

/// A random version-4 UUID, made once per message so the server recognizes
/// a retry after a lost response instead of storing the message twice.
String newSupportMessageId([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => source.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// The member's chat with the PostDee team. Known service problems show at
/// the top, and new replies are polled while the screen is open. While Dot
/// (shown as น้องดี, or Dee outside Thai),
/// the AI helper, is on it answers most questions; the member can also ask
/// the team to look, and Dot keeps helping until they reply. Members can
/// also send the app's stickers and pictures (never videos), and both sides
/// see typing dots (2026-12-03).
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({
    super.key,
    this.loadChat,
    this.sendMessage,
    this.loadServiceStatus,
    this.requestTeam,
    this.pollInterval = const Duration(seconds: 5),
    this.newMessageId = newSupportMessageId,
    this.now,
    this.requestReplyNotifications,
    this.sendSticker,
    this.sendImage,
    this.loadImage,
    this.sendTyping,
    this.pickPicture,
    this.openEmail,
  });

  final SupportChatLoader? loadChat;
  final SupportMessageSender? sendMessage;
  final HomeServiceStatusLoader? loadServiceStatus;
  final SupportTeamRequester? requestTeam;
  final Duration pollInterval;
  final String Function() newMessageId;
  final DateTime Function()? now;

  /// Asks for permission to notify the member when the team replies. Called
  /// once per visit, after the first message is delivered or the team is
  /// asked to look; it is optional, so a failure is ignored.
  final Future<void> Function()? requestReplyNotifications;

  final SupportStickerSender? sendSticker;
  final SupportImageSender? sendImage;
  final SupportPictureLoader? loadImage;

  /// Tells the team the member is typing. Without it the signal goes to the
  /// API only when the chat itself comes from the API ([loadChat] is null).
  final Future<void> Function()? sendTyping;

  /// Lets the member choose a picture; defaults to the phone's photo picker.
  final Future<SupportPicture?> Function()? pickPicture;

  /// Opens the mail app from the free plan's email panel; defaults to the
  /// phone's mail app.
  final SupportEmailOpener? openEmail;

  static var _openCount = 0;

  /// Whether a support chat is on screen. A tapped reply notification uses
  /// this to avoid stacking a second chat: the open one already refreshes
  /// when the app comes back to the foreground.
  static bool get isOpen => _openCount > 0;

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _Outgoing {
  _Outgoing(this.id, this.body, {this.sticker, this.picture});

  final String id;
  final String body;
  final String? sticker;
  final SupportPicture? picture;
  bool failed = false;
}

enum _SupportChatOperation { load, send, handoff, pick }

class _SupportChatFailure {
  const _SupportChatFailure(this.error, this.operation);

  final Object error;
  final _SupportChatOperation operation;

  String message(bool isThai) {
    final cause = error;
    String text(String thai, String english) => isThai ? thai : english;
    if (operation == _SupportChatOperation.send && cause is ApiException) {
      switch (cause.code) {
        case 'SUPPORT_MESSAGE_LIMIT':
          return text('วันนี้ส่งข้อความครบจำนวนแล้ว รอทีมงานตอบกลับก่อน',
              'You have reached the daily message limit. Wait for the team to reply.');
        case 'SUPPORT_IMAGE_LIMIT':
          return text('วันนี้ส่งรูปครบจำนวนแล้ว ลองส่งใหม่ภายหลัง',
              "You have reached today's picture limit. Try again later.");
        case 'SUPPORT_IMAGE_TOO_LARGE':
          return text('รูปนี้ใหญ่เกินไป กรุณาเลือกรูปอื่น',
              'This picture is too large. Please choose another one.');
        case 'SUPPORT_IMAGE_INVALID':
          return text('ส่งรูปนี้ไม่ได้ กรุณาเลือกรูปอื่น',
              'This picture cannot be sent. Please choose another one.');
        case 'SUPPORT_IMAGES_UNAVAILABLE':
          return text('ตอนนี้ยังส่งรูปไม่ได้ กรุณาลองใหม่ภายหลัง',
              'Pictures cannot be sent right now. Please try again later.');
      }
    }
    if (cause is SupportPictureException) {
      return cause.problem == SupportPictureProblem.tooDetailed
          ? text('รูปนี้ใหญ่เกินไป กรุณาเลือกรูปอื่น',
              'This picture is too large. Please choose another one.')
          : text('ส่งรูปนี้ไม่ได้ กรุณาเลือกรูปอื่น',
              'This picture cannot be sent. Please choose another one.');
    }
    final fallback = switch (operation) {
      _SupportChatOperation.load => isThai
          ? 'โหลดแชทไม่สำเร็จ กรุณาลองใหม่อีกครั้ง'
          : 'Could not load the chat. Please try again.',
      _SupportChatOperation.send => isThai
          ? 'ส่งข้อความไม่สำเร็จ แตะข้อความเพื่อส่งอีกครั้ง'
          : 'Could not send the message. Tap it to retry.',
      _SupportChatOperation.handoff => isThai
          ? 'ส่งต่อให้ทีมงานไม่สำเร็จ กรุณาลองใหม่อีกครั้ง'
          : 'Could not send your request to the team. Please try again.',
      _SupportChatOperation.pick => isThai
          ? 'เปิดรูปภาพไม่สำเร็จ กรุณาลองใหม่'
          : 'Could not open your photos. Please try again.',
    };
    return apiErrorMessage(error,
        fallbackMessage: fallback, languageCode: isThai ? 'th' : 'en');
  }
}

class _SupportChatScreenState extends State<SupportChatScreen>
    with WidgetsBindingObserver {
  PostDeeApiClient? _client;
  final _messages = <SupportMessageResult>[];
  final _outgoing = <_Outgoing>[];
  // Ids of messages that arrived while the chat is open and whose row has
  // not been built yet; each fades in once, when its first row is built.
  final _arriving = <String>{};
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  String? _cursor;
  var _loading = true;
  _SupportChatFailure? _loadError;
  _SupportChatFailure? _sendError;
  var _botAvailable = false;
  var _botEnabled = true;
  var _handingOff = false;
  var _teamRequested = false;
  var _askedForReplyNotifications = false;
  var _teamTyping = false;
  // False on the free plan: the chat is read-only and the email panel takes
  // the composer's place (owner decision 2026-12-09).
  var _canSend = true;
  var _supportEmail = supportChatFallbackEmail;
  var _pickingPicture = false;
  late final _pictures = SupportPictureCache(
      (id) => (widget.loadImage ?? (_client ??= PostDeeApiClient()).loadSupportImage)(id));
  late final _typing = SupportTypingSignal(() => (widget.sendTyping ??
      (widget.loadChat == null
          ? (_client ??= PostDeeApiClient()).sendSupportTyping
          : () async {}))());
  Timer? _timer;
  var _polling = false;
  var _appResumed = true;
  var _generation = 0;

  SupportChatLoader get _load =>
      widget.loadChat ?? (_client ??= PostDeeApiClient()).loadSupportChat;
  SupportTeamRequester get _requestTeam =>
      widget.requestTeam ??
      (_client ??= PostDeeApiClient()).requestSupportTeam;
  bool get _botActive => _botAvailable && _botEnabled;
  SupportMessageSender get _send =>
      widget.sendMessage ??
      (_client ??= PostDeeApiClient()).sendSupportMessage;
  SupportStickerSender get _sendSticker =>
      widget.sendSticker ??
      (_client ??= PostDeeApiClient()).sendSupportSticker;
  SupportImageSender get _sendImage =>
      widget.sendImage ?? (_client ??= PostDeeApiClient()).sendSupportImage;

  @override
  void initState() {
    super.initState();
    SupportChatScreen._openCount += 1;
    WidgetsBinding.instance.addObserver(this);
    _composer.addListener(() {
      _typing.textChanged(_composer.text);
      setState(() {});
    });
    _initialLoad();
  }

  @override
  void dispose() {
    SupportChatScreen._openCount -= 1;
    _generation++;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    if (_appResumed) unawaited(_poll());
    _syncTimer();
  }

  // Polls only while the chat is loaded and the app is in the foreground.
  void _syncTimer() {
    final shouldRun =
        mounted && _appResumed && !_loading && _loadError == null;
    if (shouldRun && _timer == null) {
      _timer = Timer.periodic(widget.pollInterval, (_) => unawaited(_poll()));
    } else if (!shouldRun) {
      _timer?.cancel();
      _timer = null;
    }
  }

  Future<void> _initialLoad() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final result = await _load();
      if (!mounted || generation != _generation) return;
      setState(() {
        // History already there when the chat opens does not animate.
        _arriving.clear();
        _messages
          ..clear()
          ..addAll(result.messages);
        _cursor = result.cursor;
        _botAvailable = result.botAvailable;
        _botEnabled = result.botEnabled;
        _teamRequested = result.teamRequested;
        _teamTyping = result.teamTyping;
        _canSend = result.canSend;
        _supportEmail = result.supportEmail;
        _loading = false;
      });
      _scrollToEnd();
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loading = false;
        _loadError = _SupportChatFailure(error, _SupportChatOperation.load);
      });
    }
    _syncTimer();
  }

  Future<void> _poll() async {
    if (_polling || _loading || _loadError != null || !mounted) return;
    _polling = true;
    final generation = _generation;
    try {
      final result = await _load(after: _cursor);
      if (!mounted || generation != _generation) return;
      if (result.botAvailable != _botAvailable ||
          result.botEnabled != _botEnabled ||
          result.teamRequested != _teamRequested ||
          result.teamTyping != _teamTyping ||
          result.canSend != _canSend ||
          result.supportEmail != _supportEmail) {
        setState(() {
          _botAvailable = result.botAvailable;
          _botEnabled = result.botEnabled;
          _teamRequested = result.teamRequested;
          _teamTyping = result.teamTyping;
          // Buying a plan while the chat is open opens the composer.
          _canSend = result.canSend;
          _supportEmail = result.supportEmail;
        });
      }
      _merge(result.messages, cursor: result.cursor);
    } catch (_) {
      // A missed poll is simply retried on the next tick.
    } finally {
      _polling = false;
    }
  }

  // Sent messages are merged without moving the cursor, so a team reply that
  // landed meanwhile is still fetched by the next poll.
  void _merge(List<SupportMessageResult> incoming, {String? cursor}) {
    final known = _messages.map((message) => message.id).toSet();
    final fresh =
        incoming.where((message) => !known.contains(message.id)).toList();
    // A sent message already entered as its pending row; its delivery keeps
    // that id and must not enter again.
    final pending = {for (final outgoing in _outgoing) outgoing.id};
    setState(() {
      _arriving.addAll(fresh
          .map((message) => message.id)
          .where((id) => !pending.contains(id)));
      _messages
        ..addAll(fresh)
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      _outgoing.removeWhere(
          (pending) => _messages.any((message) => message.id == pending.id));
      if (cursor != null) _cursor = cursor;
    });
    if (fresh.isNotEmpty) _scrollToEnd();
  }

  Future<void> _submit() async {
    final body = _composer.text.trim();
    if (body.isEmpty) return;
    _composer.clear();
    _typing.messageSent();
    await _enqueue(_Outgoing(widget.newMessageId(), body));
  }

  Future<void> _chooseSticker() async {
    if (_loading) return;
    final sticker = await showSupportStickerSheet(context);
    if (sticker == null || !mounted) return;
    await _enqueue(_Outgoing(widget.newMessageId(), '', sticker: sticker));
  }

  Future<void> _choosePicture() async {
    if (_pickingPicture || _loading) return;
    setState(() {
      _pickingPicture = true;
      _sendError = null;
    });
    try {
      final picture = await (widget.pickPicture ?? pickSupportPicture)();
      if (picture == null || !mounted) return;
      unawaited(
          _enqueue(_Outgoing(widget.newMessageId(), '', picture: picture)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _sendError = _SupportChatFailure(error,
          error is SupportPictureException ? _SupportChatOperation.send : _SupportChatOperation.pick));
    } finally {
      if (mounted) setState(() => _pickingPicture = false);
    }
  }

  Future<void> _enqueue(_Outgoing outgoing) async {
    setState(() {
      _outgoing.add(outgoing);
      _arriving.add(outgoing.id);
    });
    _scrollToEnd();
    await _deliver(outgoing);
  }

  Future<void> _deliver(_Outgoing outgoing) async {
    setState(() {
      outgoing.failed = false;
      _sendError = null;
    });
    try {
      final message = await switch (outgoing) {
        _Outgoing(sticker: final sticker?) =>
          _sendSticker(id: outgoing.id, sticker: sticker),
        _Outgoing(picture: final picture?) => _sendImage(
            id: outgoing.id,
            bytes: picture.bytes,
            contentType: picture.contentType),
        _ => _send(id: outgoing.id, body: outgoing.body),
      };
      if (!mounted) return;
      _merge([message]);
      _askForReplyNotifications();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        outgoing.failed = true;
        if (_paidPlanRequired(error)) {
          _canSend = false;
          _sendError = null;
        } else {
          _sendError = _SupportChatFailure(error, _SupportChatOperation.send);
        }
      });
    }
  }

  // The plan ended while the chat was open: show the email panel.
  static bool _paidPlanRequired(Object error) =>
      error is ApiException && error.code == supportChatPaidPlanRequiredCode;

  Future<void> _handOff() async {
    if (_handingOff) return;
    setState(() {
      _handingOff = true;
      _sendError = null;
    });
    try {
      await _requestTeam();
      if (!mounted) return;
      setState(() => _teamRequested = true);
      _askForReplyNotifications();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (_paidPlanRequired(error)) {
          _canSend = false;
        } else {
          _sendError = _SupportChatFailure(error, _SupportChatOperation.handoff);
        }
      });
    } finally {
      if (mounted) setState(() => _handingOff = false);
    }
  }

  // The team's reply may come while the app is closed. The system decides
  // whether its prompt shows again on a later visit.
  void _askForReplyNotifications() {
    final request = widget.requestReplyNotifications;
    if (request == null || _askedForReplyNotifications) return;
    _askedForReplyNotifications = true;
    unawaited(Future.sync(request).catchError((Object _) {}));
  }

  // Shown while Dot is expected to answer the member's newest message.
  bool get _botTyping {
    if (!_botActive || _messages.isEmpty || _outgoing.isNotEmpty) return false;
    final last = _messages.last;
    final now = (widget.now ?? DateTime.now)();
    return last.sender == 'MEMBER' && now.difference(last.createdAt) < const Duration(minutes: 1);
  }

  void _discard(_Outgoing outgoing) => setState(() {
        _outgoing.remove(outgoing);
        if (!_outgoing.any((pending) => pending.failed)) _sendError = null;
      });

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  String _text(String thai, String english) => postDeeText(context, thai, english);

  String _time(DateTime value, bool isThai) {
    // Compare calendar days in local time; API timestamps arrive in UTC.
    final now = (widget.now ?? DateTime.now)().toLocal();
    final local = value.toLocal();
    final sameDay = local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (sameDay) return postDeeTime(local);
    return postDeeDateTime(local, languageCode: postDeeLanguageCode(context), now: now);
  }

  @override
  Widget build(BuildContext context) {
    final isThai =
        PostDeeLocalizations.of(context).locale.languageCode == 'th';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _text('แชทกับทีมงาน', 'Chat with the team'),
          style: const TextStyle(fontSize: AppTheme.fontHeading, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: AppTheme.screenBackground,
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                Expanded(child: _buildBody(isThai)),
                ConstrainedBox(
                  constraints:
                      BoxConstraints(maxHeight: constraints.maxHeight),
                  child: SingleChildScrollView(
                    key: const ValueKey('support-chat-composer-scroll'),
                    primary: false,
                    reverse: true,
                    child: _buildComposer(isThai),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(bool isThai) {
    if (_loading) {
      return PostDeeSkeletonRegion(
        key: const ValueKey('support-chat-loading'),
        label: _text('กำลังโหลดแชท', 'Loading chat'),
        child: const _SupportChatLoadingSkeleton(),
      );
    }
    if (_loadError != null) {
      final message = translatePostDeeEnglish(
          postDeeLanguageCode(context), _loadError!.message(isThai));
      final retryLabel = _text('ลองใหม่', 'Try again');
      // Large text: the button moves under the message instead of squeezing
      // it into a narrow column beside the button.
      final stackAction = MediaQuery.textScalerOf(context).scale(14) > 18;
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(AppTheme.spaceLg),
          child: Align(
            alignment: Alignment.topCenter,
            child: stackAction
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PostDeeNotice(message: message),
                      const SizedBox(height: AppTheme.spaceXs),
                      Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: TextButton(
                          onPressed: _initialLoad,
                          child: PostDeeBalancedWrap(child: Text(retryLabel)),
                        ),
                      ),
                    ],
                  )
                : PostDeeNotice(
                    message: message,
                    actionLabel: retryLabel,
                    onAction: _initialLoad,
                  ),
          ),
        ),
      );
    }
    return ListView(
      key: const ValueKey('support-chat-list'),
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        HomeServiceStatusBanner(
          isActive: true,
          loadStatus: widget.loadServiceStatus,
          now: widget.now,
        ),
        const SizedBox(height: 14),
        // A read-only chat has nothing to tell about answering; the email
        // panel below says how to reach the team.
        if (_canSend) PostDeeBalancedWrap(child: Text(
          key: const ValueKey('support-chat-intro'),
          _botActive
              ? _text('น้องดี ผู้ช่วย AI ตอบทันที (AI อาจตอบผิดได้)\n'
                      'อยากคุยกับคน กด "ขอคุยกับทีมงาน"\n'
                      'ห้ามส่งรหัสผ่าน รหัส OTP หรือข้อมูลบัตร'
                  , 'Dee, the AI helper, answers right away (AI can be wrong). '
                      'Tap "Talk to the team" for a person. Never send passwords, OTP codes or card details.')
              // The website cannot notify, so it does not say it will.
              : PostDeeLayout.isWeb
              ? _text('ทีมงาน PostDee จะตอบกลับในแชทนี้\n'
                      'ห้ามส่งรหัสผ่าน รหัส OTP หรือข้อมูลบัตร'
                  , 'The PostDee team replies here. '
                      'Never send passwords, OTP codes or card details.')
              : _text('ทีมงาน PostDee จะตอบกลับในแชทนี้ และแจ้งเตือนเมื่อมีคำตอบ\n'
                      'ห้ามส่งรหัสผ่าน รหัส OTP หรือข้อมูลบัตร'
                  , 'The PostDee team replies here and notifies you. '
                      'Never send passwords, OTP codes or card details.'),
          style: TextStyle(
            fontSize: AppTheme.fontCaption,
            height: 1.45,
            color: AppTheme.textMuted,
          ),
        )),
        const SizedBox(height: 12),
        if (_canSend && _messages.isEmpty && _outgoing.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: PostDeeBalancedWrap(child: Text(
              _text('มีปัญหาหรือคำถาม พิมพ์ถามได้เลย', 'Have a problem or question? Ask here.'),
              key: const ValueKey('support-chat-empty'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppTheme.fontBody, color: AppTheme.textSecondary),
            )),
          ),
        for (final message in _messages)
          SupportMessageEntrance(
            key: ValueKey('support-message-${message.id}'),
            play: _arriving.contains(message.id),
            onPlayed: () => _arriving.remove(message.id),
            child: _SupportBubble(
              body: message.body,
              content: _messageContent(message),
              bare: message.isSticker,
              fromTeam: message.isFromTeam || message.isFromBot,
              isBot: message.isFromBot,
              teamLabel: message.isFromBot
                  ? (_text('น้องดี · ผู้ช่วย AI', 'Dee · AI helper'))
                  : (_text('ทีมงาน PostDee', 'PostDee team')),
              meta: message.isFromBot
                  ? '${_text('ตอบโดย AI', 'AI answer')} · ${_time(message.createdAt, isThai)}'
                  : _time(message.createdAt, isThai),
            ),
          ),
        for (final pending in _outgoing)
          SupportMessageEntrance(
            key: ValueKey('support-pending-${pending.id}'),
            play: _arriving.contains(pending.id),
            onPlayed: () => _arriving.remove(pending.id),
            child: _SupportBubble(
              body: pending.body,
              content: pending.sticker != null
                  ? SupportStickerImage(id: pending.sticker!, size: _stickerSize)
                  : pending.picture != null
                      ? SupportPictureThumbnail(bytes: pending.picture!.bytes)
                      : null,
              bare: pending.sticker != null,
              fromTeam: false,
              teamLabel: '',
              meta: pending.failed
                  ? (_text('ส่งไม่สำเร็จ แตะเพื่อส่งอีกครั้ง', 'Not sent · tap to retry'))
                  : (_text('กำลังส่ง…', 'Sending…')),
              failed: pending.failed,
              onRetry: pending.failed ? () => _deliver(pending) : null,
              onDiscard: pending.failed ? () => _discard(pending) : null,
              discardLabel: _text('ลบข้อความนี้', 'Remove this message'),
            ),
          ),
        if (_botTyping)
          SupportTypingIndicator(
            key: const ValueKey('support-bot-typing'),
            label: _text('น้องดีกำลังพิมพ์…', 'Dee is typing…'),
          )
        else if (_teamTyping)
          SupportTypingIndicator(
            key: const ValueKey('support-team-typing'),
            label: _text('ทีมงานกำลังพิมพ์…', 'The team is typing…'),
          ),
        if (!_canSend)
          const SizedBox.shrink()
        else if (_teamRequested && _botActive)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: PostDeeBalancedWrap(child: Text(
              _text('แจ้งทีมงานแล้ว ทีมงานจะตอบในแชทนี้ ระหว่างนี้ถามน้องดีต่อได้', 'The team has been told and will reply here. Meanwhile you can keep asking Dee.'),
              key: const ValueKey('support-chat-handed-off'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppTheme.fontCaption, color: AppTheme.accentCyanInk),
            )),
          )
        else if (_botActive && _messages.any((message) => message.isFromBot))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Center(
              child: PostDeePressFeedback(child: OutlinedButton(
                key: const ValueKey('support-chat-handoff'),
                onPressed: _handingOff ? null : _handOff,
                child: PostDeeBalancedWrap(child: Text(_text('ขอคุยกับทีมงาน', 'Talk to the team'))),
              )),
            ),
          ),
      ],
    );
  }

  static const _stickerSize = 112.0;

  Widget? _messageContent(SupportMessageResult message) {
    final image = message.image;
    if (message.isSticker) {
      return SupportStickerImage(id: message.stickerId!, size: _stickerSize);
    }
    if (image != null) return SupportPictureView(image: image, cache: _pictures);
    return null;
  }

  Widget _buildComposer(bool isThai) {
    if (!_canSend && !_loading && _loadError == null) {
      return SupportChatEmailPanel(
          email: _supportEmail, openEmail: widget.openEmail);
    }
    final canSend = !_loading &&
        _loadError == null &&
        _composer.text.trim().isNotEmpty;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppTheme.midnight,
        border: Border(top: BorderSide(color: AppTheme.borderSoft)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_sendError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, left: 4),
                child: PostDeeBalancedWrap(child: Text(
                  translatePostDeeEnglish(postDeeLanguageCode(context), _sendError!.message(isThai)),
                  key: const ValueKey('support-chat-send-error'),
                  style: TextStyle(
                    fontSize: AppTheme.fontCaption,
                    color: Theme.of(context).colorScheme.error,
                  ),
                )),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  key: const ValueKey('support-chat-sticker'),
                  tooltip: _text('ส่งสติกเกอร์', 'Send a sticker'),
                  visualDensity: VisualDensity.compact,
                  // Enabled while the chat loads (a tap then does nothing),
                  // so opening the chat starts no button animation.
                  onPressed: _loadError == null ? _chooseSticker : null,
                  icon: const Icon(Icons.emoji_emotions_outlined, size: 22),
                ),
                IconButton(
                  key: const ValueKey('support-chat-picture'),
                  tooltip: _text('ส่งรูปภาพ', 'Send a picture'),
                  visualDensity: VisualDensity.compact,
                  onPressed: _loadError == null && !_pickingPicture ? _choosePicture : null,
                  icon: const Icon(Icons.image_outlined, size: 22),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    key: const ValueKey('support-chat-input'),
                    controller: _composer,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 1000,
                    keyboardType: TextInputType.multiline,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: _text('พิมพ์ข้อความ', 'Type a message'),
                      counterText: '',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                PostDeePressFeedback(child: IconButton.filled(
                  key: const ValueKey('support-chat-send'),
                  tooltip: _text('ส่ง', 'Send'),
                  onPressed: canSend ? _submit : null,
                  icon: const Icon(Icons.send_rounded, size: 20),
                )),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SupportBubble extends StatelessWidget {
  const _SupportBubble({
    required this.body,
    this.content,
    this.bare = false,
    required this.fromTeam,
    required this.teamLabel,
    required this.meta,
    this.isBot = false,
    this.failed = false,
    this.onRetry,
    this.onDiscard,
    this.discardLabel,
  });

  final String body;

  /// Shown instead of [body]: a sticker or a picture.
  final Widget? content;

  /// No bubble behind a sticker, unless it failed to send.
  final bool bare;
  final bool fromTeam;
  final bool isBot;
  final String teamLabel;
  final String meta;
  final bool failed;
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;
  final String? discardLabel;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    final plain = bare && !failed;
    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: plain
            ? null
            : isBot
                ? AppTheme.sel
                : fromTeam
                    ? AppTheme.glass
                    : AppTheme.mint,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: plain
            ? null
            : Border.all(
                color:
                    failed ? error.withValues(alpha: 0.6) : AppTheme.borderSoft,
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 8),
        child: Column(
          crossAxisAlignment:
              fromTeam ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          children: [
            if (fromTeam)
              PostDeeBalancedWrap(child: Text(
                teamLabel,
                style: TextStyle(
                  fontSize: AppTheme.fontCaption,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accentCyanInk,
                ),
              )),
            content ??
                PostDeeBalancedWrap(child: Text(
                  body,
                  style: TextStyle(
                    fontSize: AppTheme.fontBody,
                    height: 1.4,
                    color: AppTheme.textPrimary,
                  ),
                )),
            const SizedBox(height: 4),
            PostDeeBalancedWrap(child: Text(
              meta,
              style: TextStyle(
                fontSize: AppTheme.fontMicro,
                color: failed ? error : AppTheme.textMuted,
              ),
            )),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment:
            fromTeam ? MainAxisAlignment.start : MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (onDiscard != null)
            IconButton(
              tooltip: discardLabel,
              onPressed: onDiscard,
              icon: Icon(Icons.close_rounded, size: 18, color: error),
            ),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.78,
              ),
              child: onRetry == null
                  ? bubble
                  : PostDeePressFeedback(child: InkWell(
                      borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                      onTap: onRetry,
                      child: bubble,
                    )),
            ),
          ),
        ],
      ),
    );
  }
}

/// The chat before its first messages arrive: two intro lines and two
/// bubbles placed like the loaded list. It never scrolls; a short body (large
/// text with the keyboard open) clips it instead.
class _SupportChatLoadingSkeleton extends StatelessWidget {
  const _SupportChatLoadingSkeleton();

  static const _introStyle =
      TextStyle(fontSize: AppTheme.fontCaption, height: 1.45);

  @override
  Widget build(BuildContext context) {
    return const ClipRect(
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: 0,
        maxHeight: double.infinity,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: AppTheme.spaceLg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 14),
              PostDeeSkeletonLine(
                  key: ValueKey('support-chat-loading-intro'),
                  style: _introStyle,
                  widthFactor: 1),
              PostDeeSkeletonLine(style: _introStyle, widthFactor: 0.6),
              SizedBox(height: AppTheme.spaceMd),
              // Bubble rows keep the loaded list's 4 px padding above and
              // below each bubble. A chat starts with the member's message,
              // so the first bubble sits on the member's side.
              Padding(
                padding: EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerEnd,
                  widthFactor: 0.6,
                  child:
                      PostDeeSkeleton(height: 56, radius: AppTheme.radiusLg),
                ),
              ),
              Padding(
                padding: EdgeInsets.symmetric(vertical: AppTheme.spaceXs),
                child: FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 0.68,
                  child:
                      PostDeeSkeleton(height: 72, radius: AppTheme.radiusLg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
