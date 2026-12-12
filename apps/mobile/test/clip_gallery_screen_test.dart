import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/clip_gallery/clip_gallery_screen.dart';
import 'package:postdee_mobile/features/uploader/clip_gallery/clip_gallery_source.dart';

// Owner request 2026-12-13: on Android, "เลือกวิดีโอ" opens PostDee's own
// grid of the videos on the phone (like TikTok's, in the app's look), so a
// clip kept only online never shows up and never has to download first. The
// phone's own picker stays one tap away.

class _FakeGallery extends ClipGallerySource {
  _FakeGallery({
    this.initial = ClipGalleryAccess.full,
    ClipGalleryAccess? afterRequest,
    this.count = 5,
  }) : afterRequest = afterRequest ?? initial;

  ClipGalleryAccess initial;
  ClipGalleryAccess afterRequest;
  final int count;
  int requests = 0;
  int settingsOpened = 0;
  final videoQueries = <String?>[];

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<ClipGalleryAccess> access() async => initial;

  @override
  Future<ClipGalleryAccess> requestAccess() async {
    requests++;
    initial = afterRequest;
    return afterRequest;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<ClipGalleryAlbum>> albums() async => const [
        ClipGalleryAlbum(id: 'camera', name: 'Camera', count: 4),
        ClipGalleryAlbum(id: 'messenger', name: 'Messenger', count: 1),
      ];

  @override
  Future<List<ClipGalleryItem>> videos({
    String? albumId,
    required int offset,
    required int limit,
  }) async {
    videoQueries.add(albumId);
    final total = albumId == 'messenger' ? 1 : count;
    return [
      for (var i = offset; i < total && i < offset + limit; i++)
        ClipGalleryItem(
          uri: 'content://media/external/video/media/${albumId ?? 'all'}$i',
          name: 'VID_$i.mp4',
          sizeBytes: 1000 + i,
          durationMs: 22000 + i * 1000,
        ),
    ];
  }

  @override
  Future<String?> thumbnail(ClipGalleryItem item) async => null;
}

Future<ValueNotifier<ClipGalleryResult?>> _open(
  WidgetTester tester,
  _FakeGallery gallery, {
  String locale = 'th',
}) async {
  final result = ValueNotifier<ClipGalleryResult?>(null);
  await tester.pumpWidget(MaterialApp(
    locale: Locale(locale),
    supportedLocales: PostDeeLocalizations.supportedLocales,
    localizationsDelegates: const [
      PostDeeLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            key: const ValueKey('open'),
            onPressed: () async {
              result.value =
                  await ClipGalleryScreen.open(context, source: gallery);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('lists the phone videos and hands back the chosen one',
      (tester) async {
    final gallery = _FakeGallery();
    final result = await _open(tester, gallery);

    expect(find.byKey(const ValueKey('clip-gallery-grid')), findsOneWidget);
    expect(find.text('วิดีโอทั้งหมด'), findsOneWidget);
    expect(find.text('0:22'), findsOneWidget);
    expect(find.text('0:26'), findsOneWidget);
    final next = find.byKey(const ValueKey('clip-gallery-next'));
    expect(tester.widget<FilledButton>(next).onPressed, isNull);

    await tester.tap(find.byKey(const ValueKey('clip-gallery-item-1')));
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(next);
    await tester.pumpAndSettle();

    final picked = result.value;
    expect(picked, isA<ClipGalleryPicked>());
    expect((picked! as ClipGalleryPicked).item.name, 'VID_1.mp4');
    expect(gallery.requests, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tapping the chosen clip again lets it go', (tester) async {
    await _open(tester, _FakeGallery());
    final tile = find.byKey(const ValueKey('clip-gallery-item-0'));
    final next = find.byKey(const ValueKey('clip-gallery-next'));

    await tester.tap(tile);
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tester.tap(tile);
    await tester.pump();
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
  });

  testWidgets('an album shows only its videos', (tester) async {
    final gallery = _FakeGallery();
    await _open(tester, gallery);

    await tester.tap(find.byKey(const ValueKey('clip-gallery-album')));
    await tester.pumpAndSettle();
    expect(find.text('เลือกอัลบั้ม'), findsOneWidget);
    expect(find.text('4 คลิป'), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('clip-gallery-album-messenger')));
    await tester.pumpAndSettle();

    expect(gallery.videoQueries.last, 'messenger');
    expect(find.text('Messenger'), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-gallery-item-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-gallery-item-1')), findsNothing);
  });

  testWidgets('the phone picker stays one tap away', (tester) async {
    final result = await _open(tester, _FakeGallery());

    await tester.tap(find.byKey(const ValueKey('clip-gallery-system-picker')));
    await tester.pumpAndSettle();

    expect(result.value, isA<ClipGalleryUseSystemPicker>());
  });

  testWidgets('asks once on opening and shows the clips once allowed',
      (tester) async {
    final gallery = _FakeGallery(
        initial: ClipGalleryAccess.notGranted,
        afterRequest: ClipGalleryAccess.full);
    await _open(tester, gallery);

    expect(gallery.requests, 1);
    expect(find.byKey(const ValueKey('clip-gallery-grid')), findsOneWidget);
  });

  testWidgets('a refusal offers to ask again or use the phone picker',
      (tester) async {
    final gallery = _FakeGallery(initial: ClipGalleryAccess.notGranted);
    final result = await _open(tester, gallery);

    expect(
        find.byKey(const ValueKey('clip-gallery-no-access')), findsOneWidget);
    expect(find.text('ให้ PostDee เห็นวิดีโอในเครื่อง'), findsOneWidget);
    gallery.afterRequest = ClipGalleryAccess.full;
    await tester.tap(find.byKey(const ValueKey('clip-gallery-action')));
    await tester.pumpAndSettle();
    expect(gallery.requests, 2);
    expect(find.byKey(const ValueKey('clip-gallery-grid')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('clip-gallery-system-picker')));
    await tester.pumpAndSettle();
    expect(result.value, isA<ClipGalleryUseSystemPicker>());
  });

  testWidgets('a lasting refusal opens the phone settings', (tester) async {
    final gallery = _FakeGallery(initial: ClipGalleryAccess.blocked);
    final result = await _open(tester, gallery);

    expect(gallery.requests, 0);
    expect(find.text('เปิดการตั้งค่า'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clip-gallery-action')));
    await tester.pump();
    expect(gallery.settingsOpened, 1);

    await tester
        .tap(find.byKey(const ValueKey('clip-gallery-message-system-picker')));
    await tester.pumpAndSettle();
    expect(result.value, isA<ClipGalleryUseSystemPicker>());
  });

  testWidgets('limited access says so and lets the member allow more',
      (tester) async {
    final gallery = _FakeGallery(initial: ClipGalleryAccess.limited);
    await _open(tester, gallery);

    expect(find.text('PostDee เห็นเฉพาะคลิปที่คุณอนุญาต'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clip-gallery-allow-more')));
    await tester.pumpAndSettle();
    expect(gallery.requests, 1);
    expect(find.byKey(const ValueKey('clip-gallery-grid')), findsOneWidget);
  });

  testWidgets('a phone with no videos says so', (tester) async {
    await _open(tester, _FakeGallery(count: 0));

    expect(find.byKey(const ValueKey('clip-gallery-empty')), findsOneWidget);
    expect(find.byKey(const ValueKey('clip-gallery-next')), findsNothing);
  });

  testWidgets('closing hands back nothing', (tester) async {
    final result = await _open(tester, _FakeGallery());

    await tester.tap(find.byKey(const ValueKey('clip-gallery-close')));
    await tester.pumpAndSettle();
    expect(result.value, isNull);
    expect(find.byKey(const ValueKey('clip-gallery-grid')), findsNothing);
  });

  for (final (locale, all, elsewhere) in [
    ('en', 'All videos', 'Pick from elsewhere'),
    ('vi', 'Tất cả video', 'Chọn từ nơi khác'),
    ('tl', 'Lahat ng video', 'Pumili mula sa iba'),
    ('ja', 'すべての動画', 'ほかの場所から選ぶ'),
    ('es', 'Todos los videos', 'Elegir de otro lugar'),
    ('pt', 'Todos os vídeos', 'Escolher de outro lugar'),
  ]) {
    testWidgets('reads in $locale', (tester) async {
      await _open(tester, _FakeGallery(), locale: locale);

      expect(find.text(all), findsOneWidget);
      expect(find.text(elsewhere), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('durations read like the phone gallery', () {
    expect(clipGalleryDuration(6000), '0:06');
    expect(clipGalleryDuration(142400), '2:22');
    expect(clipGalleryDuration(3723000), '1:02:03');
  });
}
