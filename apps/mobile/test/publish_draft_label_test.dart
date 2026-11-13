import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/publish_draft_label.dart';

void main() {
  final now = DateTime(2026, 11, 12, 18, 30);

  group('draftSavedAtLabel', () {
    test('a draft saved today shows the clock only', () {
      expect(draftSavedAtLabel(DateTime(2026, 11, 12, 9, 5), now: now, thai: true),
          'วันนี้ 09:05');
      expect(
          draftSavedAtLabel(DateTime(2026, 11, 12, 9, 5), now: now, thai: false),
          'today, 09:05');
    });

    test('an older draft this year shows its short date without the year', () {
      expect(draftSavedAtLabel(DateTime(2026, 8, 3, 21, 40), now: now, thai: true),
          '3 ส.ค. 21:40');
      expect(
          draftSavedAtLabel(DateTime(2026, 8, 3, 21, 40), now: now, thai: false),
          '3 Aug, 21:40');
      expect(
          draftSavedAtLabel(DateTime(2026, 11, 11, 17, 5), now: now, thai: true),
          '11 พ.ย. 17:05');
      expect(
          draftSavedAtLabel(DateTime(2026, 11, 11, 17, 5),
              now: now, thai: false),
          '11 Nov, 17:05');
    });

    test('a draft from another year keeps the year', () {
      expect(
          draftSavedAtLabel(DateTime(2025, 11, 11, 17, 5), now: now, thai: true),
          '11 พ.ย. 2025 17:05');
      expect(
          draftSavedAtLabel(DateTime(2025, 11, 11, 17, 5),
              now: now, thai: false),
          '11 Nov 2025, 17:05');
    });

    test('a save-time title reads with the short date', () {
      final savedAt =
          draftSavedAtLabel(DateTime(2026, 11, 11, 17, 5), now: now, thai: true);
      expect(draftSaveTimeTitle(savedAt, isGroup: true, thai: true),
          'ชุดคลิป 11 พ.ย. 17:05');
    });
  });

  group('draftNeedsSaveTimeTitle', () {
    test('a caption names the draft', () {
      expect(
          draftNeedsSaveTimeTitle(
              title: 'ลดราคาวันนี้', hasCaptionTitle: true, videoName: 'a.mp4'),
          isFalse);
    });

    test('a camera file name or an empty title falls back to the save time', () {
      for (final title in ['1000001914.mp4', 'clip.MOV', '', 'seller.mp4']) {
        expect(
            draftNeedsSaveTimeTitle(
                title: title, hasCaptionTitle: false, videoName: 'seller.mp4'),
            isTrue,
            reason: title);
      }
    });

    test('a clip set title that is not a file name is kept', () {
      expect(
          draftNeedsSaveTimeTitle(
              title: 'โปรเดือนนี้', hasCaptionTitle: false, videoName: 'a.mp4'),
          isFalse);
    });
  });

  test('draftSaveTimeTitle names drafts and clip sets by their save time', () {
    expect(draftSaveTimeTitle('วันนี้ 09:05', isGroup: false, thai: true),
        'ฉบับร่าง วันนี้ 09:05');
    expect(draftSaveTimeTitle('วันนี้ 09:05', isGroup: true, thai: true),
        'ชุดคลิป วันนี้ 09:05');
    expect(draftSaveTimeTitle('today, 09:05', isGroup: false, thai: false),
        'Draft from today, 09:05');
    expect(draftSaveTimeTitle('today, 09:05', isGroup: true, thai: false),
        'Clip group from today, 09:05');
  });
}
