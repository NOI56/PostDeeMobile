import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_screen.dart';
import 'package:postdee_mobile/features/uploader/publish_progress_meter.dart';

void main() {
  group('PublishProgressBudget', () {
    test('every stage stands after the one before it', () {
      const values = [
        PublishProgressBudget.preparing,
        PublishProgressBudget.checkingAvailability,
        PublishProgressBudget.checkingPlan,
        PublishProgressBudget.rendersStart,
        PublishProgressBudget.rendersEnd,
        PublishProgressBudget.uploadEnd,
        PublishProgressBudget.uploadingCover,
        PublishProgressBudget.creatingPost,
        PublishProgressBudget.finalizing,
      ];
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThan(values[i - 1]));
      }
      expect(PublishProgressBudget.uploadStart, PublishProgressBudget.rendersEnd);
      expect(PublishProgressBudget.finalizing, lessThan(1));
    });
  });

  group('PublishRenderBudget', () {
    test('splits the render share evenly by the renders announced', () {
      final budget = PublishRenderBudget(start: .1, end: .4)..expect(3);
      final slices = [budget.next(), budget.next(), budget.next()];
      expect(slices.map((slice) => slice.start),
          [closeTo(.1, 1e-9), closeTo(.2, 1e-9), closeTo(.3, 1e-9)]);
      for (final slice in slices) {
        expect(slice.span, closeTo(.1, 1e-9));
      }
      expect(budget.expected, 0);
      expect(budget.cursor, closeTo(.4, 1e-9));
    });

    test('a placeholder becomes the planned count of renders', () {
      // A watermark, then one source counted as one render until planned.
      final budget = PublishRenderBudget(start: .1, end: .5)..expect(2);
      final watermark = budget.next();
      expect(watermark.start, closeTo(.1, 1e-9));
      expect(watermark.span, closeTo(.2, 1e-9));
      // The source makes three files: its placeholder becomes three.
      budget.adjust(3 - 1);
      final files = [budget.next(), budget.next(), budget.next()];
      expect(files.first.start, closeTo(.3, 1e-9));
      for (final slice in files) {
        expect(slice.span, closeTo(.2 / 3, 1e-9));
      }
      expect(budget.cursor, closeTo(.5, 1e-9));
    });

    test('a source that renders nothing gives its share back', () {
      final budget = PublishRenderBudget(start: .1, end: .5)..expect(2);
      budget.adjust(-1);
      final only = budget.next();
      expect(only.start, closeTo(.1, 1e-9));
      expect(only.span, closeTo(.4, 1e-9));
    });

    test('an unannounced render takes half of what is left and never ends '
        'past the share', () {
      final budget = PublishRenderBudget(start: .1, end: .5);
      final first = budget.next();
      final second = budget.next();
      expect(first.span, closeTo(.2, 1e-9));
      expect(second.start, closeTo(.3, 1e-9));
      expect(second.span, closeTo(.1, 1e-9));
      expect(budget.cursor, lessThanOrEqualTo(.5));
    });
  });

  group('publishUploadedBytesLine', () {
    test('uses one unit that suits the total and rounds down', () {
      const mib = 1024 * 1024;
      expect(publishUploadedBytesLine(120 * mib, 300 * mib),
          'อัปโหลดแล้ว 120 MB จาก 300 MB');
      expect(publishUploadedBytesLine(120 * mib - 1, 300 * mib),
          'อัปโหลดแล้ว 119 MB จาก 300 MB');
      expect(publishUploadedBytesLine((2.55 * mib).round(), (8.19 * mib).round()),
          'อัปโหลดแล้ว 2.5 MB จาก 8.1 MB');
      expect(publishUploadedBytesLine(256, 512), 'อัปโหลดแล้ว 0.2 KB จาก 0.5 KB');
      expect(publishUploadedBytesLine(900, 512), 'อัปโหลดแล้ว 0.5 KB จาก 0.5 KB');
    });
  });

  group('PublishUploadMeter', () {
    late DateTime now;
    late List<(PublishFlowStage, double, String)> reports;
    PublishUploadMeter meter(List<int> files) => PublishUploadMeter(
          fileBytes: files,
          report: (stage, fraction, detail) =>
              reports.add((stage, fraction, detail)),
          start: .4,
          end: .8,
          now: () => now,
        );
    void wait(int milliseconds) =>
        now = now.add(Duration(milliseconds: milliseconds));

    setUp(() {
      now = DateTime.utc(2026, 11, 28);
      reports = [];
    });

    test('moves the bar by bytes across files weighted by their size', () {
      const mib = 1024 * 1024;
      final upload = meter([300 * mib, 100 * mib])..beginFile(300 * mib);
      expect(reports.single,
          (PublishFlowStage.uploadingVideo, .4, 'อัปโหลดแล้ว 0 MB จาก 400 MB'));
      wait(300);
      upload.progress(100 * mib, 300 * mib);
      expect(reports.last.$2, closeTo(.5, 1e-9));
      expect(reports.last.$3, 'อัปโหลดแล้ว 100 MB จาก 400 MB');
      wait(300);
      upload.progress(300 * mib, 300 * mib);
      upload.endFile();
      expect(reports.last.$2, closeTo(.7, 1e-9));
      upload.beginFile(100 * mib);
      wait(300);
      upload.progress(50 * mib, 100 * mib);
      expect(reports.last.$2, closeTo(.75, 1e-9));
      expect(reports.last.$3, 'อัปโหลดแล้ว 350 MB จาก 400 MB');
      upload.endFile();
      expect(reports.last.$2, closeTo(.8, 1e-9));
      expect(reports.last.$3, 'อัปโหลดแล้ว 400 MB จาก 400 MB');
    });

    test('shows at most one update per interval and only when it changes', () {
      const mib = 1024 * 1024;
      final upload = meter([100 * mib])..beginFile(100 * mib);
      for (var sent = 1; sent <= 10; sent++) {
        upload.progress(sent * mib, 100 * mib);
      }
      // All within the same instant: only the forced start was shown.
      expect(reports, hasLength(1));
      wait(250);
      upload.progress(11 * mib, 100 * mib);
      expect(reports, hasLength(2));
      expect(reports.last.$3, 'อัปโหลดแล้ว 11 MB จาก 100 MB');
      wait(250);
      // Nothing visible changed (the same MB and percent).
      upload.progress(11 * mib + 10, 100 * mib);
      expect(reports, hasLength(2));
    });

    test('a part sent again takes its bytes back and says so', () {
      const mib = 1024 * 1024;
      final upload = meter([100 * mib])..beginFile(100 * mib);
      wait(300);
      upload.progress(40 * mib, 100 * mib);
      final before = reports.last.$2;
      // The client takes the failed part's bytes back, then announces it.
      upload.progress(30 * mib, 100 * mib);
      upload.retryPart(4, 2, 3);
      expect(reports.last.$1, PublishFlowStage.retryingUpload);
      expect(reports.last.$3,
          'อัปโหลดแล้ว 30 MB จาก 100 MB · สัญญาณไม่เสถียร กำลังส่งใหม่ (ครั้งที่ 2 จาก 3)');
      // The bar holds where it was.
      expect(reports.last.$2, before);
      // Bytes past the old count, but too soon: the note stays readable.
      wait(300);
      upload.progress(45 * mib, 100 * mib);
      expect(reports.last.$1, PublishFlowStage.retryingUpload);
      wait(3000);
      upload.progress(50 * mib, 100 * mib);
      expect(reports.last.$1, PublishFlowStage.uploadingVideo);
      expect(reports.last.$3, 'อัปโหลดแล้ว 50 MB จาก 100 MB');
      expect(reports.last.$2, greaterThan(before));
    });

    test('a new upload link starts the file again with its own note', () {
      final upload = meter([512])..beginFile(512);
      wait(300);
      upload.progress(256, 512);
      upload.restartFile();
      expect(reports.last.$1, PublishFlowStage.retryingUpload);
      expect(reports.last.$3,
          'อัปโหลดแล้ว 0.0 KB จาก 0.5 KB · ลิงก์อัปโหลดหมดอายุ กำลังลองใหม่...');
      upload.endFile();
      expect(reports.last.$1, PublishFlowStage.uploadingVideo);
      expect(reports.last.$2, closeTo(.8, 1e-9));
    });

    test('a send without bytes stays at the start', () {
      final upload = meter([])..beginFile(0);
      upload.endFile();
      expect(reports.every((report) => report.$2 == .4), isTrue);
    });
  });
}
