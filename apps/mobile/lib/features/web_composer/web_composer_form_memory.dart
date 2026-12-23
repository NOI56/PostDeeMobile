import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/auth/auth_session.dart';
import '../../core/theme/app_theme.dart';
import '../shared/postdee_line_breaks.dart';
import 'web_composer_open_send.dart';
import 'web_composer_text.dart';

/// What the website's create-post page keeps on this device while a post is
/// written, so a tab closed by accident does not lose it (competitor study
/// 2026-12-22): the caption, the chosen channels and the account set they
/// belong to, the posting time, and the sends PostDee has not answered, if
/// any. Never the video (a browser cannot keep a file), TikTok's choices
/// (TikTok asks for them per clip) or other channel settings.
@immutable
class WebComposerSavedForm {
  const WebComposerSavedForm({
    required this.caption,
    this.platforms = const [],
    this.accountSet,
    this.scheduledAt,
    this.openSends = const [],
    this.clipBytes,
  });

  /// Empty only when nothing but [openSends] is kept.
  final String caption;

  /// API values (`TIKTOK`, ...) in the page's channel order.
  final List<String> platforms;

  /// The account set the channels belong to; null while account sets are
  /// off.
  final int? accountSet;

  /// The posting time chosen; null for "post now".
  final DateTime? scheduledAt;

  /// Sends whose answer never came, the last one first.
  final List<WebComposerOpenSend> openSends;

  /// The size of the clip chosen for it, if any. A page opened again has no
  /// clip, and this tells which of [openSends] the form is once more.
  final int? clipBytes;

  /// This form without the channels [sent], API values.
  WebComposerSavedForm without(Set<String> sent) => WebComposerSavedForm(
        caption: caption,
        platforms: [
          for (final platform in platforms)
            if (!sent.contains(platform)) platform,
        ],
        accountSet: accountSet,
        scheduledAt: scheduledAt,
        openSends: openSends,
        clipBytes: clipBytes,
      );

  Map<String, Object?> toJson() => {
        'version': 1,
        'caption': caption,
        'platforms': platforms,
        if (accountSet != null) 'accountSet': accountSet,
        if (scheduledAt case final at?)
          'scheduledAt': at.toUtc().toIso8601String(),
        if (openSends.isNotEmpty)
          'openSends': [for (final send in openSends) send.toJson()],
        if (clipBytes != null) 'clipBytes': clipBytes,
      };

  /// Null for anything this page did not write.
  static WebComposerSavedForm? tryParse(Object? raw) {
    if (raw is! Map<String, Object?> || raw['version'] != 1) return null;
    final caption = raw['caption'];
    final platforms = raw['platforms'];
    final accountSet = raw['accountSet'];
    final clipBytes = raw['clipBytes'];
    final rawTime = raw['scheduledAt'];
    final rawSends = raw['openSends'];
    final openSends = [
      if (rawSends is List)
        for (final value in rawSends)
          if (WebComposerOpenSend.tryParse(value) case final send?) send,
    ];
    if (caption is! String || (caption.trim().isEmpty && openSends.isEmpty)) {
      return null;
    }
    return WebComposerSavedForm(
      caption: caption,
      platforms: [
        if (platforms is List)
          for (final value in platforms)
            if (value is String) value,
      ],
      accountSet: accountSet is int && accountSet > 0 ? accountSet : null,
      scheduledAt:
          rawTime is String ? DateTime.tryParse(rawTime)?.toLocal() : null,
      openSends: openSends,
      clipBytes: clipBytes is int ? clipBytes : null,
    );
  }
}

/// Where the form is kept: one entry per signed-in account on this device,
/// so one account never sees another's caption.
abstract interface class WebComposerFormStore {
  Future<WebComposerSavedForm?> read(String ownerUserId);

  Future<void> write(String ownerUserId, WebComposerSavedForm form);

  Future<void> clear(String ownerUserId);
}

/// The browser's local storage, through `shared_preferences`. A read or
/// write that fails keeps nothing and never stops the page.
class SharedPreferencesWebComposerFormStore implements WebComposerFormStore {
  const SharedPreferencesWebComposerFormStore();

  @visibleForTesting
  static String preferenceKey(String ownerUserId) =>
      'postdee.web_composer.form.v1.$ownerUserId';

  @override
  Future<WebComposerSavedForm?> read(String ownerUserId) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      // Another tab may have sent or cleared this form since this one
      // loaded its copy.
      await preferences.reload();
      final stored = preferences.getString(preferenceKey(ownerUserId));
      if (stored == null) return null;
      return WebComposerSavedForm.tryParse(jsonDecode(stored));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String ownerUserId, WebComposerSavedForm form) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setString(
          preferenceKey(ownerUserId), jsonEncode(form.toJson()));
    } catch (_) {
      // Not kept; the page itself still has the caption.
    }
  }

  @override
  Future<void> clear(String ownerUserId) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(preferenceKey(ownerUserId));
    } catch (_) {
      // Nothing to clear, or no store.
    }
  }
}

/// The page's link to [WebComposerFormStore] for the account that opened
/// it. It writes nothing until the saved form was read (or the page did not
/// ask for it), skips a write that would store the same form again, and
/// stops for good once that account is no longer the one signed in.
class WebComposerFormMemory {
  WebComposerFormMemory({required this.store, AuthSessionBinding? session})
      : _session = session,
        _owner = session?.userId?.trim().isEmpty ?? true
            ? null
            : session!.userId!.trim();

  /// The memory of whoever is signed in now; off while nobody is.
  factory WebComposerFormMemory.forCurrentSession(WebComposerFormStore store) {
    final sessions = PostDeeAuthSessionStore.instance;
    return WebComposerFormMemory(
      store: store,
      session: sessions.session.isSignedIn ? sessions.captureSession() : null,
    );
  }

  final WebComposerFormStore store;
  final AuthSessionBinding? _session;
  final String? _owner;
  bool _ready = false;
  String? _written;

  String? get _currentOwner =>
      _session != null && _session.isCurrent ? _owner : null;

  /// Reads the saved form once; the page may write from then on.
  Future<WebComposerSavedForm?> read() async {
    final owner = _currentOwner;
    if (owner == null) {
      _ready = true;
      return null;
    }
    try {
      final saved = await store.read(owner);
      _written = saved == null ? null : jsonEncode(saved.toJson());
      return _currentOwner == owner ? saved : null;
    } finally {
      _ready = true;
    }
  }

  /// Keeps [caption] and [platforms]; an empty caption keeps nothing, since
  /// only typed words are worth bringing back. The [openSends] stay either
  /// way, until PostDee answered them.
  void save({
    required String caption,
    required Iterable<String> platforms,
    int? accountSet,
    DateTime? scheduledAt,
    List<WebComposerOpenSend> openSends = const [],
    int? clipBytes,
  }) {
    final owner = _currentOwner;
    if (owner == null || !_ready) return;
    if (caption.trim().isEmpty && openSends.isEmpty) {
      clear();
      return;
    }
    final form = WebComposerSavedForm(
        caption: caption,
        platforms: List.unmodifiable(platforms),
        accountSet: accountSet,
        scheduledAt: scheduledAt,
        openSends: openSends,
        clipBytes: clipBytes);
    final encoded = jsonEncode(form.toJson());
    if (encoded == _written) return;
    _written = encoded;
    unawaited(store.write(owner, form));
  }

  /// Forgets the saved form: the post was sent, or the member left without
  /// keeping it.
  void clear() {
    final owner = _currentOwner;
    if (owner == null) return;
    _written = null;
    unawaited(store.clear(owner));
  }
}

/// The one quiet line above the caption after the page brought back what an
/// earlier visit left unfinished, with "ล้าง" to start empty instead.
class WebComposerRestoredLine extends StatelessWidget {
  const WebComposerRestoredLine({
    super.key,
    required this.withChannels,
    required this.onClear,
  });

  /// Channels came back too, not only the caption.
  final bool withChannels;

  /// Null while the page is busy.
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Row(
        key: const ValueKey('web-composer-restored'),
        children: [
          Expanded(
            child: PostDeeBalancedWrap(
              child: Text(
                withChannels
                    ? webComposerText(context, 'นำแคปชั่นและช่องทางที่ค้างไว้กลับมาแล้ว', 'Your unfinished caption and channels are back.')
                    : webComposerText(context, 'นำแคปชั่นที่ค้างไว้กลับมาแล้ว', 'Your unfinished caption is back.'),
                key: const ValueKey('web-composer-restored-text'),
                style: AppTheme.captionText,
              ),
            ),
          ),
          const SizedBox(width: AppTheme.spaceSm),
          TextButton(
            key: const ValueKey('web-composer-restored-clear'),
            onPressed: onClear,
            child: PostDeeOneLine(
                child: Text(webComposerText(context, 'ล้าง', 'Clear'))),
          ),
        ],
      );
}
