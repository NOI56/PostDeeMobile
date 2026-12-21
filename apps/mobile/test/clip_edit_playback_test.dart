import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_playback.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_project.dart';

ClipEditSource _source(String id, double duration) => ClipEditSource(
      id: id,
      path: '$id.mp4',
      name: '$id.mp4',
      sizeBytes: 1000,
      durationSeconds: duration,
    );

ClipEditPiece _piece(String id, String sourceId, double start, double end) =>
    ClipEditPiece(
        id: id, sourceId: sourceId, startSeconds: start, endSeconds: end);

void main() {
  // Owner, 2026-12-22: playing across a cut in the clip editor hitched,
  // while the finished clip played smoothly.
  final split = ClipEditProject.single(_source('s0', 60)).splitAt(20)!;

  group('pieces that carry straight on', () {
    test('a split leaves two pieces that play straight through', () {
      expect(clipEditPiecesFlow(split.pieces[0], split.pieces[1]), isTrue);
    });

    test('a cut-out part or another clip between them does not', () {
      final a = _piece('a', 's0', 0, 10);
      expect(clipEditPiecesFlow(a, _piece('b', 's0', 12, 20)), isFalse);
      expect(clipEditPiecesFlow(a, _piece('b', 's1', 10, 20)), isFalse);
      // Playing on would go forward, never back.
      expect(clipEditPiecesFlow(a, _piece('b', 's0', 5, 20)), isFalse);
    });
  });

  group('where playing is', () {
    test('a split plays on into the next piece without a jump', () {
      expect(clipEditPlayStep(split, 0, 19.99),
          (index: 0, jump: false, end: false));
      expect(clipEditPlayStep(split, 0, 20.0),
          (index: 1, jump: false, end: false));
      expect(
          clipEditPlayStep(split, 0, 35), (index: 1, jump: false, end: false));
    });

    test('several splits passed in one report land on the right piece', () {
      final pieces = ClipEditProject.single(_source('s0', 60))
          .splitAt(10)!
          .splitAt(11)!
          .splitAt(12)!;
      expect(clipEditPlayStep(pieces, 0, 11.5),
          (index: 2, jump: false, end: false));
    });

    test('a cut-out part is skipped a moment before the seam', () {
      final project = ClipEditProject(
        sources: [_source('s0', 60)],
        pieces: [_piece('a', 's0', 0, 10), _piece('b', 's0', 20, 60)],
      );
      expect(clipEditPlayStep(project, 0, 9.95),
          (index: 0, jump: false, end: false));
      expect(clipEditPlayStep(project, 0, 10 - clipEditSwitchLeadSeconds),
          (index: 1, jump: true, end: false));
      // A report well past the seam still jumps to the next piece only.
      expect(
          clipEditPlayStep(project, 0, 15), (index: 1, jump: true, end: false));
    });

    test('another clip is played after the piece that ends its run', () {
      final project = ClipEditProject(
        sources: [_source('s0', 60), _source('s1', 15)],
        pieces: [
          _piece('a', 's0', 0, 10),
          _piece('b', 's0', 10, 30),
          _piece('c', 's1', 0, 15),
        ],
      );
      expect(clipEditPlayStep(project, 0, 29.99),
          (index: 2, jump: true, end: false));
      expect(clipEditPlayStep(project, 0, double.infinity),
          (index: 2, jump: true, end: false));
    });

    test('the end of the last piece ends playing', () {
      expect(clipEditPlayStep(split, 1, 59.9),
          (index: 1, jump: false, end: false));
      expect(clipEditPlayStep(split, 1, 59.97),
          (index: 1, jump: false, end: true));
      expect(clipEditPlayStep(split, 0, double.infinity),
          (index: 1, jump: false, end: true));
    });
  });

  group('the next piece that needs its own player', () {
    test('none when playing on reaches the end', () {
      expect(clipEditNextJump(split, 0), isNull);
      expect(clipEditNextJump(ClipEditProject.single(_source('s0', 60)), 0),
          isNull);
    });

    test('the piece after a cut-out part or the next clip', () {
      final project = ClipEditProject(
        sources: [_source('s0', 60), _source('s1', 15)],
        pieces: [
          _piece('a', 's0', 0, 10),
          _piece('b', 's0', 10, 20),
          _piece('c', 's0', 30, 40),
          _piece('d', 's1', 0, 15),
        ],
      );
      expect(clipEditNextJump(project, 0), 2);
      expect(clipEditNextJump(project, 1), 2);
      expect(clipEditNextJump(project, 2), 3);
      expect(clipEditNextJump(project, 3), isNull);
    });
  });
}
