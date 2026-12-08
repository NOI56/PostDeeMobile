import 'dart:async';
import 'dart:io';

import '../../core/network/postdee_api_client.dart';

/// The Home reads that come from PostDee's server. Saved drafts are read on
/// the phone, so they are not one of them.
enum HomeLoadSource {
  plan,
  latestPosts,
  connections,
  scheduledPosts,
  postStats,
  storeLink,
}

/// How a Home read ended: a null [error] means it succeeded.
typedef HomeLoadResultCallback = void Function(
    HomeLoadSource source, Object? error);

/// Whether [error] means PostDee could not be reached: no connection, no
/// answer in time, or the server answering that it cannot serve (5xx). An
/// ordinary refusal (4xx) is the server answering and does not count.
bool homeLoadUnreachable(Object? error) {
  if (error == null) return false;
  if (error is SocketException ||
      error is HttpException ||
      error is HandshakeException ||
      error is TimeoutException) {
    return true;
  }
  if (error is! ApiException) return false;
  final status = error.statusCode;
  return error.code == apiRequestTimeoutCode ||
      status == HttpStatus.requestTimeout ||
      (status != null && status >= 500 && status < 600);
}

/// Which Home reads last failed because PostDee could not be reached. When
/// two or more did (offline, or the server is down) Home shows one notice
/// with one "Try again" for everything, and the cards hide their own errors;
/// a card that fails alone keeps its small retry (launch audit 2026-12-08,
/// B15).
class HomeLoadHealth {
  final _unreachable = <HomeLoadSource>{};

  bool get failedTogether => _unreachable.length >= 2;

  /// Records how [source]'s latest read ended; true when [failedTogether]
  /// changed.
  bool record(HomeLoadSource source, Object? error) {
    final before = failedTogether;
    if (homeLoadUnreachable(error)) {
      _unreachable.add(source);
    } else {
      _unreachable.remove(source);
    }
    return before != failedTogether;
  }

  /// Another account signed in: nothing of the previous one counts.
  void clear() => _unreachable.clear();
}
