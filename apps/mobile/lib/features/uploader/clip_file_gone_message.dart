/// Shown when the composer's own clip file is no longer on the phone, on
/// saving a draft, asking AI for a caption or sending (2026-12-12).
///
/// Android empties an app's cache folder when the phone runs low on storage.
/// Builds before 2026-12-12 kept each picked clip's copy there, and an edited
/// clip still lives there, so a clip could vanish while the seller was still
/// writing the post. Choosing the clip again keeps the caption and AI text
/// (see `_applyPickedVideo`), so the message says so instead of "choose a
/// video first".
const uploaderClipFileGoneMessage =
    'ไฟล์คลิปในเครื่องหายไป เลือกคลิปเดิมอีกครั้ง ข้อความที่เขียนไว้ยังอยู่';
