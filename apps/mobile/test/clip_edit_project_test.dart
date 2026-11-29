import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';
import 'package:postdee_mobile/features/uploader/clip_editor_screen.dart';

ClipEditSource _source({
  String id = 's0',
  String path = '/clips/a.mp4',
  double duration = 60,
  int? width = 1080,
  int? height = 1920,
}) =>
    ClipEditSource(
      id: id,
      path: path,
      name: path.split('/').last,
      sizeBytes: 1000,
      durationSeconds: duration,
      width: width,
      height: height,
    );

void main() {
  group('ClipEditProject', () {
    test('a single source is the original clip', () {
      final project = ClipEditProject.single(_source());
      expect(project.isOriginal, isTrue);
      expect(project.durationSeconds, 60);
      expect(project.pieces.single.startSeconds, 0);
      expect(project.pieces.single.endSeconds, 60);
      expect(project.canvasSize, (width: 1080.0, height: 1920.0));
      expect(project.canvasAspectRatio, closeTo(9 / 16, 1e-9));
    });

    test('trims stay inside the source and keep the shortest piece', () {
      final project = ClipEditProject.single(_source());
      final trimmed = project.trimStart(0, 10).trimEnd(0, 50);
      expect(trimmed.pieces.single.startSeconds, 10);
      expect(trimmed.pieces.single.endSeconds, 50);
      expect(trimmed.durationSeconds, 40);
      expect(trimmed.isOriginal, isFalse);

      expect(project.trimStart(0, -5).pieces.single.startSeconds, 0);
      expect(project.trimEnd(0, 99).pieces.single.endSeconds, 60);
      expect(trimmed.trimStart(0, 70).pieces.single.startSeconds,
          50 - clipEditMinPieceSeconds);
      expect(trimmed.trimEnd(0, 0).pieces.single.endSeconds,
          10 + clipEditMinPieceSeconds);
      expect(identical(project.trimStart(0, 0), project), isTrue);
    });

    test('a few frames of rounding still count as the whole source', () {
      final project = ClipEditProject.single(_source())
          .trimEnd(0, 60 - clipEditWholeSourceSlackSeconds / 2);
      expect(project.isOriginal, isTrue);
    });

    test('split cuts at the play line and refuses cuts near an edge', () {
      final project = ClipEditProject.single(_source());
      final split = project.splitAt(20)!;
      expect(split.pieces, hasLength(2));
      expect(split.pieces[0].id, 'p0');
      expect(split.pieces[0].endSeconds, 20);
      expect(split.pieces[1].id, 'p1');
      expect(split.pieces[1].startSeconds, 20);
      expect(split.pieces[1].endSeconds, 60);
      expect(split.durationSeconds, 60);
      expect(split.nextId, 2);

      expect(project.splitAt(0.2), isNull);
      expect(project.splitAt(59.8), isNull);
    });

    test('a split keeps the crop on both halves', () {
      const crop = ClipEditCrop(
          left: 0,
          top: 0.2,
          width: 1,
          height: 0.5,
          ratio: ClipCropRatio.square);
      final project = ClipEditProject.single(_source()).withCrop(0, crop);
      final split = project.splitAt(30)!;
      expect(split.pieces[0].crop, crop);
      expect(split.pieces[1].crop, crop);
    });

    test('adding clips plays them in order', () {
      final project = ClipEditProject.single(_source())
          .addSource(_source(path: '/clips/b.mp4', duration: 15));
      expect(project.sources.map((source) => source.id), ['s0', 's1']);
      expect(project.pieces.map((piece) => piece.id), ['p0', 'p2']);
      expect(project.pieces[1].sourceId, 's1');
      expect(project.durationSeconds, 75);
      expect(project.startOf(1), 60);
      expect(project.positionAt(65), (index: 1, offsetSeconds: 5.0));
      expect(project.positionAt(60), (index: 1, offsetSeconds: 0.0));
      expect(project.positionAt(75), (index: 1, offsetSeconds: 15.0));
      expect(project.positionAt(-3), (index: 0, offsetSeconds: 0.0));
      expect(project.isOriginal, isFalse);

      // The same file added twice gets its own source.
      final twice = project.addSource(_source(path: '/clips/b.mp4'));
      expect(twice.sources.map((source) => source.id), ['s0', 's1', 's3']);
      expect(twice.pieces.last.id, 'p4');
    });

    test('remove keeps at least one piece and drops unused sources', () {
      final project = ClipEditProject.single(_source())
          .addSource(_source(path: '/clips/b.mp4', duration: 15));
      final removed = project.remove(1);
      expect(removed.pieces.single.id, 'p0');
      expect(removed.sources.single.id, 's0');
      expect(identical(removed.remove(0), removed), isTrue);

      final split = ClipEditProject.single(_source()).splitAt(30)!;
      expect(split.remove(0).sources.single.id, 's0');
    });

    test('a crop sets the canvas; a full crop is no crop', () {
      const square = ClipEditCrop(
          left: 0,
          top: 0.21875,
          width: 1,
          height: 0.5625,
          ratio: ClipCropRatio.square);
      final cropped = ClipEditProject.single(_source()).withCrop(0, square);
      expect(cropped.isOriginal, isFalse);
      expect(cropped.pieces.single.effectiveCrop, square);
      expect(cropped.canvasSize!.width, closeTo(1080, 1e-6));
      expect(cropped.canvasSize!.height, closeTo(1080, 1e-6));

      const full = ClipEditCrop(
          left: 0, top: 0, width: 1, height: 1, ratio: ClipCropRatio.original);
      final restored = cropped.withCrop(0, full);
      expect(restored.pieces.single.crop, isNull);
      expect(restored.isOriginal, isTrue);
      expect(full.isFull, isTrue);
      expect(square.isValid, isTrue);
    });

    test('an unknown size uses a 9:16 canvas', () {
      final project =
          ClipEditProject.single(_source(width: null, height: null));
      expect(project.canvasSize, isNull);
      expect(project.canvasAspectRatio, closeTo(9 / 16, 1e-9));
    });
  });

  group('ClipEditHistory', () {
    test('undo and redo walk the edits; a new edit clears redo', () {
      final start = ClipEditProject.single(_source());
      final history = ClipEditHistory(start);
      expect(history.canUndo, isFalse);
      expect(history.changed, isFalse);

      final split = start.splitAt(30)!;
      history.push(split);
      history.push(split);
      expect(history.canUndo, isTrue);
      expect(history.changed, isTrue);

      expect(history.undo(), start);
      expect(history.canRedo, isTrue);
      expect(history.redo(), split);
      expect(history.redo(), isNull);

      history.undo();
      history.push(start.trimStart(0, 5));
      expect(history.canRedo, isFalse);
      expect(history.current.pieces.single.startSeconds, 5);
    });
  });

  group('ClipEditTimelineLayout', () {
    test('maps times to the strip across gaps', () {
      final project = ClipEditProject.single(_source(duration: 10))
          .addSource(_source(path: '/clips/b.mp4', duration: 5));
      final layout =
          ClipEditTimelineLayout(project, pixelsPerSecond: 10, gap: 4);
      expect(layout.leftOf(0), 0);
      expect(layout.widthOf(0), 100);
      expect(layout.leftOf(1), 104);
      expect(layout.contentWidth, 154);

      expect(layout.offsetOf(5), 50);
      expect(layout.offsetOf(10), 104);
      expect(layout.offsetOf(12), 124);
      expect(layout.timeAt(50), 5);
      // A gap belongs to the piece before it.
      expect(layout.timeAt(102), 10);
      expect(layout.timeAt(124), 12);
      expect(layout.timeAt(999), 15);
    });
  });
}
