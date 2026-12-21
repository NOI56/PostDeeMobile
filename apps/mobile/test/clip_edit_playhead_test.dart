import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/clip_edit_playhead.dart';

void main() {
  // Owner, 2026-12-16: the strip stepped a tenth of a second at a time while
  // the clip played, because the player reports its position ten times a
  // second.
  test('runs on between two reports at playing speed', () {
    final glide = ClipEditPlayheadGlide();
    expect(glide.at(0, limit: 10), isNull);
    expect(glide.report(2.0, 100.0), 2.0);
    expect(glide.at(100.016, limit: 10), closeTo(2.016, 1e-9));
    expect(glide.at(100.05, limit: 10), closeTo(2.05, 1e-9));
    expect(glide.report(2.1, 100.1), closeTo(2.1, 1e-9));
    expect(glide.at(100.15, limit: 10), closeTo(2.15, 1e-9));
  });

  test('never steps back for a late report', () {
    final glide = ClipEditPlayheadGlide();
    glide.report(2.0, 100.0);
    expect(glide.at(100.09, limit: 10), closeTo(2.09, 1e-9));
    // The player was a little behind: the line waits instead of going back.
    expect(glide.report(2.06, 100.1), closeTo(2.09, 1e-9));
    expect(glide.at(100.11, limit: 10), closeTo(2.09, 1e-9));
    expect(glide.at(100.14, limit: 10), closeTo(2.10, 1e-9));
  });

  test('runs only a little past a report when no new one comes', () {
    final glide = ClipEditPlayheadGlide();
    glide.report(2.0, 100.0);
    expect(glide.at(103.0, limit: 10),
        closeTo(2.0 + ClipEditPlayheadGlide.maxLead, 1e-9));
  });

  test('stops at the end of the piece playing', () {
    final glide = ClipEditPlayheadGlide();
    glide.report(4.95, 100.0);
    expect(glide.at(100.2, limit: 5.0), 5.0);
  });

  group('where the player is now, for the next seam', () {
    // Owner, 2026-12-22: playing across a cut hitched. The editor now moves
    // on at a seam on the frame it is due, from this estimate.
    test('runs on from the last report once the player is seen moving', () {
      final glide = ClipEditPlayheadGlide();
      expect(glide.ahead(100.0), isNull);
      glide.report(2.0, 100.0);
      expect(glide.ahead(100.05), isNull, reason: 'not seen moving yet');
      glide.report(2.1, 100.1);
      expect(glide.ahead(100.15), closeTo(2.15, 1e-9));
      // No new report: a little past the last one at most.
      expect(glide.ahead(103.0),
          closeTo(2.1 + ClipEditPlayheadGlide.maxSeamLead, 1e-9));
    });

    test('a player just started or sought is not guessed ahead', () {
      // Android may take a quarter of a second to start; guessing then would
      // end a piece before its last moments were shown.
      final glide = ClipEditPlayheadGlide();
      glide.report(9.8, 100.0);
      // Another change of the player at the same place.
      glide.report(9.8, 100.05);
      expect(glide.ahead(100.3), isNull);
      // A seek, even forward, is not moving.
      glide.report(2.0, 100.0);
      glide.report(2.1, 100.1);
      glide.report(40.0, 100.2);
      expect(glide.ahead(100.25), isNull);
      glide.reset();
      glide.report(1.0, 100.4);
      expect(glide.ahead(100.45), isNull);
    });

    test('the same place again keeps the earlier report', () {
      final glide = ClipEditPlayheadGlide();
      glide.report(2.0, 100.0);
      glide.report(2.1, 100.1);
      glide.report(2.1, 100.15);
      expect(glide.ahead(100.16), closeTo(2.16, 1e-9));
    });
  });

  test('a jump starts again from the new time', () {
    final glide = ClipEditPlayheadGlide();
    glide.report(2.0, 100.0);
    glide.at(100.09, limit: 10);
    expect(glide.report(0.5, 100.1), 0.5);
    expect(glide.report(7.0, 100.2), 7.0);
    glide.reset();
    expect(glide.at(100.3, limit: 10), isNull);
    expect(glide.report(1.0, 100.4), 1.0);
  });
}
