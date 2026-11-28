import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/core/models/link_in_bio_appearance.dart';
import 'package:postdee_mobile/core/models/profile_template_catalog.generated.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_composition_art.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_draft_store.dart';
import 'package:postdee_mobile/features/link_in_bio/link_in_bio_theme_picker.dart';

const _folder = 'assets/images/profile_decorations';

/// Width and height from a PNG header.
Size _pngSize(String assetName) {
  final bytes = File(assetName).readAsBytesSync();
  final data = ByteData.sublistView(bytes, 16, 24);
  return Size(data.getUint32(0).toDouble(), data.getUint32(4).toDouble());
}

/// The size Flutter decodes [asset] to for [provider], following
/// ResizeImagePolicy.fit without upscaling.
Size _decodedSize(ImageProvider provider, Size asset) {
  if (provider is! ResizeImage) return asset;
  expect(provider.policy, ResizeImagePolicy.fit);
  expect(provider.allowUpscaling, isFalse);
  final aspect = asset.width / asset.height;
  var width = asset.width.toInt();
  var height = asset.height.toInt();
  final maxWidth = provider.width ?? width;
  final maxHeight = provider.height ?? height;
  if (width > maxWidth) {
    width = maxWidth;
    height = width ~/ aspect;
  }
  if (height > maxHeight) {
    height = maxHeight;
    width = (height * aspect).floor();
  }
  return Size(width.toDouble(), height.toDouble());
}

/// Device pixels the picture covers when [fit] draws it in [box].
Size _shownSize(Size asset, Size box, BoxFit fit) {
  final scale = switch (fit) {
    BoxFit.cover => math.max(box.width / asset.width, box.height / asset.height),
    BoxFit.contain => math.min(box.width / asset.width, box.height / asset.height),
    BoxFit.fitWidth => box.width / asset.width,
    BoxFit.fitHeight => box.height / asset.height,
    _ => throw UnsupportedError('$fit'),
  };
  return asset * scale;
}

String? _assetName(ImageProvider image) => switch (image) {
      ResizeImage(:final imageProvider) => _assetName(imageProvider),
      AssetImage(:final assetName) => assetName,
      _ => null,
    };

void main() {
  test('every decoration picture is inside the ratio range covers rely on',
      () {
    final files = Directory(_folder)
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.png'))
        .toList();
    expect(files, isNotEmpty);
    for (final file in files) {
      final size = _pngSize(file.path);
      final ratio = size.width / size.height;
      expect(ratio, greaterThanOrEqualTo(bioDecorationMinAspectRatio - 1e-9),
          reason: file.path);
      expect(ratio, lessThanOrEqualTo(bioDecorationMaxAspectRatio + 1e-9),
          reason: file.path);
    }
  });

  group('decode size', () {
    test('contain and fit-width pictures decode at the box size', () {
      final contain = bioDecorationImageProvider('paper',
          boxWidth: 160.4, boxHeight: 90, fit: BoxFit.contain, pixelRatio: 3)
          as ResizeImage;
      expect((contain.width, contain.height), (482, 270));
      final fitWidth = bioDecorationImageProvider('paper',
          boxWidth: 160, boxHeight: 90, fit: BoxFit.fitWidth, pixelRatio: 2)
          as ResizeImage;
      expect((fitWidth.width, fitWidth.height), (320, null));
      // A box with an unbounded height lets the height follow the width.
      final open = bioDecorationImageProvider('paper',
          boxWidth: 200, fit: BoxFit.cover, pixelRatio: 2) as ResizeImage;
      expect((open.width, open.height), (400, null));
    });

    test('a box without a size or a fit-none picture keeps the asset', () {
      expect(
          bioDecorationImageProvider('paper',
              fit: BoxFit.cover, pixelRatio: 3),
          const AssetImage('$_folder/paper.png'));
      expect(
          bioDecorationImageProvider('paper',
              boxWidth: 100, boxHeight: 100, fit: BoxFit.none, pixelRatio: 3),
          const AssetImage('$_folder/paper.png'));
    });

    test('covering pictures stay sharp for every asset and box shape', () {
      final names = Directory(_folder)
          .listSync()
          .whereType<File>()
          .map((file) => file.uri.pathSegments.last)
          .where((name) => name.endsWith('.png'))
          .map((name) => name.substring(0, name.length - 4));
      const boxes = [Size(352, 230), Size(160, 240), Size(120, 120),
          Size(390, 120), Size(176, 260)];
      for (final name in names) {
        final asset = _pngSize('$_folder/$name.png');
        for (final box in boxes) {
          for (final fit in [BoxFit.cover, BoxFit.contain]) {
            const ratio = 3.0;
            final provider = bioDecorationImageProvider(name,
                boxWidth: box.width,
                boxHeight: box.height,
                fit: fit,
                pixelRatio: ratio);
            final decoded = _decodedSize(provider, asset);
            final shown = _shownSize(asset, box * ratio, fit);
            final needed = Size(math.min(shown.width, asset.width),
                math.min(shown.height, asset.height));
            // Rounding in the decoder may drop one pixel.
            expect(decoded.width, greaterThanOrEqualTo(needed.width - 1.5),
                reason: '$name $box $fit');
            expect(decoded.height, greaterThanOrEqualTo(needed.height - 1.5),
                reason: '$name $box $fit');
          }
        }
      }
    });
  });

  testWidgets(
      'theme picker cards decode pictures for the card, not the full asset',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        locale: const Locale('th'),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child!),
        home: Scaffold(
            body: SingleChildScrollView(
                child: BioThemePicker(
                    hasPremiumThemeAccess: true,
                    appearance: const LinkInBioAppearance(),
                    storeName: 'ร้านของฉัน',
                    links: const [
                      LinkInBioCustomLink(
                          id: 'shop',
                          title: 'สินค้าของร้าน',
                          url: 'https://example.com/shop'),
                    ],
                    onChanged: (_) {})))));
    await tester.pumpAndSettle();

    for (final category in ['premium', 'cartoon', 'dimensional']) {
      final target = find.byKey(ValueKey('link-in-bio-category-$category'));
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();

      final templates =
          profileTemplates.where((item) => item.category == category).toList();
      expect(find.byType(BioTemplateSample), findsNWidgets(templates.length));
      final pictures = find.descendant(
          of: find.byType(BioTemplateSample),
          matching: find.byWidgetPredicate((widget) =>
              widget is Image &&
              (_assetName(widget.image)?.startsWith('$_folder/') ?? false)));
      expect(pictures, findsAtLeastNWidgets(templates.length),
          reason: category);
      var decodedBytes = 0.0;
      for (final element in pictures.evaluate()) {
        final image = element.widget as Image;
        final provider = image.image;
        expect(provider, isA<ResizeImage>(), reason: _assetName(provider));
        final resize = provider as ResizeImage;
        // The card draws the page at about half size; this rect includes it.
        final shown = tester.getRect(find.byWidget(image)).size;
        final fit = image.fit!;
        final widthLimit = fit == BoxFit.cover || fit == BoxFit.fill
            ? math.max(shown.width, shown.height * bioDecorationMaxAspectRatio)
            : shown.width;
        expect(resize.width, lessThanOrEqualTo((widthLimit * 3).ceil() + 1),
            reason: '${_assetName(provider)} $fit $shown');
        final asset = _pngSize(_assetName(provider)!);
        final decoded = _decodedSize(provider, asset);
        final shownPixels = _shownSize(asset, shown * 3, fit);
        final neededArea = math.min(shownPixels.width, asset.width) *
            math.min(shownPixels.height, asset.height);
        // Sharp, and at most a few times the pixels the card shows (covers
        // allow for any picture ratio).
        expect(decoded.width * decoded.height,
            greaterThanOrEqualTo(neededArea * .98),
            reason: '${_assetName(provider)} $fit $shown');
        expect(decoded.width * decoded.height, lessThan(neededArea * 3),
            reason: '${_assetName(provider)} $fit $shown');
        decodedBytes += decoded.width * decoded.height * 4;
      }
      // Far below Flutter's 100 MB image cache.
      expect(decodedBytes, lessThan(40 * 1024 * 1024), reason: category);
    }
    expect(tester.takeException(), isNull);
  });
}
