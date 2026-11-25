import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/postdee_app_check.dart';

void main() {
  late DateTime now;
  late int reads;

  setUp(() {
    PostDeeAppCheck.resetForTest(active: true);
    now = DateTime(2026, 11, 25, 12);
    reads = 0;
    PostDeeAppCheck.clock = () => now;
  });

  tearDown(() => PostDeeAppCheck.resetForTest());

  test('asks for nothing while App Check is off', () async {
    PostDeeAppCheck.resetForTest();
    PostDeeAppCheck.readToken = () async {
      reads++;
      return 'token';
    };

    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 0);
  });

  test('requests made at the same time share one lookup', () async {
    final answer = Completer<String?>();
    PostDeeAppCheck.readToken = () {
      reads++;
      return answer.future;
    };

    final first = PostDeeAppCheck.currentToken();
    final second = PostDeeAppCheck.currentToken();
    answer.complete(' token-1 ');

    expect(await first, 'token-1');
    expect(await second, 'token-1');
    expect(reads, 1);
  });

  test('a failed lookup pauses further lookups, longer after each failure',
      () async {
    PostDeeAppCheck.readToken = () async {
      reads++;
      throw Exception('App attestation failed');
    };

    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 1);

    // Within the first pause (1 minute) no request asks Google again.
    now = now.add(const Duration(seconds: 59));
    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 1);

    now = now.add(const Duration(seconds: 2));
    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 2);

    // The second failure in a row pauses for 2 minutes.
    now = now.add(const Duration(seconds: 90));
    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 2);
    now = now.add(const Duration(seconds: 31));
    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 3);
  });

  test('the pause never exceeds 30 minutes', () async {
    PostDeeAppCheck.readToken = () async {
      reads++;
      return null;
    };
    for (var i = 0; i < 12; i++) {
      await PostDeeAppCheck.currentToken();
      now = now.add(PostDeeAppCheck.maxPause);
    }

    expect(reads, 12);
  });

  test('a token after a failure ends the pause and resets the backoff',
      () async {
    var fail = true;
    PostDeeAppCheck.readToken = () async {
      reads++;
      if (fail) throw Exception('offline');
      return 'token-2';
    };

    expect(await PostDeeAppCheck.currentToken(), isNull);
    fail = false;
    now = now.add(PostDeeAppCheck.firstPause);
    expect(await PostDeeAppCheck.currentToken(), 'token-2');
    expect(await PostDeeAppCheck.currentToken(), 'token-2');
    expect(reads, 3);

    // A later failure starts again from the first, short pause.
    fail = true;
    expect(await PostDeeAppCheck.currentToken(), isNull);
    now = now.add(PostDeeAppCheck.firstPause);
    expect(await PostDeeAppCheck.currentToken(), isNull);
    expect(reads, 5);
  });

  test('a slow lookup lets the request go without waiting for it, and a later '
      'request gets the token when it arrives', () async {
    final answer = Completer<String?>();
    PostDeeAppCheck.readToken = () {
      reads++;
      return answer.future;
    };

    expect(
        await PostDeeAppCheck.currentToken(
            wait: const Duration(milliseconds: 10)),
        isNull);
    answer.complete('slow-token');
    expect(await PostDeeAppCheck.currentToken(), 'slow-token');
    expect(reads, 1);
  });
}
