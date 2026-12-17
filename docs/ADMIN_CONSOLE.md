# หน้าแอดมิน PostDee

รุ่นแรกอยู่ที่ `/admin` บน API เดิม มี 7 หน้า: ภาพรวม สมาชิก โพสต์
สิทธิ์ทดลอง ช่องทางที่เชื่อม รายงาน และประวัติผู้ดูแล รุ่น 26 ต.ค. 2026 เพิ่มหน้าที่ 8
“ประวัติการลบบัญชี” และปุ่มลบบัญชีตามคำขอ (ดูหัวข้อด้านล่าง) รุ่นปัจจุบันเพิ่ม “สถานะระบบ”
(ประกาศสถานะบริการ) และ “แชทช่วยเหลือ” รวมเป็น 10 หน้า
Since 2026-12-02 owners also see an 11th page, **ต้นทุนและกำไร** (cost and
profit, after **รายงาน** in the menu); viewers do not see it. See the section
"Cost and profit page" below.
Since 2026-12-03 there are three more read-only report pages:
**ตรวจสุขภาพระบบ** (system health) and **การเติบโต** (growth), right after
**ภาพรวม** in the menu, for owners and viewers; and **รายได้** (revenue), after
**ต้นทุนและกำไร**, for owners only.
See "System health page", "Growth page" and "Revenue page" below.
A later 2026-12-03 batch (built, not yet merged or deployed) adds two pages for
owners and viewers: **ค้นหาสมาชิกขั้นสูง** (advanced member search, right after
**สมาชิก**) and **ประวัติรวม** (one history of every administrator action, right
after **ประวัติผู้ดูแล**), plus a **บันทึกภายใน** (internal notes) section in
every member's details. Owners now see 16 pages and viewers 14. The menu
scrolls when it is taller than the window. See "Advanced member search page",
"Internal member notes" and "Unified history page" below.
Since 2026-12-04 owners and viewers also see **ความจุและการขาย** (capacity and
sales), right after **การเติบโต**: owners now see 17 pages and viewers 15. See
"Capacity and sales page" below.
ระบบปิดอยู่โดยค่าเริ่มต้น และไม่มีบัญชีใดได้รับสิทธิ์จาก source code นี้

## Support alerts (2026-10-29 candidate)

The support inbox adds a **รอทีมงานตอบ** badge beside **แชทช่วยเหลือ**. It
counts conversations in `WAITING_TEAM` across every filter/page, rather than
unread messages. Reading a conversation does not clear it; replying, closing
or Dot's existing status changes update the count. The badge refreshes on
login/resume, every 30 seconds while the tab is visible and after a successful
reply/close. It shows `99+` above 99. A failed read keeps the previous count
with a stale marker (`!` when no count is known); opening or refreshing the
inbox remains available. Badge reads do not replace an open reply draft.

A chat that starts waiting for the team (new, or answered/closed before) also
triggers one generic administrator push through the existing Firebase sender.
Follow-up messages while it already waits and duplicate retries do not send
another alert, and neither do messages the in-app bot will answer;
a handoff request without a new message changes the badge without another
push. Pushes contain no member identity or conversation text. Owners and
viewers are recipients, using their configured Firebase UIDs and registered
Mobile devices. To receive alerts with the admin web page closed:

1. Keep the existing `PUSH_SENDER=firebase` and messaging credentials working.
2. Sign into Mobile with an allowlisted owner/viewer identity from the same
   Firebase project and allow notifications so its device is registered.
3. Send a message from a separate test member, confirm the administrator's
   device receives the alert and the web badge updates, then reply/close and
   confirm the count follows the remaining waiting conversations.

Delivery is best effort; the waiting-conversation count is the work queue.
Tapping this push opens Mobile, so use the admin web support inbox to answer.
This does not request browser notification permission or add browser Web Push.
No new environment key, migration or Mobile build is required for the alert
capability. Actual device delivery, staging acceptance and production rollout
must be recorded separately; this candidate section does not certify them.

## สติกเกอร์ รูปภาพ และจุดกำลังพิมพ์ในแชทช่วยเหลือ (2026-12-03)

- **สติกเกอร์**: ลูกค้าส่งสติกเกอร์ “น้องดี” ของแอปได้ 8 แบบ (สวัสดี ขอบคุณ โอเค รอสักครู่
  มีปัญหา มีคำถาม ช่วยหน่อยนะ เย้) หน้าแชทแสดงเป็นรูปขนาด 96 px ไม่มีกรอบข้อความ
  ภาพมาจาก `/admin/stickers/<id>.svg` ซึ่งไม่ต้องล็อกอิน เพราะเป็นภาพของแอปเอง
  ไม่มีข้อมูลลูกค้า ทีมงานยังตอบได้เฉพาะข้อความ
- **รูปภาพ**: ลูกค้าส่งรูป JPEG, PNG หรือ WebP ได้ไม่เกิน 1 MB ต่อรูป และไม่เกิน 20 รูปต่อ 24 ชั่วโมง
  ไม่รับวิดีโอ แอปย่อรูปให้ด้านยาวไม่เกิน 1,600 px ก่อนส่ง และเซิร์ฟเวอร์ลบข้อมูลแฝงในไฟล์
  (ตำแหน่ง GPS รุ่นกล้อง เวลา) ก่อนเก็บ หน้าแชทโหลดรูปผ่าน
  `GET /admin/api/support/images/:imageId` ด้วยสิทธิ์ผู้ดูแลระบบ แล้วเก็บไว้ในแท็บเฉพาะตอนเปิดแชท
  ปิดแชทหรือออกจากระบบแล้วรูปถูกล้างจากหน้า ไม่มีลิงก์สาธารณะ
- **อายุรูป**: ระบบลบไฟล์รูปเมื่อครบ 30 วัน (ตรวจทุกชั่วโมง) ข้อความยังอยู่และแสดง
  “รูปหมดอายุแล้ว” ทั้งในแอปและหน้านี้ ถ้าลูกค้าลบบัญชี รูปทั้งหมดถูกลบทันทีพร้อมข้อมูลอื่น
  รูปแชทไม่ใช่ไฟล์อัปโหลดคลิป จึงไม่ถูกงานล้างไฟล์อัปโหลดที่ไม่ได้ใช้ลบก่อนกำหนด
- **จุดกำลังพิมพ์**: เมื่อลูกค้ากำลังพิมพ์ หน้าแชทแสดงจุดสามจุด “ลูกค้ากำลังพิมพ์” และเมื่อทีมงาน
  พิมพ์ในช่องตอบ แอปของลูกค้าแสดงจุดเช่นกัน จุดหายเองภายใน 8 วินาทีหลังหยุดพิมพ์ หรือทันทีที่ส่ง
- **การอัปเดต**: แชทที่เปิดอยู่ตรวจทุก 3 วินาทีผ่าน `POST /admin/api/support/thread-state`
  ซึ่งตอบสั้นๆ และโหลดทั้งบทสนทนาใหม่เฉพาะเมื่อมีข้อความใหม่หรือสถานะเปลี่ยน
  ใช้โควตา `/admin/api/*` ราว 20 ครั้งต่อนาทีต่อแชทที่เปิด (เพดาน 90 ครั้งต่อนาที)
- น้องดี (ผู้ช่วย AI ชื่อในโค้ดคือ Dot) ไม่เห็นรูป ระบบบอกน้องดีเพียงว่าลูกค้าส่งรูปมา และให้ทีมงานเป็นผู้ดู
- ตั้งแต่ 9 ธ.ค. 2026 หน้าแอดมินเรียกผู้ช่วยว่า "น้องดี" ตรงกับที่ลูกค้าเห็นในแอป (ภาษาอื่นเห็นเป็น "Dee") ทุกคำตอบของน้องดีเขียนบันทึก `Support bot trace` หนึ่งบรรทัดใน log ของเซิร์ฟเวอร์ (ผลการตอบ เวลา และโมเดลที่ใช้ ไม่มีข้อความลูกค้า) ดูรูปแบบใน `API.md`

ใช้ migration `20261203130000_support_chat_media` (เพิ่มคอลัมน์และตาราง `SupportImage`
แบบเพิ่มอย่างเดียว) ไม่มี environment variable ใหม่ รูปใช้ที่เก็บไฟล์เดียวกับคลิป
แอปรุ่นเก่ายังอ่านแชทได้ตามเดิม ทีมงานส่งได้เฉพาะข้อความ จึงมีแค่สติกเกอร์หรือรูปที่ลูกค้าส่งจาก
แอปรุ่นใหม่เท่านั้นที่แอปรุ่นเก่าจะเห็นเป็นกรอบข้อความว่าง

## Earlier release records

รุ่นรายงานการใช้งาน `fc457b2` รวมเข้า main, push และ Live บน Staging แล้ว
เวลา 13:10:11 น. ประเทศไทย วันที่ 18 ต.ค. 2026 (`dep-dba64iqjnfac73egt8i0`)
CI API/Flutter `39102818467`, health/readiness และไฟล์หน้าเว็บตรงกับ source ผ่าน
โหลดหน้าใหม่และล็อกอิน Google เจ้าของสำเร็จบนรุ่นนี้ รายงานทุกบัญชีแสดง 3 บัญชี
แคปชัน AI 8 ครั้ง, ตัดต่อ 0 นาที, หน่วยโควตา 4 และผลส่งที่บันทึก 4
(เผยแพร่ 1, ร่าง 2, ล้มเหลว 1, รอส่ง 0) ยอดตารางรวมตรงกับยอดสรุปในรอบตรวจ
หมวดทดลองล่าสุดเป็นศูนย์และปุ่ม CSV ปิดตามข้อมูล ยังไม่มีการให้สิทธิ์ทดลองหรือแก้ข้อมูลลูกค้า
เปิดตรวจครบ 7 หน้าและกดรีเฟรชด้วยมือผ่าน การกด CSV บนรายงานที่มีข้อมูลแสดงกำลังทำงาน
แล้วกลับปกติโดยไม่มีข้อผิดพลาด แต่ยังไม่ได้ยืนยันไฟล์ที่ Chrome บันทึก จึงไม่อ้างว่าส่งออกไฟล์จริงครบขั้นตอน
เห็นเวลาอัปเดตอัตโนมัติเปลี่ยนจาก 13:13 เป็น 13:14 โดยไม่กดรีเฟรชเอง
รายละเอียดเจ้าของแสดงโควตา 4 หน่วย/แคปชัน 8 ครั้ง/ตัดต่อ 0 นาทีตรงกับแถวรายงาน และแสดงป้ายพักรีเฟรชขณะเปิดรายละเอียด
ไม่ต้องติดตั้ง Mobile หรือเพิ่ม migration/flag สำหรับรุ่นนี้ รายละเอียดอยู่ใน
[บันทึกส่งมอบ](superpowers/plans/2026-10-18-admin-usage-accuracy.md)

ประวัติรุ่นก่อนหน้า 18 ต.ค. 2026: รุ่น `50fba5e` อยู่บน Staging เวลา 12:32 น.
(`dep-dba5im61egvs739eoteg`) พร้อม migrations เดิม, credential Firebase แบบอ่านอย่างเดียว
และเปิด flag แอดมิน/สิทธิ์ทดลองแล้ว เข้าได้ที่
https://postdee-api-staging.onrender.com/admin โดย health/readiness และไฟล์หน้าเว็บตอบ 200
ส่วน API ข้อมูลตอบ 401 เมื่อยังไม่ล็อกอิน ปุ่ม Google เปิดหน้าเลือกบัญชีได้แล้วหลังแก้ CSP
เจ้าของล็อกอินผ่าน Google สำเร็จแล้ว และตรวจการดูข้อมูลจริงครบทั้ง 7 หน้า:
สมาชิก 3 บัญชี โพสต์ 10 รายการ ช่องทาง 3 รายการ ส่วนสิทธิ์ทดลอง/รายงาน/ประวัติยังเป็นศูนย์
ค้นหา ตัวกรองโพสต์ และฟอร์มทบทวน/ยกเลิกทำงานได้ ตรวจเมนู/ภาพรวม/ฟอร์มที่ความกว้าง 390px แล้ว
ยังไม่ให้สิทธิ์ทดลองแก่สมาชิก และยังไม่ยืนยันการบันทึก/ต่อเวลา/ยกเลิกจริง, CSV ที่มีข้อมูล,
การปฏิเสธบัญชีทั่วไปแบบสด หรือการรับสิทธิ์ทดลองใน Mobile

รุ่นปรับ UX ก่อนหน้า: เปลี่ยนสถานะเป็นภาษาไทย แยกส่งเป็นร่างกับเผยแพร่แล้ว
เปิดข้อมูลสมาชิกก่อนกดให้สิทธิ์ และเพิ่มคำอธิบายเมื่อยังไม่มีข้อมูล/ยังดาวน์โหลด CSV ไม่ได้
ตรวจด้วยข้อมูลจำลองทั้งเจ้าของและผู้ดู รวมให้สิทธิ์/ต่อเวลา/ยกเลิก และจอ 390px แล้ว
รุ่นนี้ push เข้า main และ deploy แล้ว CI `39100690775` ผ่านทั้ง API และ Flutter
หลัง deploy ตรวจ health/readiness, ไฟล์ JS/CSS ตรงกับ commit และดูภาพรวม/ผลแต่ละช่องทาง
ผ่าน session เจ้าของเดิมแล้ว การล็อกอินใหม่เพื่อเปิดหน้าสมาชิก/หน้าว่างรุ่นใหม่บน Staging
ยังไม่ได้ยืนยันในรอบนี้ หากเปิดหน้าเก่าค้างไว้ให้รีเฟรชแล้วเข้าสู่ระบบอีกครั้ง

## วิธีใช้

1. เข้าด้วย Google ของโครงการ Firebase เดียวกับแอป บัญชีต้องมี UID อยู่ในรายการผู้ดูแลที่เซิร์ฟเวอร์
2. ค้นหาสมาชิกด้วยชื่อหรืออีเมล เปิดรายละเอียดเพื่อตรวจบัญชี แพ็กเกจที่ซื้อ
   โพสต์/ช่องทาง และการใช้โควตาเดือนปัจจุบัน (เดือน UTC เช่นเดียวกับแอป)
3. ในรุ่นปรับ UX เจ้าของกด “ให้สิทธิ์ทดลอง” จากข้อมูลสมาชิกก่อน จึงเลือก Starter/Pro/Business
   และ 7/14/30 วัน ใส่เหตุผล แล้วตรวจอีเมลกับรายการก่อนยืนยัน
   บัญชีที่มีทดลองอยู่ใช้ “ต่อเวลา” หรือ “ยกเลิกสิทธิ์ทดลอง”; ต่อเวลาได้ไม่เกิน 90 วันล่วงหน้า
4. ประวัติแสดงผู้ทำ เหตุผล และสิทธิ์ก่อน/หลัง รายการล่าสุดอยู่ก่อน
   หากเครือข่ายขาด ให้ใช้ “ตรวจผลคำขอเดิม” ซึ่งใช้หมายเลขคำขอเดิม หรือตรวจประวัติ
5. ผู้ดูดูข้อมูลและส่งออกรายงานได้ แต่เปลี่ยนสิทธิ์ไม่ได้ ส่วนแชทช่วยเหลือ
   ผู้ดูและเจ้าของตอบกลับ ปิดเรื่อง และเปิด/ปิดน้องดีรายแชทได้ตามสิทธิ์เดิม
   ส่วนสวิตช์น้องดีสำหรับลูกค้าทุกคน (การ์ด “น้องดี ผู้ช่วย AI” บนหน้าแชทช่วยเหลือ) กดได้เฉพาะเจ้าของ
   และแสดงปุ่มเมื่อเซิร์ฟเวอร์ตั้ง `SUPPORT_BOT_PROVIDER` แล้วเท่านั้น (ค่าเริ่มต้น `off`)
   ก่อนเปิด ระบบถามยืนยันเพราะข้อความแชทของลูกค้าจะถูกส่งให้ AI ที่เซิร์ฟเวอร์ตั้งไว้ประมวลผล
   (การ์ดบอกชื่อ: `gemini` = Gemini ของ Google, `openai` = OpenAI) การ์ดยังบอกด้วยว่าแชทในแอป
   เปิดเฉพาะแพ็กเกจที่ชำระเงิน (ตั้งแต่ 9 ธ.ค. 2026): สมาชิกแพ็กเกจฟรีอ่านแชทเดิมได้แต่ส่งข้อความใหม่ไม่ได้
   แอปให้ส่งอีเมลถึง `postdee.support@gmail.com` แทน ทีมงานยังตอบแชทของสมาชิกทุกคนได้ตามเดิม

## ประกาศสถานะบริการ (หน้า “สถานะระบบ”)

ใช้เมื่อแอปหรือบางช่องทางมีปัญหา เพื่อแจ้งลูกค้าทุกคนพร้อมกัน ประกาศที่ยังเปิดอยู่แสดงเป็นแถบแจ้ง
บนหน้าแรกของแอปเมื่อลูกค้าเปิดหรือรีเฟรชหน้าแรก (อ่านจาก `GET /support/status` ซึ่งไม่ต้องล็อกอิน
เพื่อให้ยังเห็นได้แม้ระบบเข้าสู่ระบบมีปัญหา) และน้องดีใช้ประกาศเหล่านี้ตอบลูกค้าเมื่อเปิดน้องดีอยู่

1. เปิดเมนู **สถานะระบบ** แล้วกด **สร้างประกาศใหม่** (เฉพาะเจ้าของ ผู้ดูดูได้อย่างเดียว)
2. ใส่หัวข้อบรรทัดเดียว 3–80 ตัวอักษร และข้อความถึงลูกค้า 3–500 ตัวอักษร
   เช่น เกิดอะไรขึ้น กระทบอะไร และลูกค้าควรทำอย่างไร ห้ามใส่อีเมล ชื่อ หรือข้อมูลของลูกค้า
3. เลือกสถานะ (กำลังตรวจสอบ / พบสาเหตุ · กำลังแก้ไข / แก้แล้ว · กำลังติดตามผล)
   และช่องทางที่กระทบ (TikTok, YouTube Shorts, Instagram Reels, Facebook Reels) ไม่เลือกเลย = ทั้งแอป
4. กด **ตรวจสอบก่อนบันทึก** ดูตัวอย่างที่ลูกค้าจะเห็น แล้วกด **ประกาศถึงลูกค้า**
5. เมื่อสถานการณ์เปลี่ยน กด **แก้ไข** ที่ประกาศเดิมเพื่อเปลี่ยนข้อความหรือสถานะ
   เมื่อแก้เสร็จแล้วกด **ปิดประกาศ** แถบแจ้งจะหายจากแอป และแก้ประกาศนั้นอีกไม่ได้
   หากปัญหากลับมาให้สร้างประกาศใหม่

ข้อจำกัด: เปิดพร้อมกันได้ไม่เกิน 5 ประกาศ หากผู้ดูแลอีกคนแก้ประกาศเดียวกันก่อน ระบบจะให้โหลดข้อมูลล่าสุดก่อน
หากบันทึกแล้วไม่แน่ใจว่าสำเร็จ กดบันทึกอีกครั้งได้ ระบบไม่สร้างประกาศซ้ำ
ถ้าตั้ง `SENTRY_SIGNALS_TOKEN` ไว้ หน้านี้แสดง “สัญญาณอัตโนมัติจาก Sentry” (ชื่อส่วนที่มีข้อผิดพลาดล่าสุด)
และเจ้าของกด **สร้างประกาศจากสัญญาณนี้** เพื่อเริ่มร่างประกาศได้ ระบบไม่ประกาศเองอัตโนมัติ
ต้องใช้ migration `20261028010000_service_incidents`

ตั้งแต่ 8 ธ.ค. 2026 ฟอร์มประกาศมีส่วน **ภาษาอังกฤษ (ไม่บังคับ)** ใส่หัวข้อและข้อความภาษาอังกฤษคู่กัน (ต้องใส่ทั้งสองช่องหรือเว้นทั้งสองช่อง) ลูกค้าที่ใช้แอปภาษาไทยเห็นข้อความภาษาไทย ลูกค้าภาษาอื่นเห็นภาษาอังกฤษ ถ้าไม่ใส่ภาษาอังกฤษ ทุกคนเห็นภาษาไทยเหมือนเดิม และหน้าตรวจทานจะบอกไว้ การแก้ประกาศโดยเว้นภาษาอังกฤษจะลบภาษาอังกฤษเดิมออก ตารางประกาศแสดงภาษาอังกฤษใต้ภาษาไทย ต้องใช้ migration `20261208103000_service_incident_english`

## ลบบัญชีตามคำขอของสมาชิก (เพิ่ม 26 ต.ค. 2026)

ใช้เมื่อสมาชิกขอลบบัญชีทางอีเมล `postdee.support@gmail.com` จากหน้า `/account-deletion`
โดยไม่ได้ลบเองในแอป

1. ตรวจว่าคำขอมาจากเจ้าของบัญชีจริง: ตอบกลับไปที่อีเมลที่ใช้สมัคร หรือยืนยันเบอร์โทร
   ก่อนทำรายการ ห้ามลบจากคำขอที่ยืนยันตัวตนไม่ได้
2. เข้าสู่ระบบใหม่ (ต้องไม่เกิน 15 นาที) ค้นหาสมาชิก เปิดข้อมูลสมาชิก แล้วกด **ลบบัญชีนี้**
3. พิมพ์อีเมลของสมาชิกให้ตรง (สมาชิกที่ไม่มีอีเมลให้พิมพ์รหัสบัญชี UID) และใส่เหตุผล
   เช่น “คำขอทางอีเมลวันที่ 26 ต.ค.” ห้ามใส่อีเมลหรือชื่อลูกค้าในเหตุผล
4. กด **ตรวจสอบก่อนลบ** แล้ว **ลบบัญชีถาวร** ระบบใช้ขั้นตอนเดียวกับปุ่มลบในแอปทุกขั้น:
   หยุดงานค้าง ยกเลิกโพสต์ที่รอส่ง ถอดการเชื่อมต่อและลบโปรไฟล์ PostPeer ลบวิดีโอ
   ลบข้อมูลในฐานข้อมูล และลบการเข้าสู่ระบบ Firebase เป็นลำดับสุดท้าย
5. หากขึ้นข้อผิดพลาด ให้กด **ลองอีกครั้งด้วยคำขอเดิม** ระบบจะทำต่อจากเดิมแม้ข้อมูลสมาชิก
   บางส่วนถูกลบไปแล้ว ดูสถานะได้ที่เมนู **ประวัติการลบบัญชี** (ค้นหาด้วย UID)
6. ตอบอีเมลแจ้งสมาชิกว่าลบแล้ว ภายใน 30 วันตามที่หน้า `/account-deletion` ระบุ
   และเตือนให้ยกเลิกแพ็กเกจใน Google Play / App Store เอง (การลบไม่ยกเลิกสมาชิก)

ข้อจำกัด: เฉพาะเจ้าของระบบ ลบบัญชีผู้ดูแลระบบ (รวมถึงตัวเอง) ไม่ได้ และใช้สวิตช์เดียวกับ
การลบในแอป ขณะ `FIREBASE_AUTH_DELETE_ENABLED=false` ระบบตอบว่าการลบยังปิดอยู่
และไม่ลบข้อมูลใด ประวัติการลบเก็บ UID ผู้ดำเนินการ UID สมาชิก เหตุผล เวลา และผลล่าสุด
โดยไม่เก็บอีเมลหรือชื่อสมาชิก และไม่ถูกลบตามบัญชีที่ถูกลบ แต่รายการที่ลบเสร็จแล้วจะหายจากประวัติ
โดยอัตโนมัติเมื่อเสร็จมานานกว่า 1,092 วัน (ประมาณ 3 ปี ตามนโยบายความเป็นส่วนตัว หัวข้อ 8)
API ตรวจทุก 12 ชั่วโมงแม้จะปิดหน้าแอดมินไว้ รายการที่ยังไม่เสร็จไม่ถูกลบ ค้นหา UID ของการลบที่เก่ากว่านั้นจึงไม่พบ
ต้องใช้ migration `20261026010000_admin_account_deletions` ก่อน deploy API รุ่นนี้

## ปิดหน้าร้านที่ถูกแจ้ง (เพิ่ม 16 พ.ย. 2026)

ทุกหน้าร้านสาธารณะ (`/p/<ชื่อหน้าร้าน>`) มีลิงก์ “แจ้งเนื้อหาไม่เหมาะสม” ที่ท้ายหน้า
กดแล้วเปิดอีเมลถึง `postdee.support@gmail.com` พร้อมชื่อหน้าร้านในหัวเรื่อง
Apple ข้อ 1.2 กำหนดให้ตรวจและจัดการเรื่องที่ถูกแจ้งอย่างรวดเร็ว

1. เปิดหน้าร้านที่ถูกแจ้งดูก่อนว่าผิดกติกาจริง (ลามก รุนแรง สร้างความเกลียดชัง หลอกลวง
   หรือลิงก์ผิดกฎหมาย ตามข้อกำหนดการใช้งาน)
2. ในหน้า **ภาพรวม** ใช้กล่อง **ปิดหน้าร้านที่ถูกแจ้ง** วางลิงก์หน้าร้าน (แบบ `/p/` หรือลิงก์สั้น
   `postdee.link`) หรือชื่อหน้าร้าน
   ใส่เหตุผล 3–300 ตัวอักษร (ห้ามใส่อีเมล) แล้วกด **ปิดหน้าร้าน** และยืนยัน
3. หน้าร้านหายจากเว็บทันที ข้อมูลหน้าร้านของสมาชิกยังอยู่ สมาชิกแก้ไขแล้วเผยแพร่ใหม่ได้
   หากเผยแพร่เนื้อหาผิดกติกาซ้ำ ให้ปิดอีกครั้ง และพิจารณาลบบัญชีตามข้อกำหนด
4. ตอบอีเมลผู้แจ้งว่าจัดการแล้ว

ข้อจำกัด: เฉพาะเจ้าของระบบ ผู้ดูแลแบบดูข้อมูลจะไม่เห็นกล่องนี้ ระบบบันทึก
`Store page takedown` ใน log ของ API พร้อม UID ผู้ดำเนินการ UID สมาชิก ชื่อหน้าร้าน
และเหตุผล
Each takedown also appears on the **ประวัติรวม** page (category **ปิดหน้าร้าน**)
with the page name and reason. Takedowns made before that page existed were
only in the API log and are not shown there.

สิทธิ์ทดลองใช้วันเริ่ม/หมดอายุของ PostDee แยกจากใบเสร็จ RevenueCat
ใช้แพ็กเกจที่สูงกว่าระหว่างสิทธิ์ซื้อที่ยังมีผลกับสิทธิ์ทดลอง ไม่รีเซ็ตโควตาที่ใช้ไปแล้ว
ไม่เรียกเก็บเงินหรือต่ออายุอัตโนมัติ และไม่ลดแพ็กเกจที่ซื้อไว้เมื่อหมดทดลองหรือยกเลิก
แพ็กเกจที่แสดงในแอปอัปเดตเมื่อโหลดข้อมูลสมาชิกใหม่ ไม่ใช่การ push เปลี่ยนหน้าจอทันที

หน้าโพสต์/ช่องทางเป็นการตรวจข้อมูล ไม่ส่งซ้ำ ไม่ลบ ไม่เชื่อม OAuth แทนลูกค้า
สถานะช่องทางเป็นข้อมูลที่บันทึก ไม่ใช่ผลตรวจสิทธิ์เผยแพร่แบบสด
สาเหตุโพสต์ใช้ข้อความที่ระบบยืนยันได้เท่านั้น ไม่เปิดข้อความดิบของผู้ให้บริการ
“ส่งถึงช่องทางแล้ว” รวมการส่งร่างด้วย โดยผล TikTok Inbox จะระบุว่ายังไม่เผยแพร่
ผลส่วนตัว/ไม่แสดงในรายการแสดงแยกกัน หากข้อมูลเก่าไม่มีรูปแบบการเผยแพร่จะบอกว่ายังไม่มีข้อมูล
ข้อความเหล่านี้เป็นผลที่บันทึก ไม่ยืนยันการมองเห็นล่าสุดบนแพลตฟอร์ม

เมื่อไม่มีรายการ หน้า “สิทธิ์ทดลอง” อธิบายการเริ่มจากหน้าสมาชิก
รายงานรุ่นใหม่แสดงทุกบัญชีได้แม้ยังไม่มีสิทธิ์ทดลอง ส่วนหน้า “ประวัติผู้ดูแล”
อธิบายว่าจะมีข้อมูลหลังยืนยันเปลี่ยนสิทธิ์ หากค้นหาแล้วไม่พบจะมีปุ่มล้างคำค้น/ตัวกรองแยกต่างหาก

## รายงาน

- รุ่น `fc457b2` บน Staging: รายงานเริ่มที่ **ทุกบัญชี** รวมฟรี/ไม่มีทดลอง
  เลือก “ทดลองล่าสุด” ได้ต่างหาก และเลือกช่วงวันที่ UTC ได้ หน้าเว็บเริ่มที่เดือน UTC ปัจจุบัน
- ยอดสรุปรวมทุกบัญชีที่ตรงคำค้น ไม่ได้จำกัดแค่ 50 บัญชีที่โหลดในตาราง
  ส่วนตารางและ CSV ยังแยกหน้าละไม่เกิน 50 บัญชี
- หมวดทดลองใช้ช่วงทดลอง **ล่าสุด** ของแต่ละบัญชีตัดกับช่วงวันที่เลือก ช่วงเก่าดูในประวัติ
- นับแคปชัน AI, นาทีตัดต่อ และผลส่งที่บันทึกระหว่างเริ่มทดลองถึงเวลาปัจจุบัน/หมดอายุ/ยกเลิก
  รวมการใช้ทั้งบัญชีแม้มีแพ็กเกจซื้อทับซ้อนอยู่ จึงไม่ใช่การแยกต้นทุนที่เกิดจากทดลองล้วน ๆ
- `postUnits` ในรายงานคือจำนวนผลส่งต่อช่องทางที่บันทึกไว้ ไม่ใช่ใบเรียกเก็บของ PostPeer
  แยกเป็นเผยแพร่สาธารณะ/ร่าง/ส่งสำเร็จรูปแบบอื่น/ล้มเหลว/รอส่ง
  ใช้สถานะปัจจุบันของรายการที่สร้างในช่วงวันที่ ไม่ใช่จำนวนครั้งที่สถานะเปลี่ยนระหว่างช่วงนั้น
- `quotaPostUnits` และหน่วยโพสต์ในรายละเอียดสมาชิก (`quotaPostUnits` และชื่อเดิม `postUnits`)
  นับตามกติกาโควตาของแอป คือรวมช่องทางที่เลือกของโพสต์ที่สร้างในช่วงนั้น จึงรวมรายการรอส่ง/ไม่สำเร็จได้
  แต่ไม่รวมหน่วยที่คืนให้ลูกค้าแล้วเพราะโพสต์ไม่ได้ส่งถึงแพลตฟอร์ม (โหมด PostProxy, `Post.refundedPlatforms`)
  นับช่องทางที่คืนช่องละครั้ง เฉพาะช่องทางที่ยังอยู่ในโพสต์ และไม่ติดลบต่อโพสต์ (กติกาเดียวกับ `postUsage.ts`)
  ไม่หักหน่วยเสริม (add-on) ออก เพราะตัวเลขนี้คือหน่วยช่องทางที่ใช้จริง ไม่ว่าจ่ายด้วยโควตารายเดือนหรือหน่วยเสริม
- `refundedPostUnits` (เพิ่ม 2026-11-23) คือจำนวนหน่วยที่คืนตามกติกาข้างบน ของโพสต์ในช่วงเดียวกัน
  มีในแถวรายงาน ยอดสรุป รายละเอียดสมาชิก และ CSV หน้าเว็บแสดงเป็น “คืนหน่วย (ไม่ได้ส่งถึงแพลตฟอร์ม)”
  ถัดจากหน่วยช่องทางที่เลือก ส่วนรายละเอียดสมาชิกแสดงเฉพาะเมื่อมากกว่า 0
  แคปชันและนาทีตัดต่อรวมรายการใช้หรือจองโควตา ไม่ได้ยืนยันว่าทำงานสำเร็จทุกครั้ง
- หน้ารายงานและรายละเอียดสมาชิกยังแสดงช่อง “AI ตัดต่อ (นาที)” แต่ AI ตัดต่อวิดีโอยกเลิกแล้ว
  (ดูตาราง Retired Features ใน `AGENTS.md`) ตัวเลขนี้จึงเป็นประวัติการใช้เดิมเท่านั้น และจะไม่เพิ่มอีก เพราะโค้ดตัดต่อและสวิตช์ย้อนกลับถูกลบแล้วเมื่อ 29 พ.ย. 2026
- ไม่ใส่ต้นทุนเป็นศูนย์เมื่อยังไม่มีอัตรา ต้องกำหนด `ADMIN_COST_RATES_JSON` จึงจะคำนวณ USD ประมาณการ
  ไม่รวมค่าคงที่ Storage/Auth/ฐานข้อมูล/ภาษี และไม่ใช่ใบแจ้งหนี้
- แพ็กเกจที่ซื้อปัจจุบันไม่ใช้กล่าวอ้างว่าเป็นยอดเปลี่ยนจากทดลองเป็นลูกค้าเสียเงิน
- CSV ส่งออกครั้งละหน้ารายงาน (ไม่เกิน 50 บัญชี) พร้อมป้องกันสูตรสเปรดชีตจากข้อความที่นำเข้า
  อ่านข้อมูลล่าสุดอีกครั้งตามตัวกรองของหน้าที่โหลดสำเร็จ จึงอาจได้ยอดใหม่กว่าที่เห็นในตาราง

## Cost and profit page (ต้นทุนและกำไร, added 2026-12-02)

An estimate of what PostDee costs to run in one month, what members bring in,
and the profit or loss. Every figure is an estimate from recorded usage and the
amounts an owner typed; it is not an invoice.

**Who can see it.** Owners only. Viewers get no menu entry, and the API answers
them `403 ADMIN_OWNER_REQUIRED` (`POST /admin/api/costs/report` and
`/costs/settings`; contract in `API.md`, "Admin Console"). Saving needs no
recent sign-in.

**What it shows.** Pick the month at the top: the current UTC month (up to now)
or one of the five before it, never before 2026-01. Then:

- Warnings first: a notice while the settings are still the built-in starting
  values (nobody has saved yet), and a list of costs not counted because no
  amount was entered.
- Headline cards: total monthly cost (with the USD equivalent), estimated net
  revenue, estimated profit (shown as a loss in red when negative), cost per
  member, per active member and per paying member, and the break-even point
  (how many paying members are needed, against how many there are now).
- Posting provider of paying members (PostProxy): account sets (groups) used
  against the number included in the base fee, a bar, the average cost per set,
  a warning when the sets are near or over the included number with the extra
  charge, and the month's successful posts of free and of paying members.
- Per plan (Basic, Starter, Pro, Business): members, members active in the
  month, usage cost per member, net revenue per member, and contribution
  (revenue minus usage cost, before fixed costs) per member and in total.
- Cost lines: the provider base fee, extra sets above the included number when
  there are any, and every line the owner entered, each with its amount, how it
  is split, the units used in the month and the average cost per unit. A usage
  line with no units in the month is marked as counted as a fixed cost.
- The 20 members with the highest usage cost, with plan, sets, AI credits,
  successful posts, upload GB, usage cost, net revenue and the difference. The
  red "ขาดทุน" flag is shown only for paying members (a free member has no
  revenue, so their negative figure is shown without a flag); the count above
  the table is the paying members who cost more than they pay. Tapping a member
  opens the usual member details.
- Five fixed notes on the limits of the estimate.

**How an owner uses it.**

1. Press **ตั้งค่าต้นทุน**. Auto refresh pauses while the editor is open.
2. Copy the month's bill totals into the fields: the exchange rate (baht per
   USD), store fee %, VAT %, the Thai reference price of each paid plan, the
   posting provider's base fee, included sets and price per extra set, and the
   cost lines. Each cost line has a name, a monthly amount, USD or baht, and how
   it is split among members. Up to 20 lines; add or remove lines as needed.
   Amounts may be pasted as written on a bill (`1,234.50`, `$49`).
3. Leave an amount blank if it is not known yet. A blank amount is reported as
   "not entered" and is never counted as zero.
4. Press **ตรวจสอบก่อนบันทึก**, check the summary, then **บันทึก**. If another
   window saved first, the page says so; close the editor to load the latest
   values and edit again.

**How the numbers are worked out.**

- USD amounts are converted to baht with the saved exchange rate.
- Fixed costs: the posting provider's base fee and every line split as
  "ค่าคงที่ ไม่ขึ้นกับการใช้" (FIXED). They are not charged to any member.
- Usage costs are split among members in proportion to their use in the month,
  by one of four bases: AI caption credits used, successful posts of free
  members (deliveries whose post did not go through PostProxy), bytes uploaded
  (completed uploads), or replies written by the AI support helper. Extra
  provider sets above the included number are split by each member's connected
  sets. Successful posts of paying members (through PostProxy) are counted and
  shown only; the paying members' provider cost is the base fee plus extra
  sets.
- Revenue per member: the purchased plan's Thai reference price plus the
  reference price of any extra account sets bought, with VAT taken out and the
  store fee taken off. Basic brings no plan revenue.
- Break-even: the fixed costs plus the usage cost of free members, divided by
  the average contribution of a paying member, rounded up. With no paying
  members, or when a paying member costs more on average than they bring in, the
  page says there is no break-even point yet.

**Limits.**

- Estimates, not invoices. SMS verification, taxes and any cost not entered are
  not included.
- The plan and the connected sets (and extra sets bought) are today's state,
  even when a past month is shown.
- The saved settings apply to every month viewed, past months included.
- A member on an admin trial counts by the plan they purchased, so a trial
  brings no revenue.
- No per-token AI usage is recorded yet, so AI cost is split by caption credits.
- Revenue uses Thailand reference prices; prices in other countries may differ.
- The report reads one row per member in one query. That is fine at the current
  size; revisit it before the member count reaches tens of thousands.

**Storage.** The settings are one row in `AdminCostSetting` (migration
`20261202120000_admin_cost_settings`, additive; holds no member data). Each
save raises its version, so two owners saving at once cannot overwrite each
other. The API log records who saved and the version, never the amounts. No
environment variable is needed: `ADMIN_COST_RATES_JSON` still feeds only the
Reports page's estimated USD column, and this page does not read it.

## Revenue page (รายได้, added 2026-12-03)

An estimate of the monthly revenue from the plans in force right now, with
renewals coming up, plans that ended recently, extra account sets and how admin
trials turn into purchases. Every baht figure is the number of members times a
Thailand reference price; it is not what Google Play or the App Store paid out.
The real payouts are in the app stores' dashboards.

**Who can see it.** Owners only, after **ต้นทุนและกำไร** in the menu. Viewers
get no menu entry, and the API answers them `403 ADMIN_OWNER_REQUIRED`
(`POST /admin/api/revenue/report`; contract in `API.md`, "Admin Console"). The
page only reads; it has no settings of its own.

**Prices come from the cost page.** The plan prices, VAT %, store fee % and the
exchange rate are the ones saved on **ต้นทุนและกำไร**, so the two pages always
agree. While nobody has saved them yet, the page shows the notice
"ยังใช้ราคาและอัตราเริ่มต้น ตั้งค่าจริงได้ที่หน้า "ต้นทุนและกำไร"" and uses the
starting values.

**What it shows.**

- Four headline cards: estimated monthly revenue after VAT and the store fee
  (with the USD equivalent and the amount before deductions under it), paying
  members (with their share of all members), average monthly revenue per paying
  member after deductions, and **ถ้าคงที่แบบนี้ทั้งปี** (the monthly figure
  times 12: a run rate, not a sales forecast).
- **รายได้ตามแพ็กเกจ**: Starter, Pro and Business with paying members, the
  reference price (monthly, Thailand, VAT included), revenue before and after
  deductions, and each plan's share of the plan revenue, with a total row.
- **ชุดบัญชีเสริม**: members who bought extra account sets and how many sets in
  total, their monthly revenue before and after deductions, members with a
  billing problem (not counted as revenue), members who turned renewal off, and
  members whose bought sets stopped in the last 30 days.
- **รอบบิลที่จะถึง**: paying members whose current paid period ends within 7
  and within 30 days, with the revenue before deductions, and a list of up to
  20 members due within 7 days (earliest first).
- **แพ็กเกจที่สิ้นสุดใน 30 วันที่ผ่านมา และยังไม่กลับมาจ่าย**: members whose
  purchased Starter, Pro or Business plan ended in the last 30 days and who do
  not have a plan in force now, the monthly revenue before deductions that went
  with them, and a list of up to 20 of them (latest end first).
- **สิทธิ์ทดลอง**: members on an admin trial now (by trial plan) and how many of
  them also have a plan they bought; members whose latest trial ended in the
  last 30 days, and ever, with how many of them pay now and that share.
- Six fixed notes on the limits of the estimate.

Tapping a member in either list opens the usual member details.

**Counting rules.**

- A paying member has a purchased plan (not Basic) whose subscription is active
  and whose period has not ended. An admin trial never counts as revenue.
- Extra account sets count when the subscription is active and its period has
  not ended; sets with a billing problem are not revenue yet.
- "Due" means the end of the current paid period. The page cannot tell whether
  the member turned auto-renewal off for the plan.
- A trial "converted" when the member's latest trial has ended and the member
  has a purchased plan in force now.

**Limits.**

- Yearly plans, purchases in other countries and test purchases are not told
  apart yet, so every plan counts at its Thai monthly reference price.
- Only the current state is shown; there is no month picker and no history.
- No database change, migration or environment variable is needed.

## System health page (ตรวจสุขภาพระบบ, added 2026-12-03)

One place that says in plain Thai whether anything in PostDee is stuck or
failing right now. It reads only what PostDee has recorded in its own database;
it does not call any outside provider live. The name is
**ตรวจสุขภาพระบบ** on purpose: **สถานะระบบ** is the page for the service
notices customers see.

**Who can see it.** Owners and viewers, right after **ภาพรวม** in the menu
(`POST /admin/api/health/report`). The page only reads.

**What it shows.**

- A headline: "ทุกอย่างปกติ", or how many checks are at **มีปัญหา** (problem)
  and how many at **ควรดู** (worth a look).
- **รายการตรวจ**: ten checks as cards, problems first, then worth a look, then
  normal (**ปกติ**). Each card has the level, a short value, a sentence on what
  it means and what to do, and for most checks a **ดูรายการ** list of up to 10
  rows (oldest first, open when the check is not normal). A row with a member
  has a button that opens the member details.
- **ผลการส่งตามช่องทาง**: published and failed final results and the success %
  over 24 hours and 7 days, for all channels together (**ทุกช่องทาง**) and for
  each channel that had a result in the last 7 days. Deliveries sent as drafts
  count as published. Reminder rows (reminder channels: the member posts by
  hand and answers PostDee) are not deliveries and are left out (2026-12-18).
- **สาเหตุที่ส่งไม่สำเร็จบ่อยที่สุดใน 24 ชั่วโมง**: the five most common
  failure reasons, in the same wording as the Posts page (never the provider's
  raw message). A member's "not posted" answer or an expired reminder is not
  counted (2026-12-18). When there were more
  than 500 failures, the page says "นับจาก 500 รายการล่าสุด".
- **ข้อมูลอื่น**: account groups the system warned about or removed in the last
  7 days, the latest post stats check within the last 30 days, and clip uploads
  started in the last 24 hours (completed out of total; the rest includes
  uploads the member cancelled and uploads still running).
- Four fixed notes.

**The checks and their levels.** A check with nothing in it is normal. The
levels are starting values set in the code (`healthThresholds` in
`adminHealth.ts`), not settings.

| Check (title on the page) | What is counted | ควรดู | มีปัญหา |
| --- | --- | --- | --- |
| โพสต์ที่เลยเวลาแล้วยังไม่ถูกส่ง | Posts more than 10 minutes past their time and not yet sent | Any | The oldest is more than 60 minutes late, or 10 or more posts |
| โพสต์ที่ค้างสถานะกำลังส่ง | Posts sent more than 30 minutes ago that still have no result | Any | The oldest is more than 3 hours, or 10 or more posts |
| อัตราส่งไม่สำเร็จใน 24 ชั่วโมง | Failed share of the final results of the last 24 hours | 10% or more | 30% or more; always normal with fewer than 20 results |
| โพสต์ที่ระบบกำลังลองส่งซ้ำ | Posts (one row per channel) the posting provider has not accepted after 3 or more attempts | Any | 20 or more |
| คำสั่งลบโพสต์ที่ยังค้าง | Deletes still owed at the posting provider | The oldest is 24 hours or more | The oldest is more than 72 hours |
| การอัปโหลดที่ค้าง | Uploads that expired over an hour ago and were not cleaned up, or that have been joining their parts for over 15 minutes | Any | 10 or more |
| การแจ้งผลจากผู้ให้บริการที่ยังไม่ถูกประมวลผล | Provider result messages of the last 24 hours not processed 10 minutes after they arrived | Any | The oldest is more than 2 hours, or 20 or more |
| แชตช่วยเหลือที่รอทีมตอบ | Support chats waiting for the team, timed from the member's first message after the last reply | The longest wait is 12 hours or more | The longest wait is more than 48 hours |
| ไฟล์วิดีโอที่ครบกำหนดลบแต่ยังลบไม่เสร็จ | Video files due for deletion over 24 hours ago that are not confirmed deleted, including files of cancelled posts | Any | The oldest is more than 72 hours |
| การลบบัญชีที่ยังไม่เสร็จ | Account deletions started over an hour ago that have not finished (by an admin or by the member) | Any | The oldest is more than 24 hours |

**Capacity rows (added 2026-12-04).** After the ten checks, the page adds one
card for each capacity check from the **ความจุและการขาย** page that is at
**ควรดู** or **มีปัญหา** (ids `capacity:<check>`), with the value, the two alert
levels and a pointer to that page; normal capacity checks are not shown. When
the capacity figures cannot be read, one **ควรดู** card says so
(`capacity:unavailable`) and the rest of the page still loads. These cards count
in the headline.

**Limits.** AI caption failures and push notification failures are not stored
in the database, so they are not on this page; look in the error monitoring
service. Final results are counted by when each channel's result was last
updated. No database change, migration or environment variable is needed.

## Growth page (การเติบโต, added 2026-12-03)

Are people coming, staying, posting and paying. Counts only, no money.

**Who can see it.** Owners and viewers, after **ตรวจสุขภาพระบบ** in the menu
(`POST /admin/api/growth/report`). The page only reads.

**What it shows.** Pick **ช่วงเวลา** at the top: **30 วันล่าสุด** (the
default) or **90 วันล่าสุด**. The period changes the daily series and the
"signed up in the period" column; the other blocks always use the same windows.

- Six headline cards: all members; sign-ups in the last 7 and last 30 days,
  each compared with the 7 or 30 days before; members active in the last 7 days
  (with the share of all members and the count for the last 24 hours) and in
  the last 30 days (with how many members have an activity date at all); and
  paying members, with how many are on an admin trial.
- **แนวโน้มรายวัน**: four bar strips, one per day of the period: sign-ups
  (**สมัครใหม่**), posts created (**โพสต์ที่สร้าง**), posts delivered to a
  channel (**โพสต์ที่ส่งถึงช่องทาง**, one per channel, drafts included) and AI
  caption use (**เครดิต AI แคปชันที่ใช้**), each with the total and the busiest
  day. The last bar is today, which is not complete yet. **ดูตัวเลขรายวัน**
  opens the same numbers as a table, newest day first.
- **การเริ่มใช้งาน**: how many members reached each step: signed up, confirmed
  their age, connected at least one channel, created a post, had a post
  delivered, and pay now. One column group counts the members who signed up in
  the chosen period (**สมัครในช่วงที่เลือก**), the other all members
  (**สมาชิกทั้งหมด**), each with the share of that group's sign-ups. The steps
  are each member's state now, not an ordered path in time.
- **สมาชิกตามสัปดาห์ที่สมัคร**: the last 8 weeks (Monday starts) by the week
  members signed up, with how many of them were active in the last 7 days, have
  ever posted and pay now, each with the share of that week's sign-ups.
- **ส่วนผสม**: members by plan in force (Basic shown as **ฟรี**), connected
  channels (connections and members), devices and app languages, and the number
  of members with notifications turned on in the app.
- Five fixed notes.

**Counting rules.**

- Days and weeks are UTC days and weeks (Thailand is 7 hours ahead), and the
  latest day and week are not complete yet. Rolling windows (last 24 hours, 7
  and 30 days) end at the moment the report was read.
- "Active" comes from the last day a signed-in member used the app or website.
  The server writes it once a day, at the first use of that day, so the
  24-hour figure can miss some members, there is no day-by-day history of
  activity, and members who have not used PostDee since this was first recorded
  are not counted.
- Paying means a purchased plan in force; an admin trial does not count.
- Devices and languages count only members who allowed notifications in the
  app. Current app builds do not send the device type yet, so most devices show
  as **ไม่ระบุ**.

**Limits.** No database change, migration or environment variable is needed.

## Capacity and sales page (ความจุและการขาย, added 2026-12-04)

Two jobs on one page: stop or limit the sale of a paid plan when PostDee is
close to what its posting services can carry, and see how close it is.

**Who can see it.** Owners and viewers, right after **การเติบโต** in the menu
(`POST /admin/api/capacity/report`). Only owners change anything
(`POST /admin/api/capacity/settings`); viewers see the same figures and a note
that only owners can edit.

**What it shows.**

- **การขายแพ็กเกจ**: one row each for Starter, Pro and Business with how it is
  sold (**เปิดขาย**, **ปิดการขาย** or **จำกัดจำนวน**), the cap, paying members
  now, admin trials (which never count against a cap) and how many paying
  members are above the cap (shown in red). A last row shows whether extra
  account sets are on sale. Paying members are counted fresh each time the page
  loads.
- **ตัวเลขความจุตอนนี้**: every capacity check with its value, a bar coloured
  by level with marks at the two alert levels, the levels, a badge
  (**ปกติ**, **ควรดู**, **มีปัญหา**) and when the team was last pushed about it
  (**ยังไม่เคยแจ้ง** before the first push). The checks are YouTube Shorts posts
  in 24 hours through the paid members' posting service and through the free
  members' posting service, posts in 24 hours on each other channel, the free
  posting service's credits used this month (UTC), failed sends per channel in
  24 hours, sends refused for a quota or limit, and each capped plan against
  its cap. Provider names are not shown.
- Until an owner first saves, a warning says the page still uses the starting
  values (every plan on sale, starting alert levels).
- Five fixed notes: who is affected, that admin trials do not count and the cap
  is soft, older app versions, how soon members see a save, and the alert
  pushes. App versions released before this page follow the Business switch,
  but stop selling Starter or Pro only when both are closed or full; to stop a
  sale at once in those versions, deactivate the base plan in Google Play
  Console.

**How to change it (owners).** **แก้ไขการขายและระดับแจ้งเตือน** opens a form:
how each plan is sold and its cap (the current paying count is shown under the
cap), whether extra account sets are sold, and the alert levels, each with a
short Thai explanation (for example, 300 YouTube posts a day is the signal to
ask Google for more quota; the free posting service's numbers come from its
plan). The form checks the values as the server does. The next step lists what
changes and, when sales are closed or capped, says plainly what members will
see, for example that new members cannot buy Pro while current members keep
it; the button then reads **ยืนยันและบันทึก**. A save clears the server's
cache at once; members' apps see it within about a minute. If another owner saved in the meantime, the save is refused, the page
reloads with the newer values and says so; type the change again.

**Who can buy.** A closed plan, or a capped plan at its cap, stops only a
member moving up into it. Members who already pay for it renew, switch billing
period and restore as before, moving down is never stopped, and a purchase the
store already charged is never refused. The cap is soft: it is checked before
the store's payment sheet opens, so several members buying at once can pass it
slightly. Members see this as `subscription.planSales` (see `API.md`,
"Plan sales limits").

**Alert pushes.** Every 15 minutes the API reads the same checks and sends a
push (type `team_capacity_alert`) to every owner and viewer when a check is at
**ควรดู** or **มีปัญหา**: at most once per check every 12 hours, or at once when
its level rises. The last push per check is kept in the database, so a deploy
does not repeat a push. Normal checks are never pushed. The same checks appear
on **ตรวจสุขภาพระบบ** (see "System health page").

**Which pushes reach the phones.** The section **แจ้งเตือนเข้ามือถือทีมงาน**
under the checks has three choices: **แจ้งทุกระดับ (ควรดู และ มีปัญหา)** (the
default, as before), **แจ้งเฉพาะระดับ มีปัญหา** and **ไม่แจ้งเข้ามือถือ**. Only
owners change it; it saves on its own as soon as a choice is picked
(`POST /admin/api/capacity/alert-push`), not through the settings form, and
the page says when it is saved or puts the stored choice back when the save
fails. Viewers see the current choice and that only owners can change it. It
affects only the phone pushes to owners and viewers: this page and
**ตรวจสุขภาพระบบ** keep showing every level, and the change applies from the
next check (within 15 minutes). A **ควรดู** check skipped under
**แจ้งเฉพาะระดับ มีปัญหา** is not recorded as pushed, so it is pushed on the
next check after switching back to every level, and a rise to **มีปัญหา** is
still pushed at once. If the choice cannot be read, that check sends nothing.

**Records.** Each save writes the admin action log as `CAPACITY_SETTINGS_SAVE`
(id `capacity-settings:v<version>`) with the fields that changed, before and
after; **ประวัติรวม** shows it under settings in a plain Thai sentence. A change
of the push choice is logged with the same kind (id
`capacity-alert-push:v<n>`, one change `alertPush.mode`, no `version`) and
reads, for example, "การแจ้งเตือนเข้ามือถือ: แจ้งทุกระดับ → แจ้งเฉพาะระดับ
มีปัญหา"; picking the choice already saved writes nothing.

**Storage and deploy.** The settings are one database row
(`AdminCapacitySetting`, migration `20261204100000_admin_capacity_settings`) and
the last pushes another table (`AdminCapacityAlert`, migration
`20261204110000_admin_capacity_alerts`); both migrations run before the API
starts in the normal Render deploy. No environment variable is needed, and
nothing changes for members until an owner saves. The push choice is a second
row of `AdminCapacitySetting` (id `alertPush`, `{ "mode": "ALL" | "PROBLEM_ONLY" | "OFF" }`),
not a key of the `global` row: the `global` row is checked strictly, so if the
API were rolled back to code without this choice, an extra key would make the
sales switches read as the starting values (every plan on sale). Older code
never reads the `alertPush` row. No row, or a row that does not validate, means
every level is pushed. The table's check on the row id accepts this second row
from migration `20261207110000_admin_capacity_alert_push_row`, which changes no
data and runs before the API starts like the two above; until it has run, the
choice cannot be saved and every level is pushed.

## Advanced member search page (ค้นหาสมาชิกขั้นสูง, added 2026-12-03)

Find members by several conditions at once, and (owners) download the result
as a spreadsheet file.

**Who can use it.** Owners and viewers can search, right after **สมาชิก** in
the menu (`POST /admin/api/directory/search`). Only owners can download, and
only within 15 minutes of signing in (`POST /admin/api/directory/export`); a
viewer sees a note instead of the button. Searching changes nothing.

**What it shows.** A search box (part of the email or name, or the exact
account id) and filters: purchased plan (**แพ็กเกจที่ซื้อ**; an admin trial does
not count), trial (**สิทธิ์ทดลอง**: in use, not started, ended, never had one),
last use (**การใช้งานล่าสุด**: used in the last 7 or 30 days, or not used for
more than 30 or 90 days), connected channels (**ช่องทางที่เชื่อม**: any, none, or
one platform; since 2026-12-18 also the reminder channels **IG ส่วนตัว
(แจ้งเตือน)**, **FB โปรไฟล์ส่วนตัว (แจ้งเตือน)** and **FB กลุ่ม (แจ้งเตือน)**), posts (ever created one or not), payment problems
(**การชำระเงิน**), internal notes (**บันทึกภายใน**: has notes) and a sign-up day
range (UTC days). The list shows 50 members at a time, newest sign-up first,
with **โหลดรายการถัดไป** to load the next 50. The count stops at 10,000 (shown as "more
than 10,000"). Click a member to open the same details drawer as on
**สมาชิก**.

**Downloading the list (owners).** **ส่งออก CSV ทั้งหมดที่ตรงตัวกรอง** opens a
confirmation that repeats the filters and lists the columns; nothing is
downloaded until **ยืนยันส่งออก** is pressed. The file holds every member that
matches the filters, not just the rows on screen, up to 50,000 members; above
that the console asks you to narrow the filters and makes no file. The file is
named `postdee-members-YYYYMMDD.csv` and opens in Excel or Google Sheets with
Thai headers. Columns: account id, email, name, sign-up time, last use time,
purchased plan and its end, trial status, trial plan and its end, number of
posts, number of connections and the connected platforms, whether there is a
payment problem, and the number of internal notes. It never contains the text
of internal notes, phone numbers, photos, social account names, captions or
payment details. Times are UTC.

**The file is personal data.** It holds members' emails and names. Once
downloaded it is outside PostDee's protection: keep it only on your own
protected device or drive, do not send it to anyone who does not need it, and
delete it as soon as you are done. Every download is recorded on **ประวัติรวม**
(category **ส่งออกรายชื่อ**) with who downloaded, when, how many rows and the
filters used, search text included. If that record cannot be written, the
download is refused rather than happening unrecorded.

**Speed.** Tested on 200,000 invented members: every search page answered in
under 1 second, a 6,667-member download took about 2 seconds, and a download
over the limit was refused in well under 1 second.

## Internal member notes (บันทึกภายใน, added 2026-12-03)

Short notes the team writes about a member, for example what the member
reported and what was done. Members never see them.

**Where.** A **บันทึกภายใน** section in the member details drawer (opened from
**สมาชิก**, **ค้นหาสมาชิกขั้นสูง** or any other list that opens a member).

**Who can use it.** Owners and viewers can read and add notes. A viewer can
delete only their own notes; an owner can delete any note. Each note shows who
wrote it (owner or viewer, and "you" for your own) and when.

**Rules.** A note is 1-1,000 characters; line breaks are kept. A member can
have at most 100 notes; delete old ones to add more. Deleting asks for a
confirmation and removes the note for good. If saving fails because of the
network, pressing save again sends the same note, not a second copy. Do not
write passwords, card numbers or other secrets in a note.

**What is kept.** Notes are stored in PostDee's database and are deleted with
the member's account. Adding or deleting a note is recorded on **ประวัติรวม**
(category **บันทึกภายใน**) with who did it and when, never the note text. The
privacy policy does not mention these notes yet; see
`docs/LEGAL_REVIEW_QUESTIONS.md` before using them on Production.

## Unified history page (ประวัติรวม, added 2026-12-03)

Every administrator action in one list, newest first. Read only.

**Who can see it.** Owners and viewers, right after **ประวัติผู้ดูแล** in the
menu (`POST /admin/api/history/list`).

**What it shows.** Trial grants, extensions and cancellations; account
deletions on request; store page takedowns; service notices created, edited and
closed; cost settings saves, capacity and sales saves and the Dot switch;
internal notes added and deleted; and member list downloads. Each row says when, who (owner or viewer),
which member when there is one, and what happened in a plain Thai sentence.
Note text and money amounts are never shown. Filters: category, who (**ทุกคน** or **เฉพาะฉัน**), a member search (exact account id, or part of the email or name;
account deletions match the exact account id only, because the member no
longer exists) and a day range (UTC days). 50 rows at a time with a button to
load more.

**What is in it.** The trial history (**ประวัติผู้ดูแล**) and the deletion
history (**ประวัติการลบบัญชี**) are read from their own records, so they go back
to the start (completed account deletions are kept at most 3 years). Everything else is recorded from this release on. The update also
copied in what the database still knew: the creation and closing of each
service notice (with today's title), the last Dot switch and the last cost
settings save, marked as copied from earlier records. Earlier store page
takedowns cannot be recovered.

**Limits.** Rows about a member are removed when that member's account is
deleted, like the trial history; other rows stay. People with direct database
access could still change rows, so this is a work record, not tamper-proof
evidence. One database migration (`20261203100000_admin_notes_action_log`) adds
the notes and action log tables; it runs before the API starts in the normal
Render deploy. No environment variable and no app build are needed.

## Adding a page (developers)

A new console page plugs in without growing `adminRoutes.ts` or `admin.js`.
Files are under `apps/api/src/modules/admin/`.

1. Backend: write an `AdminApiExtension` (`adminExtensions.ts`), a function
   that adds routes to the `/admin/api` router it receives, and add it to
   `createAdminExtensions`. Its routes run after rate limiting, authentication,
   the role check and the POST origin check, and are installed after every
   built-in route, so they cannot replace one. The `AdminApiContext` gives
   `ownerOnly` (403 `ADMIN_OWNER_REQUIRED` for viewers), `recentSignIn`
   (401 `ADMIN_REAUTH_REQUIRED` after 15 minutes), `fail` (answers `{ code }`),
   `actor`, `role`, `now`, `config` and `data`. Put new server dependencies on
   `AdminExtensionDeps`, not in `app.ts`. Wire memory-backed versions into
   `scripts/admin-preview.ts` so the page can be previewed. Two pages that need
   the same data share one store built in `createAdminExtensions`: the cost and
   revenue pages share one cost settings store.
2. Frontend: write `web/admin-<name>.js` (lower-case letters only after
   `admin-`; the page `id` must also be lower-case letters only and must not
   be a built-in page name). It pushes `{ id, name, iconPath, after, ownerOnly, messages,
   create(ctx) }` onto `globalThis.PostDeeAdminPages`; `create` returns
   `{ load({ automatic, signal }), render(), asOf(), paused() }`. `ctx` gives
   the console's helpers (`h`, `button`, `fieldSelect`, `api`, `rerender`,
   `reload`, `openMember`, `notify` and others). `ownerOnly` pages are hidden
   from viewers; `paused()` returning true stops the 60-second refresh; page
   `messages` add error texts but never replace a built-in one.
3. Add `<script type="module" src="/admin/assets/admin-<name>.js"></script>`
   to `web/admin.html` before the `admin.js` tag. The asset route and
   `scripts/copy-admin-assets.mjs` already serve and copy any
   `admin(-[a-z]+)?.(js|css)`.
4. Keep the file valid as a classic script (no `import`/`export`;
   `admin-costs.js` wraps itself in a function), because the tests run the shipped files in `node:vm`.
   The read-only report pages `admin-revenue.js`, `admin-health.js` and
   `admin-growth.js` are smaller examples: one report request, no settings.
   `admin-capacity.js` is the example of a report with an owner-only settings
   form, a review step and a reload when the save is refused as stale.
5. Test with the shared harness `adminBrowserHarness.mts` (see
   `adminPages.test.ts`, `adminCostsPage.test.ts`, `adminRevenuePage.test.ts`,
   `adminHealthPage.test.ts`, `adminGrowthPage.test.ts` and
   `adminCapacityPage.test.ts`), plus route tests for the extension (see
   `adminCostRoutes.test.ts`, `adminRevenueRoutes.test.ts`,
   `adminHealthRoutes.test.ts`, `adminGrowthRoutes.test.ts` and
   `adminCapacityRoutes.test.ts`).
6. The console scrolls the window back to the top whenever another page is
   opened (`navigate()` in `admin.js`), so a long page needs no scroll handling
   of its own.
7. `ctx.api(path, body, { signal, csv })`: with `csv: true` a successful
   answer comes back as text instead of parsed JSON (errors are still read as
   `{ code }`); `admin-directory.js` uses it for the CSV download. A page that
   needs its own styles adds `web/admin-<name>.css` and a
   `<link rel="stylesheet">` tag in `web/admin.html` (see
   `admin-directory.css` and `admin-history.css`).
8. A section inside the member details drawer is a member panel, not a page:
   `web/admin-<name>.js` pushes `{ id, messages, create(ctx) }` onto
   `globalThis.PostDeeAdminMemberPanels` (`id` lower-case letters only).
   `create` gets `h`, `button`, `when`, `translate`, `role` and `api`, and
   returns `{ open(member), render(member), close() }` (`render` required,
   returning a node or a list of nodes). `admin.js` makes one instance per
   panel and sign-in, calls `open` when a member is opened, `render` on every
   drawer render (keep your own root node and state, so typing is not redrawn
   away) and `close` when the drawer closes. `admin-notes.js` is the example.
9. An action that changes something should write the admin action log
   (`adminActionLog.ts`): add a kind to `adminActionKinds`, map it to a
   category in `adminHistory.ts` and give it a Thai label in
   `admin-history.js`. Use `recordAdminActionSafely` when the action has
   already happened, `writeAdminActionRow` inside the same transaction when the
   change and its record must land together, and refuse the action when it
   must never happen unrecorded (as the member export does). The extension gets
   the shared log from `AdminExtensionDeps.actionLog`. Never put note text,
   amounts or exported rows in `detail`.

## ความหมายตัวเลขและการอัปเดต

- สมาชิกทั้งหมดหมายถึงบัญชีที่ลงทะเบียนและยังอยู่ในฐานข้อมูล ไม่ใช่คนออนไลน์/ใช้งานวันนี้
- สิทธิ์ทดลองที่มีวันเริ่มในอนาคตแสดง “ยังไม่เริ่ม” แยกจากใช้งานอยู่/หมดอายุ
- ข้อมูลหลายส่วนในคำขอเดียวอ่านจาก snapshot เดียวกัน ไม่เห็นการเขียนใหม่คั่นระหว่างยอดกับรายการ
  คำขอครั้งถัดไปอ่าน snapshot ใหม่ จึงไม่ใช่รายงานทั้งชุดที่ตรึงไว้ข้ามหลายหน้า
- ปุ่มรีเฟรชอ่านข้อมูลใหม่ และหน้าเปิดอยู่จะตรวจทุก 60 วินาที พักเมื่อแท็บซ่อน/กำลังแก้คำค้น/
  เปิดรายละเอียดสมาชิก/กรอกหรือยืนยันสิทธิ์/ดาวน์โหลด CSV เพื่อไม่เปลี่ยนงานที่กำลังทำ
- เมื่อรีเฟรชจะเริ่มที่รายการหน้าแรกเพื่อให้รายการและยอดมาจากคำขอเดียวกัน
  หากอ่านไม่สำเร็จ เก็บยอดและเวลาที่อ่านสำเร็จล่าสุดไว้ พร้อมบอกว่าข้อมูลยังไม่อัปเดต
  เวลาแสดงเป็นประเทศไทย ส่วนตัวกรองและรอบโควตาใช้ UTC ตามกติกาเดิม
- ไม่มีการ retry ให้สิทธิ์ ส่งคลิป หรือแก้ข้อมูลลูกค้าอัตโนมัติจากการรีเฟรช
- ทดสอบข้อมูลจำลองในเครื่องเพื่อวัดความถูกต้อง/ประสิทธิภาพ ไม่ใช้ผลนั้นรับรองขีดจำกัด Staging
  รายละเอียดและผลวัดอยู่ใน [บันทึกงาน](superpowers/plans/2026-10-18-admin-usage-accuracy.md)

## เปิดใช้งานภายหลัง

ทำหลังได้รับอนุมัติ release และตรวจบัญชีเจ้าของแล้ว:

1. สำรองฐานข้อมูลตามขั้นตอนเดิม แล้วใช้ additive migrations `20261018090000_admin_trial_access`
   และ `20261018100000_reconcile_platform_enum_history` (เติม enum สองค่าที่ schema เดิมมีอยู่แล้ว)
   บนฐานข้อมูลเป้าหมายก่อนเปิด feature flag ไม่ต้องย้าย Firebase/Render/R2 ไป Supabase
2. ตั้ง `TRIAL_ACCESS_ENABLED=true` ให้ **ทั้ง API และ worker** ที่ใช้แพ็กเกจตัดสินสิทธิ์
   อย่าปิด flag นี้ระหว่างที่ยังมีทดลองอยู่ เพราะจะหยุดการใช้สิทธิ์ทดลองทั้งหมด
3. ใช้ `POST_STORE`, `SUBSCRIPTION_STORE`, `CAPTION_USAGE_STORE`, `AI_EDIT_USAGE_STORE=prisma`
   และ `DATABASE_URL` เดียวกับแอป ห้ามเปิด console ที่อ่านคนละชุดข้อมูล
4. ตั้ง `AUTH_PROVIDER=firebase`, `FIREBASE_PROJECT_ID` และ `FIREBASE_SERVICE_ACCOUNT_JSON`
   ของโครงการเดียวกัน Backend ตรวจ ID token และการเพิกถอนด้วย Firebase Admin
   สำหรับ verifier อย่างเดียวใช้บัญชีบริการแยกที่มี `roles/firebaseauth.viewer`;
   สิทธิ์นี้ไม่ใช้สำหรับลบบัญชี Firebase หรือส่ง FCM เก็บ private key ใน secret ของ
   Render และไม่ใส่ใน Git/แชต หากต้องยกเว้นนโยบายสร้าง key ให้ได้รับอนุมัติก่อน
   จำกัดโปรเจกต์/เวลา และคืนทั้งนโยบายและสิทธิ์ชั่วคราวทันทีหลังสร้าง key
   หากสร้าง key ในเครื่อง ให้อัปโหลดเฉพาะใบรับรองสาธารณะตามวิธีของ Google;
   Staging ใช้ใบรับรองที่หมดอายุ 18 ต.ค. 2027 ต้องเปลี่ยนคีย์ก่อนวันนั้น
5. ตั้งตัวแปรด้านล่างบน API แล้วเปิด `ADMIN_CONSOLE_ENABLED=true`:

| ตัวแปร | ค่า |
| --- | --- |
| `ADMIN_CONSOLE_ORIGIN` | HTTPS origin ตรงกับ URL API ที่เปิด `/admin` ไม่มี path |
| `ADMIN_ENVIRONMENT` | `STAGING` หรือ `PRODUCTION` ให้ตรงระบบจริง |
| `ADMIN_OWNER_UIDS` | Firebase UID เจ้าของที่ยืนยันแล้ว คั่นหลายรายด้วย comma |
| `ADMIN_VIEWER_UIDS` | Firebase UID ผู้ดูข้อมูล คั่นด้วย comma; เว้นว่างได้ |
| `ADMIN_FIREBASE_WEB_CONFIG` | JSON เฉพาะ `apiKey`, `authDomain`, `projectId`, `appId` ของ Firebase Web App; ห้ามใส่ service account |
| `ADMIN_COST_RATES_JSON` | ไม่บังคับ; ตัวเลข `captionRequestUsd`, `editMinuteUsd`, `postUnitUsd` ตามต้นทุนที่ตรวจแล้ว |

6. เปิด Google sign-in และเพิ่ม hostname เป้าหมายใน Firebase Authorized domains
   ใช้บัญชีเจ้าของที่เปิดการยืนยันสองขั้นตอนของ Google และทบทวน UID ผู้ดูแลสม่ำเสมอ
7. อัปเดต Mobile ที่แยก `purchasedPlan` สำหรับยืนยันซื้อก่อนให้สิทธิ์ทดลองแก่ลูกค้า
   API จะกั้นแอปเก่าที่ไม่รองรับการยืนยันซื้อขณะมีสิทธิ์ทดลองสูงกว่าแพ็กเกจซื้อ
   จากนั้นทดสอบ Firebase popup, เจ้าของ/ผู้ดู/ลูกค้าทั่วไป, ให้สิทธิ์บัญชีทดสอบที่ระบุไว้,
   โหลดแพ็กเกจในแอป, ต่อเวลา/ยกเลิก และสิทธิ์แพ็กเกจซื้อ ก่อนใช้งานกับลูกค้าจริง

คำขอเปลี่ยนสิทธิ์ต้องเข้าสู่ระบบใหม่ภายใน 15 นาที ใช้ origin เดียวกันและ JSON header ของ console
หน้าแอดมินไม่เก็บ token แบบถาวร มี no-store/CSP และจำกัดอัตราคำขอ
ประวัติ trial เป็น append-only ใน API แต่จะ cascade ลบตามบัญชีเป้าหมายตามนโยบายลบบัญชีเดิม
ผู้มีสิทธิ์ฐานข้อมูลยังแก้ข้อมูลได้ตามสิทธิ์ DB; log นี้ไม่ใช่ที่เก็บหลักฐานที่แก้ไม่ได้ทางกายภาพ

## ตัวอย่างและทดสอบในเครื่อง

จาก `apps/api`: `npm run admin:preview` แล้วเปิด `http://127.0.0.1:4174/admin`
ใช้ข้อมูล Mali/Narin/Ploy จำลองในหน่วยความจำ ไม่ต่อ Firebase/RevenueCat/PostPeer/ฐานข้อมูลจริง
รัน `npm run admin:preview -- --viewer` แล้วเปิด `http://127.0.0.1:4175/admin` เพื่อดูบทบาทอ่านอย่างเดียว
ตัวอย่างมีป้าย LOCAL และห้ามนำ preview server ไปใช้กับข้อมูลสมาชิกจริง
ใช้ `npm run admin:preview -- --empty-trials` ที่ `http://127.0.0.1:4176/admin`
เพื่อเริ่มโดยไม่มีสิทธิ์ทดลอง/รายงาน/ประวัติ หรือเพิ่ม `--viewer` สำหรับบทบาทอ่านอย่างเดียวที่พอร์ต 4177
การกดยืนยันในตัวอย่างเปลี่ยนเฉพาะข้อมูลจำลองในหน่วยความจำ เริ่มเซิร์ฟเวอร์ใหม่เพื่อกลับสู่ชุดเริ่มต้น

The owner preview also serves the **ต้นทุนและกำไร** page with invented usage for
12 fixture members across every plan (settings start unsaved; after amounts are
typed in, fixture member Fah N. on Pro costs more than they pay). The
`--viewer` preview shows no such menu entry. Saving there changes memory only.

The preview also serves the three report pages with invented figures that go
through the real routes and arithmetic: **รายได้** (owner preview only; it
reads the same in-memory settings as the cost page, so prices typed there show
up on the revenue page), **ตรวจสุขภาพระบบ** (some checks at ควรดู or มีปัญหา,
delivery results for five channels and sample failure reasons) and
**การเติบโต** (a fixed daily pattern for both the 30-day and 90-day period).
The `--viewer` preview shows the health and growth pages but not revenue.

The preview also serves **ค้นหาสมาชิกขั้นสูง** over 14 invented members
(`scripts/admin-preview-directory.ts`), the **บันทึกภายใน** section with a few
invented notes, and **ประวัติรวม** with invented actions from the last days.
The preview also serves **ความจุและการขาย** with invented paying counts and
invented capacity figures that follow the alert levels saved there, and the same
figures appear as capacity cards on **ตรวจสุขภาพระบบ**; the `--viewer` preview
shows the page read-only.
Notes, notices, the Dot switch, cost and capacity saves, trials, deletions and
downloads made in the preview join the history and the note counts; everything is in memory
only. The owner preview can download a CSV of the invented members; the
`--viewer` preview cannot.

Database tests ใช้ `ADMIN_TEST_DATABASE_URL` เฉพาะ cluster ทดสอบที่
`127.0.0.1:55439/postdee_admin_fixture` เท่านั้น ต้องใช้ migrations ก่อน
ค่าอื่นถูกปฏิเสธเพื่อป้องกันการแตะฐานข้อมูลแอปโดยผิดพลาด
The cost page's opt-in suite `adminCostDatabase.test.ts` uses the same
variable and the same fixture database rule, and needs the
`20261202120000_admin_cost_settings` migration applied.
The report pages' opt-in suites `adminRevenueDatabase.test.ts`,
`adminGrowthDatabase.test.ts` and `adminHealthDatabase.test.ts` use the same
variable and the same fixture database rule, and need no new migration. Each
keeps its rows in its own year (revenue 2019, growth 2020, health 2021) so the
suites can share the fixture database.
The batch 3 opt-in suites `adminDirectoryDatabase.test.ts`,
`adminNotesDatabase.test.ts` and `adminHistoryDatabase.test.ts` use the same
variable and the same fixture database rule, and need the
`20261203100000_admin_notes_action_log` migration applied. Each scopes every
read to its own rows (a random prefix in member emails or ids, or its own actor
id), so they can share the fixture database with the other suites.

### ผลตรวจฐานข้อมูลแยก — 20 ตุลาคม 2026

บน candidate เดียวกับ API Staging (`0a43e7b`; HEAD ขณะทดสอบ `39f96f9` เพิ่มเอกสาร)
ใช้ PostgreSQL 18.1 cluster ใหม่เฉพาะ loopback และ migrations เดิม 20 รายการ
DB tests ทั้งสองไฟล์ผ่าน 18/18 ทั้ง session timezone UTC และ Asia/Bangkok
ชุด API เต็มพร้อมเปิด DB tests ผ่าน 138 files/2,323 tests ไม่มี skip
ด้วย Node 22.23.3/npm 10.9.9 และ `--maxWorkers=2`

ตรวจล้างข้อมูลจำลองครบทั้ง 18 ตารางและปิด cluster แล้ว ไม่ใช้ฐาน Staging/Production
ไม่มีการแก้โค้ดหรือเพิ่ม migration ผลนี้ยังไม่ยืนยันการให้/ต่อเวลา/ยกเลิกสิทธิ์
ผ่านบัญชีจริงบนหน้าแอดมินและการรับสิทธิ์ใน Mobile รายละเอียดและหลักฐานอยู่ใน
[ผลตรวจ DB integration](STAGING.md#ตรวจ-db-integration-เพิ่มเติม--20-ตุลาคม-2026)
