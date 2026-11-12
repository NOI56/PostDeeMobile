# บันทึกการแก้ภาษาข้อความแจ้งเตือน 2026-11-12

ขอบเขต: ส่วนที่ 1–2 ของ `artifacts/codex-prompts/03-error-language-fixes.md` เท่านั้น ส่วนที่ 3 เรื่องประกาศสถานะระบบต้องเป็น PR แยกหลังงานนี้เข้า main แล้ว

## ฐานโค้ดและพฤติกรรมที่รักษาไว้

- Branch: `codex/error-language-fixes` ใน managed worktree `C:/Users/stopp/.codex/worktrees/error-language-fixes/PostDeeMobile`
- ตรวจ fetch ครั้งแรกพบ `origin/main` ที่ `2b62776408a8194925370f3f31cdb621dd20b122`; ก่อนแก้โค้ดอัปเดตเป็น `d9fbff90d18c7568c4dd58e4fb1628436880c044` ซึ่งเพิ่มเฉพาะบันทึก Staging
- Checkout เดิม `D:/PostDeeMobile` ตามหลัง main และมีงานค้าง จึงไม่ได้แก้หรือย้ายงานใน checkout นั้น
- ไม่เปลี่ยนข้อความ publishing error เดิมที่ Mobile รุ่นเก่าจับคู่ไว้ ไม่แก้ API contract, schema, entitlement, การยืนยันซื้อ, pending/reconciliation, publishing/idempotency หรือ feature flags; Dot เพิ่มเฉพาะข้อความตอบสำรองภาษาอังกฤษตามที่ร้องขอ
- ชื่อร้าน ชื่อลิงก์ ข้อความเทมเพลต แคปชั่น ชื่อวิดีโอ และข้อความแชทของผู้ใช้ไม่ผ่านตัวกันภาษา
- ไม่เปิดฟีเจอร์ที่ retired ไม่แตะ Render หรือบัญชีโซเชียลจริง และไม่ใช้อุปกรณ์ร่วม

## ตัวช่วยกลาง

`apps/mobile/lib/core/network/api_error_message.dart` บังคับส่ง `languageCode`; รวมคำแปลเครือข่าย/timeout/ระบบไม่พร้อม/401/429/เครดิต/ข้อความสำรองไว้ที่เดียว และมี `ensureNoticeLanguage` สำหรับขอบเขต notice หลังแปลแล้วเท่านั้น ส่วนที่เก็บข้อความไทยไว้ใน state ยังแปลเมื่อแสดง เพื่อรองรับการสลับภาษาโดยไม่ร้องขอ API ซ้ำ

`test/error_notice_language_test.dart` ตรวจคำแปลสองทิศทาง ตัวกันภาษา การบังคับ argument และกัน interpolation ของ caught error ใน error assignment/SnackBar โดยยกเว้น compatibility code ของ editor ที่ retired

เชื่อมตัวแปลกลางใน auth, phone verification, growth tools, paywall และ uploader localizers (caption, channel, review, publish submission) โดยตัวกรอง notice อยู่เฉพาะจุดแสดง error ที่ระบุในงานนี้ ไม่กรองชื่อแพ็กเกจ ราคา หรือข้อความลูกค้าทั้งหน้าจอ

## ผลต่อผู้ใช้แต่ละจุด

| ข้อ | ก่อนแก้ | หลังแก้ ไทย / English | ไฟล์และหลักฐานทดสอบ |
| --- | --- | --- | --- |
| 1 เทมเพลต | ออฟไลน์/timeout/503 เป็นไทยใน UI อังกฤษ | ใช้ข้อความกลางตามภาษาปัจจุบัน เช่น ระบบไม่พร้อม / PostDee is temporarily unavailable | `templates_screen.dart`; `templates_screen_test.dart` |
| 2 ลิงก์ร้าน | ส่งข้อความไทยจาก server ผ่านตรงๆ | แปล code สำหรับจำนวนลิงก์ รูปไม่พร้อม รูปหาย และ appearance conflict; code ไม่รู้จักใช้ข้อความสำรองทั้งสองภาษา เก็บคำแนะนำตรวจสอบในแอปและข้อมูลร่างเดิม | `link_in_bio_screen.dart`, `link_in_bio_localizations.dart`; `link_in_bio_error_language_test.dart`, boundary/plan-limit tests |
| 3 AI caption | 401/429/503 ไม่มีคำแปลอังกฤษ | เข้าสู่ระบบใหม่/รอสักครู่/ระบบไม่พร้อม พร้อมคู่ภาษาอังกฤษ; 400 คง fallback ของ caption | `uploader_screen.dart`, `uploader_caption_controls.dart`, `caption_localizations.dart`; `uploader_error_language_test.dart` |
| 4 ตรวจช่องทาง | malformed response แสดงไทย | ตรวจสอบความพร้อมไม่สำเร็จ / Could not check channel readiness พร้อม guard ที่ row และ notice | uploader/channel localizations; `uploader_error_language_test.dart`, `uploader_channels_english_test.dart` |
| 5 เลือกวิดีโอ | ต่อข้อความ exception และรายละเอียด metadata | แยกอ่านขนาดไม่ได้/อนุญาตคลังรูป/เลือกไม่ได้ พร้อมคู่ภาษาอังกฤษ ไม่มี exception หรือ path | uploader/localizations; `uploader_video_english_test.dart` |
| 6 ลายน้ำ | ข้อความไทยต่อท้าย FFmpeg logs | ใส่ลายน้ำไม่สำเร็จ กรุณาลองใหม่ / Could not apply the watermark. Try again. กรองข้อความเก่าทั้งสองภาษา | `watermark_video_processor.dart`, submission localizations; `watermark_video_processor_test.dart`, `publish_submission_localizations_test.dart` |
| 7 โหลดเทมเพลตในโพสต์ | แสดง server message ดิบ | 401/429/503 ใช้ข้อความกลาง; อื่นๆ โหลดเทมเพลตไม่สำเร็จ / Could not load templates | uploader; `uploader_error_language_test.dart`, `uploader_caption_flow_english_test.dart` |
| 8 ซื้อ/Business/restore | ยกเลิกซื้อเป็น error และมีข้อความ SDK อังกฤษ | ยกเลิกปิดเงียบ; ข้อผิดพลาดร้านค้า เครือข่าย รอชำระ สินค้าไม่พร้อม ไม่อนุญาต และซื้อแล้ว มีคู่ภาษา โดยคงขั้นตอนยืนยันเดิม | `store_subscription_service.dart`, `paywall_screen.dart`; RevenueCat session/Business และ paywall billing/Business tests |
| 9 ลบบัญชี | unknown code/revocation หรือ timeout หลุดภาษาและรายละเอียด | รักษา known codes; unknown ใช้ลบบัญชีไม่สำเร็จ / Could not delete your account; network/status ใช้คำแนะนำกลาง บัญชียังอยู่เมื่อผิดพลาด | `postdee_shell.dart`; `postdee_shell_test.dart` |
| 10 รายละเอียดโพสต์ | เหตุผลล้มเหลวบางแบบเป็นอังกฤษใน UI ไทย | แปล 6 ข้อความสาธารณะรวม limit เปลี่ยนค่าได้; unknown ใช้ข้อความไทยทั่วไป ส่วนอังกฤษคง public server message | `post_detail_screen.dart`; `post_detail_error_language_test.dart` |
| 11 เข้าสู่ระบบ | Firebase setup แสดง Original error และรายละเอียด | ระบบเข้าสู่ระบบยังไม่พร้อม / Sign-in is not ready พร้อมรองรับข้อความเก่าและ Apple/Google ที่ขาด | bootstrap/auth localizer/shell; `firebase_bootstrap_test.dart`, `auth_setup_message_language_test.dart`, `login_bootstrap_failure_test.dart` |
| 12 Dot | ส่งต่อทีม/ครบจำนวนเป็นไทยเสมอ | คงข้อความไทยเดิม; ข้อความล่าสุดไม่มีอักษรไทยใช้ English handoff/limit; เลือกข้อความด้วย lastMessageId เพื่อกันเวลาเท่ากัน | `supportBot.ts`, `supportBot.test.ts` |
| 13 สิทธิ์รูปบน iPhone | มีแต่คำอธิบายอังกฤษ | เพิ่ม InfoPlist.strings ไทย/อังกฤษ อธิบายการเลือกวิดีโอเพื่อโพสต์ พร้อม register resource และภาษา th | `ios/Runner/{en,th}.lproj/InfoPlist.strings`, plist/project; `ios_photo_permission_localization_test.dart` |
| 14 หัวข้อแจ้งเตือนสำรอง | title ว่างถูกแทนด้วยไทยตั้งแต่รับ push | เก็บว่างไว้ แล้วแสดง การแจ้งเตือน / Notification ตาม UI; payload และสถานะอ่านไม่เปลี่ยน | gateway/notifications screen; `push_messaging_test.dart`, `notifications_message_copy_test.dart` |

## การตรวจสอบ

- Windows, workspace Flutter **3.44.1 / Dart 3.12.1**, API tests/build ใช้ Node **22.23.3**; Mobile ใช้ fake gateways/mock API และ entitlement fixtures ไม่ได้ต่อร้านค้าหรือบัญชีโซเชียลจริง
- `flutter pub get` ผ่าน โดยไม่มีการเปลี่ยน dependencies/lockfiles
- `flutter analyze --no-pub` ผ่าน: **No issues found**
- `flutter test --no-pub --concurrency=3 --reporter expanded` ผ่านทั้งชุด: **5,969 ผ่าน / 17 ข้าม**; บันทึก `apps/mobile/language-full-tests-final.log`
- `flutter test --no-pub --dart-define=ENABLE_FIREBASE_AUTH=true test/login_bootstrap_failure_test.dart` ผ่าน **4/4** เพิ่มจากชุด default ที่ข้ามตาม flag; เป็น failed-bootstrap จำลอง ไม่ได้เข้าสู่ระบบ Firebase จริง
- `flutter build bundle --debug --no-pub` ผ่าน สำหรับ Android debug bundle ค่าพัฒนา default (`API_BASE_URL=http://localhost:4000`, Firebase/RevenueCat ปิด); ไม่ใช่ APK Staging สำหรับติดตั้ง
- `npm.cmd run test -- --maxWorkers=2` ผ่านทั้งชุด: **4,211 ผ่าน / 82 ข้าม**, **219 test files ผ่าน / 16 ข้าม**; บันทึก `apps/api/language-api-tests-final.log` ไม่ได้เปิด opt-in database tests
- `npm.cmd run typecheck`, `npm.cmd run build`, `npm.cmd run prisma:validate` และ TypeScript check ของ `prisma/seed.ts`/`prisma.config.ts` ผ่าน
- Targeted Mobile รอบแรกผ่าน 194 tests; ชุด shell หลังแก้ test navigation ผ่าน 112 tests; full suite รอบสุดท้ายผ่านทั้งหมดตามด้านบน
- รอบเริ่มต้นมี Flutter asset collision จากการรันพร้อมกัน และ API timeout เมื่อใช้ Node 24/โหลดสูง แก้โดยรัน Flutter ตามลำดับ ใช้ Node ที่ pin และลด API workers; full suite รอบสุดท้ายไม่พบปัญหาเหล่านี้
- เทสต์ลบบัญชีใหม่รอบแรกกดปุ่มก่อน scroll นิ่ง และเทสต์เดิมสองกรณีคาดหวัง raw error; ปรับ test navigation และ expected copy ตามข้อกำหนดใหม่ แล้วตรวจครบอีกครั้ง ไม่ลดการตรวจว่าบัญชี/ข้อมูลยังอยู่เมื่อผิดพลาด
- ตรวจ diff เทียบ main: ไม่มีไฟล์ถูกลบ ไม่เปลี่ยน package/lockfile/schema/config/CI และไม่นำ generated Windows plugin changes จาก `pub get` เข้างาน
- ตรวจ fetch ก่อน build และก่อนส่งมอบ: main ยังเป็น `d9fbff90d18c7568c4dd58e4fb1628436880c044` และเป็น ancestor ของ HEAD

## การตรวจทานของ Claude (2026-11-12)

- Claude คัดลอกงานนี้ไปตรวจใน worktree แยกบน main `d9fbff90`: `flutter analyze` ไม่มีปัญหา, `flutter test` ผ่าน 5,969 / ข้าม 17, API ผ่าน 4,209 (2 ข้อใน `sentryFatal.test.ts` ตกเพราะเครื่องโหลดหนัก รันไฟล์เดี่ยวผ่าน 4/4) และ `npm run build` ผ่าน
- สถานการณ์จากการตรวจครั้งแรกหายแล้ว และตัวกันภาษาไม่ทับข้อความสำเร็จ/ข้อมูลของลิงก์ร้าน สถานะช่องทาง และ AI แคปชั่น
- พบหนึ่งจุดที่แย่ลง: `LINK_IN_BIO_INVALID_INPUT` (400) กลายเป็น "เผยแพร่หน้าโปรไฟล์ไม่สำเร็จ" ทั้งสองภาษา จึงเพิ่มข้อความแนะนำ "กรุณาตรวจชื่อร้าน ชื่อ URL และลิงก์ให้ถูกต้อง แล้วลองเผยแพร่อีกครั้ง" / "Check the store name, URL name and links, then try publishing again." พร้อมเทสต์ใน `link_in_bio_error_language_test.dart` (เดิมบน main ลูกค้าอังกฤษเห็นข้อความไทยจากเซิร์ฟเวอร์)
- ข้อสังเกตที่ไม่ได้แก้: ลายน้ำล้มเหลวไม่เก็บรายละเอียด FFmpeg ไว้ที่ใดเลย และข้อความตายตัวของ Dot เลือกภาษาจากข้อความล่าสุด คนไทยที่พิมพ์แค่ตัวเลขหรืออีโมจิจะได้ภาษาอังกฤษ

## ข้อจำกัดและขั้นต่อไป

- ไม่มี migration หรือการเปลี่ยน environment ที่ต้องทำสำหรับส่วนที่ 1–2
- ยังไม่ได้ทดสอบ dialog สิทธิ์รูปบน iPhone จริง, RevenueCat cancellation กับร้านค้าจริง หรือ FFmpeg failure บนอุปกรณ์จริง; tests ใช้ fake SDK/native method channel
- ไม่ได้ build iOS บน Mac หรือรัน GitHub iOS CI จาก branch นี้
- ยังไม่มี commit/push/merge/deploy และยังไม่เริ่มส่วนที่ 3
