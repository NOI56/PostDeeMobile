import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:postdee_mobile/core/localization/postdee_localizations.dart';
import 'package:postdee_mobile/features/uploader/caption_localizations.dart';
import 'package:postdee_mobile/features/uploader/channel_localizations.dart';
import 'package:postdee_mobile/features/uploader/clip_split_localizations.dart';
import 'package:postdee_mobile/features/uploader/cover_editor_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_flow_localizations.dart';
import 'package:postdee_mobile/features/uploader/publish_submission_localizations.dart';
import 'package:postdee_mobile/features/uploader/review_localizations.dart';
import 'package:postdee_mobile/features/uploader/uploader_localizations.dart';
import 'package:postdee_mobile/features/uploader/video_preview_localizations.dart';

void main() {
  for (final (code, createPost, mainCaption, cancel, review, done) in const [
    ('vi', 'Tạo bài đăng', 'Chú thích chính', 'Hủy', 'Xem lại', 'Xong'),
    (
      'tl',
      'Gumawa ng post',
      'Pangunahing caption',
      'Kanselahin',
      'Suriin',
      'Tapos'
    ),
  ]) {
    testWidgets(
        '$code localizes the complete create-post flow and keeps raw content',
        (tester) async {
      late BuildContext context;
      await tester.pumpWidget(MaterialApp(
        locale: Locale(code),
        supportedLocales: PostDeeLocalizations.supportedLocales,
        localizationsDelegates: const [
          PostDeeLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(builder: (value) {
          context = value;
          return const SizedBox();
        }),
      ));
      expect(localizeUploaderMessage(context, 'สร้างโพสต์ใหม่'), createPost);
      expect(localizeCaptionMessage(context, 'แคปชั่นหลัก'), mainCaption);
      expect(channelText(context, 'ยกเลิก', 'Cancel'), cancel);
      expect(localizeChannelMessage(context, tikTokDirectPostClosedMessage),
          code == 'vi'
              ? 'Chưa mở tính năng đăng trực tiếp lên TikTok. Hãy gửi video này vào bản nháp TikTok.'
              : 'Hindi pa available ang direktang pag-post sa TikTok. Ipadala muna ang video bilang draft sa TikTok.');
      expect(localizeChannelMessage(context, tikTokDirectPostRefusedMessage),
          code == 'vi'
              ? 'Chưa mở tính năng đăng trực tiếp lên TikTok nên bài này chưa được gửi. Hãy gửi vào bản nháp TikTok rồi thử lại.'
              : 'Hindi pa available ang direktang pag-post sa TikTok kaya hindi naipadala ang post na ito. Ipadala bilang draft sa TikTok at subukan muli.');
      expect(reviewText(context, 'ตรวจทาน', 'Review'), review);
      expect(publishFlowText(context, 'เสร็จแล้ว', 'Done'), done);
      expect(coverEditorText(context, 'ยกเลิก', 'Cancel'), cancel);
      expect(videoPreviewText(context, 'ยกเลิก', 'Cancel'), cancel);
      expect(localizeUploaderMessage(context, 'ฉบับร่าง (23)'),
          code == 'vi' ? 'Bản nháp (23)' : 'Mga draft (23)');
      expect(localizeCaptionMessage(context, 'แคปชั่น TikTok'),
          code == 'vi' ? 'Chú thích TikTok' : 'Caption ng TikTok');
      expect(
          localizeChannelMessage(context, 'โพสต์ตรง · เฉพาะฉัน'),
          code == 'vi'
              ? 'Đăng trực tiếp · Chỉ mình tôi'
              : 'Direktang post · Ako lang');
      expect(localizeReviewMessage(context, 'สร้างโดย AI: ใช่'),
          code == 'vi' ? 'Do AI tạo: Có' : 'Gawa ng AI: Oo');
      expect(localizePublishFlowMessage(context, 'TikTok · เผยแพร่แล้ว'),
          code == 'vi' ? 'TikTok · Đã đăng' : 'TikTok · Na-publish na');
      expect(
          localizePublishSubmissionMessage(context, 'ส่งสำเร็จ: รหัสฉัน: 55'),
          code == 'vi'
              ? 'Đã gửi bài: รหัสฉัน: 55'
              : 'Naipadala ang post: รหัสฉัน: 55');
      expect(
          clipSplitCuttingText(context, 2, 5, 37),
          code == 'vi'
              ? 'Đang cắt phần 2/5 · 37%'
              : 'Hinahati ang bahagi 2 sa 5 · 37%');
      expect(coverRemainingTime(context, 7),
          code == 'vi' ? 'Còn 7 giây' : '7 segundo ang natitira');
      for (final message in const [
        'แคปชั่นของฉัน Tiếng Việt Tagalog',
        'SALE 50% · my_caption.mp4',
        'Drafts (23) is my own title',
        'unknown provider response',
        'Main caption',
        'Save draft',
      ]) {
        expect(localizeCaptionMessage(context, message), message);
        expect(localizeUploaderMessage(context, message), message);
        expect(localizeReviewMessage(context, message), message);
        expect(localizeChannelMessage(context, message), message);
      }
    });
  }
}
