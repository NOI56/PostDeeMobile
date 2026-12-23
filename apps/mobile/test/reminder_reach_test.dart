import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/network/postdee_api_client.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/calendar/calendar_screen.dart';
import 'package:postdee_mobile/features/home/home_channel_warning_bar.dart';
import 'package:postdee_mobile/features/home/home_screen.dart';
import 'package:postdee_mobile/features/reminders/reminder_clip_downloader.dart';
import 'package:postdee_mobile/features/reminders/reminder_home_card.dart';
import 'package:postdee_mobile/features/shared/postdee_publishing_motion.dart';

// Full check 2026-12-23: a reminder post waits for the member for 7 days and
// then ends without giving its credit back, but Home looked for it only
// among the newest posts, the phone's Calendar could not open it, and the
// clip's download never ended on a full phone.

const _owner = 'reminder-reach-owner';
final _created = DateTime.utc(2026, 12, 16, 2);

PostPlatformResult _due(String postId, {String platform = 'FACEBOOK_GROUP'}) =>
    PostPlatformResult(
      postId: postId,
      platform: platform,
      status: 'PENDING',
      deliveryMode: reminderDeliveryMode,
      memberAction: ReminderState.due,
      memberNotifiedAt: _created,
    );

PostSummaryResult _waiting(String id) => PostSummaryResult(
      id: id,
      caption: 'Waiting $id',
      videoS3Key: 'k',
      platforms: const ['FACEBOOK_GROUP'],
      status: 'PUBLISHING',
      createdAt: _created,
      platformResults: [_due(id)],
    );

PostSummaryResult _sent(int index) => PostSummaryResult(
      id: 'sent-$index',
      caption: 'Sent $index',
      videoS3Key: 'k',
      platforms: const ['TIKTOK'],
      status: 'PUBLISHED',
      createdAt: _created.add(Duration(hours: index)),
      publishedAt: _created.add(Duration(hours: index)),
    );

Widget _app(Widget child) {
  AppTheme.applyThemeMode(ThemeMode.light);
  return MaterialApp(
    locale: const Locale('th'),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light,
    home: Scaffold(body: child),
  );
}

Future<(Uri, List<PostSummaryResult>)> _read(Map<String, Object?> answer,
    {bool waitingReminders = true}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  try {
    late Uri asked;
    final served = () async {
      final request = await server.first;
      asked = request.uri;
      await request.drain<void>();
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(answer));
      await request.response.close();
    }();
    final posts = await PostDeeApiClient(
      baseUrl: 'http://${server.address.address}:${server.port}',
    ).listRecentPosts(limit: 15, waitingReminders: waitingReminders);
    await served;
    return (asked, posts);
  } finally {
    await server.close(force: true);
  }
}

Map<String, Object?> _json(String id, {bool reminder = false}) => {
      'id': id,
      'caption': id,
      'videoS3Key': 'k',
      'platforms': [reminder ? 'FACEBOOK_GROUP' : 'TIKTOK'],
      'status': reminder ? 'PUBLISHING' : 'PUBLISHED',
      'createdAt': _created.toIso8601String(),
    };

void main() {
  final sessions = PostDeeAuthSessionStore.instance;
  setUp(() =>
      sessions.signIn(const AuthSession(userId: _owner, idToken: 'token')));
  tearDown(() {
    sessions.clear();
    AppTheme.applyThemeMode(ThemeMode.dark);
  });

  // The two parts of one split clip, posted now, came up as part 2 above
  // part 1 with the same words on both rows (simulated phone, 2026-12-23).
  group('the order of the waiting posts', () {
    // [made] and [told] in minutes: when the post was made, and when the
    // seller was reminded of it.
    PostSummaryResult post(String id, String caption,
            {required int made,
            required int told,
            String platform = 'FACEBOOK_GROUP',
            int accountSet = 1}) =>
        PostSummaryResult(
          id: id,
          caption: caption,
          videoS3Key: 'k',
          platforms: [platform],
          status: 'PUBLISHING',
          accountSet: accountSet,
          createdAt: _created.add(Duration(minutes: made)),
          platformResults: [
            PostPlatformResult(
              postId: id,
              platform: platform,
              status: 'PENDING',
              deliveryMode: reminderDeliveryMode,
              memberAction: ReminderState.due,
              memberNotifiedAt: _created.add(Duration(minutes: told)),
            )
          ],
        );
    List<String> listed(List<PostSummaryResult> posts) =>
        [for (final post in postsWaitingForMember(posts)) post.id];
    PostSummaryResult part(int number, {required int told}) =>
        post('part $number', 'Red shoes\nPart $number',
            made: number, told: told);

    test('rows that read the same keep the order they were made in', () {
      // Reminded a moment, a slow upload and an evening apart.
      for (final apart in [0, 5, 180]) {
        expect(
            listed([for (var n = 3; n > 0; n--) part(n, told: n * apart)]),
            ['part 1', 'part 2', 'part 3'],
            reason: '$apart minutes apart');
      }
    });

    test('any other row stays newest reminder first, however close', () {
      expect(
          listed([
            post('a', 'Hat', made: 1, told: 10),
            post('b', 'Bag', made: 2, told: 11),
            post('c', 'Belt', made: 3, told: 12),
            post('another channel', 'Hat',
                made: 4, told: 13, platform: 'INSTAGRAM_PERSONAL'),
            post('another account', 'Hat', made: 5, told: 14, accountSet: 2),
          ]),
          ['another account', 'another channel', 'c', 'b', 'a']);
    });

    test('parts stand where their newest reminder does', () {
      final parts = [for (var n = 1; n < 4; n++) part(n, told: n * 10)];
      expect(
          listed([
            post('before', 'Hat', made: 40, told: 25),
            ...parts,
            post('just now', 'Bag', made: -5, told: 31),
          ]),
          // The card shows three rows: the one just reminded is among them.
          ['just now', 'part 1', 'part 2', 'part 3', 'before']);
    });
  });

  group('Home', () {
    Future<void> openHome(
        WidgetTester tester, List<PostSummaryResult> posts) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(HomeScreen(
        loadRecentPosts: () async => posts,
        loadSubscription: () async => const SubscriptionStatusResult(
          userId: _owner,
          plan: 'BASIC',
          status: 'ACTIVE',
          canSchedule: false,
          canUseAiCaptions: true,
          canUseAnalytics: false,
        ),
        loadDrafts: () async => [],
        loadClipGroups: () async => [],
        loadConnections: () async => [],
        loadScheduledPosts: () async => [],
        loadLinkProfile: () async => null,
        loadServiceStatus: () async => const [],
        onCreatePost: () async {},
      )));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('shows a waiting reminder older than the newest posts',
        (tester) async {
      await openHome(
          tester,
          RecentPostList([for (var i = 15; i > 0; i--) _sent(i)],
              waitingReminderPosts: [_waiting('old')]));
      expect(find.byKey(const ValueKey('reminder-home-row-old')),
          findsOneWidget);
      expect(find.text('มี 1 โพสต์รอคุณโพสต์เอง'), findsOneWidget);
    });

    testWidgets('looks among the newest posts when the server is older',
        (tester) async {
      await openHome(tester, [_sent(2), _waiting('new')]);
      expect(find.byKey(const ValueKey('reminder-home-row-new')),
          findsOneWidget);
      // It waits for the member; nothing is being sent.
      expect(
          tester
              .widgetList<PostDeePublishingMotion>(
                  find.byType(PostDeePublishingMotion))
              .where((motion) => motion.sending),
          isEmpty);
    });
  });

  group('the posts read', () {
    // The widget tests of this file answer every request with an error.
    HttpOverrides? overrides;
    setUp(() {
      overrides = HttpOverrides.current;
      HttpOverrides.global = null;
    });
    tearDown(() => HttpOverrides.global = overrides);

    test('asks for waiting reminders and reads them', () async {
      final (asked, posts) = await _read({
        'status': 'ok',
        'posts': [_json('sent')],
        'waitingReminderPosts': [_json('old', reminder: true)],
      });
      expect(asked.queryParameters, {
        'includeMedia': 'true',
        'limit': '15',
        'waitingReminders': 'true',
      });
      expect(posts.map((post) => post.id), ['sent']);
      expect(
          (posts as RecentPostList).waitingReminderPosts!.map((post) => post.id),
          ['old']);
    });

    test('an older server sends none', () async {
      final (_, posts) = await _read({
        'status': 'ok',
        'posts': [_json('sent')],
      });
      expect((posts as RecentPostList).waitingReminderPosts, isNull);
    });

    test('other reads ask as before', () async {
      final (asked, _) = await _read({
        'status': 'ok',
        'posts': [_json('sent')],
      }, waitingReminders: false);
      expect(asked.queryParameters, {'includeMedia': 'true', 'limit': '15'});
    });
  });

  testWidgets('Calendar opens a post that waits for the member',
      (tester) async {
    final post = CalendarPostResult(
      id: 'waiting',
      caption: 'Waiting clip',
      videoS3Key: 'k',
      platforms: const ['FACEBOOK_GROUP'],
      status: 'PUBLISHING',
      createdAt: DateTime(2026, 12, 16, 9),
      scheduledAt: DateTime(2026, 12, 16, 10),
      platformResults: [_due('waiting')],
    );
    CalendarPostResult? opened;
    await tester.pumpWidget(_app(CalendarScreen(
      now: () => DateTime(2026, 12, 16, 12),
      loadCalendarPosts: () async => [post],
      onOpenCalendarPostDetail: (value) => opened = value,
    )));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Waiting clip'));
    await tester.tap(find.text('Waiting clip'));
    await tester.pumpAndSettle();
    expect(opened, same(post));
    // It was already sent to the member: its time cannot change any more.
    expect(find.text('เลื่อนเวลา'), findsNothing);
  });

  test('a member with only reminder channels has a channel', () {
    expect(
        homeChannelWarningFor(const [
          SocialConnectionResult(platform: 'TIKTOK', connected: false),
          SocialConnectionResult(
              platform: 'FACEBOOK_GROUP',
              connected: true,
              deliveryMode: reminderDeliveryMode,
              accountKind: ReminderAccountKind.group),
        ]),
        isNull);
  });

  group('the clip download', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('reminder_clip_'));
    tearDown(() {
      if (folder.existsSync()) folder.deleteSync(recursive: true);
    });

    Future<File> download(_Response response, {_FullFile? file}) =>
        IOOverrides.runZoned(
          () => HttpReminderClipDownloader(
            createClient: () => _Client(response),
            createDirectory: () async => folder,
            idleTimeout: const Duration(seconds: 2),
          ).download(Uri.parse('https://files.example/clip.mp4'),
              fileName: 'clip.mp4'),
          createFile: file == null ? null : (path) => file..at = path,
        );

    test('a full phone ends it with the reason', () async {
      final file = _FullFile();
      await expectLater(
          download(_Response([for (var i = 0; i < 8; i++) List.filled(1024, i)]),
                  file: file)
              .timeout(const Duration(seconds: 5)),
          throwsA(isA<ReminderClipDownloadException>()
              .having((error) => error.storageFull, 'storageFull', isTrue)));
      expect(folder.existsSync(), isFalse, reason: 'nothing is left behind');
    });

    test('a whole clip is kept, with its progress', () async {
      final progress = <double?>[];
      final file = await HttpReminderClipDownloader(
        createClient: () => _Client(_Response([
          List.filled(1000, 1),
          List.filled(1000, 2),
        ])),
        createDirectory: () async => folder,
      ).download(Uri.parse('https://files.example/clip.mp4'),
          fileName: 'clip.mp4', onProgress: progress.add);
      expect(file.lengthSync(), 2000);
      expect(progress.first, 0);
      expect(progress, contains(0.5));
      expect(progress.last, 1);
    });

    test('a clip cut short is not kept', () async {
      await expectLater(
          download(_Response([List.filled(1000, 1)], length: 5000)),
          throwsA(isA<ReminderClipDownloadException>()));
      expect(folder.existsSync(), isFalse);
    });
  });
}

/// A file on a phone that is out of space: writing fails the way dart:io
/// reports it, on the sink's `done`, and later writes are swallowed.
class _FullFile extends Fake implements File {
  String at = '';

  @override
  String get path => at;

  @override
  IOSink openWrite({FileMode mode = FileMode.write, Encoding encoding = utf8}) =>
      IOSink(_FullConsumer());

  @override
  Future<bool> exists() async => false;
}

class _FullConsumer implements StreamConsumer<List<int>> {
  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final _ in stream) {
      throw const FileSystemException('writeFrom failed', 'clip.mp4',
          OSError('No space left on device', 28));
    }
  }

  @override
  Future<void> close() async {}
}

class _Client extends Fake implements HttpClient {
  _Client(this.response);
  final _Response response;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request(response);

  @override
  void close({bool force = false}) {}
}

class _Request extends Fake implements HttpClientRequest {
  _Request(this.response);
  final _Response response;

  @override
  Future<HttpClientResponse> close() async => response;
}

class _Response extends StreamView<List<int>> implements HttpClientResponse {
  _Response(List<List<int>> chunks, {int? length})
      : contentLength =
            length ?? chunks.fold(0, (sum, chunk) => sum + chunk.length),
        super(Stream.fromIterable(chunks));

  @override
  final int contentLength;

  @override
  int get statusCode => HttpStatus.ok;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
