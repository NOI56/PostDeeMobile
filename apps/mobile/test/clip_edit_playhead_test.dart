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
