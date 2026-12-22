import 'clip_file_gone_message.dart';
import 'publish_draft.dart';

/// Failure lines the composer shows from more than one place, in the app's
/// source language; `uploader_localizations.dart` and its neighbours hold
/// their English.

/// AI could not write the caption and nothing more is known.
const aiCaptionFailedMessage = 'AI เขียนแคปชั่นไม่สำเร็จ กรุณาลองใหม่อีกครั้ง';

/// "Check the earlier send" found no post, and nothing was sent by checking.
const earlierSendNotFoundMessage =
    'ยังไม่พบว่าโพสต์เดิมถูกส่ง ฉบับร่างและคลิปที่อัปโหลดไว้ยังอยู่ และยังไม่ได้ส่งโพสต์ใหม่';

/// A send that failed on the phone for a reason the app cannot name.
const postNotSentMessage =
    'ส่งโพสต์ไม่สำเร็จ ร่างยังอยู่ในเครื่อง กรุณาลองใหม่อีกครั้ง';
const postNotSentEnglishMessage =
    'Could not send your post. Your draft is still on this device. Please try again.';

/// The chosen cover's file is gone from the phone.
const draftCoverGoneMessage =
    'ไฟล์หน้าปกหายไป เลือกหน้าปกใหม่ แล้วลองอีกครั้ง';
const draftCoverGoneEnglishMessage =
    'The cover file is no longer on this device. Choose a cover again, then try once more.';

/// A file the app prepared for Instagram that still breaks one of its file
/// rules (frame rate, video or sound format). A seller cannot act on the
/// rule itself, only on the file.
const instagramFileRejectedMessage =
    'Instagram ไม่รับไฟล์คลิปนี้ บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง';
const instagramFileRejectedEnglishMessage =
    'Instagram did not accept this video file. Save it again from your editing app, then try again.';

const draftNotSavedMessage = 'บันทึกร่างไม่สำเร็จ กรุณาลองใหม่';

/// What the seller can do about [error], or null when it names nothing they
/// can act on. The draft store writes its checks for developers, in English;
/// the composer's own ones are already in the app's words.
String? knownDraftProblemMessage(PublishDraftValidationException error) =>
    switch (error.message) {
      'Cover image is unavailable.' ||
      'Cover source image is unavailable.' =>
        draftCoverGoneMessage,
      'A non-empty local video is required.' => uploaderClipFileGoneMessage,
      final message when RegExp(r'[\u0E00-\u0E7F]').hasMatch(message) => message,
      _ => null,
    };

String publishDraftProblemMessage(PublishDraftValidationException error) =>
    knownDraftProblemMessage(error) ?? draftNotSavedMessage;
