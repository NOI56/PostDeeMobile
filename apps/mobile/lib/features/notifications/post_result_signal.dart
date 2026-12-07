import 'dart:async';

import 'package:flutter/foundation.dart';

/// A post's send result reached the app: its push arrived while the app was
/// open, or the member opened it from the phone's notifications.
@immutable
class PostResultEvent {
  const PostResultEvent({required this.postId, this.ownerUserId});

  final String postId;

  /// The signed-in account the push was for, when the sender knew it. A
  /// screen that belongs to another account ignores the event.
  final String? ownerUserId;
}

/// Tells the screens that show a post's send status (Home, All posts,
/// Calendar, Post details) that a result arrived, so they read their posts
/// again quietly instead of showing "waiting" until a pull to refresh.
///
/// The shell fires it from the post-result push; screens listen to [events]
/// and keep their own rules for when a read may run (tab shown, page on top,
/// app in front, same account).
class PostResultSignal {
  PostResultSignal();

  /// Shared instance used by the running app. Tests may inject their own.
  static final PostResultSignal instance = PostResultSignal();

  final StreamController<PostResultEvent> _events =
      StreamController<PostResultEvent>.broadcast();

  /// Delivered asynchronously, never during a build.
  Stream<PostResultEvent> get events => _events.stream;

  /// Announces a result for [postId]. A blank id is ignored.
  void notify(String postId, {String? ownerUserId}) {
    final id = postId.trim();
    if (id.isEmpty || _events.isClosed) return;
    _events.add(PostResultEvent(postId: id, ownerUserId: ownerUserId));
  }

  /// For an injected test signal; the shared instance stays open.
  Future<void> close() => _events.close();
}
