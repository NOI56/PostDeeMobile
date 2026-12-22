import '../../core/network/api_error_message.dart';
import '../shared/post_delivery_outcome.dart';

/// The member-facing words, as a (Thai, English) pair, for a failed
/// channel's stored reason ([PostPlatformResult.errorMessage]): the fixed,
/// safe texts the server writes there, never a raw provider message.
///
/// Null for a text that only says the channel failed ("Publishing to this
/// platform failed", "This post was not sent") and for any text the app
/// does not know. Post details falls back to its generic line for those; the
/// website's post tables show no reason line, because their "failed" pill
/// already says as much. One list for both, so the row under a caption and
/// the "สาเหตุ" line in Post details always read the same.
(String, String)? postChannelFailureCopy(String message) {
  final captionLimit = RegExp(
          r'^Captions must not exceed (\d+) characters\. Shorten the caption before posting\.$')
      .firstMatch(message);
  if (captionLimit != null) {
    return (
      'แคปชั่นต้องไม่เกิน ${captionLimit.group(1)} ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
      message
    );
  }
  return switch (message) {
    'PAID_PLAN_REQUIRED' => (
        'แพ็กเกจหมดอายุก่อนถึงเวลาที่ตั้งไว้ โพสต์นี้จึงไม่ถูกส่ง ต่ออายุแพ็กเกจแล้วสร้างโพสต์ใหม่',
        'Your paid plan expired before the scheduled time, so this post was not sent. Renew your plan and create a new post.'
      ),
    'SOCIAL_ACCOUNT_LOCKED' => (
        'ไม่ได้ส่ง: แพ็กเกจของคุณใช้บัญชีนี้ไม่ได้ อัปเกรด หรือสลับมาใช้บัญชีนี้ในหน้า "เชื่อมต่อช่องทาง" แล้วส่งใหม่',
        'Not sent: your plan does not cover this account. Upgrade, or switch to this account on the Connect channels screen, then post again.'
      ),
    socialAccountReconnectRequiredCode => (
        'ไม่ได้ส่ง: บัญชีนี้หลุดการเชื่อมต่อ กรุณาไปที่หน้า "เชื่อมต่อช่องทาง" เพื่อเชื่อมอีกครั้ง แล้วส่งใหม่',
        'Not sent: this account needs to be connected again. Reconnect it on the Connect channels screen, then post again.'
      ),
    'TikTok did not accept this post. Check the TikTok account and the video before trying again.' =>
      (
        'TikTok ไม่รับโพสต์นี้ กรุณาตรวจบัญชี TikTok และคลิปก่อนลองอีกครั้ง',
        message
      ),
    'YouTube did not accept this post. Check the YouTube channel and the video before trying again.' =>
      (
        'YouTube ไม่รับโพสต์นี้ กรุณาตรวจช่อง YouTube และคลิปก่อนลองอีกครั้ง',
        message
      ),
    'Instagram did not accept this post. Check the Instagram account and the video before trying again.' =>
      (
        'Instagram ไม่รับโพสต์นี้ กรุณาตรวจบัญชี Instagram และคลิปก่อนลองอีกครั้ง',
        message
      ),
    'Facebook did not accept this post. Check the Facebook Page and the video before trying again.' =>
      (
        'Facebook ไม่รับโพสต์นี้ กรุณาตรวจเพจ Facebook และคลิปก่อนลองอีกครั้ง',
        message
      ),
    'Threads did not accept this post. Check the Threads account, the topic and the video before trying again.' =>
      (
        'Threads ไม่รับโพสต์นี้ กรุณาตรวจบัญชี Threads หัวข้อ และคลิปก่อนลองอีกครั้ง',
        message
      ),
    threadsNotAvailableEnglishMessage => (threadsNotAvailableMessage, message),
    'This post could not be prepared for publishing. Check the video and the post settings before trying again.' =>
      (
        'เตรียมโพสต์นี้เพื่อส่งไม่สำเร็จ กรุณาตรวจคลิปและการตั้งค่าโพสต์ก่อนลองอีกครั้ง',
        message
      ),
    'The video could not be processed for publishing. Export the video again before trying again.' =>
      (
        'PostDee เตรียมคลิปนี้เพื่อโพสต์ไม่ได้ บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง',
        'PostDee could not prepare this video for posting. Save it again from your editing app, then try again.'
      ),
    'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.' =>
      (
        'YouTube ยังไม่รับคลิปเพิ่มในตอนนี้ คลิปนี้จึงยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิปของคุณ กรุณาลองใหม่ภายหลัง',
        message
      ),
    "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow." =>
      (
        'วันนี้บัญชี TikTok นี้โพสต์ครบจำนวนที่ TikTok กำหนดแล้ว คลิปนี้จึงยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิปของคุณ ลองใหม่พรุ่งนี้',
        message
      ),
    'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.' =>
      (
        'TikTok ไม่รับไฟล์คลิปนี้ บันทึกคลิปใหม่จากแอปตัดต่อ แล้วลองอีกครั้ง',
        'TikTok did not accept this video file. Save it again from your editing app, then try again.'
      ),
    'TikTok publishing options changed. Review the account and publishing settings before trying again.' =>
      (
        'บัญชี TikTok หรือตัวเลือกของบัญชีเปลี่ยนไป เปิดตั้งค่าช่องทาง ตรวจดู แล้วลองใหม่',
        'Your TikTok account or its options changed. Open the channel settings, check them, then try again.'
      ),
    'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.' =>
      (
        'ยังเช็กบัญชี TikTok ไม่ได้ คลิปยังไม่ถูกส่ง เปิดตั้งค่าช่องทางแล้วลองใหม่',
        'Could not check your TikTok account, so the video was not sent. Open the channel settings, then try again.'
      ),
    'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.' =>
      (
        'ตอนนี้ยังโพสต์ตรงไป TikTok ไม่ได้ คลิปนี้จึงยังไม่ถูกส่ง กรุณาส่งเป็นร่างเข้า TikTok แทน',
        message
      ),
    publishResultUnconfirmedError =>
      (
        'ยังยืนยันผลการโพสต์ไม่ได้ กรุณาตรวจสอบช่องทางนี้ก่อนลองใหม่ เพื่อป้องกันโพสต์ซ้ำ',
        'The result could not be confirmed. Check the channel before trying again.'
      ),
    'Video cleanup failed. Please try again later.' => (
        'เตรียมคลิปไม่สำเร็จ กรุณาลองใหม่ภายหลัง',
        'Could not prepare the video. Please try again later.'
      ),
    'YouTube descriptions cannot contain < or >. Edit the caption before posting.' =>
      ('คำอธิบาย YouTube ห้ามมี < หรือ > กรุณาแก้แคปชั่นก่อนโพสต์', message),
    'YouTube descriptions must not exceed 5000 UTF-8 bytes. Shorten the caption before posting.' =>
      (
        'แคปชั่นยาวเกินที่ YouTube รับได้ กรุณาย่อแคปชั่นก่อนโพสต์',
        'The caption is too long for YouTube. Shorten it before posting.'
      ),
    'Instagram captions must not exceed 2200 characters. Shorten the caption before posting.' =>
      (
        'แคปชั่น Instagram ยาวได้ไม่เกิน 2,200 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
        'Instagram captions can have up to 2,200 characters. Shorten the caption before posting.'
      ),
    'Facebook captions must not exceed 63206 characters. Shorten the caption before posting.' =>
      (
        'แคปชั่น Facebook ยาวได้ไม่เกิน 63,206 ตัวอักษร กรุณาย่อแคปชั่นก่อนโพสต์',
        'Facebook captions can have up to 63,206 characters. Shorten the caption before posting.'
      ),
    'Threads posts must not exceed 500 characters. Shorten the Threads caption before posting.' =>
      (
        'แคปชั่น Threads ยาวได้ไม่เกิน 500 ตัวอักษร กรุณาย่อแคปชั่น Threads ก่อนโพสต์',
        'Threads captions can have up to 500 characters. Shorten the Threads caption before posting.'
      ),
    _ => null,
  };
}
