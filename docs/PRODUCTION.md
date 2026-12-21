# PostDee Production

บันทึกการเปลี่ยนแปลงบน Production (ใหม่สุดอยู่บน) ทุกขั้นต้องได้รับอนุมัติจากเจ้าของก่อน
แผนการตั้งค่าสำหรับการทดสอบแบบปิดบน Google Play อยู่ที่
`docs/superpowers/plans/2026-11-24-production-for-play-closed-test.md`

## ตั้งบัญชีโปรแกรมสำหรับอัปโหลดแอปขึ้น Google Play แทนการลากไฟล์ — 22 ธันวาคม 2026

- เจ้าของถามว่าเมื่อออกไปข้างนอก ผมอัปโหลดรุ่น 2035 แทนได้ไหม เครื่องมือแนบไฟล์ของเบราว์เซอร์รับได้ไม่เกิน 10 MB แต่ AAB ราว 175 MB ผมจึงเสนอบัญชีโปรแกรมที่มีสิทธิ์เฉพาะแอป PostDee และถามว่า “ให้ผมตั้งระบบอัปโหลดขึ้น Google Play ให้ผมทำแทนได้ โดยใช้บัญชีโปรแกรมที่มีสิทธิ์เฉพาะแอป PostDee ไหมครับ?” เจ้าของตอบ “ตั้งระบบเลย”
- Google Cloud โปรเจค `postdee-3c163`: สร้าง service account `play-release-upload@postdee-3c163.iam.gserviceaccount.com` (ชื่อ Play Release Upload) ไม่มี role ของ Cloud สร้างกุญแจ JSON หนึ่งดอก (ไฟล์ที่ดาวน์โหลดชื่อ `postdee-3c163-a5a7241242e9.json` เจ้าของกดบันทึกเอง) ย้ายไปเก็บที่ `%USERPROFILE%\.postdee\play-release-upload.json` นอกทุก checkout ตั้งสิทธิ์ไฟล์ให้อ่านได้เฉพาะผู้ใช้ Windows และไม่มีสำเนาเหลือใน Downloads ไม่ได้เปิดดูหรือพิมพ์เนื้อหากุญแจ หน้า Essential Contacts ที่เด้งขึ้นกด “Remind me later” ไม่ได้ใส่อีเมล
- Play Console ผู้ใช้และสิทธิ์: เชิญบัญชีนี้โดยไม่ให้สิทธิ์ทั้งบัญชีหรือผู้ดูแลบัญชี ให้สิทธิ์เฉพาะแอป PostDee 6 รายการ คือ ดูข้อมูลแอป ดูข้อมูลคุณภาพแอป เผยแพร่เป็นเวอร์ชันที่ใช้งานจริง เผยแพร่ในแทร็กทดสอบ และสองรายการที่ Play ใส่ให้เองคือการประกาศนโยบายกับ Deep Link ไม่มีสิทธิ์ข้อมูลการเงิน หน้าร้าน ผู้ทดสอบ หรือแอปอื่นในบัญชี สถานะ “ใช้งานอยู่” ไม่มีวันหมดอายุ แยกจากบัญชี `revenuecat-play` ที่ใช้ตรวจการซื้อ
- เพิ่ม `scripts/play-upload.mjs` (เทสต์ `scripts/play-upload.test.mjs` และขั้นตอนใน `ci.yml`) ใช้ Google Play Developer Publishing API อัปโหลด AAB ตรวจว่า Play อ่านเลขรุ่นและ SHA-256 ตรงกับในเครื่อง แล้วเพิ่มรุ่นสถานะ `draft` พร้อมบันทึกประจำรุ่น และบันทึกด้วย `changesNotSentForReview=true` จึงไม่ส่งตรวจและไม่เริ่มเปิดตัวเอง วิธีใช้อยู่ใน `.agents/skills/postdee-production-release/references/play-release.md` หัวข้อ “Upload with the script”
- ตรวจ: `--check` อ่านแทร็กใช้งานจริงได้ (2034 completed) และลองอัปโหลด AAB 2034 เดิม (183,282,017 ไบต์) ใน edit ที่ลบทิ้งทันทีโดยไม่บันทึก Play ตอบเลขรุ่น 2034 กับ SHA-256 `129a343914d71982634efb0d3aa92d17ab8876c43bd9d80d6712d58266d1203d` ตรงกับไฟล์ในเครื่อง หลังจากนั้น `--check` ยังเห็นแทร็กเหมือนเดิม และภาพรวมการเผยแพร่ไม่มีการเปลี่ยนแปลงค้าง (เผยแพร่ล่าสุด 21 ธ.ค. 2026 คือ 2034 ผ่านตรวจแล้ว) ยังไม่เคยสร้างร่างจริงผ่านสคริปต์ ครั้งแรกจะเป็นรุ่นถัดไป
- การอัปโหลดยังต้องได้คำตอบตกลงจากเจ้าของทุกรุ่น (บอกล่วงหน้าได้) และการส่งตรวจยังเป็นขั้นใน Play Console ที่ต้องได้คำตอบตกลงแยก ยกเลิกระบบนี้ได้โดยลบกุญแจใน Google Cloud หรือลบผู้ใช้นี้ใน Play Console

## สร้างและส่งรุ่น 2034 จาก main `74b981c5` ให้ Google Play ตรวจเพื่อเปิดตัวเต็มรูปแบบ — 21 ธันวาคม 2026

- เจ้าของขอ “เดี๋ยวพาอัปเดตหน่อย บน Google Play เช็คให้หน่อยมีโค้ดอะไรบ้างที่ยังไม่ใส่เข้าไป” หลังรายงานว่างานหลัง 2033 ที่ยังไม่อยู่บน Play คือ #748 และ #749 (#747 เป็นเอกสาร) และถามว่า “ให้ผมสร้างแอปรุ่น 2034 จาก main ล่าสุด แล้วเตรียมร่างใน Google Play เลยไหมครับ?” เจ้าของตอบ “สร้างรุ่น 2034 เลย” และเมื่อถามว่า “ให้ผมตั้งเปิดตัว 100% ทุกประเทศ แล้วส่งรุ่น 2034 ให้ Google ตรวจเลยไหมครับ?” เจ้าของตอบ “ส่งตรวจเลย”
- ก่อนสร้าง Play Console แสดงว่า 2033 (1.0.0) ใช้งานอยู่ในแทร็กใช้งานจริง 50 ประเทศและภูมิภาค ไม่มีการเปลี่ยนแปลงรอตรวจ (การแจ้งเตือน 21 ธ.ค. “เผยแพร่การอัปเดตแอปแล้ว”) เบราว์เซอร์ในแอป Claude ยังไม่ได้ลงชื่อเข้าใช้ เจ้าของลงชื่อเข้าใช้เอง
- งานใหม่หลัง 2033: หัวหน้าสร้างโพสต์ขยายกลับเฉพาะเมื่อเลื่อนกลับถึงบนสุดของขั้น (#748) ข้อความรอพรีวิวที่บอกว่ากำลังเตรียมตัวอย่างที่เล่นลื่นกว่าพร้อมปุ่ม “ดูคลิปเดิมเลย” การแจ้งเบอร์ยาวเกินและการลบได้เสมอ และการหยุดนับเวลารอ SMS ระหว่างออกไปหน้าตรวจบอท (#749) ไม่มีการเปลี่ยน `apps/api`, `apps/mobile/android`, `pubspec.yaml` หรือ `apps/mobile/tool` ตั้งแต่ 2033
- หลักฐานการตรวจ: GitHub CI กลับมาทำงานแล้ว รอบ `ci.yml` 50804242486 ของ PR #749 (head `ef259f05`) ผ่าน และรอบ `workflow_dispatch` 50810074645 บน main `74b981c5` (รวม #748 และ #749) ผ่านครบ ยังไม่ได้ลองทั้งสองงานบนมือถือจริงหรือมือถือจำลอง
- สร้างด้วย `E:\PostDeeBuild\prod-2034-build.ps1` (สำเนาสคริปต์รุ่น 2031 เปลี่ยนแค่เลขรุ่นและโฟลเดอร์) ใน worktree แยก `E:\PostDeeBuild\prod-2034` แบบ detached ที่ main `74b981c5398075fa22d84800371fe4e4841204b4` (tree `2236377104a565545f331455f9be9c6e729fbf36`) คำสั่ง `postdee-production.ps1 -Command build-appbundle --build-number=2034 --android-project-arg=postdeeClipGallery=true` มีเพียงไฟล์ Windows ที่ Flutter สร้าง 3 ไฟล์เปลี่ยน สคริปต์รายงาน “secret copies left in build worktree: 0”
- เก็บ AAB, mapping, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:\PostDeeBuild\aab-prod-2034` ไฟล์ `D:\PostDeeMobile\output\play-store\postdee-2034.aab` (183,282,017 ไบต์) SHA-256 `129a343914d71982634efb0d3aa92d17ab8876c43bd9d80d6712d58266d1203d` ตรงกับต้นฉบับ ข้อความประจำรุ่นอยู่ที่ `output/play-store/release-2034-notes.md`
- ตรวจไฟล์: jarsigner “jar verified” ผลและคำเตือนตรงกับ 2033 ใบรับรองอัปโหลด SHA-256 `1B:75:C5:A9:24:D1:2E:F0:76:50:DD:2A:EC:5D:C7:3A:A5:58:AE:04:C5:0A:C5:8E:F1:4F:7D:3D:28:C1:6C:9D` แพ็กเกจ `com.postdee.postdee_mobile` versionCode 2034 / versionName 1.0.0 min SDK 24 target SDK 36 Firebase `postdee-3c163` สิทธิ์ใน manifest 16 รายการตรงกับ 2033 ทุกตัว (รวม READ_MEDIA_VIDEO และ AD_ID) ใน `libapp.so` (arm64) มี `postdee-api.onrender.com` ไม่มีที่อยู่ Staging จำนวน `localhost` (1) และ `127.0.0.1` (2) เท่า 2033 `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id` และ `-dontoptimize` ใน `configuration.txt` เป็นเพียงบรรทัดคอมเมนต์ 2 บรรทัดเหมือน 2033
- API Production ไม่ได้ deploy ใหม่ `/health` และ `/ready` ได้ 200 ไม่ได้เปลี่ยนเว็บไซต์ การตั้งค่าบริการ ราคา ผลิตภัณฑ์ ประเทศ หรือข้อมูลหน้าร้าน
- Play Console (เบราว์เซอร์ในแอป Claude): กด “สร้างรุ่นใหม่” ในแทร็กใช้งานจริง (releases/11) เจ้าของอัปโหลด `postdee-2034.aab` เอง Play อ่านได้เป็น `2034 (1.0.0)` API 24+ SDK เป้าหมาย 36 และ 2033 “ไม่รวม” ใส่บันทึกประจำรุ่นภาษาไทย อังกฤษ และญี่ปุ่น (3 จาก 3 ภาษา) แล้วบันทึกเป็นร่าง App Bundle Explorer (อ่านอย่างเดียว): สิทธิ์ 18 รายการตรงกับ 2032 และ 2033 (READ_EXTERNAL_STORAGE และ CHECK_LICENSE เพิ่มจาก manifest) ไม่มี ACCESS_ADSERVICES_AD_ID หรือ ACCESS_ADSERVICES_ATTRIBUTION arm64-v8a, armeabi-v7a, x86_64 รองรับหน้าหน่วยความจำ 16 KB การเพิ่มประสิทธิภาพโค้ด DEX “สูง” ขนาดติดตั้งใหม่ 82 MB ขนาดอัปเดต 2.52 MB อุปกรณ์ Android ที่รองรับ 19,843
- หน้า “ดูตัวอย่างและยืนยัน” ขึ้น “พร้อมเปิดตัว” ไม่มีข้อผิดพลาดหรือคำเตือน อุปกรณ์ที่เลิกรองรับ 0 ทุกประเภท (โทรศัพท์ 12,734) เปอร์เซ็นต์การเปิดตัว 100 พร้อมใช้งานในประเทศเป้าหมายทั้งหมด หลังเจ้าของตอบ “ส่งตรวจเลย” ตรวจอีกครั้งว่า main ยังเป็น `74b981c5` และไฟล์มี SHA-256 เดิม กด “บันทึก” → “ไปที่ภาพรวม” → “ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ” → “ส่งการเปลี่ยนแปลงให้ตรวจสอบ”
- สถานะหลังส่ง (โหลดภาพรวมการเผยแพร่ใหม่): “การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ” เวอร์ชันที่ใช้งานจริง 2034 (1.0.0) “เริ่มการเปิดตัวเต็มรูปแบบ” Google กำลังตรวจด่วน “เหลืออีกไม่เกิน 14 นาที” ก่อนตรวจเนื้อหา การเผยแพร่ที่จัดการปิดอยู่ จึงเปิดตัวเองเมื่ออนุมัติ ยังไม่ได้ยืนยันผลการตรวจหรือทดสอบแอปที่ติดตั้งจาก Play
- วิธีย้อนกลับ: ระหว่างตรวจใช้ “นำการเปลี่ยนแปลงออก” ในภาพรวมการเผยแพร่ (2033 ใช้งานต่อ) หลังเผยแพร่ “หยุดการเปิดตัว” แล้วแก้ด้วยรุ่นที่เลขสูงกว่า เลขรุ่นถัดไปต้องสูงกว่า 2034

## สร้างและส่งรุ่น 2033 จาก main `3b001e53` ให้ Google Play ตรวจเพื่อเปิดตัวเต็มรูปแบบ — 21 ธันวาคม 2026

- เจ้าของขอ “เดี๋ยวพาอัปเดตให้หน่อย” พร้อมให้ตรวจงานที่ทำไว้ และยืนยัน “อนุญาตให้สร้างรุ่น 2033” กับ “อนุญาตให้เตรียมร่างและอัปโหลด” ในแทร็กใช้งานจริง โดยแยกการส่งตรวจออกไป รุ่น 2032 จาก main `b3f1cf00` ขึ้นสถานะพร้อมให้บริการและเปิดตัวเต็มรูปแบบใน Google Play วันที่ 20 ธ.ค. 2026 ใน 50 ประเทศและภูมิภาคเดิม
- งานใหม่หลัง 2032 ป้องกันหน้าเข้าสู่ระบบซ้อนเมื่อแตะเชื่อมต่อซ้ำ (#744) ป้องกันการแก้เบอร์หรือรหัสระหว่างรอ จำกัดความยาวตามประเทศและให้ลองใหม่เมื่อไม่ได้รับการตอบกลับ (#745) จัดลำดับประเภทบัญชี Instagram และ Facebook ให้ตรงกันทุกแพ็กเกจและให้เลือกผู้ชม TikTok ในหน้าเลือกช่องทางโดยไม่บังคับเปิดหน้าต่างทันที (#746) สิทธิ์แพ็กเกจเดิม ไม่มีการเลือกผู้ชมให้บัญชีที่ต้องเลือกเอง
- สร้างจาก main `3b001e53f048854dd2d1b8f43223ba1ce3a2cd19` ตรงกับ tree `af6fde52a8de2f2d663d5a4001851b008edf344c` ที่ตรวจในเครื่องครบ 19 ขั้นที่ head `028e46b4a94136f9154fe2824db712b67f8fb1f8` บนฐาน `2ab0a40e31076d565b8c1eef37d7c0516a0f92b4` ตาม[ผลตรวจ PR #746](https://github.com/NOI56/PostDeeMobile/pull/746#issuecomment-7894345978) API ผ่าน 7,309 ข้าม 252 รายการ Flutter ผ่าน 11,273 ข้าม 15 รายการ analyze ผ่าน ตัวตรวจ Staging ผ่าน 21 รายการ npm audit มีระดับต่ำ 1 และปานกลาง 2 รายการ GitHub CI และ iOS ปิดอยู่ ไม่มีการทดสอบฐานข้อมูลเสริม ใช้เครื่องจำลอง Android 14 และข้อมูลจำลองสำหรับงานหน้าจอ ยังไม่ได้ลองส่ง SMS จริง เข้าสู่ระบบบัญชีจริง ซื้อ โพสต์ หรือทดสอบโทรศัพท์ที่ติดตั้งรุ่นนี้จาก Play
- ใช้ `postdee-production.ps1 -Command build-appbundle --build-number=2033 --android-project-arg=postdeeClipGallery=true` ใน `E:\PostDeeBuild\prod-2033` มีเพียงไฟล์ Windows ที่ Flutter สร้าง 3 ไฟล์เปลี่ยน ลบสำเนาการตั้งค่าและกุญแจหลังสร้างแล้ว เก็บ AAB, mapping และ symbols ที่ `E:\PostDeeBuild\aab-prod-2033` ไฟล์ `D:\PostDeeMobile\output\play-store\postdee-2033.aab` SHA-256 `19fd43195a7196dd72d3878ca730c981a1ea3cd2df245e26233b43f7968645ee` ตรงกับต้นฉบับและสำเนาเก็บ ผล jarsigner ผ่าน คำเตือนเหมือน 2032 ใบรับรองอัปโหลด SHA-256 `1B:75:C5:A9:24:D1:2E:F0:76:50:DD:2A:EC:5D:C7:3A:A5:58:AE:04:C5:0A:C5:8E:F1:4F:7D:3D:28:C1:6C:9D`
- ตรวจแพ็กเกจ `com.postdee.postdee_mobile` 1.0.0 (2033) Firebase `postdee-3c163` min SDK 24, target SDK 36, arm64-v8a, armeabi-v7a และ x86_64 มีการตั้งค่าวัดผล TikTok ตรวจ R8 และไฟล์ที่ต้องเก็บให้ Crashlytics กับ Google sign-in ผ่าน อ่าน XML โดยตรงพบสิทธิ์ 17 รายการและข้อจำกัดเดิมตรงกันทั้ง 2032 และ 2033 รวม READ_MEDIA_VIDEO และ AD_ID รายการ 16 ข้อที่ได้จากการอ่านทีละบรรทัดของทั้งสองรุ่นตก READ_EXTERNAL_STORAGE ที่เขียนแยกบรรทัดและจำกัดถึง SDK 32
- Render Production `dep-dciep58n74is7382rshg` ที่ `651315de` ยัง Live ใช้ 1 instance ปิด auto-deploy ฐานข้อมูลไม่มี IP ภายนอกในรายการอนุญาต health และ ready ได้ 200 ฐานข้อมูลกับคิวพร้อม โค้ด apps/api ตรงกับทั้ง Production และ Staging (`c9cbbc1f`) ไม่มี migration หรือการ deploy ใหม่ เว็บ postdee.app ยังให้บริการ main.dart.js ที่ตรงกับบันทึกวันที่ 18 ธ.ค. (`651315de`) ไม่ได้เปลี่ยนเว็บไซต์ การตั้งค่าบริการ ราคา ผลิตภัณฑ์ ประเทศ หรือข้อมูลหน้าร้าน
- บันทึกร่างแทร็กใช้งานจริง `2033 (1.0.0)` ใน Google Play พร้อมบันทึกประจำรุ่นภาษาไทย อังกฤษ และญี่ปุ่น ส่วนขยาย Chrome แนบไฟล์ไม่ได้ จึงใช้หน้าต่างเลือกไฟล์ของ Windows ในช่วงเตรียมร่างมีไฟล์ 2032 ซ้ำที่ Play ปฏิเสธ นำเฉพาะรายการที่ไม่ผ่านออกแล้ว Play รับ `postdee-2033.aab` และยืนยันการบันทึกร่าง ตรวจรายละเอียดใน Play ตรงกันทั้ง 2032 และ 2033 รวมสิทธิ์ 18 รายการ (มี CHECK_LICENSE เพิ่มจาก XML) ไม่มี ACCESS_ADSERVICES_AD_ID หรือ ACCESS_ADSERVICES_ATTRIBUTION รองรับอุปกรณ์ 19,815 รายการเท่ากัน ทุกประเภทมีจำนวนที่เลิกรองรับ 0 ไม่พบแบบฟอร์มสิทธิ์ใหม่หรือข้อผิดพลาดที่ขวางการส่งตรวจ
- เจ้าของเห็นข้อความประจำรุ่นและยืนยัน “ส่งตรวจและเปิด 100% เมื่ออนุมัติ” ตรวจอีกครั้งว่า main ยังเป็น `3b001e53` และไฟล์มี SHA-256 เดิม ตั้งเปิดตัว 100% ทุกประเทศเป้าหมายทั้ง 50 แห่ง บันทึกแล้วส่งเฉพาะการเปลี่ยนแปลง 1 รายการจากหน้าภาพรวมการเผยแพร่ใน Play Console หลังส่งระบบแสดง “การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ” สำหรับ 2033 “เริ่มการเปิดตัวเต็มรูปแบบ” ขณะบันทึก Google กำลังตรวจเบื้องต้นก่อนตรวจเนื้อหาอัตโนมัติ การเผยแพร่ที่จัดการปิดอยู่ จึงเปิดตัวอัตโนมัติเมื่ออนุมัติ ยังไม่ได้ยืนยันว่าอนุมัติหรือเผยแพร่แล้ว

## ส่งรุ่น 2032 ให้ Google Play ตรวจเพื่อเปิดตัวเต็มรูปแบบในแทร็กใช้งานจริง — 20 ธันวาคม 2026

- เจ้าของลากไฟล์ `postdee-2032.aab` เข้า Play Console และแจ้งว่า “ลากแล้ว” หลังตรวจไฟล์และแสดงข้อความประจำรุ่น เจ้าของยืนยัน “ส่งตรวจและเปิด 100% เมื่ออนุมัติ” โดยทราบว่ายังไม่ได้ทดสอบความลื่นบน OPPO A15 จริง
- บันทึก App Bundle `2032 (1.0.0)` ในร่างเดิม โค้ดจาก main `b3f1cf00579d0c3365420cde86141d1a5e97f6c0` SHA-256 ของไฟล์ต้นทาง `79eb64a4db822789567c1886e1768c5db37b747bdfada8caf7b83e336bb7c672` ตรงกับไฟล์ที่สร้างไว้ หลังสร้างจนถึงตอนส่ง main เปลี่ยนเฉพาะบันทึกการสร้าง (#742)
- เทียบรายละเอียด App Bundle ใน Play ระหว่าง 2031 กับ 2032 โดยตรง ทั้งคู่แสดงสิทธิ์ 18 รายการตรงกันทุกข้อ มี READ_MEDIA_VIDEO และ AD_ID ไม่มี ACCESS_ADSERVICES_AD_ID หรือ ACCESS_ADSERVICES_ATTRIBUTION สองรายการที่ Play แสดงเพิ่มจากรายการ 16 ข้อที่เก็บจาก manifest ในเครื่องทั้งสองรุ่นคือ READ_EXTERNAL_STORAGE และ CHECK_LICENSE รองรับ arm64-v8a, armeabi-v7a และ x86_64 ระดับ API 24 ขึ้นไป เป้าหมาย 36 ไม่มีอุปกรณ์ที่เสียการรองรับ และไม่มีแบบฟอร์มสิทธิ์ใหม่ให้กรอก
- ตรวจบันทึกประจำรุ่นครบ 3 ภาษา (ไทย อังกฤษ ญี่ปุ่น) ข้อความไทยคือ “ปรับปรุงการเล่นวิดีโอตัวอย่างบน Android บางรุ่น หากเปิดสำเนาสำหรับดูตัวอย่างไม่ได้ แอปจะกลับไปเล่นคลิปต้นฉบับ และดูตัวอย่างหน้าปกได้ทุกช่องทาง”
- ใน Play Console เลือกเปิดตัว 100% ในประเทศและภูมิภาคเป้าหมายเดิมทั้ง 50 แห่ง ส่งรายการเดียวจากภาพรวมการเผยแพร่ หลังส่งระบบแสดง “การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ” สำหรับ 2032 “เริ่มการเปิดตัวเต็มรูปแบบ” ขณะบันทึก Google กำลังตรวจเบื้องต้นและจะส่งต่อไปตรวจเนื้อหาอัตโนมัติ การเผยแพร่ที่จัดการปิดอยู่ จึงเปิดตัวอัตโนมัติหลังผ่านการอนุมัติ ยังไม่ได้ยืนยันการเปิดตัวหรือทดสอบแอปที่ติดตั้งจาก Play ไม่มีการเปลี่ยนหน้าร้าน ราคา ประเทศ ผลิตภัณฑ์ ผู้ทดสอบ หรือเซิร์ฟเวอร์

## สร้างแอปรุ่น 2032 จาก main `b3f1cf00` และบันทึกฉบับร่างใน Google Play — 20 ธันวาคม 2026

- เจ้าของขอ “รวมโค้ดเป็นตัวล่าสุดทั้งหมดให้หน่อยที่เคยออกแบบหรือแก้ไขไว้” และ “พาอัปเดตขึ้น Google Play ให้หน่อย” เมื่อแจ้งว่า GitHub Actions ปิดอยู่และยังไม่มี OPPO A15 ให้ลอง เจ้าของตอบ “อนุญาตเมื่อผลในเครื่องผ่านครบ” สำหรับการรวมและสร้างไฟล์ และ “ต่อเลย” สำหรับการเตรียมฉบับร่างในแทร็กใช้งานจริง
- รุ่นก่อนหน้า 2031 (`489ef571`) เปิดตัวเต็มรูปแบบใน 50 ประเทศและภูมิภาค รุ่นนี้เพิ่มการดูตัวอย่างหน้าปกทุกช่องทาง (#740) ปรับการเล่นบน MediaTek ที่ใช้ Android 10 และการเลือกสำเนาขนาดเล็กสำหรับดูตัวอย่าง (#741) ถ้าสำเนาที่สร้างเพื่อลดอาการกระตุกเปิดไม่ได้ แอปกลับไปเล่นต้นฉบับโดยไม่ขอสำเนาซ้ำ ไฟล์สำหรับโพสต์ยังใช้ต้นฉบับ
- ตรวจในเครื่องครบ 19 ขั้นตาม CI ที่ head `76619e4f89ea2b0fe773d3df8d31428ac3a50aa2` บนฐาน `3efec91e23363aee417d29ed3020812e94ce9dac` ตาม[ผลตรวจใน PR #741](https://github.com/NOI56/PostDeeMobile/pull/741#issuecomment-7872634904) ผล API ผ่าน 7,309 ข้าม 252 รายการ, npm audit ระดับต่ำ 1 และปานกลาง 2 รายการ, Flutter ผ่าน 11,261 ข้าม 15 รายการ, analyze ไม่พบปัญหา, ตัวตรวจ Staging ผ่าน 21 รายการ และ Android unit ผ่าน 95 รายการ ไม่ได้เปิด workflow GitHub หรือสร้าง iOS
- ทดสอบ Staging 10348 ด้วยคลิปจำลองบน Android 14 x86_64 ทั้ง ImageReader และ SurfaceTexture ผ่านทั้งสองรอบ กรณีสำเนาหายขอสำเนาครั้งเดียวแล้วต้นฉบับเล่นต่อได้ ยังไม่ได้วัดความลื่นบน OPPO A15 (CPH2185) จริง ไม่มีเครื่องต่ออยู่ และ Google Cloud CLI ยังไม่ได้ลงชื่อเข้าใช้ จึงไม่ได้ใช้โควตา Test Lab
- สร้างด้วย `postdee-production.ps1 -Command build-appbundle --build-number=2032 --android-project-arg=postdeeClipGallery=true` ใน `E:\PostDeeBuild\prod-2032` จาก main `b3f1cf00579d0c3365420cde86141d1a5e97f6c0` ตรงกับ tree ที่ทดสอบ `1fefae291b08032e21474b583f5c851f3e371414` มีเพียงไฟล์ที่ Flutter สร้างสำหรับ Windows 3 ไฟล์เปลี่ยนในพื้นที่สร้าง ลบสำเนาไฟล์ตั้งค่าและกุญแจหลังสร้างแล้ว
- เก็บ AAB, mapping และ symbols ที่ `E:\PostDeeBuild\aab-prod-2032` ไฟล์สำหรับอัปโหลด `D:\PostDeeMobile\output\play-store\postdee-2032.aab` มี SHA-256 `79eb64a4db822789567c1886e1768c5db37b747bdfada8caf7b83e336bb7c672` ตรงกัน ลายเซ็นตรวจผ่าน ผลและคำเตือนของ jarsigner ตรงกับ 2031 ใบรับรองอัปโหลด SHA-256 `1B:75:C5:A9:24:D1:2E:F0:76:50:DD:2A:EC:5D:C7:3A:A5:58:AE:04:C5:0A:C5:8E:F1:4F:7D:3D:28:C1:6C:9D`
- แพ็กเกจ `com.postdee.postdee_mobile` 1.0.0 (2032) ใช้ Firebase `postdee-3c163`, min SDK 24, target SDK 36 มี arm64-v8a, armeabi-v7a และ x86_64 สิทธิ์ 16 รายการตาม manifest เท่ากับ 2031 รวม READ_MEDIA_VIDEO และ AD_ID มีการตั้งค่าวัดผล TikTok ตรวจ R8 และ resource ของ Crashlytics กับ Google sign-in แล้ว
- API Production ยังเป็น `651315de` (deploy `dep-dciep58n74is7382rshg`) โค้ด API ตรงกับรุ่นนี้ ไม่มี migration ใหม่ ตรวจ health และ ready ได้ 200 ฐานข้อมูลและคิวพร้อมใช้งาน ไม่ได้ deploy เซิร์ฟเวอร์ เปลี่ยนราคา ประเทศ หรือการตั้งค่าบริการ ไม่ได้ทดสอบซื้อ โพสต์จริง หรือเข้าสู่ระบบจากแอปที่ติดตั้งผ่าน Play
- Google Play ยืนยันว่าบันทึกฉบับร่างชื่อ `2032 (1.0.0)` ในแทร็กใช้งานจริงพร้อมบันทึกประจำรุ่นภาษาไทย อังกฤษ และญี่ปุ่นแล้ว ขณะบันทึกยังไม่ได้แนบไฟล์เพราะส่วนขยาย Chrome ไม่มีสิทธิ์เข้าถึงไฟล์ในเครื่อง ยังต้องตรวจ Bundle ใน Play หลังอัปโหลด และให้เจ้าของยืนยันสัดส่วนการเปิดตัวก่อนส่งตรวจ การเผยแพร่ที่จัดการปิดอยู่ ไม่มีการส่งตรวจหรือเปิดตัวรุ่นนี้ในขั้นนี้

## สร้างแอปรุ่น 2030 จาก main `651315de` (Merge PR #737) และส่งเข้ารับการตรวจสอบ (แทร็ก Production เปิด 100%) — 18 ธันวาคม 2026

- **ที่มา:** หลังผมรายงานผลตรวจความพร้อม (โค้ดผ่าน ยังไม่ได้ลองบนมือถือ) เจ้าของสั่ง "พาอัปเดตเลย ให้เป็นโค้ดตัวล่าสุดเลยอะไรที่มีเคยแก้ก็ขึ้นอัปเดตให้หมด"; หลังผมถาม "พอคุณลากไฟล์เสร็จ ให้ผมใส่ข้อความและส่งรุ่น 2030 เข้ารับการตรวจของ Google ไหมครับ?" เจ้าของตอบ "ลากแล้ว ส่งตรวจเลย"
- **งานหลังรุ่น 2029 (`2506f30e`) ที่อยู่ในรุ่นนี้:** คอมเมนต์แรกและโน้ตถึงตัวเองของช่องทางแจ้งเตือน (#731, ช่องทางแจ้งเตือนยังปิดบน Production); การ์ดตรวจทานของช่องทางแจ้งเตือนไม่ขึ้นบรรทัดบัญชีสีแดง (#732); คอมเมนต์แรกอัตโนมัติบน Instagram มืออาชีพ เพจ Facebook, TikTok, YouTube Shorts และ Threads (#733, #734) พร้อมการตรวจว่าคอมเมนต์ขึ้น การปักหมุดบน TikTok และการแจ้งเตือนเมื่อไม่ขึ้น (#735); หน้าสร้างโพสต์นับช่องทางแบบ x/y เหมือนหน้าหลัก (#736); พรีวิวคลิปรอให้งานเตรียมไฟล์เบื้องหลังหยุดก่อนเปิด ลองเปิดเองอีกครั้งหนึ่งครั้ง และส่งรายงาน `preview_open_failed` เมื่อยังเปิดไม่ได้ (#737)
- **API Production:** อัปเดตเป็น `651315de` ก่อนส่งรุ่นนี้ (หัวข้อ API ด้านล่าง); โค้ดแอปนี้ใช้กับ API เดิม `a2d62a6f` ได้ด้วย เพราะส่ง `firstComment` เฉพาะช่องทางที่การเชื่อมต่อบอก `firstCommentEnabled` ซึ่ง API เดิมไม่เคยส่ง
- **การตรวจก่อนสร้าง (workflow `CI` ของ GitHub ยังปิดอยู่ตามที่เจ้าของสั่ง):** โค้ดของ `651315de` เท่ากับ head ที่ PR #737 รันครบ 19 ขั้นของ `ci.yml` ในเครื่อง (`ed01e162`; API 7,309 ผ่าน, Flutter 11,220 ผ่าน, `flutter analyze` ไม่มีปัญหา); ไม่มีการเปลี่ยน `apps/mobile/android`, `pubspec.yaml`, `apps/mobile/tool` หรือค่าตั้งการ build ตั้งแต่รุ่น 2029
- **แอปรุ่น 2030:**
  - สร้างใน worktree แยก `E:/PostDeeBuild/prod-2030` แบบ detached ที่ `651315deac58abee1f9842180e03084f1a415e0e` (tree `7511c3c1b8b960ba7a356ab3203ee4825f022be4`; `.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วยสคริปต์ `E:/PostDeeBuild/prod-2030-build.ps1` (สำเนาของสคริปต์รุ่น 2029 เปลี่ยนแค่เลขรุ่นและโฟลเดอร์; `TEMP`/`TMP` อยู่บน E: เพราะ C: เหลือ 1.7 GB): `postdee-production.ps1 -Command build-appbundle --build-number=2030 --android-project-arg=postdeeClipGallery=true`
  - versionCode 2030 / versionName 1.0.0 แพ็กเกจ `com.postdee.postdee_mobile` เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` (เดียวกับรุ่น 2029)
  - สิทธิ์ใน manifest เท่ารุ่น 2029 ทุกตัว (ไฟล์ `permissions.txt` ของสองรุ่นตรงกัน รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`)
  - ตรวจใน `libapp.so`: ชี้ API `postdee-api.onrender.com` ไม่มีที่อยู่ Staging; จำนวนคำ `localhost` (1) และ `127.0.0.1` (2) เท่ารุ่น 2029; `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`; `configuration.txt` ไม่มีบรรทัด `-dontoptimize`
  - SHA-256 `7e5a136c9391497900faa24ce4e9cfc704da8a5c9393b545ff3d991e7f1b3b44` (183,189,199 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2030`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2030.aab`; ข้อความประจำรุ่นอยู่ที่ `output/play-store/release-2030-notes.md`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ (สคริปต์รายงาน "secret copies left in build worktree: 0")
- **แทร็ก Production (เบราว์เซอร์ในแอป ลงชื่อเข้าใช้ Play Console อยู่แล้ว):** ผมเปิดหน้าสร้างรุ่น releases/7 เจ้าของลาก `postdee-2030.aab` เข้าเอง (ไฟล์ใหญ่เกินเครื่องมืออัปโหลดของผมที่รับได้ 10 MB; Play อัปโหลด 15:35 น.); ชื่อรุ่น "2030 (1.0.0)" ที่ Play ตั้งให้; บันทึกประจำรุ่นชุด "มีคอมเมนต์แรก" จาก `output/play-store/release-2030-notes.md` ครบ 3 ภาษา (th, en-US, ja-JP); รุ่น 2029 "ไม่รวม"; หน้า "ดูตัวอย่างและยืนยัน" ขึ้น "พร้อมเปิดตัว" ไม่มีข้อผิดพลาดหรือคำเตือน อุปกรณ์ที่รองรับเท่าเดิมทุกประเภท (โทรศัพท์ 12,742, ไม่รองรับเพิ่ม 0) ขนาดติดตั้งใหม่ 82 MB; เปอร์เซ็นต์การเปิดตัว 100 ทุกประเทศเป้าหมาย (เหมือนรุ่น 2027-2029); กด "บันทึก" → "ไปที่ภาพรวม" → "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" → "ส่งการเปลี่ยนแปลงให้ตรวจสอบ"
- **สถานะหลังส่ง (โหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ": เวอร์ชันที่ใช้งานจริง 2030 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ; Play ขึ้น "กำลังตรวจสอบด่วนสำหรับปัญหาที่พบได้ทั่วไป ... เหลืออีกไม่เกิน 14 นาที" ก่อนส่งต่อเข้าการตรวจเนื้อหา; การเผยแพร่ที่จัดการยังปิดอยู่ จึงเผยแพร่เองเมื่อผ่านการตรวจ
- **App Bundle Explorer (อ่านอย่างเดียว):** 2030 (1.0.0) "ใช้งานอยู่" อัปโหลด 15:35 น.; สิทธิ์ 18 รายการ เท่ารุ่น 2029; API 24+ SDK เป้าหมาย 36; แพลตฟอร์ม arm64-v8a, armeabi-v7a, x86_64; รองรับหน้าหน่วยความจำ 16 KB; การเพิ่มประสิทธิภาพโค้ด DEX "สูง" (R8 โหมดเต็ม); ขนาดอัปเดตจากรุ่นก่อน 2.79 MB
- **วิธีย้อนกลับ:** ระหว่างตรวจ "นำการเปลี่ยนแปลงออก" ในภาพรวมการเผยแพร่ (รุ่น 2029 ยังให้บริการอยู่จนกว่า 2030 ผ่าน); หลังเผยแพร่ "หยุดการเปิดตัว" ได้ (เครื่องที่อัปเดตแล้วยังเก็บรุ่น 2030 ไว้) และแก้ด้วยรุ่นใหม่ที่เลขสูงกว่า
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ผลการตรวจของ Google ยังไม่ได้เช็ก; ยังไม่ได้ลองโค้ดชุดนี้บนมือถือจริงหรือมือถือจำลอง (การแก้พรีวิว #737 และการนับช่องทาง #736 ผ่านแค่เทสต์); ยังไม่ได้ลองคอมเมนต์แรกกับโพสต์จริง; ยังไม่ได้อัปเดตจาก Play บนมือถือ
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2030

## อัปเดตเว็บไซต์ `postdee.app` เป็น main `651315de` (คอมเมนต์แรก การนับช่องทาง x/y และพรีวิว) — 18 ธันวาคม 2026

- **ที่มา:** คำสั่งเดียวกับหัวข้อ API ด้านล่าง ("พาอัปเดตเลย ให้เป็นโค้ดตัวล่าสุดเลยอะไรที่มีเคยแก้ก็ขึ้นอัปเดตให้หมด"); ระบบอนุญาตของ Claude Code บล็อกการอัปโหลดสองครั้ง แล้วเจ้าของกดอนุญาตคำสั่งนั้นหนึ่งครั้ง; อัปโหลดหลัง API Production เป็น `651315de` แล้ว ให้โค้ดเว็บตรงกับเซิร์ฟเวอร์
- **Build:** ใน worktree `E:/PostDeeBuild/prod-2030` (detached ที่ `651315deac58abee1f9842180e03084f1a415e0e`, ที่เดียวกับที่สร้างแอปรุ่น 2030) `flutter build web --release --no-pub` ด้วย `production.local.json` ของ root checkout และ `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; `main.dart.js` 8,424,518 ไบต์ SHA-256 `e0fb5306e2b2bd61…` มีที่อยู่ API แค่ `postdee-api.onrender.com` ไม่มี `api-staging` และไม่มีคำว่า `STAGING`; โฟลเดอร์อัปโหลด `E:/PostDeeBuild/web-prod-2030-upload` พร้อม `_headers` ชุดเดิม
- **จุดย้อนกลับ:** Cloudflare Pages `postdee-web` deployment `b766d620` (main `8fe22362`, `main.dart.js` `9d08ca51aad3b164…` ที่ `postdee.app` เสิร์ฟอยู่ก่อนอัปโหลด)
- **อัปโหลด:** เช็กว่า deployment ล่าสุดยังเป็น `b766d620` แล้ว `wrangler pages deploy` (4.169.0) ติดป้าย commit `651315de`: deployment `9d3a8b23` (3 ไฟล์ใหม่ 233 ไฟล์มีอยู่แล้ว) เมื่อ 18 ธ.ค. ราว 15:26 น. (08:26 UTC)
- **ตรวจ:** `main.dart.js` SHA-256 `e0fb5306e2b2bd61…` ตรงกับไฟล์ที่ build ทั้ง `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` และ `9d3a8b23.postdee-web.pages.dev`; `/`, `main.dart.js` และ `/app/` ตอบ 200 พร้อม `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ทั้งสี่ host; ในเบราว์เซอร์ หน้าแรกของ `postdee.app` ขึ้นครบและไม่มี error ใน console, `/app/` เปิดหน้าหลักของบัญชีที่ลงชื่อเข้าใช้อยู่ในเบราว์เซอร์ในแอปและโหลดข้อมูลจาก API ได้ ไม่มีแถบ STAGING และไม่มี error; ลิงก์เก่า `/#/calendar` จบที่ `/app/` (หน้าเข้าสู่ระบบ หรือหน้าหลักเมื่อลงชื่อเข้าใช้อยู่) ไม่ใช่ `/app/#/calendar` ตามที่ `postdee-web-deploy` คาดไว้ แต่ deployment เดิม `b766d620` ก็จบที่ `/app/` เหมือนกัน จึงไม่ใช่ผลของรุ่นนี้
- **ผลต่อลูกค้า:** สมาชิกที่โพสต์ผ่าน PostProxy (แพ็กเกจที่ชำระเงิน) ใส่คอมเมนต์แรกบนเว็บได้; หน้าสร้างโพสต์นับช่องทางแบบ x/y เหมือนหน้าหลัก
- **ไม่ได้ทำ / ไม่ได้แตะ:** environment variable, ฐานข้อมูล, Firebase, กฎ CORS, DNS; ยังไม่ได้โพสต์หรือใส่คอมเมนต์แรกจริงบนเว็บ (เป็นของเจ้าของบัญชี)
- **วิธีย้อนกลับ:** Cloudflare Pages: Rollback `postdee-web` ไป deployment `b766d620` ทำได้ในไม่กี่นาที

## API Production เป็น main `651315de`: คอมเมนต์แรกอัตโนมัติ และการตรวจว่าคอมเมนต์แรกขึ้น — 18 ธันวาคม 2026

- **ที่มา:** หลังผมรายงานผลตรวจความพร้อมของแอปรุ่นถัดไป เจ้าของสั่ง "พาอัปเดตเลย ให้เป็นโค้ดตัวล่าสุดเลยอะไรที่มีเคยแก้ก็ขึ้นอัปเดตให้หมด" (เซิร์ฟเวอร์ แอปบน Google Play และเว็บไซต์); ระบบอนุญาตของ Claude Code บล็อก `trigger_deploy` สองครั้ง แล้วเจ้าของกดอนุญาตการเรียกนั้นหนึ่งครั้ง
- **ขอบเขต:** `apps/api` ที่ต่างจาก Production เดิม (`a2d62a6f`) มี PR #731 (คอมเมนต์แรกและโน้ตถึงตัวเองของช่องทางแจ้งเตือน เก็บใน `platformSettings`), #733 (คอมเมนต์แรกอัตโนมัติของ Instagram มืออาชีพและเพจ Facebook, `firstCommentEnabled` ใน `GET /social-connections`, `409 FIRST_COMMENT_NOT_AVAILABLE`), #734 (TikTok, YouTube Shorts และ Threads) และ #735 (ตรวจว่าคอมเมนต์แรกขึ้น ปักหมุดบน TikTok และ push `first_comment_not_posted` / `first_comment_unconfirmed`); #732, #736 และ #737 แก้แต่แอป
- **การตรวจก่อน deploy (workflow `CI` ของ GitHub ยังปิดอยู่ตามที่เจ้าของสั่ง):** โค้ดของ `651315de` เท่ากับ head ที่ PR #737 รันครบ 19 ขั้นของ `ci.yml` ในเครื่อง (`ed01e162` บน main `1d39116c`; API 7,309 ผ่าน, Flutter 11,220 ผ่าน; หลักฐานอยู่ในความเห็นของ PR #737); งาน #731-#735 อยู่บน Staging แล้ว และเดินทดสอบบนมือถือจำลองกับ PostProxy จำลองผ่านเมื่อ 18 ธ.ค.
- **Environment:** ไม่มีค่าใหม่ (`apps/api/src/config/env.ts`, `render.yaml` และ `docs/RENDER_ENVIRONMENT_KEYS.md` ไม่เปลี่ยนตั้งแต่ `a2d62a6f`); ไม่ได้แก้ environment variable
- **ฐานข้อมูล:** migration 1 ตัว `20261218120000_first_comment_checks` เพิ่มคอลัมน์ที่ว่างได้หรือมีค่าเริ่มต้นใน `PlatformPublish` และ index หนึ่งตัว (เพิ่มอย่างเดียว ไม่ย้ายข้อมูล) จึงไม่ export ฐานข้อมูลก่อน
- **จุดย้อนกลับ:** `dep-dchr1f5bedkc73ft935g` (main `a2d62a6f`)
- **Deploy:** เช็ก `git ls-remote origin refs/heads/main` = `651315de` และ deploy ล่าสุดยังเป็น `dep-dchr1f5bedkc73ft935g` แล้วใช้ `trigger_deploy`: [`dep-dciep58n74is7382rshg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dciep58n74is7382rshg) commit `651315de` (Merge PR #737, trigger `api`) เริ่ม 15:19:33 น. Live 18 ธ.ค. 15:21:25 น. (08:21:25 UTC); หลัง deploy `autoDeployTrigger` ยังเป็น `off`, 1 instance, ไม่ถูกระงับ
- **ตรวจหลัง deploy:** log: "70 migrations found", "Applying migration `20261218120000_first_comment_checks`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `Free plan publisher: postpeer`, `AI caption slots` 3, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และไม่มีบรรทัด error หรือ warn; `Proxy chain shape` `resolved` 2 เท่ากับตำแหน่งของ `cf-connecting-ip` (2); `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ที่ไม่มี token ตอบ 401; `/ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` ตอบ 200 HTML
- **ลูกค้าเห็นอะไร:** แอปรุ่น 2029 ที่ติดตั้งอยู่ไม่เปลี่ยน (ไม่มีช่องคอมเมนต์แรก); สมาชิกที่โพสต์ผ่าน PostProxy (แพ็กเกจที่ชำระเงิน) จะใส่คอมเมนต์แรกได้เมื่อใช้แอปรุ่น 2030 หรือเว็บไซต์รุ่นเดียวกัน; ช่องทางแจ้งเตือนยังปิด (`REMINDER_CHANNELS` ไม่มีค่า = `off`) จึงไม่มีโน้ตถึงตัวเอง
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่เคยลองคอมเมนต์แรกกับโพสต์จริงบนบัญชีจริง (ยังไม่รู้ว่า PostProxy รายงานคอมเมนต์ที่ตัวเองโพสต์เป็น `published` หรือ `synced`); ไม่ได้แก้ webhook ของ PostProxy; ไม่ได้ export ฐานข้อมูล
- **วิธีย้อนกลับ:** Rollback ไป `dep-dchr1f5bedkc73ft935g` ใน Render Dashboard; คอลัมน์ใหม่ค้างอยู่ได้ (โค้ดเก่าไม่อ่าน) แต่โค้ดก่อน PR #731 (`5c6278e0`) ตรวจคีย์ของ `platformSettings` แบบตรงตัว เมื่อมีโพสต์ที่เก็บ `firstComment` แล้ว ต้องลบคีย์นั้นออกจากโพสต์ที่ยังไม่ส่งก่อนย้อนกลับ ไม่อย่างนั้นโพสต์เหล่านั้นจะอ่านไม่ได้

## อัปเดตเว็บไซต์ `postdee.app` เป็น main `8fe22362` (กลับมา build จาก main) — 17 ธันวาคม 2026

- **ที่มา:** หลังอัปเดต API Production เป็น `a2d62a6f` ผมถาม "ให้ผมอัปเดตเว็บไซต์ postdee.app เป็นโค้ดล่าสุดด้วยเลยไหมครับ?" เจ้าของตอบ "ได้"
- **ขอบเขต:** ตอนนี้ API Production เท่ากับ main แล้ว จึง build จาก `origin/main` `8fe22362e2a5ed7720d930ccdd407e411b542eb9` ได้โดยตรง (ไม่ต้องใช้ branch `ee08a577` แบบรอบ 16 ธ.ค.); โค้ดแอปเท่ากับ head ที่ PR #725 รันครบ 19 ขั้นของ `ci.yml` (`e1ddc903`) ต่างกันแค่เอกสาร; งานที่ขึ้นเว็บรอบนี้คือทุกอย่างบน main หลัง `fd12b11e`/`ee08a577` เช่น #697-#712 ฝั่งเว็บ, ถามประเภทบัญชี Instagram/Facebook ก่อนเชื่อม (#717), ช่องทางแจ้งเตือนในแอป (#719, #720 ซ่อนอยู่เพราะ `REMINDER_CHANNELS` ปิด), ชนิดบัญชี Instagram/Facebook (#722 ขึ้นเฉพาะเมื่อมีบัญชีชนิดนั้น), อีเมลและ SMS ตอนเข้าสู่ระบบตามภาษาของเว็บ (#724) และตั้งค่าช่องทางทันทีที่เลือก (#725)
- **Build:** worktree แยก `E:/PostDeeBuild/web-prod-8fe22362` (detached ที่ `8fe22362`, `.tools` เป็น junction) `flutter build web --release --no-pub` ด้วย `production.local.json` ของ root checkout และ `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; `main.dart.js` 8,379,879 ไบต์ SHA-256 `9d08ca51aad3b164…` มีที่อยู่ API แค่ `postdee-api.onrender.com` ไม่มี `api-staging` และไม่มีคำว่า `STAGING`; `_headers` ชุดเดิม (`noindex, nofollow`, `nosniff`, `strict-origin-when-cross-origin`, `DENY`, `no-cache`); เทียบกับไฟล์ที่เสิร์ฟอยู่ก่อนอัปโหลด `manifest.json`, `site/site.css` และ `version.json` เหมือนเดิม ส่วน `index.html` และ `site/copy.js` เพิ่มบรรทัด "ซื้อบัญชีเพิ่มได้ 1 บัญชี" (Pro) และ "5 บัญชี" (Business) ในการ์ดแพ็กเกจของหน้าแรก (commit `6cabd02a` ของ PR #663 ที่ build `ee08a577` ไม่มี ตรงกับกติกาที่เปิดขายอยู่)
- **จุดย้อนกลับ:** Cloudflare Pages `postdee-web` deployment `8245adee` (build `ee08a577`, `main.dart.js` `3aed3e17304562c9…` ที่ `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟอยู่ก่อนอัปโหลด)
- **อัปโหลด:** เช็กว่า deployment ล่าสุดยังเป็น `8245adee` แล้ว `wrangler pages deploy` (4.169.0) ติดป้าย commit `8fe22362`: deployment `b766d620` (9 ไฟล์ใหม่ 227 ไฟล์มีอยู่แล้ว) เมื่อ 17 ธ.ค. ราว 17:07 น. (10:07 UTC)
- **ตรวจ:** `main.dart.js` SHA-256 `9d08ca51aad3b164…` ตรงกับไฟล์ที่ build ทั้ง `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` และ `b766d620.postdee-web.pages.dev`; `/`, `main.dart.js` และ `/app/` ตอบ 200 พร้อม `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ทั้งสาม host; ในเบราว์เซอร์ของแอป Claude หน้าแรกขึ้นพร้อมบรรทัดซื้อบัญชีเพิ่มสองบรรทัด ไม่โหลด `main.dart.js` และไม่มี error ใน console; ลิงก์เก่า `/#/calendar` ถูกส่งไป `/app/`; เบราว์เซอร์นั้นล็อกอินบัญชีของเจ้าของ (แพ็กเกจ Basic) ค้างไว้ `/app/` จึงเปิดหน้าหลักด้วยข้อมูลจริงจาก API Production ไม่มีแถบ STAGING และไม่มี error ใน console; ผมดูอย่างเดียว ไม่ได้กดอะไรในบัญชี
- **ผลต่อลูกค้า:** เว็บได้ทุกอย่างที่แอปรุ่น 2029 มี (ตามขอบเขตด้านบน) ยกเว้นงานที่ทำได้บนมือถือเท่านั้น; สมาชิกแพ็กเกจที่ชำระเงินจะเห็นตัวเลือก "ผ่าน Facebook" ตอนเชื่อม Instagram บนเว็บ (ยังไม่เคยลองกับบัญชีจริง); แพ็กเกจ เครดิต และราคาไม่เปลี่ยน
- **ไม่ได้ทำ / ไม่ได้แตะ:** API (ขึ้นไปแล้วในหัวข้อถัดไป), environment variable, ฐานข้อมูล, Firebase, กฎ CORS, DNS และ Play Console; ยังไม่ได้ลองเชื่อมช่องทางหรือโพสต์จริงบนเว็บ (เป็นของเจ้าของ); ยังค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ
- **วิธีย้อนกลับ:** Cloudflare Pages: Rollback `postdee-web` ไป deployment `8245adee` ทำได้ในไม่กี่นาที

## API Production เป็น main `a2d62a6f`: ช่องทางแจ้งเตือนบนเซิร์ฟเวอร์ (ปิดอยู่), Instagram ผ่าน Facebook และ migration ของช่องทางแจ้งเตือน — 17 ธันวาคม 2026

- **ที่มา:** หลังส่งรุ่น 2029 เข้าตรวจ ผมสรุปว่าฟีเจอร์ที่ต้องใช้เซิร์ฟเวอร์ใหม่ "จะเห็นได้ก็ต่อเมื่ออัปเดตเซิร์ฟเวอร์ Production ก่อน ซึ่งต้องถามคุณแยกอีกรอบ" เจ้าของตอบ "อัพเดทเลย"; ผมขอให้ล็อกอิน Render ในเบราว์เซอร์ของแอปเพื่อ export ฐานข้อมูลก่อน เจ้าของตอบ "ฉันอยู่ข้างนอก"; ผมถาม "ให้ผมอัปเดตเซิร์ฟเวอร์ Production ตอนนี้เลยโดยไม่ต้องสำรองแบบกดเอง (พึ่งระบบย้อนเวลา 3 วันของ Render แทน) ไหมครับ?" เจ้าของตอบ "ได้"
- **ขอบเขต:** `apps/api` ที่ต่างจาก Production เดิม (`612f0d8d`) มี PR #697 (log การลองสร้างโพสต์ซ้ำของ PostProxy), #701 (sync สถิติเจอโพสต์ที่ถูกลบที่ PostProxy), #702 (ลบโค้ดที่ไม่ใช้), #712 (เชื่อม Instagram ผ่าน Facebook: รายการ `INSTAGRAM_REELS` ส่ง `facebookLoginAvailable` เมื่อสมาชิกใช้ PostProxy), #718 (ช่องทางแจ้งเตือนบนเซิร์ฟเวอร์ ปิดด้วย `REMINDER_CHANNELS`), #721 (Instagram ส่วนตัว โปรไฟล์ Facebook และกลุ่ม Facebook เป็น platform ของตัวเอง) และเอกสารกฎหมายที่สร้างใหม่; โค้ด `apps/api` ของ `a2d62a6f` เท่ากับ head ที่ PR #725 รันครบ 19 ขั้นของ `ci.yml` ในเครื่อง (`e1ddc903`, API vitest 7,139 ผ่าน 250 ข้าม) และเท่ากับที่ Staging รัน (`dc56212c`, `dep-dchjr0uq1p3s73cq6qfg`)
- **Environment:** ไม่มีค่าใหม่ที่บังคับ; `REMINDER_CHANNELS` (ไม่มีค่า = `off`) และ `POSTPROXY_INSTAGRAM_ONBOARDING` (ไม่มีค่า = ให้ PostProxy เลือก) เป็นค่าไม่บังคับ; `render.yaml` เพิ่ม `REMINDER_CHANNELS` `"off"` แต่ Blueprint `postdee-production` sync ด้วยมือเท่านั้นและไม่ได้ sync; ไม่ได้แก้ environment variable
- **ฐานข้อมูล:** migration 3 ตัว `20261216120000_reminder_channels` (เพิ่มคอลัมน์ว่างหรือมีค่าเริ่มต้น), `20261218100000_reminder_platform_values` (เพิ่มค่า enum `INSTAGRAM_PERSONAL`, `FACEBOOK_PROFILE`, `FACEBOOK_GROUP`) และ `20261218100100_reminder_platform_backfill` (ย้ายแถวช่องทางแจ้งเตือนเดิม เฉพาะแถวที่ `provider`/`publishProvider` เป็น `REMINDER` ซึ่ง Production ไม่มีเพราะโค้ดช่องทางแจ้งเตือนไม่เคยรันที่นี่ จึงไม่แก้ข้อมูลใด); ตามค่าเริ่มต้นของ `postdee-production-release` migration ที่เติมข้อมูลต้อง export ก่อน แต่เจ้าของอยู่นอกบ้าน ล็อกอิน Render ให้ไม่ได้ จึงไม่ได้ export ตามที่เจ้าของตอบ "ได้" ด้านบน; ทางกู้คืนคือ point-in-time recovery ย้อนได้ 3 วันของ `postdee-postgres` (บันทึก 10 ธ.ค.); Postgres 18, `ipAllowList` ว่าง
- **จุดย้อนกลับ:** `dep-dcgminc9v7es73a1lb6g` (main `612f0d8d`)
- **Deploy:** เช็ก `git ls-remote origin refs/heads/main` = `a2d62a6f` แล้วใช้ `trigger_deploy`: [`dep-dchr1f5bedkc73ft935g`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dchr1f5bedkc73ft935g) commit `a2d62a6f` (Merge PR #728, trigger `api`) เริ่ม 16:51:57 น. Live 17 ธ.ค. 16:53:34 น. (09:53:34 UTC); ก่อนและหลัง deploy `autoDeployTrigger` เป็น `off`, `numInstances` 1, ไม่ถูกระงับ
- **ตรวจหลัง deploy:** log: "69 migrations found", "Applying migration" ทั้งสามตัว, "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `Free plan publisher: postpeer`, `AI caption slots` 3, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` resolved 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2, ไม่มี log ระดับ error หรือ warn; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401; `POST /ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion`, `/admin` 200 HTML
- **ลูกค้าเห็นอะไร:** แอปที่ติดตั้งอยู่ (รุ่น 2027) ไม่เปลี่ยน; เมื่อรุ่น 2029 ผ่านการตรวจ สมาชิกที่โพสต์ผ่าน PostProxy (แพ็กเกจที่ชำระเงิน) จะเห็นตัวเลือก "ผ่าน Facebook" ในหน้าเลือกประเภทบัญชีตอนเชื่อม Instagram ซึ่งยังไม่เคยลองกับบัญชี Instagram จริง; ช่องทางแจ้งเตือน และ Instagram ส่วนตัว / โปรไฟล์ Facebook / กลุ่ม Facebook ยังไม่ขึ้นเพราะ `REMINDER_CHANNELS` ปิด (การเปิดต้องถามเจ้าของ และตาม `docs/PLAY_STORE_LISTING.md` ควรลองส่งคลิปเข้าแอปบนมือถือจริงก่อน); เว็บไซต์ `postdee.app` ยังเป็น build `ee08a577` ไม่ได้อัปเดต
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้ export ฐานข้อมูล (ดูด้านบน); ยังไม่ได้ลองเชื่อม Instagram ผ่าน Facebook กับบัญชีจริง; ไม่ได้แก้ environment variable, เว็บไซต์ หรือ Play Console; ยังต้องรัน `ci.yml` บน main หนึ่งรอบเมื่อเจ้าของเปิด workflow กลับ
- **วิธีย้อนกลับ:** API: Rollback ไป `dep-dcgminc9v7es73a1lb6g` ใน Render Dashboard; คอลัมน์และค่า enum ใหม่ค้างอยู่ได้ (โค้ดเก่าไม่อ่าน); สคริปต์ `apps/api/prisma/rollback/20261218_reminder_platform_values_reverse.sql` ต้องใช้ก่อนย้อนเฉพาะเมื่อมีแถวช่องทางแจ้งเตือนแล้ว ซึ่งจะเกิดได้หลังเปิด `REMINDER_CHANNELS` เท่านั้น

## สร้างแอปรุ่น 2029 จาก main `2506f30e` (Merge PR #727) และส่งเข้ารับการตรวจสอบ (แทร็ก Production เปิด 100%) — 17 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "เดี๋ยวเช็คโค้ดล่าสุดให้หน่อยแล้วก็อัปเดตขึ้น Google Play ให้หน่อย"; หลังผมรายงานผลตรวจและถาม "พอคุณลากไฟล์เสร็จ ให้ผมใส่ข้อความประจำรุ่น ตั้งเป็น 100% แล้วกดส่งรุ่น 2029 ให้ Google ตรวจเลยไหมครับ?" เจ้าของตอบ "ลากแล้ว ส่งตรวจเลย"
- **รุ่น 2028 ข้าม:** รุ่น 2028 (main `ebed2d5f`) สร้างไว้แต่ไม่เคยอัปโหลด และงานทั้งหมดของมันอยู่ในรุ่น 2029 แล้ว ห้ามอัปโหลด 2028
- **งานหลังรุ่น 2027 (`aa4ff5c5`) ที่อยู่ในรุ่นนี้:** #710, #711, #712 (ดูหัวข้อรุ่น 2028); ถามประเภทบัญชี Instagram/Facebook ก่อนเชื่อม (#717); ช่องทางแจ้งเตือนในแอป (#719, #720); Instagram ส่วนตัว โปรไฟล์ Facebook และกลุ่ม Facebook เป็นช่องทางแยกในแอป (#722); อีเมลและ SMS ตอนเข้าสู่ระบบตามภาษาของแอป (#724); เลือกช่องทางแล้วตั้งค่าให้ทันที (#725); ไม่มี branch ที่มีงานแอปค้างนอก main (PR ที่เปิดอยู่มีแค่ #384 Draft ที่เจ้าของสั่งพัก และ #323 บันทึกเก่าของ Codex)
- **API Production ไม่ต้องเปลี่ยนสำหรับรุ่นนี้:** ยังเป็น `612f0d8d` (`dep-dcgminc9v7es73a1lb6g`); ตรวจโค้ดของ `612f0d8d` แล้วว่าไม่ปฏิเสธค่าใหม่ที่แอปส่ง (`X-PostDee-Platforms` อ่านเฉพาะ `THREADS` และไม่สนค่าอื่น; `POST /devices` อ่านแค่ `token`, `platform`, `language` ไม่สน `capabilities`); แอปซ่อนช่องทางแจ้งเตือนเมื่อเซิร์ฟเวอร์ไม่ส่ง `reminderChannelsEnabled` (ค่าเริ่มต้น `false`), ช่องทางแยกของ #722 ขึ้นเฉพาะเมื่อเซิร์ฟเวอร์ส่งบัญชีชนิดนั้นมา (ต้องใช้ API #721) และปุ่ม "เชื่อมผ่าน Facebook" ยังรอ `facebookLoginAvailable`; ข้อความประจำรุ่นจึงไม่พูดถึงสามเรื่องนี้; API บน main ที่ต่างจาก Production มี migration 3 ตัวของช่องทางแจ้งเตือน (รวมตัวที่เติมข้อมูลเดิม) ซึ่งการ deploy ต้องถามเจ้าของแยก
- **การตรวจก่อนสร้าง (workflow `CI` ของ GitHub ยังปิดอยู่ตามที่เจ้าของสั่ง):** โค้ดของ `2506f30e` เท่ากับ head ที่ PR #725 ทดสอบ `e1ddc903` ต่างกันแค่ `ARCHITECTURE.md`, `apps/mobile/README.md`, `docs/STAGING.md` และ `docs/history/ARCHITECTURE-history.md`; บน `e1ddc903` รันครบ 19 ขั้นของ `ci.yml` ในเครื่องวันเดียวกัน (API vitest 7,139 ผ่าน 250 ข้าม; Flutter `analyze` ไม่มีปัญหา, `flutter test` 11,013 ผ่าน 15 ข้าม 0 ล้ม); บน `2506f30e` ใน worktree ที่ใช้ build รัน `flutter analyze` (ไม่มีปัญหา) และ `test/production_config_files_test.dart` (20 ผ่าน) ซึ่งเป็นเทสต์ที่อ่านเอกสารที่เปลี่ยน; Crashlytics แอป Android Production 15-17 ธ.ค. ไม่มี crash หรือ ANR
- **แอปรุ่น 2029:**
  - สร้างใน worktree แยก `E:/PostDeeBuild/prod-2029` แบบ detached ที่ `2506f30e05e5a15d9393e83f31bf83ec583655a0` (tree `165e7ba3f0538519e22fabeb49f2a34ac1e48d94`; `.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วยสคริปต์ `E:/PostDeeBuild/prod-2029-build.ps1` ซึ่งเรียก `tool/postdee-production.ps1 -Command build-appbundle --build-number=2029 --android-project-arg=postdeeClipGallery=true` สร้างเสร็จ 17 ธ.ค. 15:53 น.
  - versionCode 2029 / versionName 1.0.0 แพ็กเกจ `com.postdee.postdee_mobile` เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` (เดียวกับรุ่น 2027)
  - สิทธิ์ใน manifest เท่ารุ่น 2028 ทุกตัว (ไฟล์ `permissions.txt` ของสองรุ่นตรงกัน); manifest เพิ่ม `ReminderShareFileProvider` (ไม่ export) และ `<queries>` ของ `com.instagram.android`, `com.facebook.katana`, `com.facebook.lite` (ไม่ใช่สิทธิ์ ไม่ต้องกรอกแบบฟอร์ม ตาม `docs/PLAY_STORE_LISTING.md` หัวข้อ 6)
  - ตรวจใน `libapp.so`: ชี้ API `postdee-api.onrender.com` ไม่มีที่อยู่ Staging; จำนวนคำ `localhost` (1) และ `127.0.0.1` (2) เท่ารุ่น 2028; `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`; `-dontoptimize` ใน `configuration.txt` มีแค่ในคอมเมนต์
  - SHA-256 `c7e6ebf72652bc6e121fefc46c8ae837460e9bd4b6601cbf8374b2a22c730321` (183,014,243 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2029`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2029.aab`; ข้อความประจำรุ่น 3 ภาษาอยู่ที่ `output/play-store/release-2029-notes.md`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ (สคริปต์รายงาน "secret copies left in build worktree: 0")
- **แทร็ก Production (เบราว์เซอร์ในแอป ลงชื่อเข้าใช้ Play Console อยู่แล้ว):** ผมเปิดหน้าสร้างรุ่น releases/6 เจ้าของลาก `postdee-2029.aab` เข้าเอง (Play อัปโหลด 15:56 น.); ใส่ App Bundle 2029 (1.0.0) API 24+ SDK เป้าหมาย 36 ไม่รวมรุ่น 2027; ชื่อรุ่น "2029 (1.0.0)" (Play ตั้งให้); บันทึกประจำรุ่น 3 ภาษา (`th`, `en-US`, `ja-JP`) จาก `output/play-store/release-2029-notes.md` ("มีบันทึกประจำรุ่นแล้ว 3 จาก 3 ภาษา"); เปิดตัว 100% ในประเทศเป้าหมายทั้งหมด (50 ประเทศ/ภูมิภาคเดิม); ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" อุปกรณ์ที่รองรับไม่เปลี่ยน (โทรศัพท์ 12,732 แท็บเล็ต 6,992 ไม่มีเครื่องหลุด) ขนาดติดตั้งใหม่ 82 MB (มากกว่ารุ่นก่อน 111 KB) อัปเดต 3.83 MB
- **สถานะหลังส่ง (โหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ": เวอร์ชันที่ใช้งานจริง 2029 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ (การเปลี่ยนแปลงรายการเดียว ไม่มีแบบฟอร์มใหม่); ตรวจด่วนเหลือไม่เกิน 14 นาทีแล้วเข้าตรวจเนื้อหา (Play บอกว่าปกติไม่เกิน 7 วัน); การเผยแพร่ที่จัดการปิดอยู่ ผ่านแล้วขึ้นให้ผู้ใช้เอง; แทร็ก Alpha ไม่ได้แตะ
- **App Bundle Explorer (อ่านอย่างเดียว):** 2029 สิทธิ์ 18 รายการ ชื่อตรงกับรุ่น 2027 ทุกตัว (รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` และ `com.android.vending.CHECK_LICENSE` ที่ Play เพิ่มเอง) ไม่มี `ACCESS_ADSERVICES_*`; อุปกรณ์ที่รองรับ 19,844; รองรับหน้าหน่วยความจำ 16 KB; การเพิ่มประสิทธิภาพโค้ด DEX "สูง" 56%; Obfuscation 57% (รุ่น 2027 71%)
- **วิธีย้อนกลับ:** ระหว่างตรวจ "นำการเปลี่ยนแปลงออก" ในภาพรวมการเผยแพร่ (รุ่น 2027 ยังให้บริการอยู่จนกว่า 2029 ผ่าน); หลังเผยแพร่ "หยุดการเปิดตัว" ได้ (เครื่องที่อัปเดตแล้วไม่ย้อนกลับ) หรือสร้างรุ่นใหม่ที่เลขสูงกว่า 2029
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ผลการตรวจของ Google ยังไม่ได้เช็ก; ยังไม่ได้ลองรุ่นนี้บนมือถือจริงจาก Play; ยังไม่ได้โพสต์จริงด้วยรุ่นนี้; ยังค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2029

## อัปเดตเว็บไซต์ `postdee.app`: หน้าหลักเว็บแบบสองคอลัมน์ (แบบ 3, PR #713 บนโค้ดรุ่น `fd12b11e`) — 16 ธันวาคม 2026

- **ที่มา:** เจ้าของส่งภาพหน้าหลักของเว็บมาบอกว่าดูงงและไม่สมส่วน ผมวาดให้เลือกสามแบบ เจ้าของเลือก "แบบ 3" แล้วสั่ง "รวมและขึ้น Staging" (PR #713 = main `d235fdd9`, เว็บ Staging deployment `b1e9495c`, บันทึกใน `docs/STAGING.md`) ผมถามต่อว่าจะเอาหน้าหลักใหม่ขึ้นเว็บจริง `postdee.app` ด้วยไหม เจ้าของตอบ "ขึ้นเว็บจริงเลย" (16 ธ.ค.)
- **ขอบเขต (ไม่ได้ build จาก main):** ก่อนอัปโหลด เว็บจริงรัน `fd12b11e` (main `6e142284` บวก PR #682) และ Production API รัน `612f0d8d` (deploy `dep-dcgminc9v7es73a1lb6g`); main หลัง `612f0d8d` มีงานที่แก้ `apps/api` ซึ่ง Production ยังไม่มี (PR #697, #701 และ #712 ที่เปลี่ยนการเชื่อมช่องทางจากคอมพิวเตอร์) จึงไม่ build จาก main แต่ build จาก branch `claude/prod-web-home-rail` commit `ee08a577` = `fd12b11e` บวก commit ทั้งสามของ PR #713 (`1bd440de`, `6aa9e397`, `8ab66d06` แบบ cherry-pick เป็น `94c42b58`, `d623ada2`, `ee08a577`); ชนกันเฉพาะรายการบันทึกใน `apps/mobile/README.md` (เก็บไว้เฉพาะบันทึกของงานนี้) และข้อความไทยที่เทสต์ `web_home_page_test.dart` ตรวจ; จาก PR #711 (`de1e1194`) เอามาเฉพาะชื่อการ์ดตัวเลขสองใบในหน้านี้ ("ส่งสำเร็จใน 7 วันล่าสุด" และ "ส่งไม่สำเร็จใน 7 วันล่าสุด" ภาษาอื่นไม่เปลี่ยน) ให้ตรงกับที่เจ้าของเห็นบน Staging; โฟลเดอร์ `apps/mobile/lib/features/web/` ของ build นี้เหมือน main `d235fdd9` ทุกไฟล์ และหน้าหลักใหม่ใช้แค่ข้อมูลที่ API รุ่น `612f0d8d` มีอยู่แล้ว; branch นี้ push ไว้เพื่อ build เท่านั้น ไม่ merge เข้า main เพราะงานอยู่บน main แล้ว
- **ตรวจก่อนอัปโหลด (บน `ee08a577`):** `flutter analyze` ไม่มีปัญหา; `flutter test` ชุดเต็ม 10,225 ผ่าน (ข้าม 15) ไม่มีข้อที่ล้มเหลว; รันซ้ำไฟล์หลัก 101 ข้อผ่าน (`web_home_page_test`, `web_shell_frame_test`, `ui_copy_catalog_coverage_test`, `japanese_ui_copy_test`, `spanish_portuguese_ui_copy_test`, `file_size_budget_test`); ไม่ได้รันชุด API เพราะไม่มีการแก้หรือ deploy API; การตรวจโค้ดระดับกลางของ PR #713 บน main ไม่พบข้อสำคัญ (`docs/STAGING.md`)
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `492c9d61` (build จาก `fd12b11e`, `main.dart.js` `31c9a788b2d289d3…` ซึ่งเป็นไฟล์ที่ `postdee.app` เสิร์ฟอยู่ก่อนอัปโหลด)
  - build จาก `ee08a577c9a903cb4848fc4fa712468a0e146306` ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` ไม่มี `api-staging` และไม่มีคำว่า `STAGING`; เทียบกับไฟล์ที่เสิร์ฟอยู่ก่อนอัปโหลด `index.html`, `manifest.json`, `site/copy.js`, `site/site.css`, `tokushoho.html` และ `version.json` เหมือนเดิมทุกไฟล์ ต่างแค่ `main.dart.js` (ใหญ่ขึ้น 2,837 ไบต์) และเลข service worker ใน `flutter_bootstrap.js`
  - upload deployment `8245adee` พร้อม `_headers` ชุดเดิม (`noindex, nofollow`, `nosniff`, `strict-origin-when-cross-origin`, `DENY`, `no-cache`) ติดป้าย commit `ee08a577` เมื่อ 21:20 น. (14:20 UTC) หลังยืนยันว่า deployment ล่าสุดยังเป็น `492c9d61`
  - ตรวจ: `main.dart.js` SHA-256 `3aed3e17304562c9…` ตรงกับไฟล์ที่ build ทั้ง `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` และ `8245adee.postdee-web.pages.dev`; `/`, `main.dart.js` และ `/app/` ตอบ `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ทั้งสาม host; ใน Chromium แบบไม่มีหน้าจอ (1440x900) หน้าแรกโหลดได้, `/app/` แสดงหน้าเข้าสู่ระบบโดยไม่มีแถบ STAGING, ลิงก์เก่า `/#/calendar` ไปจบที่หน้าเข้าสู่ระบบใน `/app/` (เบราว์เซอร์ไม่ได้ล็อกอิน) ไม่มี error ใน console
- **ผลต่อลูกค้า:** หน้าหลักของเว็บบนจอกว้าง (ตั้งแต่ 1000 px) แบ่งเป็นสองคอลัมน์: คอลัมน์หลักมีตัวเลขสามตัว (รอส่ง, ส่งสำเร็จและส่งไม่สำเร็จใน 7 วันล่าสุด) ในการ์ดเดียว หรือการ์ด "เริ่มโพสต์แรกของคุณ" สำหรับบัญชีที่ยังไม่มีโพสต์ ตามด้วยตารางโพสต์ล่าสุด; คอลัมน์ข้างกว้าง 340 px มี "ถัดไป", การ์ด "ช่องทาง" ที่บอกสถานะของแต่ละช่องทางพร้อมปุ่ม (เชื่อมต่อ / เชื่อมต่อใหม่ / จัดการ) และการ์ดลิงก์ร้าน; จอแคบกว่านั้นเรียงต่อกันลงมา; แอปมือถือไม่เปลี่ยน (แก้เฉพาะไฟล์ของเว็บ) แพ็กเกจ เครดิต และ API ไม่เปลี่ยน
- **ไม่ได้ทำ / ไม่ได้แตะ:** Production API (`612f0d8d`), environment variable, ฐานข้อมูล, Firebase, กฎ CORS, DNS และ Play Console; งานอื่นบน main หลัง `fd12b11e` ยังไม่ขึ้นเว็บจริง (ต้องดูคู่กับการ deploy Production API); ยังไม่ได้ลองล็อกอินบัญชีจริงบน `postdee.app` ให้เห็นหน้าหลักใหม่กับข้อมูลจริง (เป็นของเจ้าของ); ยังติดค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับมา
- **วิธีย้อนกลับ:** Cloudflare Pages: Rollback `postdee-web` ไป deployment `492c9d61` ทำได้ในไม่กี่นาที

## สร้างแอปรุ่น 2028 จาก main `ebed2d5f` (Merge PR #714) (เตรียมไว้ให้เจ้าของลากขึ้น Google Play ยังไม่อัปโหลด) — 16 ธันวาคม 2026

- **ที่มา:** หลังรุ่น 2027 ขึ้น Play แล้ว เจ้าของสั่ง "เดี๋ยวพาอัปเดตขึ้น Google Play ให้หน่อยเราเช็คกันหน่อยว่ามีโค้ดอะไรที่เอาแบบไว้ล่าสุดใส่ครบให้เป็นโค้ดล่าสุด"
- **งานหลังรุ่น 2027 (`aa4ff5c5`) ที่อยู่ในรุ่นนี้:** ระหว่าง AI เขียนแคปชั่น ปุ่ม "ถัดไป: ตรวจทาน" และขั้นตรวจทานบนหัวหน้ากดไม่ได้จนแคปชั่นเสร็จ (#710); ปุ่มในกล่องยืนยันอยู่บรรทัดเดียวเหนือปุ่มของมือถือ และแก้คำไทยที่อ่านแปลกทั้งแอป (#711); ทางเชื่อม Instagram ผ่าน Facebook และคำแนะนำให้เชื่อมบนคอมพิวเตอร์ที่ postdee.app เมื่อเชื่อม Instagram หรือ Threads บนมือถือไม่สำเร็จ (#712); หน้าแรกเว็บไซต์แบบ 2 คอลัมน์ (#713, โค้ดของเว็บไซต์ แอปมือถือไม่แสดง)
- **งานที่ยังไม่รวม (ไม่ต้องรอ):** PR #384 (TikTok แบบเชื่อมตรง) เป็น Draft ที่เจ้าของสั่งพัก; PR #323 เป็นบันทึกเก่าของ Codex; ไม่มี branch ที่มีงานแอปค้างนอก main
- **API Production ไม่ต้องเปลี่ยนสำหรับรุ่นนี้:** ยังเป็น `612f0d8d` (`dep-dcgminc9v7es73a1lb6g`, ไม่ถูกระงับ, `autoDeployTrigger` `off`, 1 instance); แอปอ่าน `facebookLoginAvailable` แบบปิดไว้ก่อน เซิร์ฟเวอร์เดิมไม่ส่งค่านี้ ปุ่ม "เชื่อมผ่าน Facebook" จึงยังไม่ขึ้นในรุ่นนี้จนกว่าจะ deploy API ที่มี #712 ซึ่งต้องถามเจ้าของแยก และทางนี้ยังไม่เคยลองกับบัญชี Instagram จริงบน Staging (log Staging หลัง 09:30 UTC ไม่มีการเชื่อมแบบ `onboarding` Facebook); API ใน main ที่ต่างจาก Production มี #697, #701, #702 และ #712 ไม่มี migration และ `env.ts` เพิ่มแค่ `POSTPROXY_INSTAGRAM_ONBOARDING` ที่ไม่บังคับ
- **การตรวจก่อนสร้าง (workflow `CI` ของ GitHub ถูกปิดอยู่ตามที่เจ้าของสั่ง จึงรันทุกขั้นของ `ci.yml` ในเครื่อง):** บน main `5a629692` ใน checkout แยกที่ไม่มีไฟล์แก้ค้าง: API `npm ci`, `prisma:generate`, typecheck, สคริปต์ตรวจและเทสต์ใน `ci.yml` ทุกตัว, lint, vitest 7,030 ผ่าน 231 ข้าม, build, `prisma:validate`, `npm audit` ผ่าน; Flutter `pub get`, เทสต์ Staging CI defines, `analyze` ไม่มีปัญหา, `flutter test` 10,771 ผ่าน 15 ข้าม 0 ล้ม; ระหว่างนั้น main ขยับไป `ebed2d5f` (PR #713 แก้เฉพาะไฟล์เว็บไซต์ + #714 เอกสาร) จึงรัน `analyze` (ไม่มีปัญหา) และเทสต์ที่เกี่ยวข้อง (`web_home_page`, `web_layout`, `web_shell_frame`, `widget`, `file_size_budget`, ญี่ปุ่น, สเปน/โปรตุเกส) 125 ผ่านบน `ebed2d5f`
- **แอปรุ่น 2028:**
  - สร้างใน worktree แยก `E:/PostDeeBuild/prod-2028` แบบ detached ที่ `ebed2d5f2fef90371161fbc929e3ff978136e53e` (tree `e67e5945b017dacff9addf539cb320df12c388f3`; `.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วยสคริปต์ `E:/PostDeeBuild/prod-2028-build.ps1` ซึ่งเรียก `tool/postdee-production.ps1 -Command build-appbundle --build-number=2028 --android-project-arg=postdeeClipGallery=true` สร้างเสร็จ 16 ธ.ค. 17:26 น.
  - versionCode 2028 / versionName 1.0.0 แพ็กเกจ `com.postdee.postdee_mobile` เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` (เดียวกับรุ่น 2027)
  - สิทธิ์ใน manifest เท่ารุ่น 2027 ทุกตัว (ไฟล์ `permissions.txt` ของสองรุ่นตรงกัน รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`); ไม่มีการเปลี่ยน `android/`, `pubspec.yaml`, `pubspec.lock` หรือ assets ตั้งแต่รุ่น 2027
  - ตรวจใน `libapp.so`: ชี้ API `postdee-api.onrender.com` ไม่มีที่อยู่ Staging; จำนวนคำ `localhost` และ `127.0.0.1` เท่ารุ่น 2027 (มาจากไลบรารี); `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`; `-dontoptimize` ใน `configuration.txt` มีแค่ในคอมเมนต์
  - SHA-256 `5fbaa4662d59e0d3ef14e4d7cca306ac5040eada0bd751ed2eac28e590e69913` (182,317,188 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2028`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2028.aab`; ข้อความประจำรุ่น 3 ภาษาอยู่ที่ `output/play-store/release-2028-notes.md`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ (สคริปต์รายงาน "secret copies left in build worktree: 0")
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้อัปโหลดหรือส่งตรวจ (เจ้าของลากไฟล์เอง); ยังไม่ได้ลองรุ่นนี้บนมือถือจริง (การล็อกปุ่มตรวจทานมี widget test แต่ไม่ได้ลองบนเครื่องเพราะบัญชี Staging บน POCO เป็นแพ็กเกจฟรีไม่มีช่องทาง); ยังค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2028

## ส่งรุ่น 2027 เข้ารับการตรวจสอบ (แทร็ก Production เปิด 100%) — 16 ธันวาคม 2026

- **ที่มา:** หลังสรุปว่ารุ่น 2027 พร้อมลาก ผมถาม "หลังคุณลากไฟล์เข้า Play Console แล้ว ให้ผมใส่ข้อความประจำรุ่น ตั้งแทร็ก Production เปิด 100% แล้วกดส่งตรวจให้เลยไหมครับ?" เจ้าของตอบ "ส่งตรวจให้เลย"; เบราว์เซอร์ในแอปหลุดจากบัญชี Google เจ้าของลงชื่อเข้าใช้เอง แล้วลาก `postdee-2027.aab` เข้าหน้าสร้างรุ่นเอง ("เอาขึ้นแล้ว") ที่เหลือผมทำในเบราว์เซอร์ของแอป
- **แทร็ก Production:** releases/5 ใส่ App Bundle 2027 (1.0.0) API 24+ SDK เป้าหมาย 36 ไม่รวมรุ่น 2026; ชื่อรุ่น "2027 (1.0.0)" (Play ตั้งให้); บันทึกประจำรุ่น 3 ภาษา (`th`, `en-US`, `ja-JP`) จาก `output/play-store/release-2027-notes.md` ("มีบันทึกประจำรุ่นแล้ว 3 จาก 3 ภาษา"); เปิดตัว 100% ในประเทศเป้าหมายทั้งหมด (50 ประเทศ/ภูมิภาคเดิม, เป้าหมาย 6 เครื่องที่ติดตั้ง); ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" อุปกรณ์ที่รองรับไม่เปลี่ยน (โทรศัพท์ 12,713 แท็บเล็ต 6,991 ไม่มีเครื่องหลุด) ขนาดติดตั้งใหม่ 81.9 MB (น้อยกว่ารุ่นก่อน 593 KB) อัปเดต 3.84 MB
- **App Bundle Explorer (อ่านอย่างเดียว):** 2027 สิทธิ์ 18 รายการ ชื่อตรงกับรุ่น 2026 ทุกตัว (17 ใน manifest รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` + `com.android.vending.CHECK_LICENSE` ที่ Play เพิ่มเอง) ไม่มี `ACCESS_ADSERVICES_*`; อุปกรณ์ที่รองรับ 19,825; รองรับหน้าหน่วยความจำ 16 KB; การเพิ่มประสิทธิภาพโค้ด DEX "สูง"; Obfuscation 71%
- **สถานะหลังส่ง (โหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ": เวอร์ชันที่ใช้งานจริง 2027 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ (การเปลี่ยนแปลงรายการเดียว ไม่มีแบบฟอร์มใหม่); ตรวจด่วนเหลือไม่เกิน 13 นาทีแล้วเข้าตรวจเนื้อหา (Play บอกว่าปกติไม่เกิน 7 วัน); การเผยแพร่ที่จัดการปิดอยู่ ผ่านแล้วขึ้นให้ผู้ใช้เอง; แทร็ก Alpha ยังเป็นรุ่น 2025
- **ผลการตรวจ:** Google อนุมัติและเผยแพร่วันเดียวกัน (16 ธ.ค. 2026): ภาพรวมการเผยแพร่ขึ้น "เผยแพร่ล่าสุดเมื่อ 16 ธันวาคม 2026" ไม่มีอะไรค้างตรวจ และมีแจ้งเตือน "เผยแพร่การอัปเดตแอปแล้ว"; แทร็ก Production ขึ้น "ใช้งานอยู่ รุ่นล่าสุด: 2027 (1.0.0) 50 ประเทศ/ภูมิภาค"
- **API Production ไม่ต้องเปลี่ยน:** แอปรุ่นนี้ไม่ใช้ API ใหม่ (ดูหัวข้อสร้างแอปรุ่น 2027)
- **วิธีย้อนกลับ:** ระหว่างตรวจ "นำการเปลี่ยนแปลงออก" ในภาพรวมการเผยแพร่ (รุ่น 2026 ยังให้บริการอยู่จนกว่า 2027 ผ่าน); หลังเผยแพร่ "หยุดการเปิดตัว" ได้ (เครื่องที่อัปเดตแล้วไม่ย้อนกลับ) หรือสร้างรุ่นใหม่ที่เลขสูงกว่า 2027
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองรุ่น 2027 บนมือถือจริงจาก Play; ยังไม่ได้โพสต์จริงด้วยรุ่นนี้; ยังค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ

## สร้างแอปรุ่น 2027 จากโค้ดเดียวกับ main `aa4ff5c5` (Merge PR #706) (เตรียมไว้ให้เจ้าของลากขึ้น Google Play ยังไม่อัปโหลด) — 16 ธันวาคม 2026

- **ที่มา:** ก่อนเข้านอน เจ้าของสั่ง "ช่วยเช็คเรื่องที่ออกแบบไว้หรือแก้ไขอะไรพวกนี้หลังจากที่อัปเดตสโตร์ไป ... รอ 2 แชทนั้นเสร็จก่อนแล้วก็ค่อยทดสอบทีเดียวเลย ... ถ้ามีจุดไหนต้องแก้ไขปรับหรืออะไรคุณก็ตัดสินใจแล้วก็แก้ไขปรับให้เลย ... ถ้าไม่มีก็ไม่ต้องทำอะไรแล้วก็แค่เตรียมให้ฉันขึ้น Google Play ให้พร้อมลาก" สองแชทคือ "Gmail inbox issue" (PR #705 บันทึก Staging รวมแล้ว) และ "ปัญหาความช้าในการเลือกเฟรม" (PR #703 รวมแล้ว, PR #706 เปิดค้างรอเจ้าของตอบเรื่องรวม)
- **ก่อนสร้าง (อ่านอย่างเดียว):** ภาพรวมการเผยแพร่ใน Play Console แสดง "เผยแพร่ล่าสุดเมื่อ 15 ธันวาคม 2026" ไม่มีการเปลี่ยนแปลงค้างตรวจ จึงถือว่ารุ่น 2026 ผ่านการตรวจและเผยแพร่แล้ว
- **งานหลังรุ่น 2026 (`ee5cebd4`) ที่อยู่ในรุ่นนี้:** หน้าแรกไม่แสดงชุดคลิปที่ส่งครบทุกตอนแล้ว (#698), ตั้งค่า TikTok ครบในขั้นเลือกช่องทางรวมข้อตกลงเพลงและไม่ล้างคำตอบเมื่อเปลี่ยนคลิปหรือแคปชั่น (#699), ลบโค้ด ข้อความ และไฟล์ที่ไม่ใช้ (#702, แอปเล็กลงราว 670 KB), แถบรูปเฟรมใต้ตัวเลื่อนขึ้นเร็วขึ้น (#703), ลากเฟรมลื่นขึ้นด้วยโหมด scrubbing ของ ExoPlayer และเส้นเวลาไหลต่อเนื่องตอนเล่น (#706); งาน API #697 และ #701 ไม่กระทบแอป; ไม่มี API ใหม่ที่แอปรุ่นนี้ต้องใช้ จึงไม่ต้อง deploy Production API ก่อน
- **ทำไมสร้างจาก head ของ PR #706:** ผมตัดสินใจรวม PR #706 ตามที่เจ้าของมอบให้ตัดสินใจ แต่คำสั่ง `gh pr merge` ถูกระบบความปลอดภัยของ Claude Code กันไว้ จึงรอเจ้าของกดอนุญาต; สร้างแอปจาก commit `ea202365362cc8d589a26e49fc1a2ad142803b9d` (head ของ PR #706 ซึ่งมี main `c44c43c9` อยู่แล้ว) tree `48e3d4fc6749313dc8c5eeedef3e3bc9ed655538`; ถ้ารวม PR #706 แบบ merge commit ขณะที่ main ยังเป็น `c44c43c9` merge commit จะมี tree เดียวกันนี้ (โค้ดตรงกับแอปทุกไฟล์); ถ้าเจ้าของไม่รวม PR #706 ห้ามอัปโหลดรุ่น 2027 นี้
- **รวม PR #706 แล้ว:** เจ้าของสั่งแชท "ปัญหาความช้าในการเลือกเฟรม" ให้รวม PR #706 เข้า main เป็น `aa4ff5c56ec0a36ca667a68d9235b70b95f9e0e0` (16 ธ.ค. 12:25 น.) ต่อจาก `c44c43c9` โดยตรง; tree ของ `aa4ff5c5` คือ `48e3d4fc6749313dc8c5eeedef3e3bc9ed655538` เท่ากับ tree ที่ใช้สร้างรุ่น 2027 และ `git diff ea202365 aa4ff5c5` ว่าง โค้ดในแอปรุ่น 2027 จึงตรงกับ main `aa4ff5c5` ทุกไฟล์
- **แอปรุ่น 2027:**
  - สร้างใน worktree แยก `E:/PostDeeBuild/prod-2027` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วยสคริปต์ `E:/PostDeeBuild/prod-2027-build.ps1` ซึ่งเรียก `tool/postdee-production.ps1 -Command build-appbundle --build-number=2027 --android-project-arg=postdeeClipGallery=true` สร้างเสร็จ 16 ธ.ค. 05:59 น.
  - versionCode 2027 / versionName 1.0.0 แพ็กเกจ `com.postdee.postdee_mobile` เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` (เดียวกับรุ่น 2026)
  - สิทธิ์ใน manifest เท่ารุ่น 2026 ทุกตัว (รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` maxSdk 32)
  - ตรวจใน `libapp.so`: ชี้ API `postdee-api.onrender.com` ไม่มีที่อยู่ Staging; จำนวนคำ `localhost` และ `127.0.0.1` เท่ารุ่น 2026 (มาจากไลบรารี ไม่ใช่ที่อยู่ API); `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`; `-dontoptimize` ใน `configuration.txt` มีแค่ในคอมเมนต์
  - PR #706 อ่านฟิลด์ `videoPlayers` ของ `VideoPlayerPlugin` ด้วย reflection: ใน dex ของรุ่นนี้ คลาสถูกเปลี่ยนชื่อเป็น `mb.c0` แต่ฟิลด์ยังชื่อ `videoPlayers` (กฎ `-keepclassmembers` ใน `proguard-rules.pro` ได้ผล) โหมดเลื่อนลื่นจึงทำงานในแอปจาก Play ได้
  - SHA-256 `35ead17dc77004f4404d360aa671c155381280baea4993be3729b1d455ce3d2a` (182,279,513 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2027`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2027.aab`; ข้อความประจำรุ่น 3 ภาษาอยู่ที่ `output/play-store/release-2027-notes.md`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ (สคริปต์รายงาน "secret copies left in build worktree: 0")
- **การตรวจก่อนสร้าง (GitHub Actions workflow `CI` ถูกปิดอยู่ตามที่เจ้าของสั่ง จึงรันทุกขั้นของ `ci.yml` ในเครื่อง):** บน head `ea202365` (main `c44c43c9`): API typecheck, lint, vitest 7,024 ผ่าน, build, `prisma:validate`, `npm audit` ผ่าน; Flutter `analyze` ไม่มีปัญหา, `flutter test` 10,762 ผ่าน 15 ข้าม 0 ล้ม (ผลลงไว้ใน PR #706)
- **ลองบนเครื่อง:** แอป Staging 12336 (profile x86_64 จาก `ea202365`, SHA-256 `2e4c6015…`) บน Pixel_8 ติดตั้งผ่านตัวอัปเดตที่กันข้อมูลหาย (UID และข้อมูลเดิมอยู่ครบ): หน้าเลือกหน้าปก แถบรูปเฟรมขึ้นครบราว 4 วินาที และลากแล้วภาพตามนิ้ว; หน้าตัดต่อคลิป ลากแถบแล้วภาพเปลี่ยนตาม กดเล่นแล้วเส้นเวลาเดินต่อเนื่อง; ขั้นเลือกช่องทาง หน้าตั้งค่า TikTok มีบรรทัดข้อตกลงเพลงและบันทึกครั้งเดียว หน้าตรวจทานขึ้น "ข้อกำหนดการใช้เพลง TikTok: ยืนยันแล้ว" ไม่เด้งกลับ; หน้าแรก ปฏิทิน ลิงก์ร้าน บัญชี และหน้าเลือกแพ็กเกจเปิดได้ปกติ; ออกโดยไม่บันทึก ไม่ได้โพสต์จริง ฉบับร่างยังเป็น 24
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้อัปโหลดหรือส่งตรวจ (เจ้าของลากไฟล์เอง); ยังไม่ได้ลองหน้าเลือกช่วงคลิปของชุดคลิปที่แบ่งไว้บนเครื่อง (มี widget test); ความลื่นบนมือถือจริงยังไม่ได้ลอง; ยังค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2027

## API Production และ PostProxy webhook: แจ้งสมาชิกเมื่อแพลตฟอร์มตัดการเชื่อมต่อบัญชี (PR #684) และกฎความยาวและแฮชแท็กของแคปชั่น AI (PR #683) — 15 ธันวาคม 2026

- **ที่มา:** หลังส่งรุ่น 2026 เข้าตรวจ ผมสรุปว่าเหลือ "อัปเดตเซิร์ฟเวอร์ Production และเปิดรับการแจ้งเตือนจาก PostProxy ระบบแจ้งเตือนเมื่อบัญชีลูกค้าหลุดการเชื่อมต่อ (#684) จะได้ใช้งานจริง" เจ้าของตอบ "อัปเดตให้ฉันเลย"
- **ขอบเขต:** `apps/api` ที่ต่างจาก Production เดิม (`97a13683`) มี PR #647 (บันทึกโทเคนและต้นทุนของแคปชั่น AI), #654 (โหมดมาตรฐานส่งคลิปเป็นตัวไฟล์ในโหมด `url`; Production ใช้ `inline` จึงไม่เปลี่ยน), #683 และ #684; migration หนึ่งตัว `20261215120000_social_connection_provider_disconnected` เพิ่มคอลัมน์ว่าง `SocialConnection.providerDisconnectedAt` ไม่เขียนหรือแก้ข้อมูลเดิม จึงไม่ทำ export ก่อน (ตามค่าเริ่มต้นของ `postdee-production-release`); ไม่มี environment variable ใหม่ (`env.ts` ไม่เปลี่ยน, `render.yaml` เปลี่ยนแค่คอมเมนต์); ขึ้น Staging ก่อนแล้วผ่านทุกข้อ (`docs/STAGING.md` วันเดียวกัน)
- **จุดย้อนกลับ:** `dep-dcdgpfa9lscs73bi7re0` (main `97a13683`)
- **Deploy:** เช็ก `git ls-remote origin refs/heads/main` = `612f0d8d` แล้วใช้ `trigger_deploy`: [`dep-dcgminc9v7es73a1lb6g`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcgminc9v7es73a1lb6g) commit `612f0d8d` (Merge PR #694, trigger `api`) เริ่ม 23:22:53 น. Live 15 ธ.ค. 23:24:35 น. (16:24:35 UTC); ก่อนและหลัง deploy `autoDeployTrigger` เป็น `off`, `numInstances` 1, ไม่ถูกระงับ
- **ตรวจหลัง deploy:** log: "66 migrations found", "Applying migration `20261215120000_social_connection_provider_disconnected`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `Free plan publisher: postpeer`, `AI caption slots` 3, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` resolved 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2, ไม่มี log ระดับ error หรือ warn; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401; `POST /ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion`, `/admin` 200 HTML; `POST /webhooks/postproxy` ที่ไม่มีลายเซ็น 401 `POSTPROXY_WEBHOOK_SIGNATURE_INVALID`
- **PostProxy webhook "PostDee Production"** (`https://postdee-api.onrender.com/webhooks/postproxy`): เจ้าของล็อกอิน app.postproxy.dev ในเบราว์เซอร์ของแอปเอง ผมเพิ่ม `profile.connected` และ `profile.disconnected` แล้วกด "Save Changes" ("Webhook updated successfully."); ตอนนี้มี 8 รายการ (`post.processed`, `post.imported`, `platform_post.published`, `platform_post.failed`, `platform_post.failed_waiting_for_retry`, `media.failed`, `profile.connected`, `profile.disconnected`) สถานะ Active ความลับเดิมไม่เปลี่ยน; webhook "PostDee Staging" เพิ่มสองรายการเดียวกัน
- **ลูกค้าเห็นอะไร:** เมื่อแพลตฟอร์มปฏิเสธการเข้าสู่ระบบของบัญชีที่เชื่อมไว้ (PostProxy ส่ง `profile.disconnected` แบบ `origin: automated`) สมาชิกได้ push "… หลุดการเชื่อมต่อ" หนึ่งครั้งในภาษาของเครื่อง และรายการช่องทางขึ้นต้องเชื่อมต่อใหม่ (แอปทุกรุ่นที่ติดตั้งแสดงปุ่มเชื่อมใหม่อยู่แล้ว การแตะ push แล้วเปิดหน้าเชื่อมต่อช่องทางต้องใช้รุ่น 2026 ขึ้นไป); การลบบัญชีที่ PostDee ทำเอง (`origin: user`) และบัญชีของ Staging ไม่ส่งอะไร; แคปชั่น AI ถูกตัดความยาวและแฮชแท็กตามกฎของแต่ละช่องทางในโค้ด
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีบัญชีที่หลุดการเชื่อมต่อจริงให้เห็น event และ push จริง (ทดสอบด้วยระบบจำลองในเครื่องแล้ว); ไม่ได้แก้ environment variable, ฐานข้อมูลนอก migration, เว็บไซต์ `postdee.app` หรือ Play Console; ยังต้องรัน `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **วิธีย้อนกลับ:** API: Rollback ไป `dep-dcdgpfa9lscs73bi7re0` ใน Render Dashboard (คอลัมน์ใหม่ค้างอยู่ได้ โค้ดเก่าไม่อ่าน ไม่ต้องถอย migration); webhook: เอา `profile.connected` และ `profile.disconnected` ออกใน app.postproxy.dev → Webhooks → แก้ไข

## ส่งรุ่น 2026 เข้ารับการตรวจสอบ (แทร็ก Production เปิด 100%, หน้าเลือกคลิปของ PostDee) — 15 ธันวาคม 2026

- **ที่มา:** เจ้าของถาม "เดี๋ยวแต่อัปเดตขึ้น Google Play ใช่มั้ย" ได้รายงานความพร้อมแล้วตอบ "ได้ ทำเลย" กับคำถามว่าจะสร้างรุ่น 2026 จากโค้ดล่าสุดแบบมีหน้าเลือกคลิปใหม่ ใส่แทร็ก Production ให้ผู้ใช้ 100% และกดส่งตรวจ; เจ้าของลาก `postdee-2026.aab` เข้า Play Console เอง ("อัปโหลดแล้ว") ที่เหลือทำในเบราว์เซอร์ของแอปที่ล็อกอิน Play Console อยู่แล้ว
- **ก่อนสร้าง (อ่านอย่างเดียว):** แทร็ก "การทดสอบแบบปิด - Alpha" แสดงรุ่น 2025 "ใช้งานอยู่" 178 ประเทศ/ภูมิภาค ไม่มีอะไรค้างตรวจ และงานด้านนโยบาย 0 จึงถือว่า Google ยอมรับแบบฟอร์ม "สิทธิ์การเข้าถึงรูปภาพและวิดีโอ" แล้ว รุ่น 2026 จึงสร้างแบบเปิดหน้าเลือกคลิปของ PostDee ตามที่ `AGENTS.md` กำหนดไว้หลัง Google อนุมัติ
- **แทร็ก Production:** releases/4 ใส่ App Bundle 2026 (1.0.0) API 24+ SDK เป้าหมาย 36 ไม่รวมรุ่น 2023; ชื่อรุ่น "2026 (1.0.0)"; บันทึกประจำรุ่น 3 ภาษา (`th`, `en-US`, `ja-JP`) จาก `output/play-store/release-2026-notes.md` (สรุปงานตั้งแต่รุ่น 2023 เพราะลูกค้าใน Production มาจาก 2023); เปิดตัว 100% (เป้าหมาย 7 จาก 7 เครื่องที่ติดตั้ง) ในประเทศเป้าหมายทั้งหมด (50 ประเทศ/ภูมิภาคเดิม); ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" อุปกรณ์ที่รองรับไม่เปลี่ยน (โทรศัพท์ 12,713 แท็บเล็ต 6,991 ไม่มีเครื่องหลุด) ขนาดติดตั้งใหม่ 82.5 MB อัปเดต 3.65 MB; ภาพรวมการเผยแพร่มีการเปลี่ยนแปลงรายการเดียว ไม่มีแบบฟอร์มใหม่
- **App Bundle Explorer (อ่านอย่างเดียว):** 2026 สิทธิ์ 18 รายการ = 17 ตัวใน manifest (เท่ารุ่น 2025: รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`, `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE`) + `com.android.vending.CHECK_LICENSE` ที่ Play เพิ่มเอง; ไม่มี `ACCESS_ADSERVICES_*`; อุปกรณ์ที่รองรับ 19,825; รองรับหน้าหน่วยความจำ 16 KB; การเพิ่มประสิทธิภาพโค้ด DEX "สูง"; Obfuscation 71%
- **สถานะหลังส่ง (ผมโหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ": เวอร์ชันที่ใช้งานจริง 2026 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ; ตรวจด่วนเหลือไม่เกิน 14 นาทีแล้วเข้าตรวจเนื้อหา (Play บอกว่าปกติไม่เกิน 7 วัน); การเผยแพร่ที่จัดการปิดอยู่ ผ่านแล้วขึ้นให้ผู้ใช้เอง; แทร็ก Alpha ยังเป็นรุ่น 2025
- **API Production ไม่ต้องเปลี่ยน:** ยังเป็น `97a13683` (deploy `dep-dcdgpfa9lscs73bi7re0`); `apps/api` ที่ต่างใน main มีแค่ PR #647, #654, #683 และ #684 แอปรุ่นนี้ไม่ได้พึ่ง; การแจ้งเตือนเมื่อแพลตฟอร์มตัดการเชื่อมต่อ (#684) จะทำงานเมื่อ deploy API นั้น (มี migration เพิ่มคอลัมน์ว่างหนึ่งคอลัมน์) และเปิดรับ webhook ของ PostProxy ซึ่งต้องถามเจ้าของแยก
- **วิธีย้อนกลับ:** ระหว่างตรวจ "นำการเปลี่ยนแปลงออก" ในภาพรวมการเผยแพร่ (รุ่น 2023 ยังให้บริการอยู่จนกว่า 2026 ผ่าน); หลังเผยแพร่ "หยุดการเปิดตัว" ได้ (เครื่องที่อัปเดตแล้วไม่ย้อนกลับ) หรือสร้างรุ่นใหม่ที่เลขสูงกว่า 2026
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองรุ่น 2026 (และ 2025) บนมือถือจริง (POCO อยู่กับแม่); ยังไม่ได้โพสต์จริงด้วยรุ่นนี้; ยังรอรัน `ci.yml` บน main หนึ่งรอบเมื่อ GitHub Actions เริ่มงานได้ (หลักฐานคือการรันทุกขั้นในเครื่อง ดูหัวข้อถัดไป)

## สร้างแอปรุ่น 2026 จาก main `ee5cebd4` แบบเปิดหน้าเลือกคลิปของ PostDee (สำหรับแทร็ก Production) — 15 ธันวาคม 2026

- **แอปรุ่น 2026:**
  - สร้างจาก main `ee5cebd4d53cbdf1cf27d8aea066d6959b3c704e` (Merge PR #692) ใน worktree แยก `E:/PostDeeBuild/prod-2026` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2026 --android-project-arg=postdeeClipGallery=true` (สคริปต์ `E:/PostDeeBuild/prod-2026-build.ps1` หยุดเองถ้าไม่มี `READ_MEDIA_VIDEO`) สร้างเสร็จ 15 ธ.ค. 22:29 น.
  - สิ่งที่ต่างจากรุ่น 2023 (`4d3cb615`) ที่ลูกค้าใช้อยู่: หน้าเลือกคลิปของ PostDee (#662), ตั้งค่าแต่ละช่องทางก่อนเลือกคลิป (#659), บัญชีที่ต้องเชื่อมต่อใหม่ (#660), เครื่องหมาย Google Photos (#661), การ์ดบัญชีในปฏิทิน (#663, #668), ช่วยเชื่อม Instagram และ Threads และหน้าเช็กบัญชีมืออาชีพ (#667, #671, #675, #678), ภาพระหว่างรอ AI ในกล่องแคปชั่นแยก (#673), พรีวิวเล่นได้ระหว่างโทรและมีแถบเลื่อน (#672, #687), คลิปอัดหน้าจอเกมแนวนอน (#676), คลิปที่มีวิดีโออื่นเก็บไว้ก่อน (#679), เต็มจอจากภาพระหว่างแถบดำและหน้าปกที่ตัดแถบออก (#681, #688, #692), AI ดูคลิป 10 นาทีแรก (#680), กดแจ้งเตือนบัญชีหลุดแล้วเปิดหน้าเชื่อมต่อ (#684), ตอนของชุดคลิปที่เลยเวลาตั้งเวลาใหม่ได้ (#689), ทุกโพสต์ส่งเป็นสาธารณะ (#690)
  - versionCode 2026 / versionName 1.0.0 แพ็กเกจ `com.postdee.postdee_mobile` เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` (เดียวกับรุ่น 2023); สิทธิ์ 17 ตัวเท่ารุ่น 2025
  - ตรวจใน `libapp.so`: ชี้ API `postdee-api.onrender.com` ไม่มีที่อยู่ Staging หรือ localhost; มี TikTok App ID (ค้นแบบไบต์ ไม่แสดงค่า); `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`; `-dontoptimize` ใน `configuration.txt` มีแค่ในคอมเมนต์ (เหมือนรุ่น 2025)
  - SHA-256 `023b48f250c4a5cfc022daf9585ea0a630d1823f803079ef287384e76145382d` (183,028,251 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2026`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2026.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ (สคริปต์รายงาน "secret copies left in build worktree: 0")
- **การตรวจก่อนสร้าง:** GitHub Actions ยังเริ่มงานไม่ได้ (บัญชีติดเรื่องค่าบริการ) จึงใช้การรันทุกขั้นของ `ci.yml` ในเครื่อง: head ของ PR #692 (โค้ดเดียวกับ `ee5cebd4`) ผ่านทุกขั้น (API vitest 7,032 ผ่าน, Flutter `analyze` ไม่มีปัญหา, `flutter test` 10,796 ผ่าน) และ PR #693 (เอกสารบน main เดียวกัน) ผ่านทุกขั้นโดย `flutter test` ล้ม 1 ข้อในรอบแรกแล้วผ่านครบในรอบซ้ำ
- **ลองบนเครื่อง:** โค้ดเดียวกันในแอป Staging 12333 (Pixel_8, SHA-256 `5c589d81…`): คลิปที่มีแถบดำฝังในภาพได้สวิตช์ "เห็นภาพครบ / เต็มจอ" และเต็มจอได้; แอป Staging 12332 (`94590d0a`): พรีวิวระหว่างมีสายเข้าบนโปรแกรมจำลอง; ระบบจำลองในเครื่อง: บัญชีหลุดการเชื่อมต่อ (#684), หน้าเช็กบัญชีมืออาชีพ (#675) (บันทึกใน `apps/mobile/README.md`, PR #693)
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2026

## อัปเดตเว็บไซต์ `postdee.app`: ช่องแคปชั่นไม่ถูกเติมด้วยข้อความแม่แบบเมื่อ AI เขียนไม่สำเร็จ (PR #682 บนโค้ดรุ่น `6e142284`) — 15 ธันวาคม 2026

- **ที่มา:** PR #682 (main `593e02f9`) ทำให้หน้าสร้างโพสต์บนเว็บไม่ใส่ข้อความแม่แบบ `[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]` ลงช่องแคปชั่นเมื่อ AI เขียนไม่สำเร็จ และแสดงกล่องแจ้งแบบเดียวกับมือถือแทน ขึ้นเว็บ Staging แล้ว (deployment `becce77c`, บันทึกใน `docs/STAGING.md`) ผมถามเจ้าของว่า "ให้อัปโหลดการแก้นี้ขึ้นเว็บไซต์จริง postdee.app ไหม" โดยบอกว่าจะสร้างจากโค้ดที่เว็บจริงใช้อยู่บวกการแก้นี้อย่างเดียว เจ้าของตอบ "ใช่ อัปโหลดเลย" (15 ธ.ค.)
- **ขอบเขต (ไม่ได้ build จาก main):** ก่อนอัปโหลด เว็บจริงรัน main `6e142284` และ Production API รัน `97a13683`; main นำหน้าเว็บจริง 57 งาน (ไม่นับ PR บันทึก) ซึ่ง 7 งานแก้ `apps/api` ที่ Production ยังไม่มี (เช่น PR #683 และ #684) จึงไม่ build จาก main แต่ build จาก branch `claude/prod-web-caption-fallback` commit `fd12b11e` ซึ่งเท่ากับ `6e142284` บวก commit ของ PR #682 (`c2ac4b60` แบบ cherry-pick ชนกันเฉพาะรายการบันทึกใน `apps/mobile/README.md` และเก็บไว้เฉพาะบันทึกของงานนี้); โค้ดแอปที่ต่างจากเว็บรุ่นก่อนมีแค่ `web_composer_screen.dart`, `uploader_screen.dart` และไฟล์ใหม่ `caption_fallback_notice.dart` ซึ่งไม่ต้องใช้ API ใหม่; branch นี้ใช้ build เท่านั้น ไม่ merge เข้า main เพราะการแก้อยู่บน main แล้ว การ build เว็บจริงจาก main ครั้งถัดไปจึงมีการแก้นี้อยู่เอง
- **ตรวจก่อนอัปโหลด:** การตรวจของ PR #682 บน main อยู่ใน `docs/STAGING.md` (ตรวจโค้ดระดับกลางไม่พบปัญหา, ทุกขั้นของ `ci.yml` บนเครื่อง และชุดเต็มอีกรอบกับ PR #685: `flutter test` 10,706 ผ่าน, API 7,032 ผ่าน); บน `fd12b11e`: `flutter analyze` ไม่มีปัญหา และเทสต์ที่เกี่ยวข้อง 262 ข้อผ่าน (ทุกไฟล์ `web_composer_*`, เทสต์แคปชั่น AI ของมือถือ, `file_size_budget_test`, เทสต์ข้อความญี่ปุ่น สเปน และโปรตุเกส, `production_config_files_test`); ไม่ได้รันชุด Flutter เต็มหรือชุด API บน commit นี้ (โค้ดต่างจากที่เว็บจริงรันอยู่เฉพาะสามไฟล์ข้างต้น และไม่มีการ deploy API)
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `60faefd5` (build จาก main `6e142284`, `main.dart.js` `c068b609a244fcac…` ซึ่งเป็นไฟล์ที่ `postdee.app` เสิร์ฟอยู่ก่อนอัปโหลด)
  - build จาก `fd12b11ecb8b51f4c7fae2847627b2d97bc9716e` ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` และไม่มีคำว่า `STAGING`; เทียบกับไฟล์ที่เสิร์ฟอยู่ก่อนอัปโหลด `index.html`, `manifest.json`, `site/copy.js`, `site/site.css`, `tokushoho.html` และ `version.json` เหมือนเดิมทุกไฟล์ ต่างแค่ `main.dart.js` (ใหญ่ขึ้น 315 ไบต์) และเลข service worker ใน `flutter_bootstrap.js`
  - upload deployment `492c9d61` พร้อม `_headers` ชุดเดิม (`noindex, nofollow`, `nosniff`, `strict-origin-when-cross-origin`, `DENY`, `no-cache`) ติดป้าย commit `fd12b11e` เมื่อ 06:23 น. (23:23 UTC ของ 14 ธ.ค.) หลังยืนยันว่า deployment ล่าสุดยังเป็น `60faefd5`
  - ตรวจ: `main.dart.js` SHA-256 `31c9a788b2d289d3…` ตรงกับไฟล์ที่ build ทั้ง `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow` ทั้งสาม host; ในเบราว์เซอร์ หน้าแรกขึ้นหัวข้อ "ลงครั้งเดียว ขายได้ทุกที่" โดยไม่โหลดไฟล์แอป, `/app/` แสดงหน้าเข้าสู่ระบบโดยไม่มีแถบ STAGING, ลิงก์เก่า `/#/calendar` ไปจบที่หน้าเข้าสู่ระบบใน `/app/` (เบราว์เซอร์ไม่ได้ล็อกอิน Production) ไม่มี error ใน console
- **ผลต่อลูกค้า:** บนเว็บ เมื่อ AI เขียนแคปชั่นไม่สำเร็จ ผู้ขายเห็นกล่องแจ้ง ("AI วิเคราะห์คลิปไม่สำเร็จ ข้อความเดิมยังอยู่ ลองใหม่ได้ภายหลัง" หรือ "AI ยังจับเนื้อหาคลิปได้ไม่พอ…" ต่อท้ายด้วย "ไม่ใช้เครดิต AI" เมื่อไม่ถูกคิดเครดิต) แทนข้อความแม่แบบในช่องแคปชั่น ข้อความที่พิมพ์ไว้และคำตอบ AI ครั้งก่อนยังอยู่; เว็บเลิกส่ง `platforms` ในคำขอแคปชั่น (เว็บไม่เคยใช้แคปชั่นแยกช่องทางที่ได้กลับมา) แคปชั่นและเครดิตที่คิดไม่เปลี่ยน; แอปมือถือทำแบบนี้อยู่แล้ว จึงไม่มีอะไรเปลี่ยนในแอป
- **ไม่ได้ทำ / ไม่ได้แตะ:** Production API (`97a13683`), environment variable, ฐานข้อมูล, Firebase, กฎ CORS, DNS และ Play Console; งานอื่นบน main หลัง `6e142284` ยังไม่ขึ้นเว็บจริง (ต้องดูคู่กับการ deploy Production API); ยังไม่ได้ลองล็อกอินบัญชีจริงและกด AI บนเว็บจริงให้เห็นกล่องแจ้งกับคำตอบที่ล้มเหลวจริง (ตรวจด้วย widget test); ยังติดค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อ GitHub Actions กลับมา
- **วิธีย้อนกลับ:** Cloudflare Pages: Rollback `postdee-web` ไป deployment `60faefd5` ทำได้ในไม่กี่นาที

## ส่งรุ่น 2025 เข้ารับการตรวจสอบ (แทร็ก Alpha, หน้าเลือกคลิปของ PostDee) — 13 ธันวาคม 2026

- **ที่มา:** เจ้าของลาก `postdee-2025.aab` เข้า Play Console เอง ("อัปโหลดแล้ว") แล้วสั่ง "กรอกแล้วส่งตรวจเลย" หลังเห็นข้อความแบบฟอร์มและความเสี่ยงที่จะถูกปฏิเสธ; ทำในเบราว์เซอร์ของแอปที่ล็อกอิน Play Console อยู่แล้ว
- **แทร็ก "การทดสอบแบบปิด - Alpha":** releases/17 ใส่ App Bundle 2025 (1.0.0) API 24+ SDK เป้าหมาย 36 ไม่รวมรุ่น 2022; ชื่อรุ่น "2025 (1.0.0)"; บันทึกประจำรุ่น 3 ภาษา (`th`, `en-US`, `ja-JP`) จาก `output/play-store/release-2025-notes.md`; เปิดตัว 100%; ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" อุปกรณ์ที่รองรับไม่เปลี่ยน (โทรศัพท์ 12,705, แท็บเล็ต 6,959); ขนาดติดตั้งใหม่ 82.4 MB อัปเดต 3.9 MB
- **แบบฟอร์ม "สิทธิ์การเข้าถึงรูปภาพและวิดีโอ" (เนื้อหาแอป):** ครั้งแรกขั้นดูตัวอย่างขึ้นข้อผิดพลาดว่าต้องประกาศฟังก์ชันหลักเพราะแอปใช้ `READ_MEDIA_VIDEO`; แบบฟอร์มมีช่องเดียว (ภาษาอังกฤษ ไม่เกิน 250 ตัวอักษร) ตอบว่า: "PostDee's core task is posting a seller's own product videos to social apps many times a day. We show only videos already on the phone, by album, because the system picker mixes in cloud-only videos that must download first and make sellers wait." (246 ตัวอักษร) ไม่มีช่องวิดีโอสาธิต
- **สถานะหลังส่ง (ผมโหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ": การทดสอบแบบปิด - Alpha 2025 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ; "สิ่งที่คุณบอกเรา": อัปเดตการประกาศ "สิทธิ์การเข้าถึงรูปภาพและวิดีโอ" แล้ว; ตรวจด่วนเหลือไม่เกิน 14 นาที แล้วจึงเข้าการตรวจเนื้อหา (Play บอกว่าปกติไม่เกิน 7 วัน)
- **ถ้า Google ไม่อนุมัติ:** กระทบเฉพาะรุ่น 2025 ในแทร็ก Alpha; Production ยังเป็นรุ่น 2023; ทางแก้คือ build รุ่นใหม่ที่เลขสูงกว่า 2025 โดยไม่ส่ง `postdeeClipGallery` (แอปกลับไปใช้หน้าเลือกของเครื่อง) หรือแก้คำตอบแบบฟอร์มแล้วส่งใหม่ตามที่ Google ระบุ
- **วิธีย้อนกลับ:** ระหว่างตรวจ "นำการเปลี่ยนแปลงออก" ในภาพรวมการเผยแพร่
- **ยังไม่ได้ทำ:** ลองรุ่น 2025 บนมือถือจริง (POCO อยู่กับแม่); ทดสอบว่า `EXTRA_LOCAL_ONLY` ซ่อนคลิปบนคลาวด์ในหน้าเลือกของเครื่องจริงหรือไม่ (`docs/PLAY_STORE_LISTING.md` §6.2)

## สร้างแอปรุ่น 2025 จาก main `36a6195b` แบบเปิดหน้าเลือกคลิปของ PostDee (สำหรับแทร็ก Alpha) — 13 ธันวาคม 2026

- **ที่มา:** หลัง PR #662 (หน้าเลือกคลิปแบบ TikTok) เข้า main เจ้าของรับทราบว่า Google มักไม่ให้สิทธิ์ `READ_MEDIA_VIDEO` กับแอปที่เลือกคลิปทีละอัน แล้วสั่ง "build ส่ง Alpha"; สร้างอย่างเดียว การอัปโหลด การกรอกแบบฟอร์ม และการส่งตรวจยังไม่ได้ทำ (ส่งตรวจต้องถามเจ้าของอีกครั้ง)
- **API Production ไม่ต้องเปลี่ยน:** Production ยังเป็น `97a13683`; `apps/api` ที่ต่างใน main มีแค่ PR #647 และ #654 (บันทึก token และ Standard ส่งคลิปแบบ inline) ซึ่งแอปไม่ได้พึ่ง
- **แอปรุ่น 2025:**
  - สร้างจาก main `36a6195bac89ffd3785af28a284ce30621954845` (Merge PR #662) ใน worktree แยก `E:/PostDeeBuild/prod-2025` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2025 --android-project-arg=postdeeClipGallery=true` (สคริปต์ `E:/PostDeeBuild/prod-2025-build.ps1`) สร้างเสร็จ 13 ธ.ค. 05:13 น.
  - สิ่งที่ต่างจากรุ่น 2023 (`4d3cb615`): หน้าเลือกคลิปของ PostDee บน Android (#662), เครื่องหมาย Google Photos ค้างบนการ์ดคลิป (#661), ถามการตั้งค่าแต่ละช่องทางก่อนเลือกคลิป (#659), บัญชีที่ต้องเชื่อมต่อใหม่ในขั้นเลือกช่องทาง (#660), การ์ดบัญชีในหน้าปฏิทิน (#663)
  - versionCode 2025 / versionName 1.0.0 เซ็นด้วย upload key; สิทธิ์ 17 ตัว = 15 ตัวของรุ่น 2023 (รวม `AD_ID`, `FOREGROUND_SERVICE_DATA_SYNC`) + `READ_MEDIA_VIDEO`, `READ_MEDIA_VISUAL_USER_SELECTED` และ `READ_EXTERNAL_STORAGE` (`maxSdkVersion` 32) จึงต้องกรอกแบบฟอร์ม "สิทธิ์เข้าถึงรูปภาพและวิดีโอ" ใน Play ก่อนส่งตรวจ (`docs/PLAY_STORE_LISTING.md` §6.2, คำตอบพร้อมวางใน `output/play-store/release-2025-notes.md`)
  - ตรวจแล้ว: `libapp.so` ชี้ `postdee-api.onrender.com` ไม่มีที่อยู่ Staging; `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`
  - SHA-256 `a231f0e3ed53230aadda0c694d35a5e98adda19288eb8d3d5c0928d51b15c677` (182,665,303 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2025`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2025.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **รุ่น 2024 ห้ามอัปโหลด:** สร้างจาก main เดียวกันก่อนหน้า (`E:/PostDeeBuild/aab-prod-2024`, มีไฟล์ `DO-NOT-UPLOAD.txt`) โดยตั้งตัวแปร `ORG_GRADLE_PROJECT_postdeeClipGallery=true` แต่ Gradle daemon ที่เปิดค้างอยู่ไม่เห็นตัวแปรนี้ ไฟล์จึงไม่มี `READ_MEDIA_VIDEO` (สคริปต์หยุดเองก่อนทำสำเนาให้ลาก); เลข 2024 ใช้ไปแล้ว รุ่นที่เปิดหน้าเลือกคลิปต้องส่งค่าผ่าน `--android-project-arg=postdeeClipGallery=true` เสมอ
- **ลองบนเครื่อง:** โค้ดหน้าเลือกคลิปเดียวกัน (แอป Staging 12331 จาก `6280c64e`) บน Pixel_8: ขอสิทธิ์, ตารางคลิป, อัลบั้ม, เลือกแล้วเข้าหน้าสร้างโพสต์, "เลือกจากที่อื่น", ปฏิเสธครั้งแรก/ครั้งที่สอง/อนุญาตในตั้งค่า ผ่านทั้งหมด; ยังไม่ได้ลองบนมือถือจริงและยังไม่ได้ลองรุ่น 2025 เอง
- **ถ้า Google ไม่อนุมัติ:** กระทบเฉพาะรุ่น 2025 ในแทร็ก Alpha; แอปใน Production (2023) ไม่เปลี่ยน; รุ่นถัดไปที่ build แบบไม่ส่ง `postdeeClipGallery` จะไม่มีสิทธิ์นี้และใช้หน้าเลือกของเครื่องตามเดิม
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2025

## เปิดรุ่น 2023 ให้ผู้ใช้ 100% — 12 ธันวาคม 2026

- **Google ตรวจผ่าน:** แจ้งเตือน Play Console "เผยแพร่การอัปเดตแอปแล้ว"; แทร็ก Production แสดง 2023 (1.0.0) "พร้อมให้บริการแก่ผู้ใช้ 20% ใน Google Play" เผยแพร่วันที่ 12 ธ.ค. 15:00 น. (ภายในวันเดียวกับที่ส่ง)
- **ที่มา:** เจ้าของถามว่าปล่อย 20% คืออะไร ได้คำอธิบายว่าตอนนี้มีเครื่องที่ติดตั้ง 8 เครื่อง (20% = 2 เครื่อง) และยังไม่มีลูกค้าจริง จึงแทบไม่ได้ช่วยลดความเสี่ยง แล้วสั่ง "ให้ 100 เลย"
- **ทำ:** แทร็ก Production → รุ่นต่างๆ → 2023 "จัดการการเปิดตัว" → "อัปเดตการเปิดตัว" → เปอร์เซ็นต์ 100 (เป้าหมาย 8 จาก 8 เครื่อง) → "อัปเดต"; Play ขึ้น "อัปเดตการเปิดตัวแบบทีละขั้นแล้ว" ไม่ต้องส่งตรวจใหม่
- **สถานะหลังทำ:** 2023 (1.0.0) "พร้อมให้บริการใน Google Play" แบบเต็ม 50 ประเทศ/ภูมิภาค; รุ่น 2021 ย้ายไป "ประวัติของรุ่นก่อนๆ"; เครื่องที่ติดตั้งแล้วจะได้อัปเดตตามรอบของ Play Store ในเครื่อง ไม่ใช่ทันที
- **ถ้ามีปัญหา:** เครื่องที่อัปเดตแล้วไม่ย้อนเป็น 2021 เอง ต้องแก้ด้วยรุ่นใหม่ที่เลขสูงกว่า 2023 (รุ่นถัดไปต้อง > 2023); ค่าแรกที่ควรดูคือ Android vitals ของรุ่น 2023 และ Crashlytics/Sentry ของ Production

## ส่งรุ่น 2023 เข้ารับการตรวจสอบ (แทร็ก Production ทยอยเปิด 20%) — 12 ธันวาคม 2026

- **ที่มา:** เจ้าของถามว่าต้องทำอะไรต่อ แล้วสั่ง "คุณทำให้ฉันเลย" (ขั้นที่เหลือคือใส่ข้อความประจำรุ่น ทยอยเปิด 20% กรอกแบบฟอร์มบริการเบื้องหน้าพร้อมวิดีโอ แล้วกดส่งตรวจ) ทำในเบราว์เซอร์ของแอปที่ล็อกอิน Play Console อยู่แล้ว; เจ้าของลาก `postdee-2023.aab` และวิดีโอสาธิตเข้าเอง (เครื่องมือเบราว์เซอร์เลือกไฟล์จากเครื่องไม่ได้)
- **แทร็ก Production:** releases/3 ใส่ App Bundle 2023 (1.0.0) API 24+ SDK เป้าหมาย 36 ไม่รวมรุ่น 2021; ชื่อรุ่น "2023 (1.0.0)"; บันทึกประจำรุ่น 3 ภาษา (`th`, `en-US`, `ja-JP`) จาก `output/play-store/release-2023-notes.md`; ทยอยเปิด 20% (เป้าหมาย 2 จาก 8 เครื่องที่ติดตั้ง) ในประเทศเป้าหมายทั้งหมด; ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" อุปกรณ์ที่รองรับไม่เปลี่ยน (โทรศัพท์ 12,696 ไม่มีเครื่องหลุด) ขนาดติดตั้งใหม่ 82.4 MB อัปเดต 3.86 MB
- **แบบฟอร์ม "สิทธิ์สำหรับบริการที่ทำงานอยู่เบื้องหน้า" (เนื้อหาแอป):** ครั้งแรกขั้นดูตัวอย่างขึ้นข้อผิดพลาด "คุณต้องแจ้งให้เราทราบว่าแอปของคุณใช้สิทธิ์เข้าถึงบริการที่ทำงานอยู่เบื้องหน้าหรือไม่"; แบบฟอร์มจริงถามแค่ว่างานใดต้องใช้ `FOREGROUND_SERVICE_DATA_SYNC` กับลิงก์วิดีโอของแต่ละงาน (ไม่มีช่องคำอธิบายตามที่ `docs/PLAY_STORE_LISTING.md` §6.1 คาดไว้); เลือก "การประมวลผลเครือข่าย → อื่นๆ" และ "การประมวลผลข้อมูลภายในเครื่อง → การแปลงสื่อ" ทั้งสองข้อใส่ลิงก์วิดีโอเดียวกัน: `postdee-background-send-demo.mp4` ใน Google Drive ของบัญชีเดียวกับ Play Console ตั้ง "ทุกคนที่มีลิงก์ดูได้" (ตรวจแล้วเปิดได้โดยไม่ล็อกอิน); ในวิดีโอยังเห็นชื่อบัญชีทดสอบ อีเมลและแจ้งเตือนส่วนตัวเบลอแล้ว
- **App Bundle Explorer:** 2023 มีสิทธิ์ 15 รายการ เทียบกับ 2021 ที่ 13 รายการ ต่างกันแค่ `FOREGROUND_SERVICE` และ `FOREGROUND_SERVICE_DATA_SYNC`; `com.android.vending.CHECK_LICENSE` อยู่ในทั้งสองรุ่น (Play เพิ่มเองจากการปกป้องอัตโนมัติ ไม่อยู่ใน manifest ที่ build); อุปกรณ์ที่รองรับ 19,775 เท่าเดิม; Obfuscation 71%
- **สถานะหลังส่ง (ผมโหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ": เวอร์ชันที่ใช้งานจริง 2023 (1.0.0) เริ่มการเปิดตัวแบบทีละขั้นที่ 20%; "สิ่งที่คุณบอกเรา": อัปเดตการประกาศ "บริการที่ทำงานอยู่เบื้องหน้า" แล้ว; ตรวจด่วนเหลือไม่เกิน 14 นาทีแล้วเข้าตรวจเนื้อหา; การเผยแพร่ที่จัดการปิดอยู่ ผ่านแล้วขึ้นให้ 20% ของผู้ใช้เอง; รุ่น 2021 ยังขายอยู่จนกว่า 2023 ผ่าน
- **ต่อไป:** ถ้าผ่านและไม่มีปัญหาใน 24 ชั่วโมง เพิ่มเป็น 100% ในหน้าแทร็ก Production (ต้องถามเจ้าของก่อน); ถ้า Google ขอแก้แบบฟอร์มบริการเบื้องหน้า กระทบเฉพาะรุ่น 2023
- **วิธีย้อนกลับ:** ระหว่างตรวจ "นำการเปลี่ยนแปลงออก" ในภาพรวมการเผยแพร่; หลังเผยแพร่ "หยุดการเปิดตัว" รุ่น 2023 ได้ (เครื่องที่อัปเดตแล้วไม่ย้อนกลับ) หรือสร้างรุ่นใหม่ที่เลขสูงกว่า 2023

## สร้างแอปรุ่น 2023 จาก main `4d3cb615` (ส่งโพสต์ต่อเมื่อออกจากแอป, รูปโปรไฟล์, งานคลิปทั้งหมดถึง PR #656) — 12 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "เตรียมขึ้นอัปเดตสโตร์ให้ฉันเลย ... เปิดเว็บให้พร้อมลากแล้วก็เปิดไฟล์พร้อมลาก" แล้ว "รอให้ครบก่อน" (รอ PR #648, #650, #653, #655) และก่อนนอน "พอตรวจเสร็จทุกอย่างก็อยากให้รวมโค้ดล่าสุดสร้างเป็นตัว2023ไว้ให้พร้อมลากเลย"; สร้างอย่างเดียว การอัปโหลดและส่งตรวจเจ้าของทำเอง
- **แอปรุ่น 2023:**
  - สร้างจาก main `4d3cb615` (Merge PR #656) ใน worktree แยก `E:/PostDeeBuild/prod-2023b` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2023`
  - สิ่งที่ต่างจากรุ่น 2022 (`afa39529`): ส่งโพสต์ต่อเมื่อออกจากแอป (#632) และยกเลิกการส่งชุดคลิป (#631), เลือกช่องทางก่อน (#618), คลิปแนวนอนเห็นภาพครบหรือเต็มจอ (#623, #629), ประโยคเปิดของแต่ละตอนและ "EP" (#620, #622, #624, #627, #635), จำช่องทางของแคปชั่น AI (#628, #630), แป้นพิมพ์ไม่หายหลังข้อความเตือน (#636), เอากรรไกรของตอนที่แบ่งออก (#637), เลือกหน้าปกแบบ TikTok และรูปโปรไฟล์ในเครื่อง (#640, #648), ภาพเล็กของคลิปที่เคยถูกบีบ (#643, #644, #646), Media3 ขนาดเต็มและกันแอปล่ม (#641, #645), เตรียมไฟล์ระหว่าง AI เขียนแคปชั่น (#649), AI ดูคลิป 5 นาทีแรกเร็วขึ้น (#650), คลิปที่เลือก คลิปที่ตัด และหน้าปกไม่หายเมื่อ Android ล้างแคช (#653, #655), AI ของชุดคลิปที่แบ่งเห็นต้นทุกตอน (#656)
  - versionCode 2023 / versionName 1.0.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…`; สิทธิ์ 14 ตัว = 12 ตัวของรุ่น 2022 + `FOREGROUND_SERVICE` และ `FOREGROUND_SERVICE_DATA_SYNC` (#632) จึงต้องกรอกแบบฟอร์ม "สิทธิ์ของบริการที่ทำงานอยู่เบื้องหน้า" ใน Play พร้อมวิดีโอสาธิต (`output/play-store/postdee-background-send-demo.mp4` อัดจาก Pixel_8 ส่งเป็นร่างเข้า TikTok หนึ่งครั้งตามที่เจ้าของอนุญาต "ส่งได้เลย"; คำตอบแบบฟอร์มอยู่ใน `docs/PLAY_STORE_LISTING.md` §6.1)
  - ตรวจใน `libapp.so`: มี TikTok App ID (ค้นแบบไบต์ ไม่แสดงค่า), ชี้ API `postdee-api.onrender.com` ไม่ใช่ Staging; `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`
  - SHA-256 `c52e47d8a188d39f340bbf81db7ec6625057638983d0191d3079de7fca8a6df6` (182,519,205 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2023b`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2023.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
  - ไฟล์ 2023 รอบแรกจาก main `eb6f7072` (SHA-256 `cc9e223a…`, `E:/PostDeeBuild/aab-prod-2023`) สร้างก่อน PR #656 เข้า main ไม่เคยอัปโหลด และห้ามอัปโหลด
- **ลองบนเครื่อง:** แอป Staging 12329 จาก main `4d3cb615` เดียวกัน (Pixel_8, SHA-256 `d2e1598f…`): รูปโปรไฟล์ครบ 5 ขั้น (เลือก ครอปวงกลม ขึ้นที่แก้ไขโปรไฟล์ บัญชี และหน้าหลัก ลบแล้วกลับเป็นตัวอักษร), พรีวิวหน้าปกแบบ TikTok, ภาพเล็กของคลิปที่เคยถูกบีบขึ้นครบเร็วพอๆ กับคลิปปกติ, คลิปที่เลือก (`files/picked_clips`) คลิปที่ตัด (`files/clip-split-work`) และหน้าปก (`files/cover-work`) อยู่ครบหลัง Android ล้างแคชทุกนาที; ข้อความประจำรุ่น 3 ภาษาอยู่ใน `output/play-store/release-2023-notes.md`
- **API Production ไม่ต้องเปลี่ยน:** Production ยังเป็น `97a13683`; main หลังจากนั้นมีแค่ PR #647 (บันทึกจำนวน token) และ #654 (Standard ส่งคลิปแบบ inline) ซึ่งแอปไม่ได้พึ่ง
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองส่งโพสต์จริงด้วยรุ่นนี้ (#649), แคปชั่น AI (#650, #656, ต้องใช้เครดิต) และการวัดผลโฆษณา TikTok บนมือถือจริง; ยังรอรัน `ci.yml` บน main หนึ่งรอบเมื่อ GitHub Actions เริ่มงานได้
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2023

## API Production: AI เขียนประโยคเปิดของแต่ละตอนในชุดคลิปที่แบ่ง (PR #622, PR #624) — 11 ธันวาคม 2026

- **ที่มา:** PR #622 (`POST /captions/generate-from-clip` รับ `parts` และตอบ `partOpenings`) และ PR #624 (ตอนของคนละช่องทางที่ช่วงเวลาทับกันใช้ประโยคเดียวกันได้ และ log `openingChecks`) ขึ้น Staging และลองกับ AI จริงบน Pixel_8 แล้ว (`docs/STAGING.md`, 11 ธ.ค., PR #625) ผมถามว่า "ให้ผมขึ้นเซิร์ฟเวอร์ Production เป็นรุ่นที่มีระบบประโยคเปิดแต่ละตอนตอนนี้เลยไหม?" เจ้าของตอบ "ได้เลย"
- **ขอบเขต:** `git diff --name-only 281b0a82 97a13683 -- apps/api render.yaml` มีแค่ 7 ไฟล์ใน `apps/api/src/modules/captions/` (`captionRoutes.ts`, `captionService.ts`, `captionTrace.ts`, `realClipCaptionProvider.ts` และเทสต์); ไม่มี migration ใน `apps/api/prisma`, ไม่มี environment variable ใหม่ (`env.ts`, `render.yaml`, `docs/RENDER_ENVIRONMENT_KEYS.md`, `apps/api/.env.example` ไม่เปลี่ยน); PR ที่ยังเปิดอยู่ (#617, #618, #621) ไม่แตะ `apps/api/`; ใช้ `trigger_deploy` ส่งปลาย main `97a13683` (เช็ก `git ls-remote origin refs/heads/main` ก่อนสั่ง) โค้ด API เท่ากับ `e613ace9` ที่ Staging รันอยู่ตั้งแต่ 02:17 น.
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (ทุก run จบ `startup_failure` ไม่มี job) ใช้หลักฐานในเครื่องทุกขั้นของ `ci.yml`: PR #622 head `51ba7117` บน main `155f15df` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/622#issuecomment-7596199814)) vitest 6,903 ผ่าน, `flutter analyze` ไม่มีปัญหา, `flutter test` 10,283 ผ่าน; PR #624 head `71458776` บน main `a1704b65` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/624#issuecomment-7597494199)) ทุกขั้นของ Backend API ผ่าน, vitest 6,914 ผ่าน ข้าม 230
- **จุดย้อนกลับ:** `dep-dcd54elbedkc73e2v170` (main `281b0a82`)
- **Deploy:** [`dep-dcdgpfa9lscs73bi7re0`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcdgpfa9lscs73bi7re0) commit `97a13683` (Merge PR #625, trigger `api`) เริ่ม 03:34:05 น. Live 11 ธ.ค. 03:35:44 น. (10 ธ.ค. 20:35:44 UTC); หลัง deploy `autoDeployTrigger` ยังเป็น `off`, `numInstances` 1, ไม่ถูกระงับ
- **ตรวจหลัง deploy:** log: "65 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `Free plan publisher: postpeer`, `AI caption slots` 3, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` resolved 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2, ไม่มี log ระดับ error หรือ warn; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`); `/posts`, `/publishing/readiness` และ `POST /captions/generate-from-clip` ไม่ล็อกอินได้ 401; `POST /ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion`, `/admin` 200 HTML
- **ลูกค้าเห็นอะไร:** ตอนนี้ไม่เปลี่ยน แอปที่ติดตั้งอยู่ (รุ่น 2022 ลงไป) ไม่ส่ง `parts` จึงได้ prompt และคำตอบแบบเดิม; ประโยคเปิดใช้ได้เมื่อแอปรุ่นที่มี PR #622 ขึ้น Play
- **ยังไม่ได้ทำ / ยังไม่แตะ:** ยังไม่ได้ขอแคปชั่นกับ AI จริงบน Production; ไม่ได้แก้ environment variable, ฐานข้อมูล, เว็บไซต์ `postdee.app`, Play Console; ยังต้องรัน `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **วิธีย้อนกลับ:** Rollback ไป `dep-dcd54elbedkc73e2v170` ใน Render Dashboard ไม่มี migration ให้ถอย แอปที่ส่ง `parts` มีเฉพาะรุ่น Staging จึงไม่มีลูกค้าที่พึ่งฟิลด์นี้

## ส่งรุ่น 2022 เข้าแทร็กทดสอบ Alpha เท่านั้น (ทดสอบวัดผลโฆษณา TikTok ก่อนปล่อยลูกค้า) — 10 ธันวาคม 2026

- **ที่มา:** รุ่น 2022 เป็นรุ่นแรกที่ชุดวัดผลของ TikTok เริ่มทำงานหลังผู้ใช้ล็อกอิน ผมแนะนำให้ลองกับผู้ทดสอบก่อน เจ้าของตอบ "ใส่ Alpha เลย" (เตรียม) และ "ส่งเลย" (ส่งตรวจ) ทำในเบราว์เซอร์ของแอปที่ล็อกอิน Play Console อยู่แล้ว; เจ้าของลาก `postdee-2022.aab` เข้าเองหลังผมยืนยันว่าไฟล์ตรงกับ main ล่าสุด (main มีแต่บันทึก PR #615 เพิ่มหลัง `afa39529`; ไม่มี branch ที่อัปเดตใน 2 วันและมีงานที่ main ยังไม่มี; PR ที่เปิดอยู่มีแค่ #384 และ #323)
- **แทร็ก "การทดสอบแบบปิด - Alpha":** releases/16 ใส่ App Bundle 2022 (1.0.0) API 24+ SDK เป้าหมาย 36 ไม่รวมรุ่น 2021; ชื่อรุ่น "2022 (1.0.0)"; บันทึกประจำรุ่น 3 ภาษา (`th`, `en-US`, `ja-JP`): คลิปที่อยู่ใน Google Photos แต่ยังไม่อยู่ในเครื่องจะบอกว่ากำลังดาวน์โหลดและไปกี่เปอร์เซ็นต์แล้ว / ปรับปรุงความเสถียรและแก้ไขข้อผิดพลาดเล็กน้อย; เปิดตัว 100%; ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" อุปกรณ์ที่รองรับไม่เปลี่ยน (โทรศัพท์ 12,692 ไม่มีเครื่องหลุด) ขนาดติดตั้งใหม่ 82.3 MB อัปเดต 2.33 MB
- **สถานะหลังส่ง (ผมโหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" มีรายการเดียว: การทดสอบแบบปิด - Alpha 2022 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ; ตรวจด่วนเหลือไม่เกิน 13 นาทีแล้วเข้าตรวจเนื้อหา; การเผยแพร่ที่จัดการปิดอยู่ ผ่านแล้วขึ้นให้ผู้ทดสอบเอง; แทร็ก Production ยังเป็นรุ่น 2021
- **ผู้ทดสอบ Alpha:** Google Groups `postdee-testers@googlegroups.com` และ `testers-community@googlegroups.com`; ไม่ได้แก้รายชื่อ
- **ต่อไป:** หลังอนุมัติ เจ้าของอัปเดตแอปบนมือถือจาก Play แล้วล็อกอิน; ผมดูใน TikTok Events Manager ว่าได้เหตุการณ์ติดตั้งและเปิดแอป และดูว่าแอปไม่ปิดตัวเอง (Crashlytics); ผ่านแล้วจึงถามเจ้าของเรื่องปล่อยรุ่นเดียวกันในแทร็ก Production
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่รู้ผลตรวจ; ชุดวัดผลของ TikTok ยังไม่เคยทำงานบนมือถือ; ข้อมูลการจ่ายเงินใน TikTok Ads Manager ยังไม่ได้ตั้ง

## สร้างแอปรุ่น 2022 จาก main `afa39529` (เปิดวัดผลโฆษณา TikTok) — 10 ธันวาคม 2026

- **ที่มา:** เจ้าของตอบ "ทำให้ฉันหน่อย" กับขั้น "ทำแอปรุ่นถัดไป (สูงกว่า 2021) ที่ใส่รหัสแอปและ App Secret ลองบนมือถือจริงว่า TikTok ได้รับข้อมูล แล้วส่งขึ้น Play ซึ่งการส่งขึ้น Play ต้องรอคุณอนุมัติก่อน"; PR #614 ให้แอปส่ง App Secret ให้ชุดวัดผลของ TikTok (รวมเข้า main จากผลตรวจในเครื่องครบทุกขั้น เพราะ GitHub Actions ยังเริ่มงานไม่ได้)
- **ค่าตั้งของรุ่นนี้:** เจ้าของบันทึก App Secret ลงใน `production.local.json` ของ root checkout เอง (สคริปต์อ่านจากคลิปบอร์ดหลังเจ้าของกด Enter ไม่แสดงค่า) พร้อม `TIKTOK_APP_ID` `7717622325583069236`
- **แอปรุ่น 2022:**
  - สร้างจาก main `afa39529` ใน worktree แยก `E:/PostDeeBuild/prod-2022` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2022`
  - สิ่งที่ต่างจากรุ่น 2021 (`bf9d1167`): PR #603 (กดรีเฟรชแล้วการเชื่อมบัญชีที่ค้างเสร็จได้; ส่วน API อยู่บน Production แล้วตาม #608), #612 (คลิปที่อยู่แค่ใน Google Photos ขึ้นว่ากำลังดาวน์โหลด), #614 (ส่ง App Secret ให้ TikTok)
  - versionCode 2022 / versionName 1.0.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…`; สิทธิ์ 12 ตัวเหมือนรุ่น 2021 ทุกตัว (รวม `AD_ID`)
  - ตรวจใน `libapp.so`: มี TikTok App ID และ App Secret (ค้นแบบไบต์ ไม่แสดงค่า), ชี้ API `postdee-api.onrender.com` ไม่ใช่ Staging; `resources.txt` เก็บ `com_crashlytics_RequireBuildId` และ `default_web_client_id`; กฎ R8 มี `-dontoptimize` เฉพาะในคอมเมนต์; DEX 9,490,416 ไบต์ใน `classes.dex` ไฟล์เดียว
  - SHA-256 `230b0d4fc38de4f32bbd6089dce38a827880419fc456092731cab1c7025f99f5` (181,994,963 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `permissions.txt`, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2022`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2022.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้อัปโหลดเข้า Google Play (ต้องถามเจ้าของก่อน); ชุดวัดผลของ TikTok ยังไม่เคยเริ่มทำงานบนมือถือ รุ่นนี้เป็นรุ่นแรกที่เปิด จึงควรลองบนมือถือจริงก่อนปล่อยให้ทุกคน
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2022

## สร้างรหัสแอป TikTok (TikTok App ID) สำหรับวัดผลโฆษณา — 10 ธันวาคม 2026

- **ที่มา:** หลังแอปขึ้นร้านแล้ว เจ้าของถามว่าตอนนี้ขาดแค่รหัสแอป TikTok ใช่ไหม ผมถาม "ให้ผมเปิดหน้า Events Manager ในบัญชีโฆษณา TikTok ของคุณ แล้วสร้างรหัสแอปสำหรับ PostDee เลยไหมครับ?" เจ้าของตอบ "สร้างเลย" ทำในเบราว์เซอร์ของแอปที่ล็อกอิน TikTok Ads Manager อยู่แล้ว (advertiser 7717532516674109447)
- **ขั้นตอน:** Events Manager > Connect data source > App > TikTok SDK > Android; ลิงก์หน้าร้านแบบธรรมดาไม่ผ่าน ("crawl app info failed" และ TikTok แนะนำให้ใส่รหัสประเทศถ้าแอปขายเฉพาะบางประเทศ) เพราะ Play ไม่ได้ขายแอปในประเทศของตัวอ่านหน้าร้านของ TikTok; ลิงก์ที่ต่อท้าย `&gl=TH` ผ่าน เจอ "PostDee" แล้วกด Create ขึ้น "App connection created."
- **ผล:** TikTok App ID `7717622325583069236` สำหรับ `com.postdee.postdee_mobile`; หน้า Initialize app แสดง App Secret ครั้งเดียว (TikTok ไม่เก็บไว้) ให้เจ้าของคัดลอกเก็บเอง ไม่ใส่ใน repo
- **พบระหว่างตรวจ:** SDK 1.7.1 ที่แอปใช้เซ็นการส่งเหตุการณ์ด้วย App Secret (`X-TT-Signature`) แต่ `TikTokAdMeasurement.kt` ส่ง `null` เป็น access token จึงส่งลายเซ็นว่าง รุ่นถัดไปควรใส่ App Secret ด้วย (รายละเอียดใน `docs/GO_LIVE.md` แถว TikTok ad measurement)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีแอปรุ่นใดที่ใส่รหัสนี้ (ต้องสร้างรุ่นที่สูงกว่า 2021 และส่ง Play โดยเจ้าของอนุมัติก่อน); ยังไม่ได้ตั้งค่าการจ่ายเงินใน TikTok (เลขผู้เสียภาษีเจ้าของต้องพิมพ์เอง); แถบแดง "ad placement agreement is not effective yet" ยังขึ้นอยู่; ยังไม่ได้ทำขั้น 4–5 ของคู่มือ SDK ใน Events Manager (Implement event code, Verify setup)

## ส่งหน้าร้านชุดใหม่ (รูปหน้าจอสีเขียว ข้อความไทย อังกฤษ ญี่ปุ่น) เข้ารับการตรวจสอบของ Google Play — 10 ธันวาคม 2026

- **ที่มา:** หลังแอปขึ้นร้าน เจ้าของเห็นรูปหน้าจอชุดเดิมบนหน้าร้านและถาม "ทำไมขึ้นภาพแบบนี้ เคยออกแบบภาพไว้แล้วสวยกว่านี้"; ผมตรวจแล้วพบว่าหน้าร้านชุดใหม่ (รูป 8 รูปต่อภาษา และข้อความไทย อังกฤษ ญี่ปุ่น ทำไว้ 8 ธ.ค.) ถูกบันทึกเป็นฉบับร่างใน "ข้อมูลสินค้าใน Store" และไม่เคยถูกส่ง เพราะฉบับร่างหน้าร้านไม่เข้ารายการรอส่งจนกว่าจะกด "บันทึก" ในขั้นรีวิวของหน้านั้น
- **แก้ก่อนส่ง (เจ้าของ "เติมเลย"):** บรรทัดภาษาในแอปของคำอธิบายแบบเต็มทั้ง 3 ภาษาเพิ่มสเปนและโปรตุเกส (PR #610) ตรวจหลังโหลดหน้าใหม่: ไทย 1,052 อักขระ อังกฤษ 1,312 ญี่ปุ่น 688 และรูปภาษาละ 8 รูป
- **เจ้าของทำเอง:** กด "ถัดไป" ในหน้าข้อมูลสินค้าใน Store; ขั้นรีวิวมีคำถามใหม่ "การประกาศเนื้อหา AI" ผมแนะนำ "ไม่ติดป้ายกำกับเนื้อหา" เพราะหน้าช่วยเหลือของ Play (answer 17262077) ให้ประกาศรูปและวิดีโอที่ AI สร้างหรือแก้ไข ส่วนรูปของเราเป็นหน้าจอจริงจากแอปที่จัดกรอบด้วยเครื่องมือธรรมดาและภาพสินค้าตัวอย่างวาดด้วยสคริปต์; จากนั้นเจ้าของกด "บันทึก" แล้วกด "ส่งการเปลี่ยนแปลง 5 รายการเข้ารับการตรวจสอบ" ในภาพรวมการเผยแพร่
- **สถานะ (ผมโหลดหน้าใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" ตรวจด่วนเหลือไม่เกิน 13 นาที แล้วเข้าตรวจเนื้อหาเอง; 5 รายการ: เพิ่มภาษา ja-JP, เพิ่มภาษา en-US, เปลี่ยนคำอธิบายสั้น (ไทย), เปลี่ยนคำอธิบายแบบเต็ม (ไทย), เปลี่ยนภาพหน้าจอโทรศัพท์ (ไทย)
- **ต่อไป:** การเผยแพร่ที่จัดการปิดอยู่ ถ้าผ่าน หน้าร้านเปลี่ยนเอง; ยังไม่ได้ดูหน้าร้านหลังอนุมัติ

## Google Play อนุมัติรุ่น 2021 แล้ว แอปขึ้นร้านให้ทุกคนโหลดใน 50 ประเทศ — 10 ธันวาคม 2026

- **ที่มา:** เจ้าของถาม "ตอนนี้ 2021 ขึ้นให้โหลดสโตร์ยัง" หลังกดส่งตรวจ (หัวข้อ "ส่งรุ่น 2021 … เข้ารับการตรวจสอบ" ด้านล่าง)
- **Play Console (อ่านเมื่อ ~14:28 น. ไทย):** ภาพรวมการเผยแพร่ไม่มีรายการรอส่งหรือรอตรวจแล้ว และขึ้น "เผยแพร่ล่าสุดเมื่อ 10 ธันวาคม 2026"; แทร็ก Production ขึ้น "ใช้งานอยู่ รุ่นล่าสุด: 2021 (1.0.0) 50 ประเทศ/ภูมิภาค"; แถบเตือนว่าจะนำบัญชีนักพัฒนาออกวันที่ 8 ม.ค. 2027 ไม่ขึ้นในหน้าแทร็กและหน้าแรกของบัญชีแล้ว (ไม่ได้ดูว่าเพราะอะไร)
- **หน้าร้านสาธารณะ:** `https://play.google.com/store/apps/details?id=com.postdee.postdee_mobile` ตอบ 200 ทั้ง `hl=th` และ `hl=en&gl=US` (ก่อนอนุมัติตอบ 404) หน้าไทยมีปุ่ม "ติดตั้ง" เวอร์ชัน 1.0.0 และอัปเดตเมื่อ 10 ธ.ค. 2569
- **เซิร์ฟเวอร์ที่แอปนี้คุยด้วย:** Production API `dep-dcd54elbedkc73e2v170` (main `281b0a82`, มีการแก้ PR #603) สถานะ live ตั้งแต่ 07:20 UTC; `/health` และ `/ready` ตอบ 200
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ติดตั้งรุ่น 2021 จาก Play บนมือถือจริง; ร้านอาจใช้เวลาหลายชั่วโมงกว่าทุกเครื่องและทุกประเทศจะเห็นรุ่นใหม่; ขอ TikTok App ID ได้แล้วเพราะหน้าแอปเปิดสาธารณะ (ใส่ในรุ่นถัดไปที่สูงกว่า 2021)

## API Production: เชื่อมบัญชีโซเชียลที่ค้างไว้ตอน Android ปิดแอปให้เสร็จ (PR #603) — 10 ธันวาคม 2026

- **ที่มา:** ผลตรวจจากภายนอกรอบ 2 ข้อ 2: ถ้า Android ปิด PostDee ระหว่างที่ผู้ขายยืนยันบัญชีในเบราว์เซอร์ แอปจะลืมรหัสของการเชื่อมนั้น และบัญชีไม่ถูกบันทึก PR #603 (main `f973f62b`) ให้ `POST /social-connections/refresh` ที่ไม่มีรหัสนั้นบันทึกการเชื่อมที่ค้างของผู้ใช้คนเดียวกันให้เสร็จ เฉพาะกรณีที่สำเร็จชัดเจน และขึ้น Staging แล้ว (`docs/STAGING.md`, PR #605) ผมถามว่า "Deploy this fix to the Production API?" เจ้าของตอบ "Yes, deploy"
- **ขอบเขต:** `git diff --name-only 6e142284 281b0a82 -- apps/api render.yaml` มีแค่ไฟล์ของ PR #603 (`socialConnections/*`, `freePlanPostPeer.flow.test.ts`, `monitoring/sentryMonitoring.ts`); ไม่มี migration, ไม่มี environment variable ใหม่, `env.ts` และ `render.yaml` ไม่เปลี่ยน; หลัง `f973f62b` main มีแค่เอกสาร (`docs/PRODUCTION.md`, `docs/STAGING.md`) จึงใช้ `trigger_deploy` ส่งปลาย main `281b0a82` (เช็ก `git ls-remote origin refs/heads/main` ก่อนสั่ง) โค้ด API เท่ากับ `f973f62b` ที่ Staging รันอยู่ตั้งแต่ 13:31 น. และ log ของ Staging ไม่มี error หรือ warn ตั้งแต่นั้น
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run `48487569054` และ `48490414590` จบ `startup_failure` ไม่มี job) ใช้หลักฐานในเครื่องทุกขั้นของ `ci.yml`: head `780edab5` ของ PR #603 บน main `ec09fc75` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/603#issuecomment-7577436234)) และ head `7d00b6d6` ของ PR #605 บน main `07e52585` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/605#issuecomment-7577841957)): API 6,823 ผ่าน ข้าม 230, `flutter analyze` ไม่มีปัญหา, `flutter test` 10,216 ผ่าน; ชุดทดสอบฐานข้อมูลจริง `socialConnectionLinking` 28 ผ่าน
- **จุดย้อนกลับ:** `dep-dcd2lvc0916s73b517u0` (main `6e142284`)
- **Deploy:** [`dep-dcd54elbedkc73e2v170`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcd54elbedkc73e2v170) commit `281b0a82` (Merge PR #607, trigger `api`) เริ่ม 14:18:18 น. Live 10 ธ.ค. 14:20:04 น. (07:20:04 UTC); หลัง deploy `autoDeployTrigger` ยังเป็น `off`, `numInstances` 1
- **ตรวจหลัง deploy:** log: "65 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` resolved 2 เท่ากับตำแหน่ง `cf-connecting-ip`, ไม่มี log ระดับ error หรือ warn; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`); `/posts`, `/publishing/readiness` และ `POST /social-connections/refresh` ไม่ล็อกอินได้ 401; `POST /ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion`, `/admin` 200 HTML
- **ข้อจำกัด:** แอปที่ติดตั้งอยู่ (รุ่น 2021 ลงไป) ส่ง refresh แบบไม่มีรหัสเฉพาะเมื่อผู้ขายกดปุ่มรีเฟรชในหน้าเชื่อมบัญชี ภายใน 10 นาทีที่การเชื่อมยังไม่หมดอายุ การเปิดหน้านั้นเฉยๆ หรือกดเชื่อมใหม่ไม่ช่วย (`API.md`, `POST /social-connections/refresh`)
- **ยังไม่ได้ทำ / ยังไม่แตะ:** ยังไม่ได้ลองเชื่อมบัญชีจริงบนมือถือกับ Production; ไม่ได้แก้ environment variable, ฐานข้อมูล, เว็บไซต์ `postdee.app` (งานนี้ไม่มีส่วนของแอปหรือเว็บ), Play Console; ยังต้องรัน `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **วิธีย้อนกลับ:** Rollback ไป `dep-dcd2lvc0916s73b517u0` ใน Render Dashboard ไม่มี migration ให้ถอย บัญชีที่ถูกบันทึกเสร็จไปแล้วเป็นแถวการเชื่อมปกติและยังอยู่

## ส่งรุ่น 2021 (แทร็ก Production 50 ประเทศ และแทร็ก Alpha) เข้ารับการตรวจสอบของ Google Play — 10 ธันวาคม 2026

- **ที่มา:** หลังเตรียมรายการรอส่งครบ (สองหัวข้อถัดไป) เจ้าของกด "ส่งการเปลี่ยนแปลง 4 รายการเข้ารับการตรวจสอบ" เองในเบราว์เซอร์ของแอป
- **สถานะหลังส่ง (ผมโหลดหน้าภาพรวมการเผยแพร่ใหม่แล้วอ่าน):** "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" — "ตอนนี้การเปลี่ยนแปลงของคุณอยู่ระหว่างการตรวจสอบ"; รายการ: เวอร์ชันที่ใช้งานจริง 2021 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ, เพิ่ม 50 ประเทศ/ภูมิภาค, การทดสอบแบบปิด - Alpha 2021 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ, ความปลอดภัยของข้อมูล; "สิ่งที่คุณบอกเรา": อัปเดตการประกาศรหัสโฆษณาแล้ว (ใช่)
- **ต่อไป:** การเผยแพร่ที่จัดการปิดอยู่ ถ้า Google ตรวจผ่าน แอปขึ้นร้านใน 50 ประเทศเองทันที และผู้ทดสอบ Alpha ได้รุ่น 2021; Google บอกว่าการตรวจปกติไม่เกิน 7 วัน; หลังหน้าแอปเปิดสาธารณะแล้วจึงขอ TikTok App ID ได้ (ใส่ในรุ่นถัดไปที่สูงกว่า 2021)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองรุ่น 2021 บนมือถือจริง; ยังไม่รู้ผลตรวจ; แถบเตือนว่าบัญชีนักพัฒนาจะถูกนำออกวันที่ 8 ม.ค. 2027 ยังขึ้นอยู่ (รอ Google ตรวจเอกสารบัญชีรับเงิน)

## เพิ่มละตินอเมริกา 13 ประเทศและประเทศเกาะ 14 ประเทศในแทร็ก Production ของ Google Play (บันทึกแล้ว ยังไม่ส่งตรวจ) — 10 ธันวาคม 2026

- **ที่มา:** หลังใส่รุ่น 2021 (หัวข้อถัดไป) ผมถามว่า "ให้ผมเพิ่ม 27 ประเทศนี้ (ละตินอเมริกา 13 + เกาะ 14) เข้าแทร็ก Production ก่อนคุณกดส่งไหมครับ?" เจ้าของตอบ "เพิ่มเลย"; ประเทศเหล่านี้มีราคาใน base plan `monthly` ของสินค้าทั้ง 12 ตัวแล้ว (หัวข้อละตินอเมริกา 9 ธ.ค. และประเทศเกาะ 10 ธ.ค.) และรุ่น 2021 มีรายชื่อประเทศเหล่านี้ในแอปแล้ว (PR #583, #584)
- **ที่ทำ:** แท็บ "ประเทศ / ภูมิภาค" ของแทร็ก Production → "แก้ไขประเทศ/ภูมิภาค" ค้นหาแล้วติ๊กทีละประเทศ: เม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว บราซิล ฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน เกรเนดา; ก่อนบันทึกอ่านสถานะทุกแถว (178 ประเทศ) ได้ 50 ประเทศที่ติ๊ก ตรงกับ 23 เดิม + 27 ใหม่ ไม่มีเกินหรือขาด แล้วกด "บันทึก"
- **ผล:** หน้าสรุปแทร็กขึ้น "50 ประเทศ/ภูมิภาค"; ภาพรวมการเผยแพร่ยังเป็น 4 รายการ ข้อประเทศเปลี่ยนเป็น "เพิ่ม 50 ประเทศ/ภูมิภาค" (ส่งผลต่อแทร็กอื่นๆ) ร่วมกับรุ่น 2021 ของ Production และ Alpha และ Data safety
- **ข้อควรรู้:** ประเทศเกาะ 14 ประเทศขายแพ็กเกจได้แต่ไม่มี SMS ยืนยันเบอร์ ตามที่ตัดสินใจไว้ใน PR #584 (นโยบาย SMS ของ Firebase ยังเป็น 36 ประเทศ); ยังไม่ได้กด "ส่งการเปลี่ยนแปลง"

## ใส่รุ่น 2021 ในแทร็ก Production และ Alpha ของ Google Play (บันทึกแล้ว ยังไม่ส่งตรวจ) — 10 ธันวาคม 2026

- **ที่มา:** หลังสร้าง AAB 2021 (หัวข้อถัดไป) ผมถามว่า "ให้ผมเปิด Play Console เพื่อใส่รุ่น 2021 แทนรุ่น 2020 ในแทร็ก Production แบบบันทึกเป็นร่างไว้ก่อน (ยังไม่ส่งตรวจ) ไหมครับ?" เจ้าของตอบ "เปิดเลย" ทำในเบราว์เซอร์ของแอปที่ล็อกอิน Play Console อยู่แล้ว; เจ้าของลาก `postdee-2021.aab` เข้าเอง
- **ก่อนเริ่ม:** แทร็ก Production มีรุ่น 2020 (releases/1) "ยังไม่ได้ส่งไปตรวจสอบ" อยู่ในรายการรอส่งพร้อม 23 ประเทศและ Data safety หน้าสรุปแทร็กเขียน "ใช้งานอยู่ ... ติดตั้ง 6 ครั้ง" แต่รุ่นยังไม่ถูกส่ง
- **แทร็ก Production:** "สร้างรุ่นใหม่" ได้ releases/2 ที่ไม่รวมรุ่น 2020; Play อ่านไฟล์เป็น 2021 (1.0.0) API 24+ SDK เป้าหมาย 36; ชื่อรุ่น "2021 (1.0.0)"; บันทึกประจำรุ่นคัดลอกจากรุ่น 2020 ของแทร็กนี้ (ข้อความเปิดตัว 3 ภาษา `th`, `en-US`, `ja-JP` ชุดเดิม); เปิดตัว 100% ในประเทศเป้าหมายทั้งหมด; อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,695, ไม่มีอุปกรณ์หลุด), ขนาดติดตั้งใหม่ 82.3 MB (+156 KB)
- **ข้อผิดพลาด AD_ID และวิธีผ่าน:** คำประกาศรหัสโฆษณาที่ตอบ "ใช่" ไว้ (PR #598) ทำให้ Play ไม่ให้บันทึกรุ่น 2021 เข้ารายการรอส่ง ("ไฟล์ Manifest ในอาร์ติแฟกต์ที่มีการใช้งานรายการใดรายการหนึ่งของคุณไม่มีสิทธิ์ ... AD_ID") เพราะรุ่น 2020 ที่ผู้ทดสอบ Alpha ใช้อยู่ไม่มีสิทธิ์นั้น; หน้าช่วยเหลือของ Google ไม่ได้อธิบายลำดับการเปลี่ยน เจ้าของอนุมัติทีละขั้น ("ใส่เลย", "เริ่มเลย"):
  1. แทร็ก "การทดสอบแบบปิด - Alpha": สร้าง releases/15 ใส่ App Bundle 2021 จากคลัง ไม่รวม 2020 บันทึกประจำรุ่นภาษาไทย 5 บรรทัด ("แพ็กเกจ Business โพสต์ได้ 700 โพสต์ต่อเดือน และหน้าแพ็กเกจอ่านง่ายขึ้น" / "ตั้งเวลาโพสต์ล่วงหน้าได้ 10, 15 หรือ 30 วันตามแพ็กเกจ" / "แชทช่วยเหลือกับน้องดีสำหรับแพ็กเกจที่ชำระเงิน" / "เพิ่มภาษาสเปนและโปรตุเกส และเปิดให้ใช้ในประเทศเพิ่มขึ้น" / "แก้ไขข้อผิดพลาดหลายจุด เช่น ฉบับร่าง แคปชั่น AI และการแจ้งเตือน"); ขั้นดูตัวอย่างขึ้นข้อผิดพลาดเดียวกัน
  2. เปลี่ยนคำประกาศรหัสโฆษณาเป็น "ไม่" ชั่วคราว แล้วบันทึกทั้งสองรุ่น: ขั้นดูตัวอย่างขึ้น "พร้อมเปิดตัว" ทั้งแทร็ก Production และ Alpha ไม่มีข้อผิดพลาด
  3. การตรวจด่วนในภาพรวมการเผยแพร่จึงขึ้น "การประกาศรหัสโฆษณาไม่สมบูรณ์" (คำตอบ "ไม่" ขัดกับไฟล์ที่มี AD_ID) และไม่ให้ส่ง จึงเปลี่ยนกลับเป็น "ใช่" วัตถุประสงค์ "การวิเคราะห์" และ "การโฆษณาหรือการตลาด" เหมือนตอนกรอกเมื่อเช้า; รุ่นที่บันทึกแล้วยังอยู่ในรายการรอส่ง
- **รายการรอส่งตอนนี้ (ภาพรวมการเผยแพร่):** "ส่งการเปลี่ยนแปลง 4 รายการเข้ารับการตรวจสอบ": (1) เวอร์ชันที่ใช้งานจริง 2021 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ (2) เพิ่ม 23 ประเทศ/ภูมิภาค (3) การทดสอบแบบปิด - Alpha 2021 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ (4) ความปลอดภัยของข้อมูล; "สิ่งที่คุณบอกเรา": อัปเดตการประกาศรหัสโฆษณาแล้ว (ใช่); การเผยแพร่ที่จัดการปิดอยู่ ถ้าส่งแล้วผ่านตรวจ แอปจะขึ้นร้านเองทันที; การตรวจด่วนหลังเปลี่ยนคำประกาศกลับเป็น "ใช่" ผ่านแล้ว ("ตอนนี้คุณสามารถส่งการเปลี่ยนแปลงเข้ารับการตรวจสอบได้แล้ว") ไม่มีปัญหาค้าง
- **ไม่ได้ทำ:** ยังไม่ได้กด "ส่งการเปลี่ยนแปลง" (เจ้าของกดเอง); ประเทศของแทร็ก Production ยังเป็น 23 ประเทศเดิม ยังไม่ได้เพิ่มละตินอเมริกา 13 ประเทศและประเทศเกาะ 14 ประเทศที่ขายในราคาแล้ว (ต้องถามเจ้าของก่อน); ไม่ได้แตะหน้าร้านค้า ราคา สินค้า และ Data safety
- **วิธีย้อนกลับก่อนส่ง:** "ยกเลิกเวอร์ชันร่าง" ในรุ่น 2021 ของแต่ละแทร็ก (รุ่น 2020 ใน Alpha ยังใช้งานอยู่); หลังเผยแพร่ย้อนรุ่นไม่ได้ ต้องสร้างรุ่นใหม่ที่เลขสูงกว่า 2021

## สร้างแอปรุ่น 2021 จาก main `bf9d1167` (รวมงานแก้ก่อนเปิดขายและผลตรวจจากภายนอกสองรอบ) — 10 ธันวาคม 2026

- **ที่มา:** รุ่น 2020 ที่เตรียมไว้ในแทร็ก Production ยังไม่มีงานที่เข้า main หลังจากนั้น (เช่น Business ยังเขียนว่า "โพสต์ไม่จำกัด") หลังงานแก้จากผลตรวจก่อนรุ่น 2021 (PR #593) และผลตรวจจากภายนอกรอบ 2 (PR #600) เข้า main แล้ว เจ้าของให้เช็กว่ารุ่นที่จะสร้างเป็นโค้ดล่าสุด แล้วสั่ง "สร้างเลย" (สร้างอย่างเดียว การอัปโหลดและส่งตรวจต้องถามแยก)
- **เช็กก่อนสร้าง:** `origin/main` = `bf9d1167` (Merge PR #601); ไม่มี branch บน GitHub หรือในเครื่องที่อัปเดตใน 3 วันล่าสุดและมี commit ที่ main ยังไม่มี; PR ที่เปิดอยู่มีแค่ #384 (ร่างที่พักไว้ ห้าม merge) และ #323 (บันทึกเก่า); ไม่มีการแก้ `apps/api` หลัง `6e142284` ที่ Production API รันอยู่
- **แอปรุ่น 2021:**
  - สร้างจาก main `bf9d1167` ใน worktree แยก `E:/PostDeeBuild/prod-2021` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2021` (รันผ่าน `powershell.exe -File` จาก Bash, TEMP/TMP บนไดรฟ์ E:, ไม่ตั้ง `JAVA_TOOL_OPTIONS`) สร้างเสร็จ 10 ธ.ค. 13:17 น.
  - สิ่งที่ต่างจากรุ่น 2020 (`9a88cb40`): PR #570 (Business 700 โพสต์ต่อเดือน, จำนวนชุดบัญชีเพิ่มตามแพ็กเกจ), #574/#576 (แชทช่วยเหลือสำหรับแพ็กเกจที่ชำระเงิน ผู้ช่วยชื่อน้องดี), #580 (ตั้งเวลาล่วงหน้า 10/15/30 วัน และหน้าแพ็กเกจแบบใหม่), #582 (ข้อกำหนด 1.4 / นโยบายความเป็นส่วนตัว 1.3), #583 (ละตินอเมริกา 13 ประเทศ ภาษาสเปนและโปรตุเกส), #584 (ประเทศเกาะ 14 ประเทศโดยไม่มี SMS), #586 (ผลตรวจจากภายนอกรอบ 1), #592 (วัดผลโฆษณา TikTok แต่ยังปิดอยู่), #593 (งานแก้ก่อนรุ่น 2021), #600 (ผลตรวจจากภายนอกรอบ 2)
  - versionCode 2021 / versionName 1.0.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…`; สิทธิ์ 12 ตัว = 11 ตัวเดิมของรุ่น 2018-2020 บวก `com.google.android.gms.permission.AD_ID` (วัดผลโฆษณา TikTok จาก PR #592 คำตอบ Advertising ID และ Data safety บันทึกใน Play Console แล้วตาม PR #598); `resources.txt` มี `com_crashlytics_RequireBuildId` ("reachable from keep xml file"); `libapp.so` มี `postdee-api.onrender.com` และไม่มีที่อยู่ API ของ Staging; `TIKTOK_APP_ID` ว่าง การวัดผลโฆษณา TikTok จึงยังปิด
  - กฎ R8 ที่รวมแล้วไม่มี `-dontoptimize`; โค้ด DEX 9,490,300 ไบต์ใน `classes.dex` ไฟล์เดียว (รุ่น 2020: 9,205,928 ไบต์)
  - SHA-256 `9dca995255ac1177ceb5913ea8d63c40bdc0748eee66f97378563073643c4114` (181,973,791 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2021`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2021.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้อัปโหลดเข้า Google Play (ต้องถามเจ้าของก่อน: ใส่รุ่น 2021 แทนรุ่น 2020 ในแทร็ก Production ที่บันทึกไว้ แล้วปุ่ม "ส่งการเปลี่ยนแปลง" จะส่งรุ่น 2021, การเพิ่ม 23 ประเทศ และ Data safety พร้อมกัน); ยังไม่ได้ลองรุ่นนี้บนมือถือ งานแก้ฝั่งแอปตั้งแต่รุ่น 2020 ตรวจด้วยเทสต์ (`flutter test` ผ่านครบบน head ของ PR #600 และ PR #601)
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2021

## API Production และเว็บ `postdee.app`: แก้จุดที่พบก่อนสร้างแอปรุ่น 2021 (PR #593) — 10 ธันวาคม 2026

- **ที่มา:** ผลตรวจความพร้อมก่อนสร้างแอปรุ่น 2021 (main `496fa814`) สรุปว่ายังไม่พร้อม เจ้าของสั่ง "แก้เลย" และ "รวมทั้งสองข้อ" งานแก้รวมเป็น PR #593 (main `ff62bf6e`) ขึ้น Staging แล้ว (`docs/STAGING.md`) ผมถามว่า "ให้ผมขึ้นเซิร์ฟเวอร์ Production จาก main 6e142284 (สำรองฐานข้อมูลก่อน) และอัปเดตเว็บไซต์ postdee.app เป็นรุ่นเดียวกันเลยไหมครับ?" เจ้าของตอบ "ขึ้นเลย"
- **สิ่งที่ขึ้น (API):** โพสต์ตั้งเวลาของสมาชิกที่จ่ายเงินไม่ถูกยกเลิกเมื่อการแจ้งต่ออายุมาช้า (ผ่อนผัน 24 ชั่วโมงเฉพาะการเช็กแพ็กเกจของโพสต์ตั้งเวลา); เช็กผลโพสต์ที่ตั้งไว้นานกว่า 30 นาทีครั้งแรก 10 นาทีหลังรับงาน; โพสต์แพ็กเกจฟรีจบสถานะทันทีเมื่อช่องทางสุดท้ายเสร็จ; เครดิตที่คืนข้ามเดือนนับในเดือนที่คืน; โพสต์ที่ใช้เครดิตต้อนรับไม่นับรวมโควตาเดือนแรกที่จ่ายเงิน; ลดจำนวนชุดบัญชีเพิ่มได้เมื่อซื้อเต็มเพดาน; ข้อความตายตัวของน้องดีตามภาษาแอปสมาชิกและปิดเบอร์โทรทุกรูปแบบก่อนส่งให้ AI; ไม่มี environment variable ใหม่ (`git diff 496fa814 6e142284 -- apps/api/src/config/env.ts render.yaml` ว่าง)
- **สำรองฐานข้อมูล:** migration `20261210120000_post_unit_returns_free_welcome` เป็นแบบเพิ่มอย่างเดียว (ตาราง `MonthlyPostUnitReturn` และคอลัมน์ `Post.freeWelcome` ค่าเริ่มต้น `false`) ซึ่งตามขั้นตอนไม่ต้อง export แต่ผมรับปากเจ้าของไว้ จึงสร้าง logical export ของ `postdee-postgres` ที่หน้า Recovery ใน Render Dashboard (เบราว์เซอร์ในแอป Claude หลังเจ้าของล็อกอินให้) สร้างเมื่อ 10 ธ.ค. 11:28 น. ไฟล์ `.dir.tar.gz` สำเร็จ Render เก็บไว้อย่างน้อย 7 วัน ไม่ได้ดาวน์โหลดเพราะมีข้อมูลผู้ใช้; หน้าเดียวกันแสดงว่ามี point-in-time recovery ย้อนได้ 3 วันอยู่แล้ว
- **ประสานงาน:** ก่อน deploy พบว่าอีกแชท (งาน TikTok #592) เพิ่งขึ้น `70ab6555` (`dep-dcd2jn142hec738skkbg`, ส่วนด้านล่าง) จึงส่งข้อความถามก่อน อีกฝ่ายตอบว่าเสร็จแล้วและไม่แตะ Production ต่อ ระหว่างนั้น main ขยับเป็น `23abf294` (`6e142284` + บันทึกนี้ของอีกฝ่ายใน `docs/PRODUCTION.md` เท่านั้น) จึงไม่ใช้ `trigger_deploy` แต่ deploy `6e142284` ตรงตามที่อนุมัติด้วย Manual Deploy → "Deploy a specific commit" ใน Render Dashboard (เบราว์เซอร์ในแอป Claude); เว็บ `postdee.app` อัปโหลดโดยผมคนเดียว อีกแชทยกเลิกการอัปโหลดของตัวเอง
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run `48422043453`, `48425932728` และ `48432307098` จบ `startup_failure` ไม่มี job) ใช้หลักฐานในเครื่องทุกขั้นของ `ci.yml`: head `f40c312f` ของ PR #593 บน main `70ab6555` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/593#issuecomment-7569075440)) และ head `c10b0c14` ของ PR #595 บน main `ff62bf6e` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/595#issuecomment-7569513638)): API 6,807 ผ่าน ข้าม 229, `flutter analyze` ไม่มีปัญหา, `flutter test` 10,206 ผ่าน ข้าม 15
- **Deploy:** [`dep-dcd2lvc0916s73b517u0`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcd2lvc0916s73b517u0) commit `6e142284` (Merge PR #595) เริ่ม 11:30:53 น. Live 10 ธ.ค. 11:32:36 น. (04:32:36 UTC) แทน `dep-dcd2jn142hec738skkbg` (`70ab6555`); log แสดง `Applying migration 20261210120000_post_unit_returns_free_welcome` และ `All migrations have been successfully applied.` ก่อนเริ่มระบบ; auto-deploy ยังปิด (`autoDeployTrigger: off`), `numInstances: 1`
- **ตรวจ API:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` และ `/publishing/readiness` ไม่ล็อกอิน 401; `POST /ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion`, `/admin` 200 HTML; log มี `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` ที่ `resolved` 2 เท่ากับ `cf-connecting-ip` 2; ไม่มี log ระดับ error หรือ warn หลัง deploy
- **เว็บ `postdee.app`:** build จาก `6e142284` (ค่า `production.local.json`, `SENTRY_DSN` ว่าง ไม่มี `POSTDEE_STAGING_BUILD`) `main.dart.js` ชี้ `postdee-api.onrender.com` อย่างเดียว ไม่มีคำว่า STAGING อัปโหลดขึ้น Cloudflare Pages `postdee-web` deployment `60faefd5`; `main.dart.js` SHA-256 `c068b609a244fcac…` ตรงกับไฟล์ที่ build ทั้ง `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` (ครั้งแรกของสองโดเมนหลักได้ไฟล์เก่าจาก cache แล้วตรงกันในไม่กี่วินาที); `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ หน้าแรกขึ้นตัวเลือกภาษา 7 ภาษา `/#/calendar` ไปจบที่ `/app/` หน้าเข้าสู่ระบบ ไม่มีแถบ STAGING ไม่มี error ใน console; เว็บนี้มีสรุปนโยบายความเป็นส่วนตัวในแอปของ #592 ด้วย
- **จุดย้อนกลับ:** API `dep-dcd2jn142hec738skkbg` (`70ab6555`) การย้อน API ไม่ถอย migration และโค้ดรุ่นก่อนไม่อ่านตารางหรือคอลัมน์ใหม่ จึงย้อนได้โดยข้อมูลไม่หาย; เว็บ: deployment `5c09b255` (main `7aeecaa0`) ใน Cloudflare Pages
- **ยังไม่ได้ทำ / ยังไม่แตะ:** ไม่ได้สร้าง AAB รุ่น 2021 หรือส่งอะไรเข้า Google Play (การแก้ฝั่งแอปของ #593 ถึงลูกค้ามือถือเมื่อรุ่น 2021 ออก และรุ่นนั้นจะมีสิทธิ์ `AD_ID` ของ #592 จึงต้องแก้คำตอบ Advertising ID และ Data safety ใน Play Console ก่อนส่ง); ไม่ได้ลองซื้อ ต่ออายุ หรือลดชุดบัญชีจริง; ไม่ได้โพสต์จริง; โพสต์ต้อนรับที่สร้างก่อนวันนี้ยังนับรวมเดือนแรกแบบเดิม (ไม่ได้ย้อนแก้ข้อมูลเก่า); ไม่ได้แก้ environment variable, Firebase, R2, DNS หรือ Cloudflare

## API Production: นโยบายความเป็นส่วนตัวฉบับ 1.4 (การวัดผลโฆษณาบน TikTok, PR #592) — 10 ธันวาคม 2026

- **ที่มา:** PR #592 เพิ่มชุดวัดผลโฆษณาของ TikTok ในแอป Android รุ่น store (ปิดอยู่จนกว่า build จะมี `TIKTOK_APP_ID`) และนโยบายความเป็นส่วนตัวฉบับ 1.4 (มีผล 11 ธ.ค. 2026) ขึ้น Staging แล้ว (`docs/STAGING.md`) ผมถามว่า "ให้ผมนำ API ขึ้น Production เพื่อให้หน้านโยบายความเป็นส่วนตัวที่ลูกค้าเห็นเป็นฉบับ 1.4 ไหมครับ? รอบนี้เปลี่ยนแค่ข้อความหน้านโยบาย ไม่มีการเปลี่ยนฐานข้อมูล" เจ้าของตอบ "ขึ้น Production เลย" (10 ธ.ค.)
- **ขอบเขต:** ตอนอนุมัติ main ขยับไปเป็น `6e142284` แล้ว ซึ่งมี PR #593 (แก้ข้อพบก่อนรุ่น 2021 มี migration `20261210120000_post_unit_returns_free_welcome`) ที่ยังรอเจ้าของอนุมัติ Production แยก จึงไม่ใช้ `trigger_deploy` (ส่งปลาย main) แต่ deploy commit `70ab6555` (Merge PR #594 บันทึก Staging ของ #592) ด้วย Manual Deploy → "Deploy a specific commit" ใน Render Dashboard ผ่าน Chrome ของเจ้าของ (ครั้งแรกที่ใช้บน Production); `git diff --name-only 496fa814 70ab6555 -- apps/api render.yaml` มีแค่ `legalDocuments.generated.ts` และ `legalPages.test.ts` ไม่มี migration และไม่มี environment variable ใหม่
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run `48420614638` และ `48425412684` จบ `startup_failure` ไม่มี job) ใช้หลักฐานในเครื่องทุกขั้นของ `ci.yml`: head `b12f10d3` ของ PR #592 บน main `496fa814` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/592#issuecomment-7567942975)) และ head `07f41bb7` ของ PR #594 บน main `6e2fd84b` ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/594#issuecomment-7568622733)): API 6,730 ผ่าน ข้าม 225, `flutter analyze` ไม่มีปัญหา, `flutter test` 10,147 ผ่าน ข้าม 15
- **จุดย้อนกลับ:** `dep-dcct3t68bjmc73dh86k0` (main `496fa814`, นโยบาย 1.3)
- **Deploy:** [`dep-dcd2jn142hec738skkbg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcd2jn142hec738skkbg) commit `70ab6555` (trigger `manual`) Live 10 ธ.ค. 11:28:16 น. (04:28:16 UTC); หลัง deploy `autoDeployTrigger` ยังเป็น `off`, `numInstances` 1
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=on`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` resolved 2 เท่ากับตำแหน่ง `cf-connecting-ip`, ไม่มี log ระดับ error หรือ warn; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401; `POST /ai-edits/prepare` 410; `/privacy`, `/privacy/en`, `/terms`, `/account-deletion`, `/admin` 200 HTML; `postdee.link/privacy` แสดง "เวอร์ชัน 1.4" และมีคำว่า TikTok 18 ครั้ง, `postdee.link/privacy/en` แสดง "Version 1.4" และ "Effective date 11 December 2026"
- **ยังค้าง:** คำตอบ Advertising ID และ Data safety ใน Play Console ต้องแก้ก่อนส่ง bundle แรกที่ build จาก main ตั้งแต่ `6e2fd84b` (รุ่น 2021 ขึ้นไป) เข้ารีวิว ตาม `docs/PLAY_STORE_LISTING.md`; เว็บ `postdee.app` ยังเป็น main `7aeecaa0` สรุปนโยบายในเว็บแอปจึงยังไม่มีย่อหน้า TikTok (ฉบับเต็มที่ลิงก์ไปเป็น 1.4 แล้ว); PR #593 ยังไม่อยู่บน Production; ยังไม่มี TikTok App ID
- **ไม่ได้แตะ:** environment variable, ฐานข้อมูล, เว็บไซต์ Production, Play Console, Staging
- **วิธีย้อนกลับ:** Rollback ไป `dep-dcct3t68bjmc73dh86k0` ใน Render Dashboard (หน้า `/privacy` กลับเป็น 1.3 ไม่มีผลกับข้อมูล)

## เปิดระบบลบกลุ่ม PostProxy อัตโนมัติ (`SOCIAL_GROUP_CLEANUP=on`) — 10 ธันวาคม 2026

- **ที่มา:** เจ้าของถามเรื่องค่า PostProxy (แพ็ก Business $49 รวม 20 กลุ่ม กลุ่มที่เกินคิดตามวันใช้จริงในบิลรอบถัดไป) ผมแจ้งว่ากลุ่มของลูกค้าที่เลิกใช้ยังถูกคิดเงินจนกว่าจะลบ (PostProxy ยืนยันเป็นลายลักษณ์อักษร 1 ธ.ค. ว่ากลุ่มว่างก็คิดเงิน) และระบบลบอัตโนมัติบน Production ยังปิดอยู่ เจ้าของสั่ง "เปิดสวิตช์ก่อนเลย" ผมเปิดโหมดทดลอง (`dry_run`) ก่อน แล้วถามยืนยันขั้นลบจริงพร้อมผลต่อลูกค้าและวิธีย้อนกลับ เจ้าของตอบ "เปิดลบจริงเลย"
- **ตรวจก่อนเปิด:**
  - ระบบลบแตะเฉพาะกลุ่มที่บันทึกในฐานข้อมูลของ Production เอง และไม่เคยไล่ดูกลุ่มทั้งหมดของบัญชี กลุ่มของ Staging ในบัญชี PostProxy ที่ใช้ร่วมกันจึงไม่โดน (`docs/GO_LIVE.md`)
  - การตั้ง environment ผ่าน Render tool จะ deploy commit ล่าสุดของ main จึงตรวจ `git diff --stat 9e6f830a 496fa814 -- apps/api shared render.yaml package.json package-lock.json` ว่าว่าง โค้ด API ที่ขึ้นจึงเหมือน `9e6f830a` ที่รันอยู่ทุกบรรทัด ต่างกันแค่เอกสาร
  - Staging รัน `dry_run` ทุกชั่วโมงมาตั้งแต่ 24 พ.ย. บนบัญชี PostProxy เดียวกันโดยไม่มี error
- **ขั้นที่ 1 โหมดทดลอง:** `SOCIAL_GROUP_CLEANUP=dry_run` (เดิม `off`) deploy `dep-dccsurei0phs7387ivsg` จาก main `496fa814` Live 22:02 UTC (05:02 น.) ไม่มี migration ใหม่; log `Social group cleanup startup: mode=dry_run`, `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ; `/health` 200, `/ready` 200, `/posts` ไม่ล็อกอินได้ 401; รอบตรวจแรก (22:07 UTC) ไม่มีบรรทัด `SOCIAL_GROUP_CLEANUP_DRY_RUN` คือยังไม่มีกลุ่มที่ถึงกำหนดเตือนหรือลบ และไม่มี warn หรือ error (ระบบยังไม่เคยจดเวลาเริ่มของกฎ 2 และกฎ 5 ตอนปิดอยู่ นาฬิกาของสองกฎนี้จึงเริ่มนับจากรอบนี้)
- **ขั้นที่ 2 ลบจริง:** `SOCIAL_GROUP_CLEANUP=on` deploy `dep-dcct3t68bjmc73dh86k0` จาก main `496fa814` Live 22:12 UTC (05:12 น.) ไม่มี migration ใหม่; log `Social group cleanup startup: mode=on`, `publisher=postproxy`, listening และ scheduler ปกติ, `Proxy chain shape` resolved 2; `/health` 200, `/ready` 200, `/posts` และ `/social-connections` ไม่ล็อกอินได้ 401; รอบตรวจแรกแบบลบจริง (22:17 UTC) ไม่มีบรรทัด `PostProxy group cleanup` (ไม่มีการเตือน ลบ หรือข้าม) และไม่มี warn หรือ error กลุ่มว่างที่รอบทดลองเห็นครั้งแรกจะถูกลบได้ตั้งแต่รอบ 23:17 UTC เป็นต้นไป เพราะต้องห่างกันอย่างน้อย 30 นาที
- **ผลต่อลูกค้า:** กลุ่มว่างที่ชุดบัญชีไม่มีบัญชีที่บันทึกไว้ (เช่นเริ่มเชื่อมต่อแล้วไม่ทำต่อ) ถูกลบเมื่ออีกรอบตรวจ (อย่างน้อย 30 นาทีต่อมา) เห็นว่ายังว่าง โดยไม่แจ้งเตือนเพราะไม่มีอะไรให้เห็นหายไป; ลูกค้าแพ็กเสียเงินที่หมดอายุ (รอ 7 วัน), ไม่ได้ใช้งาน 30 วัน, ชุดบัญชีที่ซื้อเพิ่มแล้วไม่ต่อ หรือบัญชีในกลุ่มใช้ไม่ได้เกิน 14 วัน ได้รับแจ้งเตือน (push และในหน้าเชื่อมต่อช่องทาง) ก่อน 3 วัน และลบได้เมื่อแจ้งเตือนเก่ากว่า 48 ชั่วโมง; ลูกค้าที่กลับมาต้องเชื่อมต่อใหม่ โพสต์ตั้งเวลาของชุดที่ถูกลบถูกยกเลิกและคืนเครดิต
- **ยังค้าง:** `render.yaml` ยัง pin `off` (Blueprint ไม่ sync อัตโนมัติ ถ้ามีคนกด sync ระบบลบจะกลับเป็นปิด ซึ่งไม่ลบอะไร) ต้องแก้พร้อม `renderConfig.test.ts` ใน code PR ถัดไป; ไม่ได้อ่านฐานข้อมูล Production เพราะ IP allow list ว่าง (ตั้งใจ ไม่ได้แก้)
- **ไม่ได้แตะ:** environment ตัวอื่น, ฐานข้อมูล, PostProxy dashboard, Staging (ยัง `dry_run`)
- **วิธีย้อนกลับ:** ตั้ง `SOCIAL_GROUP_CLEANUP=dry_run` หรือ `off` บน Production (deploy ราว 2 นาที) หยุดการแจ้งเตือนและการลบครั้งถัดไปได้ทันที แต่กลุ่มที่ลบไปแล้วเอาคืนไม่ได้ ลูกค้าต้องเชื่อมต่อใหม่

## อัปเดตเว็บไซต์ `postdee.app` เป็น main `7aeecaa0` (ส่งใหม่ไปชุดบัญชีเดิม, เช็กเครดิตก่อนอัปโหลด, เก็บแคปชั่น AI ที่จ่ายแล้ว) — 10 ธันวาคม 2026

- **ที่มา:** PR #586 แก้ 4 ข้อจากรายการที่เจ้าของให้ ChatGPT ตรวจ (ส่งใหม่ไปผิดชุดบัญชี, ผล AI บนเว็บหายเมื่อพิมพ์ระหว่างรอ, เว็บใช้ยอดเครดิตเก่า, ร่างที่บันทึกครั้งแรกไม่จบค้างในเครื่อง) ขึ้นเว็บ Staging แล้ว (`8faa764b`, บันทึกใน `docs/STAGING.md`) เจ้าของตอบคำถามว่าจะอัปโหลดรุ่นนี้ขึ้นเว็บจริงไหมว่า "อัปโหลดเลย" (10 ธ.ค.)
- **ขอบเขต:** เว็บไซต์อย่างเดียว Production API ยังเป็น `9e6f830a` (`dep-dccq40vavr4c739s6l5g`) ตรวจด้วย `git diff --name-only 9e6f830a 7aeecaa0 -- apps/api apps/mobile/web render.yaml` ว่าว่าง โค้ดที่ต่างจากเว็บรุ่นก่อนมีแค่ PR #586 ในแอป (`apps/mobile/lib/features/posts`, `shell`, `uploader`, `web_composer`) ซึ่งไม่ต้องใช้ API ใหม่; ส่วน #587–#589 เป็นเอกสาร
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run `48388955513` จบ `startup_failure` ไม่มี job) ใช้หลักฐานในเครื่องทุกขั้นของ `ci.yml` บน head `01275c1f` ของ PR #586 ที่อยู่บน main `c13c7c43`: API 6,729 ผ่าน ข้าม 225, `flutter analyze` ไม่มีปัญหา, `flutter test` 10,127 ผ่าน ข้าม 15 ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/586#issuecomment-7563542863))
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `7fad8a91` (build จาก main `9e6f830a`, `main.dart.js` `70dc7b9e8fb20dff…` ซึ่งเป็นไฟล์ที่ `postdee.app` เสิร์ฟอยู่ก่อนอัปโหลด)
  - build จาก main `7aeecaa0688c632ca4a3ae1779f8d9f9ccb4c6ab` ใน `E:/PostDeeWork/chatgpt-review-fixes` (detached) ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` และไม่มีคำว่า `STAGING`
  - upload deployment `5c09b255` พร้อม `_headers` ชุดเดิม (`noindex, nofollow`, `nosniff`, `strict-origin-when-cross-origin`, `DENY`, `no-cache`) ติดป้าย commit `7aeecaa0` หลังยืนยันด้วย `git ls-remote` ว่าปลาย main คือ commit นี้
  - ตรวจ: `main.dart.js` SHA-256 `292f513a2845e1b9…` ตรงกับไฟล์ที่ build ทั้ง `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ หน้าแรกขึ้นหัวข้อ "ลงครั้งเดียว ขายได้ทุกที่" พร้อมเมนูภาษา 7 ภาษา, `/app/` แสดงหน้าเข้าสู่ระบบโดยไม่มีแถบ STAGING, ลิงก์เก่า `/#/calendar` โหลดเป็น `/app/#/calendar` แล้วไปหน้าเข้าสู่ระบบ (เบราว์เซอร์ไม่ได้ล็อกอิน Production) ไม่มี error ใน console
- **ผลต่อลูกค้า:** บนเว็บ "ส่งใหม่เฉพาะช่องทางที่ไม่สำเร็จ" ส่งไปชุดบัญชีของโพสต์เดิม (ถ้าชุดนั้นใช้ไม่ได้ให้เลือกบัญชีเอง); เครดิตอ่านใหม่หลังโพสต์และก่อนอัปโหลด; คำตอบ AI เปิดซ้ำได้โดยไม่ใช้เครดิตเพิ่ม และถ้ามีข้อความอยู่แล้วให้เลือกก่อนแทนการเขียนทับ ส่วนแอปมือถือได้การแก้เหล่านี้ใน build Play ถัดไป (มากกว่า 2020) ซึ่งเจ้าของสั่งให้รอ
- **ไม่ได้ทำ / ไม่ได้แตะ:** Production API, environment variable, ฐานข้อมูล, Firebase, กฎ CORS, DNS และ Play Console; ยังไม่ได้ลองล็อกอินบัญชีจริง เลือกคลิป กด AI หรือโพสต์บนเว็บจริง (เจ้าของเป็นคนทำ); ยังติดค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อ GitHub Actions กลับมา
- **วิธีย้อนกลับ:** Cloudflare Pages: Rollback `postdee-web` ไป deployment `7fad8a91` ทำได้ในไม่กี่นาที

## ให้เว็บไซต์โหลดรูปหน้าปกโพสต์จากที่เก็บไฟล์ได้ (กฎ CORS ของ R2 ทั้ง Production และ Staging) — 10 ธันวาคม 2026

- **ที่มา:** ระหว่างตรวจเว็บ Staging หลังขึ้น PR #583 และ #584 พบว่ารายการโพสต์บนเว็บไม่มีรูปหน้าปก console ขึ้น error CORS ตอนโหลด `postdee-thumbnail.jpg` จากถัง R2 เพราะกฎ CORS `postdee-website-uploads` ของทั้งสองถังอนุญาตแค่ `PUT` (อัปโหลด) ปัญหานี้มีมาตั้งแต่เว็บเริ่มแสดงรูปหน้าปก ไม่ได้เกิดจากรอบนั้น เจ้าของตอบ "แก้เลย" (10 ธ.ค.) ให้แก้ทั้ง Staging และ Production
- **สิ่งที่แก้:** เพิ่มกฎ CORS ใหม่ `postdee-website-reads` (`GET`, `HEAD`, ไม่มี header เพิ่ม, `maxAgeSeconds` 3600) ให้ origin ชุดเดียวกับกฎอัปโหลดเดิม ผ่าน Cloudflare API (`PUT /r2/buckets/<ถัง>/cors` ซึ่งแทนที่กฎทั้งหมด จึงอ่านกฎเดิมก่อนแล้วส่งกฎอัปโหลดเดิมกลับไปพร้อมกฎใหม่):
  - ถัง Production `postdee`: `https://app.postdee.link`, `https://postdee-web.pages.dev`, `https://postdee.app`
  - ถัง Staging `postdee-staging`: `https://staging.postdee.link`, `https://postdee-web-staging.pages.dev`, `http://localhost:5273`
  - กฎ `postdee-website-uploads` ของทั้งสองถังไม่เปลี่ยน (อ่านซ้ำหลังบันทึกแล้วตรงเดิม)
- **ความปลอดภัย:** ไฟล์ในถังยังเปิดได้เฉพาะลิงก์ชั่วคราวที่เซิร์ฟเวอร์เซ็นให้เท่านั้น กฎนี้แค่ให้เบราว์เซอร์ยอมให้หน้าเว็บของเราเองอ่านไฟล์ที่ได้ลิงก์มาแล้ว เว็บอื่นยังถูกปฏิเสธ
- **ตรวจ:** ส่งคำขอทดสอบ (preflight `OPTIONS` แบบไม่ล็อกอิน) ไปที่ถัง:
  - Production: `GET` จาก `https://postdee.app` และ `https://app.postdee.link` ได้ 204 พร้อม `Access-Control-Allow-Origin` ตรงกับ origin ส่วนจาก `https://staging.postdee.link` และเว็บอื่นได้ 403; `PUT` จาก `https://postdee.app` ยังได้ 204
  - Staging: `GET` จาก `https://staging.postdee.link` ได้ 204 ส่วนจากเว็บอื่นได้ 403; `PUT` ยังได้ 204
  - ก่อนแก้ `GET` จากเว็บของเราได้ 403 ทั้งสองถัง
  - เปิด `https://staging.postdee.link/app/` ในเบราว์เซอร์ที่ล็อกอิน Staging อยู่: รูปหน้าปก 6 รูปโหลดได้ (status 200) แสดงในรายการโพสต์ และไม่มี error CORS ใหม่ใน console
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เปิดเว็บ Production ด้วยบัญชีจริง (เจ้าของเป็นคนทำ); ไม่ได้แตะโค้ด, DNS, Firebase หรือการตั้งค่าอื่นของ Cloudflare
- **วิธีย้อนกลับ:** ตั้ง CORS ของถังกลับเป็นกฎ `postdee-website-uploads` กฎเดียว (เอา `postdee-website-reads` ออก) ผ่าน Cloudflare API หรือหน้า R2 > ถัง > Settings > CORS Policy

## อัปเดต Production API และเว็บไซต์ `postdee.app` เป็น main `9e6f830a` (ตั้งเวลาล่วงหน้า 10 / 15 / 30 วัน, การ์ดแพ็กเกจใหม่, ข้อกำหนด 1.4 และนโยบายความเป็นส่วนตัว 1.3, ประเทศละตินอเมริกาและหมู่เกาะ, ภาษาสเปนและโปรตุเกส) — 10 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง 9 ธ.ค. ให้ลดวันตั้งเวลาล่วงหน้า (Starter 199 จาก 14 เป็น 10 วัน, Pro 299 จาก 30 เป็น 15 วัน, Business 399 คง 30 วัน) และให้เขียนการ์ดแพ็กเกจให้อ่านง่าย (PR #580) แล้วอนุมัติ Production ว่า "ขึ้นเลย" (หลังคำถามว่าจะขึ้นพร้อมงานแชตช่วยเหลือหรือไม่) ระหว่างรอเทสต์ main ได้งานเปิด 13 ประเทศในละตินอเมริกาและภาษาสเปน/โปรตุเกสทุก build (PR #583) เจ้าของตอบคำถามว่าจะขึ้นพร้อมกันหรือไม่ว่า "ขึ้นรวมกันเลย"; ต่อมา main ได้ PR #584 (ขายแพ็กเกจใน 14 ประเทศและดินแดนหมู่เกาะโดยไม่ส่ง SMS ยืนยันเบอร์ เจ้าของสั่ง "เปิดเลย" กับงานนั้น) ซึ่งเป็นงานเปิดประเทศชุดเดียวกัน และ deploy ได้เฉพาะปลาย main จึงติดไปด้วย
- **Production API:**
  - จุดย้อนกลับ: `dep-dccnl6oae00c73aam2og` (`4e1a340a`, Merge PR #578; deploy ไว้ 9 ธ.ค. 22:58 น. พร้อมงานแชตช่วยเหลือ #574/#576 ข้อกำหนด 1.3 และนโยบาย 1.2)
  - deploy [`dep-dccq40vavr4c739s6l5g`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dccq40vavr4c739s6l5g) จาก main `9e6f830a8451f9f61ae816e5873042891cce54f6` (Merge PR #582) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย main คือ commit นี้; Live 10 ธ.ค. 01:48:15 น. (9 ธ.ค. 18:48:15 UTC)
  - โค้ดที่ต่างจาก `4e1a340a`: PR #580 (`maxScheduleAheadDaysByPlan` Starter 10 / Pro 15 / Business 30, `maxScheduleAheadDays` ในสถานะแพ็กเกจและในคำตอบ `SCHEDULE_LIMIT_EXCEEDED`), PR #582 (ข้อกำหนด 1.4 และนโยบายความเป็นส่วนตัว 1.3 มีผล 10 ธันวาคม 2026), PR #583 และ #584 (รายชื่อประเทศในเอกสารกฎหมาย และแอป/เว็บ) ส่วน #579 และ #581 แก้แต่เอกสาร
  - ไม่มี migration และไม่มี environment variable ใหม่ (`git diff 4e1a340a..9e6f830a` ไม่แตะ `apps/api/prisma/migrations`, `apps/api/src/config` หรือ `render.yaml`) จึงไม่ได้ export ฐานข้อมูล
  - CI: GitHub Actions ยังเริ่มไม่ได้ (run `48355273815` จบ `startup_failure` ไม่มี job) หลักฐานในเครื่อง: ทุกขั้นของ `ci.yml` บน head `877c505e` ของ PR #580 (API 6,729 ข้อ, Flutter 10,024 ข้อ), บน main `faf70a1f` (ผลเท่ากัน), และบน head `b315a742` ของ PR #582 ที่รวม #583 (API 6,729, Flutter 10,085); หลังรวม #584 เข้า head `cf54800a` รัน API ครบชุด, `flutter analyze` และเทสต์แอปที่เกี่ยวข้องทั้งหมด (2,283 ข้อ) ผ่าน ([หลักฐาน](https://github.com/NOI56/PostDeeMobile/pull/582#issuecomment-7561991856))
  - Staging รันโค้ดเดียวกันก่อน (`dep-dccq2son74is738dms20`, Live 01:45:49 น.; เว็บ Staging `9ae3fae4`)
- **ผลตรวจหลัง deploy:** log "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Social group cleanup startup: mode=off`, "Free plan publisher: postpeer", `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` ไม่มีบรรทัด error หรือ warn; `Proxy chain shape` `resolved` 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2; `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`), `/posts` และ `/publishing/readiness` ไม่ล็อกอินตอบ 401, `/ai-edits/prepare` 410, `/privacy` `/terms` `/account-deletion` `/admin` 200 HTML; `/terms` แสดง "วันที่มีผล 10 ธันวาคม 2026", "เวอร์ชัน 1.4" และ "ไม่เกิน 10 วันสำหรับแพ็กเกจ Starter, 15 วันสำหรับ Pro"; `/terms/en` "Version 1.4"; `/privacy` "เวอร์ชัน 1.3" มีผล 10 ธันวาคม 2026
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `b8d683c9` (build จาก main `4e1a340a`, `main.dart.js` `ddf0cec8a890c7ea…`)
  - build จาก main `9e6f830a` ใน `E:/PostDeeWork/terms-1-4-date` (detached) ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` และไม่มีคำว่า `STAGING`
  - upload deployment `7fad8a91` หลัง Production API Live แล้ว พร้อม `_headers` ชุดเดิม (`noindex, nofollow`, `nosniff`, `strict-origin-when-cross-origin`, `DENY`, `no-cache`) ติดป้าย commit `9e6f830a`
  - ตรวจ: `main.dart.js` SHA-256 `70dc7b9e8fb20dff…` ตรงกันทั้ง `postdee.app` และ `app.postdee.link`; `/` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; `site/copy.js` แสดง "ตั้งเวลาล่วงหน้าได้ 10 วัน"; ในเบราว์เซอร์ หน้าแรกมีเมนูภาษา 7 ภาษา (รวม Español และ Português (Brasil)) และ `/app/` แสดงหน้าเข้าสู่ระบบโดยไม่มีแถบ STAGING ไม่มี error ใน console
- **ผลต่อลูกค้า:** การตั้งหรือเลื่อนเวลาใหม่ใช้ 10 / 15 / 30 วันทันที โพสต์ที่ตั้งไว้แล้วคงเวลาเดิม; แอปที่ติดตั้งอยู่ (ถึงรุ่น 2020) ยังแสดง 14 / 30 วันบนการ์ดจนกว่าจะออกรุ่นใหม่ ถ้าสมาชิก Starter เลือกวันที่ 11–14 เซิร์ฟเวอร์ปฏิเสธ (โพสต์ไม่ถูกสร้าง ไม่เสียเครดิต) และแอปรุ่นเก่าแสดงข้อความ 14 / 30 วันแบบเดิม; หน้าแพ็กเกจแบบใหม่เห็นได้บนเว็บ `postdee.app` และในแอปรุ่นถัดไป (มากกว่า 2020)
- **ไม่ได้ทำ / ไม่ได้แตะ:** environment variable, ฐานข้อมูล, Firebase, Play Console และรุ่น 2020 บนแทร็ก Production (ยังไม่ส่งตรวจ); ยังไม่ได้ดูหน้าแพ็กเกจใหม่บนมือถือจริง; ยังติดค้างการรัน `ci.yml` บน main หนึ่งรอบเมื่อ GitHub Actions กลับมา
- **วิธีย้อนกลับ:** Render: Rollback ไป `dep-dccnl6oae00c73aam2og` (ไม่มี migration ให้ย้อน); Cloudflare Pages: Rollback `postdee-web` ไป deployment `b8d683c9`; ทั้งสองทำได้ในไม่กี่นาที

## ขายแพ็กเกจใน Google Play เพิ่ม 14 ประเทศเกาะ โดยไม่ส่ง SMS ยืนยันเบอร์ — 10 ธันวาคม 2026

- **ที่มา:** เจ้าของตอบ "เปิดเลย" (10 ธ.ค.) ให้ขายแพ็กเกจในฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน และเกรเนดา แต่ไม่เปิด SMS ยืนยันเบอร์ที่นั่น เพราะเสี่ยงมีคนยิง SMS ปลอมเพื่อเอาเงินค่าส่งที่ PostDee ต้องจ่าย ที่นั่นจึงไม่มีเครดิตฟรีต้อนรับของแพ็กเกจฟรี
- **Google Play, base plan `monthly` ของทั้ง 12 ตัว** (Starter, Pro, Business และชุดบัญชีเพิ่ม 1–9; ไม่แตะ base plan `yearly`):
  - เพิ่ม 14 ประเทศใน "จัดการความพร้อมให้บริการในประเทศ/ภูมิภาค" รวมขายได้ 50 ประเทศ ทุกตัวตรวจก่อนกดว่า 36 ประเทศเดิมยังติ๊กอยู่ครบและเพิ่มแค่ 14 ประเทศนี้
  - ตั้งราคาจากฐานบาทเดิม (แพ็กเกจ = ราคาไทย + 50 บาท ชุดบัญชีเพิ่ม = ราคาไทย + 20 บาท) ทั้ง 14 ประเทศ Google ขายเป็น USD จึงได้ราคาเท่ากับกัมพูชาและประเทศ USD เดิม
  - หลังบันทึกแต่ละตัวตรวจในตารางราคาว่า ทั้ง 14 ประเทศเท่ากับกัมพูชา ราคาไทย เม็กซิโก บราซิล และกลุ่ม USD เดิม (บาฮามาส ปาปัวนิวกินี ลาว วานูอาตู หมู่เกาะโซโลมอน เบลีซ และ 7 ประเทศละตินอเมริกา) ไม่เปลี่ยน แล้วจึงกดบันทึก ทุกตัวขึ้น "บันทึกการเปลี่ยนแปลงของคุณแล้ว"
  - อ่านซ้ำจากร้านค้าผ่าน RevenueCat (อ่านอย่างเดียว) สำหรับ Starter และชุดบัญชีเพิ่ม 9: มี 50 ประเทศ ทั้ง 14 ประเทศ `new_subscriber_availability: true` ราคา USD 7.49 และ USD 21.99 ตามตาราง

  | สินค้า | ไทย (THB) | 14 ประเทศเกาะ (USD) |
  | --- | --- | --- |
  | Starter | 199 | 7.49 |
  | Pro | 299 | 9.99 |
  | Business | 399 | 12.99 |
  | ชุดบัญชีเพิ่ม 1 | 99 | 3.49 |
  | ชุดบัญชีเพิ่ม 2 | 188 | 5.99 |
  | ชุดบัญชีเพิ่ม 3 | 267 | 8.49 |
  | ชุดบัญชีเพิ่ม 4 | 346 | 10.99 |
  | ชุดบัญชีเพิ่ม 5 | 425 | 12.99 |
  | ชุดบัญชีเพิ่ม 6 | 504 | 14.99 |
  | ชุดบัญชีเพิ่ม 7 | 583 | 17.99 |
  | ชุดบัญชีเพิ่ม 8 | 662 | 19.99 |
  | ชุดบัญชีเพิ่ม 9 | 741 | 21.99 |

- **Firebase Production:** ไม่แตะ SMS region policy ยังเป็น 36 ประเทศ
- **แอป:** เบอร์ `+` จาก 14 ประเทศนี้ หรือมือถือที่ตั้งภูมิภาคเป็นประเทศเหล่านี้ จะเห็นข้อความว่าประเทศนี้ยังไม่มีเครดิตฟรี แต่สมัครแพ็กเกจเพื่อโพสต์ได้ พร้อมปุ่ม "ดูแพ็กเกจ" แทนข้อความว่าไม่รองรับประเทศนี้ และไม่มีการส่ง SMS (branch `claude/sale-only-countries` มากับแอปรุ่น 2021)
- **ผลต่อลูกค้าตอนนี้:** ยังไม่มีใครใน 14 ประเทศโหลดแอปจาก Play ได้ จนกว่าแทร็ก Production ที่มีประเทศเหล่านี้จะผ่านการตรวจ (เพิ่มพร้อม 13 ประเทศละตินอเมริกาและรุ่น 2021 รอเจ้าของสั่ง)
- **ความเสี่ยง:** ไม่มีค่า SMS เพิ่ม เพราะไม่ส่ง SMS ที่นั่น ลูกค้าในประเทศเหล่านี้ไม่มีเครดิตฟรีให้ลองก่อน
- **ไม่ได้ทำ:** ไม่ได้แตะแทร็ก Production, Firebase และ RevenueCat
- **วิธีย้อนกลับ:** Play Console: เอา 14 ประเทศออกจากความพร้อมให้บริการของ base plan `monthly` ทั้ง 12 ตัว (ผู้ที่สมัครไปแล้วยังต่ออายุตามกติกาของ Google)

## เปิดขาย 13 ประเทศในละตินอเมริกาใน Google Play และเปิด SMS ยืนยันเบอร์ใน Firebase Production — 9–10 ธันวาคม 2026

- **ที่มา:** เจ้าของตัดสินใจเปิดเม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว และบราซิล แล้วสั่ง "ถ้างั้นคุณทำให้ฉันให้เรียบร้อยเลย" (9 ธ.ค.) โค้ดแอป เว็บ และเอกสารกฎหมายอยู่ใน branch `claude/open-latin-america`
- **Google Play, base plan `monthly` ของทั้ง 12 ตัว** (Starter, Pro, Business และชุดบัญชีเพิ่ม 1–9; ไม่แตะ base plan `yearly`):
  - เพิ่ม 13 ประเทศใน "จัดการความพร้อมให้บริการในประเทศ/ภูมิภาค" รวมขายได้ 36 ประเทศ ตรงกับรายการยืนยันเบอร์
  - ตั้งราคาจากฐานบาทตามกติกาของเจ้าของ แล้วให้ Google แปลงเป็นเงินแต่ละประเทศ: แพ็กเกจ = ราคาไทย + 50 บาท (Starter 249, Pro 349, Business 449) ชุดบัญชีเพิ่ม = ราคาไทย + 20 บาท (119, 208, 287, 366, 445, 524, 603, 682, 761)
  - 7 ประเทศที่ Google ขายเป็น USD (สาธารณรัฐโดมินิกัน กัวเตมาลา ฮอนดูรัส นิการากัว ปานามา เอกวาดอร์ เอลซัลวาดอร์) อยู่ในกลุ่ม "ประเทศ/ภูมิภาคอื่นๆ (USD)" จึงได้ราคาเดียวกับกัมพูชาและกลุ่ม USD เดิม
  - หลังบันทึกแต่ละตัวตรวจในตารางราคาว่า ราคาไทยไม่เปลี่ยน กลุ่ม USD เดิม (บาฮามาส ปาปัวนิวกินี ลาว วานูอาตู หมู่เกาะโซโลมอน เบลีซ) ยังเท่ากัมพูชา และขึ้น "บันทึกการเปลี่ยนแปลงของคุณแล้ว" ทุกตัว
  - อ่านซ้ำจากร้านค้าผ่าน RevenueCat (อ่านอย่างเดียว) สำหรับ Starter, Pro, Business และชุด 1–3: มี 36 ประเทศ ทุกประเทศเปิดรับผู้สมัครใหม่ ราคาตรงตารางด้านล่าง; ชุด 4–9 ตรวจจากตารางราคาของ Play Console หลังบันทึก

  | สินค้า | ไทย (THB) | MX (MXN) | BR (BRL) | CO (COP) | CL (CLP) | BO (BOB) | PY (PYG) | 7 ประเทศ USD |
  | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | Starter | 199 | 169 | 41.99 | 25,500 | 8,900 | 88.99 | 50,000 | 7.49 |
  | Pro | 299 | 235 | 58.99 | 36,000 | 12,500 | 124.99 | 60,000 | 9.99 |
  | Business | 399 | 305 | 74.99 | 46,000 | 16,100 | 159.99 | 80,000 | 12.99 |
  | ชุดบัญชีเพิ่ม 1 | 99 | 79 | 19.99 | 12,500 | 4,300 | 41.99 | 20,000 | 3.49 |
  | ชุดบัญชีเพิ่ม 2 | 188 | 139 | 34.99 | 21,500 | 7,500 | 73.99 | 40,000 | 5.99 |
  | ชุดบัญชีเพิ่ม 3 | 267 | 195 | 47.99 | 29,500 | 10,300 | 99.99 | 50,000 | 8.49 |
  | ชุดบัญชีเพิ่ม 4 | 346 | 249 | 60.99 | 37,500 | 13,100 | 129.99 | 70,000 | 10.99 |
  | ชุดบัญชีเพิ่ม 5 | 425 | 299 | 74.99 | 46,000 | 16,000 | 159.99 | 80,000 | 12.99 |
  | ชุดบัญชีเพิ่ม 6 | 504 | 355 | 87.99 | 54,000 | 18,800 | 184.99 | 100,000 | 14.99 |
  | ชุดบัญชีเพิ่ม 7 | 583 | 409 | 99.99 | 62,000 | 21,700 | 214.99 | 100,000 | 17.99 |
  | ชุดบัญชีเพิ่ม 8 | 662 | 459 | 114.99 | 70,000 | 24,500 | 244.99 | 125,000 | 19.99 |
  | ชุดบัญชีเพิ่ม 9 | 741 | 519 | 129.99 | 78,000 | 27,300 | 269.99 | 150,000 | 21.99 |

  ราคาในตารางคือราคาที่ Play Console แสดงต่อประเทศ ส่วนราคาไทยเป็นราคาขายในไทยที่ไม่ได้เปลี่ยน (ฐานบาทของต่างประเทศสูงกว่าตามกติกาด้านบน)
- **Firebase Production (`postdee-3c163`) SMS region policy (10 ธ.ค.):** "Allow" 23 → 36 ประเทศ เพิ่ม MX, CO, CL, DO, PA, GT, HN, SV, BO, PY, EC, NI และ BR ตั้งผ่าน Firebase tools แล้วเปิดหน้า Authentication → Settings → SMS region policy ตรวจว่าแสดงครบ 36 ประเทศ (ไม่ได้กด Save ซ้ำ) ยังไม่ได้ส่ง OTP จริงไปเบอร์ของ 13 ประเทศนี้
- **ผลต่อลูกค้าตอนนี้:** ยังไม่มีใครใน 13 ประเทศใช้ได้ เพราะแอปที่ติดตั้งได้ (ถึงรุ่น 2020) ยังไม่มีประเทศเหล่านี้ในรายการยืนยันเบอร์ และแทร็ก Production ยังไม่ได้เลือกประเทศเหล่านี้; ลูกค้าจะได้กับรุ่น 2021 ซึ่งรอเจ้าของสั่ง
- **ความเสี่ยง:** ทุกประเทศที่เปิด SMS เพิ่มช่องทางให้มีคนยิงขอ OTP ปลอม (SMS pumping) งบแจ้งเตือน "SMS sign-in monthly alert 1000 THB" ยังเฝ้าค่าใช้จ่าย ส่วน reCAPTCHA SMS defense ยังไม่เปิด
- **ไม่ได้ทำ:** ไม่ได้แตะแทร็ก Production (เพิ่ม 13 ประเทศพร้อมรุ่น 2021), หน้าร้านภาษา `es-419` และ `pt-BR` (ร่างอยู่ใน `docs/PLAY_STORE_LISTING.md` หัวข้อ 2), Production API และเว็บไซต์ `postdee.app` (ข้อความกฎหมายที่ระบุ 13 ประเทศรอ deploy), base plan `yearly` และ RevenueCat
- **วิธีย้อนกลับ:** Play Console: เอา 13 ประเทศออกจากความพร้อมให้บริการของ base plan `monthly` ทั้ง 12 ตัว (ผู้ที่สมัครแล้วยังต่ออายุได้ตามกฎของ Google); Firebase: ตั้ง SMS region policy กลับเป็น 23 ประเทศเดิม

## เตรียมรุ่น 2020 บนแทร็ก Production ของ Google Play (บันทึกแล้ว ยังไม่ส่งตรวจ) — 9 ธันวาคม 2026

- **ที่มา:** หลัง Google อนุมัติสิทธิ์เข้าถึงเวอร์ชันที่ใช้งานจริง (หัวข้อถัดไป) ผมถามว่า "จะให้ผมเปิดแทร็ก Production แล้วเตรียมรุ่น 2020 กับ 23 ประเทศไว้ให้ไหมครับ?" เจ้าของตอบ "เตรียมเลย" ทำในเบราว์เซอร์ของแอปที่ล็อกอิน Play Console อยู่แล้ว
- **รุ่น:** ที่แทร็ก "การทดสอบแบบปิด - Alpha" กด "โปรโมตรุ่นปัจจุบัน" → "เวอร์ชันที่ใช้งานจริง" Play สร้างร่าง releases/1 บนแทร็ก Production (`4698944193003734608`) ที่มี App Bundle 2020 (1.0.0) ตัวเดียวกับที่ผู้ทดสอบใช้อยู่ (API 24+, SDK เป้าหมาย 36) ไม่ได้อัปโหลดไฟล์ใหม่; ชื่อรุ่น "2020 (1.0.0)"; เปิดตัวเต็มรูปแบบ (รุ่นแรกของแทร็กนี้ทยอยเปิดไม่ได้); ขนาดติดตั้งใหม่ 82.1 MB
- **บันทึกประจำรุ่น:** แทนข้อความที่คัดลอกมาจาก Alpha ด้วยข้อความเปิดตัว 3 ภาษาตามภาษาของหน้าร้าน (`th` ภาษาหลัก, `en-US`, `ja-JP`) Play ขึ้น "มีบันทึกประจำรุ่นแล้ว 3 ภาษา" ไม่เอ่ยชื่อผู้ให้บริการภายนอก
  - ไทย: "PostDee เปิดให้ใช้งานบน Google Play แล้ว" / "อัปคลิปครั้งเดียว แล้วโพสต์หรือตั้งเวลาไปหลายแพลตฟอร์มได้จากที่เดียว" / "ตัดคลิปให้พอดีกับแต่ละช่องทาง" / "แคปชั่น AI ปฏิทินโพสต์ และหน้าลิงก์ร้านค้า" / "เริ่มใช้ได้ด้วยแพ็กเกจฟรี"
  - อังกฤษและญี่ปุ่นเป็นคำแปลของ 5 บรรทัดเดียวกัน
- **ประเทศของแทร็ก Production:** ติ๊ก 23 ประเทศตรงกับรายชื่อยืนยันเบอร์ใน `apps/mobile/lib/features/auth/phone_verification_countries.dart` และประเทศที่ base plan `monthly` มีราคา (หัวข้อ "ราคา Play 8 ประเทศใหม่" 4 ธ.ค.): ไทย กัมพูชา อินโดนีเซีย ลาว มาเลเซีย เมียนมา ฟิลิปปินส์ สิงคโปร์ เวียดนาม ออสเตรเลีย นิวซีแลนด์ สหรัฐอาหรับเอมิเรตส์ กาตาร์ คูเวต ศรีลังกา ญี่ปุ่น ฮ่องกง บาฮามาส หมู่เกาะโซโลมอน วานูอาตู ไมโครนีเซีย ปาปัวนิวกินี เบลีซ; ตรวจหลังบันทึกด้วยการอ่านตาราง: กำหนดเป้าหมาย 23 ประเทศ ไม่มีเกินหรือขาด
  - แทร็ก Alpha "ไม่ได้ซิงค์กับเวอร์ชันที่ใช้งานจริง" จึงยังเปิดให้ผู้ทดสอบ 178 ประเทศเหมือนเดิม; รายการประเทศในภาพรวมการเผยแพร่มีป้าย "ส่งผลต่อแทร็กอื่นๆ" ซึ่ง Play ไม่ได้อธิบายเพิ่ม
- **สถานะ:** หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีข้อผิดพลาดหรือคำเตือนหลังเลือกประเทศ (ก่อนเลือกประเทศมีข้อผิดพลาดเดียว "ไม่ได้เลือกประเทศหรือภูมิภาคสำหรับแทร็กนี้") กด "บันทึก" แล้ว ภาพรวมการเผยแพร่มี "ส่งการเปลี่ยนแปลง 2 รายการเข้ารับการตรวจสอบ": (1) เวอร์ชันที่ใช้งานจริง 2020 (1.0.0) เริ่มการเปิดตัวเต็มรูปแบบ (2) เพิ่ม 23 ประเทศ/ภูมิภาค; การเผยแพร่ที่จัดการปิดอยู่ ถ้าส่งแล้วผ่านตรวจ แอปจะขึ้นร้านเองทันที
- **ไม่ได้ทำ:** ยังไม่ได้กดส่งตรวจ (ต้องถามเจ้าของอีกครั้ง); ไม่ได้แตะหน้าร้านค้า (ข้อมูลสินค้าใน Store มี "การเปลี่ยนแปลงฉบับร่าง" ค้างอยู่ ไม่ได้อยู่ในรายการที่จะส่ง), ราคา, สินค้า, เนื้อหาแอป, แทร็ก Alpha และการตั้งค่าบัญชี
- **วิธีย้อนกลับ:** ก่อนส่ง: กด "ยกเลิกเวอร์ชันร่าง" ในรุ่นของแทร็ก Production และเอาประเทศออกในแท็บ "ประเทศ / ภูมิภาค" หรือกดเมนูของแต่ละรายการในภาพรวมการเผยแพร่ หลังเผยแพร่: เอาประเทศออกหรือยกเลิกการเผยแพร่แอปใน Play Console (ย้อนรุ่นไม่ได้ ต้องสร้างรุ่นใหม่ที่เลขสูงกว่า 2020)

## Google อนุมัติสิทธิ์เข้าถึงเวอร์ชันที่ใช้งานจริง (Production access) ใน Google Play — 9 ธันวาคม 2026

- **ที่มา:** หลังส่งใบสมัครเมื่อ 9 ธ.ค. 12:13 น. (หัวข้อ "สมัครรับสิทธิ์เข้าถึงเวอร์ชันที่ใช้งานจริง" ด้านล่าง) เจ้าของส่งภาพแดชบอร์ดของแอปใน Play Console มาพร้อมข้อความ "ตอนนี้สามารถเปิดแอปจริงได้แล้วอีเมลอนุญาตแล้วทาง Google Play อนุญาตแล้ว"
- **อีเมลจาก Google:** หัวเรื่อง "Congratulations! Your app has been granted Google Play production access" ส่งถึงอีเมลเจ้าของบัญชีนักพัฒนา 9 ธ.ค. 15:31 UTC (22:31 น. เวลาไทย) ราวสิบชั่วโมงหลังส่งใบสมัคร ระบุแอป PostDee (`com.postdee.postdee_mobile`)
- **สถานะใน Play Console (อ่านอย่างเดียว ราว 23:00 น.):**
  - แทร็ก "เวอร์ชันที่ใช้งานจริง" (track id `4698944193003734608`) ปลดล็อกแล้ว มีปุ่ม "สร้างรุ่นใหม่" แต่ยัง "ไม่ใช้งาน" ไม่มีรุ่นแอป และยังไม่ได้เลือกประเทศ ("เพิ่มประเทศ/ภูมิภาค") แอปจึงยังไม่ขึ้นให้คนทั่วไปค้นหาหรือติดตั้ง
  - แทร็ก "การทดสอบแบบปิด - Alpha": รุ่น 2020 (1.0.0) ผ่านตรวจแล้ว "พร้อมให้บริการแก่ผู้ทดสอบบางราย" เผยแพร่ 9 ธ.ค. 14:08 น. 178 ประเทศ/ภูมิภาค มีปุ่ม "โปรโมตรุ่นปัจจุบัน"
  - ภาพรวมการเผยแพร่: ไม่มีการเปลี่ยนแปลงที่ค้างส่ง การเผยแพร่ที่จัดการปิดอยู่ (ผ่านตรวจแล้วเผยแพร่เอง)
  - โปรไฟล์การชำระเงิน: ยังไม่ได้เพิ่มช่องทางรับเงิน ("เพิ่มวิธีการชำระเงิน" ยังว่าง) และยังไม่ได้ลงทะเบียนค่าบริการ 15% (หน้าแสดง "ตอนนี้คุณลงทะเบียนรับสิทธิ์ค่าบริการ 15% ได้แล้ว" ต้องสร้างกลุ่มบัญชีและยอมรับข้อกำหนด) ทั้งสองอย่างเจ้าของต้องทำเอง รายได้ US$0.00
- **ตรวจประกอบ:** Production API ยังรัน `dep-dccfrooae00c739jp230` (main `2d3daf84`, Live 9 ธ.ค. 14:07 น.); Crashlytics ของแอป Production Android 2–9 ธ.ค. ไม่มีรายงาน crash เลย
- **ไม่ได้แตะ:** แทร็ก Production, ประเทศ, รุ่นแอป, ราคา, สินค้า, หน้าร้านค้า และการตั้งค่าบัญชี
- **ต่อไป (ถามเจ้าของก่อนทุกขั้น ตาม `postdee-production-release`):** โปรโมตรุ่นที่ผู้ทดสอบใช้อยู่ (2020) ขึ้นแทร็ก Production แทนการอัปโหลดรุ่นใหม่; ประเทศของแทร็กต้องเป็นประเทศที่เปิดขายแพ็กเกจ (23 ประเทศเดียวกับรายชื่อยืนยันเบอร์ใน `apps/mobile/lib/features/auth/phone_verification_countries.dart` และราคา base plan `monthly`) ไม่ใช่ 178 ประเทศของแทร็ก Alpha; การเปิดตัวครั้งแรกเป็นแบบเต็ม (การเปิดตัวแบบทยอยใช้ได้กับรุ่นอัปเดตเท่านั้น); บันทึกประจำรุ่นภาษาไทย; Google ตรวจรุ่นแรกของแทร็ก Production ก่อนเผยแพร่

## อัปเดต Production API และเว็บไซต์ `postdee.app` เป็น main `2d3daf84` (Business โพสต์ได้ 700 ต่อเดือน, จำกัดการซื้อบัญชีเพิ่มตามแพ็กเกจ, ข้อกำหนดฉบับ 1.2) — 9 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง 9 ธ.ค. ให้ Business เปลี่ยนจากโพสต์ไม่จำกัดเป็น 700 โพสต์ต่อเดือน และให้ Pro ซื้อบัญชีเพิ่มได้ 1 บัญชี, Business ได้ 5 บัญชี, Starter (199 บาท) ซื้อไม่ได้ (PR #570, ขึ้น Staging แล้วตาม `docs/STAGING.md` 9 ธ.ค. และ PR #572) ผมถามว่า "ถ้าขึ้น Production (เซิร์ฟเวอร์ + เว็บ postdee.app) ลูกค้าจริงจะเจอ Business 700 และเพดานซื้อบัญชีตามแพ็กเกจทันที ... ให้ขึ้นเลยไหมครับ?" เจ้าของตอบ "ขึ้นเลย"
- **Production API:**
  - จุดย้อนกลับ: `dep-dcc2uqa9lscs73d3mc7g` (`5fde7649`, โพสต์ที่ส่งแยกทีละช่องทางแสดงเป็นแถวเดียว)
  - deploy [`dep-dccfrooae00c739jp230`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dccfrooae00c739jp230) จาก main `2d3daf84616d677c3aaff8ba41edf37de63737dc` (Merge PR #572) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย main คือ commit นี้; Live 9 ธ.ค. 14:07:53 น. (07:07:53 UTC)
  - โค้ด API ที่ต่างจาก `5fde7649` มาจาก PR #570 อย่างเดียว (PR #565 และ #568 แก้แต่แอป ส่วน #566, #567, #569, #571 และ #572 แก้แต่เอกสาร): `monthlyPostUnitLimits.BUSINESS = 700`, เพดานซื้อบัญชีเพิ่ม `maxExtraAccountSetsByPlan` (Basic 0, Starter 0, Pro 1, Business 5) พร้อมเหตุผล `PLAN_LIMIT`, `extraAccountSetsByPlan` ในสถานะแพ็กเกจ และหน้าข้อกำหนดฉบับ 1.2
  - ไม่มี migration และไม่มี environment variable ใหม่ (`git diff 5fde7649..2d3daf84` ไม่แตะ `apps/api/prisma/migrations`, `env.ts` หรือ `render.yaml`) จึงไม่ได้ export ฐานข้อมูล
  - CI: GitHub Actions ยังเริ่มไม่ได้ หลักฐานคือทุกขั้นของ `ci.yml` ในเครื่องบน head `a6ab7022` ของ PR #570 (มี main `100303a6`; API 6,710 ข้อ, Flutter 9,989 ข้อ) และบน head `73059280` ของ PR #572 (โค้ดเท่ากับ `2d3daf84`; ผลเท่ากัน)
  - Staging รันโค้ดเดียวกันก่อน (`dep-dccfcvutlv9c73cu366g`, Live 13:36 น.)
- **ผลตรวจหลัง deploy:** log "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` ไม่มีบรรทัด error หรือ warn; `Proxy chain shape` `resolved` 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ไม่ล็อกอินตอบ 401; `/ai-edits/prepare` 410; `/privacy`, `/terms`, `/terms/en`, `/account-deletion`, `/admin` 200 HTML; `/terms` แสดงฉบับ 1.2 มีผล 9 ธันวาคม 2026 (ไทยและอังกฤษ)
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `e74d0499` (`main.dart.js` `157b31e1c9bd2b83…`, build จาก main `5fde7649`)
  - build จาก main `2d3daf84` ใน `E:/PostDeeWork/business-700-sets` (detached) ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` และไม่มีคำว่า `STAGING`
  - upload deployment `2d33a634` หลัง Production API Live แล้ว พร้อม `_headers` ชุดเดิม (`noindex, nofollow`, `nosniff`, `strict-origin-when-cross-origin`, `DENY`, `no-cache`) ติดป้าย commit `2d3daf84`
  - `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `26d2627bf0aaaaa4` ตรงกับที่ build; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; `site/copy.js` บรรทัด Business เป็น "700 โพสต์ต่อเดือน" / "700 posts a month"
  - เบราว์เซอร์: หน้าแรกแสดง "700 โพสต์ต่อเดือน" ในการ์ด Business ไม่มี error ใน console; `/#/calendar` ไปจบที่ `/app/` หน้าเข้าสู่ระบบ ไม่มีแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีใครล็อกอินดูหน้าแพ็กเกจหรือหน้าเลือกบัญชีบน Production; แอปใน Google Play (รุ่น 2020 ลงไป) ยังไม่มีบรรทัด "ซื้อบัญชีเพิ่มได้ N บัญชี" และข้อความ `PLAN_LIMIT` ต้องรอแอปรุ่นถัดไป (สูงกว่า 2020) แต่นับโควตา Business 700 ตามเซิร์ฟเวอร์แล้ว; ไม่ได้แตะราคา ฐานแผน หรือสินค้าบัญชีเพิ่มใน Play (`postdee_extra_sets_6..9_monthly` ยังเปิดใน Play แต่เซิร์ฟเวอร์ไม่เสนอขายแล้ว ห้ามลบหรือเอาไปใช้กับจำนวนอื่น); ไม่ได้ตรวจว่ามีสมาชิกจริงที่ซื้อบัญชีเพิ่มเกินเพดานใหม่หรือไม่ (ฐานข้อมูล Production รับการเชื่อมต่อจากภายนอกไม่ได้) ถ้ามี บัญชีส่วนเกินจะถูกล็อกแต่ร้านค้ายังเก็บเงินจนกว่าสมาชิกจะลดเอง และแอปจะขึ้นข้อความเตือน
- **วิธีย้อนกลับ:** API: deploy `5fde7649` ด้วย Manual Deploy "Deploy a specific commit" หรือ rollback ไป `dep-dcc2uqa9lscs73d3mc7g` ใน Render (ไม่มี migration ให้ย้อน); เว็บ: rollback ไป deployment `e74d0499` ใน Cloudflare Pages

## สร้างแอปรุ่น 2020 จาก main `9a88cb40` (เปิดการเพิ่มประสิทธิภาพโค้ด DEX กลับมา) — 9 ธันวาคม 2026

- **ที่มา:** เจ้าของส่งภาพ App Bundle Explorer ของรุ่น 2019 ที่ขึ้น "การเพิ่มประสิทธิภาพโค้ด DEX: ต่ำ" และ "เปอร์เซ็นต์การเพิ่มประสิทธิภาพ: 0%" ผมตรวจไฟล์กฎ R8 ที่รวมแล้วของรุ่น 2019 (`configuration.txt`) พบ `-dontoptimize` บรรทัดเดียวจากกฎของโมดูล Amazon Appstore ของ RevenueCat (`purchases-store-amazon` 10.9.1) ซึ่งปิดการเพิ่มประสิทธิภาพทั้งแอป ผมถามว่าจะให้แก้ในบิลด์ถัดไป (2020) และทดสอบบนเครื่องก่อนส่งไหม เจ้าของตอบ "แก้ในบิลด์ 2020" (สร้างอย่างเดียว การอัปโหลดและส่งตรวจต้องถามแยก) การแก้คือ PR #568 (main `9a88cb40`) รายละเอียดอยู่ใน `docs/history/README-history.md`
- **แอปรุ่น 2020:**
  - สร้างจาก main `9a88cb40` (Merge PR #568) ใน worktree แยก `E:/PostDeeBuild/prod-2020` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2020` (รันผ่าน `powershell.exe -File` จาก Bash, TEMP/TMP บนไดรฟ์ E:, ไม่ตั้ง `JAVA_TOOL_OPTIONS`) สร้างเสร็จ 9 ธ.ค. 13:12 น.
  - สิ่งที่ต่างจากรุ่น 2019 (`f4712903`): PR #563 (โพสต์ที่แยกส่งทีละช่องทางในการกดส่งครั้งเดียวแสดงเป็นแถวเดียว ส่วน API ขึ้น Production แล้วตั้งแต่ main `5fde7649`), PR #565 (ปฏิทินภาษาญี่ปุ่น: จำนวนโพสต์ต่อวันไม่ติดกันและใช้จุลภาคญี่ปุ่น), PR #568 (เปิดการเพิ่มประสิทธิภาพ R8 กลับมา) ไม่มีการแก้ `apps/api` หลัง `5fde7649` ที่ Production API รัน
  - versionCode 2020 / versionName 1.0.0, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2019 (เทียบ merged manifest ทีละรายการ) ไม่มี `AD_ID`; `resources.txt` มี `com_crashlytics_RequireBuildId` ("reachable from keep xml file"); `libapp.so` มี `postdee-api.onrender.com` และไม่มีที่อยู่ API ของ Staging
  - กฎ R8 ที่รวมแล้วไม่มี `-dontoptimize` (ตัวตรวจใหม่ในสคริปต์ผ่าน); โค้ด DEX 9,205,928 ไบต์ใน `classes.dex` ไฟล์เดียว (รุ่น 2019: 12,273,728 ไบต์ในสองไฟล์)
  - SHA-256 `467d6aad4d923ba7592fd66dc344e306853ad8692df6e0152fde7f530ec2fe4b` (181,553,788 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2020`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2020.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **ลองบนเครื่องทดสอบ (emulator Pixel_8, ก่อน merge):** release APK ของ PR #568 (ค่า Production, upload key, x86_64) ติดตั้งเป็นแอปแยก `com.postdee.postdee_mobile` ข้างแอป Staging 12320 ที่ไม่ถูกแตะ (versionCode และเวลาอัปเดตเท่าเดิม) แล้วถอนออกหลังลองเสร็จ ที่ลอง: เปิดแอป, ล็อกอินด้วย Google (บัญชีเจ้าของที่มีอยู่แล้ว), หน้าหลักขึ้นแพ็กเกจ Starter, หน้าแพ็กเกจดึงราคาจาก Google Play ครบ (199/299/399 บาท), กดซื้อ Pro แล้วหน้าจ่ายเงินของ Google Play เปิด (Play ตอบ "The item you were attempting to purchase could not be found" ตามปกติของแอปที่ไม่ได้ติดตั้งจาก Play ไม่ได้ซื้อ), เลือกวิดีโอ, พรีวิว, หน้าตัดคลิปแบ่งและลบชิ้นแล้วได้ไฟล์ใหม่ 4 วินาที; มีหน้าต่าง "ไม่ตอบสนอง" 1 ครั้งจากการ์ดจอของ emulator ค้าง (`Buffer processing hung up due to stuck fence. Indicates GPU hang`) พร้อมกับแอปค้นหาของระบบ ไม่มีการเด้งปิด ไม่ได้ลอง: แคปชั่น AI (ใช้เครดิต), โพสต์จริง, ซื้อจริง, มือถือจริง
- **ร่างบันทึกประจำรุ่น (ภาษาไทย สำหรับตอนอัปโหลด):** "โพสต์ที่ส่งแยกทีละช่องทางในการกดส่งครั้งเดียว แสดงเป็นแถวเดียวในรายการโพสต์" / "ปรับการแสดงผลปฏิทินภาษาญี่ปุ่น" / "แอปเล็กลงและทำงานลื่นขึ้นเล็กน้อย"
- **Google Play (9 ธ.ค.):** ผมถามว่าจะให้เปิด Play Console ให้ลากไฟล์ 2020 ขึ้น Alpha ไหม เจ้าของตอบ "เปิดเลย" Play Console ในเบราว์เซอร์ของแอปล็อกอินอยู่แล้ว แทร็ก "การทดสอบแบบปิด - Alpha" แสดงรุ่น 2019 (1.0.0) เผยแพร่ 8 ธ.ค. 19:01 น.; กด "สร้างรุ่นใหม่" (releases/14) เปิดไฟล์ใน File Explorer ให้เจ้าของลาก `postdee-2020.aab` เข้าเอง Play แสดง App Bundle 2020 (1.0.0) API 24+ SDK เป้าหมาย 36 และไม่รวม 2019 ชื่อรุ่น "2020 (1.0.0)" ตามที่ Play ตั้งให้ ใส่บันทึกประจำรุ่นภาษาไทยด้วยแท็ก `<th>` ตามร่างด้านบน (3 บรรทัด) แล้ว "บันทึกเป็นไฟล์ร่าง" → "ถัดไป": หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,724, ไม่มีอุปกรณ์หลุด) ขนาดติดตั้งใหม่ 82.1 MB (น้อยกว่ารุ่นก่อน 933 KB) เปิดตัว 100% ของผู้ทดสอบ → "บันทึก" App Bundle Explorer ของ 2020 (อ่านอย่างเดียว): "การเพิ่มประสิทธิภาพโค้ด DEX" **สูง, 58%** (รุ่น 2019: ต่ำ, 0%), ปรับให้อ่านยาก 59% และลดขนาด 59% (รุ่น 2019: 75% ทั้งคู่; ขนาดจริงเล็กลง น่าจะเพราะ Play คิดเป็นสัดส่วนของโค้ดที่เหลือหลังโค้ดที่ยุบได้หายไป), R8 โหมดเต็ม, ขนาด DEX ที่ไม่บีบอัด 9.21 MB ผมถามเจ้าของก่อนส่ง เจ้าของตอบ "ส่งตรวจเลย" จึงกด "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" และยืนยัน 9 ธ.ค. ราว 13:33 น. Play ขึ้น "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" การเผยแพร่ที่จัดการปิดอยู่ ผ่านตรวจแล้วจะเผยแพร่ให้ผู้ทดสอบเอง
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่รู้ผลตรวจของรุ่น 2020; ยังไม่ได้ลองรุ่นจาก Play บนมือถือจริง; ไม่ได้แตะ Firebase, environment, ราคา, ประเทศ, สินค้า หรือหน้าร้านค้า; `ci.yml` ยังเริ่มไม่ได้ (startup_failure) PR #568 จึง merge ด้วยผลตรวจในเครื่องครบ 19 ขั้น
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2020; รุ่น 2020 ไม่มี PR #570 ที่เข้า main หลังจากสร้าง

## สมัครรับสิทธิ์เข้าถึงเวอร์ชันที่ใช้งานจริง (Apply for production) ใน Google Play — 9 ธันวาคม 2026

- **ที่มา:** หน้าแดชบอร์ดของแอปใน Play Console ขึ้นเครื่องหมายถูกครบ 3 ข้อ (เผยแพร่รุ่นทดสอบแบบปิด, ผู้ทดสอบอย่างน้อย 12 ราย, ทดสอบอย่างน้อย 14 วัน) เจ้าของส่งภาพหน้าจอแล้วสั่ง "ทำต่อให้หน่อย" ผมกรอกแบบฟอร์มแล้วแสดงคำตอบทุกข้อเป็นภาษาไทยให้ดูก่อน เจ้าของตอบ "ส่งเลย"
- **ตรวจข้อเท็จจริงก่อนตอบ (9 ธ.ค.):** Crashlytics ของแอป Production Android (`1:121898224944:android:c0d6b95e19db2a60a6ccf5`) ช่วง 9 พ.ย.–9 ธ.ค. มี crash 0 ครั้ง และ ANR 0 ครั้ง จากผู้ใช้ 67 คน 265 sessions (crash-free 100% ทุกรุ่น 2005–2019); โพสต์จริงผ่าน TikTok (ร่างเข้า inbox), YouTube Shorts และ Instagram Reels เมื่อ 24 พ.ย. (`docs/STAGING.md`); สิ่งที่ตอบว่าแก้แล้วอยู่ในรุ่น 2019 ที่ผู้ทดสอบได้รับ (ปุ่มดูรหัสผ่าน กดย้อนกลับสองครั้ง ปุ่มให้คะแนน และกลุ่ม B ของการตรวจก่อนเปิดตัว 8 ธ.ค.); ไม่ได้ตอบว่าทำปุ่มแชร์แอปหรือเขียนคำอธิบายใน Store ใหม่ เพราะยังไม่ได้ทำ
- **แบบฟอร์ม:** 3 ขั้น ช่องข้อความรับได้ช่องละไม่เกิน 300 ตัวอักษร ตอบเป็นภาษาอังกฤษตามความจริง (ไม่ใช้คำตอบสำเร็จรูปของผู้ให้บริการทดสอบ)
  - ขั้นที่ 1 การทดสอบแบบปิด: สรรหาผู้ทดสอบจากกลุ่ม Google ของเรา (เพื่อน ครอบครัว คนขายของออนไลน์ที่รู้จัก) และจ้างผู้ให้บริการทดสอบ (Testers Community) เพิ่ม 15 คน; ความยาก "ยาก"; ผู้ทดสอบใช้ไม่ครบทุกฟีเจอร์ (น้อยคนเชื่อมบัญชีโซเชียลหรือซื้อแพ็กเกจ เราทดสอบโพสต์จริงและการซื้อกับขอคืนเงินจริงเอง); ความคิดเห็นมาจากรายงานของผู้ให้บริการ ความคิดเห็นส่วนตัวใน Play แชทในแอป อีเมล และ Crashlytics ไม่พบ crash หรือบั๊กร้ายแรง มีข้อเสนอ 5 ข้อ
  - ขั้นที่ 2 เกี่ยวกับแอป: กลุ่มเป้าหมายคนขายของออนไลน์และครีเอเตอร์อายุ 18 ปีขึ้นไป เริ่มที่ไทยแล้วขยายหลายประเทศ แอป 5 ภาษา; คุณค่า: อัปคลิปครั้งเดียวโพสต์หรือตั้งเวลา 5 แพลตฟอร์ม ตัดคลิปให้พอดี แคปชัน AI ปฏิทิน ลิงก์ร้าน มีแพ็กเกจฟรี; ยอดติดตั้งปีแรก "0 - 1 หมื่น"
  - ขั้นที่ 3 ความพร้อม: สิ่งที่เปลี่ยนจากความเห็นผู้ทดสอบ (3 อย่าง) และจากการทดสอบเองบนมือถือจริง; เหตุผลที่พร้อม (ไม่มี crash/ANR 30 วัน, โพสต์จริงและซื้อจริงผ่าน, ตรวจทั้งระบบก่อนเปิดและส่งตัวแก้ในรุ่น 2019, เทสต์อัตโนมัติผ่านทุกการเปลี่ยนแปลง)
  - ข้อความเต็มที่กรอกเก็บไว้ในไฟล์ที่ไม่ได้ commit `output/play-store/production-access-answers.md` ของ root checkout
- **ส่ง:** กด "นำไปใช้" 9 ธ.ค. 12:13 น. แดชบอร์ดขึ้น "เราได้รับใบสมัครของคุณสำหรับสิทธิ์เข้าถึงเวอร์ชันที่ใช้งานจริง" Google จะแจ้งผลทางอีเมลเจ้าของบัญชี ปกติไม่เกิน 7 วัน ส่งแล้วแก้คำตอบไม่ได้
- **ไม่ได้แตะ:** track Production, รุ่นแอป, ประเทศ, ราคา, เนื้อหาแอป และการตั้งค่าบัญชี
- **ต่อไป:** รอผลจาก Google ถ้าอนุมัติ การสร้างรุ่นใน track Production (ประเทศที่เปิด, รุ่นแอป, สัดส่วนการเปิดตัว) และการส่งตรวจต้องถามเจ้าของก่อนทุกขั้น ถ้าถูกปฏิเสธ Google อาจให้ทดสอบต่อแล้วสมัครใหม่ ผู้ให้บริการทดสอบที่จ้างคืนเงินเฉพาะกรณี Google ปฏิเสธ โดยต้องอีเมลแจ้งภายใน 14 วัน

## อัปเดต Production API และเว็บไซต์ `postdee.app` เป็น main `5fde7649` (โพสต์ที่แยกส่งทีละช่องทางในการกดส่งครั้งเดียวแสดงเป็นแถวเดียว, มี migration) — 8 ธันวาคม 2026

- **ที่มา:** หลังขึ้น Staging งานรวมแถวโพสต์ที่ส่งพร้อมกัน (PR #563, `docs/STAGING.md` 8 ธ.ค., PR #564) เจ้าของตอบคำถาม "จะให้ผมขึ้น Production ทั้งเซิร์ฟเวอร์และเว็บ `postdee.app` เลยไหมครับ?" ว่า "ขึ้นเลย" ไม่รวมการสร้างแอปหรือส่ง Google Play
- **Production API:**
  - จุดย้อนกลับ: `dep-dcbu844ipgvc738aqrqg` (`b0ff0b31`, กลุ่ม B ข้อ B6–B24)
  - deploy [`dep-dcc2uqa9lscs73d3mc7g`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcc2uqa9lscs73d3mc7g) จาก main `5fde7649be5cbb73f080b00ce6633dc111daa6ed` (Merge PR #564) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 8 ธ.ค. 23:27:16 น. (16:27:16 UTC) commit ที่ Live ตรงกับที่อนุมัติ
  - โค้ด API ที่ต่างจาก `b0ff0b31` มาจาก PR #563 อย่างเดียว (PR #558–#562 และ #564 แก้แต่เอกสาร): `POST /posts` รับ `sendGroupId` (ไม่บังคับ, ใช้แสดงผลอย่างเดียว ไม่นับเป็นส่วนของคำขอโพสต์ ไม่เปลี่ยนการโพสต์ การหักเครดิต หรือโควตา) เก็บใน `Post.sendGroupId` และส่งกลับในทุกการอ่านโพสต์ ค่าผิดรูปแบบตอบ `400 INVALID_SEND_GROUP_ID`
  - migration: `20261208180000_post_send_group` (เพิ่มคอลัมน์ว่างได้ `sendGroupId` ในตาราง `Post` ไม่แตะข้อมูลเดิม จึงไม่ได้ export ฐานข้อมูลก่อน) รันโดย `preDeployCommand`; ถ้าย้อนกลับไปรุ่นก่อน คอลัมน์จะค้างอยู่แต่ไม่มีผล environment: `env.ts`, `render.yaml` และ `docs/RENDER_ENVIRONMENT_KEYS.md` ไม่เปลี่ยน ไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ หลักฐานคือทุกขั้นของ `ci.yml` ในเครื่องบน head `fc1affcf` ของ PR #563 (มี main `2c69833d`, API 6,705 ข้อ, Flutter 9,948 ข้อ และ migration กับฐานข้อมูลทดสอบชั่วคราว) และบน head `9d1de015` ของ PR #564 (main `75de6fd5`) ผ่านครบ ความเห็นใน PR ทั้งสอง
  - Staging รันโค้ดเดียวกันก่อน (`dep-dcc2e8e7bikc739aggs0`, Live 22:51 น., migration เดียวกันผ่าน)
- **ผลตรวจหลัง deploy:** log "64 migrations found", "Applying migration `20261208180000_post_send_group`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` มี `resolved` 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2; ไม่มี log ระดับ error หรือ warn ตั้งแต่เริ่ม deploy; `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ที่ไม่มี token ตอบ 401; `POST /ai-edits/prepare` ตอบ 410; `/privacy`, `/terms`, `/account-deletion`, `/admin` ตอบ 200 HTML
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `b8f7f34b` (`main.dart.js` `87705a8d3fc87dc6…`, build จาก main `b0ff0b31`)
  - build จาก main `5fde7649` (โค้ดแอปเท่ากับ `75de6fd5` ที่ขึ้น Staging) ใน `E:/PostDeeWork/post-send-group` ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD` ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` ไม่มีคำว่า STAGING
  - upload deployment `e74d0499` ราว 23:29 น. พร้อม `_headers` ชุดเดิม ติดป้าย commit `5fde7649` หลัง Production API Live แล้ว
  - `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` และ `e74d0499.postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `157b31e1c9bd2b83` ตรงกับที่ build (`postdee.app` เปลี่ยนตามหลังราว 20 วินาที); `/` และ `main.dart.js` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`; `/tokushoho` 200
  - เบราว์เซอร์: หน้าแรกตัวเลือกภาษามีไทย อังกฤษ เวียดนาม ฟิลิปปินส์ ญี่ปุ่น (ไม่มีสเปนกับโปรตุเกส) ไม่มี error ใน console; `/app/` แสดงหน้าเข้าสู่ระบบ แท็บเขียนว่า "เข้าสู่ระบบ | PostDee" ไม่มีแถบ STAGING ไม่มี error ใน console; `/#/calendar` ย้ายไป `/app/#/calendar`
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีใครล็อกอินดูรายการโพสต์บนเว็บ Production และยังไม่มีโพสต์บน Production ที่ส่งพร้อม `sendGroupId` (โพสต์เก่ายังแยกแถวตามที่ตั้งใจ) แอปมือถือที่รวมแถวยังไม่อยู่ใน build ร้านค้าใด (รุ่น 2019 บน Alpha ไม่มี; แอปรุ่นเก่าไม่ส่งและไม่อ่าน `sendGroupId` จึงแสดงเหมือนเดิม) ไม่ได้แตะ Firebase, R2, DNS, Cloudflare zone, environment หรือ Google Play

## แก้ข้อความแนะนำสำหรับผู้ตรวจของ Google (รายละเอียดการลงชื่อเข้าใช้) และส่งตรวจ — 8 ธันวาคม 2026

- **ที่มา:** ตอนร่างคำตอบสำหรับสมัครเวอร์ชันที่ใช้งานจริง พบว่าข้อความแนะนำผู้ตรวจที่กรอกไว้เมื่อ 24 พ.ย. ยังเขียนว่าระบบโพสต์ปิดอยู่ระหว่างการทดสอบแบบปิด ซึ่งไม่จริงตั้งแต่ 1 ธ.ค. เจ้าของสั่ง "ทำให้หน่อย" ผมถามก่อนส่ง เจ้าของตอบ "ส่งตรวจเลย"
- **ที่แก้:** Play Console → เนื้อหาแอป → รายละเอียดการลงชื่อเข้าใช้ ชุด "Reviewer account (email sign-in)" แก้เฉพาะช่องวิธีการ (459/500 ตัวอักษร) ส่วนอีเมลและรหัสผ่านไม่ได้เปิดดูและไม่ได้แก้
  - ข้อความใหม่: "Tap "เข้าสู่ระบบด้วยอีเมล" (Sign in with email) and use the email and password above (not Google sign-in). For English: Account tab > Language. The account is 18+ confirmed and has a Pro trial. Main flow: tap + in the bottom bar, pick a short vertical video, get an AI caption, pick channels, review. Real posting needs the reviewer's own social account (Account > Connect channels) and is optional. Also see Calendar, Store link and Account > Delete account."
  - ข้อความเดิมขึ้นต้นว่า "Publishing to social platforms is turned off during this closed test" และบอกว่าแอปจะขึ้นข้อความว่ายังเปิดโพสต์ไม่ได้ก่อนอัปโหลด
  - ป้ายปุ่ม "เข้าสู่ระบบด้วยอีเมล" ตรงกับในแอป (`email_sign_in_dialog.dart`, `postdee_shell.dart`)
- **ส่งตรวจ:** ภาพรวมการเผยแพร่มีรายการเดียว "เนื้อหาแอป: อัปเดตวิธีการเกี่ยวกับรายละเอียดการลงชื่อเข้าใช้ (มีการจำกัดฟังก์ชันการทำงานบางอย่างหรือทั้งหมด)" กด "ส่งเพื่อตรวจสอบ" แล้วยืนยัน "ส่งการเปลี่ยนแปลงให้ตรวจสอบ" 8 ธ.ค. ราว 21:20 น. Play ขึ้น "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (ตามปกติไม่เกิน 7 วัน) การเผยแพร่ที่จัดการยังปิดอยู่
- **รุ่น 2019:** ก่อนหน้านี้ในวันเดียวกัน Play แสดงว่ารุ่น 2019 (1.0.0) ผ่านการตรวจและเผยแพร่ให้ผู้ทดสอบในแทร็ก Alpha แล้ว 8 ธ.ค. 19:01 น.
- **ต่อแพ็กเกจ Pro ทดลองของบัญชีผู้ตรวจ (8 ธ.ค. ราว 21:40 น.):** สิทธิ์ทดลองที่ให้เมื่อ 24 พ.ย. (30 วัน) จะหมด 24 ธ.ค. 18:18 น. ซึ่งอาจหมดระหว่างที่ Google ตรวจ ผมถามก่อน เจ้าของตอบ "ต่อเลย"
  - เจ้าของเข้าสู่ระบบคอนโซลผู้ดูแล Production (`postdee-api.onrender.com/admin`) ด้วย Google ในเบราว์เซอร์ของแอป ผมค้นบัญชี `firebase-2urlkyec…@postdee.local` (บัญชีผู้ตรวจ อีเมลยังไม่ยืนยันจึงแสดงชื่อนี้) แพ็กเกจที่ซื้อ: ฟรี ทดลอง: Pro เหลือ 16 วัน
  - กด "ต่อเวลาทดลอง" แผน Pro 3 ครั้ง (30 + 30 + 14 วัน ต่อจากวันสิ้นสุดเดิม ครั้งละไม่เกิน 30 วัน และรวมไม่เกิน 90 วันล่วงหน้า) เหตุผล "บัญชีผู้ตรวจของ Google Play: ให้ Pro ครอบคลุมช่วงตรวจเวอร์ชันที่ใช้งานจริง (เจ้าของอนุมัติ 8 ธ.ค. 2569)" ไม่รีเซ็ตโควตา ไม่เรียกเก็บเงิน
  - ผล: "บันทึกสิทธิ์ทดลองแล้ว พร้อมประวัติการจัดการ" ช่วงทดลอง 24 พ.ย. 2569 18:18 ถึง **8 มี.ค. 2570 18:18** (Pro เหลือ 90 วัน) ยกเลิกได้ด้วย "ยกเลิกสิทธิ์ทดลอง" ในหน้าเดียวกัน
- **ยังไม่พิสูจน์:** หลังแก้ยังไม่มีใครลองล็อกอินด้วยบัญชีผู้ตรวจ (รหัสผ่านต้องให้เจ้าของพิมพ์เอง)
- **ต่อไป:** สมัครเวอร์ชันที่ใช้งานจริงเมื่อผู้ทดสอบ 12 คนครบ 14 วัน (คาดว่า 9 ธ.ค.)

## สร้างแอปรุ่น 2019 จาก main `f4712903` (รุ่นรวมกลุ่ม A, B และ C, โค้ดแอปเท่ากับ `d73f0e3d` ที่ Production API รัน) — 8 ธันวาคม 2026

- **ที่มา:** หลังกลุ่ม B ข้อ B6–B24 ขึ้น Production API และ `postdee.app` ผมถามว่า "ให้เริ่มสร้างแอปรุ่น 2019 แล้วลองบนเครื่องทดสอบก่อนไหม?" เจ้าของตอบ "สร้างเลย" (สร้างและลองบนเครื่องทดสอบอย่างเดียว การอัปโหลดและส่งตรวจต้องถามแยก)
- **แอปรุ่น 2019:**
  - สร้างจาก main `f471290331dc24e12986f6c88407ef3f1816cb1e` (Merge PR #558) ใน worktree แยก `E:/PostDeeBuild/prod-2019` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2019` (รันผ่าน `powershell.exe -File` จาก Bash, TEMP/TMP บนไดรฟ์ E:, ไม่ตั้ง `JAVA_TOOL_OPTIONS`) สร้างเสร็จ 8 ธ.ค. 18:18 น.
  - โค้ดแอปเท่ากับ main `d73f0e3d` (PR #556) ที่ Production API รันตั้งแต่ 8 ธ.ค. 18:05 น. (`dep-dcbu844ipgvc738aqrqg`, main `b0ff0b31`); commit หลังจากนั้นแก้แต่เอกสาร สิ่งที่ต่างจากรุ่น 2018 (`e5ff81cd`, โค้ดแอป `9d455921`) คือ PR #553 (กลุ่ม C ข้อ C1–C22: ชื่อ "ลิงก์ร้าน", กล่องยืนยันแบบเดียวกัน, เลขเวอร์ชันในหน้าบัญชี, สีแจ้งเตือน, คำว่าอัปเกรด/เปลี่ยนแพ็กเกจ, หน้าหลักชวนเชื่อมช่องทางก่อน, ข้อความใหม่ 31 ข้อความ) และ PR #556 (กลุ่ม B ข้อ B6–B24: การ์ดเปิดแจ้งเตือน, วันต่ออายุแพ็กเกจ, การซื้อแบบรอยืนยัน, ปุ่ม "ดูแพ็กเกจ", ข้อความที่เก็บในมือถือเต็ม, จอไม่ดับตอนตัดต่อคลิป, ดูรายละเอียดโพสต์จากปฏิทินและหน้าหลัก, ประกาศออฟไลน์เดียว, ช่วยเหลือ SMS, ประกาศภาษาอังกฤษ, ข้อความใหม่ 25 ข้อความ)
  - versionCode 2019 / versionName 1.0.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2018 (เทียบ merged manifest ทีละรายการ) ไม่มี `AD_ID`; `resources.txt` มี `com_crashlytics_RequireBuildId` ("reachable from keep xml file"); `libapp.so` มี `postdee-api.onrender.com` และไม่มีที่อยู่ API ของ Staging
  - SHA-256 `bb57eba8ce4a66b11ce3901d39414345b0421dc3e3cdd967071b1d5b0d51c39a` (181,072,775 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2019`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2019.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **ลองบนเครื่องทดสอบ (Staging app บน emulator Pixel_8):**
  - build แอป Staging แบบ profile จากโค้ดเดียวกัน (main `f4712903`, worktree `E:/PostDeeBuild/apk-src-12320`, `postdee-staging.ps1 -Command build-profile-apk --build-number=8320`, ใช้ค่า `staging.local.example.json` ที่ไม่มีความลับ) ได้ `app-x86_64-profile.apk` versionCode 12320 SHA-256 `1873fe7fd37811c1108ddcddfb3f1dad3c8c40da2254127f2e680bc674477602` (สำเนาและสคริปต์ติดตั้งที่ `E:/PostDeeBuild/apk-12320`) แปลว่าโค้ด Android ใหม่ (`MainActivity.kt`, `ClipPicker.kt`) คอมไพล์ผ่าน
  - emulator ปิดอยู่ เปิดแบบแยกจาก session (WMI); ก่อนติดตั้งเครื่องมี 12319 hash `37a9deee…` ตรงกับที่ผมติดตั้งไว้เมื่อ 7 ธ.ค. จึงไม่มีงานอื่นค้าง; ติดตั้งด้วย guarded updater 12319 → 12320, UID 10197 เท่าเดิม, hash ที่ติดตั้งตรงกับที่ build ทั้งหลังติดตั้งและหลังลองเสร็จ, ข้อมูลแอป (`files` 2,719,360 KB, `app_flutter` 114,716 KB) เท่าเดิม ล็อกอินและร่างอยู่ครบ
  - ที่ลอง: เปิดแอปได้ หน้าหลักขึ้นแพ็กเกจ Pro และร่างเดิม แท็บ "ลิงก์ร้าน" (C1) แท่งสถิติวันล่าสุดเป็นวันอังคารตามวันของเครื่อง (B21); ปิดสิทธิ์แจ้งเตือนชั่วคราว (`pm revoke` แล้วกด "Don't allow") หน้าการแจ้งเตือนขึ้นการ์ด "การแจ้งเตือนของ PostDee ปิดอยู่" ปุ่ม "เปิดการแจ้งเตือนในตั้งค่า" เปิดหน้า `AppNotificationSettingsActivity` ของ PostDee Staging เปิดสวิตช์แล้วกลับเข้าแอป การ์ดหายไป สิทธิ์กลับเป็น granted (B6); หน้าบัญชีแสดง "PostDee 1.0.0-staging (12320)" (C8) และ "แชทกับทีมงาน" (C20); โพสต์ทั้งหมดแสดงวันเวลาของแต่ละโพสต์ (B14); ปิด Wi-Fi และข้อมูลมือถือชั่วคราวแล้วเปิดแอปใหม่ หน้าหลักขึ้นประกาศเดียว "เชื่อมต่อ PostDee ไม่ได้ กรุณาตรวจสอบอินเทอร์เน็ตแล้วลองใหม่" พร้อมปุ่ม "ลองใหม่" การ์ดอื่นไม่ขึ้น error ของตัวเอง เปิดอินเทอร์เน็ตแล้วกด "ลองใหม่" หน้าหลักกลับมาครบ (B15) Wi-Fi และข้อมูลมือถือเปิดกลับแล้ว
  - ที่ยังไม่ได้ลอง: ดูรายละเอียดโพสต์จากปฏิทิน (บัญชีไม่มีโพสต์ตั้งเวลา และไม่สร้างโพสต์ตั้งเวลาจริง), วันต่ออายุแพ็กเกจ (แพ็กเกจ Pro ของบัญชีทดสอบไม่ได้ซื้อผ่านร้านค้า), การซื้อแบบรอยืนยัน, ปุ่ม "ดูแพ็กเกจ" ตอนเครดิตหมด, ที่เก็บในมือถือเต็ม, ช่วยเหลือ SMS; ไม่ได้โพสต์จริง ไม่ได้ซื้อ; รุ่น 2019 (release) ยังไม่ได้ติดตั้งบนมือถือจริง
- **ร่างบันทึกประจำรุ่น (ภาษาไทย สำหรับตอนอัปโหลด):** "ชื่อฟีเจอร์หน้าร้านเป็น "ลิงก์ร้าน" ทุกหน้า" / "หน้าบัญชีบอกวันต่ออายุหรือวันหมดของแพ็กเกจ และเลขเวอร์ชันแอป" / "ถ้าการแจ้งเตือนถูกปิด แอปบอกและพาไปเปิดในตั้งค่าได้" / "เครดิตโพสต์หมดหรือแพ็กเกจฟรีอยากตั้งเวลา มีปุ่มดูแพ็กเกจให้กดต่อ" / "ดูรายละเอียดโพสต์ได้จากปฏิทินและหน้าหลัก" / "หน้าหลักบอกชัดเมื่อเชื่อมต่ออินเทอร์เน็ตไม่ได้" / "ปรับข้อความและหน้าตาหลายจุดให้อ่านง่ายขึ้น"
- **Google Play (8 ธ.ค.):** เจ้าของตอบ "อัปโหลดเลย" Play Console ในเบราว์เซอร์ของแอปล็อกอินอยู่แล้ว แทร็ก "การทดสอบแบบปิด - Alpha" แสดงรุ่น 2018 (1.0.0) "พร้อมให้บริการแก่ผู้ทดสอบบางราย" เผยแพร่ 8 ธ.ค. 04:27 น. แปลว่ารุ่น 2018 ผ่านการตรวจแล้ว; กด "สร้างรุ่นใหม่" (releases/13) เปิดไฟล์ใน File Explorer ให้เจ้าของลาก `postdee-2019.aab` เข้าเอง (181 MB) รอ Play เพิ่มประสิทธิภาพราว 2 นาที แล้ว Play แสดง App Bundle 2019 (1.0.0) API 24+ SDK เป้าหมาย 36 และไม่รวม 2018 ชื่อรุ่น "2019 (1.0.0)" ตามที่ Play ตั้งให้ ใส่บันทึกประจำรุ่นภาษาไทยด้วยแท็ก `<th>` ตามร่างด้านล่าง (7 บรรทัด) แล้ว "บันทึกเป็นไฟล์ร่าง" → "ถัดไป": หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,711, ไม่มีอุปกรณ์หลุด) ขนาดติดตั้งใหม่ 83.1 MB (มากกว่ารุ่นก่อน 31.1 KB) เปิดตัว 100% ของผู้ทดสอบ → "บันทึก" → ภาพรวมการเผยแพร่มี 1 รายการ (Alpha 2019 (1.0.0)) ผมถามเจ้าของก่อนส่ง เจ้าของตอบ "ส่งตรวจเลย" จึงกด "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" และยืนยัน 8 ธ.ค. ราว 18:50 น. Play ขึ้น "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (ตรวจด่วนไม่เกิน 15 นาที แล้วจึงตรวจเนื้อหา) การเผยแพร่ที่จัดการปิดอยู่ ผ่านตรวจแล้วจะเผยแพร่ให้ผู้ทดสอบเอง ยังไม่ได้เปิด App Bundle Explorer หลังอัปโหลด (สิทธิ์และ SDK ตรวจจาก merged manifest ก่อนอัปโหลดแล้ว)
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่รู้ผลตรวจของรุ่น 2019; ยังไม่ได้ลองรุ่นจาก Play บนมือถือจริง; ไม่ได้แตะ Firebase, environment, ราคา, ประเทศ, สินค้า หรือหน้าร้านค้า
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2019; emulator Pixel_8 ตอนนี้มี Staging 12320 (build-number ถัดไปต้องเกิน 8320)

## อัปเดต Production API และเว็บไซต์ `postdee.app` เป็น main `b0ff0b31` (ตรวจก่อนเปิดใช้จริงกลุ่ม B ข้อ B6–B24, มี migration) — 8 ธันวาคม 2026

- **ที่มา:** หลังขึ้น Staging งานแก้กลุ่ม B ข้อ B6–B24 (PR #556, `docs/STAGING.md` 8 ธ.ค., PR #557) เจ้าของตอบคำถาม "ให้ขึ้น Production (เซิร์ฟเวอร์ + เว็บ postdee.app) เลยไหม?" ว่า "ขึ้นเลย" ไม่รวมการสร้างแอปหรือส่ง Google Play
- **Production API:**
  - จุดย้อนกลับ: `dep-dcbro96tlv9c738ef1lg` (`10e416d7`, กลุ่ม C)
  - deploy [`dep-dcbu844ipgvc738aqrqg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcbu844ipgvc738aqrqg) จาก main `b0ff0b3192cb85e12e66809c2bf80ac3963ddf63` (Merge PR #557) ด้วย `trigger_deploy` หลังยืนยันด้วย `git fetch origin main` ว่าปลาย `main` คือ commit นี้ Live 8 ธ.ค. 18:05:47 น. (11:05:47 UTC) commit ที่ Live ตรงกับที่อนุมัติ
  - โค้ด API ที่ต่างจาก `10e416d7` มาจาก PR #556 อย่างเดียว (PR #555 และ #557 แก้แต่เอกสาร): PostPeer ไม่รับคีย์ (`401`) เป็นการปฏิเสธที่ให้โพสต์รอคิวและหยุดเฉพาะทาง PostPeer 10 นาที (`PUBLISH_PROVIDER_UNAUTHORIZED`) พร้อม push ผู้ดูแล `team_publishing_paused`, ลิงก์ไฟล์ของโพสต์ตั้งเวลาใช้ได้ถึงเวลาโพสต์ + 24 ชม. (ไม่เกิน 7 วัน), แจ้งเตือนร่าง TikTok, หน้าลิงก์ร้าน (ชื่อตัวพิมพ์ใหญ่ `301`, หน้า 404 แบบมีหน้าตา, แท็ก Open Graph/Twitter), ประกาศสถานะบริการภาษาอังกฤษ (`titleEn`/`messageEn` และฟอร์มแอดมิน)
  - migration: `20261208103000_service_incident_english` (เพิ่มคอลัมน์ว่างได้ `titleEn`, `messageEn` ในตาราง `ServiceIncident` และ CHECK ทั้งคู่หรือไม่มีเลย ไม่แตะข้อมูลเดิม) รันโดย `preDeployCommand`; ถ้าย้อนกลับไปรุ่นก่อน คอลัมน์จะค้างอยู่แต่ไม่มีผล environment: `render.yaml` และ package ไม่เปลี่ยน ไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ หลักฐานคือทุกขั้นของ `ci.yml` ในเครื่องบน head `05ff5518` ของ PR #556 (มี main `23e8a88c`, API 6,697 ข้อ, Flutter 9,932 ข้อ, หน้าลิงก์ร้าน 910 ข้อ) และบน head `3ca9194c` ของ PR #557 ผ่านครบ ความเห็นใน PR ทั้งสอง
  - Staging รันโค้ดเดียวกันก่อน (`dep-dcbsohs9v7es73cet870`, Live 16:24 น., migration เดียวกันผ่าน)
- **ผลตรวจหลัง deploy:** log "63 migrations found", "Applying migration `20261208103000_service_incident_english`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`; ไม่มี log ระดับ error หรือ warn ตั้งแต่เริ่ม deploy; `/ready` 200; `/support/status` 200 (ไม่มีประกาศ); `postdee.link/p/<ร้านที่ไม่มี>` ตอบ 404 หน้า "Store link not found | PostDee" พร้อม `noindex`
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `21d0ae68` (`main.dart.js` `a16079379dccaab2…`, build จาก main `10e416d7`)
  - build จาก main `b0ff0b31` (โค้ดแอปเท่ากับ `d73f0e3d`) ใน `E:/PostDeeWork/launch-audit-b` ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD` ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` ไม่มีคำว่า STAGING
  - upload deployment `b8f7f34b` ราว 18:08 น. พร้อม `_headers` ชุดเดิม ติดป้าย commit `b0ff0b31`
  - `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `87705a8d3fc87dc6` ตรงกับที่ build; `/` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`
  - เบราว์เซอร์: หน้าแรกมีลิงก์ Google Play 3 จุด ซ่อนอยู่ทั้งหมด (`PLAY_STORE_URL` ยังว่าง), `/app/` แสดงหน้าเข้าสู่ระบบ ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้เปิดหน้าลิงก์ร้านที่เผยแพร่จริงบน Production ด้วยชื่อตัวพิมพ์ใหญ่ (ตรวจบน Staging แล้ว) ยังไม่ได้สร้างประกาศภาษาอังกฤษจริง ยังไม่ได้ทดสอบโพสต์ตั้งเวลาล่วงหน้าหลายวันกับบัญชีจริง (B19 รอเจ้าของ) ส่วนแอปมือถือของกลุ่ม C และ B6–B24 ยังไม่อยู่ใน build ร้านค้าใด (2018 ที่รอตรวจมีกลุ่ม A และ B1–B5) ไม่ได้แตะ Firebase, R2, DNS, Cloudflare zone หรือ Google Play

## อัปเดต Production API และเว็บไซต์ `postdee.app` เป็น main `10e416d7` (ตรวจก่อนเปิดใช้จริงกลุ่ม C: ความเรียบร้อย ให้ดูเป็นมืออาชีพ) — 8 ธันวาคม 2026

- **ที่มา:** หลังขึ้น Staging งานแก้กลุ่ม C ข้อ C1–C22 (PR #553, `docs/STAGING.md` 8 ธ.ค.) เจ้าของตอบคำถาม "ให้ขึ้นกลุ่ม C บน Production (เซิร์ฟเวอร์ + postdee.app) เลยไหม?" ว่า "ขึ้นเลย" ไม่รวมการสร้างแอปหรือส่ง Google Play
- **Production API:**
  - จุดย้อนกลับ: `dep-dcbh8hrm8hqs739ju0vg` (`9d455921`, กลุ่ม B)
  - deploy [`dep-dcbro96tlv9c738ef1lg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcbro96tlv9c738ef1lg) จาก main `10e416d79c1f698e099f231d7d1178d0e5efb1fb` (Merge PR #554) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 8 ธ.ค. 15:15:26 น. (08:15:26 UTC) commit ที่ Live ตรงกับที่อนุมัติ
  - โค้ด API ที่ต่างจาก `9d455921` มาจาก PR #553 อย่างเดียว (PR #548–#552 และ #554 แก้แต่เอกสาร): `GET /` และ `HEAD /` บน `postdee.link` ตอบ `301` ไป `https://postdee.app/` (`Cache-Control: public, max-age=3600`) แทนหน้าเก่าภาษาไทยอย่างเดียว, หน้ากฎหมายมีหัวและลิงก์กลับ postdee.app, ท้ายหน้าลิงก์ร้านกดไป postdee.app ได้, ข้อความ "ลิงก์ร้าน" / "Store link" บนหน้าขอลบบัญชี หน้าลิงก์ร้าน ข้อความ `LINK_IN_BIO_UNAVAILABLE` และหน้าแอดมิน, นโยบายและข้อกำหนดเปลี่ยนแค่ชื่อฟีเจอร์ (ยังเป็นฉบับ 1.1), ความรู้ของผู้ช่วยแชท (ยังปิดอยู่)
  - migration: ไม่มี; environment: `render.yaml`, Prisma และ package ไม่เปลี่ยน ไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ หลักฐานคือทุกขั้นของ `ci.yml` ในเครื่องบน head `5271e78a` ของ PR #553 (มี main `0c92d82c`, API 6,637 ข้อ, Flutter 9,838 ข้อ) และบน head `07c45d2c` ของ PR #554 ผ่านครบ ความเห็นใน PR ทั้งสอง
  - Staging รันโค้ดเดียวกันก่อน (`dep-dcbr9glg1s2s73agcfe0`, Live 14:43 น.)
- **ผลตรวจหลัง deploy:** log "62 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`; ไม่มี log ระดับ error หรือ warn ตั้งแต่เริ่ม deploy; `/ready` 200; `https://postdee.link/` ตอบ `301` ไป `https://postdee.app/` (ก่อน deploy ตอบ 200 หน้าเก่า) และเบราว์เซอร์ไปจบที่หน้าแรก postdee.app; `postdee.link/privacy` 200 มีลิงก์ "PostDee" และ "กลับไปหน้าแรกของ PostDee" ไป `https://postdee.app/`; `postdee.link/account-deletion` 200
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `3e3997dd` (`main.dart.js` `b171cc248c9462f3…`, build จาก main `5457045a`)
  - build จาก main `10e416d7` (โค้ดแอปเท่ากับ `00bfac06`) แบบ detached ใน `E:/PostDeeWork/launch-audit-b` ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD` ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` ไม่มีคำว่า STAGING
  - upload deployment `21d0ae68` ราว 15:18 น. พร้อม `_headers` ชุดเดิม ติดป้าย commit `10e416d7`
  - `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `a16079379dccaab2` ตรงกับที่ build; `/` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`
  - เบราว์เซอร์: หน้าแรกเมนูเป็น "ลิงก์ร้าน", `/app/` แสดงหน้าเข้าสู่ระบบ ไม่มี error ใน console (ระหว่างแอปเปิด เห็นโลโก้ P จาง ๆ ทับการ์ดเข้าสู่ระบบอยู่ช่วงสั้น แล้วหายไป)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ดูหน้าที่ต้องล็อกอินบน Production (หน้าบัญชีพร้อมเลขเวอร์ชัน แจ้งเตือน หน้าแพ็กเกจ) ยังไม่ได้เปิดหน้าลิงก์ร้านที่เผยแพร่จริงเพื่อกดลิงก์ท้ายหน้า ส่วนแอปมือถือของกลุ่ม C ยังไม่อยู่ใน build ร้านค้าใด (2018 ที่รอตรวจมีกลุ่ม A และ B) ไม่ได้แตะ Firebase, R2, DNS, Cloudflare zone หรือ Google Play

## สร้างแอปรุ่น 2018 จาก main `e5ff81cd` (รุ่นรวมกลุ่ม A และ B, โค้ดแอปเท่ากับ `9d455921` ที่ Production API รัน) — 8 ธันวาคม 2026

- **ที่มา:** เจ้าของถามว่าทำไมไม่แก้กลุ่ม B ให้เสร็จก่อนแล้วส่ง Google Play ทีเดียว จึงพักรุ่น 2017 ไว้ (ไม่อัปโหลด) หลังกลุ่ม B ขึ้น Production API และ `postdee.app` แล้ว ผมถามว่าจะเริ่มสร้างแอปรุ่นรวมเลยไหม เจ้าของตอบ "สร้างเลย" (สร้างอย่างเดียว การอัปโหลดและส่งตรวจต้องถามแยก)
- **แอปรุ่น 2018:**
  - สร้างจาก main `e5ff81cdcba6f7800bfd8a6a0f3007611361c372` (Merge PR #550) ใน worktree แยก `E:/PostDeeBuild/prod-2018` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2018` (รันผ่าน `powershell.exe -File` จาก Bash, TEMP/TMP บนไดรฟ์ E:, ไม่ตั้ง `JAVA_TOOL_OPTIONS`) สร้างเสร็จ 8 ธ.ค. ราว 03:41 น.
  - โค้ดแอปเท่ากับ main `9d455921` (PR #547) ที่ Production API รันตั้งแต่ 8 ธ.ค. 03:18 น. (`dep-dcbh8hrm8hqs739ju0vg`); commit หลังจากนั้นแก้แต่เอกสาร สิ่งที่ต่างจากรุ่น 2016 (`3de805c9`) คือ PR #542 (กลุ่ม A: ข้อความตอนเครดิตแคปชั่น AI ไม่พอ, คำแปลที่ขาด, สรุปข้อกำหนดและนโยบายในแอปฉบับ 1.1, เอาปุ่มรูปโปรไฟล์ที่ใช้ไม่ได้ออก, เลขเวอร์ชัน 1.0.0) และ PR #547 (กลุ่ม B: หน้าจอโพสต์อัปเดตเองเมื่อผลโพสต์เข้า, บันทึกร่างเมื่อแอปไปอยู่เบื้องหลัง, ยืนยันตัวตนก่อนลบบัญชี, ข้อความใหม่ 13 ข้อความครบทุกภาษา) รุ่น 2017 ถูกแทนด้วยรุ่นนี้และจะไม่อัปโหลด
  - versionCode 2018 / versionName 1.0.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2017 และ 2016 (เทียบ merged manifest ทีละรายการ) ไม่มี `AD_ID`; `resources.txt` มี `com_crashlytics_RequireBuildId` ("reachable from keep xml file"); `libapp.so` มี `postdee-api.onrender.com` และไม่มีที่อยู่ API ของ Staging
  - SHA-256 `4a703d3a843caa821f596a79fadbadf7f0e212e62e0d71c2203a0e93eec8711a` (180,885,697 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2018`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2018.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **Google Play (8 ธ.ค.):** เจ้าของตอบ "อัปโหลดเลย" แล้วล็อกอิน Play Console ในเบราว์เซอร์ของแอปเอง ภาพรวมการเผยแพร่แสดง "เผยแพร่ล่าสุดเมื่อ 8 ธันวาคม 2026" ไม่มีรายการรอตรวจ และแทร็ก "การทดสอบแบบปิด - Alpha" แสดงรุ่น 2016 (0.1.0) แปลว่ารุ่น 2016 ผ่านการตรวจและเผยแพร่แล้ว; ในแทร็กนั้นกด "สร้างรุ่นใหม่" (รุ่นที่ 12 ของแทร็ก) เจ้าของลาก `postdee-2018.aab` เข้าเอง (181 MB) Play แสดง App Bundle 2018 (1.0.0) API 24+ SDK เป้าหมาย 36 และไม่รวม 2016 ชื่อรุ่น "2018 (1.0.0)" ตามที่ Play ตั้งให้ ใส่บันทึกประจำรุ่นภาษาไทยด้วยแท็ก `<th>` (431 อักขระ) ตามร่างด้านล่าง แล้ว "บันทึกเป็นไฟล์ร่าง" → "ถัดไป": หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,711, ไม่มีอุปกรณ์หลุด) ขนาดติดตั้งใหม่ 83 MB เปิดตัว 100% ของผู้ทดสอบ → "บันทึก" ผมถามเจ้าของก่อนส่ง เจ้าของตอบ "ส่งตรวจเลย" จึงกด "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" และยืนยัน 8 ธ.ค. ราว 03:53 น. (7 ธ.ค. 20:53 UTC) Play ขึ้น "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (ตรวจด่วนไม่เกิน 15 นาที แล้วจึงตรวจเนื้อหา) การเผยแพร่ที่จัดการปิดอยู่ ผ่านตรวจแล้วจะเผยแพร่ให้ผู้ทดสอบเอง ยังไม่ได้เปิด App Bundle Explorer หลังอัปโหลด (สิทธิ์และ SDK ตรวจจาก merged manifest ก่อนอัปโหลดแล้ว)
- **บันทึกประจำรุ่น (ภาษาไทย ที่ใส่ใน Play):** "สถานะโพสต์ในหน้าแรก ปฏิทิน และรายการโพสต์อัปเดตเองเมื่อโพสต์ขึ้นแล้วหรือส่งไม่สำเร็จ" / "งานที่ทำค้างในหน้าสร้างโพสต์ถูกบันทึกเป็นร่าง ถ้าแอปถูกปิดระหว่างใช้งาน" / "ลบบัญชีได้โดยยืนยันตัวตนในแอป ไม่ต้องออกจากระบบแล้วเข้าใหม่" / "ข้อความตอนเครดิตแคปชั่น AI ไม่พอ บอกทางที่ทำต่อได้จริง" / "แปลข้อความที่ยังเป็นภาษาอังกฤษให้ครบทุกภาษา" / "สรุปข้อกำหนดการใช้บริการและนโยบายความเป็นส่วนตัวในแอปเป็นฉบับ 1.1" / "เลขเวอร์ชันแอปเป็น 1.0.0"
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้เปิดรุ่นนี้บนเครื่อง (การยืนยันตัวตนก่อนลบบัญชี การบันทึกร่างเมื่อแอปถูกปิด และหน้าจอที่อัปเดตเองยังไม่ได้ลองบนมือถือจริง); ไม่ได้แตะ Firebase, environment, ราคา, ประเทศ, สินค้า หรือหน้าร้านค้า
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2018

## อัปเดตเว็บไซต์ `postdee.app` เป็น main `5457045a` (โค้ดแอปเท่ากับ `9d455921` ที่ Production API รัน: ตรวจก่อนเปิดใช้จริงกลุ่ม B) — 8 ธันวาคม 2026

- **การอนุมัติ:** หลังขึ้น Production API ผมถามว่าจะอัปเดตเว็บไซต์ postdee.app เป็นรุ่นใหม่ด้วยไหม เจ้าของตอบ "อัปเดตเว็บเลย"
- **สิ่งที่ผู้ใช้บนเว็บได้:** ก่อนลบบัญชี สมาชิก Google หรืออีเมลที่ล็อกอินนานกว่า 3 นาทีจะเลือกบัญชี Google เดิม (pop-up) หรือใส่รหัสผ่านอีกครั้งแทนข้อความให้ออกจากระบบแล้วล็อกอินใหม่ และข้อผิดพลาดตอนลบแสดงเป็นการ์ดที่ไม่หายเอง หน้าโพสต์ทั้งหมด ปฏิทิน และรายละเอียดโพสต์อ่านข้อมูลใหม่เองเมื่อผลโพสต์เข้า (หน้าแรกของเว็บไม่เปลี่ยน) ข้อความใหม่มีครบห้าภาษาที่เลือกได้บน Production
- **build:** จาก main `5457045a5bc57dfcbb772bc4c291484aca069aa5` (Merge PR #549) ซึ่งต่างจาก `9d455921` ที่ Production API รันเฉพาะเอกสาร ด้วย `flutter build web --release --no-pub --dart-define-from-file=<root>/apps/mobile/production.local.json --dart-define=SENTRY_DSN=` (ไม่มี `POSTDEE_STAGING_BUILD`) `main.dart.js` อ้าง `postdee-api.onrender.com` เท่านั้น ไม่มีที่อยู่ Staging และไม่มีข้อความ `STAGING` แล้วเพิ่มไฟล์ `_headers` ชุดเดิม
- **อัปโหลด:** Cloudflare Pages `postdee-web` deployment `3e3997dd` ด้วย wrangler `pages deploy --branch main --commit-hash 5457045a…`; จุดย้อนกลับคือ deployment `01f77022` (build จาก `fdfb9b71`, `main.dart.js` ขึ้นต้น `e4043a3d`)
- **ตรวจหลังอัปโหลด:** `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `b171cc248c9462f3` ตรงกับที่ build ทั้ง `/` และ `main.dart.js` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `/` มี `x-frame-options: DENY`; ในเบราว์เซอร์ หน้าแรกแสดงตัวเลือกห้าภาษา (ไม่มีสเปนและโปรตุเกส) และ `/app/` แสดงหน้าเข้าสู่ระบบไม่มีแถบ STAGING ไม่มี error ใน console
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ล็อกอินด้วยบัญชีจริงบนเว็บ จึงยังไม่ได้ลองการยืนยันตัวตนก่อนลบบัญชีด้วยบัญชีจริง (เป็นของเจ้าของ) ไม่แตะ Firebase, R2, DNS หรือการตั้งค่า Cloudflare

## อัปเดต Production API เป็น main `9d455921` (ตรวจก่อนเปิดใช้จริงกลุ่ม B: โพสต์ของแพ็กเกจฟรีไม่ค้าง "กำลังส่ง" หรือถูกตัดสินว่าไม่สำเร็จผิด ๆ) — 8 ธันวาคม 2026

- **การอนุมัติ:** หลังขึ้น Staging ผมถามเจ้าของว่าจะเอาการแก้ฝั่งเซิร์ฟเวอร์ของกลุ่ม B ขึ้นเซิร์ฟเวอร์จริงไหม เจ้าของตอบ "ขึ้นได้เลย" อนุมัติเฉพาะ Production API ไม่รวมเว็บไซต์ `postdee.app`
- **สิ่งที่เปลี่ยน (PR #547):** โพสต์ของแพ็กเกจฟรีที่ส่งผ่าน PostPeer บันทึกเลขโพสต์ของ PostPeer ก่อนรอผล ถ้ารอครบประมาณ 2 นาทีแล้วยังไม่จบ จะเช็กผลต่อเบื้องหลังด้วยการอ่านอย่างเดียวได้ถึง 24 ชั่วโมง ครบแล้วยังไม่รู้ผลจะจบเป็น "ยังยืนยันผลไม่ได้" และไม่คืนเครดิต โพสต์ฟรีที่ค้าง `PUBLISHING` เกิน 15 นาที (เช่นเพราะเซิร์ฟเวอร์รีสตาร์ท) จะถูกปิดงาน ส่วนโพสต์ที่ค้างตั้งแต่ 24 ชั่วโมงขึ้นไปจบเงียบโดยไม่ส่งแจ้งเตือน `502`/`504` ตอนสร้างโพสต์ถือว่ายังไม่รู้ผล แจ้งเตือน "ยังยืนยันผลโพสต์ไม่ได้" ครบเจ็ดภาษา รายละเอียดอยู่ใน `docs/STAGING.md` (บันทึกกลุ่ม B) และ `docs/history/API-history.md`
- **ตรวจก่อน deploy:** Live อยู่ที่ `dee928d6` (`dep-dcbgah3l550s73chcjcg`) ใช้เป็นจุดย้อนกลับ ระหว่าง `dee928d6` กับ `9d455921` ไม่มี migration ใหม่ ไม่มีการเปลี่ยน `env.ts` หรือ `render.yaml` จึงไม่ต้องเพิ่ม environment variable `git ls-remote` ยืนยันว่า `9d455921` เป็นปลาย `main` หลักฐานตรวจครบทุกขั้นของ `ci.yml` ในเครื่องอยู่ในคอมเมนต์ของ PR #547 (head `b615c8b0` ซึ่งโค้ดตรงกับ `9d455921`) และ Staging รันรุ่นเดียวกันอยู่แล้วตั้งแต่ 03:11 น. ตอนกด deploy PR บันทึก Staging (`docs/STAGING.md`) ยังรอผลตรวจในเครื่องอยู่ (เป็นเอกสาร ไม่เปลี่ยนโค้ด)
- **deploy:** [`dep-dcbh8hrm8hqs739ju0vg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcbh8hrm8hqs739ju0vg) จาก main `9d4559211a22a6526eee8caa8bed26bd0f1f3bb6` (Merge PR #547) ด้วย `trigger_deploy` Live 8 ธ.ค. 03:18:51 น. (7 ธ.ค. 20:18:51 UTC); จุดย้อนกลับ `dep-dcbgah3l550s73chcjcg` (`dee928d6`)
- **ตรวจหลัง deploy:** log "62 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, "Free plan publisher: postpeer", `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` `resolved` 2 เท่ากับตำแหน่ง `cf-connecting-ip` 2; ไม่มี log ระดับ warn หรือ error ตั้งแต่เริ่ม deploy; `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`) ทั้งตอนเริ่มและอีกสองนาทีต่อมา; `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401; `/ai-edits/prepare` ได้ 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` ได้ 200 HTML; ไม่มี log "Interrupted publishes ended as unconfirmed" หรือ `PUBLISH_RECONCILIATION_REQUIRED` จนถึง 20:21 UTC แปลว่าไม่มีโพสต์ฟรีที่ค้างอยู่ให้ปิดงาน และไม่มีลูกค้าได้รับแจ้งเตือนเรื่องโพสต์เก่า (นับจากฐานข้อมูลโดยตรงไม่ได้ เพราะการอ่านฐานข้อมูล Production ผ่านเครื่องมือถูกปฏิเสธ)
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** เว็บไซต์ `postdee.app` ยังเป็น build จาก `fdfb9b71` (ยังไม่มีการยืนยันตัวตนก่อนลบบัญชีบนเว็บ) จนกว่าเจ้าของจะอนุมัติแยก ยังไม่มีโพสต์ฟรีจริงที่ใช้เวลาเกิน 2 นาทีผ่านระบบใหม่ (ทดสอบด้วย mock เท่านั้น) ไม่แตะ environment, Firebase, RevenueCat หรือ Google Play แอปส่วนของกลุ่ม B (สถานะอัปเดตเอง บันทึกร่าง ยืนยันตัวตนก่อนลบบัญชี) จะไปกับแอปรุ่นรวมที่ยังไม่ได้สร้าง

## เปิดรายงานข้อผิดพลาดของ Production API และเรื่องที่เจ้าของตอบจากการตรวจก่อนเปิดใช้จริง — 8 ธันวาคม 2026

- **ที่มา:** รายงานตรวจก่อนเปิดใช้จริง (8 ธ.ค.) ข้อ A11: Production ไม่ส่งข้อผิดพลาดเข้า Sentry เลยใน 90 วัน ทั้งที่สัญญาณสำคัญหลายอย่าง (เครดิตของระบบโพสต์ฟรีหมด คืนเครดิตไม่สำเร็จ การลบบัญชีที่ต้องตรวจ) ส่งไปที่นั่นเท่านั้น เจ้าของตอบรายการ "ส่วนที่คุณต้องทำหรือตัดสินเอง" ข้อ 1–6 ว่า "โอเคตามนั้นตกลงอนุมัติ" ซึ่งรวมข้อ 2 "ระบบเก็บ error บนเซิร์ฟเวอร์จริงยังปิดอยู่ ... การเปิดต้องเปลี่ยนค่าตั้งค่าของเซิร์ฟเวอร์จริง"
- **environment (`postdee-api`):** เพิ่ม `SENTRY_DSN` เป็น client key `Default` ของโปรเจกต์ Sentry `postdee-api` (ตัวเดียวกับ Staging เป็นคีย์ที่ส่งข้อผิดพลาดเข้าได้อย่างเดียว ไม่ได้เขียนค่าไว้ในเอกสาร) และ `SENTRY_ENVIRONMENT=production` ด้วย Render MCP `update_environment_variables` แบบ merge และ `deploy: false` (บันทึกอย่างเดียว ไม่แตะ key อื่น); ไม่ได้ตั้ง `SENTRY_SIGNALS_TOKEN` แท็บสัญญาณ Sentry ในหน้าแอดมินของ Production จึงยังว่าง
- **deploy:** [`dep-dcbgah3l550s73chcjcg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcbgah3l550s73chcjcg) จาก main `dee928d68dcdebc0d679f356b6a35c84fff0b5ae` (Merge PR #545) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote` ว่าเป็นปลาย `main` และต่างจาก `fdfb9b71` ที่ Live อยู่เฉพาะเอกสาร (ไม่มีไฟล์โค้ดเปลี่ยน) Live 8 ธ.ค. 02:14:51 น. (7 ธ.ค. 19:14:51 UTC); จุดย้อนกลับ `dep-dcbfq6mtlv9c73erk73g` (`fdfb9b71`); ถ้าจะปิดอีกครั้งให้ลบสองค่านี้แล้ว deploy ใหม่
- **ตรวจหลัง deploy:** log "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`; ไม่มี log ระดับ warn หรือ error ตั้งแต่เริ่ม deploy; `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`), `/posts` ไม่ล็อกอินได้ 401, `/terms` ยังเป็นฉบับ 1.1; ค่าใหม่ผ่านการตรวจตอนเริ่มระบบ (ถ้ามี `SENTRY_DSN` แต่ไม่มี `SENTRY_ENVIRONMENT` ระบบจะไม่ยอมเริ่ม); กฎแจ้งเตือนใน Sentry "PostDee API + Mobile — new and recurring errors" ไม่จำกัด environment จึงแจ้งเตือนข้อผิดพลาดของ Production ด้วย
- **ยังไม่พิสูจน์:** ยังไม่มีข้อผิดพลาดของ Production เข้ามาให้เห็นใน Sentry (ไม่ได้สร้างข้อผิดพลาดทดสอบ); แอปมือถือยังรายงานผ่าน Crashlytics เหมือนเดิม (Sentry ในแอปยังปิด)
- **คีย์ `REVENUECAT_REST_API_V1_KEY` (ข้อ 3 ของรายการเดียวกัน):** ไม่ได้เปิดหน้า Environment หรืออ่านค่า บันทึก "เปิด Production" วันที่ 24 พ.ย. ด้านล่างระบุว่าเจ้าของวางคีย์ลับ V1 ชื่อ "PostDee Production server" เอง ส่วนข้อความ "ไม่มี" ในรายการ environment ของหัวข้อเดียวกัน (สภาพก่อนเปิด) และบันทึกวันที่ 16 พ.ย. เก่ากว่านั้น การขาย Business บน Production ตั้งแต่ 1 ธ.ค. ต้องมีคีย์นี้ด้วย (`businessPlanOffered` ใน `billingRoutes.ts`)
- **ที่อยู่ในเอกสารกฎหมาย (ข้อ 6):** เจ้าของยืนยันที่อยู่คันนายาวที่ข้อกำหนดและนโยบายฉบับ 1.1 ใช้อยู่แล้ว ไม่ต้องแก้เอกสาร
- **ข้อความหน้าร้าน Google Play (ข้อ 4):** ร่างใหม่ภาษาไทย อังกฤษ และญี่ปุ่นอยู่ใน `docs/PLAY_STORE_LISTING.md` หัวข้อ 2 ยังไม่ได้ใส่ใน Play Console เพราะเบราว์เซอร์ทั้งสองยังไม่ได้ล็อกอิน Play Console
- **รุ่น 2017 (ข้อ 1):** เจ้าของถามว่าทำไมไม่รอแก้กลุ่ม B ให้เสร็จแล้วส่ง Google Play ครั้งเดียว จึงพักรุ่น 2017 ไว้ (ไม่อัปโหลด) และจะสร้างรุ่นใหม่ที่รวมงานกลุ่ม B แล้วส่งรุ่นนั้นแทน

## สร้างแอปรุ่น 2017 จาก main `5e5bd9dc` (โค้ดแอปเท่ากับ `fdfb9b71` ที่ Production API รัน) — 8 ธันวาคม 2026

- **ที่มา:** เจ้าของตอบคำถาม "ให้ผมเตรียมแอปรุ่น 2017 ส่ง Google Play หลังรุ่น 2016 ผ่านการตรวจไหมครับ?" ว่า "เตรียมเลย" รุ่นนี้พาส่วนในแอปของ PR #542 (ตรวจก่อนเปิดใช้จริงกลุ่ม A) ไปถึงผู้ทดสอบ
- **แอปรุ่น 2017:**
  - สร้างจาก main `5e5bd9dcd0a0e5e035a400191a3c03f6f62eeba1` (Merge PR #543) ใน worktree แยก `E:/PostDeeBuild/prod-2017` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2017` (รันผ่าน `powershell.exe -File` จาก Bash, TEMP/TMP บนไดรฟ์ E:) สร้าง 8 ธ.ค. ราว 02:02 น.
  - โค้ดแอปเท่ากับ main `fdfb9b71` ที่ Production API รันตั้งแต่ 8 ธ.ค. (`dep-dcbfq6mtlv9c73erk73g`); `5e5bd9dc` เพิ่มแต่เอกสาร สิ่งที่ต่างจากรุ่น 2016 (`3de805c9`) คือ PR #542 อย่างเดียว: ข้อความตอนเครดิตแคปชั่น AI ไม่พอที่ไม่พูดถึงการเติมเครดิต, คำแปลที่ขาดในภาษาเวียดนาม ฟิลิปปินส์ ญี่ปุ่น สเปน และโปรตุเกส, สรุปข้อกำหนดและนโยบายในแอปฉบับ 1.1, เอาปุ่มรูปโปรไฟล์ที่ใช้ไม่ได้ออก และเลขเวอร์ชัน 1.0.0
  - versionCode 2017 / versionName 1.0.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2016 (เทียบ merged manifest ทีละรายการ) ไม่มี `AD_ID`; `resources.txt` มี `com_crashlytics_RequireBuildId` ("reachable from keep xml file"); `libapp.so` มี `postdee-api.onrender.com` และไม่มีที่อยู่ API ของ Staging
  - SHA-256 `63754bb9262dc9a5dac8319f14c5dee116ff73eccbc8a5cffc2f925e291991ec` (180,730,706 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2017`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2017.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
  - ครั้งแรก (01:51 น.) หยุดกลางทาง: ใส่ `JAVA_TOOL_OPTIONS` เพื่อย้าย `java.io.tmpdir` แล้ว Java พิมพ์ "Picked up JAVA_TOOL_OPTIONS" ทาง stderr ซึ่ง Windows PowerShell 5.1 ที่ redirect ด้วย `*>>` ถือเป็น error และหยุดสคริปต์ (`$ErrorActionPreference = 'Stop'`) ไฟล์ AAB ที่ได้จากรอบนั้นถูกลบโดยไม่ใช้ รอบที่สองไม่ตั้ง `JAVA_TOOL_OPTIONS` และใช้ผลของ Gradle ที่ยังเป็นปัจจุบัน (`mapping.txt` เวลา 01:54 น. มาจากการรัน R8 เดียวกับที่อยู่ใน AAB)
- **Google Play:** ยังไม่ได้อัปโหลด เจ้าของให้ส่งหลังรุ่น 2016 ผ่านการตรวจ ตอนเขียนบันทึกนี้ Claude in Chrome ไม่ได้เชื่อมต่อ และเบราว์เซอร์ในแอปไม่ได้ล็อกอิน Play Console จึงยังตรวจสถานะรุ่น 2016 และคลังของ Play เองไม่ได้ เมื่อ 2016 ผ่านแล้ว ขั้นตอนคือแทร็กทดสอบแบบปิด Alpha สร้างรุ่นใหม่ ลาก `output/play-store/postdee-2017.aab` ไม่รวม 2016 ใส่บันทึกประจำรุ่น แล้วถามเจ้าของก่อนกดส่งตรวจ
- **ร่างบันทึกประจำรุ่น (ภาษาไทย ยังไม่ได้รับอนุมัติ):** "ข้อความตอนเครดิตแคปชั่น AI ไม่พอ บอกทางที่ทำต่อได้จริง" / "แปลข้อความที่ยังเป็นภาษาอังกฤษให้ครบในภาษาเวียดนาม ฟิลิปปินส์ และญี่ปุ่น" / "สรุปข้อกำหนดการใช้บริการและนโยบายความเป็นส่วนตัวในแอปเป็นฉบับ 1.1" / "หน้าแก้ไขโปรไฟล์ไม่มีปุ่มรูปที่ยังใช้ไม่ได้แล้ว" / "เลขเวอร์ชันแอปเป็น 1.0.0"
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้เปิดรุ่นนี้บนเครื่อง; ไม่ได้แตะ Firebase, environment, ราคา, ประเทศ, สินค้า หรือหน้าร้านค้า
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2017; อย่าตั้ง `JAVA_TOOL_OPTIONS` ตอนรันสคริปต์ build ใน Windows PowerShell

## อัปเดต Production API และเว็บไซต์ `postdee.app` เป็น main `fdfb9b71` (ตรวจก่อนเปิดใช้จริงกลุ่ม A: เว็บแพ็กเกจฟรี, ข้อกำหนดและนโยบาย 1.1, ช่วงผ่อนผันการต่ออายุของ Google Play) — 8 ธันวาคม 2026

- **ที่มา:** หลังขึ้น Staging งานแก้กลุ่ม A ข้อ 1–7 จากการตรวจก่อนเปิดใช้จริง (PR #542, `docs/STAGING.md` 8 ธ.ค.) เจ้าของตอบคำถาม "อนุมัติให้นำเซิร์ฟเวอร์และเว็บ postdee.app ขึ้น Production ไหมครับ?" ว่า "อนุมัติ ขึ้นเลย" ไม่รวมการสร้างแอปหรือส่ง Google Play
- **Production API:**
  - จุดย้อนกลับ: `dep-dcbapuutlv9c73f2lb00` (`0ddd740f`)
  - deploy [`dep-dcbfq6mtlv9c73erk73g`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcbfq6mtlv9c73erk73g) จาก main `fdfb9b71935c03b4f148c911b14bcbd1c33d16ad` (Merge PR #542) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 8 ธ.ค. 01:39:59 น. (7 ธ.ค. 18:39:59 UTC) commit ที่ Live ตรงกับที่อนุมัติ บริการยัง `not_suspended`, auto-deploy ปิด, 1 instance, แผน starter
  - โค้ด API ที่ต่างจาก `0ddd740f` มาจาก PR #542 อย่างเดียว: `BILLING_ISSUE` ที่มีช่วงผ่อนผันในอนาคตไม่ทำให้สิทธิ์แพ็กเกจหลุด (อ่านสถานะจาก RevenueCat ถ้ามี REST client ไม่เช่นนั้นยืดวันหมดอายุที่เก็บไว้ได้อย่างเดียว), หน้า `/terms` และ `/privacy` ฉบับ 1.1 และข้อความหน้า `/account-deletion`
  - migration: ไม่มี; environment: `render.yaml`, `env.ts` และ `docs/RENDER_ENVIRONMENT_KEYS.md` ไม่เปลี่ยน ไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ หลักฐานคือทุกขั้นของ `ci.yml` ในเครื่องบน head `11bec2c9` ของ PR #542 (มี main `01a6d8de`) ผ่านครบ (API 6,577 ข้อ, Flutter 9,747 ข้อ) ความเห็นใน PR #542; tree ของ `fdfb9b71` เท่ากับ `11bec2c9`
  - Staging รันโค้ดเดียวกันก่อน (`dep-dcbflmgn74is73bss740`, Live 01:30 น.)
- **ผลตรวจหลัง deploy:** log "62 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2; ไม่มี log ระดับ error หรือ warn ตั้งแต่เริ่ม deploy; `/health` 200 และ `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts`, `/publishing/readiness`, `/billing/subscription` และ `/captions/quota` ไม่ล็อกอินได้ 401; `POST /billing/revenuecat/webhooks` ไม่มีรหัสได้ 401; `POST /ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` 200 HTML; `/terms` และ `/privacy` แสดงวันที่ "8 ธันวาคม 2026" กับลิงก์ `postdee.link/account-deletion` และไม่มีลิงก์ลบบัญชีที่ `onrender.com` แล้ว
- **เว็บไซต์ Production:**
  - จุดย้อนกลับ: Cloudflare Pages `postdee-web` deployment `54e4d9dd` (`main.dart.js` `60b97d817c7e47e9…`, ชุดผสม `d9128a4e` + PR #483 + หน้าเข้าสู่ระบบ PR #479, #484, #489 จากบันทึกวันที่ 4 ธ.ค.)
  - เพราะ Production API ตาม `main` ทันแล้ว จึง build จาก main `fdfb9b71` ตามปกติ (ไม่ใช้ชุดผสมอีก) ใน worktree สะอาด `E:/PostDeeBuild/web-prod-fdfb9b71` แบบ detached ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD` (`flutter build web` ผ่าน 107.8 วินาที) ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` ไม่มีคำว่า STAGING ภาษาสเปนและโปรตุเกสยังเปิดเฉพาะโฮสต์ Staging (ตรวจจากชื่อโฮสต์ใน `index.html` และ `site/site.js`)
  - upload deployment `01f77022` (`01f77022-aaf2-44f3-bbbd-ebbeb2499823`) ราว 01:41 น. (18:41 UTC) พร้อม `_headers` ชุดเดิม ติดป้าย commit `fdfb9b71`
  - งานฝั่งแอปที่ขึ้นเว็บจริงพร้อมกันรอบนี้ (มีบน `main` และ API Production รองรับแล้ว): PR #542 (ข้อความแพ็กเกจฟรีบนหน้าแรกทุกภาษา, ข้อความในแอปแทน "เติมเครดิต", คำแปลที่ขาด, ปุ่มรูปโปรไฟล์ที่ใช้ไม่ได้ถูกเอาออก), #534 (เครดิตฟรีครั้งเดียว), #529, #518, #516/#528/#531/#532, #513, #498, #497, #499, #493, #490, #485 (ซ่อนบน Production), #470, #523, #526, #527 และ #511; งานหน้าเข้าสู่ระบบ (#479, #484, #489) และภาษาญี่ปุ่น (#483) ที่เว็บมีอยู่แล้วยังอยู่ครบ
- **ผลตรวจเว็บ:** `main.dart.js` ที่ `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` และ `01f77022.postdee-web.pages.dev` SHA-256 `e4043a3da9e05ecf…` เท่ากับที่ build (เดิม `60b97d817c7e47e9…`) `site/copy.js` ตรงกับที่ build ทั้งสามโฮสต์; `/` และ `main.dart.js` ของทั้งสามโฮสต์มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`, `x-content-type-options: nosniff` และ `referrer-policy: strict-origin-when-cross-origin`; `/tokushoho` 200; ในเบราว์เซอร์ที่ `postdee.app` (กว้าง 846) ไม่มี error ใน console: หน้าแรกเมนูภาษามีไทย อังกฤษ เวียดนาม ฟิลิปปินส์ ญี่ปุ่น (ไม่มีสเปนกับโปรตุเกส) ส่วนแพ็กเกจแสดง Basic "ฟรี 5 โพสต์ + 5 แคปชั่น AI ใช้ได้ 30 วันหลังยืนยันเบอร์", "TikTok และ YouTube Shorts", "ยังไม่มีการตั้งเวลา" คำถาม "ใช้ฟรีได้จริงไหม" ตอบเรื่องรับได้ครั้งเดียวต่อเบอร์; `/#/calendar` ย้ายไป `/app/` และแสดงหน้าเข้าสู่ระบบ (แถบ "กลับหน้าแรก" กับเมนูภาษา โลโก้ห้าช่องทาง บรรทัดช่วยเหลือ) แท็บเขียนว่า "เข้าสู่ระบบ | PostDee" ไม่มีแถบ STAGING
- **ผลที่ลูกค้าเห็น:** หน้าแรกของ `postdee.app` บอกแพ็กเกจฟรีตรงกับของจริงแล้ว; ข้อกำหนดและนโยบายฉบับ 1.1 แสดงที่ `postdee.link/terms` และ `postdee.link/privacy` (ตรวจแล้ว 200 และมีวันที่ใหม่) (แอปที่ติดตั้งอยู่ยังแสดงสรุปฉบับเดิมจนกว่าจะได้แอปรุ่นถัดจาก 2016); สมาชิกที่ Google ตัดเงินไม่ผ่านยังใช้แพ็กเกจได้จนจบช่วงผ่อนผันของ Google; สมาชิกที่เข้าเว็บด้วยบัญชีจริงจะเห็นงานแอปข้างบนที่เว็บยังไม่เคยมี
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้สร้างแอปหรือส่ง Google Play (ข้อความในแอปและเลขเวอร์ชัน 1.0.0 จะไปกับรุ่นถัดจาก 2016 ต้องถามเจ้าของก่อน); ไม่ได้แตะ environment, Firebase, R2 CORS, DNS, การตั้งค่าโซน Cloudflare, ราคา, ประเทศ หรือสินค้า; ยังไม่เคยมีเหตุการณ์ช่วงผ่อนผันจริงจาก Google Play (ทดสอบด้วยเทสต์อัตโนมัติ) และยังไม่มีเวลาเผื่อสำหรับการต่ออายุที่มาช้ากว่ารอบบิลไม่กี่นาที; ยังไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บรุ่นนี้ ไม่ได้เปิดในเบราว์เซอร์ของโทรศัพท์จริง; ข้อกำหนดและนโยบายฉบับ 1.1 ยังไม่ผ่านทนาย คำแปลยังไม่ผ่านเจ้าของภาษา
- **ย้อนกลับ:** เซิร์ฟเวอร์ใช้ Rollback ไปที่ `dep-dcbapuutlv9c73f2lb00` (ไม่มี migration ให้ค้าง) เว็บใช้ rollback ใน Cloudflare Pages `postdee-web` ไปยัง deployment `54e4d9dd`
- **อัปโหลดเว็บจริงครั้งถัดไป:** build จาก `main` ได้ตามปกติตราบใดที่ Production API รัน `main` เดียวกัน ถ้า `main` มีโค้ดแอปที่ต้องใช้ API ใหม่กว่าที่ Production รัน ให้ใช้วิธีชุดผสมในทักษะ `postdee-web-deploy`

## สร้างแอปรุ่น 2016 ใหม่จาก main `3de805c9` (แก้การแบ่งคลิปแบบเลือกจุดเองของคลิปที่มี B-frame) — 7 ธันวาคม 2026

- **ที่มา:** รุ่น 2016 เดิม (main `0ddd740f`, บันทึกด้านล่าง) ยังไม่ได้อัปโหลดเข้า Google Play เมื่อ PR #511 รวมเข้า main (`3de805c9`) เจ้าของสั่ง "โอเคเริ่มทำเป็น2016ให้เลย" ให้รุ่น 2016 มีการแก้นี้ด้วย; เบราว์เซอร์ในแอปไม่ได้ล็อกอิน Play Console จึงตรวจคลังของ Play เองไม่ได้ ใช้บันทึกนี้และคำสั่งเจ้าของเป็นหลักฐานว่า 2016 ยังไม่เคยอัปโหลด (ถ้า Play แจ้งว่าเลข 2016 ถูกใช้แล้ว ให้สร้าง 2017 จาก commit เดียวกัน)
- **แอปรุ่น 2016 (ใหม่):**
  - สร้างจาก main `3de805c9` (Merge PR #511) ใน worktree แยก `E:/PostDeeBuild/prod-2016b` แบบ detached ด้วยขั้นตอนเดียวกับ `tool/postdee-production.ps1 -Command build-appbundle --build-number=2016` รันจาก Bash (ตรวจค่า define ชุดเดียวกัน, `--obfuscate`, `--split-debug-info=build/symbols/android`, TEMP/TMP และ `java.io.tmpdir` บนไดรฟ์ E:) สร้าง 7 ธ.ค. ราว 22:05 น. ใช้เวลา 226 วินาที
  - โค้ดแอปต่างจากรุ่น 2016 เดิมแค่ PR #511 (`fast_clip_segmenter.dart`, `clip_segmenter.dart`); ฝั่ง API ไม่เปลี่ยนตั้งแต่ `0ddd740f` จึงเข้ากับ Production API ที่รันอยู่
  - versionCode 2016 / versionName 0.1.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2016 เดิม ไม่มี `AD_ID`
  - SHA-256 `88f57c20a76da411a39ab4dbc902d8dc0479c4c4f67f44aeaeced7459d684c28` (180,709,196 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2016`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2016.aab`
  - รุ่น 2016 เดิม (`aa6d3e39…f85a9`) ย้ายไปเก็บที่ `E:/PostDeeBuild/aab-prod-2016-0ddd740f-replaced` พร้อมสำเนาลากเดิม ห้ามอัปโหลดไฟล์นั้น
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ
- **ผลที่ลูกค้าเห็น (หลังรุ่นนี้ขึ้น Play):** การแบ่งคลิปที่ผู้ขายเลือกจุดตัดเองของคลิปที่ export จากแอปตัดต่อ (มี B-frame) ใช้ชิปวิดีโอได้ครบทุกท่อน ไม่ถอยไปใช้ FFmpeg ทั้งชุด; บนมือถือจริงใน Test Lab เร็วขึ้น 6–16 วินาทีต่อคลิป 60 วินาที (realme C53 เท่าเดิม) ตาม `docs/DEVICE_BENCHMARK.md`
- **Google Play:** ส่งตรวจแล้ว 7 ธ.ค. ราว 23:55 น. ในแทร็กทดสอบแบบปิด Alpha (`releases/11`) หลังเจ้าของสั่ง "ส่งเลย": เบราว์เซอร์ในแอปล็อกอิน Play Console แล้ว ตรวจคลังก่อนว่ายังไม่มี 2016 (ล่าสุด 2015), เจ้าของลากไฟล์ `output/play-store/postdee-2016.aab` เอง, ชื่อรุ่น `2016 (0.1.0)` ที่ Play ตั้งให้, ไม่รวม 2015, เปิดตัว 100%, บันทึกประจำรุ่นภาษาไทย (`th`) 6 บรรทัดตามที่เจ้าของอนุมัติ, หน้าตรวจไม่มีคำเตือน รองรับโทรศัพท์ 12,705 รุ่น ไม่มีรุ่นที่หลุด; สถานะ "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (Play ตรวจด่วนก่อนไม่เกิน 15 นาทีแล้วส่งตรวจเนื้อหาเอง)
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ผ่านการตรวจของ Google; ยังไม่ได้เปิดรุ่นนี้บนเครื่อง (POCO ไม่ได้ต่อ)
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2016

## อัปเดต Production API เป็น main `0ddd740f` (เครดิตฟรีครั้งเดียวของแพ็กเกจฟรี และงานที่รวมหลัง `144c9eb9`) และสร้างแอปรุ่น 2016 — 7 ธันวาคม 2026

- **ที่มา:** หลังขึ้น Staging ระบบเครดิตฟรีของแพ็กเกจฟรี (PR #534: ยืนยันเบอร์แล้วได้ 5 เครดิตโพสต์และ 5 เครดิตแคปชั่น AI ครั้งเดียว ใช้ได้ 30 วัน หนึ่งเบอร์รับได้ครั้งเดียว แทนเดือนละ 3 โพสต์; `docs/STAGING.md` 7 ธ.ค.) เจ้าของตอบคำถาม "ให้ผมขึ้น Production และ build แอปส่ง Google Play เลยไหมครับ?" ว่า "ขึ้นเลย" แล้วเมื่อถามต่อว่าจะมีงานอื่นบน `main` ติดไปด้วย (ชื่อช่องทางในแจ้งเตือนโพสต์ไม่สำเร็จ อีโมจิแทนสติกเกอร์ในแอปรุ่นเก่า ปุ่มแจ้งเตือนความจุในหน้าแอดมิน และงานแอปที่ลง Staging แล้ว) ก็เลือก "ขึ้นทั้งหมด"; อีกแชทหนึ่ง ("AI caption generation slowness") ได้คำตอบ "ใช่ ตรวจแล้วขึ้นเลย" จากเจ้าของ (ราว 12:50 UTC) สำหรับ main เดียวกันพร้อม PR #529 แชทนั้นไม่ได้สั่ง deploy เอง ตรวจซ้ำแบบอ่านอย่างเดียวและส่งผลมารวมไว้ที่นี่
- **Production API:**
  - จุดย้อนกลับ: `dep-dcafo159el5s7398ucj0` (`144c9eb9`)
  - deploy [`dep-dcbapuutlv9c73f2lb00`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcbapuutlv9c73f2lb00) จาก main `0ddd740f2582fd744a41ba99f0d177555f91b9b5` (Merge PR #538) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 7 ธ.ค. 19:58:37 น. (12:58:37 UTC) commit ที่ Live ตรงกับที่อนุมัติ บริการยัง `not_suspended`, auto-deploy ปิด, 1 instance, แผน starter
  - โค้ด API ที่ต่างจาก `144c9eb9` มาจาก PR #521 (แจ้งเตือนผลโพสต์บอกชื่อช่องทางที่ส่งไม่สำเร็จ), #524 (บันทึกสิ่งที่ผู้ให้บริการเชื่อมต่อตอบไว้ใน trace), #530 (เพดานช่องแคปชั่น AI 16 → 64 แต่ Production 512 MB ยังได้ 3 ช่อง), #534 (เครดิตฟรีครั้งเดียว), #536 (เทสต์อย่างเดียว) และ #529 (โหมดแจ้งเตือนความจุ อีโมจิแทนสติกเกอร์และรูปในแชทสำหรับแอปรุ่นเก่า)
  - migration: 2 รายการใหม่ `20261207100000_free_welcome_grant` (ตารางใหม่ `FreeWelcomeGrant`) และ `20261207110000_admin_capacity_alert_push_row` (ขยายเงื่อนไข id ของ `AdminCapacitySetting` ไม่แก้ข้อมูล) เป็นแบบเพิ่มอย่างเดียวจึงไม่ได้ export ฐานข้อมูล
  - environment: `render.yaml` ไม่เปลี่ยน; `env.ts` เปลี่ยนแค่เพดาน `AI_CAPTION_MAX_CONCURRENT` (Production ไม่ได้ตั้ง) และ `docs/RENDER_ENVIRONMENT_KEYS.md` เพิ่มหมายเหตุว่า `REVENUECAT_WEBHOOK_AUTH_TOKEN` เป็นกุญแจของรหัสเบอร์ด้วย ไม่มี key ใหม่ ไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ หลักฐานคือ 19 ขั้นของ `ci.yml` ในเครื่องบน head `a880df1d` ของ PR #538 (มี main `70cbd3fa`) ผ่านครบ (API 6,548 ข้อ, Flutter ทั้งชุด) ความเห็นใน PR #538; tree ของ `0ddd740f` เท่ากับ `a880df1d`
  - Staging รันโค้ดเดียวกันก่อน: `1cc1730a` ต่างจาก `0ddd740f` เฉพาะ `docs/STAGING.md`
- **ผลตรวจหลัง deploy:** log "62 migrations found", "Applying migration `20261207100000_free_welcome_grant`", "Applying migration `20261207110000_admin_capacity_alert_push_row`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2; `/health` 200 และ `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts`, `/publishing/readiness`, `/billing/subscription`, `/captions/quota` และ `POST /admin/api/capacity/alert-push` ไม่ล็อกอินได้ 401; `/ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` 200 HTML; `/terms` และ `/privacy` มีข้อความเครดิตฟรี 30 วันครั้งเดียว; `/admin/assets/admin-capacity.js` มี "alert-push"; ไม่มี log ระดับ error หรือ warn ถึง 12:59 UTC
- **ตรวจกับ PostgreSQL จริง (หลัง deploy):** ฐานข้อมูลทดสอบในเครื่อง (PostgreSQL 18, พอร์ต 55491) ที่รัน migration ครบ 62 รายการตรงกับ `schema.prisma` (`prisma migrate diff` ว่าง) และ store ของ `FreeWelcomeGrant` ผ่านเทสต์ชั่วคราว 2 ข้อ: รับครั้งเดียวต่อบัญชีและต่อเบอร์, ลบบัญชีแล้วแถวยังอยู่โดย `userId` เป็น null และบัญชีใหม่เบอร์เดิมได้ `PHONE_ALREADY_USED`, รับพร้อมกันหลายคำขอได้แถวเดียว; ลบเทสต์และข้อมูลทดสอบแล้ว ไม่ได้ commit
- **แอปรุ่น 2016:**
  - สร้างจาก main `0ddd740f` (commit เดียวกับ Production API) ใน worktree แยก `E:/PostDeeBuild/prod-2016` แบบ detached (`.tools` เป็น junction ไปยัง SDK ของ root checkout) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2016` (obfuscate + แยก symbols) จาก Bash โดยย้าย TEMP/TMP และ `java.io.tmpdir` ไปไดรฟ์ E: สร้าง 7 ธ.ค. 20:00–20:05 น.
  - versionCode 2016 / versionName 0.1.0, minSdk 24, targetSdk 36 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2015 ไม่มี `AD_ID` ไฟล์ resources ยังมี `com_crashlytics_RequireBuildId` ("reachable from keep xml file")
  - SHA-256 `aa6d3e399bc1afdbb228c0ee3bb74305ec234cc7185aedb6a584ed7da54f85a9` (180,694,937 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2016`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2016.aab`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ; ลิงก์ `.tools` ยังอยู่ (ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์)
  - สิ่งที่เพิ่มจากรุ่น 2015: PR #534 (เครดิตฟรีครั้งเดียว), #516/#528/#531/#532 (หน้าสร้างโพสต์เลือกช่องทางก่อน), #518 (ผลโพสต์เด้งด้านบน), #513 (แนะนำให้สร้างช่อง YouTube ก่อนเชื่อมต่อ), #523 (ไม่ให้คำสุดท้ายตกบรรทัดเดี่ยว), #526, #527 และฝั่งแอปของ #529 (แตะแจ้งเตือนความจุแล้วเปิดหน้าแอดมิน)
  - Google Play: ยังไม่ได้อัปโหลดตอนเขียนบันทึกนี้ เพราะ Claude in Chrome ไม่ได้เชื่อมต่อ ส่งขั้นตอนให้เจ้าของลากไฟล์และส่งตรวจในแทร็กทดสอบแบบปิด Alpha เอง
- **ผลที่ลูกค้าเห็น:** สมาชิกฟรีที่ยืนยันเบอร์แล้วได้ 5 เครดิตโพสต์และ 5 เครดิตแคปชั่น AI ครั้งเดียว นับ 30 วันจากครั้งแรกที่เปิดแอปหลังการอัปเดตนี้ ไม่มีเติมรายเดือนอีก หนึ่งเบอร์รับได้ครั้งเดียว; แอปใน Play ที่ติดตั้งอยู่ (ถึงรุ่น 2015) ยังเขียนว่า "เดือนละ" แต่ตัวเลขที่เห็นมาจากเซิร์ฟเวอร์ (5 ระหว่างเครดิตยังใช้ได้ 0 หลังหมด) ส่วนแคปชั่น AI ของสมาชิกฟรีทำมาสำหรับรุ่น 2016 ขึ้นไป ยังไม่ได้ลองว่ารุ่นเก่าใช้ได้แค่ไหน; แจ้งเตือนโพสต์ไม่สำเร็จบอกชื่อช่องทาง; สติกเกอร์หรือรูปในแชททีมงานขึ้นเป็นอีโมจิในแอปรุ่นเก่า
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองบัญชีที่ยืนยันเบอร์จริงบน Production หรือบนเครื่อง (รับเครดิต โพสต์ครบ 5 แคปชั่น AI ลบบัญชีแล้วสมัครใหม่); ยังไม่ได้ลองปุ่มโหมดแจ้งเตือนความจุในหน้าแอดมินแบบล็อกอิน การแจ้งเตือนความจุจริงบนมือถือ หรืออีโมจิแทนในแอปรุ่นเก่า; ยังไม่ได้เปิดรุ่น 2016 บนเครื่อง ไม่ได้แตะ Firebase, environment, ราคา, ประเทศ, สินค้า, หน้าร้านค้า หรือเว็บไซต์
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2016; ถ้าเปลี่ยน `REVENUECAT_WEBHOOK_AUTH_TOKEN` ทุกเบอร์จะรับเครดิตฟรีได้อีกหนึ่งครั้ง; ย้อนเซิร์ฟเวอร์ได้ด้วย Rollback ไปที่ `dep-dcafo159el5s7398ucj0` (migration ใหม่ทั้งสองเข้ากับโค้ดเดิมได้ ตาราง `FreeWelcomeGrant` จะค้างไว้เฉย ๆ) แต่สมาชิกฟรีจะกลับไปได้เดือนละ 3 โพสต์

## อัปเดต Production API เป็น main `144c9eb9` (แพ็กเกจเสียเงินได้เครดิตคืนเมื่อแพลตฟอร์มแจ้งว่าโพสต์ไม่สำเร็จ) — 6 ธันวาคม 2026

- **ที่มา:** หลังแก้แพ็กเกจฟรี (รายการด้านล่าง) เจ้าของถามว่าแพ็กเกจที่ลูกค้าสมัครแล้วจะคืนเครดิตไหมถ้าโพสต์ไม่สำเร็จ แล้วตอบ "แก้เลย" ให้คืนเมื่อแพลตฟอร์มแจ้งว่าไม่สำเร็จ (PR #517, ขึ้น Staging แล้ว `docs/STAGING.md` 6 ธ.ค.) จากนั้นตอบคำถาม "ให้ขึ้น Production เลยไหมครับ?" ว่า "ขึ้นเลย"
- **Production API:**
  - จุดย้อนกลับ: `dep-dcael4uk1f9s739ojd50` (`fff7b78a`)
  - deploy [`dep-dcafo159el5s7398ucj0`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcafo159el5s7398ucj0) จาก main `144c9eb938c1a86a3f44539f3d12b8e5b521c749` (Merge PR #517) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 6 ธ.ค. 13:10:48 น. (06:10:48 UTC) commit ที่ Live ตรงกับที่อนุมัติ
  - โค้ด API ที่ต่างจาก `fff7b78a` มีเฉพาะ PR #517 (`postProxyPublishing.ts` และ `tikTokPublishing.ts` กับเทสต์) ส่วน PR #518 (ผลโพสต์เด้งด้านบนในแอป) และ #514/#515 ที่อยู่ระหว่างทางเป็นงานแอปและเอกสาร
  - migration: ไม่มีใหม่ ("No pending migrations to apply.", 60 migrations) จึงไม่ได้ export ฐานข้อมูล
  - environment: `apps/api/src/config/env.ts`, `render.yaml` และ `docs/RENDER_ENVIRONMENT_KEYS.md` ไม่ต่างจาก `fff7b78a` ไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ (run [47614701952](https://github.com/NOI56/PostDeeMobile/actions/runs/47614701952) `startup_failure` ไม่มี job) หลักฐานคือ 15 ขั้นของ Backend API ในเครื่องบน head `cab71e6b` ของ PR #517 (มี main `7d91b550`) ผ่านครบ เทสต์ 6,446 ข้อ audit ผ่าน; PR แก้เฉพาะ `apps/api/` และเอกสาร merge เป็น `144c9eb9` ด้วย `--match-head-commit` ไม่มีไฟล์ต่างจาก head ที่ตรวจ
  - Staging รัน commit เดียวกันก่อน: `dep-dcaflth7lnhs73bce4e0` Live 13:06:14 น. (06:06:14 UTC) ตรวจผ่านครบ
- **ผลตรวจหลัง deploy:** log "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2; `/health` 200 และ `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401; `/ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` 200 HTML; ไม่มี log ระดับ error หรือ warn ถึง 06:11:46 UTC; ระหว่างสลับรุ่น `/health` ที่เรียกทุกราว 6 วินาทีตอบ 200 ตลอด
- **ผลที่ลูกค้าเห็น:** แพ็กเกจเสียเงิน ถ้าแพลตฟอร์มรับโพสต์แล้วแจ้งว่าไม่สำเร็จ ช่องทางนั้นได้เครดิตคืนและหน้าโพสต์ขึ้น "คืนเครดิตโพสต์ของช่องทางนี้แล้ว" ไม่คืนเมื่อแพลตฟอร์มแจ้งว่าโพสต์ถูกลบ หรือรอ 72 ชั่วโมงแล้วยังไม่รู้ผล โพสต์ที่ช่องทางหนึ่งล้มเหลวแล้วได้เครดิตคืน ขณะที่ช่องทางอื่นยังรอ ยกเลิกได้ โพสต์ที่ล้มเหลวก่อนการอัปเดตนี้ไม่ได้คืนย้อนหลัง
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองโพสต์จริงที่แพลตฟอร์มปฏิเสธแล้วดูเครดิตกลับ (มีแต่เทสต์อัตโนมัติ) ไม่ได้ build แอป ไม่ได้แตะ Google Play, Firebase, environment, ฐานข้อมูล หรือเว็บไซต์

## อัปเดต Production API เป็น main `fff7b78a` (คืนเครดิตโพสต์ของช่องทางที่โพสต์ไม่สำเร็จ ในแพ็กเกจฟรี) — 6 ธันวาคม 2026

- **ที่มา:** เจ้าของแจ้งว่าแพ็กเกจฟรีโดนหักเครดิตทั้งที่โพสต์ไม่สำเร็จ (โพสต์ "test" เมื่อ 5 ธ.ค.: TikTok ขึ้น YouTube ไม่ผ่าน ถูกหัก 2 เครดิต) แก้ใน PR #512 และขึ้น Staging แล้ว (`docs/STAGING.md`, 6 ธ.ค.) จากนั้นเจ้าของตอบคำถาม "ให้ขึ้น Production เลยไหมครับ?" ว่า "ขึ้นเลย"
- **Production API:**
  - จุดย้อนกลับ: `dep-dc9f9j61egvs738todk0` (`e725e2ea`)
  - deploy [`dep-dcael4uk1f9s739ojd50`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dcael4uk1f9s739ojd50) จาก main `fff7b78aff0892d49063dc7dfc336a911e8391ad` (Merge PR #512) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 6 ธ.ค. 11:56:32 น. (04:56:32 UTC) commit ที่ Live ตรงกับที่อนุมัติ
  - โค้ด API ที่ต่างจาก `e725e2ea` มีเฉพาะ PR #512 (`apps/api/src/workers/` สามไฟล์ `postStore.ts`, `platformDailyPostLimits.ts` แก้แค่คอมเมนต์ และ `sentryMonitoring.ts` เพิ่มชื่อ `publishing.refund`) ส่วน PR #508–#510 ที่อยู่ระหว่างทางเป็นเอกสารและเทสต์ของแอป
  - migration: ไม่มีใหม่ ("No pending migrations to apply.", 60 migrations) จึงไม่ได้ export ฐานข้อมูล
  - environment: `apps/api/src/config/env.ts`, `render.yaml` และ `docs/RENDER_ENVIRONMENT_KEYS.md` ไม่ต่างจาก `e725e2ea` ไม่มี environment variable ใหม่ และไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ (run [47608952860](https://github.com/NOI56/PostDeeMobile/actions/runs/47608952860) `startup_failure` ไม่มี job) หลักฐานคือ 15 ขั้นของ Backend API ในเครื่องบน head `45e08d0d` ของ PR #512 (มี main `107ee4db`) ผ่านครบ เทสต์ 6,445 ข้อ audit ผ่าน; PR แก้เฉพาะ `apps/api/` และเอกสาร งาน Flutter Mobile จึงไม่รันตามที่ออกแบบไว้ merge เป็น `fff7b78a` ด้วย `--match-head-commit` และไม่มีไฟล์ต่างจาก head ที่ตรวจ
  - Staging รัน commit เดียวกันก่อน: `dep-dcaeeq8u01pc73crto5g` Live 11:42:46 น. (04:42:46 UTC) ตรวจผ่านครบ
- **ผลตรวจหลัง deploy:** log "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2; `/health` 200 และ `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401; `/ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` 200 HTML; ไม่มี log ระดับ error หรือ warn ถึง 04:57:38 UTC; ระหว่างสลับรุ่น `/health` ที่เรียกทุกราว 6 วินาทีตอบ 200 ตลอด
- **ผลที่ลูกค้าเห็น:** โพสต์แพ็กเกจฟรีที่ช่องทางใดล้มเหลวแน่นอนจะได้เครดิตของช่องทางนั้นคืน และหน้าโพสต์ขึ้น "คืนเครดิตโพสต์ของช่องทางนี้แล้ว" (แอปรุ่นที่ติดตั้งอยู่มีข้อความนี้แล้ว) กรณีไม่รู้ผล เช่นหมดเวลารอ ยังไม่คืน โพสต์ที่ล้มเหลวก่อนการอัปเดตนี้ไม่ได้คืนย้อนหลัง
- **ไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองโพสต์ที่ล้มเหลวจริงแล้วดูเครดิตกลับ (มีแต่เทสต์อัตโนมัติ 12 กรณี) ไม่ได้ build แอป ไม่ได้แตะ Google Play, Firebase, environment, ฐานข้อมูล หรือเว็บไซต์ แพ็กเกจเสียเงิน (PostProxy) ยังใช้กฎเดิม: ความล้มเหลวที่แพลตฟอร์มแจ้งหลังรับโพสต์ไปแล้วไม่คืนเครดิต ยกเว้นโควตา YouTube

## แอปรุ่น 2015 (สติกเกอร์และรูปในแชททีมงาน แคปชั่น AI ชุดคลิป ตัวตัดต่อ) ส่งให้ Google ตรวจบนแทร็ก Alpha — 5 ธันวาคม 2026

- **ที่มา:** หลัง Production API ขึ้น `e725e2ea` เจ้าของสั่ง "ถ้างั้นก็สร้างตัว2015เลย" จากนั้นลากไฟล์เข้า Play Console เองและตอบ "โอเค ตอนนี้อัปโหลดเสร็จแล้ว" แล้วตอบคำถาม "ให้ผมส่งรุ่น 2015 ให้ Google ตรวจเลยไหมครับ" ว่า "ส่งเลย"
- **Build:** worktree `E:/PostDeeBuild/prod-2015` แบบ detached ที่ main `20c6baafbd54dbe932a65e60829ab088428abc1a` (Merge PR #508) เป็น `main` ตรง ๆ ไม่ใช่ชุดผสม; ต่างจาก commit ที่ Production API รัน (`e725e2ea`) เฉพาะ `docs/PRODUCTION.md`
  - `tool/postdee-production.ps1 -Command build-appbundle --build-number=2015` (obfuscate + แยก symbols) สร้าง 5 ธ.ค. 00:23–00:28 น. โดยย้าย TEMP/TMP และ `java.io.tmpdir` ไปไดรฟ์ E:; versionCode 2015 / versionName 0.1.0 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวชุดเดียวกับรุ่น 2014 ไม่มี `AD_ID` ไฟล์ resources ยังมี `com_crashlytics_RequireBuildId`
  - SHA-256 `640e03f6c6d22463c1e1d8c71ee20fcf4a2545b26a3eb21d75fbf18ed6fadb45` (180,442,573 ไบต์) เก็บพร้อม `mapping.txt`, symbols, `SHA256SUMS.txt` และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2015`
  - ลบสำเนา `production.local.json`, `key.properties` และ upload keystore ใน worktree ที่ใช้ build ทันทีหลังเสร็จ; ลิงก์ `.tools` ยังอยู่ใน worktree นั้น (ถ้าจะลบให้ลบเป็นลิงก์ ห้ามลบแบบไล่ทั้งโฟลเดอร์)
- **สิ่งที่เพิ่มจากรุ่น 2014:** PR #470 (แชทกับทีมงานส่งสติกเกอร์ รูปภาพ และเห็นจุดกำลังพิมพ์), #498 (แคปชั่น AI กับคลิปยาวและชุดคลิปที่แบ่งแล้ว), #497 และ #499 (ตัวตัดต่อ: เปิดคลิปย่อยที่แบ่งแล้ว และภาพตามนิ้วขณะเลื่อน), #490 (ฝั่งแอปของการจำกัดยอดขายแพ็กเกจ), #479/#484/#489 (หน้าเอกสารและคำบนหน้าเข้าสู่ระบบ ส่วนใหญ่เป็นของเว็บไซต์) และ #485 (ภาษาสเปนและโปรตุเกส เลือกได้เฉพาะแอป Staging แอปรุ่นนี้ยังซ่อน)
- **Play Console:** รุ่น 2014 ผ่านการตรวจและเผยแพร่บนแทร็กทดสอบแบบปิด Alpha แล้ว (4 ธ.ค.); สร้างรุ่นใหม่ (releases/10) เจ้าของลาก `postdee-2015.aab` เข้าเอง (Play แสดงเวลาอัปโหลด "4 ธ.ค. 2026, 17:31 น." คือราว 00:31 น. เวลาไทยของ 5 ธ.ค.) ชื่อรุ่น "2015 (0.1.0)" บันทึกประจำรุ่นภาษาไทย 4 บรรทัด เปิดตัว 100% หน้าตรวจแสดงอุปกรณ์ที่รองรับ 12,708 รุ่น ขนาดติดตั้ง 83 MB ขนาดอัปเดต 3.16 MB แล้วกด "บันทึก" → "ไปที่ภาพรวม" → "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" → "ส่งการเปลี่ยนแปลงให้ตรวจสอบ" (ราว 00:35 น.) หน้าภาพรวมการเผยแพร่แสดงรายการ "การทดสอบแบบปิด - Alpha, 2015 (0.1.0), เริ่มการเปิดตัวเต็มรูปแบบ" ใต้ "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ"; Play ตรวจเบื้องต้นไม่เกิน 14 นาทีแล้วส่งเข้าการตรวจเนื้อหาเอง หน้า "App Bundle ทั้งหมด" แสดง 2015 เป็น "ใช้งานอยู่"
- **แบบฟอร์ม Data safety:** เปิดดูตามขั้นตอนเจ้าของใน `docs/PLAY_STORE_LISTING.md` (รูปในแชทช่วยเหลือ) พบว่าประเภท "รูปภาพ" ประกาศไว้ครบแล้ว (เก็บ ไม่แชร์ ไม่บังคับ ใช้เพื่อการทำงานของแอป) จึงไม่ได้แก้อะไร
- **ไม่ได้ทำ:** ไม่แก้หน้าร้านค้า รายชื่อผู้ทดสอบ ราคา ประเทศ หรือสินค้า และไม่ย้ายแทร็ก
- **ยังไม่ได้ทดสอบ:** ยังไม่ได้เปิดรุ่น 2015 บนเครื่องจริงหรืออีมูเลเตอร์เลย (ทั้งจาก Play และจากไฟล์); ยังไม่ได้ลองส่งสติกเกอร์หรือรูปในแชททีมงานกับ Production ด้วยบัญชีจริง; สิทธิ์ของแอปเทียบจากไฟล์ในเครื่อง ไม่ได้เปิดหน้ารายละเอียดของ App Bundle Explorer
- **ข้อควรรู้:** เลขรุ่นถัดไปต้องสูงกว่า 2015 (แก้ไข 7 ธ.ค.: ข้อความเดิมตรงนี้บอกว่าสติกเกอร์หรือรูปที่ส่งจากหน้าแอดมินจะแสดงเป็นข้อความว่างในแอปรุ่นเก่า ซึ่งผิด หน้าแอดมินส่งได้แต่ข้อความ มีเฉพาะสมาชิกที่ส่งสติกเกอร์และรูปได้ แอปรุ่นถึง 2014 จึงเห็นข้อความว่างเฉพาะเมื่อสมาชิกคนเดียวกันส่งสติกเกอร์หรือรูปจากแอปรุ่นใหม่หรือเว็บไซต์ แล้วเปิดแชทในแอปรุ่นเก่า)
- **ย้อนกลับ:** Play ย้อน versionCode ไม่ได้ ถ้ามีปัญหาให้หยุดการเปิดตัวของรุ่นนี้ใน Alpha แล้ว build รุ่นใหม่ที่เลขสูงกว่า 2015

## อัปเดต Production API เป็น main `e725e2ea` (แคปชั่น AI ชุดแก้คุณภาพ และงานฝั่งเซิร์ฟเวอร์ที่รวมหลัง `d9128a4e`) — 5 ธันวาคม 2026

- **ที่มา:** หลังรายงานตรวจความพร้อมตาม `postdee-release-check` (ผล "พร้อม" สำหรับการปล่อย API อย่างเดียว ไม่พบตัวบล็อก) เจ้าของตอบคำถาม "ให้ผมปล่อย API ชุดนี้ขึ้น Production เลยไหมครับ" ว่า "ปล่อยเลย"
- **Production API:**
  - จุดย้อนกลับ: `dep-dc8hi0tg1s2s73a169q0` (`d9128a4e`)
  - deploy [`dep-dc9f9j61egvs738todk0`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dc9f9j61egvs738todk0) จาก main `e725e2ea1eeb2c163740e5a38c7697f47a18ec69` (Merge PR #507) ด้วย `trigger_deploy` หลังยืนยันด้วย `git ls-remote origin refs/heads/main` ว่าปลาย `main` คือ commit นี้ Live 5 ธ.ค. 00:15:41 น. (4 ธ.ค. 17:15:41 UTC)
  - PR ที่มีโค้ดฝั่ง API ต่างจากรอบก่อน: #470 (แชทกับทีมงานส่งสติกเกอร์ รูปภาพ และจุดกำลังพิมพ์), #490 (จำกัดยอดขายแพ็กเกจและแจ้งเตือนความจุ ค่าเริ่มต้นคือเปิดขายทุกแพ็กเกจ จึงไม่มีอะไรเปลี่ยนกับสมาชิกจนกว่าเจ้าของจะบันทึกค่าในหน้าแอดมิน), #485 (ข้อความภาษาสเปนและโปรตุเกสฝั่งเซิร์ฟเวอร์), #483 และ #493 (หน้าเอกสารกฎหมายที่ API เสิร์ฟ) และ #500, #502, #504, #505, #506 (ตัวตรวจคุณภาพแคปชั่น AI คำค้นและแฮชแท็ก และภาษาของข้อความบนคลิป); PR อื่นในช่วงนี้แก้แต่แอป เว็บไซต์ หรือเอกสาร
  - migration: ใช้ `20261203130000_support_chat_media`, `20261204100000_admin_capacity_settings` และ `20261204110000_admin_capacity_alerts` สำเร็จ (60 migrations, "All migrations have been successfully applied.") ทั้งสามเพิ่มตาราง คอลัมน์ที่มีค่าเริ่มต้น และเงื่อนไขตรวจ ไม่เขียนทับหรือลบข้อมูลเดิม จึงไม่ได้ export ฐานข้อมูลก่อน ตามค่าเริ่มต้นใน `postdee-production-release`
  - environment: `apps/api/src/config/env.ts`, `render.yaml` และ `docs/RENDER_ENVIRONMENT_KEYS.md` ไม่ต่างจาก `d9128a4e` ไม่มี environment variable ใหม่ และไม่ได้แก้ environment
  - CI: GitHub Actions ยังเริ่มไม่ได้ (`startup_failure`); หลักฐานคือผลในเครื่องครบ 19 ขั้นของ `ci.yml` บน head `ea8af3d3` ของ PR #507 ซึ่ง tree เท่ากับ `e725e2ea` (API 6,433 ผ่าน, audit 0 ช่องโหว่, Flutter 9,439 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #507; ยังติดค้าง `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมา
  - Staging รัน commit เดียวกันก่อน: [`dep-dc9f8ljrjlhs7382bho0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc9f8ljrjlhs7382bho0) Live 5 ธ.ค. 00:13:26 น. (17:13:26 UTC) "No pending migrations to apply." (60 migrations), `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`), `/posts` และ `/publishing/readiness` ไม่ล็อกอินได้ 401, log เริ่มระบบปกติ ก่อนหน้านั้น Staging รัน `008dab97` (`dep-dc9epid9fdbs7382itj0`) ซึ่งโค้ด API เท่ากัน ต่างกันเฉพาะ `docs/STAGING.md` (บันทึกการ deploy Staging รอบนี้อยู่ที่นี่ที่เดียว)
- **ผลตรวจหลัง deploy:** log `Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `AI caption slots {"slots":3,...}`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2 ตามเดิม; `/health` 200 และ `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `/posts`, `/publishing/readiness` และ `/support/chat` ไม่ล็อกอินได้ 401; `/ai-edits/prepare` 410; `/privacy`, `/terms`, `/account-deletion` และ `/admin` 200 HTML; `/admin/stickers/hello.svg` 200 `image/svg+xml`; ไม่มี log ระดับ error หรือ warn ถึง 17:17:47 UTC (รวมช่วงรอบแรกของตัวตรวจความจุ); ระหว่างสลับรุ่น `/health` ที่เรียกทุกราว 8 วินาทีตอบ 200 ตลอด
- **สิ่งที่เปลี่ยนกับการใช้งาน:**
  - แคปชั่น AI ชุดแก้คุณภาพมีผลกับแอปทุกรุ่นทันที (รายละเอียดและผลวัดใน `docs/STAGING.md` 4 ธ.ค.)
  - แชทกับทีมงานรับสติกเกอร์และรูปจากสมาชิกได้ และหน้าแอดมินแสดงสติกเกอร์กับรูปเหล่านั้น (แก้ไข 7 ธ.ค.: ข้อความเดิมตรงนี้บอกว่าหน้าแอดมินมีปุ่มส่งสติกเกอร์และรูป ซึ่งผิด หน้าแอดมินส่งได้แต่ข้อความ) แอปที่ผู้ทดสอบใช้อยู่ (ถึงรุ่น 2014) ไม่มี PR #470 และข้อความสติกเกอร์หรือรูปมี `body` ว่าง แอปรุ่นเหล่านั้นจึงแสดงเป็นข้อความว่างเฉพาะเมื่อสมาชิกคนเดียวกันส่งสติกเกอร์หรือรูปจากแอปรุ่นใหม่หรือเว็บไซต์
  - ระบบแจ้งเตือนความจุเริ่มทำงาน (ทุก 15 นาที ส่ง push ถึง UID ที่มีสิทธิ์เข้าหน้าแอดมินเมื่อรายการใดถึงระดับ "ควรดู" หรือ "มีปัญหา" ไม่เกินหนึ่งครั้งต่อ 12 ชั่วโมงต่อรายการ) ระดับเริ่มต้นของบริการโพสต์ฝั่งสมาชิกฟรีต่ำ (YouTube Shorts 5 โพสต์ต่อวัน และ 20 เครดิตต่อเดือน เตือนที่ 80%) จึงอาจมีแจ้งเตือนแม้ผู้ใช้ยังน้อย ปรับได้ในหน้า "ความจุและการขาย"
  - หน้า `/privacy` และ `/terms` ที่ API เสิร์ฟเป็นข้อความล่าสุดของ `main`
- **ไม่ได้ทำ:** ไม่แก้ environment ไม่ sync Blueprint ไม่อัปโหลดเว็บไซต์ (เว็บจริงยังเป็นชุดผสม `54e4d9dd`; ตอนนี้ Production API ตามทัน `main` แล้ว การอัปโหลดเว็บจริงครั้งถัดไป build จาก `main` ได้ตามปกติ) ไม่ได้สร้างหรืออัปโหลดแอป และไม่แตะ Play Console
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ลองด้วยบัญชีจริงบน Production หลัง deploy (สร้างแคปชั่น AI, เปิดหน้า "ความจุและการขาย", ส่งสติกเกอร์หรือรูปจากแอปแล้วดูในหน้าแอดมิน) ยังไม่ได้เห็นผลรอบแรกของตัวตรวจความจุและรอบลบรูปแชทที่ครบ 30 วัน นอกจากไม่มี log ระดับ error
- **ย้อนกลับ:** rollback ใน Render ไปยัง `dep-dc8hi0tg1s2s73a169q0` (`d9128a4e`); migration ทั้งสามไม่ถูกย้อน และโค้ดเดิมทำงานกับตารางใหม่ได้

## เว็บไซต์ Production: หน้าเข้าสู่ระบบใหม่จากการตรวจหน้า `postdee.app/app/` (PR #479, #484, #489) — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของตอบ "โหลดขึ้นเว็บจริงเลย" ต่อคำถามว่าจะอัปโหลดงานหน้าเข้าสู่ระบบทั้งสามกลุ่ม (ข้อ 1–16 จากการตรวจหน้า `postdee.app/app/`) ขึ้น `postdee.app` หรือไม่ ทั้งสามงานอยู่บนเว็บไซต์ Staging แล้วตามบันทึกใน `docs/STAGING.md`: PR #479 (หน้าเข้าสู่ระบบชัดขึ้นสำหรับคนมาใหม่), PR #484 (หน้าเข้าสู่ระบบและเอกสารข้อกฎหมายอ่านง่ายขึ้น) และ PR #489 (บรรทัดช่วยเหลือพร้อมที่อยู่อีเมล โลโก้ Threads เป็นช่องทางที่ห้า ชื่อแท็บ "เข้าสู่ระบบ | PostDee" คำอธิบายเว็บกับแท็กสำหรับการแชร์ลิงก์ และข้อความ "กำลังโหลด…" ที่ `/app/`) ทุกข้อมีเฉพาะบนเว็บ หน้าเข้าสู่ระบบของแอปมือถือไม่เปลี่ยน
- **Build:** ไม่ได้ build จาก `main` เพราะ `main` มีโค้ดฝั่งแอปของงานอื่นที่ต้องใช้ API รุ่นใหม่กว่าที่ Production รัน (เช่น PR #470 รูปและสติกเกอร์ในแชตช่วยเหลือ, PR #485 ภาษาสเปนและโปรตุเกส, PR #490 จำกัดยอดขายแพ็กเกจ, PR #493 รายชื่อประเทศ) ขณะที่ Production API ยังรัน `d9128a4e` (deploy `dep-dc8hi0tg1s2s73a169q0`) จึงใช้ชุดผสมแบบเดียวกับการอัปโหลดภาษาญี่ปุ่นด้านล่าง: ฐานคือชุดที่เว็บเสิร์ฟอยู่ (`7de21a91` = `d9128a4e` + งานญี่ปุ่นของ PR #483, tree `51d0f593…`) แล้ว cherry-pick เฉพาะ commit ของสามงานนี้ตามลำดับ (`06123d4a`, `dc0e7053`, `ac223974`) ได้ commit ในเครื่อง `248d258b` (tree `b2dca894…`) บน branch `build/web-prod-signin` ที่ worktree `E:/PostDeeBuild/web-prod-signin` (ไม่ได้ push) ชนกันเฉพาะเอกสารสองไฟล์ (`.agents/skills/postdee-ui-design/references/web.md` และ `apps/mobile/README.md`) ต่างจากฐาน 35 ไฟล์ บนชุดนี้ `flutter analyze` ไม่มีปัญหา และ `flutter test` ทั้งชุดผ่าน 9,276 ข้อ (ข้าม 15) build ด้วย `production.local.json`, `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD` ใน `main.dart.js` มี API แค่ `postdee-api.onrender.com` และไม่มีคำว่า STAGING ก่อนอัปโหลดเปิด build นี้ในเครื่องดูหน้าแรกกับ `/app/` แล้ว ไม่มี error ใน console
- **Upload:** Cloudflare Pages `postdee-web` deployment `54e4d9dd` (`54e4d9dd-0a5a-4805-9ec2-8562c18244d3`) เวลา 14:22 น. วันที่ 4 ธ.ค. 2026 ตามเวลาไทย พร้อมไฟล์ `_headers` ชุดเดียวกับครั้งก่อน ติดป้าย commit `d9128a4ed65ee0be4e967be9e040af02b4b3cc7d` (commit ที่ Production API รัน เหมือนครั้งก่อน) พร้อมข้อความ "d9128a4e + PR #483 + sign-in page PRs #479 #484 #489 (local 248d258b)" ก่อนอัปโหลดเว็บเสิร์ฟ deployment `ef866f38`
- **ตรวจ:** `main.dart.js` ที่ `postdee.app`, `app.postdee.link`, `postdee-web.pages.dev` และ `54e4d9dd.postdee-web.pages.dev` SHA-256 `60b97d817c7e47e9…` เท่ากับที่ build (เดิม `f4f7dc048584aca4…`) `site/copy.js`, `site/site.js`, `site/site.css`, `manifest.json`, `flutter_bootstrap.js`, `flutter_service_worker.js` และ `version.json` ที่ `postdee.app` กับ `postdee-web.pages.dev` ตรงกับที่ build หน้า `/`, `/app/` และ `tokushoho` ที่ `postdee-web.pages.dev` ตรงกับไฟล์ที่ build ส่วนที่ `postdee.app` ต่างเฉพาะการซ่อนที่อยู่อีเมลที่ Cloudflare ใส่ให้เอง (ลิงก์อีเมลกับสคริปต์ถอดรหัส) `/`, `/app/` และ `main.dart.js` ของ `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ในเบราว์เซอร์ที่ `postdee.app` ไม่มี error ใน console: หน้าแรกภาษาไทยขึ้นปกติ ตัวเลือกภาษามีไทย อังกฤษ เวียดนาม ฟิลิปปินส์ ญี่ปุ่น (ไม่มีสเปนกับโปรตุเกส) `/app/` เห็นข้อความ "กำลังโหลด…" ก่อนแอปขึ้น แท็บเขียนว่า "เข้าสู่ระบบ | PostDee" ไม่มีแถบ STAGING จอแคบ (กว้าง 846) มีโลโก้ห้าช่องทาง ประโยคห้าช่องทาง และบรรทัดช่วยเหลือพร้อมที่อยู่อีเมล จอ 1440x900 ฝั่งซ้ายมีโลโก้ห้าช่องทางกับประโยคห้าช่องทาง ฝั่งขวาเป็นปุ่มเข้าสู่ระบบ จำลองมือถือ Android (375x812) ไม่มีบรรทัดและปุ่ม "ดาวน์โหลดแอปจาก Google Play" ตามที่ตั้งใจ (ซ่อนไว้จนกว่าจะตั้ง `postDeePlayListingIsPublic` เป็น `true`) กดปุ่ม "เข้าสู่ระบบด้วยอีเมล" แล้วฟอร์มเปิดขึ้น จากนั้นกดยกเลิกโดยไม่กรอกข้อมูล `/#/calendar` ย้ายไป `/app/#/calendar` (คนที่ยังไม่เข้าสู่ระบบจะเห็นหน้าเข้าสู่ระบบที่ `/app/`) `/tokushoho` ตอบ 200 มีหัวข้อ "特定商取引法に基づく表記" และ `app.postdee.link/app/` เป็นหน้าเข้าสู่ระบบชุดเดียวกัน ไม่ได้เปลี่ยนภาษาที่บันทึกไว้ในเบราว์เซอร์ และคืนขนาดจอแล้ว
- **ไม่ได้ทำ:** ไม่แตะ Production API (ยังรัน `d9128a4e`), environment, Firebase authorized domains, R2 CORS, DNS หรือการตั้งค่าโซน Cloudflare งานอื่นบน `main` ที่ยังไม่อยู่บน Production (PR #470, #485, #490, #493 และงานหลัง `d9128a4e` อื่น ๆ) ไม่ได้ขึ้นเว็บจริงในรอบนี้ ต้องรอ deploy Production API ก่อน ไม่ได้เข้าสู่ระบบด้วยบัญชีจริง ไม่ได้กดปุ่ม Google หรือลิงก์อีเมลบนเว็บจริง (เปิดเว็บหรือแอปอื่น) ไม่ได้สร้าง APK
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บรุ่นนี้ (ที่ตรวจคือหน้าและฟอร์มเปิดได้) ยังไม่ได้เปิดในเบราว์เซอร์ของโทรศัพท์จริง (ที่ตรวจคือการจำลองมือถือ Android ในเบราว์เซอร์คอมพิวเตอร์) ยังไม่ได้ดูว่าลิงก์อีเมลเปิดแอปอีเมลจริงได้ ยังไม่ได้ดูหน้าตาการ์ดแชร์ลิงก์ในแอปแชต ยังไม่ได้ดูธีมมืด รายการย่อยจากการตรวจหน้า (การซูมบนมือถือ และกรอบโฟกัสที่จาง) ยังไม่ได้ทำเพราะเจ้าของยังไม่ได้สั่ง
- **ย้อนกลับ:** rollback ใน Cloudflare Pages `postdee-web` ไปยัง deployment `ef866f38` (`main.dart.js` `f4f7dc048584aca4…`)
- **อัปโหลดเว็บจริงครั้งถัดไป:** ถ้า Production API ยังรัน `d9128a4e` ให้ต่อชุดผสมจาก `248d258b` (branch ในเครื่อง `build/web-prod-signin`) ไม่ใช่จาก `7de21a91` มิฉะนั้นงานหน้าเข้าสู่ระบบทั้งสามจะหายจากเว็บจริง เมื่อ Production API ตามทัน `main` แล้วให้ build จาก `main` ตามปกติ ซึ่งมีงานทั้งสามอยู่แล้ว

## ราคา Play 8 ประเทศใหม่ แอปรุ่น 2014 (ส่งให้ Google ตรวจแล้ว) และระบบกัน SMS ปลอมบน Staging — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของตอบ "เริ่มทำเลยเรียบร้อย" ให้ทำแอปรุ่น 2014 ที่มีรายชื่อประเทศใหม่และระบบกัน SMS ปลอม (PR #493) แล้วตอบ "ทำให้เลย" ให้ตั้งราคา Play ของ 8 ประเทศและเปิดระบบกัน SMS ปลอมแบบเฝ้าดู (audit) บน Staging
- **Play Console:** เพิ่มฮ่องกง บาฮามาส หมู่เกาะโซโลมอน วานูอาตู ไมโครนีเซีย ปาปัวนิวกินี เบลีซ และลาว ใน base plan `monthly` ของทั้ง 12 ตัว (15 → 23 ประเทศ) ใช้ "ตั้งราคา" ใส่ราคาฐานเป็นบาทตามกฎเดิม (แพ็กเกจ = ราคาไทย + 50 บาท, ชุดบัญชีเพิ่ม = ราคาไทย + 20 บาท) ให้ Google แปลง; เลือกเฉพาะฮ่องกง ไมโครนีเซีย และกลุ่ม "ประเทศ/ภูมิภาคอื่นๆ (USD)" (บาฮามาส ปาปัวนิวกินี ลาว วานูอาตู หมู่เกาะโซโลมอน เบลีซ) ราคาประเทศเดิมไม่เปลี่ยน; บันทึกทีละตัว Play แจ้งว่าราคาใหม่ใช้กับผู้สมัครใหม่เท่านั้น

  | สินค้า | ราคาไทย | ราคาฐานที่ใส่ | ฮ่องกง | อีก 7 ประเทศ (USD) |
  | --- | --- | --- | --- | --- |
  | `postdee_starter_monthly` | 199 | 249 | HKD 58.00 | 7.49 |
  | `postdee_pro_monthly` | 299 | 349 | HKD 79.90 | 9.99 |
  | `postdee_business_monthly` | 399 | 449 | HKD 99.90 | 12.99 |
  | `postdee_extra_sets_1_monthly` | 99 | 119 | HKD 28.00 | 3.49 |
  | `postdee_extra_sets_2_monthly` | 188 | 208 | HKD 48.00 | 5.99 |
  | `postdee_extra_sets_3_monthly` | 267 | 287 | HKD 65.90 | 8.49 |
  | `postdee_extra_sets_4_monthly` | 346 | 366 | HKD 85.90 | 10.99 |
  | `postdee_extra_sets_5_monthly` | 425 | 445 | HKD 99.90 | 12.99 |
  | `postdee_extra_sets_6_monthly` | 504 | 524 | HKD 119.00 | 14.99 |
  | `postdee_extra_sets_7_monthly` | 583 | 603 | HKD 139.00 | 17.99 |
  | `postdee_extra_sets_8_monthly` | 662 | 682 | HKD 158.00 | 19.99 |
  | `postdee_extra_sets_9_monthly` | 741 | 761 | HKD 178.00 | 21.99 |

  - ตรวจด้วย RevenueCat `get-product-store-state` (06:24–06:28 UTC) ของ Starter, ชุดบัญชีเพิ่ม 1, 2, 8 และ 9: base plan `monthly` เป็น `ACTIVE` ขาย 23 ประเทศ ราคาตรงตาราง; ตัวอื่นตรวจจากตารางราคาในหน้า Play หลังกดตั้งราคา
  - base plan `yearly` ไม่ได้แตะ
- **แอปรุ่น 2014:** worktree แบบผสม `E:/PostDeeBuild/hybrid-2014` = ซอร์สรุ่น 2013 (tree `51d0f593`, ฐาน `d9128a4e` ตัวเดียวกับ Production API) + งานแอปของ PR #493 (merge เป็น main `d4505cc9`) โดยไม่มีชื่อประเทศภาษาสเปน/โปรตุเกสเพราะฐานนี้ยังไม่มีสองภาษานั้น; commit ในเครื่อง `93103a99` (tree `1fc091d4`)
  - `tool/postdee-production.ps1 -Command build-appbundle --build-number=2014` versionCode 2014 / versionName 0.1.0 เซ็นด้วย upload key เดิม สิทธิ์ 11 ตัวเท่ารุ่น 2013
  - SHA-256 `dc65c30d32e4ed07383e9b2b389e0b94fad4f7785ce5b278d26c7c46571ce5a9` เก็บพร้อม `mapping.txt`, symbols และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2014`; สำเนาสำหรับลากเข้า Play อยู่ที่ `output/play-store/postdee-2014.aab` ในเครื่องเจ้าของ
  - รอบแรกล้มที่ `checkReleaseAarMetadata` เพราะ reCAPTCHA SDK 18.8.0 ต้องเปิด core library desugaring จึงใช้ 18.7.1 (ไม่ต้องเปิด) ทั้งใน PR และ build
  - มีอะไรใหม่: หน้ายืนยันเบอร์มี 23 ประเทศ (เพิ่ม 7 ประเทศ ตัดบรูไนกับติมอร์-เลสเต) บาฮามาสแสดงรหัส "+1 242" และรับเฉพาะเบอร์ 242; สรุปข้อกำหนดและนโยบายในแอปเอ่ยถึง 7 ประเทศ; มี reCAPTCHA SDK สำหรับระบบให้คะแนน SMS
  - ยังไม่ได้ทดสอบบนเครื่องจริง และยังไม่ได้ OTP จริงไปเบอร์ของ 7 ประเทศ
- **ส่งรุ่น 2014 ให้ Google ตรวจบนแทร็ก Alpha (~14:05 น. เวลาไทย, 07:05 UTC):** เจ้าของขอให้เปิดหน้าพร้อมลากไฟล์ ลาก `postdee-2014.aab` เข้าเองแล้วตอบ "โหลดแล้ว"
  - ตอนเริ่ม แทร็ก Alpha แสดงรุ่น 2013 ผ่านการตรวจและใช้งานอยู่ ("พร้อมให้บริการแก่ผู้ทดสอบบางราย" เผยแพร่ 4 ธ.ค. 01:16 น.)
  - รุ่นใหม่ releases/9 ทำในแท็บแยกจากแท็บที่เจ้าของใช้ Play ประมวลผลแล้วแสดง 2014 (0.1.0) API 24+ target SDK 36 และไม่รวม 2013; ชื่อรุ่น "2014 (0.1.0)"
  - บันทึกประจำรุ่นภาษาไทย (`th`) 4 บรรทัด: ประเทศใหม่ 7 ประเทศในหน้ายืนยันเบอร์, เอาบรูไนกับติมอร์-เลสเตออก, ตรวจความปลอดภัยก่อนส่งรหัส SMS, อัปเดตนโยบายและข้อกำหนดในแอป
  - หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,688 ไม่มีเครื่องที่หลุด) ขนาดติดตั้งใหม่ 82.7 MB (มากกว่ารุ่นก่อน 475 B) เปิดตัว 100%
  - ภาพรวมการเผยแพร่มีการเปลี่ยนแปลง 1 รายการ (Alpha 2014 เปิดตัวเต็มรูปแบบ) กด "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" → "ส่งการเปลี่ยนแปลงให้ตรวจสอบ" สถานะ "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" Play ตรวจเบื้องต้นไม่เกิน 15 นาทีแล้วส่งเข้าการตรวจเนื้อหาเอง
- **ระบบกัน SMS ปลอมบน Staging (`project-798caf7e-85b8-45e3-af7`):** เปิด reCAPTCHA Enterprise API ในโปรเจกต์ Staging แล้ว (ฟรี ไม่มีผลกับแอป) แต่ Firebase console → Authentication → Settings → Fraud Defense กดปุ่ม "Enable reCAPTCHA SMS defense for your project" ไม่ได้ ขึ้นว่า "reCAPTCHA Enterprise integration can only be enabled with a valid billing account" เพราะโปรเจกต์ Staging ไม่มีบัญชีเรียกเก็บเงิน จึงยังไม่ได้เปิดโหมด audit ทั้ง Staging และ Production
- **ไม่ได้ทำ:** ไม่ได้ผูกบัญชีเรียกเก็บเงินกับ Staging, ไม่ได้แตะ Production API หรือ Firebase ของ Production
- **ย้อนกลับ:** ราคา: เอา 8 ประเทศออกจาก base plan `monthly` ของทั้ง 12 ตัวใน Play Console (ผู้ที่สมัครแล้วยังต่ออายุได้ตามกฎของ Google); API บน Staging: ปิด reCAPTCHA Enterprise API ในหน้า APIs & Services ของโปรเจกต์ Staging; แอป: Play ย้อน versionCode ไม่ได้ ถ้ามีปัญหาให้หยุดการเปิดตัวของรุ่น 2014 ใน Alpha แล้ว build รุ่นใหม่ที่เลขสูงกว่า 2014

## แอปรุ่น 2013 (ภาษาญี่ปุ่น) ส่งให้ Google ตรวจบนแทร็ก Alpha — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของ "ตอนนี้อยากเอาระบบภาษาขึ้น Google Play ก่อน" แล้วลากไฟล์เข้าเองและตอบ "อัปโหลดแล้ว"
- **Build:** worktree แบบผสม `E:/PostDeeBuild/web-prod-ja` = `d9128a4ed65ee0be4e967be9e040af02b4b3cc7d` (ตัวเดียวกับ Production API) + งานญี่ปุ่นของ PR #483 (merge เป็น main `1ff3052c`) ที่ stage ไว้ด้านบน git tree `51d0f5931818a9b478480fd334592705c6f098e4`; ไม่มี PR #470 (สติกเกอร์/รูปในแชทซัพพอร์ต) และ #479 (หน้าเข้าสู่ระบบของเว็บ) เพราะต้องใช้ Production API ที่ใหม่กว่า
  - `tool/postdee-production.ps1 -Command build-appbundle --build-number=2013` (obfuscate + แยก symbols) versionCode 2013 / versionName 0.1.0 เซ็นด้วย upload key SHA-1 `42:1E:22:8A…` สิทธิ์ 11 ตัวเท่ารุ่น 2012 ไฟล์ resources ยังมี `com_crashlytics_RequireBuildId`
  - SHA-256 `32ed3980dfcf876f7a5139f2f8910c296a4214a2f888ef7959a4a5f12c01434b` เก็บพร้อม `mapping.txt`, symbols และ `SOURCE.txt` ที่ `E:/PostDeeBuild/aab-prod-2013`
  - รอบแรกล้มที่ `packageReleaseBundle` เพราะไดรฟ์ C: เหลือ 0.6 GB ("not enough space on the disk") จึงสร้างใหม่โดยย้าย TEMP/TMP และ `java.io.tmpdir` ไปไดรฟ์ E:; ลบไฟล์ลับที่คัดลอกมาใช้ build และลิงก์ `.tools` ออกหลังเสร็จ
- **Play Console:** แทร็กทดสอบแบบปิด Alpha รุ่น 2012 ผ่านการตรวจและใช้งานอยู่แล้ว; สร้างรุ่นใหม่ (releases/8) ไฟล์ร่างแรกหายเพราะหน้าถูกเปลี่ยนระหว่าง Play ประมวลผล จึงเพิ่ม 2013 จาก "เพิ่มจากคลัง" (คลังแสดง 2013 อัปโหลด 4 ธ.ค.) ชื่อรุ่น "2013 (0.1.0)" target SDK 36 บันทึกประจำรุ่นภาษาไทย 4 บรรทัด เปิดตัว 100% หน้าตรวจขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน แล้วกด "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" → "ส่งการเปลี่ยนแปลงให้ตรวจสอบ" (~00:40 น. เวลาไทย) Play ตรวจเบื้องต้นไม่เกิน 15 นาทีแล้วส่งเข้าการตรวจเนื้อหาเอง
- **ข้อควรรู้:** หน้ายืนยันเบอร์ในรุ่นนี้ยังมีบรูไนและติมอร์-เลสเต ซึ่งปิด SMS แล้ว (ดูหัวข้อถัดไป) คนที่เลือกสองประเทศนี้จะไม่ได้รับ SMS; เอาออกในรุ่นถัดไป
- **ยังไม่ได้ทดสอบ:** ติดตั้งรุ่น 2013 จาก Play บนเครื่องจริง, OTP จริงไปเบอร์ +81, การอ่านภาษาญี่ปุ่นโดยเจ้าของภาษา
- **ย้อนกลับ:** Play ย้อน versionCode ไม่ได้ ถ้ามีปัญหาให้หยุดการเปิดตัวของรุ่นนี้ใน Alpha แล้ว build รุ่นใหม่ที่เลขสูงกว่า 2013

## SMS: เปิด 7 ประเทศ ปิดบรูไนกับติมอร์-เลสเต และตั้งอีเมลเตือนค่า SMS 1,000 บาท — 3–4 ธันวาคม 2026

- **ที่มา:** เจ้าของ "ถ้างั้นเพิ่มระบบ1กับ2แล้วก็อันไหนที่คุณบอกว่าระดับสูงก็ปิด SMS เลย…แล้วก็เรื่องที่เราคุยก่อนหน้าว่าให้เพิ่มประเทศไหนบ้างก็เพิ่มตามปกติเลย" แล้วตอบ "โอเคตามนั้นเลย" กับข้อเสนอให้คงพม่าและอินโดนีเซีย เปิดกลุ่ม A ที่เสี่ยงต่ำถึงกลาง 7 ประเทศ และรอดูตัวเลข 1 สัปดาห์ก่อนเปิดเกาะเสี่ยงสูง 14 ประเทศ; วันที่ 4 ธ.ค. เจ้าของสั่งให้ปิด SMS ของประเทศที่ซื้อแพ็กเกจผ่าน Google Play ไม่ได้
- **Firebase `postdee-3c163` SMS region policy (Allow):**
  - 3 ธ.ค.: 18 → 25 ประเทศ เพิ่ม HK, BS, SB, VU, FM, PG, BZ
  - 4 ธ.ค.: 25 → 23 ประเทศ เอา BN และ TL ออก; หน้า Authentication → Settings → SMS region policy ใน Firebase console แสดง TH, KH, ID, LA, MY, MM, PH, SG, VN, AU, NZ, AE, QA, KW, LK, JP, HK, BS, SB, VU, FM, PG, BZ
- **ตรวจว่าประเทศไหนซื้อได้:** หน้า "จัดการความพร้อมให้บริการในประเทศ/ภูมิภาค" ของ base plan `monthly` (`postdee_starter_monthly`) มี 175 ประเทศ/ภูมิภาค (รวมกลุ่ม "ประเทศ/ภูมิภาคอื่นๆ"); จาก 52 ประเทศในแผน ไม่มีแค่บรูไนกับติมอร์-เลสเต ส่วนลาวอยู่ในกลุ่ม "ประเทศ/ภูมิภาคอื่นๆ" แล้ว (เดิมขายไม่ได้) ปิดหน้าต่างด้วย "ยกเลิก" ไม่ได้แก้ราคาหรือประเทศ
- **ผลต่อลูกค้า:** การยืนยันเบอร์ใช้ปลดโควตาโพสต์ฟรีของแพ็กเกจ Basic เท่านั้น แพ็กเกจเสียเงินไม่ต้องยืนยัน; คนในบรูไนและติมอร์-เลสเตจึงใช้โควตาฟรีไม่ได้และซื้อผ่าน Play ไม่ได้ (เว็บไซต์ยังขายแพ็กเกจไม่ได้); 7 ประเทศใหม่ยังเลือกในแอปไม่ได้จนกว่าจะออกแอปรุ่นที่มีรายชื่อใหม่
- **อีเมลเตือนค่า SMS:** Google Cloud billing account `016AB9-8CA051-EA148D` → Budgets & caps → "SMS sign-in monthly alert 1000 THB" แบบ Alerts only (ไม่ตัดบริการ) ทุกเดือน ขอบเขต service "Identity Platform" ทุกโปรเจกต์ (2) ยอด 1,000 บาท เตือนเมื่อค่าใช้จ่ายจริงถึง 10/50/90/100% (100/500/900/1,000 บาท) ส่งอีเมลถึงผู้ดูแลบัญชีเรียกเก็บเงิน; ตอนตั้งยอดเดือนนี้ 0.00 บาท; งบเดิม "฿400 Monthly Budget Alert" ของทั้งบัญชียังอยู่
- **ยังไม่ได้ทำ:** ระบบให้คะแนนความเสี่ยง SMS (reCAPTCHA / Fraud Defense) ต้องใส่ในแอปก่อนจึงเปิดได้; เกาะเสี่ยงสูง 14 ประเทศยังปิด
- **ย้อนกลับ:** ตั้ง SMS region policy กลับเป็นรายการเดิม (เพิ่ม BN, TL หรือเอา 7 ประเทศใหม่ออก) และลบงบ "SMS sign-in monthly alert 1000 THB"

## เว็บไซต์ Production: ภาษาญี่ปุ่นและหน้า 特定商取引法に基づく表記 — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของ "เปิดในรุ่นจริง" (ภาษาญี่ปุ่น) แล้ว "เริ่มทำให้เรียบร้อยเลย"
- **Build:** worktree แบบผสม `E:/PostDeeBuild/web-prod-ja` (ชุดเดียวกับแอปรุ่น 2013 ด้านบน: `d9128a4e` + งานญี่ปุ่นของ PR #483, tree `51d0f593…`) ด้วย `production.local.json` ไม่ใส่ `POSTDEE_STAGING_BUILD`; `flutter test` ทั้งชุดบนชุดนี้ล้ม 1 เทสต์ (`api_request_deadline_test.dart` "bounds stalled body without closing other requests" ได้ 408 ตอนเครื่องโหลดหนัก) รันไฟล์นั้นเดี่ยวผ่าน 8/8 และไฟล์นี้ไม่ต่างจาก `d9128a4e`
- **Upload:** Cloudflare Pages `postdee-web` พร้อมไฟล์ `_headers`; ครั้งแรก (deployment `4ce7dbaf`) ติดป้าย commit ผิด จึงอัปไฟล์ชุดเดิมซ้ำด้วย SHA เต็ม `d9128a4ed65ee0be4e967be9e040af02b4b3cc7d` เป็น deployment `ef866f38`
- **ตรวจ (4 ธ.ค. 00:45 น.):** `main.dart.js` ที่ `postdee.app` และ `app.postdee.link` SHA-256 `f4f7dc048584aca4…` เท่ากับที่ build; `https://postdee.app/tokushoho` ตอบ 200 และมีหัวข้อ "特定商取引法に基づく表記"; หน้าแรกมี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
- **ไม่ได้ทำ:** ไม่แตะ Production API, environment, Firebase authorized domains, R2 CORS, DNS หรือการตั้งค่าโซน Cloudflare; หน้าข้อกฎหมายบน `postdee.link` มาจาก Production API จึงยังไม่มีญี่ปุ่นจนกว่าจะ deploy API
- **ย้อนกลับ:** rollback ใน Cloudflare Pages `postdee-web` ไปยัง deployment `3aacff5d` (`main.dart.js` `95287d1f4922b73b…`)

## เปิดญี่ปุ่น: เบอร์ +81 ใน Firebase และราคาเงินเยนใน Play — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "เปิดในรุ่นจริง" (ภาษาญี่ปุ่น) แล้ว "เริ่มทำให้เรียบร้อยเลย" สำหรับตลาดญี่ปุ่น และเลือกคงกฎราคาเดิมของต่างประเทศ: แพ็กเกจ = ราคาไทย + 50 บาท ("คง +50 แพ็กเกจไว้"), ชุดบัญชีเพิ่ม = ราคาไทย + 20 บาท ("บวก 20 บาทด้วย"); หน้าผู้ขายญี่ปุ่นใช้ชื่อ + แจ้งที่อยู่และเบอร์ทางอีเมลเมื่อขอ ("ชื่อ + แจ้งที่อยู่เมื่อขอ (แนะนำ)")
- **Firebase `postdee-3c163`:** SMS region policy เป็น "Allow" 18 ประเทศ (เพิ่ม JP) ตั้งผ่าน Firebase tools; ยังไม่ได้ส่ง OTP จริงไปเบอร์ +81
- **Play Console:** เพิ่มญี่ปุ่นใน base plan `monthly` ของทั้ง 12 ตัว ใส่ราคาฐานเป็นบาทให้ Google แปลง (รวมภาษี 10% แล้ว) บันทึกทีละตัว ยังเปิดใช้งานอยู่ทุกตัว ราคาไทยและประเทศอื่นไม่เปลี่ยน (ตรวจด้วย RevenueCat `get-product-store-state` 15:01 UTC: ทุกตัว `ACTIVE` ขาย 15 ประเทศ)

  | สินค้า | ราคาไทย | ราคาฐานที่ใส่ | ญี่ปุ่น |
  | --- | --- | --- | --- |
  | `postdee_starter_monthly` | 199 | 249 | JPY 1,300 |
  | `postdee_pro_monthly` | 299 | 349 | JPY 1,820 |
  | `postdee_business_monthly` | 399 | 449 | JPY 2,340 |
  | `postdee_extra_sets_1_monthly` | 99 | 119 | JPY 620 |
  | `postdee_extra_sets_2_monthly` | 188 | 208 | JPY 1,080 |
  | `postdee_extra_sets_3_monthly` | 267 | 287 | JPY 1,500 |
  | `postdee_extra_sets_4_monthly` | 346 | 366 | JPY 1,900 |
  | `postdee_extra_sets_5_monthly` | 425 | 445 | JPY 2,320 |
  | `postdee_extra_sets_6_monthly` | 504 | 524 | JPY 2,740 |
  | `postdee_extra_sets_7_monthly` | 583 | 603 | JPY 3,150 |
  | `postdee_extra_sets_8_monthly` | 662 | 682 | JPY 3,560 |
  | `postdee_extra_sets_9_monthly` | 741 | 761 | JPY 3,960 |

  - Play แจ้งตอนบันทึกว่าราคาใหม่ใช้กับผู้สมัครใหม่เท่านั้น
  - base plan `yearly` ไม่ได้แตะ (ยังปิดอยู่ตามการเปิดตัวรายเดือนอย่างเดียว)
- **แทร็กทดสอบแบบปิด Alpha:** เปิด 178 ประเทศ/ภูมิภาค รวมญี่ปุ่นและ "ประเทศอื่นๆ ทั้งหมด" อยู่แล้ว ไม่ได้เปลี่ยน
- **ย้อนกลับ:** ใน Play Console เอาญี่ปุ่นออกจาก base plan `monthly` ของทั้ง 12 ตัว (ผู้ที่สมัครแล้วยังต่ออายุได้ตามกฎของ Google) และเอา JP ออกจาก SMS region policy ของ Firebase

## เว็บไซต์ Production: หน้าแรกแสดงปุ่ม "เข้าสู่ระบบ" กับทุกคน (PR #478) — 3 ธันวาคม 2026

- **ที่มา:** ผมถามว่า "ให้เปลี่ยนเป็น 'เข้าสู่ระบบ' ทุกกรณี แล้วขึ้นทั้ง Staging และเว็บจริงเลยไหมครับ" เจ้าของตอบ "เปลี่ยนเลย"
- **Build (ขึ้นเฉพาะหน้าแรก):** แบบเดียวกับรอบ PR #474 คือโค้ดแอปจาก `d9128a4e` (ตัวเดียวกับ Production API ซึ่งยังไม่มีงาน PR #470) และแทนเฉพาะโฟลเดอร์ `apps/mobile/web/` ด้วยของ main `349c97dd` (หลัง `d9128a4e` มีแค่ PR #474 และ #478 ที่แก้โฟลเดอร์นี้) ใน worktree `E:/PostDeeBuild/web-prod-d9128a4e-front-349c97dd` ด้วย `production.local.json` และ `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน bundle มี API แค่ `postdee-api.onrender.com` ไม่มีคำว่า STAGING
- **Upload:** Cloudflare Pages `postdee-web` (deployment `3aacff5d`) พร้อมไฟล์ `_headers`
- **ตรวจ:** `main.dart.js` SHA-256 `95287d1f4922b73b…` เท่ากับที่เสิร์ฟอยู่ก่อน (ส่วนแอปไม่เปลี่ยน); ไฟล์หน้าแรกเท่ากับที่ขึ้น Staging ทุกไฟล์; `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟทุกไฟล์ตรงกับที่ build (HTML ของสองโดเมนแรกต่างเฉพาะลิงก์อีเมลติดต่อสองจุดที่ระบบป้องกันอีเมลของโดเมนเข้ารหัสไว้) พร้อม `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ที่มีค่าล็อกอินจำลอง `postdee.app/` แสดง "เข้าสู่ระบบ" และ "เริ่มใช้ฟรี" ไม่มี "เปิดแอป" ไม่โหลดโค้ดแอป ไม่มี error และ `postdee.app/app/` เปิดแอปได้ไม่มี error
- **สิ่งที่ลูกค้าเห็นต่างจากเดิม:** คนที่ล็อกอินค้างไว้เห็นปุ่ม "เข้าสู่ระบบ" และ "เริ่มใช้ฟรี" เหมือนคนอื่น แทน "เปิดแอป" กดแล้วเข้าหน้าหลักได้เลยเหมือนเดิม
- **ไม่ได้ทำ:** ไม่แตะ Production API, environment, Firebase, R2 CORS, DNS หรือการตั้งค่าโซน Cloudflare
- **ย้อนกลับ:** rollback ใน Cloudflare Pages `postdee-web` ไปยัง deployment `880b81ba` (หน้าแรกรุ่น PR #474) หรือ `9a4be10e` (ก่อนมีหน้าแรก)

## เชื่อม TikTok และ YouTube ใหม่ในแอปจริงหลังได้แพ็กเกจเสียเงิน (สิทธิ์ทดลอง Starter) — 3 ธันวาคม 2026

- **ที่มา:** หลังคืนเงิน ผมอธิบายว่าช่อง TikTok/YouTube เชื่อมใหม่ไม่ได้เพราะแอปทดสอบถือช่องเดียวกันไว้ และเสนอให้ทดสอบ เจ้าของตอบ "ทดสอบเลย"; ต่อมาผมถามว่าจะปลด YouTube ออกจากกลุ่มของบัญชีทดสอบไหม เจ้าของตอบ "ปลดเลย"
- **สิทธิ์ทดลอง:** หน้าแอดมิน Production ให้สิทธิ์ทดลอง Starter 7 วันแก่บัญชีของเจ้าของ (~21:10 น.) เพื่อให้บัญชีใช้ระบบโพสต์ของแพ็กเกจเสียเงิน; ยังไม่ได้ยกเลิก (ยกเลิกได้ที่ "ยกเลิกสิทธิ์ทดลอง" ในหน้าแอดมิน)
- **ถอดออกจากแอปทดสอบ:** แอป Staging ของบัญชีเดียวกันกด "ตัดการเชื่อมต่อ" TikTok (14:08:49 UTC) และ YouTube Shorts (14:09:30 UTC) ผล `disconnected` ทั้งคู่ กลุ่มของบัญชีนี้ในระบบเชื่อมบัญชีว่างแล้ว
- **TikTok:** แอปจริงเชื่อมได้ที่ 14:13:53 UTC (`outcome: completed`, `postingProvider: POSTPROXY`)
- **YouTube ติด:** ยังได้ `account_is_already_connected` → `409 already_linked` (13:34, 14:14, 14:15 UTC) เพราะช่องเดียวกันอยู่ในกลุ่มของบัญชีทดสอบอีกบัญชีหนึ่งบน Staging (กลุ่ม `L1FeJy` ใน PostProxy มี Instagram, TikTok "Welcome" และ YouTube "Amir Alex" profile `GWU2a7`) แอป Staging ก็เคยเจอแบบเดียวกันเมื่อ 2026-12-01 18:13 UTC; ทั้งบัญชี PostProxy มี YouTube อยู่ profile เดียว
- **แก้:** เจ้าของเข้าสู่ระบบ PostProxy แล้วกด Disconnect profile `GWU2a7` ใน Chrome ของตัวเอง (แผงเบราว์เซอร์ของแอปตอบ "ยกเลิก" ให้หน้าต่าง confirm เองจึงกดแทนไม่ได้) ไม่แตะ Instagram และ TikTok ของกลุ่มนั้น
- **ผล:** แอปจริงเชื่อม YouTube ได้ที่ 14:26:43 UTC (`outcome: completed`); บน POCO หน้า "เชื่อมต่อช่องทาง" ขึ้น "เชื่อมต่อแล้ว 2/5 ช่องทาง" TikTok "วชต ปลาทะเล" และ YouTube Shorts "Amir Alex"; ใน PostProxy กลุ่มของบัญชีนี้บน Production (`j3FRnQ`) มี TikTok และ YouTube profile `GWU2a7` (ตัวเดิม)
- **ผลข้างเคียงบน Staging:** บัญชีทดสอบที่เคยถือกลุ่ม `L1FeJy` ยังเห็น YouTube ขึ้นว่าเชื่อมอยู่ในฐานข้อมูล Staging แต่โพสต์ไม่ได้จนกว่าจะกดตัดการเชื่อมต่อ (ยังไม่ได้ยืนยันว่าเป็นบัญชีใด)
- **ข้อควรรู้:** Staging กับ Production ใช้บัญชี PostProxy เดียวกัน ช่องโซเชียลหนึ่งช่องอยู่ได้กลุ่มเดียว ทดสอบช่องเดียวกันข้ามสองระบบต้องถอดจากอีกฝั่งก่อน หรือใช้ช่องอื่น; ชื่อ YouTube ที่แอปแสดงมาจากระบบเชื่อมบัญชี ("Amir Alex") ไม่ใช่ชื่อช่องที่ระบบโพสต์ของแพ็กเกจฟรีเคยบันทึก ("ครัวทะเลทอน")
- **ยังไม่ได้ทดสอบ:** โพสต์จริงจากแอปจริงผ่านสองช่องนี้, Instagram, Facebook และ Threads

## ซื้อจริงครั้งแรกบน Google Play แล้วคืนเงิน (Starter รายเดือน 199 บาท) — 3 ธันวาคม 2026

- **ที่มา:** ผมถามว่า "ใช้วิธีจ่ายจริง 199 บาทแล้วให้ผมขอคืนเงินให้ไหมครับ" เจ้าของกดซื้อเองบน POCO แล้วบอก "ฉันได้ทำการกดซื้อแล้ว ลองเช็คดู"; หลังผมรายงานผล ผมถามว่า "ให้ผมคืนเงิน 199 บาทของคำสั่งซื้อนี้และยกเลิกแพ็กเกจ Starter เลยไหมครับ" เจ้าของตอบ "คืนเงินเลย"
- **การซื้อ:** แอป Production รุ่น 2012 ที่ติดตั้งจาก Play บน POCO; คำสั่งซื้อ `GPA.3329-8176-1472-17327` สินค้า `postdee_starter_monthly` (base plan `monthly`) THB 199.00 เวลา 13:32:26 UTC สถานะ "ประมวลผลแล้ว"
- **ตรวจว่าได้สิทธิ์:**
  - RevenueCat: event `INITIAL_PURCHASE` environment `PRODUCTION` store `PLAY_STORE` entitlement `starter` หมดอายุ 2027-01-03; หน้าภาพรวมขึ้น active subscription 1 รายการ
  - Production API: นาทีถัดมา (13:33:22 UTC) log `Social connection trace` ของสมาชิกนี้ขึ้น `postingProvider: POSTPROXY` ซึ่งใช้เฉพาะแพ็กเกจแบบชำระเงิน (สมาชิกฟรีจะเป็น `POSTPEER`) แปลว่าเซิร์ฟเวอร์รับ webhook และเปลี่ยนแพ็กเกจแล้ว; ฐานข้อมูล Production ไม่รับการเชื่อมต่อจากภายนอก (IP allow-list ว่าง) จึงไม่ได้ query ตรง และไม่ได้เปลี่ยนค่านั้น
- **คืนเงิน:** Play Console > การจัดการคำสั่งซื้อ > คำสั่งซื้อนี้ > ขอคืนเงิน: คืน 100% (THB 199.00), ติ๊ก "นำการให้สิทธิ์ออก", เหตุผล "อื่นๆ"; สถานะเป็น "คืนเงินแล้ว" เวลา 13:37:22 UTC และการสมัครเป็น "ยกเลิกแล้ว"
- **ตรวจว่าสิทธิ์หายแล้ว:**
  - RevenueCat ได้ event `CANCELLATION` และ `EXPIRATION` (เหตุผล `UNSUBSCRIBE`) เวลา 13:37:55 UTC ผ่านการแจ้งเตือนแบบเรียลไทม์ของ Google และไม่มี active entitlement เหลือ
  - บน POCO หน้า "เชื่อมต่อช่องทาง" หลังกดรีเฟรช Instagram Reels, Facebook Reels และ Threads กลับเป็น "ใช้ได้เมื่อสมัครแพ็กเกจ" และ TikTok กับ YouTube Shorts ที่เชื่อมไว้ตอนเป็นสมาชิกฟรีกลับมาใช้ได้ แปลว่า Production API กลับเป็น Basic ทันที แม้ Production ยังไม่มี `REVENUECAT_REST_API_V1_KEY` เพราะ RevenueCat ส่ง `EXPIRATION` มาด้วย
- **สิ่งที่เจอระหว่างทดสอบ:** ตอนเป็น Starter ช่อง TikTok และ YouTube Shorts ที่เชื่อมไว้ตอนเป็นสมาชิกฟรีขึ้น "แพ็กเกจของคุณเปลี่ยนแล้ว เชื่อมต่ออีกครั้งเพื่อโพสต์ต่อ" (ตามแบบ: สมาชิกฟรีโพสต์ผ่าน PostPeer และแพ็กเกจแบบชำระเงินผ่าน PostProxy) และการเชื่อมใหม่ทั้งสองช่องถูกปฏิเสธด้วย `account_is_already_connected` → `409 already_linked` น่าจะเพราะบัญชีโซเชียลเดียวกันเชื่อมอยู่ใน workspace PostProxy ที่ Staging กับ Production ใช้ร่วมกัน (ยังไม่ได้ตรวจใน PostProxy) ลูกค้าจริงที่อัปเกรดจะต้องเชื่อมช่องใหม่หนึ่งครั้งเช่นกัน
- **ยังไม่ได้ทดสอบ:** การต่ออายุ, การยกเลิกเองโดยไม่คืนเงิน, restore, ชุดบัญชีเพิ่ม และ Pro/Business ด้วยเงินจริง

## เว็บไซต์ Production: หน้าแรกแบบเว็บไซต์ที่ `/` และแอปที่ `/app/` (PR #474) — 3 ธันวาคม 2026

- **ที่มา:** ผมถามว่า "ให้เอาหน้าแรกนี้ขึ้นเว็บจริง postdee.app เลยไหมครับ" เจ้าของตอบ "ขึ้นเว็บจริงเลย" หลังขึ้น Staging แล้ว (`docs/STAGING.md`, deployment `c271b497`)
- **Build (ขึ้นเฉพาะหน้าแรก):** main มีงาน PR #470 (สติกเกอร์ รูป และจุดกำลังพิมพ์ในแชท) ที่ Production API ยังไม่มี ถ้า build จาก main ทั้งก้อน เว็บจริงจะมีปุ่มแชทที่ใช้ไม่ได้ จึง build ใน worktree `E:/PostDeeBuild/web-prod-d9128a4e-front` โดยใช้โค้ดแอปจาก `d9128a4e` (ตัวเดียวกับ Production API และเว็บจริงก่อนหน้า) และแทนเฉพาะโฟลเดอร์ `apps/mobile/web/` ด้วยของ main `1f8909fb` (PR #474 เป็นงานเดียวที่แก้โฟลเดอร์นี้หลัง `d9128a4e` และรูปกับฟอนต์ที่หน้าแรกใช้มีอยู่แล้วใน `d9128a4e`) ใช้ `production.local.json` และ `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน bundle มี API แค่ `postdee-api.onrender.com` ไม่มีคำว่า STAGING และไม่มีโค้ดสติกเกอร์
- **Upload:** Cloudflare Pages `postdee-web` (deployment `880b81ba`) พร้อมไฟล์ `_headers`
- **ตรวจ:** `main.dart.js` ที่ build ได้ SHA-256 `95287d1f4922b73b…` เท่ากับที่เว็บจริงเสิร์ฟอยู่ก่อนอัปโหลด แปลว่าส่วนแอปไม่เปลี่ยน; `index.html`, `site/copy.js`, `site/site.css`, `site/site.js` และ `manifest.json` เท่ากับที่ขึ้น Staging ทุกไฟล์; หลังอัปโหลดราว 1 นาที `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟทุกไฟล์ตรงกับที่ build (หน้า HTML ที่สองโดเมนแรกต่างเฉพาะลิงก์อีเมลติดต่อสองจุดที่ระบบป้องกันอีเมลของโดเมนเข้ารหัสไว้และถอดกลับเป็น `mailto:` ในเบราว์เซอร์) พร้อม `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `postdee.app/` แสดงหน้าแรกภาษาไทย ไม่โหลดโค้ดแอป ไม่มี error, `postdee.app/app/` แสดงหน้าเข้าสู่ระบบไม่มีแถบ STAGING ไม่มี error, เปิด `postdee.app/#/calendar` แล้วไปที่ `/app/`, `app.postdee.link/` แสดงหน้าแรก
- **สิ่งที่ลูกค้าเห็นต่างจากเดิม:** เข้า `postdee.app` แล้วเจอหน้าแรกที่อธิบายบริการ แพ็กเกจ และคำถามที่พบบ่อยใน 4 ภาษา แทนหน้าเข้าสู่ระบบ ปุ่มเข้าสู่ระบบและเริ่มใช้ฟรีพาไป `/app/` ลิงก์เก่าแบบ `/#/...` ไปที่ `/app/` คนที่เคยล็อกอินไว้เห็นปุ่ม "เปิดแอป" เว็บแอปที่ติดตั้งไว้เปิดที่ `/app/`
- **ยังไม่ได้พิสูจน์:** เข้าสู่ระบบด้วยบัญชีจริงจาก `/app/` (ระบบล็อกอินไม่ได้แก้ และเจ้าของเคยเข้าสู่ระบบด้วย Google บน `postdee.app` สำเร็จเมื่อ 2 ธ.ค.) สมาชิกฟรีที่สมัครจากเว็บยังต้องยืนยันเบอร์ในแอปมือถือก่อนได้โพสต์ฟรี
- **ไม่ได้ทำ:** ไม่แตะ Production API, environment, Firebase, R2 CORS, DNS หรือการตั้งค่าโซน Cloudflare; เว็บยังซ่อนจากเครื่องมือค้นหา (`noindex`)
- **ย้อนกลับ:** rollback ใน Cloudflare Pages `postdee-web` ไปยัง deployment `9a4be10e` (build `d9128a4e`)

## ส่งรุ่น 2012 เข้าตรวจในการทดสอบแบบปิด - Alpha — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "อัปโหลด Google Play เลยเปิดเว็บไซต์แล้วก็เปิดไฟล์ไว้ให้ฉันดึงลากขึ้น"
- **อัปโหลด:** ผมเปิด Play Console ในเบราว์เซอร์ของแอป (บัญชีที่เข้าสู่ระบบไว้แล้ว) ที่แทร็ก "การทดสอบแบบปิด - Alpha" > สร้างรุ่นใหม่ (`releases/7`) และเปิด File Explorer ที่ `output/play-store/postdee-2012.aab` (sha256 `42ee6743…0a5` ตรงกับไฟล์ที่ build) เจ้าของลากไฟล์ลงเอง 179 MB
- **ตรวจว่า Play ได้ไฟล์จริง:** รุ่นแสดง App bundle `2012 (0.1.0)` API 24+ SDK เป้าหมาย 36 และ 2010 ถูกตั้งเป็น "ไม่รวม"; หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีข้อผิดพลาดหรือคำเตือน รองรับโทรศัพท์ 12,688 รุ่น (ไม่มีรุ่นที่หลุด) ขนาดติดตั้งใหม่ 82.7 MB
- **บันทึกประจำรุ่น (th เท่านั้น):** ส่งโพสต์และอัปโหลดเร็วขึ้น, กรรไกรตอนดูคลิป, ส่งคลิปหลายตอนในหน้าเดียวกับโพสต์ปกติ, สถิติโพสต์แยกตามบัญชีย้อนหลัง 90 วัน (แพ็กเกจแบบชำระเงิน), แจ้งเตือนเมื่อทีมงานตอบแชท, ฉบับร่างเก่าอัปโหลดคลิปใหม่เอง, แก้ข้อผิดพลาด
- **ส่งตรวจ:** เปิดตัวเต็มรูปแบบ 100% แล้วกด "ส่งการเปลี่ยนแปลง 1 รายการเข้ารับการตรวจสอบ" ราว 18:45 น. (11:45 UTC); ภาพรวมการเผยแพร่ขึ้น "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" และ Play ตรวจด่วนก่อนส่งให้คนตรวจ (ไม่เกิน 14 นาที)
- **ยังไม่ได้ทำ:** รอ Google อนุมัติ แล้วตรวจว่ามือถือของผู้ทดสอบ (POCO) อัปเดตจาก 2010 เป็น 2012 จาก Play; รุ่นถัดไปต้องใช้เลขมากกว่า 2012 และงานของ PR #470 (สติกเกอร์และรูปในแชท) ยังไม่อยู่ในรุ่นนี้และยังไม่อยู่บน Production API

## อัปเดตเว็บไซต์ Production เป็น main `d9128a4e` — 3 ธันวาคม 2026

- **ที่มา:** ผมถามว่า "ให้อัปเดตเว็บจริง postdee.app เป็นรุ่นใหม่ไหมครับ" เจ้าของตอบ "อัปเดตเลย"
- **Build:** จาก main `d9128a4e` (Merge PR #469, ตัวเดียวกับ Production API) ใน worktree `E:/PostDeeBuild/prod-2012` ด้วยค่า `production.local.json` และ `SENTRY_DSN` ว่าง ไม่ใส่ `POSTDEE_STAGING_BUILD`; ใน bundle ไม่มีคำว่า STAGING และมี API แค่ `postdee-api.onrender.com`
- **Upload:** Cloudflare Pages `postdee-web` (deployment `9a4be10e`) พร้อมไฟล์ `_headers`
- **ตรวจ:** `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 `95287d1f4922b73bfb219ce07185ba5e7bf92e4839c86e144fc51f8b475bf110` (เดิม `db15ca48…` จาก `79d414e1`) พร้อม `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY`; หน้าเข้าสู่ระบบของ `postdee.app` เปิดได้ ไม่มีแถบ STAGING และไม่มี error ใน console
- **สิ่งที่ลูกค้าเห็นต่างจากเดิม:** ถ้าไฟล์คลิปของฉบับร่างถูกลบไปแล้ว (#469) เว็บจะอัปโหลดคลิปใหม่ให้เองตอนกดส่ง; ส่วนของ #468 (ขอสิทธิ์แจ้งเตือนหลังส่งข้อความในแชท) มีผลเฉพาะแอปมือถือ
- **ยังไม่ได้พิสูจน์:** เข้าสู่ระบบด้วยบัญชีจริงบนเว็บและส่งฉบับร่างที่ไฟล์ถูกลบแล้ว (ต้องใช้บัญชีจริง)
- **ไม่ได้ทำ:** ไม่แตะ Firebase, R2 CORS, DNS, การตั้งค่าโซน Cloudflare หรือ environment
- **ย้อนกลับ:** rollback ใน Cloudflare Pages `postdee-web` ไปยัง deployment `33078305` (build `79d414e1`)

## อัปเดต Production API เป็น main `d9128a4e` (ลบไฟล์อัปโหลดที่ไม่ได้ใช้) และสร้างรุ่น 2012 — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของตอบเรื่อง deploy ขึ้น Production หลังสร้างรุ่น 2012 ว่า "ทำเลยยังไงคนตอนนี้ก็ไม่มีใครมาทดสอบหรอก" (รับความเสี่ยงข้อล่างแล้ว)
- **Production API:**
  - จุดย้อนกลับ: `dep-dc8fog7lot8c73aldq80` (`79d414e1`, deploy ที่เปิด `PUSH_SENDER=firebase`)
  - deploy [`dep-dc8hi0tg1s2s73a169q0`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dc8hi0tg1s2s73a169q0) จาก main `d9128a4e` (Merge PR #469) ด้วย `trigger_deploy` Live 3 ธ.ค. 14:25:31 น. (07:25:31 UTC)
  - ฝั่ง API ต่างจากรอบก่อน: PR #469 ปล่อยไฟล์ที่อัปโหลดเสร็จแล้วแต่ไม่ถูกใช้เกินราว 8 วันเข้าคิวลบ และตอบ `409 UPLOAD_MEDIA_EXPIRED` เมื่อส่งโพสต์ด้วยไฟล์ที่ถูกลบแล้ว; PR #468 แก้แต่แอป; ไม่มี environment variable ใหม่ ไม่ได้แก้ environment
  - migration: ใช้ `20261203120000_managed_upload_session_completed_index` สำเร็จ (57 migrations, "All migrations have been successfully applied") เพิ่มดัชนีอย่างเดียว ไม่แก้ข้อมูลเดิม
  - CI: GitHub Actions เริ่มไม่ได้ (`startup_failure`); PR #469 รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` (API 6,131 ผ่าน, audit 0 ช่องโหว่, Flutter 9,171 ผ่าน, analyze ไม่มีปัญหา); ยังติดค้าง `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมา
  - Staging รันโค้ดเดียวกันก่อน (`dep-dc8h4n7lot8c73apcib0`, `docs/STAGING.md`)
- **ผลตรวจหลัง deploy:** log `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` และ `Proxy chain shape` ตามเดิม; `/health` 200 และ `/ready` 200 (`database: ok`, `queue: ok`); ไม่มี log ระดับ error หรือ warn ถึง 07:35 UTC; รอบกวาดแรก 07:35:28 UTC ขึ้น `Unused uploads released { count: 3 }` (ไฟล์ค้าง 3 ไฟล์ถูกปล่อยเข้าคิวลบ)
- **ความเสี่ยงที่เจ้าของรับ:** แอปรุ่น 2010 และ 2011 อัปโหลดคลิปใหม่เองไม่ได้ ฉบับร่างที่อัปโหลดไว้นานกว่าราว 8 วันจะส่งไม่ได้ (`UPLOAD_MEDIA_EXPIRED`) จนกว่าผู้ทดสอบจะได้รุ่น 2012 หรือเลือกคลิปใหม่
- **AAB 2012 (เจ้าของอัปโหลดขึ้น Play เอง):**
  - สร้างจาก main `d9128a4e` ใน worktree แยก `E:/PostDeeBuild/prod-2012` ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2012` (เรียกจาก Bash แบบรุ่น 2010 และ 2011)
  - `com.postdee.postdee_mobile` versionCode 2012, versionName 0.1.0, เซ็นด้วย upload key (SHA-1 `42:1E:22:8A…`), sha256 `42ee6743bd3bfb42c6cc6d9f5cbaa7f355e053e4466e9214ee336d71450930a5`; สิทธิ์ใน manifest 11 รายการเท่ากับรุ่น 2011
  - สำเนา AAB, `mapping.txt` และ symbol อยู่ที่ `E:/PostDeeBuild/aab-prod-2012` (มี `SHA256SUMS.txt` และ `SOURCE.txt`) และไฟล์สำหรับลากอยู่ที่ `output/play-store/postdee-2012.aab`; ไฟล์กุญแจและ `production.local.json` ที่คัดลอกมาลบหลัง build แล้ว
  - เพิ่มจากรุ่น 2011 (`79d414e1`): ขอสิทธิ์แจ้งเตือนหลังส่งข้อความในแชทกับทีมงานและช่องแจ้งเตือน Android ที่มีชื่อ (#468), อัปโหลดคลิปใหม่เองตอนส่งถ้าไฟล์เดิมถูกลบ (#469)
  - รุ่น 2011 ไม่ต้องอัปโหลดแล้ว เพราะ 2012 รวมทุกอย่างของ 2011 ไว้; รุ่นถัดไปต้องใช้เลขมากกว่า 2012
- **ย้อนกลับ:** deploy `79d414e1` อีกครั้ง (`dep-dc8fog7lot8c73aldq80`); ดัชนีใหม่ไม่กระทบโค้ดเก่า จึงไม่ต้องย้อนฐานข้อมูล แต่ไฟล์ที่ถูกลบไปแล้วเอาคืนไม่ได้

## เปิดขายแพ็กเกจรายเดือนใน Google Play และชุดบัญชีเพิ่มครบ 14 ประเทศ — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "ทำให้เรียบร้อยเลยแล้วก็อยากให้ปรับเพิ่มอย่างละ20 บาทแต่ไทยก็เป็นราคาปกติ" (เรื่องชุดบัญชีเพิ่ม) แล้วสั่ง "ทำให้เรียบร้อยเลย" กับ 4 ขั้นที่ผมเสนอ: เปิดใช้แพ็กเกจรายเดือน, เพิ่ม 4 ประเทศ, ต่อการแจ้งเตือนแบบเรียลไทม์ของ Google และซื้อจริงหนึ่งครั้งบน POCO แล้วขอคืนเงิน
- **ทำใน Play Console (เบราว์เซอร์ของแอป Claude, บัญชีนักพัฒนาของเจ้าของ):**
  - ชุดบัญชีเพิ่ม 1–9 (`postdee_extra_sets_N_monthly`, base plan `monthly`): เพิ่มกาตาร์ คูเวต ศรีลังกา และสหรัฐอาหรับเอมิเรตส์ รวม 14 ประเทศ; ตั้งราคาทุกประเทศยกเว้นไทยจากราคาไทย + 20 บาท ให้ Google แปลงเป็นสกุลเงินของแต่ละประเทศ (รวมภาษีแล้ว); ราคาไทยไม่เปลี่ยน; บันทึกแล้วกดเปิดใช้งาน
  - Starter, Pro และ Business รายเดือน (base plan `monthly`): กดเปิดใช้งานอย่างเดียว ราคาไม่เปลี่ยน (ไทย 199/299/399 บาท ต่างประเทศยังเป็นไทย + 50 บาทตามหัวข้อ 29 พ.ย.) ครบ 14 ประเทศอยู่แล้ว
  - base plan `yearly` ของ Starter, Pro และ Business ไม่ได้แตะ ยังปิดอยู่ตามการตัดสินใจขายเฉพาะรายเดือน; ไม่ได้ลบสินค้าใด
  - หน้ารายการการสมัครใช้บริการตอนนี้: รายเดือนทั้ง 12 ตัวขึ้น "แพ็กเกจเริ่มต้นที่ใช้งานอยู่ 1", รายปีทั้ง 3 ตัวขึ้น 0
- **ราคาชุดบัญชีเพิ่มหลังปรับ** (อ่านกลับจาก Play ผ่าน RevenueCat ทุกชุดเป็น `ACTIVE` และมี 14 ประเทศ):

  | ชุด | ไทย | ฐานต่างประเทศ | กัมพูชา | นิวซีแลนด์ | ฟิลิปปินส์ | มาเลเซีย | สิงคโปร์ | ออสเตรเลีย | อินโดนีเซีย | เมียนมา | เวียดนาม | กาตาร์ | คูเวต | ศรีลังกา | สหรัฐอาหรับเอมิเรตส์ |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
  | 1 | 99 | 119 | USD 3.49 | NZD 7.49 | PHP 250 | MYR 15.99 | SGD 4.98 | AUD 5.99 | IDR 65,000 | MMK 7,000 | VND 92,000 | QAR 13 | USD 3.49 | LKR 1,175 | AED 13.99 |
  | 2 | 188 | 208 | USD 5.99 | NZD 12.99 | PHP 440 | MYR 27.99 | SGD 8.49 | AUD 9.99 | IDR 109,000 | MMK 13,000 | VND 161,000 | QAR 22 | USD 5.99 | LKR 2,050 | AED 23.99 |
  | 3 | 267 | 287 | USD 8.49 | NZD 17.99 | PHP 605 | MYR 37.99 | SGD 11.98 | AUD 13.99 | IDR 159,000 | MMK 18,000 | VND 222,000 | QAR 31 | USD 8.49 | LKR 2,825 | AED 32.99 |
  | 4 | 346 | 366 | USD 10.99 | NZD 22.99 | PHP 775 | MYR 48.99 | SGD 14.99 | AUD 17.99 | IDR 199,000 | MMK 23,000 | VND 283,000 | QAR 39 | USD 10.99 | LKR 3,575 | AED 41.99 |
  | 5 | 425 | 445 | USD 12.99 | NZD 27.99 | PHP 940 | MYR 58.99 | SGD 18.98 | AUD 21.99 | IDR 239,000 | MMK 28,000 | VND 344,000 | QAR 48 | USD 12.99 | LKR 4,350 | AED 50.99 |
  | 6 | 504 | 524 | USD 14.99 | NZD 32.99 | PHP 1,100 | MYR 69.99 | SGD 21.98 | AUD 25.99 | IDR 289,000 | MMK 32,000 | VND 405,000 | QAR 56 | USD 14.99 | LKR 5,125 | AED 58.99 |
  | 7 | 583 | 603 | USD 17.99 | NZD 37.99 | PHP 1,250 | MYR 79.99 | SGD 24.99 | AUD 29.99 | IDR 329,000 | MMK 37,000 | VND 467,000 | QAR 65 | USD 17.99 | LKR 5,900 | AED 67.99 |
  | 8 | 662 | 682 | USD 19.99 | NZD 42.99 | PHP 1,450 | MYR 89.99 | SGD 27.99 | AUD 32.99 | IDR 369,000 | MMK 42,000 | VND 528,000 | QAR 73 | USD 19.99 | LKR 6,675 | AED 76.99 |
  | 9 | 741 | 761 | USD 21.99 | NZD 47.99 | PHP 1,600 | MYR 99.99 | SGD 31.98 | AUD 36.99 | IDR 409,000 | MMK 47,000 | VND 590,000 | QAR 82 | USD 21.99 | LKR 7,475 | AED 85.99 |

  - กัมพูชาและคูเวตขายเป็นดอลลาร์สหรัฐ; บางช่องไม่ขยับจากเดิมเพราะ +20 บาทน้อยกว่าขั้นราคามาตรฐานที่ Google ปัด (เช่น ชุด 5 กัมพูชายังเป็น USD 12.99)
  - ราคาไทยของทุกชุดอ่านกลับแล้วตรงกับเดิม
- **RevenueCat:** ตรวจกุญแจ Google Play ของแอป `appeb4bfab255` ผ่านครบ 3 ข้อแล้ว รวมข้อ "ตรวจการซื้อการสมัครใช้บริการ" ที่ค้างตั้งแต่ 1 ธ.ค.; `get-product-store-state` ของ Starter รายเดือนเห็น base plan `monthly` เป็น `ACTIVE` ครบ 14 ประเทศ
- **การแจ้งเตือนแบบเรียลไทม์ของ Google (RTDN) ต่อแล้ว:** เจ้าของเข้าสู่ระบบ RevenueCat ในเบราว์เซอร์ของตัวเองไม่ได้ จึงสั่ง "ควบคุมบนคอมฉันก็ได้" ผมใช้ Chrome ของเจ้าของ (RevenueCat และ Google Cloud ที่ล็อกอินอยู่แล้ว ไม่ได้พิมพ์รหัสผ่านใด)
  - RevenueCat "Connect to Google" สร้าง topic `projects/postdee-3c163/topics/Play-Store-Notifications` แต่รอบแรกขึ้นว่า service account ไม่มีสิทธิ์เพิ่ม Google Play เป็นผู้ส่ง
  - ใน Google Cloud (โปรเจกต์ `postdee-3c163`) ให้สิทธิ์เฉพาะ topic นี้ ไม่แตะสิทธิ์ระดับโปรเจกต์: `google-play-developer-notifications@system.gserviceaccount.com` ได้ Pub/Sub Publisher และ `revenuecat-play@postdee-3c163.iam.gserviceaccount.com` ได้ Pub/Sub Admin (RevenueCat ต้องตั้งสิทธิ์ของ topic เอง); กดใหม่แล้วขึ้น "Successfully connected to Google"
  - Play Console "การตั้งค่าการสร้างรายได้": เปิด "เปิดการแจ้งเตือนแบบเรียลไทม์", ใส่ topic ข้างบน, เลือก "การสมัครใช้บริการ การซื้อที่เป็นโมฆะ และผลิตภัณฑ์แบบเรียกเก็บเงินครั้งเดียวทั้งหมด", บันทึก แล้วกด "ส่งการแจ้งเตือนทดสอบ"; RevenueCat ขึ้น "Last received 2026-12-03, 7:31 a.m. UTC"
  - ไม่ได้เปิด "Track new purchases from server-to-server notifications" ของ RevenueCat (แอปรายงานการซื้อผ่าน SDK อยู่แล้ว)
  - ย้อนกลับ: กด "Disconnect from Google" ใน RevenueCat และปิดการแจ้งเตือนใน Play Console; ถอดสิทธิ์สองรายการนี้ออกจาก topic ได้ในหน้า Pub/Sub
- **ซื้อจริงแล้วคืนเงิน:** ทำแล้ววันเดียวกัน ผ่านทั้งได้สิทธิ์และถอนสิทธิ์ ดูหัวข้อ "ซื้อจริงครั้งแรกบน Google Play แล้วคืนเงิน" ด้านบน (หน้า "การทดสอบใบอนุญาต" ของบัญชีนักพัฒนายังไม่มีรายชื่อผู้ทดสอบใบอนุญาต)
- **ผลต่อผู้ใช้:** แอปรุ่นที่ติดตั้งจาก Play (ซึ่งเปิด `ENABLE_REVENUECAT_BILLING` ไว้แล้ว) จะเห็นราคาและกดซื้อแพ็กเกจรายเดือนกับชุดบัญชีเพิ่มได้จริงตั้งแต่ตอนนี้ ผู้ทดสอบแบบปิดที่ซื้อจะถูกเก็บเงินจริง ยกเว้นบัญชีที่อยู่ในรายชื่อผู้ทดสอบใบอนุญาต
- **ย้อนกลับ:** ใน Play Console เปิดแพ็กเกจเริ่มต้นแล้วกด "ปิดใช้งาน" (คนที่ซื้อไปแล้วยังใช้ต่อจนจบรอบ); ราคาแก้กลับได้ด้วย "Set prices" แต่ราคาใหม่ใช้กับผู้ซื้อใหม่เท่านั้น

## เปิดแจ้งเตือนจริง (`PUSH_SENDER=firebase`) และพา `www.postdee.app` ไป `postdee.app` — 3 ธันวาคม 2026

- **แจ้งเตือน:** เจ้าของเปลี่ยน `PUSH_SENDER` จาก `mock` เป็น `firebase` เองใน Render Dashboard ตามขั้นที่ผมบอก (การแก้ environment ของ Production ผ่านเครื่องมือของผมถูกปฏิเสธ จึงให้เจ้าของทำเอง) ใช้ `FIREBASE_SERVICE_ACCOUNT_JSON` ที่มีอยู่แล้ว
  - deploy `dep-dc8fog7lot8c73aldq80` (main `79d414e1` เดิม ไม่ได้เปลี่ยนโค้ด) Live 05:22 UTC; log ปกติ (`PostDee API listening on port 10000`) ไม่มี error; `/health` 200
  - ทดสอบบน POCO M6 Pro ด้วยแอปจาก Google Play (รุ่น 2010): ส่งข้อความในแชทกับทีมงาน แอปไปอยู่เบื้องหลัง ตอบ "ทดสอบ" จากหน้าแอดมินตอน 12:42 น. แจ้งเตือน "ทีมงาน PostDee ตอบกลับแล้ว" ขึ้นภายในไม่กี่วินาที แตะแล้วเปิดหน้าแชทที่มีคำตอบ
  - เครื่องนี้ไม่เคยได้รับคำขอสิทธิ์แจ้งเตือน เพราะยังไม่เคยโพสต์และไม่เคยกดกระดิ่ง ผมเลยกดกระดิ่งแล้วกด "อนุญาต" ก่อนทดสอบ; การขอสิทธิ์หลังส่งแชทแก้ใน PR #468 (ถึงลูกค้าเมื่อออกแอปรุ่นถัดไป)
  - `render.yaml` ตั้ง `PUSH_SENDER: firebase` ตรงกันแล้ว (เดิม `mock` ซึ่งถ้า sync Blueprint จะปิดแจ้งเตือนกลับ) ถ้าต้องปิด ให้ตั้งกลับเป็น `mock`
- **โดเมน:** ตั้งให้ `www.postdee.app` พาไป `postdee.app` แล้ว ตรวจด้วย curl ว่าได้คำตอบ redirect ไป `https://postdee.app`

## อัปเดต Production API และเว็บไซต์เป็น main `79d414e1` และสร้างรุ่น 2011 (ผลตรวจความปลอดภัยรอบ 4 และหน้าแอดมินชุด 1 ถึง 3) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของให้ทำงานแก้ผลตรวจรอบ 4 ต่อจาก session ที่เครดิตหมด แล้วสั่งก่อนเข้านอน "ไล่ทำอันนี้ต่อให้เสร็จครบทุกอย่างเลยอะไรที่คุณต้องขออนุมัติฉันอนุมัติล่วงหน้าเลยนะ" และ "ถ้ามีอะไรที่ต้องให้ฉันเป็นคนทำคุณก็เลื่อนงานนั้นแล้วก็ไปทำอย่างอื่นให้มันเสร็จก่อน" ความอนุมัตินี้ใช้กับงานคืนนี้เท่านั้น ผมทำตามลำดับ API ก่อนแอป และหยุดได้ถ้ามีอะไรกระทบลูกค้า
- **Production API:**
  - จุดย้อนกลับ: `dep-dc7gijt6e07s73f3v8f0` (`54c728e0`, 2 ธ.ค.)
  - deploy [`dep-dc88qb7b9u1s73fvkneg`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dc88qb7b9u1s73fvkneg) จาก main `79d414e1` (Merge PR #465) ด้วย `trigger_deploy` (ตรวจ `git ls-remote` ก่อนกดว่า main คือ `79d414e1`) Live 3 ธ.ค. 04:29:11 น. (2 ธ.ค. 21:29:11 UTC)
  - ฝั่ง API ต่างจากรอบก่อน: ยกเลิกลายน้ำอัตโนมัติ (#434), `websocket-driver` 0.8.3 (#437), คำตอบแชตช่วยเหลือเรียงตามข้อความ (#444), ยอดวิวแยกตามบัญชี รูปปก และช่วง 90 วัน (#451, #454, #457), หน้าแอดมินต้นทุนและกำไร รายได้ การเติบโต ตรวจสุขภาพระบบ ค้นหาสมาชิก โน้ต และประวัติการทำงาน (#456, #460, #462), ข้อแก้จากการเดินทดสอบบน POCO (#461) และชุดแก้ผลตรวจรอบ 4 (#463, #465); ไม่มี environment variable ใหม่ ไม่ได้แก้ environment
  - migration: ใช้ `20261202120000_admin_cost_settings` และ `20261203100000_admin_notes_action_log` สำเร็จ (56 migrations, "All migrations have been successfully applied"): ตารางใหม่ของหน้าแอดมิน (`AdminCostSetting`, `AdminMemberNote`, `AdminActionLog`) และดัชนี `User(createdAt, id)` ไม่แก้ข้อมูลสมาชิกเดิม
  - CI: GitHub Actions เริ่มไม่ได้ (`startup_failure` ไม่มี job); tree ของ `79d414e1` เท่ากับ head `86436c39` ของ PR #465 ที่รันครบทุกขั้นของ `ci.yml` ในเครื่อง (API 6,123 ผ่าน, audit 0 ช่องโหว่, Flutter 9,162 ผ่าน, analyze ไม่มีปัญหา); ยังติดค้าง `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมา
  - Staging รันโค้ดเดียวกันก่อน (`dep-dc88l359el5s73ffodp0`) และแอป Staging 12303 ผ่านการตรวจบน emulator (`docs/STAGING.md`)
- **ผลตรวจหลัง deploy:**
  - log: `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`
  - `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`)
  - `/posts`, `/publishing/readiness` ไม่มี token ได้ 401, `POST /ai-edits/prepare` ได้ 410
  - `/privacy`, `/terms`, `/account-deletion`, `/admin` ได้ 200 HTML
  - `Proxy chain shape`: `{"forwardedEntries":2,"fromRight":["public","public"],"peer":"private","resolved":2,"edgeClient":{"cf-connecting-ip":2,"true-client-ip":2}}` ผ่าน
  - เฝ้าดู log หลัง Live (ถึง 21:39 UTC, 10 นาที): ไม่มีบรรทัด error, exception, failed, crash หรือ warn; `/health` ยัง 200
- **เว็บไซต์ Production:** build จาก `79d414e1` (ค่า `production.local.json`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web` (deployment `33078305`) พร้อมไฟล์ `_headers`; `postdee.app`, `app.postdee.link` และ `postdee-web.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 `db15ca481b6667679da3c273f66acd960cd0e19e67a90a3028f20055f2ad85cd` (เดิม `840758fb…` จาก `b9482321`) พร้อม `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`; ใน bundle ไม่มีคำว่า STAGING และมี API แค่ `postdee-api.onrender.com`; หน้าเข้าสู่ระบบของ `postdee.app` เปิดได้ ไม่มีแถบ STAGING และไม่มี error ใน console
- **AAB 2011 (ยังไม่ได้อัปโหลดขึ้น Play):**
  - สร้างจาก main `79d414e1` ใน worktree แยก `E:/PostDeeBuild/prod-2011` (detached ที่ commit นั้น, `.tools` เป็น junction ไปยัง SDK ของ root checkout) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2011`; รอบแรกที่เรียกผ่าน PowerShell พร้อม `*>` จบ exit 1 เพราะ PowerShell 5.1 นับคำเตือน Kotlin Gradle Plugin ของ Gradle เป็น error จึงรันใหม่จาก Bash (`powershell.exe -File … > log 2>&1`) แบบเดียวกับรุ่น 2010 และผ่าน
  - `com.postdee.postdee_mobile` versionCode 2011, versionName 0.1.0, เซ็นด้วย upload key (SHA-1 `42:1E:22:8A…`), sha256 `d87947b741ea498c78ac8898b460551439a227157c3d15601f1f5d815f0dee4c`, ขนาด 171 MB
  - `resources.txt`: `bool:com_crashlytics_RequireBuildId` "reachable from keep xml file"; สิทธิ์ใน manifest ที่รวมแล้ว 11 รายการเท่ากับรุ่น 2010 ไม่มี `AD_ID`
  - สำเนา AAB, `mapping.txt` และ symbol อยู่ที่ `E:/PostDeeBuild/aab-prod-2011` และไฟล์สำหรับลากอยู่ที่ `output/play-store/postdee-2011.aab`; ไฟล์กุญแจและ `production.local.json` ที่คัดลอกมาลบหลัง build แล้ว และถอด junction `.tools` แบบลิงก์
  - ในรุ่นนี้ (เทียบกับ 2010, โค้ดแอป `9ecdb780`): ส่งชุดคลิปในหน้าเดียวกับโพสต์เดียว (#448 ถึง #450), โพสต์เร็วขึ้นด้วยไฟล์ระดับ 1080p ไฟล์เดียว อัปโหลด 3 ส่วนพร้อมกัน และเตรียมคลิปถัดไประหว่างอัปโหลด (#441, #443), ตัดและเรนเดอร์บนเครื่องเร็วขึ้น (#442), กรรไกรในหน้าดูคลิปเปิดตัวตัดต่อ (#435, #440), ยกเลิกลายน้ำอัตโนมัติ (#434, #447), สถิติโพสต์แยกตามบัญชี รูปปก และช่วง 90 วัน (#451 ถึง #457), ข้อความแจ้งแบบแถบลอยเดียวและเลิกไอคอนตกแต่ง (#426, #428, #429), ข้อแก้จากการเดินทดสอบบน POCO (#461) และชุดแก้ผลตรวจรอบ 4 (#463, #465); ไม่มี dependency ใหม่ใน `pubspec.yaml` / `pubspec.lock`
  - ยังไม่ได้ทำ: อัปโหลดขึ้น Play Console (เจ้าของลากไฟล์เอง เพราะเครื่องมืออัปโหลดของเบราว์เซอร์รับไม่เกิน 10 MB), สร้างรุ่นในแทร็กการทดสอบแบบปิด, ส่งตรวจ และตรวจ App Bundle Explorer หลังอัปโหลด
- **ไม่ได้ทำ:** ไม่แตะ environment, Firebase, App Check, ราคาและ base plan ใน Play, ข้อมูลหน้าร้าน หรือผู้ทดสอบ; ไม่ได้โพสต์จริงบน Production; ไม่ได้เปิดการล้างกลุ่มบัญชีที่ไม่ใช้ (`SOCIAL_GROUP_CLEANUP` ยัง `off`)
- **ย้อนกลับ:** deploy `54c728e0` อีกครั้ง (`dep-dc7gijt6e07s73f3v8f0`); migration ทั้งสองเพิ่มแค่ตารางและดัชนีใหม่ที่โค้ดเก่าไม่อ่าน จึงไม่ต้องย้อนฐานข้อมูล; เว็บไซต์ย้อนได้ด้วย rollback ใน Cloudflare Pages ไปยัง deployment ก่อนหน้า (build `b9482321`)

## เว็บไซต์ Production ย้ายมาอยู่ที่ `postdee.app` — 2 ธันวาคม 2026

- **ที่มา:** เจ้าของอยากได้ชื่อเว็บที่เข้ากับเว็บไซต์มากกว่า `postdee.link` ขอ `postd.app` แต่ถูกจดไปแล้ว (Squarespace, 14 พ.ย. 2025 ถึง 14 พ.ย. 2027) จึงซื้อ `postdee.app` แทน แล้วสั่ง "ใช่ ย้ายไปเลย" ให้ `postdee.app` เป็นที่อยู่หลักของเว็บไซต์
- **ซื้อโดเมน:** เจ้าของกด Register เองใน Cloudflare Registrar ($8.20 ปีแรก, ต่ออายุ $14.20/ปี, บัตรที่ผูกไว้) ผมพาไปถึงหน้าชำระเงินเท่านั้น; API ยืนยัน `status: active`, หมดอายุ 2027-12-01T19:56Z, `auto_renew: true`, `privacy_mode: redaction`, `locked: true`; zone `postdee.app` อยู่บัญชีเดียวกับ `postdee.link` (nameserver `anahi`/`vicky.ns.cloudflare.com`)
- **สิ่งที่แก้ (ทั้งหมดผ่าน Cloudflare API และ Firebase console):**
  - Cloudflare Pages `postdee-web`: เพิ่ม custom domain `postdee.app` (active ภายในราว 1 นาที, ใบรับรองจาก Google); DNS `postdee.app` CNAME → `postdee-web.pages.dev` แบบ proxied
  - Zone `postdee.app`: Browser Cache TTL จาก 4 ชั่วโมง (ค่าเริ่มของ zone ใหม่) เป็น "Respect Existing Headers" ให้เหมือน `postdee.link` เพราะก่อนแก้ `main.dart.js` ออกไปพร้อม `max-age=14400` ซึ่งทำให้เบราว์เซอร์จำเว็บรุ่นเก่าไว้ได้ 4 ชั่วโมง
  - Firebase `postdee-3c163` > Authentication > Authorized domains: เพิ่ม `postdee.app` (Custom)
  - R2 ถัง `postdee` กฎ CORS `postdee-website-uploads`: เพิ่ม `https://postdee.app` (คง `https://app.postdee.link` และ `https://postdee-web.pages.dev`)
  - ไม่แก้: API (ใช้ `cors()` รับทุก origin), environment, Render, `app.postdee.link` (ยังเปิดเว็บเดียวกัน), zone `postdee.link`, ลิงก์ร้าน `postdee.link`
- **ผลตรวจ:**
  - `https://postdee.app/` 200; `main.dart.js` SHA-256 ขึ้นต้น `840758fb4843036b` เท่ากับ `app.postdee.link` (build main `b9482321`); `/` และ `main.dart.js` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`, `x-content-type-options: nosniff`; ใน bundle มีแต่ Firebase `postdee-3c163` และ API `postdee-api.onrender.com`
  - หน้าเข้าสู่ระบบขึ้นในเบราว์เซอร์ ไม่มีแถบ STAGING; กดปุ่ม Google แล้วหน้าเว็บเปิด popup ไป `postdee-3c163.firebaseapp.com` (เบราว์เซอร์ของผมกันไว้ จึงไม่ได้ล็อกอินจริง); config สาธารณะของ Firebase (`identitytoolkit/v1/projects`) มี `postdee.app` ใน `authorizedDomains`
  - CORS ของ R2: preflight `PUT` จาก `https://postdee.app` และ `https://app.postdee.link` ได้ 204 พร้อม `Access-Control-Allow-Origin` ตรง origin; origin อื่นได้ 403
- **ยังไม่ได้พิสูจน์:** ล็อกอินบัญชีจริงและอัปโหลดคลิปจริงบน `postdee.app`; `www.postdee.app` ยังไม่ได้ตั้ง; เว็บยังเป็น build `b9482321` (ยังไม่มีงานแอปที่ merge หลังจากนั้น) และยังซ่อนจากเครื่องมือค้นหา (`noindex`)
- **ย้อนกลับ:** ลบ custom domain `postdee.app` ออกจาก `postdee-web` และลบ CNAME; เอา `postdee.app` ออกจาก Firebase authorized domains และจากกฎ CORS; `app.postdee.link` ใช้ต่อได้ตลอด

## อัปเดต Production API เป็น main `54c728e0`: สีหน้า Store link อ่านง่ายขึ้น — 2 ธันวาคม 2026

- **ที่มา:** ชุดตรวจหน้า Store link ด้วยเบราว์เซอร์จริง (PR #427, `docs/STORE_LINK_BROWSER_CHECKS.md`) พบตัวหนังสือตัดกับพื้นไม่ถึง 4.5:1 ใน 6 แบบ เจ้าของสั่ง "ปรับสีเลย" แล้ว "เตรียมเลย" ผมสรุปผลตรวจก่อนปล่อย (พร้อม) และเจ้าของอนุมัติ "อนุมัติ อัปเลย"
- **Production API:**
  - จุดย้อนกลับ: `dep-dc77hleq1p3s73e8l81g` (`b9482321`, 1 ธ.ค.)
  - deploy [`dep-dc7gijt6e07s73f3v8f0`](https://dashboard.render.com/web/srv-d8uf2sbtqb8s73b6ptmg/deploys/dep-dc7gijt6e07s73f3v8f0) จาก main `54c728e0` (Merge PR #430) ด้วย `trigger_deploy` (ตรวจ `git ls-remote` ก่อนกดว่า main คือ `54c728e0`) Live 2 ธ.ค. 00:54:01 น. (1 ธ.ค. 17:54:01 UTC)
  - ฝั่ง API ต่างจากรอบก่อนเฉพาะหน้า Store link (PR #427: เลิกทำป้าย "โปรวันนี้" จาง 86%, ธีม shop/garden/cards เข้มขึ้น, แถบหัวของเลย์เอาต์ริบบิ้นจางลงเหลือ 8% เมื่อตัวหนังสืออ่านยาก) กับไฟล์เทสต์ `renderConfig.test.ts`; `render.yaml` เปลี่ยนใน PR #421 แค่จดค่าที่ตั้งไว้แล้วบน Dashboard (Blueprint ไม่ sync อัตโนมัติ) ไม่มี key ใหม่ ไม่ได้แก้ environment
  - งานแอป (PR #422, #426, #428, #429) อยู่ใน main นี้ด้วยแต่ไม่กระทบเซิร์ฟเวอร์ ไปถึงลูกค้ากับแอปรุ่นถัดไป
  - CI: GitHub Actions เริ่มไม่ได้เพราะติดค่าบริการ (`startup_failure` ไม่มี job, run `46704377303`); tree ของ `54c728e0` เท่ากับ head `6ffbfecc` ของ PR #430 ที่รันครบทุกขั้นของ `ci.yml` ในเครื่อง (API 5,691 ผ่าน, Flutter +8850 ผ่าน) และชุดตรวจเบราว์เซอร์ 910/910 ผ่านบนโค้ด Store link เดียวกัน; ยังติดค้าง `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมา
  - migration: ไม่มีใหม่ (54 migrations, "No pending migrations to apply.")
  - Staging รันโค้ดเดียวกัน (`d7e41d28`, `dep-dc7g7ju1egvs73c8gf5g`) และหน้าร้านทดสอบแสดงสไตล์ใหม่
- **ผลตรวจหลัง deploy:**
  - log: `Social publishing startup: mode=enabled; publisher=postproxy`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`
  - `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`)
  - `/posts`, `/publishing/readiness`, `/post-stats/summary` ไม่มี token ได้ 401, `POST /ai-edits/prepare` ได้ 410
  - `/privacy`, `/terms`, `/account-deletion`, `/admin` ได้ 200 HTML; `https://postdee.link/profile-fonts/anuphan-regular.ttf` 200; ลิงก์ร้านที่ไม่มีอยู่ได้ 404
  - `Proxy chain shape`: `{"forwardedEntries":2,"fromRight":["public","public"],"peer":"private","resolved":2,"edgeClient":{"cf-connecting-ip":2,"true-client-ip":2}}` ผ่าน
  - เฝ้าดู 11 นาทีหลัง Live (ถึง 18:05 UTC): ไม่มีบรรทัด error, exception, failed, crash หรือ warn ใน log; `/health` ยัง 200 และ deploy ยัง Live
- **ไม่ได้ทำ:** ไม่แตะ environment, ฐานข้อมูล, เว็บไซต์ Production (`app.postdee.link` ยังเป็น build `b9482321`) หรือ Google Play; ไม่ได้เปิดหน้าร้านจริงบน Production ดูด้วยตา (ไม่รู้ชื่อร้านที่เผยแพร่อยู่ และไม่อ่านข้อมูลลูกค้าจากฐานข้อมูล)
- **ย้อนกลับ:** deploy `b9482321` อีกครั้ง (`dep-dc77hleq1p3s73e8l81g`) ไม่มี migration ต้องย้อน

## สร้างรุ่น 2010 (แถบหน้าสร้างโพสต์) และส่งเข้าการทดสอบแบบปิด — 1 ธันวาคม 2026

- **ที่มา:**
  - เจ้าของถาม session หนึ่งว่ามีอะไรที่ทำแล้วแต่ยังไม่ได้อัปเดต แล้วตอบ "Yes, both" (เว็บไซต์ Production และแอปรุ่นใหม่) session นั้น build รุ่น 2010 และเปิดหน้าสร้างรุ่นให้ เจ้าของลากไฟล์แล้วตอบ "Uploaded" แต่ session นั้นใช้งานเต็มโควตาก่อนจะทำต่อ
  - ใน session ใหม่ เจ้าของสั่ง "อัปเดตแอปมือถือให้หน่อยตอนนี้น่าเป็น2010นะลองเช็คดูให้หน่อย" ผมพบว่าไฟล์รอบแรกไม่เข้า Play: คลังมีแค่ 2004 ถึง 2009 และรุ่นร่างว่าง เจ้าของลากไฟล์อีกครั้ง ("อัปโหลดแล้ว") และสั่งส่งตรวจ ("ส่งเลย")
- **AAB 2010:**
  - สร้างจาก main `34893fec` (tree `3cba13f3`) ใน worktree แยก `E:/PostDeeBuild/prod-2010` ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2010` โค้ดแอปเท่ากับ main `9ecdb780` (PR #421) ส่วนที่ต่างคือเอกสาร (#424)
  - `com.postdee.postdee_mobile` versionCode 2010, versionName 0.1.0, เซ็นด้วย upload key (SHA-1 `42:1E:22:8A…`), sha256 `be9d69b3a6bae84219b166fb0d56c181dc1fabf9f414f65afe50edebe678242d`, ขนาด 170 MB
  - `resources.txt`: `bool:com_crashlytics_RequireBuildId` "reachable from keep xml file"
  - สำเนา AAB, mapping และ symbol อยู่ที่ `E:/PostDeeBuild/aab-prod-2010` และไฟล์สำหรับลากอยู่ที่ `output/play-store/postdee-2010.aab` ไฟล์กุญแจและ `production.local.json` ที่คัดลอกมาลบหลัง build แล้ว
- **ในรุ่นนี้ (เทียบกับ 2009):**
  - ผู้ทดสอบเห็น: แถบด้านบนของหน้าสร้างโพสต์ไม่ขยายกลับเองระหว่างเลื่อนลง จะกลับมาเต็มเมื่อเลื่อนขึ้นเท่านั้น (PR #422)
  - ภาษาญี่ปุ่นเลือกได้เฉพาะแอป Staging (`AppConfig.isStagingBuild`) รุ่น Production ยังซ่อนไว้
  - `apps/mobile/android`, `pubspec.yaml` และ `pubspec.lock` ไม่เปลี่ยนตั้งแต่ 2009 และ API ต่างจาก 2009 แค่ไฟล์เทสต์ (`renderConfig.test.ts`) จึงไม่ต้อง deploy Production API ก่อน
- **Play Console (ทำในเบราว์เซอร์ของแอป Claude ที่เจ้าของล็อกอินไว้):**
  - ใช้รุ่นร่างว่างที่ไม่มีชื่อบนแทร็ก "การทดสอบแบบปิด - Alpha" (releases/6) เจ้าของอัปโหลด `postdee-2010.aab` เอง (20:42 น.) ชื่อรุ่น `2010 (0.1.0)` บันทึกประจำรุ่นภาษาไทย (`th`) 1 ข้อ: "หน้าสร้างโพสต์: แถบด้านบนไม่ขยายกลับเองระหว่างเลื่อนลง จะกลับมาเต็มเมื่อเลื่อนขึ้นเท่านั้น"
  - หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับไม่หายไป (โทรศัพท์ 12,669) ขนาดติดตั้งใหม่ 82.6 MB (มากกว่ารุ่นก่อน 983 B) ขนาดอัปเดต 1.59 MB เปิดตัว 100% และ 2009 ไม่รวมอยู่ในรุ่นนี้
  - App Bundle Explorer: สิทธิ์ 12 รายการเท่าเดิม ไม่มี `AD_ID`, SDK เป้าหมาย 36, API 24+, ABI arm64-v8a, armeabi-v7a และ x86_64, รองรับหน้าหน่วยความจำ 16 KB
  - ส่ง 1 รายการเข้ารับการตรวจจากภาพรวมการเผยแพร่ สถานะ "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (ตรวจด่วนก่อนไม่เกิน 14 นาที แล้วตรวจเนื้อหา)
- **ยังไม่ได้ตรวจ:** แอปจาก Play บนมือถือจริง (ไม่มีเครื่องต่อ adb ตอนส่ง) ต้องรอ Google อนุมัติก่อน
- **ไม่ได้แตะ:** Production API และ environment, การเปิดระบบโพสต์, App Check, Firebase, ราคาและ base plan ใน Play, ข้อมูลหน้าร้าน, ผู้ทดสอบ

## ตั้งกุญแจ Google Play และ webhook Production ของระบบรับเงิน (ยังไม่เปิดขาย) — 1 ธันวาคม 2026

- **ที่มา:**
  - ผมแจ้ง 4 ขั้นที่เหลือก่อนเปิดขายตามหัวข้อ "ตั้งระบบรับเงินบน Google Play" ข้างล่าง เจ้าของถาม "ทำให้ไม่ได้หรอ" แล้วตอบ "Start now"
  - ต่อมาเจ้าของสั่ง "ทำให้ฉันเลยควบคุมคอมฉันเลยแล้วก็ทำเลย"
  - งานที่เป็นกุญแจลับเจ้าของทำเอง คือเลือกไฟล์กุญแจและวางรหัส webhook ส่วนการซื้อทดสอบต้องใช้เงินของเจ้าของ
- **Google Cloud (โปรเจกต์ `postdee-3c163`, ทำในเบราว์เซอร์ของแอป Claude):**
  - เปิด Google Play Android Developer API และ Google Play Developer Reporting API (Cloud Pub/Sub API เปิดอยู่แล้ว)
  - สร้าง service account `revenuecat-play@postdee-3c163.iam.gserviceaccount.com` ชื่อ "RevenueCat Play" บทบาท Pub/Sub Editor และ Monitoring Viewer
  - สร้างกุญแจ JSON หนึ่งชุด ไฟล์ลงที่โฟลเดอร์ Downloads โดยผมไม่ได้เปิดดูเนื้อหา เจ้าของอัปโหลดเข้า RevenueCat แล้วผมลบไฟล์ทิ้งและล้างคลิปบอร์ด
- **Play Console:** เชิญ service account นี้แบบสิทธิ์ทั้งบัญชี 3 อย่าง สถานะ "ใช้งานอยู่":
  - ดูข้อมูลแอปและดาวน์โหลดรายงานจำนวนมาก (อ่านอย่างเดียว)
  - ดูข้อมูลทางการเงิน คำสั่งซื้อ และคำตอบจากแบบสำรวจการยกเลิก
  - จัดการคำสั่งซื้อและการสมัครใช้บริการ
- **RevenueCat แอป Google Play (`appeb4bfab255`):**
  - เจ้าของอัปโหลดกุญแจในหน้า "PostDee (Play Store)" ตอนนี้ `play_service_account_credentials_configured: true`
  - ผลตรวจกุญแจ 3 ข้อ: อ่านสินค้าในแอปได้ และอ่านการสมัครใช้บริการกับ base plan ได้ ส่วนข้อตรวจการซื้อการสมัครใช้บริการยังขึ้น "insufficient permissions"
  - อาการนี้คือ Google ยังกระจายสิทธิ์ด้านการเงินให้บัญชีใหม่ไม่เสร็จ ซึ่งใช้เวลาได้ถึง 36 ชั่วโมง
- **Webhook Production ของ RevenueCat:**
  - สร้าง "PostDee Production" (`whintgre0e6b323db6140dea8a0da8f69d5ca44`) ไป `https://postdee-api.onrender.com/billing/revenuecat/webhooks` สภาพแวดล้อม production ทุกเหตุการณ์ทุกแอป
  - สร้างแบบปิดไว้ก่อน เพราะเครื่องมือของ RevenueCat ตั้ง Authorization header ไม่ได้
  - ผมกดปุ่ม "Copy value" ของ `REVENUECAT_WEBHOOK_AUTH_TOKEN` ใน Render Production โดยไม่เปิดดูค่า ตรวจแค่ความยาวในคลิปบอร์ด (43 ตัว) แล้วเจ้าของพิมพ์ `Bearer ` และกด Ctrl+V วางในหน้า webhook เอง
  - ผมเปิดใช้งานแล้ว เจ้าของกด "Send test event" ได้คำตอบ `202` เซิร์ฟเวอร์ตรวจรหัสก่อนทุกอย่าง ถ้ารหัสผิดจะได้ `401` แต่ log ของ Render ช่วงนั้นไม่แสดงอะไรเลย
- **ยังขาด ก่อนเปิดใช้ base plan:**
  1. รอให้ข้อตรวจการซื้อการสมัครใช้บริการผ่าน (เช็กด้วย RevenueCat "validate credentials")
  2. Real-time developer notifications: RevenueCat "Connect to Google" สร้าง topic แล้วนำชื่อ topic ไปใส่ใน Play Console
  3. ทดสอบซื้อจริงบนมือถือหนึ่งครั้ง (ซื้อจริงแล้วขอคืนเงิน หรือเปลี่ยน `REVENUECAT_SUBSCRIPTION_ENVIRONMENT` ชั่วคราว ซึ่งต้องให้เจ้าของอนุมัติ)
  4. เปิดใช้ base plan `monthly` ของ Starter, Pro, Business และชุดบัญชีเพิ่ม ส่วน `yearly` ยังปิดตามที่ตัดสินใจขายเฉพาะรายเดือน
- **ไม่ได้แตะ:** environment และโค้ดของ Production, ราคาและ base plan ใน Play, offering ของ RevenueCat
- **ย้อนกลับ:** ปิด webhook "PostDee Production" ใน RevenueCat, ลบกุญแจในหน้าแอปของ RevenueCat, ลบ service account `revenuecat-play` ใน Google Cloud และนำออกจาก Play Console

## เปิด Smart, Business, ลิงก์ร้านสั้น, ชุดบัญชีเพิ่ม และเว็บไซต์ Production — 1 ธันวาคม 2026

- **ที่มา:** ผมทำตารางของที่ทำไว้แล้วแต่ยังไม่เปิดบน Production เจ้าของตอบ:
  - แพ็กเกจ Business: "เอาอันนี้กลับมา" (ตอนนั้นตั้งใจเอาแค่รายปีออก)
  - คำบรรยาย AI แบบ Smart: "อนุมัติเลย"
  - ชุดบัญชีเพิ่ม ลิงก์ร้านสั้น และเว็บไซต์: "ทำให้พร้อมทำให้เรียบร้อยเลย"
  - คำถามต่อ: ราคาต่างประเทศของชุดบัญชีเพิ่มให้ Google แปลงจากราคาไทย (ไม่บวก 50 บาท), ย้าย `postdee.link` มา Production (ลิงก์ร้านของ Staging กลับไปใช้ `postdee-api-staging.onrender.com`), เว็บจริงอยู่ที่ `app.postdee.link` และเว็บทดสอบย้ายไป `staging.postdee.link`
- **Environment ของ Production (Render tool `update_environment_variables`):**
  - `AI_CAPTION_SMART_ENABLED=true`, `BILLING_BUSINESS_ENABLED=true`, `PUBLIC_STORE_LINK_BASE_URL=https://postdee.link` → deploy `dep-dc770nrrjlhs73932s6g` จาก main `b9482321` Live 07:01 UTC
  - `SOCIAL_MULTI_ACCOUNT_ENABLED=true`, `SOCIAL_EXTRA_SETS_ENABLED=true` → deploy `dep-dc77hleq1p3s73e8l81g` จาก main `b9482321` เดิม Live 07:37 UTC (14:37 น.) ไม่มี migration ใหม่ (54 migrations)
  - แพ็กเกจฟรีมีชุดบัญชีเดียวและซื้อชุดเพิ่มไม่ได้ ชุดที่ 2 ขึ้นไปจึงอยู่บน PostProxy เท่านั้น ไม่มีโปรไฟล์ PostPeer ที่ต้องเก็บสองบัญชีของแพลตฟอร์มเดียวกัน
  - `render.yaml` ปักค่าทั้งห้าตัวนี้แล้ว (PR #421)
- **โดเมน `postdee.link`:** ย้าย custom domain `postdee.link` และ `www.postdee.link` จาก `postdee-api-staging` มา `postdee-api` บน Render; DNS ทั้งสองเป็น CNAME → `postdee-api.onrender.com` แบบ DNS only; Staging ตั้ง `PUBLIC_STORE_LINK_BASE_URL` เป็นค่าว่าง
- **Google Play (ยังไม่เปิดขาย):**
  - สร้างการสมัครใช้บริการ 9 รายการ `postdee_extra_sets_1_monthly` ... `postdee_extra_sets_9_monthly` ชื่อ "PostDee ชุดบัญชีเพิ่ม N ชุด รายเดือน" แต่ละรายการมีแพ็กเกจเริ่มต้น `monthly` ต่ออายุอัตโนมัติรายเดือน ระยะผ่อนผัน 7 วัน
  - ขายใน 10 ประเทศ (ไทย เวียดนาม ฟิลิปปินส์ อินโดนีเซีย มาเลเซีย สิงคโปร์ กัมพูชา เมียนมา ออสเตรเลีย นิวซีแลนด์)
  - ราคาไทย 99, 188, 267, 346, 425, 504, 583, 662, 741 บาท (Play ปัดราคาไทยบางรายการ เช่น 188→200 ผมแก้แถวไทยกลับเป็นราคาจริงทุกรายการ); ประเทศอื่นใช้ราคาที่ Google แปลงจากราคาไทย
  - ทุกแพ็กเกจเริ่มต้นเป็นฉบับร่าง (ไม่ได้กดเปิดใช้งาน) ตอนนี้ Play มีการสมัครใช้บริการ 15 รายการ
- **RevenueCat:** สร้างสินค้า `postdee_extra_sets_N_monthly:monthly` 9 รายการในแอป Google Play (`appeb4bfab255`) และผูกกับสิทธิ์ `extra_account_sets` (สิทธิ์นี้มีสินค้า Test Store 9 รายการเดิมด้วย รวม 18)
- **เว็บไซต์ Production:**
  - Build: main `b9482321` ใน worktree สะอาดแบบ detached `E:\PostDeeWork\web-prod-b9482321` ด้วย `production.local.json` และ `SENTRY_DSN=` ว่าง (ไม่มี `POSTDEE_STAGING_BUILD`) จึงใช้เว็บแอป Firebase "PostDee Web" ของโปรเจกต์ Production; `main.dart.js` เรียกเฉพาะ `postdee-api.onrender.com` และไม่มีแถบ STAGING; `_headers` เดียวกับ Staging (`noindex`, `nosniff`, `X-Frame-Options: DENY`, `Cache-Control: no-cache`)
  - Deploy: Cloudflare Pages โปรเจกต์ `postdee-web` deployment `787a3431` (225 ไฟล์) `main.dart.js` SHA-256 ขึ้นต้น `840758fb4843036b`
  - โดเมน: เอา `app.postdee.link` ออกจากโปรเจกต์ `postdee-web-staging` แก้ DNS `app` (CNAME proxied) จาก `postdee-web-staging.pages.dev` เป็น `postdee-web.pages.dev` แล้วเพิ่มโดเมนนี้ให้ `postdee-web`; เว็บทดสอบอยู่ที่ `staging.postdee.link` (ดู `docs/STAGING.md`)
  - Firebase Production มี authorized domains `app.postdee.link`, `postdee-web.pages.dev` และ `postdee.link` แล้ว; ถัง R2 Production `postdee` มีกฎ CORS `postdee-website-uploads` (PUT จาก `https://app.postdee.link` และ `https://postdee-web.pages.dev`, header `content-type`, เปิด `ETag`) ให้เว็บอัปโหลดคลิปได้
  - ตรวจแล้ว: `app.postdee.link` และ `postdee-web.pages.dev` ส่ง `main.dart.js` ที่ SHA-256 ตรงกับไฟล์ที่ build (`840758fb4843036b`) ภายใน 70 วินาทีหลังย้ายโดเมน; `/` และ `main.dart.js` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`, `x-content-type-options: nosniff`; หน้าเข้าสู่ระบบขึ้นไม่มีแถบ STAGING ทุกไฟล์ใน `assets` ตอบ 200 (ช่วงสลับโดเมนมีไฟล์หนึ่งตอบ 522 โหลดใหม่แล้วหาย); ใน `main.dart.js` มีแต่โปรเจกต์ Firebase `postdee-3c163` และ API `postdee-api.onrender.com`
- **ยังไม่ได้ทำ (ต้องทำก่อนขายจริงทุกแพ็กเกจ):** เปิดใช้งานแพ็กเกจเริ่มต้นใน Play, ใส่ service account JSON ของ Play ใน RevenueCat, ตั้ง webhook ของ RevenueCat ไป Production และทดสอบการซื้อ
- **ยังไม่ได้พิสูจน์:** ล็อกอินบัญชีจริงบนเว็บ Production, การซื้อชุดบัญชีเพิ่มจริง และคำบรรยาย Smart บนบัญชีจริงใน Production
- **ย้อนกลับ:** ตั้งค่า environment ข้างบนกลับ (`false` หรือค่าว่าง) แล้ว deploy ใหม่; เว็บย้ายโดเมน `app.postdee.link` กลับไปโปรเจกต์ `postdee-web-staging` และแก้ DNS `app` กลับเป็น `postdee-web-staging.pages.dev`

## เปิดการโพสต์บน Production: ลูกค้าฟรีผ่าน PostPeer ลูกค้าเสียเงินผ่าน PostProxy — 1 ธันวาคม 2026

- **ที่มา:**
  - เจ้าของสั่ง "เปิดสวิตช์บนเซิร์ฟเวอร์เลย" และให้ใช้แพ็กเกจฟรีของ PostPeer ไปก่อน ระหว่างรอคำตอบเรื่องส่วนลด
  - เจ้าของยอมเปิดก่อนที่ผู้ทดสอบจะได้แอป 2009 ("ไงก็คงไม่มีใครทดสอบเยอะ")
  - เจ้าของเลือกใช้บัญชี PostProxy ที่จ่ายเงินแล้วร่วมกันระหว่าง Staging และ Production แทนการเปิดบัญชีฟรีแยกให้ Staging ("ถ้าใช้ตัวเสียตังค์ไปเลยได้ไหม") และอนุมัติแผน "Yes, do it"
- **บัญชี PostProxy (บัญชี Business ที่จ่ายแล้ว ใช้ร่วมกัน):**
  - เจ้าของกด "Remove keys" ลบรหัส TikTok Sandbox (BYOK) เองใน Chrome เพราะเบราว์เซอร์ของแอป Claude ยืนยันหน้าต่างนั้นไม่ได้ ตอนนั้นมี 0 โปรไฟล์ที่เชื่อมผ่านแอปนั้น จึงไม่มีใครต้องเชื่อมใหม่
  - ผมสร้าง API key "PostDee Production" (ทุกกลุ่ม) และ webhook "PostDee Production" (`https://postdee-api.onrender.com/webhooks/postproxy`, 6 เหตุการณ์เดียวกับ Staging)
  - การใช้บัญชีร่วมกันปลอดภัยตามโค้ด: แต่ละเซิร์ฟเวอร์รับทราบ webhook ของโพสต์ที่ตัวเองไม่ได้สร้างโดยไม่แก้อะไร ระบบเก็บกวาดกลุ่มและระบบดึงสถิติแตะเฉพาะข้อมูลในฐานข้อมูลของตัวเอง (`docs/GO_LIVE.md`)
- **Environment ของ Production:**
  - `POSTPROXY_API_KEY` และ `POSTPROXY_WEBHOOK_SECRET`: ผมกดปุ่มคัดลอกของ PostProxy เพิ่มแถวใน Render แล้วเจ้าของกด Ctrl+V วางเอง ผมตรวจแค่ความยาวและตัวขึ้นต้นที่ PostProxy แสดงอยู่แล้ว (`ca2ed…` 48 ตัว, `whsec_fdae…` 54 ตัว) แล้วกด "Save only" ซึ่งไม่ทำให้เกิด deploy
  - ภาพหน้าจอหนึ่งภาพขณะทำงานติดค่า API key บางส่วนเพราะช่องเปิดแสดงค่าอยู่ ภาพอยู่ในเครื่องเท่านั้น และแจ้งเจ้าของแล้วว่าสร้าง key ใหม่แทนได้
  - ผมตั้งด้วย Render tool `update_environment_variables`: `SOCIAL_PUBLISHER=postproxy` (เดิม `disabled`), `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`, `POST_STATS_SYNC=on`, `TIKTOK_DIRECT_POST_ENABLED=true` (เดิม `false`) `SOCIAL_GROUP_CLEANUP` ยังเป็น `off` และ `POSTPEER_API_KEY` มีอยู่แล้ว (ตรวจแค่ชื่อ)
  - `render.yaml` ยังเป็น `disabled`/`false` เพราะ Blueprint ไม่ได้ sync อัตโนมัติ ต้องแก้ใน PR ถัดไปพร้อม `renderConfig.test.ts`
- **Deploy:** `dep-dc76aldg1s2s73al6g30` จาก main `57f4cf37` (ต่างจาก `03d187a9` ที่รันอยู่แค่ `docs/PRODUCTION.md`) Live 06:14 UTC (13:14 น.) ไม่มี migration ใหม่
- **ผลตรวจหลัง deploy:**
  - log: `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=off`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` ไม่มี warn หรือ error
  - `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`)
  - `/posts`, `/publishing/readiness`, `/social-connections`, `/post-stats/summary` ไม่มี token ได้ 401
  - `POST /webhooks/postproxy` ที่ไม่มีลายเซ็นได้ 401 (มีรหัส webhook แล้ว เดิมได้ 503)
  - `/privacy`, `/terms`, `/account-deletion`, `/admin` ได้ 200
  - `Proxy chain shape` `resolved` 2 เท่ากับ `cf-connecting-ip` 2
- **Staging:** `POSTPROXY_TIKTOK_PRIVATE_ONLY=false` (deploy `dep-dc7646vlk1mc739l60ng`) เพราะไม่มีรหัส BYOK แล้ว ยังไม่ได้บันทึกใน `docs/STAGING.md`
- **ผู้ทดสอบเห็นอะไร:**
  - ทุกคนเป็นแพ็กเกจ Basic เพราะยังไม่เปิดขายแพ็กเกจ จึงเชื่อมและโพสต์ผ่าน PostPeer ได้เฉพาะ TikTok และ YouTube Shorts
  - ช่องทางอื่นล็อกไว้ ส่วนการ์ดสถิติเป็นตัวอย่างชวนอัปเกรด
  - แอป 2007 ยังไม่แสดงช่องทางที่ล็อกให้ชัด เซิร์ฟเวอร์ปฏิเสธด้วย `403 PLAN_PLATFORM_NOT_INCLUDED` จนกว่าผู้ทดสอบจะได้ 2009
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้โพสต์จริงด้วยบัญชีจริงบน Production (ทั้ง PostPeer และ PostProxy) และยังไม่ได้เลือกแพ็กเกจ PostPeer
- **ย้อนกลับ:** ตั้ง `SOCIAL_PUBLISHER=disabled` (และลบ `SOCIAL_FREE_PLAN_PUBLISHER`, `POST_STATS_SYNC` หรือตั้งเป็น `off`) แล้ว deploy ใหม่

## สร้างรุ่น 2009 และส่งเข้าการทดสอบแบบปิด — 1 ธันวาคม 2026

- **ที่มา:** หลังอัปเดต Production API (หัวข้อถัดไป) เจ้าของตอบ "พร้อมแล้ว" ผมแจ้งว่าต้องส่งแอปใหม่ก่อนเปิดสวิตช์ระบบใหม่ เพราะสวิตช์เหล่านั้นต้องใช้แอปที่อ่าน `planLocked` และ `subscription.postStats` ได้
  - เจ้าของตอบ "Yes, build 2008"
  - เจ้าของอัปโหลดไฟล์เอง ("อัปโหลดให้แล้ว")
  - เจ้าของสั่งส่งตรวจ ("Yes, send it")
- **เลขเวอร์ชัน:** 2008 ถูกใช้แล้ว อีก session หนึ่ง build ไว้เมื่อ 30 พ.ย. 23:14 น. จาก `7711c297` (`E:/PostDeeBuild/aab-prod-2008`) แต่ไม่เคยอัปโหลด กฎห้ามใช้เลขซ้ำจึงใช้ 2009 ซึ่งมีงานของ 2008 ครบ ใน Play มี bundle สูงสุดคือ 2007
- **AAB 2009:**
  - สร้างจาก main `6eca7d67` (tree `4777caeb`) ใน worktree แยก `E:/PostDeeBuild/prod-2009` ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2009` โดย `.tools` เป็น junction ไปที่ root checkout
  - โค้ดแอปเท่ากับ head `284a831b` ของ PR #414 (ชุดเทสต์เต็มในเครื่อง 8,830 ผ่าน, analyze ไม่มีปัญหา) ต่างกันแค่เอกสาร
  - `com.postdee.postdee_mobile` versionCode 2009, versionName 0.1.0, เซ็นด้วย upload key (SHA-1 `42:1E:22:8A…`), sha256 `21578eaa26e5aa43910e2b7b475a0c6b340714944870312ff75ded29ae3eceea`, ขนาด 170 MB
  - `resources.txt`: `bool:com_crashlytics_RequireBuildId` "reachable from keep xml file"
  - สำเนา AAB, mapping และ symbol อยู่ที่ `E:/PostDeeBuild/aab-prod-2009` และไฟล์สำหรับลากอยู่ที่ `output/play-store/postdee-2009.aab` ไฟล์กุญแจและ `production.local.json` ที่คัดลอกมาลบหลัง build แล้ว
- **ในรุ่นนี้ (เทียบกับ 2007):**
  - ผู้ทดสอบเห็น:
    - ปุ่มแสดงหรือซ่อนรหัสผ่านตอนเข้าสู่ระบบด้วยอีเมล
    - กดย้อนกลับแล้วแอปไม่ปิดเองโดยไม่ตั้งใจ
    - เมนูให้คะแนน PostDee (PR #405)
    - ตัวแก้ไขคลิปแทนหน้าเลือกช่วงคลิป (PR #397, #398)
    - แถบปุ่มหน้าสร้างโพสต์ย่อลงเมื่อเลื่อน (PR #401, #402, #404)
  - ระบบใหม่ที่อยู่หลังสวิตช์ของเซิร์ฟเวอร์ (#412 แยกฟรีกับเสียเงิน, #413 สถิติ, #414 Threads) ยังไม่แสดง เพราะ Production ปิดสวิตช์และปิดการโพสต์
- **Play Console (ทำในเบราว์เซอร์ของแอป Claude ที่เจ้าของล็อกอินไว้):**
  - แทร็ก "การทดสอบแบบปิด - Alpha" มีรุ่นร่างว่างที่ไม่มีชื่อค้างอยู่ (releases/5) ซึ่งทำให้กด "สร้างรุ่นใหม่" ไม่ได้ จึงใช้รุ่นร่างนั้นแทนการทิ้ง
  - เจ้าของอัปโหลด `postdee-2009.aab` เอง ชื่อรุ่น `2009 (0.1.0)` บันทึกประจำรุ่นภาษาไทย (`th`) 5 ข้อ
  - หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,638) ขนาดติดตั้งใหม่ 82.6 MB (มากกว่ารุ่นก่อน 66.8 KB) เปิดตัว 100% และ 2007 ไม่รวมอยู่ในรุ่นนี้
  - App Bundle Explorer: สิทธิ์ 12 รายการ, SDK เป้าหมาย 36, API 24+, ABI arm64-v8a, armeabi-v7a และ x86_64, รองรับหน้าหน่วยความจำ 16 KB ส่วน `apps/mobile/android`, `pubspec.yaml` และ `pubspec.lock` ไม่เปลี่ยนตั้งแต่ `c1d70eb0` (2007) สิทธิ์จึงเท่าเดิม
  - ส่ง 1 รายการเข้ารับการตรวจจากภาพรวมการเผยแพร่ สถานะ "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (ตรวจด่วนก่อนไม่เกิน 14 นาที แล้วตรวจเนื้อหา)
- **ไม่ได้แตะ:** environment ของ Production, การเปิดระบบโพสต์, App Check, Firebase, ราคาและ base plan ใน Play, ข้อมูลหน้าร้าน, ผู้ทดสอบ

## อัปเดต Production API เป็น main `03d187a9` (โค้ดอย่างเดียว การโพสต์ยังปิด) — 1 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "ถ้างั้นก็อัปเดตโปรดักชันก่อนตามแผนที่เราคุยกันไว้" ผมเสนอแผน 3 ขั้น (1. อัปเดตโค้ดเซิร์ฟเวอร์ การโพสต์ยังปิด 2. เปิดโพสต์จริงวันเปิดตัว 3. ส่งแอปใหม่ขึ้น Google Play) เจ้าของตอบ "Yes, start step 1" อนุมัติเฉพาะขั้นที่ 1
- **Production API:**
  - จุดย้อนกลับ: `dep-dc62brp7lnhs73dpjv4g` (`c1d70eb0`, 29 พ.ย.)
  - deploy `dep-dc7563c9v7es73ae1li0` จาก main `03d187a9` (Merge PR #416) ด้วย `trigger_deploy` (ตรวจ `git ls-remote` ก่อนกดว่า main คือ `03d187a9`) Live 04:56 UTC (11:56 น.)
  - มี 26 งานที่เพิ่มจากรอบก่อน (PR #389 ถึง #416) รวมทั้งลูกค้าฟรีโพสต์ผ่าน PostPeer (#412), สถิติโพสต์บนหน้าแรก (#413), Threads ช่องทางที่ 5 (#414) และสวิตช์ TikTok "เฉพาะฉัน" (#399) ทุกอย่างอยู่หลังสวิตช์ที่ Production ไม่ได้ตั้ง (`SOCIAL_FREE_PLAN_PUBLISHER`, `POST_STATS_SYNC`, `POSTPROXY_TIKTOK_PRIVATE_ONLY`) และการโพสต์ปิดอยู่ จึงไม่มีอะไรเปลี่ยนสำหรับผู้ทดสอบ
  - CI: GitHub Actions เริ่มไม่ได้เพราะติดค่าบริการ (`startup_failure` ไม่มี job) ทุก PR ที่มีโค้ดรวมด้วยผลในเครื่องที่รันครบทุกขั้นของ `ci.yml` และแนบไว้ใน PR งานโค้ดสุดท้ายคือ PR #414 head `284a831b` (API 5,679 ผ่าน, แอป 8,830 ผ่าน, analyze ไม่มีปัญหา) main `03d187a9` ต่างจากนั้นแค่เอกสาร (#415, #416)
  - migration 2 รายการ (เพิ่มอย่างเดียว ไม่ export ฐานข้อมูลตามค่าเริ่มต้นของ skill): `20261201100000_post_stats`, `20261201110000_threads_platform` log: "All migrations have been successfully applied."
  - ตรวจก่อน deploy ว่าโค้ดใหม่ไม่ต้องการ environment key ใหม่: key ที่เพิ่มมาทุกตัวมีค่าเริ่มต้นและตรวจเฉพาะเมื่อถูกตั้ง `render.yaml` ไม่เปลี่ยน ไม่ได้แก้ environment
- **ผลตรวจหลัง deploy:**
  - log: `Social publishing startup: mode=disabled; publisher=disabled`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` ไม่มีบรรทัด warn หรือ error
  - `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`)
  - `/posts`, `/publishing/readiness` และ `/post-stats/summary` ไม่มี token ได้ 401, `POST /ai-edits/prepare` ได้ 410
  - `/privacy`, `/terms`, `/account-deletion`, `/admin` ได้ 200 HTML
  - `Proxy chain shape`: `{"forwardedEntries":2,"fromRight":["public","public"],"peer":"private","resolved":2,"edgeClient":{"cf-connecting-ip":2,"true-client-ip":2}}` ค่า `resolved` เท่ากับตำแหน่ง `cf-connecting-ip` จึงผ่าน
  - เฝ้าดู 15 นาทีหลัง Live (ถึง 05:11 UTC): ไม่มี log ระดับ error/warn และไม่มีบรรทัด error, exception, failed หรือ crash deploy ยัง Live
- **ไม่ได้ทำ (รอวันเปิดตัวและอนุมัติแยก):** เปิดการโพสต์ (`SOCIAL_PUBLISHER` ยังเป็น `disabled`), รหัส PostProxy และการย้ายบัญชี PostProxy ตาม `docs/GO_LIVE.md`, แพ็กเกจ PostPeer, `TIKTOK_DIRECT_POST_ENABLED`, AAB ใหม่และ Google Play; ไม่ได้แตะ environment, App Check, Firebase หรือราคาใน Play

## อัปเดต Production เป็น main `c1d70eb0` และสร้างรุ่น 2007 ให้ผู้ทดสอบ — 29 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง "ถ้า CI ผ่านแล้วขึ้นให้อัพเดทเลยนะ ให้ผู้ทดลองใช้งาน" หลังแก้ตัวแก้ไขคลิป (PR #387, #390) ผมเสนอแผน 3 ขั้น (อัปเดตเซิร์ฟเวอร์ Production ก่อน, สร้าง AAB 2007, ส่งขึ้นการทดสอบแบบปิด) เจ้าของตอบ "เริ่มเลย" และไม่ขอสำรองฐานข้อมูลก่อน
- **เหตุที่ต้องอัปเดตเซิร์ฟเวอร์ก่อน:** Production รัน `497e4225` (24 พ.ย.) ตามหลัง main 259 commit แอปรุ่นใหม่ใช้ข้อมูลที่เซิร์ฟเวอร์เก่าไม่มี เช่น ชุดบัญชีของโพสต์ในปฏิทิน (API before Mobile)
- **Production API:**
  - จุดย้อนกลับ: `dep-dc2mijcs728c73b1tqsg` (`497e4225`)
  - deploy `dep-dc62brp7lnhs73dpjv4g` จาก main `c1d70eb0` ด้วย `trigger_deploy` (ตรวจ `git ls-remote` ก่อนกดว่า main คือ `c1d70eb0`) Live 13:19 UTC (20:19 น.)
  - CI: โค้ด API เท่ากับ main `e9281070` ซึ่ง `ci.yml` run 46251571057 ผ่านครบ ส่วนโค้ดแอปเท่ากับ head `9496d941` ของ PR #390 (run 46257434096 ผ่านครบ, ชุดเทสต์เต็มในเครื่อง 8,650 ผ่าน) ต่างกันแค่เอกสาร
  - migration 3 รายการ (เพิ่มอย่างเดียว): `20261126100000_tiktok_credentials`, `20261127180000_post_account_set`, `20261129120000_tiktok_direct_delivery` log: "All migrations have been successfully applied."
  - ตรวจก่อน deploy ว่าโค้ดใหม่ไม่ต้องการ environment key ใหม่ (key ที่เพิ่มมาจำเป็นเฉพาะเมื่อเปิด `APP_CHECK_MODE` หรือ `TIKTOK_PUBLISHER=direct` ซึ่ง Production ไม่ได้ตั้ง) ไม่ได้แก้ environment
- **ผลตรวจหลัง deploy:**
  - log: `Social publishing startup: mode=disabled; publisher=disabled`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)` ไม่มีบรรทัด warn หรือ error
  - `/health` 200, `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`)
  - `/posts` และ `/publishing/readiness` ไม่มี token ได้ 401, `/ai-edits/prepare` ได้ 410
  - `/privacy`, `/terms`, `/account-deletion`, `/admin` ได้ 200 HTML
  - **`Proxy chain shape` (ค้างตรวจตั้งแต่ 24 พ.ย.):** `{"forwardedEntries":2,"fromRight":["public","public"],"peer":"private","resolved":2,"edgeClient":{"cf-connecting-ip":2,"true-client-ip":2}}` ค่า `resolved` เท่ากับตำแหน่ง `cf-connecting-ip` จึงผ่าน
- **AAB 2007:**
  - สร้างจาก main `c1d70eb0` (tree `7e83433c`) ใน `E:/PostDeeBuild/prod-poco` ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2007`
  - `com.postdee.postdee_mobile` versionCode 2007, versionName 0.1.0, เซ็นด้วย upload key (SHA-1 `42:1E:22:8A…`), sha256 `702f6418…9866`, ขนาด 170 MB
  - `resources.txt`: `bool:com_crashlytics_RequireBuildId` "reachable from keep xml file"
  - สำเนา AAB, mapping และ symbol อยู่ที่ `E:/PostDeeBuild/aab-prod-2007` และไฟล์สำหรับลากอยู่ที่ `output/play-store/postdee-2007.aab` ไฟล์กุญแจและ `production.local.json` ที่คัดลอกมาลบหลัง build แล้ว
- **ในรุ่นนี้ (เทียบกับ 2006):** ตัวแก้ไขคลิป (ตัดหัวท้าย แยก ครอบตัด ลบ เพิ่มคลิป) ที่เปลี่ยนสีตามธีมแอป, แบ่งคลิปเร็วขึ้นและไม่ค้างที่ 99%, AI แคปชั่นเร็วขึ้นและชื่อคลิป YouTube Shorts แยก, ปฏิทินแยกตามชุดบัญชี, เปิดแอปเร็วขึ้น, ข้อความ 4 ภาษาชัดขึ้น, ประเทศยืนยันเบอร์โทร 17 ประเทศ, ขายเฉพาะรายเดือน, ลบโค้ด AI ตัดต่อที่เลิกใช้
- **Play Console (30 พ.ย.):**
  - เจ้าของสั่ง "ทำให้ฉันเลย" แล้วล็อกอิน Google ในเบราว์เซอร์ของแอป Claude เอง เพราะ Claude in Chrome ยังเชื่อมต่อไม่ได้ (ไม่มีเบราว์เซอร์ที่เชื่อมกับบัญชี)
  - ก่อนสร้างรุ่น ตรวจแล้วว่า App Bundle ล่าสุดใน Play คือ 2006 (ไม่มีการอัปโหลดอื่นหลังจากนั้น)
  - เจ้าของลากไฟล์ 178 MB เข้าหน้าสร้างรุ่นของ "การทดสอบแบบปิด - Alpha" และ Play ประมวลผลเสร็จในราว 4 นาที
  - ชื่อรุ่น `2007 (0.1.0)` บันทึกประจำรุ่นภาษาไทย (ภาษาเริ่มต้น `th`) 5 ข้อ
  - หน้าดูตัวอย่างขึ้น "พร้อมเปิดตัว" ไม่มีคำเตือน อุปกรณ์ที่รองรับเท่าเดิม (โทรศัพท์ 12,611) ขนาดติดตั้งใหม่ 82.5 MB (น้อยกว่ารุ่นก่อน 597 KB) เปิดตัว 100% และ 2006 ไม่รวมอยู่ในรุ่นนี้
  - ส่ง 1 รายการเข้ารับการตรวจจากภาพรวมการเผยแพร่ สถานะ "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" (ตรวจด่วนก่อนไม่เกิน 15 นาที แล้วตรวจเนื้อหา Google แจ้งว่าปกติไม่เกิน 7 วัน)
- **ไม่ได้แตะ:** environment ของ Production, การเปิดระบบโพสต์, App Check, Firebase, ราคาและ base plan ใน Play

## เพิ่มสหรัฐอาหรับเอมิเรตส์ กาตาร์ คูเวต และศรีลังกา ใน Play และ Firebase — 29 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง "เพิ่มทั้ง 4 ประเทศ" หลังการตรวจรอบที่ 2 ว่าประเทศไหนเปิดได้ง่าย โค้ดและเอกสารกฎหมายอยู่ใน PR #372 (main `f0039087`)
- **Play Console:** เพิ่ม 4 ประเทศใน base plan `monthly` ของ Starter, Pro และ Business ตอนนี้ขายได้ 14 ประเทศ ราคาให้ Google แปลงจากราคาฐานไทย + 50 บาท (249/349/449):

  | Product ID | กาตาร์ | คูเวต | ศรีลังกา | สหรัฐอาหรับเอมิเรตส์ |
  | --- | ---: | ---: | ---: | ---: |
  | `postdee_starter_monthly` | QAR 27.00 | USD 7.49 | LKR 2,450.00 | AED 27.99 (VAT 5%) |
  | `postdee_pro_monthly` | QAR 37.00 | USD 9.99 | LKR 3,425.00 | AED 39.99 (VAT 5%) |
  | `postdee_business_monthly` | QAR 48.00 | USD 12.99 | LKR 4,400.00 | AED 50.99 (VAT 5%) |

  - กดแค่บันทึก ทุก base plan ยังไม่เปิดใช้ (หน้ารายการขึ้น 0 แพ็กเกจที่ใช้งานอยู่)
  - base plan `yearly` ไม่ได้เพิ่ม 4 ประเทศนี้ เพราะพักรายปีไว้ ต้องเพิ่มก่อนถ้าจะเปิดรายปีในอนาคต
- **Firebase Production (`postdee-3c163`) SMS region policy:** เพิ่ม AE, QA, KW และ LK ตอนนี้เป็น Allow 17 ประเทศ ตรงกับรายการในแอป หลังบันทึกโหลดหน้าใหม่แล้วตรวจว่าครบทั้ง 17 ประเทศ
- **ยังทำไม่ได้:** รายชื่อประเทศของ track Production รอสิทธิ์เปิดตัวจริงก่อน เมื่อได้สิทธิ์แล้วให้เลือก 14 ประเทศที่ขายได้
- **ไม่ได้แตะ:** เซิร์ฟเวอร์และ environment ของ Production, Firebase Staging

## เปิดตัวขายเฉพาะรายเดือน — 29 พฤศจิกายน 2026

- **การตัดสินใจ:** เจ้าของถามว่าควรเอารายปีออกไหม เพราะห่วงว่าถ้าต้องเปลี่ยนโควตาการโพสต์ (เช่น YouTube) หรือคำว่า "ไม่จำกัด" คนที่ซื้อรายปีจะเสียความรู้สึก ผมแนะนำให้เปิดตัวด้วยรายเดือนอย่างเดียวทั้ง 3 แพ็กเกจ เจ้าของสั่ง "บันทึกเลย"
- **เหตุผล:**
  - ถ้าต้องปรับกติกา รายเดือนได้กติกาใหม่ภายใน 30 วัน รายปีต้องรักษาสิทธิ์เดิมได้นานถึง 12 เดือน
  - ราคายังไม่นิ่ง
  - การเปลี่ยนแพ็กเกจรายปียังไม่เคยทดสอบบน Google Play จริง
- **Google Play:** สินค้ารายปีทั้ง 3 ตัวยังอยู่ (สร้างไว้ 26 พ.ย. ตั้งราคาและประเทศครบแล้ว) แต่ base plan `yearly` ต้องปิดไว้ ห้ามลบ เพราะใช้ product id เดิมซ้ำไม่ได้ ไม่ได้แก้อะไรใน Play Console วันนี้
- **แอปและเซิร์ฟเวอร์:** ไม่ได้แก้โค้ด เมื่อร้านค้าไม่มีราคารายปี หน้าซื้อในแอปจะซ่อนสวิตช์ รายเดือน/รายปี เอง ส่วน Staging ยังเห็นรายปีได้ เพราะ RevenueCat Test Store มีสินค้ารายปีไว้ทดสอบ
- **ข้อความทางกฎหมาย:** ข้อกำหนดหัวข้อ 8–9 (ไทย/อังกฤษ) และสรุปในแอปทั้ง 4 ภาษาเปลี่ยนเป็น "คิดค่าบริการเป็นรายเดือน ขณะนี้ยังไม่มีแบบรายปี" เวอร์ชันเอกสารยังเป็น 1.0 เพราะยังไม่มีสมาชิก
- **ทบทวน:** เมื่อมีข้อมูลการใช้งานจริง 2–3 เดือน

## ขึ้นราคาต่างประเทศ +50 บาท ใน Play — 29 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง "ปรับราคาขึ้นอย่างละ 50 เฉพาะที่ไม่ใช่ประเทศไทย ทุกแพ็กเกจ ไทยใช้ราคาเดิม" และเลือกตัวเลือก "+50 บาท ทุกแพ็กเกจ" (รายปีก็ +50 ไม่ใช่ +500)
- **วิธีตั้ง:** ใน base plan ทั้ง 6 ตัว เลือกทุกประเทศยกเว้นไทย ใส่ราคาฐานเป็นบาท (ราคาไทย + 50) แล้วให้ Google แปลงเป็นสกุลเงินของแต่ละประเทศ (รวมภาษีแล้ว) ราคาไทยไม่เปลี่ยน
- **ราคาใหม่:**

  | Product ID | ไทย (เดิม) | ฐานต่างประเทศ | กัมพูชา | นิวซีแลนด์ | ฟิลิปปินส์ | มาเลเซีย | สิงคโปร์ | ออสเตรเลีย | อินโดนีเซีย | เมียนมา | เวียดนาม |
  | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
  | `postdee_starter_monthly` | 199 | 249 | USD 7.49 | NZD 14.99 | PHP 525 | MYR 32.99 | SGD 9.99 | AUD 11.99 | IDR 139,000 | MMK 15,000 | VND 190,000 |
  | `postdee_pro_monthly` | 299 | 349 | USD 9.99 | NZD 21.99 | PHP 735 | MYR 45.99 | SGD 13.99 | AUD 16.99 | IDR 189,000 | MMK 22,000 | VND 266,000 |
  | `postdee_business_monthly` | 399 | 449 | USD 12.99 | NZD 27.99 | PHP 945 | MYR 58.99 | SGD 18.98 | AUD 21.99 | IDR 239,000 | MMK 28,000 | VND 342,000 |
  | `postdee_starter_yearly` | 1,990 | 2,040 | USD 59.99 | NZD 124.99 | PHP 4,300 | MYR 269.99 | SGD 84.98 | AUD 98.99 | IDR 1,090,000 | MMK 125,000 | VND 1,550,000 |
  | `postdee_pro_yearly` | 2,990 | 3,040 | USD 89.99 | NZD 189.99 | PHP 6,400 | MYR 399.99 | SGD 129.98 | AUD 149.99 | IDR 1,690,000 | MMK 190,000 | VND 2,300,000 |
  | `postdee_business_yearly` | 3,990 | 4,040 | USD 119.99 | NZD 249.99 | PHP 8,500 | MYR 529.99 | SGD 169.98 | AUD 194.99 | IDR 2,190,000 | MMK 250,000 | VND 3,100,000 |

- **ข้อสังเกต:**
  - บางประเทศในแพ็กเกจรายปีราคาไม่ขยับ เพราะ +50 บาทจาก 1,990–3,990 บาทเป็นแค่ราว 1–2.5% และ Google ปัดเป็นราคามาตรฐานของประเทศนั้น ได้แก่ Starter รายปีในกัมพูชา นิวซีแลนด์ อินโดนีเซีย เมียนมา, Pro รายปีในกัมพูชา, Business รายปีในกัมพูชา นิวซีแลนด์ ออสเตรเลีย อินโดนีเซีย
  - ต่างประเทศ รายเดือนขึ้นมากกว่ารายปี ส่วนลดของรายปีจึงมากขึ้น (เช่น Starter ฐาน 249 × 12 = 2,988 เทียบ 2,040 บาท ประหยัดราว 32% ส่วนไทยยังราว 17%) แอปคำนวณ "ประหยัด …%" จากราคาจริงในร้านค้า (`paywall_screen.dart` `_yearlySavingPercent`) ตัวเลขในแอปจึงตรงกับราคาใหม่เอง ไม่ต้องแก้โค้ด
  - สิงคโปร์บางแพ็กเกจลงท้ายด้วย .98 เพราะเป็นราคาที่ Google แปลงให้ ไม่ได้แก้ด้วยมือ
- **ทุก base plan ยังไม่เปิดใช้** (หน้ารายการขึ้น 0 แพ็กเกจที่ใช้งานอยู่) ยังไม่มีสมาชิก ราคาใหม่จึงไม่กระทบใคร
- **ไม่ได้แตะ:** ราคาไทย, RevenueCat, เซิร์ฟเวอร์, แอป

## เพิ่มออสเตรเลียและนิวซีแลนด์ใน Play และ Firebase — 28 พฤศจิกายน 2026

- **ที่มา:** เจ้าของตัดสินใจเปิดออสเตรเลียและนิวซีแลนด์เพิ่มจากไทยและอาเซียน โค้ดและเอกสารกฎหมายอยู่ใน PR #366 (main `a3dd88f0`) จากนั้นเจ้าของสั่ง "เปิดโครมแล้วก็จัดการให้ฉันเลย" และ "เพิ่มเลย"
- **Play Console (บัญชีนักพัฒนา Engkarat, แอป PostDee):**
  - เพิ่มออสเตรเลียและนิวซีแลนด์ใน base plan ของการสมัครใช้บริการทั้ง 6 ตัว ตอนนี้ขายได้ 10 ประเทศ
  - ราคาให้ Google แปลงจากราคาไทย (รวมภาษีของประเทศนั้นแล้ว):

    | Product ID | ไทย | ออสเตรเลีย | นิวซีแลนด์ |
    | --- | ---: | ---: | ---: |
    | `postdee_starter_monthly` | 199 บาท | AUD 9.49 | NZD 11.99 |
    | `postdee_pro_monthly` | 299 บาท | AUD 14.99 | NZD 18.99 |
    | `postdee_business_monthly` | 399 บาท | AUD 18.99 | NZD 24.99 |
    | `postdee_starter_yearly` | 1,990 บาท | AUD 96.99 | NZD 124.99 |
    | `postdee_pro_yearly` | 2,990 บาท | AUD 144.99 | NZD 184.99 |
    | `postdee_business_yearly` | 3,990 บาท | AUD 194.99 | NZD 249.99 |

  - กดแค่บันทึก **ทุก base plan ยังไม่เปิดใช้** (หน้ารายการขึ้น 0 แพ็กเกจที่ใช้งานอยู่) เงื่อนไขก่อนเปิดใช้ยังเหมือนหัวข้อ 26 พ.ย.
  - **ยังทำไม่ได้:** รายชื่อประเทศของ track Production เพราะหน้านี้ล็อกไว้จนกว่าจะได้สิทธิ์เปิดตัวจริง (ณ 28 พ.ย. มีผู้ทดสอบ 12 คน ทดสอบได้ 3 จาก 14 วัน) เมื่อได้สิทธิ์แล้ว ให้เลือกเฉพาะ 10 ประเทศที่ขายได้ ห้ามลอก 178 ประเทศจาก track ทดสอบแบบปิด
- **Firebase Production (`postdee-3c163`) > Authentication > SMS region policy:**
  - ค่าเดิมเป็น Allow ไทยประเทศเดียว ซึ่งไม่ตรงกับบันทึกเดิมที่ว่ายังไม่ได้ตั้ง และไม่มีบันทึกว่าใครตั้งเมื่อไร
  - เพิ่มออสเตรเลีย นิวซีแลนด์ และประเทศอาเซียนอีก 10 ประเทศ ตอนนี้เป็น Allow 13 ประเทศ ตรงกับรายการในแอป: TH AU NZ BN KH ID LA MY MM PH SG TL VN
  - หลังบันทึก โหลดหน้าใหม่แล้วตรวจว่าครบทั้ง 13 ประเทศ
  - ยังไม่ได้ส่ง OTP จริงไปเบอร์ของประเทศที่เพิ่มใหม่
- **ไม่ได้แตะ:** เซิร์ฟเวอร์และ environment ของ Production, การเปิดใช้ base plan, Firebase Staging (รายการ SMS ยังว่างอยู่)

## ตั้งระบบรับเงินบน Google Play (ยังไม่เปิดขาย) — 26 พฤศจิกายน 2026

- **ที่มา:** รายงานความพร้อมวันที่ 26 พ.ย. พบว่าระบบรับเงินยังใช้ไม่ได้ เจ้าของสั่งให้เริ่มตั้งระหว่างรอการทดสอบแบบปิดครบ 14 วัน ("เริ่มเลย")
- **บัญชีผู้ขาย (เจ้าของเลือกและอนุมัติ):** ใน Play Console ยังไม่มีบัญชีผู้ขาย จึงสร้างหน้าการสมัครใช้บริการไม่ได้
  - ผูกโปรไฟล์การชำระเงินบุคคลธรรมดา `…7497` ซึ่งใช้ชื่อและที่อยู่เดียวกับที่ประกาศสถานะผู้ค้า
  - ข้อมูลผู้ขายสาธารณะ: ชื่อธุรกิจ PostDee, เว็บไซต์ `https://postdee.link`, ประเภท "ซอฟต์แวร์คอมพิวเตอร์", อีเมล `postdee.support@gmail.com`, ชื่อบนใบแจ้งยอดบัตร `POSTDEE`
  - ยังไม่มีบัญชีธนาคารรับเงิน เจ้าของต้องเพิ่มเอง
- **ค่าธรรมเนียม 15%:** สร้างกลุ่มบัญชี "Engkarat" (มีบัญชีนักพัฒนานี้บัญชีเดียว) แล้ว แต่ปุ่มยอมรับข้อกำหนดยังไม่ขึ้นบนหน้าบัญชีนักพัฒนาแอปที่เชื่อมโยงไว้ ต้องกลับไปดูอีกครั้ง
- **สินค้า 6 ตัว (เจ้าของเลือก "6 ตัว รวม Business" และ "ไทย + อาเซียน"):**

  | Product ID | Base plan | ราคาไทย |
  | --- | --- | ---: |
  | `postdee_starter_monthly` | `monthly` | 199 บาท |
  | `postdee_pro_monthly` | `monthly` | 299 บาท |
  | `postdee_business_monthly` | `monthly` | 399 บาท |
  | `postdee_starter_yearly` | `yearly` | 1,990 บาท |
  | `postdee_pro_yearly` | `yearly` | 2,990 บาท |
  | `postdee_business_yearly` | `yearly` | 3,990 บาท |

  - ทุกตัวต่ออายุอัตโนมัติ ระยะผ่อนผัน 7 วัน ระงับบัญชีอัตโนมัติ ไม่มีช่วงทดลองฟรี
  - ขายได้ใน 8 ประเทศ คือไทย เวียดนาม ฟิลิปปินส์ อินโดนีเซีย มาเลเซีย สิงคโปร์ กัมพูชา และเมียนมา ลาว บรูไน และติมอร์-เลสเตไม่อยู่ในรายการที่ Google ให้ขาย
  - ราคาประเทศอื่น Google แปลงจากบาท เช่น Starter รายเดือน VND 151,000, PHP 415, SGD 7.99 ส่วนราคาไทยที่ Google ปัดขึ้น (200, 300, 400, 2,000, 3,000, 4,000) แก้กลับเป็นราคาที่ตั้งไว้แล้ว
  - **ทุก base plan ยังไม่เปิดใช้** หน้ารายการขึ้น "0" แพ็กเกจที่ใช้งานอยู่ ผู้ทดสอบจึงยังซื้อไม่ได้
- **RevenueCat:** เพิ่มสินค้า Play `postdee_business_monthly:monthly`, `postdee_starter_yearly:yearly`, `postdee_pro_yearly:yearly`, `postdee_business_yearly:yearly` แล้วผูกกับ entitlement `business`, `starter`, `pro`, `business` (`postdee_starter_monthly:monthly` และ `postdee_pro_monthly:monthly` มีอยู่แล้ว) ไม่ได้แก้ offering เพราะแอปโหลดสินค้าด้วย product id
- **ยังขาด ก่อนเปิดใช้ base plan:**
  1. เจ้าของสร้าง service account ใน Google Cloud โปรเจกต์ PostDee แล้วเชิญใน Play Console และอัปโหลดไฟล์กุญแจ JSON เข้า RevenueCat แอป `appeb4bfab255` เอง (ขั้นตอนใน `output/play-store/owner-steps.md` ซึ่งไม่ได้อยู่ใน git) ตอนนี้ RevenueCat ยังไม่มี credentials ของ Google Play
  2. webhook ของ RevenueCat ไป `https://postdee-api.onrender.com/billing/revenuecat/webhooks` สภาพแวดล้อม Production ใช้ `Bearer <REVENUECAT_WEBHOOK_AUTH_TOKEN>` (ตอนนี้มีแค่ webhook ของ Staging)
  3. Real-time developer notifications (Pub/Sub) หลัง credentials ใช้ได้
  4. ทดสอบการซื้อจริงบนมือถือ: Production ตั้ง `REVENUECAT_SUBSCRIPTION_ENVIRONMENT=PRODUCTION` จึงไม่นับการซื้อแบบ sandbox ของ license tester ต้องเลือกระหว่างซื้อจริงแล้วขอคืนเงิน หรือเปลี่ยนเป็น `SANDBOX` ชั่วคราว (เปลี่ยน env บน Production ต้องให้เจ้าของอนุมัติ)
  5. Business ขายได้เมื่อ `BILLING_BUSINESS_ENABLED=true` บน Production เท่านั้น ตอนนี้ปิดตามที่เจ้าของตัดสินใจ 24 พ.ย.
- **ไม่ได้แตะ:** เซิร์ฟเวอร์และ environment ของ Production, แอป, การซื้อบัญชีเพิ่ม (`postdee_extra_sets_*` ยังไม่สร้างใน Play)

## ส่งรุ่น 2006 (เลือกคลิปเร็วขึ้น) ให้ผู้ทดสอบ — 25 พฤศจิกายน 2026

- **ที่มา:** เพื่อนของเจ้าของเลือกหรือเปลี่ยนคลิปแล้วรอราว 20 วินาที และเจอข้อความ "เลือกวิดีโอไม่ได้" เจ้าของเลือกแบบ "แสดงคลิปทันที แล้วคัดลอกเบื้องหลัง" และอนุมัติให้ส่งขึ้นผู้ทดสอบ ("เอาขึ้นอัปเดตให้คนทดสอบเลย")
  - ไม่ทำแกลเลอรีของ PostDee เอง เพราะต้องขอสิทธิ์ READ_MEDIA_VIDEO ซึ่งกฎของ Google Play มักไม่ให้กับแอปที่เลือกคลิปทีละอัน
- **โค้ด:** PR #316 (main `51a6c001`)
  - Android ใช้ตัวเลือกคลิปของแอปเอง (`ClipPicker.kt`) ได้ผลทันทีที่แตะคลิป แล้วคัดลอกเบื้องหลังทีละ 1 MB พร้อมบอกความคืบหน้า
  - หน้าสร้างโพสต์แสดงการ์ดคลิปทันที กันการกดซ้ำ และให้พิมพ์แคปชั่นระหว่างรอได้
  - รุ่นนี้รวม PR #313 (เตือนแฮชแท็ก Instagram เกิน 5 อัน) ด้วย
- **ผลบน Pixel_8 (Staging 12216):** การ์ดคลิปขึ้นราว 0.6 วินาทีหลังแตะ คลิป 116 MB คัดลอกเสร็จเบื้องหลังใน 1.4 วินาที ยังไม่ได้ลองบนมือถือจริง
- **AAB 2006:**
  - สร้างจาก `a9cff01d` ซึ่ง tree ตรงกับ main `51a6c001` (`1b36944b`) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2006`
  - เซ็นด้วย upload key, sha256 `37f9c93c…fa11`
  - สำเนา symbol และ mapping อยู่ที่ `E:/PostDeeBuild/aab-prod-2006` ไฟล์กุญแจที่คัดลอกมาลบหลัง build แล้ว
- **Play Console:**
  - เจ้าของลากไฟล์อัปโหลดเอง
  - ระหว่างบันทึกฉบับร่างเผลอกด "ยกเลิกการเปลี่ยนแปลง" จึงเพิ่ม 2006 กลับจาก "เพิ่มจากคลัง" และใส่บันทึกประจำรุ่นใหม่
  - ส่ง 1 รายการเข้ารับการตรวจ ขนาดอัปเดต 3.04 MB
- **ก่อนหน้านั้น (24 พ.ย.):** แทร็กทดสอบแบบปิดเปิดครบ 178 ประเทศ และเพิ่มกลุ่ม `testers-community@googlegroups.com` แล้ว Google อนุมัติการเปลี่ยนแปลงทั้งสองอย่างแล้ว

## แก้ปุ่มเข้าสู่ระบบด้วย Google ในแอปจาก Play — 25 พฤศจิกายน 2026

- **อาการ:** แอป 2005 ที่ติดตั้งจาก Play บน POCO (Android 16) กดเข้าด้วย Google แล้วขึ้น "อุปกรณ์นี้ต้องยืนยันบัญชี Google อีกครั้ง" (`[16] Account reauth failed`) ทุกครั้ง แต่แอป Staging บนเครื่องเดียวกันเข้าได้
- **สาเหตุ:** หน้า "การลงนามแอป" ใน Play Console มีคีย์ 2 ชุด
  - คีย์ที่ใช้งานอยู่ แบบ "ควอนตัมพร้อมใช้งานแล้ว (เบต้า)": classic SHA-1 `A0:75:CA:72…` และ post-quantum SHA-1 `3D:B9:A0:F2…`
  - คีย์ก่อนหน้า (ใช้ครั้งแรก 23 พ.ย. 2026 17:32): SHA-1 `2A:28:FD:18:FE:B6:A1:05:3E:13:31:45:BA:82:72:22:C3:E0:5E:86`
  - APK ที่ Play ส่งให้ POCO เซ็นด้วย**คีย์ก่อนหน้า** สำหรับ Android 12–16 คีย์ใหม่ใช้แค่กับ Android 17 ขึ้นไป
  - Firebase มีแค่ `A0:75…` กับ upload key จึงไม่รู้จักลายเซ็นที่มือถือจริงใช้
- **แก้:** เจ้าของอนุมัติ ("เพิ่มเลย")
  - เพิ่ม SHA-1/SHA-256 ของคีย์ก่อนหน้าและของคีย์ post-quantum ในแอป Android `1:121898224944:android:c0d6b95e19db2a60a6ccf5`
  - Firebase สร้าง OAuth client ให้ `2a28fd18…` และ `3db9a0f2…` แล้ว
  - อัปเดต `apps/mobile/android/app/google-services.json` และเพิ่มเทสต์ใน `test/production_config_files_test.dart`
  - ไม่ต้อง build หรืออัปโหลดใหม่
- **ผล:** 10:36 เวลาไทย POCO กดเข้าด้วย Google แล้วเข้าหน้าแนะนำการใช้งานได้
- **วิธีตรวจครั้งหน้า:** ดูใน `FIREBASE_SETUP.md` ข้อ 5b

## Google อนุมัติรุ่น 2004 และส่งรุ่น 2005 แก้จอดำ — 24 พฤศจิกายน 2026

- **2004 ผ่านการตรวจ:** ราว 19:25 เวลาไทย ไม่กี่นาทีหลังส่ง แทร็ก "การทดสอบแบบปิด - Alpha" ขึ้น "พร้อมให้บริการแก่ผู้ทดสอบบางราย"
  - ลิงก์เข้าร่วม (เว็บ): https://play.google.com/apps/testing/com.postdee.postdee_mobile
  - ลิงก์เข้าร่วม (Android): https://play.google.com/store/apps/details?id=com.postdee.postdee_mobile
- **ปัญหาใน 2004:** หลังล็อกอินหรือสมัครด้วยอีเมล จอจะดำ ผู้ตรวจของ Google ก็ใช้อีเมล
  - สาเหตุ: หน้าต่างล็อกอินเรียก `pop()` ซ้ำหลังจาก shell ปิดมันไปแล้ว จึงไปลบหน้าหลักทิ้ง
  - แก้แล้วใน PR #310 (main `12c4ad48`)
- **2005:** AAB สร้างจาก main `12c4ad48` (tree ตรงกับ head ที่ CI ผ่าน `f33b56f4`), versionCode 2005, เซ็นด้วย upload key, sha256 `e4d57561…63c0`
  - สำเนาและ symbol อยู่ที่ `E:/PostDeeBuild/aab-prod-2005` ไฟล์กุญแจที่คัดลอกมาลบหลัง build แล้ว
  - เจ้าของลากไฟล์อัปโหลดเอง แทนที่ 2004 ในแทร็กเดียวกัน บันทึกประจำรุ่นบอกว่าแก้จอดำหลังล็อกอินด้วยอีเมล
  - ส่ง 1 รายการเข้ารับการตรวจแล้ว ("การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ")
- **ระหว่างรอ:** ผู้ทดสอบที่ใช้ 2004 แก้จอดำได้โดยปิดแล้วเปิดแอปใหม่ หรือใช้การล็อกอินด้วย Google

## ส่งการทดสอบแบบปิดให้ Google ตรวจ — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติ ("อัปโหลดได้")
- **AAB:** สร้างจาก main `1cff4560` (มี PR #308) ด้วย `tool/postdee-production.ps1 -Command build-appbundle --build-number=2004`
  - versionCode 2004, versionName 0.1.0
  - เซ็นด้วย upload key (SHA-1 `42:1E:22:8A…`), sha256 `bd02501e…0f47`
  - `resources.txt` ยืนยันว่า `bool:com_crashlytics_RequireBuildId` ยังอยู่ ("reachable from keep xml file")
  - สำเนา, `mapping.txt` และ symbol อยู่ที่ `E:\PostDeeBuild\aab-prod-2004`
  - ไฟล์กุญแจที่คัดลอกมาถูกลบหลัง build
  - เจ้าของลากไฟล์อัปโหลดเอง เพราะเครื่องมืออัปโหลดของ Chrome รับไม่เกิน 10 MB
- **แทร็ก "การทดสอบแบบปิด - Alpha":**
  - ประเทศ 9 แห่ง: ไทย กัมพูชา อินโดนีเซีย ลาว มาเลเซีย เมียนมา ฟิลิปปินส์ สิงคโปร์ เวียดนาม (Play ไม่มีบรูไนกับติมอร์-เลสเตให้เลือก)
  - ผู้ทดสอบจาก Google Group `postdee-testers@googlegroups.com`
  - ช่องทางรับความเห็น `postdee.support@gmail.com`
  - รุ่น 2004 (0.1.0) แบบเปิดตัวเต็มรูปแบบ มีบันทึกประจำรุ่นภาษาไทย (บอกว่ายังโพสต์และซื้อแพ็กเกจไม่ได้)
- **หน้าร้าน:** ข้อมูลเริ่มต้นภาษาไทยเคยค้างเป็น "ร่าง" ซึ่งทำให้ส่งรุ่นไม่ได้ ("เพิ่มคำอธิบายแบบเต็มเพื่อบันทึก")
  - กดผ่านขั้นรีวิวแล้วบันทึก ประกาศเนื้อหา AI ว่า "ไม่ติดป้ายกำกับเนื้อหา" ตามที่เจ้าของเลือก
- **Play App Signing:** Google เก็บกุญแจให้ ลายนิ้วมือของคีย์ classic คือ SHA-1 `A0:75:CA:72:F7:72:03:92:35:1D:DE:0F:47:CF:42:A1:3D:98:D5:E5` และ SHA-256 `BD:3A:11:40:…:A9:AC`
  - เพิ่มทั้งสองค่าในแอป Android `1:121898224944:android:c0d6b95e19db2a60a6ccf5` (`postdee-3c163`) แล้ว ปุ่มเข้าสู่ระบบด้วย Google จึงใช้ได้กับแอปที่ติดตั้งจาก Play
  - ภายหลังพบว่ายังไม่พอ เพราะ Play ยังเซ็นด้วยคีย์ก่อนหน้า ดูหัวข้อ 25 พฤศจิกายน 2026
- **ส่งตรวจ:** ภาพรวมการเผยแพร่ส่ง 15 รายการเข้ารับการตรวจ หน้าจอขึ้น "การเปลี่ยนแปลงที่อยู่ระหว่างการตรวจสอบ" Google แจ้งว่าปกติเสร็จภายใน 7 วัน
- **หลังผ่าน:** คัดลอกลิงก์เข้าร่วมจากแท็บผู้ทดสอบของแทร็ก
  - ผู้ทดสอบต้องเข้ากลุ่มแล้วกด "เป็นผู้ทดสอบ"
  - แอปที่ sideload ไว้บน POCO (2003) ต้องลบก่อนติดตั้งจาก Play เพราะคนละกุญแจเซ็น

## แอปรุ่น Production บน POCO และแอปปิดตัวตอนเปิด — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติ ("ติดตั้งบน POCO ได้") และอนุญาตให้คัดลอกไฟล์กุญแจเซ็นแอปกับ `production.local.json` ไปโฟลเดอร์ build ชั่วคราว (`E:\PostDeeBuild\prod-poco`)
  - ไฟล์ที่คัดลอกถูกลบทุกครั้งหลัง build ต้นฉบับยังอยู่ใน checkout หลัก
- **Build แรก** (main `2ef6d409`, `tool/postdee-production.ps1 -Command build-apk --target-platform android-arm64 --split-per-abi`) ได้ versionCode 2001
  - เซ็นด้วย upload key (SHA-1 `421e228a…`) ซึ่งอยู่ใน `google-services.json` ของ `postdee-3c163` แล้ว
  - มีแค่ URL Production และ Dart ถูก obfuscate
  - ติดตั้งบน POCO เป็นแอปแยก (`com.postdee.postdee_mobile`) แอป Staging 10214 ไม่ถูกแตะ
- **ปัญหา:** แอปปิดตัวทันทีตอนเปิด (`IllegalStateException: The Crashlytics build ID is missing`)
  - `firebase_crashlytics` ใส่ bool `com.crashlytics.RequireBuildId=false` ไว้ เพราะแอปไม่ได้ใช้ Crashlytics Gradle plugin
  - แต่ resource shrinking ของ release ตัด bool นี้ทิ้ง (`resources.txt`: "is not reachable") เพราะ Crashlytics อ่านค่าด้วยชื่อ
  - Debug และ Profile ไม่ shrink จึงไม่เคยเจอ ไฟล์ AAB ที่จะส่งขึ้น Play ก็จะปิดตัวแบบเดียวกัน
- **แก้:** `android/app/src/main/res/raw/keep.xml` ใส่ `tools:keep="@bool/com_crashlytics_RequireBuildId"` และเพิ่มเทสต์ใน `test/release_config_hardening_test.dart`
  - ต้องเขียนชื่อแบบ R ที่ใช้ขีดล่าง เพราะชื่อที่มีจุดไม่ match ลองแล้วใน versionCode 2002
- **ผล:** versionCode 2003 (sha256 `0c5702f7…9c0b`, สำเนาและ symbol อยู่ที่ `E:\PostDeeBuild\apk-prod-2003`)
  - `resources.txt` ขึ้น "reachable from keep xml file"
  - ติดตั้งเป็น update บน POCO และ hash บนเครื่องตรงกัน
  - เปิดแล้วถึงหน้าล็อกอิน ไม่มีแถบ STAGING และไม่มี crash
  - ยังไม่มี request ถึง Production เพราะยังไม่ได้ล็อกอิน
- **ต่อไป:** เจ้าของสมัครบัญชีผู้ตรวจในแอปนี้
  - ตอนจะติดตั้งจาก Google Play ต้องลบแอปนี้ก่อน เพราะ Play เซ็นด้วยกุญแจของ Google

## เปิด Production (`postdee-api`) — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติ ("เปิด Production ได้")
- **เช็กก่อนเปิด (ผ่าน Chrome ของเจ้าของ ไม่ได้อ่านค่าลับเข้ามาในแชต ดูแค่ชื่อและรูปแบบ):**
  - `CLOUDFLARE_R2_BUCKET` = `postdee`
  - `FIREBASE_SERVICE_ACCOUNT_JSON` = `firebase-adminsdk-fbsvc@postdee-3c163` และมีบทบาท Firebase Authentication Admin อยู่แล้ว
  - `GEMINI_API_KEY` คือ "PostDee Gemini API Key" (`...ulLQ`) ในโปรเจกต์ `gen-lang-client-0570579429` ตอนเช็กยังเป็น Free tier เจ้าของผูกบัญชีจ่ายเงินแล้ววันเดียวกัน ("Gemini API Paid Tier activated")
- **เพิ่มคีย์ (เจ้าของเป็นคนกด Ctrl+V เอง):**
  - `ADMIN_FIREBASE_WEB_CONFIG`
  - `REVENUECAT_REST_API_V1_KEY` เป็นคีย์ลับ V1 ใหม่ชื่อ "PostDee Production server" เพราะก่อนหน้านี้โปรเจกต์ RevenueCat ไม่มีคีย์ลับเลย จึงเป็นไปได้ว่า Staging ก็ไม่มีคีย์ที่ใช้ได้
  - ทั้งสองค่าบันทึกตอนบริการยังหยุดอยู่ และไม่มี deploy เกิดขึ้น
- **`TRANSCRIPTION_PROVIDER=disabled`:** ตั้งผ่าน Render MCP `update_environment_variables` (แบบ merge)
  - เครื่องมือตอบ `400 cannot deploy suspended service` เพราะมันพยายาม deploy ต่อหลังแก้ค่า
  - แต่ค่าถูกบันทึกแล้ว ตรวจในหน้า Environment ว่าเป็น `disabled`
- **Resume:** กด "Resume service" ใน Dashboard แล้ว Render สร้าง deploy ใหม่จาก main ล่าสุดเอง ไม่ได้ใช้ build เก่า `a43ce6aa`
  - deploy `dep-dc2mijcs728c73b1tqsg` จาก commit `497e4225` (trigger `service_resumed`)
  - เริ่ม 17:39:09 และ Live 17:40:56 เวลาไทย
- **Migration:** พบ 49 รายการ ใช้ใหม่ 40 รายการ ตั้งแต่ `20260716133000_add_post_cover_metadata` ถึง `20261124090000_extra_account_sets` ขึ้น "All migrations have been successfully applied."
- **Log ตอนเริ่มทำงาน:**
  - `Social publishing startup: mode=disabled; publisher=disabled; emptyBacklogGuard=not-enforced`
  - `PostDee API listening on port 10000`
  - `In-process publish scheduler started (PUBLISH_QUEUE=memory)`
  - ไม่มี log ระดับ error หรือ warn
- **ตรวจจากภายนอก:**
  - `/health` ตอบ 200
  - `/ready` ตอบ 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`)
  - `/posts` และ `/publishing/readiness` ที่ไม่มี token ตอบ 401
  - `/privacy`, `/terms`, `/account-deletion` และ `/admin` ตอบ 200 (HTML)
- **ยังไม่ได้ทำ:**
  - ยังไม่ได้ล็อกอินคอนโซลผู้ดูแลจริง
  - ยังไม่ได้ทดสอบแอปรุ่น Production บนมือถือ (Phase B)
  - `postdee.link` ยังชี้ไปที่ Staging (Phase A ข้อ 6 ต้องขออนุมัติแยก)
  - RevenueCat ยังไม่มี service account ของ Google Play (Phase C)
- **ค่าใช้จ่าย:** Render เริ่มคิดค่าบริการ `postdee-api` (Starter) ตั้งแต่ตอนนี้

## ปิดการถอดเสียงบน Production (ไม่ใช้ ElevenLabs) — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่าทำไมต้องใส่ `ELEVENLABS_API_KEY` แล้วเลือก "ไม่ใช้ ElevenLabs"
  - AI แคปชั่นที่ `CAPTION_PROVIDER=gemini` ส่งเสียงและภาพของคลิปให้ Gemini โดยตรง
  - การถอดเสียงใช้แค่กับทางสำรองของแคปชั่นเมื่อไม่ได้ตั้ง Gemini และกับ AI ตัดต่อที่ยกเลิกไปแล้ว
  - แต่ถ้าตั้ง `TRANSCRIPTION_PROVIDER=elevenlabs` แล้วไม่มีคีย์ เซิร์ฟเวอร์จะหยุดตอนเริ่มทำงาน
- **โค้ด:** เพิ่มค่า `TRANSCRIPTION_PROVIDER=disabled` ที่ไม่สร้างตัวเชื่อมต่อถอดเสียง ไม่ต้องใช้คีย์ และตอบว่าใช้ไม่ได้ทุกครั้งโดยไม่ดาวน์โหลดเสียง
  - ไม่ใช้ `mock` เพราะ `mock` ตอบเป็นบทพูดตัวอย่างที่ไม่ใช่ของจริง
- **`render.yaml`:** ตั้ง `TRANSCRIPTION_PROVIDER: disabled` และเอา `ELEVENLABS_API_KEY`, `ELEVENLABS_TRANSCRIPTION_MODEL`, `ELEVENLABS_TRANSCRIPTION_KEYTERMS` ออกจาก Production Blueprint ส่วน Staging ยังใช้ `elevenlabs`
- **บนบริการ:** เปลี่ยน `TRANSCRIPTION_PROVIDER` เป็น `disabled` แล้วหลัง PR #306 รวมเข้า main (`497e4225`) ดูหัวข้อ "เปิด Production" ด้านบน
  - โค้ดรุ่นที่ deploy ไว้เดิม (`a43ce6aa`) ไม่รู้จักค่านี้ ตอนเปิด Production จึงต้อง deploy จาก main ล่าสุดเท่านั้น ห้ามกด Resume อย่างเดียว

## เพิ่มโดเมนที่ล็อกอินได้ใน Firebase ของ Production — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติ ("Yes, add it") คอนโซลผู้ดูแลบน `https://postdee-api.onrender.com` ล็อกอินด้วย Google ผ่าน Firebase Auth ซึ่งรับเฉพาะโดเมนที่อนุญาต
- **ทำแล้ว:** Firebase console โปรเจกต์ `postdee-3c163` > Authentication > Settings > Authorized domains เพิ่ม `postdee-api.onrender.com` (ประเภท Custom) รายการตอนนี้: `localhost`, `postdee-3c163.firebaseapp.com`, `postdee-3c163.web.app`, `postdee-api.onrender.com`
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ล็อกอินคอนโซลผู้ดูแลบน Production จริง (เซิร์ฟเวอร์ยังถูกหยุดไว้ และยังไม่มี `ADMIN_FIREBASE_WEB_CONFIG`)

## ปิดระบบโพสต์บน Production ระหว่างการทดสอบแบบปิด — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของยังไม่มีงบซื้อแพ็กเกจ PostProxy จึงเลือกปิดระบบโพสต์ไว้ก่อนเพื่อให้ผ่านการทดสอบแบบปิดบน Google Play ผู้ทดสอบส่วนใหญ่รู้จักเจ้าของ และเจ้าของจะอธิบายเอง ซื้อ PostProxy ภายหลัง
- **ทำแล้ว:** เปลี่ยน `SOCIAL_PUBLISHER` บนบริการ `postdee-api` จาก `postproxy` เป็น `disabled` ใน Render Dashboard (Save) ตรวจก่อนบันทึกว่าเปลี่ยนแค่ค่านี้ บริการยังถูกหยุดไว้และไม่มี deploy ใหม่
- **ผลในแอป (จากโค้ด):** `GET /publishing/readiness` และคำขอสร้าง/แก้โพสต์ตอบ `503 SOCIAL_PUBLISHING_UNAVAILABLE`; แอปขึ้น "ระบบรับงานโพสต์ยังไม่เปิดใช้งานในขณะนี้" ก่อนอัปโหลดวิดีโอ จึงไม่มีโพสต์ค้างในคิว ส่วนอื่น (ล็อกอิน, AI แคปชั่น, ลิงก์ร้าน, ลบบัญชี) ใช้ได้ตามปกติ
- **`render.yaml`:** แก้ตามใน PR เดียวกับหัวข้อด้านล่าง (`SOCIAL_PUBLISHER=disabled`) ค่าของ PostProxy ประกาศไว้รอการเปลี่ยนภายหลัง

## แก้ `render.yaml` ให้ตรงกับ Production — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติ ("Yes, update it") เพื่อไม่ให้การกด sync Blueprint `postdee-production` เอาค่าเก่า (PostPeer, ปิดการลบบัญชี) กลับมาทับค่าที่ตั้งบนบริการ
- **สิ่งที่แก้:** `SOCIAL_PUBLISHER` (ตอนแรก `postproxy` แล้วเปลี่ยนเป็น `disabled` ตามหัวข้อด้านบนก่อน merge), `FIREBASE_AUTH_DELETE_ENABLED="true"`, เพิ่ม `PUBLIC_API_BASE_URL`, `SOCIAL_GROUP_CLEANUP="off"` (บนบริการไม่ได้ตั้ง ซึ่งมีผลเท่ากับ `off`), `DATABASE_CONNECTION_LIMIT="20"`, คอนโซลผู้ดูแล 4 ค่า และประกาศ `POSTPROXY_API_KEY`, `POSTPROXY_WEBHOOK_SECRET`, `ADMIN_OWNER_UIDS`, `ADMIN_FIREBASE_WEB_CONFIG` เป็น `sync: false` (ไม่ commit ค่า) เก็บ `POSTPEER_API_KEY` ไว้สำหรับลบโปรไฟล์ PostPeer เดิมตอนลบบัญชี `PUSH_SENDER` ยังเป็น `mock`
- **ตรวจ:** `renderConfig.test.ts` เพิ่มเทสต์ก่อน (ไม่ผ่าน 3 ข้อ) แล้วผ่าน; ชุด `src/config` ผ่าน 170 ข้อ, `tsc --noEmit` ผ่าน; ป้อนค่าจาก `render.yaml` พร้อมค่าลับปลอมเข้า `readServerConfig` แล้วผ่านการตรวจตอนเริ่มทำงานของ production (ทั้งแบบ `postproxy` และ `disabled` โดยไม่มีคีย์ PostProxy, คอนโซลผู้ดูแล, connection limit 20)
- **ไม่ได้ทำ:** ไม่ได้กด sync Blueprint ไม่ได้ deploy บริการยังถูกหยุดไว้

## ตั้งค่า environment variable ที่ไม่ลับบน Production — 24 พฤศจิกายน 2026

- **ที่มา:** แผน Phase A ขั้น 2 เจ้าของอนุมัติ ("Yes, set them") ตั้งค่าระหว่างที่ `postdee-api` ยังถูกหยุดไว้
- **วิธีทำ:** แก้ใน Render Dashboard (หน้า Environment ของ `postdee-api`) แล้วกด Save บริการที่ถูกหยุดไว้มีแค่ปุ่ม Save ขึ้น "Updated environment variables for this web service." หลังบันทึก `list_deploys` ยังมี deploy ล่าสุดเป็น `dep-d9g4dl58nd3s73enhf60` (`a43ce6aa`) และบริการยังเป็น `suspended`
- **เพิ่ม:** `PUBLIC_API_BASE_URL=https://postdee-api.onrender.com`, `REVENUECAT_SUBSCRIPTION_ENVIRONMENT=PRODUCTION`, `AI_CAPTION_SMART_ENABLED=false`, `TIKTOK_DIRECT_POST_ENABLED=false`, `DATABASE_CONNECTION_LIMIT=20`, `ADMIN_CONSOLE_ENABLED=true`, `TRIAL_ACCESS_ENABLED=true`, `ADMIN_CONSOLE_ORIGIN=https://postdee-api.onrender.com`, `ADMIN_ENVIRONMENT=PRODUCTION`, `ADMIN_OWNER_UIDS` (UID ของบัญชี Google ของเจ้าของในโปรเจกต์ `postdee-3c163`)
- **เปลี่ยน:** `SOCIAL_PUBLISHER` จาก `postpeer` เป็น `postproxy`, `FIREBASE_AUTH_DELETE_ENABLED` จาก `false` เป็น `true` (ทั้งสองค่าตรวจในหน้าแก้ไขก่อนบันทึกแล้ว)
- **ลบ:** `GROQ_API_KEY` ทั้งบน Production และ Staging บน Staging ใช้ "Save only" และไม่มี deploy ใหม่ (Live ยังเป็น `dep-dc2f4oc0916s739u5jog`) ค่านี้หายจากโปรเซสที่ทำงานอยู่ใน deploy ครั้งถัดไป
- **Production เปิดยังไม่ได้จนกว่าเจ้าของจะใส่ค่าเหล่านี้เอง:** `POSTPROXY_API_KEY` และ `POSTPROXY_WEBHOOK_SECRET` (การตรวจตอนเริ่มทำงานบังคับเมื่อใช้ `postproxy`), `ADMIN_FIREBASE_WEB_CONFIG` (JSON `apiKey`/`authDomain`/`projectId`/`appId` ของเว็บแอป "PostDee Web" ใน `postdee-3c163` มี API key จึงให้เจ้าของวางเอง), ~~`ELEVENLABS_API_KEY`~~ (ไม่ต้องใช้แล้ว ดูหัวข้อ "ปิดการถอดเสียงบน Production"), `REVENUECAT_REST_API_V1_KEY` และยืนยัน `GEMINI_API_KEY`, `FIREBASE_SERVICE_ACCOUNT_JSON`, `CLOUDFLARE_R2_*`
- **`render.yaml`:** แก้ให้ตรงกับค่าเหล่านี้แล้วในวันเดียวกัน (ดูหัวข้อ "แก้ `render.yaml` ให้ตรงกับ Production" ด้านบน)
- **ยังไม่ได้ทำ:** ยังไม่ได้ตรวจว่า Firebase Auth อนุญาตโดเมน `postdee-api.onrender.com` สำหรับหน้าเข้าสู่ระบบของคอนโซลผู้ดูแล

## ตรวจชื่อ environment variable ของ Production (อ่านอย่างเดียว) — 24 พฤศจิกายน 2026

- **ที่มา:** แผน Phase A ขั้น 2 เจ้าของอนุมัติ ("Yes, check them") อ่านเฉพาะชื่อคีย์ในหน้า Environment ของ Render ค่าทั้งหมดถูกซ่อนและไม่ได้กดเปิดดู จึงยืนยันไม่ได้ว่าคีย์ไหนมีค่าว่าง ไม่ได้แก้อะไร
- **`postdee-api` มี 41 คีย์:** `AI_EDIT_USAGE_STORE`, `ANALYTICS_STORE`, `AUTH_PROVIDER`, `BILLING_PROVIDER`, `CAPTION_PROVIDER`, `CAPTION_USAGE_STORE`, `CLOUDFLARE_R2_*` (6 ตัว), `DATABASE_URL`, `EDIT_PLAN_PROVIDER`, `ELEVENLABS_TRANSCRIPTION_KEYTERMS`, `ELEVENLABS_TRANSCRIPTION_MODEL`, `FIREBASE_AUTH_DELETE_ENABLED`, `FIREBASE_PROJECT_ID`, `FIREBASE_SERVICE_ACCOUNT_JSON`, `GEMINI_API_KEY`, `GEMINI_CAPTION_MODEL`, `GEMINI_EDIT_PLAN_MODEL`, `GROQ_API_KEY`, `MULTIPART_UPLOAD_*` (2 ตัว), `NODE_ENV`, `POSTPEER_API_KEY`, `POST_STORE`, `PUBLISH_QUEUE`, `PUSH_SENDER`, `REVENUECAT_PRO_*`, `REVENUECAT_STARTER_*` (4 ตัว), `REVENUECAT_WEBHOOK_AUTH_TOKEN`, `SOCIAL_PUBLISHER`, `SUBSCRIPTION_STORE`, `TEMPLATE_STORE`, `TRANSCRIPTION_PROVIDER`, `UPLOAD_PROTOCOL_MODE`, `VIDEO_STORAGE` ไม่มี secret file และไม่มี environment group
- **Blueprint:** `postdee-production` ซิงก์ล่าสุดราว 3 เดือนก่อน (หน้า Blueprints ขึ้น "Synced") การแก้ `render.yaml` จึงไม่ไปถึง Production จนกว่าจะกด sync เอง ค่าที่ประกาศใน `render.yaml` แต่ยังไม่มีบน Production: `AI_CAPTION_SMART_ENABLED`, `ELEVENLABS_API_KEY`, `GEMINI_CAPTION_FALLBACK_MODEL`, `GEMINI_CAPTION_SMART_MODEL`, `GOOGLE_PLAY_NOTIFICATION_AUTH_TOKEN`, `REVENUECAT_REST_API_V1_KEY`, `REVENUECAT_SUBSCRIPTION_ENVIRONMENT`, `TIKTOK_DIRECT_POST_ENABLED`
- **ต้องใส่ก่อนเปิด (เจ้าของพิมพ์ค่าลับเอง):**
  - ~~`ELEVENLABS_API_KEY`~~: ไม่ต้องใส่แล้ว ปิดการถอดเสียงด้วย `TRANSCRIPTION_PROVIDER=disabled` แทน (ดูหัวข้อ "ปิดการถอดเสียงบน Production")
  - `REVENUECAT_REST_API_V1_KEY`: ไม่มี ต้องใช้กับการกู้คืนการซื้อและการคืนเงิน
  - `POSTPROXY_API_KEY` (หลังซื้อแพ็กเกจ) และ `POSTPROXY_WEBHOOK_SECRET` (ได้ตอนลงทะเบียน webhook)
- **มีชื่อแล้ว แต่ต้องยืนยันว่าเป็นค่าที่ถูกต้อง:**
  - `GEMINI_API_KEY`: ต้องเป็นคีย์แบบเสียเงิน (การตัดสินใจข้อ 2)
  - `FIREBASE_SERVICE_ACCOUNT_JSON`: ต้องเป็นของโปรเจกต์ `postdee-3c163` และมีบทบาท Firebase Authentication Admin ก่อนเปิดการลบบัญชี
  - `CLOUDFLARE_R2_*`: ต้องเป็น bucket ของ Production ไม่ใช่ของ Staging
- **ค่าที่ไม่ลับ ตั้งได้เมื่อเจ้าของอนุมัติ:**
  - `REVENUECAT_SUBSCRIPTION_ENVIRONMENT=PRODUCTION`, `AI_CAPTION_SMART_ENABLED=false`, `TIKTOK_DIRECT_POST_ENABLED=false`
  - `SOCIAL_PUBLISHER=postproxy`, `PUBLIC_API_BASE_URL=https://postdee-api.onrender.com`, `SOCIAL_GROUP_CLEANUP=off`
  - `FIREBASE_AUTH_DELETE_ENABLED=true`
  - คอนโซลผู้ดูแล (ใช้เปิด Pro ให้บัญชีผู้ตรวจและลบบัญชีตามคำขอทางอีเมล): `ADMIN_CONSOLE_ENABLED=true`, `TRIAL_ACCESS_ENABLED=true`, `ADMIN_CONSOLE_ORIGIN=https://postdee-api.onrender.com`, `ADMIN_ENVIRONMENT=PRODUCTION`, `ADMIN_FIREBASE_WEB_CONFIG` จากเว็บแอป "PostDee Web" ของ `postdee-3c163`, `ADMIN_OWNER_UIDS` เป็น UID ของเจ้าของในโปรเจกต์ Production
  - `DATABASE_CONNECTION_LIMIT=20`; `PUBLIC_STORE_LINK_BASE_URL=https://postdee.link` หลังย้ายโดเมน
- **ลบได้:** `GROQ_API_KEY` (Groq เลิกใช้แล้ว โค้ดไม่อ่านคีย์นี้)
- **มีบน Staging แต่ไม่มีบน Production และรอการตัดสินใจ:** `SOCIAL_MULTI_ACCOUNT_ENABLED` (ชุดบัญชี), `SENTRY_*` (รายงานข้อผิดพลาด), `PUBLISH_MAX_CONCURRENT` ส่วน `BILLING_ADDONS_*`, `BILLING_BUSINESS_ENABLED`, `SOCIAL_EXTRA_SETS_ENABLED` และ `SUPPORT_BOT_PROVIDER` ยังปิดไว้

## เปิดฐานข้อมูล Production และสร้างไฟล์สำรอง — 24 พฤศจิกายน 2026

- **ที่มา:** แผน Phase A ขั้น 1 เจ้าของอนุมัติ ("Yes, resume it") หลังเลือกเก็บข้อมูลเดิมและย้ายโครงสร้างไปข้างหน้า (การตัดสินใจข้อ 3)
- **ทำแล้ว:** กด Resume Database ของ `postdee-postgres` (`dpg-d8uf2hjtqb8s73b6php0-a`, basic_256mb, 15 GB, PostgreSQL 18, Singapore, Blueprint managed) ใน Render Dashboard ขึ้น "postdee-postgres has been resumed" และสถานะเป็น `available` ราว 09:21 น. / 02:21 UTC
- **ไฟล์สำรอง:** สร้าง logical export ในหน้า Recovery สำเร็จ 24 พ.ย. 2026 09:22 น. (`.dir.tar.gz`) Render เก็บไว้อย่างน้อย 7 วัน ไม่ได้ดาวน์โหลดลงเครื่อง (มีข้อมูลผู้ใช้) นอกจากนี้ Point-in-Time Recovery ย้อนได้ 3 วัน
- **การเข้าถึง:** PostgreSQL Inbound IP Rules ว่าง ("All internet traffic is blocked") จึงต่อได้จาก Render ภายในเท่านั้น ไม่ได้แก้
- **ยังไม่ได้ทำ:** เซิร์ฟเวอร์ `postdee-api` ยังถูกหยุดไว้ (Live deploy ล่าสุด `a43ce6aa`, 22 ก.ค. 2026) ยังไม่ได้ใช้ migration ใหม่ ไม่ได้แก้ environment variable ไม่ได้แก้ `render.yaml`
- **ค่าใช้จ่าย:** ฐานข้อมูลกลับมาคิดเงินตามแพ็กเกจ basic_256mb ตั้งแต่เปิด
