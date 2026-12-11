import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/auth/auth_session.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/theme/app_theme.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_logo_crop.dart';
import 'package:postdee_mobile/features/profile/edit_profile_screen.dart';
import 'package:postdee_mobile/features/profile/profile_avatar.dart';
import 'package:postdee_mobile/features/profile/profile_draft_store.dart';
import 'package:postdee_mobile/features/profile/profile_photo_store.dart';
import 'package:postdee_mobile/features/uploader/cover_profile_preview_screen.dart';

// Owner, 2026-12-12: the cover preview looks like TikTok's, with the
// member's own profile picture and name, and the picture is set on
// "แก้ไขโปรไฟล์" (kept only on the device) and followed everywhere at once.

final _png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, //
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _MemoryStorage implements ProfilePhotoStorage {
  final pictures = <String, Uint8List>{};

  @override
  Future<Uint8List?> read(String owner) async => pictures[owner];

  @override
  Future<void> write(String owner, Uint8List bytes) async =>
      pictures[owner] = bytes;

  @override
  Future<void> delete(String owner) async => pictures.remove(owner);
}

ProfilePhotoStore _store({Uint8List? photo}) {
  final storage = _MemoryStorage();
  if (photo != null) storage.pictures['owner'] = photo;
  return ProfilePhotoStore(
    storage: storage,
    sessions: PostDeeAuthSessionStore(
      initialSession:
          AuthSession.authenticated(userId: 'owner', idToken: 'token'),
    ),
  );
}

Widget _app(Widget home, {Locale locale = const Locale('th')}) => MaterialApp(
      locale: locale,
      supportedLocales: PostDeeLocalizations.supportedLocales,
      localizationsDelegates: const [
        PostDeeLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.light,
      home: home,
    );

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  setUp(() => AppTheme.applyThemeMode(ThemeMode.light));

  group('the cover preview', () {
    testWidgets('shows the profile picture and name above the cover tile',
        (tester) async {
      final store = _store(photo: _png);
      await store.load();
      await tester.pumpWidget(_app(CoverProfilePreviewScreen(
        cover: const ColoredBox(color: Colors.amber),
        name: 'มีนาขายดี',
        photoStore: store,
      )));
      await tester.pump();

      final avatar = _key('cover-profile-preview-avatar');
      expect(
          find.descendant(of: avatar, matching: _key('profile-avatar-photo')),
          findsOneWidget);
      expect(tester.getSize(avatar), const Size(88, 88));
      expect(find.text('มีนาขายดี'), findsOneWidget);
      // One tile a third of the width wide, 3:4, and no grey placeholders.
      final tile = tester.getRect(_key('cover-profile-preview-tile'));
      expect(tile.width / tile.height, closeTo(3 / 4, 0.01));
      expect(tile.left, 0);
      expect(tile.width, closeTo((800 - 4) / 3, 0.5));
      expect(tile.top,
          greaterThan(tester.getRect(find.text('มีนาขายดี')).bottom));
      expect(find.byType(GridView), findsNothing);
    });

    testWidgets('a new or removed picture shows at once', (tester) async {
      final store = _store();
      await tester.pumpWidget(_app(CoverProfilePreviewScreen(
        cover: const SizedBox(),
        name: 'Mina',
        photoStore: store,
      )));
      await tester.pump();
      expect(_key('profile-avatar-photo'), findsNothing);
      expect(find.text('M'), findsOneWidget);

      await store.save(_png);
      await tester.pump();
      expect(_key('profile-avatar-photo'), findsOneWidget);

      await store.remove();
      await tester.pump();
      expect(_key('profile-avatar-photo'), findsNothing);
      expect(find.text('M'), findsOneWidget);
    });

    testWidgets('without a name it shows a person and no name line',
        (tester) async {
      await tester.pumpWidget(_app(CoverProfilePreviewScreen(
        cover: const SizedBox(),
        name: '  ',
        photoStore: _store(),
      )));
      await tester.pump();
      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
      expect(_key('cover-profile-preview-name'), findsNothing);
    });
  });

  testWidgets('every avatar follows the same picture', (tester) async {
    final store = _store();
    await tester.pumpWidget(_app(Scaffold(
      body: Column(children: [
        ProfileAvatar(size: 36, store: store, fallback: const Text('A')),
        ProfileAvatar(size: 48, store: store, fallback: const Text('B')),
      ]),
    )));
    await tester.pump();
    expect(find.text('A'), findsOneWidget);
    await store.save(_png);
    await tester.pump();
    expect(_key('profile-avatar-photo'), findsNWidgets(2));
    expect(find.text('A'), findsNothing);
  });

  group('แก้ไขโปรไฟล์', () {
    const draft = ProfileDraft(
      displayName: 'มีนา',
      storeName: '',
      accountUserId: 'owner',
    );

    Future<void> open(WidgetTester tester, ProfilePhotoStore store,
        ProfilePhotoPickerForTest pick,
        {Locale locale = const Locale('th')}) async {
      await tester.pumpWidget(_app(
        EditProfileScreen(
          initialDraft: draft,
          email: '',
          emailVerified: false,
          photoStore: store,
          pickPhoto: (_) => pick(),
        ),
        locale: locale,
      ));
      await tester.pump();
    }

    testWidgets('tapping the picture sets a new one at once', (tester) async {
      final store = _store();
      var picks = 0;
      await open(tester, store, () async {
        picks++;
        return _png;
      });
      expect(_key('edit-profile-avatar-initial'), findsOneWidget);
      expect(_key('edit-profile-avatar-camera'), findsOneWidget);
      expect(find.text('เปลี่ยนรูปโปรไฟล์'), findsOneWidget);
      expect(find.bySemanticsLabel('เปลี่ยนรูปโปรไฟล์'), findsWidgets);

      await tester.tap(_key('edit-profile-avatar'));
      await tester.pumpAndSettle();
      expect(picks, 1);
      expect(store.photo, _png);
      expect(_key('profile-avatar-photo'), findsOneWidget);
    });

    testWidgets('with a picture, the sheet offers a new one or removing it',
        (tester) async {
      final store = _store(photo: _png);
      await store.load();
      var picks = 0;
      await open(tester, store, () async {
        picks++;
        return null;
      });
      expect(_key('profile-avatar-photo'), findsOneWidget);

      await tester.tap(_key('edit-profile-photo-button'));
      await tester.pumpAndSettle();
      expect(find.text('เลือกรูปจากเครื่อง'), findsOneWidget);
      expect(find.text('ลบรูปโปรไฟล์'), findsOneWidget);
      await tester.tap(_key('edit-profile-photo-choose'));
      await tester.pumpAndSettle();
      expect(picks, 1);
      // Backing out of the picker keeps the picture.
      expect(store.photo, _png);

      await tester.tap(_key('edit-profile-photo-button'));
      await tester.pumpAndSettle();
      await tester.tap(_key('edit-profile-photo-remove'));
      await tester.pumpAndSettle();
      expect(picks, 1);
      expect(store.photo, isNull);
      expect(_key('profile-avatar-photo'), findsNothing);
      expect(_key('edit-profile-avatar-initial'), findsOneWidget);
    });

    testWidgets('a picture that cannot be used says why', (tester) async {
      final store = _store();
      await open(tester, store,
          () async => throw const FormatException('เลือกรูปที่มีขนาดไม่เกิน 20 MB'),
          locale: const Locale('en'));
      await tester.tap(_key('edit-profile-photo-button'));
      await tester.pumpAndSettle();
      expect(find.textContaining('20 MB'), findsOneWidget);
      expect(store.photo, isNull);
    });

    testWidgets('a failed save says so in the member\'s language',
        (tester) async {
      final store = _store();
      await open(tester, store, () async => throw StateError('disk'),
          locale: const Locale('ja'));
      await tester.tap(_key('edit-profile-photo-button'));
      await tester.pumpAndSettle();
      expect(find.text('プロフィール画像を設定できませんでした。もう一度お試しください。'),
          findsOneWidget);
      expect(find.text('プロフィール画像を変更'), findsOneWidget);
    });
  });

  testWidgets('the crop speaks of a profile picture, not a logo',
      (tester) async {
    await tester.pumpWidget(_app(
      LinkInBioLogoCropDialog(bytes: _png, profilePicture: true),
      locale: const Locale('en'),
    ));
    // The picture decodes in the background; the words are there at once.
    await tester.pump();
    expect(find.text('Adjust profile picture'), findsOneWidget);
    expect(find.text('Use this picture'), findsOneWidget);
    expect(find.text('Adjust logo'), findsNothing);
  });
}

typedef ProfilePhotoPickerForTest = Future<Uint8List?> Function();
