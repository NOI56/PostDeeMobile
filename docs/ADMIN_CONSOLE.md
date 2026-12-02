# หน้าแอดมิน PostDee

รุ่นแรกอยู่ที่ `/admin` บน API เดิม มี 7 หน้า: ภาพรวม สมาชิก โพสต์
สิทธิ์ทดลอง ช่องทางที่เชื่อม รายงาน และประวัติผู้ดูแล รุ่น 26 ต.ค. 2026 เพิ่มหน้าที่ 8
“ประวัติการลบบัญชี” และปุ่มลบบัญชีตามคำขอ (ดูหัวข้อด้านล่าง) รุ่นปัจจุบันเพิ่ม “สถานะระบบ”
(ประกาศสถานะบริการ) และ “แชทช่วยเหลือ” รวมเป็น 10 หน้า
Since 2026-12-02 owners also see an 11th page, **ต้นทุนและกำไร** (cost and
profit, after **รายงาน** in the menu); viewers do not see it. See the section
"Cost and profit page" below.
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
   ผู้ดูและเจ้าของตอบกลับ ปิดเรื่อง และเปิด/ปิด Dot รายแชทได้ตามสิทธิ์เดิม
   ส่วนสวิตช์ Dot สำหรับลูกค้าทุกคน (การ์ด “Dot ผู้ช่วย AI” บนหน้าแชทช่วยเหลือ) กดได้เฉพาะเจ้าของ
   และแสดงปุ่มเมื่อเซิร์ฟเวอร์ตั้ง `SUPPORT_BOT_PROVIDER` แล้วเท่านั้น (ค่าเริ่มต้น `off`)
   ก่อนเปิด ระบบถามยืนยันเพราะข้อความแชทของลูกค้าจะถูกส่งให้ OpenAI ประมวลผล

## ประกาศสถานะบริการ (หน้า “สถานะระบบ”)

ใช้เมื่อแอปหรือบางช่องทางมีปัญหา เพื่อแจ้งลูกค้าทุกคนพร้อมกัน ประกาศที่ยังเปิดอยู่แสดงเป็นแถบแจ้ง
บนหน้าแรกของแอปเมื่อลูกค้าเปิดหรือรีเฟรชหน้าแรก (อ่านจาก `GET /support/status` ซึ่งไม่ต้องล็อกอิน
เพื่อให้ยังเห็นได้แม้ระบบเข้าสู่ระบบมีปัญหา) และ Dot ใช้ประกาศเหล่านี้ตอบลูกค้าเมื่อเปิด Dot อยู่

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
และเหตุผล ยังไม่มีเมนูประวัติแยก ไม่ต้องใช้ migration หรือเปลี่ยนค่า environment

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
   `scripts/admin-preview.ts` so the page can be previewed.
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
5. Test with the shared harness `adminBrowserHarness.mts` (see
   `adminPages.test.ts` and `adminCostsPage.test.ts`), plus route tests for the
   extension (see `adminCostRoutes.test.ts`).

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

Database tests ใช้ `ADMIN_TEST_DATABASE_URL` เฉพาะ cluster ทดสอบที่
`127.0.0.1:55439/postdee_admin_fixture` เท่านั้น ต้องใช้ migrations ก่อน
ค่าอื่นถูกปฏิเสธเพื่อป้องกันการแตะฐานข้อมูลแอปโดยผิดพลาด
The cost page's opt-in suite `adminCostDatabase.test.ts` uses the same
variable and the same fixture database rule, and needs the
`20261202120000_admin_cost_settings` migration applied.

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
