# PostDee Staging

## API และเว็บ Staging: คอมเมนต์แรกและโน้ตถึงตัวเองของช่องทางแจ้งเตือน (PR #731) — 17 ธ.ค. 2026

- **ที่มา:** เจ้าของสั่ง "เริ่มรอบ 1 เลย" (รอบ 1 ของ `docs/superpowers/plans/2026-12-17-first-comment-and-note.md`) หลังเทียบกับระบบแจ้งเตือนของ Buffer
- **ตัวที่ deploy:** main `5c6278e0` (merge PR #731 เท่ากับ head `2c6b0050` ที่ทดสอบ ซึ่งมี main `e65773ae`); workflow CI ยังปิดอยู่ จึงใช้ผลรันทุกขั้นของ `ci.yml` บนเครื่อง ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/731#issuecomment-7809467902)): ผ่าน 19 ขั้น, API ผ่าน 7,181 ข้อ, `flutter analyze` ไม่มีปัญหา, Flutter ทั้งชุดผ่าน 11,069 ข้อ ข้าม 15; `/code-review medium` ไม่มีข้อ Important มีข้อเล็ก 2 ข้อเรื่องลำดับการขึ้นระบบ
- **API Staging:** [`dep-dchv87ss728c73860ar0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dchv87ss728c73860ar0) Live 21:40 น. (17 ธ.ค. 14:40 UTC) แทน `dep-dchjr0uq1p3s73cq6qfg` (`dc56212c`); ไม่มี migration; `/ready` 200 database และ queue `ok`; `GET /posts` และ `PATCH /posts/x/caption` ไม่ล็อกอินได้ 401; `/privacy` มี "คอมเมนต์แรกและโน้ตถึงตัวเอง" และ `/privacy/en` มี "first comment and note to self"; log ตั้งแต่ deploy ไม่มี error หรือ warning
- **ห้ามถอย API กลับรุ่นก่อนหน้า** หลังมีโพสต์ที่เก็บ `firstComment` หรือ `note` แล้ว เพราะรุ่นเก่าอ่านค่าที่ไม่รู้จักใน settings ของช่องทางแจ้งเตือนไม่ได้ ถ้าจำเป็นต้องถอย ให้ลบสองค่านี้ออกจากโพสต์เหล่านั้นก่อน
- **เว็บ Staging:** build จาก `5c6278e0` อัปโหลดเป็น Cloudflare Pages deployment `5d7c01c1`; `main.dart.js` SHA-256 `6d7813bd…` ตรงกันทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` มี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ยังไม่ได้ลองช่องใหม่ในหน้าสร้างโพสต์บนเว็บด้วยเบราว์เซอร์
- **มือถือจำลอง (Pixel_8, บัญชี Pro):** พื้นที่ไม่พอติดตั้ง เจ้าของอนุญาตให้ย้ายคลิปทดสอบ 5 ไฟล์ออกจาก `/sdcard/Movies` (สำเนาตรงกันทุกไบต์อยู่ในคอม รายชื่ออยู่ที่ `E:\PostDeeBuild\apk-12347\moved-clips.txt`) แล้วติดตั้งรุ่น 12347 (x86_64 profile, `--build-number=8347`, SHA-256 `6c116e9a16bfc4ca6fb3916a3d26d7d3f00a63b273b2c7b12a44039d3c3b225b`, จาก `5c6278e0`) ทับ 12346 ด้วยตัวติดตั้งแบบปลอดภัย (UID 10197 คงเดิม คืนค่าเกณฑ์พื้นที่เป็น `null` แฮชตรง) แล้วเดินทดสอบผ่าน:
  - **หน้าแคปชั่น:** เลือก IG ส่วนตัว โปรไฟล์ และกลุ่ม Facebook แล้วมีกล่อง "สำหรับช่องทางแจ้งเตือน" พร้อมช่องคอมเมนต์แรก (`28/2200`) และโน้ตถึงตัวเอง (`40/1000`)
  - **หน้าตรวจทาน:** แสดงคอมเมนต์แรกและโน้ตครั้งเดียวใต้รายการช่องทาง
  - **ส่ง:** ได้โพสต์แจ้งเตือนเดียว หน้าตอนโพสต์มีการ์ด "โน้ตที่คุณจดไว้" ด้านบนครั้งเดียว และปุ่ม "คัดลอกคอมเมนต์แรก" หลังขั้นส่งคลิป กดแล้วขึ้น "คัดลอกแล้ว"; ตอบผลครบทั้งสามช่องทาง
  - **เจอระหว่างทดสอบ:** การ์ดในหน้าตรวจทานของช่องทางที่ยังใช้ชื่อเริ่มต้นขึ้นบรรทัดแดง "ยังตรวจบัญชีของช่องทางนี้ไม่ได้" (มีมาตั้งแต่ PR #722) แก้ใน PR ถัดไปพร้อมเทสต์
- **ไม่ได้ทำ:** หน้าแก้แคปชั่นโพสต์ที่ตั้งเวลาไว้บนมือถือ (มีเทสต์ครอบ); การส่งคลิปเข้าแอป Instagram หรือ Facebook จริง; การแจ้งเตือนเด้งจริง (`PUSH_SENDER=mock`); Production ไม่เปลี่ยน; ยังค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ

## เว็บ Staging: ตั้งค่าช่องทางให้ทันทีที่เลือก (PR #725) — 17 ธ.ค. 2026

- **ที่มา:** เจ้าของบอกว่าลูกค้างงที่หน้าตั้งค่า TikTok เด้งขึ้นตอนกด "ถัดไป: เลือกคลิป" และอยากให้แพ็กเกจฟรีกับ YouTube เป็นแบบเดียวกัน จึงตั้งค่า TikTok, YouTube และ Facebook ให้ทันทีที่เลือก พร้อมป้าย "ตั้งค่า … ให้แล้ว · แก้ไข" ที่หายไปเอง ส่วน TikTok ของแพ็กเกจฟรีถามข้อเดียวว่าใครดูได้ เจ้าของอนุญาตรวม PR และอัปเดตเว็บ Staging ด้วย "รวมเลย"
- **ตัวที่ deploy:** main `4cf8e14d` (merge PR #725 เท่ากับ head `3dab3b4f` ซึ่งมี main `35216396` อยู่แล้ว); workflow CI ยังปิดอยู่ จึงใช้ผลรันทุกขั้นของ `ci.yml` บนเครื่องที่ `e1ddc903` ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/725#issuecomment-7799464779)): ผ่าน 19 ขั้น, API ผ่าน 7,139 ข้อ, `flutter analyze` ไม่มีปัญหา, Flutter ทั้งชุดผ่าน 11,013 ข้อ ข้าม 15; `3dab3b4f` เพิ่มแค่เอกสาร และรันเทสต์ที่อ่าน `apps/mobile/README.md` ซ้ำแล้วผ่าน
- **API Staging:** ไม่ได้ deploy ใหม่ เพราะ PR #725 แก้เฉพาะแอป ไม่มีการเปลี่ยน API หรือข้อมูลที่เก็บ
- **เว็บ Staging:** build จาก `4cf8e14d` (`flutter build web --release` ด้วย `staging.local.json`, `POSTDEE_STAGING_BUILD=true` และ `SENTRY_DSN` ว่าง) อัปโหลดเป็น Cloudflare Pages deployment `db2ad1e4` พร้อมไฟล์ `_headers`; `main.dart.js` SHA-256 `a9cd283325a2b890…` ชี้ `postdee-api-staging.onrender.com` และตรงกันทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` มี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; หน้าแรกเปิดได้โดยไม่มี error ใน console; `/#/calendar` ไปที่ `/app/` ซึ่งเปิดหน้าหลักของบัญชีที่ล็อกอินอยู่ในเบราว์เซอร์พร้อมแถบ STAGING ไม่มี error; หน้าสร้างโพสต์บนเว็บเป็นอีกหน้าที่เริ่มจากเลือกวิดีโอ จึงไม่มีขั้นเลือกช่องทางแบบในแอป และงานนี้ไม่เปลี่ยนอะไรที่เห็นบนเว็บ
- **มือถือจำลอง (Pixel_8, บัญชี Pro):** รุ่น 12346 (x86_64 profile, `--build-number=8346`, SHA-256 `357cb626ca09e46dfeab58691eb16c4e628eefc8cb875644ae4f2a5da2d190a8`, จาก `e1ddc903`) ติดตั้งทับ 12344 ด้วยตัวติดตั้งแบบปลอดภัย (ลดเกณฑ์พื้นที่สำรองเหลือ 100 MB ชั่วคราวแล้วคืนค่า `null`, UID 10197 คงเดิม, แฮชตรง) แล้วเดินทดสอบผ่าน: กด TikTok และ YouTube แล้วขึ้นป้ายที่หายไปเอง ไม่มีหน้าเด้ง; "แก้ไข" เปิดหน้าตั้งค่า YouTube ที่ตอบ "ไม่ใช่" ไว้แล้วทั้งสองข้อ; ช่องโปรไฟล์ Facebook (แจ้งเตือน) ไม่มีป้าย; "ถัดไป: เลือกคลิป" ไปหน้าเลือกคลิปทันที; หน้าตรวจทานมี TikTok ปิดคอมเมนต์/Duet/Stitch กับ "เมื่อโพสต์ ถือว่าคุณยอมรับเงื่อนไขการใช้เพลงของ TikTok" และ YouTube "สำหรับเด็ก: ไม่ใช่"; ออกโดยไม่บันทึก ไม่ได้ส่งอะไร
- **ยังไม่ได้พิสูจน์:** คำถาม "ใครดูวิดีโอนี้ได้" ของแพ็กเกจฟรีและป้ายของเพจ Facebook บนเครื่องจริง (บัญชีทดสอบเป็น Pro และไม่ได้ต่อเพจ; มีเทสต์ครอบคลุม); ไม่ได้โพสต์ด้วยบัญชีจริง; ไม่ได้แตะ Production, environment variable, Firebase, R2, DNS หรือ Cloudflare zone

## API และเว็บ Staging: แอปฝั่ง Instagram และ Facebook หลายแบบในชุดบัญชีเดียว (PR #722) — 17 ธ.ค. 2026

- **ที่มา:** ต่อจาก PR #721 ตามที่เจ้าของอนุญาตล่วงหน้าให้ทำจนเสร็จ ทดสอบบนมือถือจำลอง และรวมโดยไม่ต้องถาม; PR #722 เป็นฝั่งแอป หน้าเชื่อมต่อแบบกลุ่ม Instagram/Facebook และข้อกำหนดการใช้บริการที่บอกว่าแต่ละชุดบัญชีมีได้แบบละหนึ่ง
- **ตัวที่ deploy:** main `dc56212c` (merge PR #722 เท่ากับ head `c8c6cc02` ที่ทดสอบ ซึ่งมี main `3b324e8d` อยู่แล้ว); workflow CI ยังปิดอยู่ จึงใช้ผลรันทุกขั้นของ `ci.yml` บนเครื่อง ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/722#issuecomment-7791918610)): ผ่าน 19 ขั้น, API ผ่าน 7,139 ข้อ, `flutter analyze` ไม่มีปัญหา, Flutter ทั้งชุดผ่าน 11,000 ข้อ ข้าม 15
- **API Staging:** [`dep-dchjr0uq1p3s73cq6qfg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dchjr0uq1p3s73cq6qfg) Live 08:41 น. (17 ธ.ค. 01:41 UTC) แทน `dep-dchiekbl550s73dj5ta0` (`3b324e8d`); ไม่มี migration ใหม่ เปลี่ยนแค่หน้ากฎหมายที่สร้างจากเอกสาร; `/ready` 200 database และ queue `ok`; `GET /posts` ไม่ล็อกอินได้ 401; `/terms` มี "แบบละหนึ่งต่อชุดบัญชี" และ `/terms/en` มี "one of each kind per account set"
- **เว็บ Staging:** build จาก `dc56212c` (`flutter build web --release` ด้วย `staging.local.json` และ `POSTDEE_STAGING_BUILD=true`) อัปโหลดเป็น Cloudflare Pages deployment `a8b8d356`; `main.dart.js` SHA-256 `576f1dc7…` ตรงกันทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` มี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; หน้าแรกและ `/app/` เปิดได้โดยไม่มี error ใน console; `/#/calendar` ไปที่ `/app/`; หน้าช่องทางของบัญชีที่ล็อกอินอยู่ในเบราว์เซอร์ (ยังไม่เชื่อมอะไร) แสดงแถวเดียวต่อแพลตฟอร์มเหมือนเดิม
- **มือถือจำลอง (Pixel_8, บัญชี Pro):** รุ่น 12344 (x86_64 profile, `--build-number=8344`, SHA-256 `c4caf17c42a42992535b946d71089b7083a71d245048afb20f29e0fbd38ed2e7`, จาก `154b81a2` ของ PR #722) ติดตั้งทับ 12343 ด้วยตัวติดตั้งแบบปลอดภัย (ลดเกณฑ์พื้นที่สำรองเหลือ 100 MB ชั่วคราวแล้วคืนค่า `null`, UID 10197 คงเดิม, แฮชตรง) แล้วเดินทดสอบผ่าน:
  - **หน้าเชื่อมต่อ:** ช่อง IG ส่วนตัวที่ย้ายมาตอน #721 อยู่ในกลุ่ม Instagram ที่มีปุ่ม "เพิ่ม"; เพิ่มโปรไฟล์ Facebook และกลุ่ม Facebook ได้ หน้าเลือกแบบครั้งที่สองขึ้น "เพิ่มแล้ว · โปรไฟล์ Facebook" และ "แต่ละบัญชีเพิ่มได้อย่างละ 1"
  - **สร้างโพสต์:** สามแบบอยู่คนละแถว แถบเครดิตบอกว่าช่องทางแจ้งเตือนไม่ใช้เครดิต แคปชั่นแยกตามช่องทางมีครบสามแบบ หน้าตรวจทานมีสามการ์ด กด "ยืนยันส่ง 3 ช่องทาง" ได้โพสต์แจ้งเตือนเดียว และแจ้งเตือนในแอปขึ้น "ถึงเวลาโพสต์ลง Instagram และ Facebook"
  - **ตอบผล:** IG ตอบโพสต์แล้ว โปรไฟล์ตอบยังไม่ได้โพสต์ (หน้ายืนยันบอก Facebook) กลุ่มตอบโพสต์แล้ว; ปฏิทินมีโพสต์เดียวพร้อมสามแบบ ("โพสต์บางส่วน"); เครดิตคงที่ 794; log Staging ไม่มี error หรือ warning
  - **ที่แก้หลังเดินทดสอบ (`c8c6cc02`):** ชื่อช่องทางที่ยังเป็นชื่อเริ่มต้นขึ้นซ้ำใต้ชื่อแถวในหน้าสร้างโพสต์และการ์ดตรวจทาน และกลุ่มที่ชื่อขึ้นต้นด้วย "กลุ่ม" ขึ้น "กลุ่ม · กลุ่ม…"
- **ไม่ได้ติดตั้ง:** รุ่น 12345 (`c8c6cc02`, SHA-256 `acf6445b8f2b67d6fb6f028235fb4e7847f741fa89fe7903a2797158fdde8371`) ติดตั้งไม่ได้เพราะมือถือจำลองเหลือที่ 223 MB (ไม่ได้ลบไฟล์ใดในเครื่อง) 12344 ยังอยู่และแฮชตรง; POCO รุ่น 10343 (arm64 profile, `--build-number=8343`, SHA-256 `064c20280086137bbf89c1d1479246c50ae39d5b1983c35b02ce3755cc2c8160`, `E:\PostDeeBuild\apk-10343`, จาก `dc56212c`) สร้างไว้แต่ยังไม่ได้ติดตั้ง และห้ามติดตั้ง 10342 แล้ว
- **ไม่ได้ทำ:** การส่งคลิปเข้าแอป Instagram หรือ Facebook จริง; การแจ้งเตือนเด้งจริง (Staging ยังเป็น `PUSH_SENDER=mock`); Production ไม่เปลี่ยน; ยังค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ (ครอบคลุมถึง #722)

## API Staging: Instagram ส่วนตัว โปรไฟล์ และกลุ่ม Facebook เป็นแพลตฟอร์มของตัวเอง (PR #721) — 17 ธ.ค. 2026

- **ที่มา:** เจ้าของอยากให้ชุดบัญชีหนึ่งชุดมีได้พร้อมกันทั้ง IG มืออาชีพ (อัตโนมัติ) กับ IG ส่วนตัว (แจ้งเตือน) และเพจ (อัตโนมัติ) โปรไฟล์ กับกลุ่ม Facebook (แจ้งเตือน) แบบละ 1 ต่อชุด แล้วอนุญาตล่วงหน้าให้ทำจนเสร็จ ทดสอบบนมือถือจำลอง และรวมโดยไม่ต้องถาม ("ไม่ต้องถามฉันนะ ฉันอนุญาตล่วงหน้าเลย")
- **ตัวที่ deploy:** main `3b324e8d` (merge PR #721 เท่ากับ head `4b3ba659` ที่ทดสอบ ซึ่งมี main `a9834412` อยู่แล้ว); workflow CI ยังปิดอยู่ จึงใช้ผลรันขั้น Backend API ทุกขั้นของ `ci.yml` บนเครื่อง ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/721#issuecomment-7789979096)): ผ่าน 15 ขั้น, API ผ่าน 7,139 ข้อ ข้าม 250; งาน Flutter ข้ามตามที่ออกแบบเพราะ PR แก้แค่ `apps/api/` กับเอกสาร
- **Deploy:** [`dep-dchiekbl550s73dj5ta0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dchiekbl550s73dj5ta0) Live 07:07 น. (17 ธ.ค. 00:07 UTC) แทน `dep-dchg2tavcj2c73c5qk0g` (`7ce21e1a`); migration `20261218100000_reminder_platform_values` และ `20261218100100_reminder_platform_backfill` ลงสำเร็จ ("All migrations have been successfully applied") ช่อง IG ส่วนตัวที่ทดสอบไว้ย้ายเป็น `INSTAGRAM_PERSONAL`
- **ย้อนกลับ:** ต้องรัน `apps/api/prisma/rollback/20261218_reminder_platform_values_reverse.sql` กับฐานข้อมูล Staging ก่อน แล้วจึง deploy `7ce21e1a` (ดู API-history)
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 database และ queue `ok` พร้อม `Cache-Control: no-store`; `GET /posts` และ `POST /social-connections/INSTAGRAM_PERSONAL/reminder` ไม่ล็อกอินได้ 401; log ช่วง deploy ไม่มี error หรือ warning
- **แอปที่ติดตั้งอยู่:** มือถือจำลองรุ่น 12343 (x86_64 profile, `--build-number=8343`, SHA-256 `9ba039499b29e226f8a7f849a865945e8a249da3260545f6c5307096ae16fdea`, จาก `265798ae` ของ PR #720) ผ่านการเดินทดสอบข้อความ 6 จุดก่อน deploy นี้ (บัญชี Pro: เพิ่ม IG ส่วนตัว, โพสต์เลย, หน้าโพสต์ตามการแจ้งเตือน, เครื่องไม่มีแอป IG, ยืนยันยังไม่ได้โพสต์) และเจอคำว่า "อีกครั้ง" ถูกตัดบรรทัด ซึ่งแก้ใน PR #720 แล้ว หลัง deploy นี้รุ่น 12342, 12343 และ POCO 10342 จะไม่เห็นช่องทางแจ้งเตือนจนกว่าจะติดตั้งแอปรุ่นใหม่ (ตั้งใจ)
- **ไม่ได้ทำ:** Production ไม่เปลี่ยน; เว็บ Staging ยังไม่ได้อัปโหลดใหม่; `render.staging.yaml` ยังตั้ง `REMINDER_CHANNELS` เป็น `"off"` (ค่าจริงใน Dashboard เป็น `on`); ยังค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อเปิด workflow กลับ (ครอบคลุมถึง #721)

## API Staging: เปิดสวิตช์ช่องทางแบบแจ้งเตือน และแอปฝั่งแจ้งเตือน (PR #719) — 17 ธ.ค. 2026

- **ที่มา:** เจ้าของอนุมัติ ("โอเคอนุมัติ") ให้รวมงานฝั่งแอป เปิดสวิตช์ระบบแจ้งเตือนบนเซิร์ฟเวอร์ Staging สร้างแอป Staging ลงมือถือ และลองส่งคลิปเข้า IG จริง ต่อมาสั่ง "ทดสอบบนแอปจำลองก่อน"
- **ตัวที่ deploy:** main `7ce21e1a` (merge PR #719; head `fd3a2034` มี main `c46be34b` อยู่แล้ว และ main ไม่ขยับระหว่างนั้น); workflow CI ยังปิดอยู่ จึงใช้ผลรันทุกขั้นของ `ci.yml` บนเครื่องบน `fd3a2034` ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/719#issuecomment-7786236458)): API ผ่าน 7,101 ข้อ, audit ผ่าน, Staging CI guard 21 ผ่าน, `flutter analyze` ไม่มีปัญหา, Flutter ทั้งชุดผ่าน 10,924 ข้อ
- **ค่าตั้งค่าที่เปลี่ยน:** `REMINDER_CHANNELS=on` ใน Render Dashboard ของ `postdee-api-staging` (เจ้าของอนุมัติ); `render.staging.yaml` ยังตั้ง `"off"` ไว้ จึงต่างจากค่าจริง แบบเดียวกับ `SOCIAL_PUBLISHER`; ปิดกลับได้โดยตั้งค่าเป็น `off` แล้ว deploy
- **Deploy:** การบันทึกค่าตั้งค่าสั่ง deploy [`dep-dchg2tavcj2c73c5qk0g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dchg2tavcj2c73c5qk0g) จาก `7ce21e1a` Live 04:25 น. (16 ธ.ค. 21:25 UTC) แทน `dep-dchcs7c9v7es73aq3770` (`c46be34b`, ใช้ย้อนกลับได้); "No pending migrations to apply"
- **ตรวจหลัง deploy:** เซิร์ฟเวอร์เปิดขึ้นโดยไม่มี error ของค่าตั้งค่า (`PUBLISH_QUEUE=memory` ตามที่สวิตช์ต้องการ); `/health` 200; `/ready` 200 database และ queue `ok`; `GET /posts`, `GET /posts/x/reminders` และ `POST /social-connections/INSTAGRAM_REELS/reminder` ไม่ล็อกอินได้ 401; หน้า `/privacy` มีบรรทัดเรื่องช่องทางแจ้งเตือน "(เมื่อเปิดใช้)" จากไฟล์กฎหมายที่สร้างใหม่ใน PR #719
- **APK:** POCO รุ่น 10342 (arm64 profile, `--build-number=8342`, SHA-256 `3ed1aade043c23d5b16957d097400cd966d02b14845d5b297c798232a143e0e8`, `E:\PostDeeBuild\apk-10342`) สร้างจาก `7ce21e1a` แต่ยังไม่ได้ติดตั้ง เพราะตอนนั้นไม่มีมือถือต่อกับคอม; มือถือจำลอง Pixel_8 รุ่น 12342 (x86_64 profile, `--build-number=8342`, SHA-256 `3bfc73577e749234567565a18ecc16338a4b614edfd50d3952515cd8b4daa072`, `E:\PostDeeBuild\apk-12342`) ติดตั้งทับ 12338 ด้วยตัวติดตั้งแบบปลอดภัย โดยลดเกณฑ์พื้นที่สำรองเหลือ 100 MB ชั่วคราวตามที่เจ้าของอนุมัติ ("ติดตั้งเลย") แล้วคืนค่าเดิม (`null`); UID 10197 คงเดิม และแฮชของแอปที่ติดตั้งตรงกับไฟล์
- **ผลบนมือถือจำลอง (บัญชี Pro): PASS**
  - **เพิ่มช่องทาง:** เชื่อมต่อ Instagram → "ส่วนตัว" → "ใช้การแจ้งเตือนให้โพสต์" → ตั้งชื่อ → ช่องทางขึ้นว่า "แจ้งเตือนให้โพสต์เอง" โดยไม่ต้องล็อกอิน
  - **ตั้งเวลา:** โพสต์ตั้งเวลา 21:58 (เวลาเครื่อง GMT) ขึ้น "รอเวลาเตือน" แล้วเปลี่ยนเป็น "รอคุณโพสต์" ตรงเวลา และหน้าแรกมีการ์ด "มี 1 โพสต์รอคุณโพสต์เอง"
  - **ส่งคลิป:** หน้า "โพสต์ตามการแจ้งเตือน" โหลดคลิปแล้วเปิดหน้าต่างแชร์ของ Android เพราะเครื่องไม่มีแอป Instagram (ทางสำรองตามที่ออกแบบ)
  - **ตอบผล:** "ยังไม่ได้โพสต์" ถามยืนยันแล้วเป็น "ไม่ได้โพสต์" และการ์ดหายไป; รอบ "โพสต์เลย" ขึ้น "รอคุณโพสต์" ทันที และตอบ "โพสต์แล้ว" ได้ "คุณโพสต์แล้ว"
  - **เครดิต:** เครดิตโพสต์คงที่ 794 (Pro ไม่หัก)
  - **Facebook และ log:** หน้าเลือกแบบบัญชี Facebook มี เพจ / โปรไฟล์ส่วนตัว / กลุ่ม; log Staging ช่วงทดสอบไม่มี error และไม่มีคำขอที่ตอบ 4xx หรือ 5xx
- **ข้อความที่ต้องแก้ (เจ้าของสั่ง "แก้ก่อนเลย", PR ถัดไป):**
  - การ์ดช่องทางแจ้งเตือนในหน้าตรวจทานแสดงตัวเลือกของการโพสต์อัตโนมัติ
  - หน้าหลังกดส่งเขียนว่า "จะโพสต์" และ "กำลังส่ง"
  - หน้ายืนยัน "ยังไม่ได้โพสต์" พูดถึงเครดิตแม้ Pro
  - ชื่อช่องทางขึ้นซ้ำสองบรรทัด
  - เครื่องที่ไม่มีแอป IG ยังบอกให้เลือก Instagram จากรายการแอป
  - ขั้นเลือกคลิปบอก "ช่องทางละ 1 เครดิต" แม้ Pro เลือกแต่ช่องทางแจ้งเตือน
- **ไม่ได้ทำ:** การส่งคลิปเข้าแอป Instagram จริง (ต้องใช้ POCO ซึ่งมีแอป IG); การแจ้งเตือนเด้งจริง (Staging ยังเป็น `PUSH_SENDER=mock` จึงทดสอบผ่านการ์ดบนหน้าแรกแทน); เว็บ Staging ไม่ได้ build ใหม่; Production ไม่เปลี่ยน (สวิตช์ปิด); `apps/api/.env.example` ยังขาด `REMINDER_CHANNELS=off`; ยังค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อเจ้าของเปิด workflow กลับ (ครอบคลุมถึง #719); คลิปทดสอบ `/sdcard/Movies/PostDeeTest/PostDeeReminderTest13s.mp4` ยังอยู่ในมือถือจำลองไว้ใช้ทดสอบรอบถัดไป

## API Staging: ช่องทางแบบแจ้งเตือน ฝั่งเซิร์ฟเวอร์ สวิตช์ปิด (PR #718) — 17 ธ.ค. 2026

- **ที่มา:** เจ้าของอยากให้ลูกค้าใช้ Instagram ส่วนตัว และ Facebook โปรไฟล์หรือกลุ่ม ได้แบบ "แจ้งเตือนให้โพสต์เอง" (ทุกแพ็กเกจ รวมฟรี; Pro และ Business ไม่หักเครดิต; ไม่ได้โพสต์หรือไม่ตอบไม่คืนเครดิต) แล้วสั่ง "รวมได้เลย ขึ้น Staging ด้วย"
- **ตัวที่ deploy:** main `c46be34b` (merge PR #718; ไฟล์เท่ากับ head `01b097a3` ที่ตรวจ: `git diff --name-only 01b097a3 c46be34b` ว่าง); workflow CI ยังปิดอยู่ จึงรันทุกขั้นของ `ci.yml` บนเครื่องบน `01b097a3`: API ผ่าน 7,101 ข้อ, audit ผ่าน, Staging CI guard 21 ผ่าน, `flutter analyze` ไม่มีปัญหา, Flutter ทั้งชุดผ่าน 10,778 ข้อ; เทสต์ฐานข้อมูลจริง (PostgreSQL 18 ชั่วคราว) ผ่าน ยกเว้น `adminUsageDatabase` 1 ข้อที่ตกบน main เดิมอยู่แล้ว
- **Deploy:** [`dep-dchcs7c9v7es73aq3770`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dchcs7c9v7es73aq3770) Live 00:46 น. (16 ธ.ค. 17:46 UTC) แทน `dep-dch550g473hc738956ag` (`5209cf74`, PR #712, Live 16 ธ.ค. 15:59 น. / 08:59 UTC ซึ่งยังไม่เคยบันทึกที่นี่; ใช้ย้อนกลับได้); migration `20261216120000_reminder_channels` (เพิ่มคอลัมน์อย่างเดียว) "All migrations have been successfully applied"
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 database และ queue `ok` พร้อม `Cache-Control: no-store`; `GET /posts`, `GET /posts/x/reminders` และ `POST /social-connections/INSTAGRAM_REELS/reminder` ไม่ล็อกอินได้ 401; log ช่วง deploy ไม่มี error
- **ไม่ได้ทำ:** `REMINDER_CHANNELS` ยังปิด (`render.staging.yaml` ตั้ง `"off"`; การเปิดคือแก้ค่าตั้งค่า ต้องให้เจ้าของอนุมัติ); แอปที่ติดตั้งอยู่ยังไม่มีหน้าจอส่วนนี้ (PR แอปยังไม่ merge); ไม่มี APK หรือเว็บใหม่; Production ไม่เปลี่ยน; `apps/api/.env.example` ยังขาดบรรทัด `REMINDER_CHANNELS=off` (ให้ Codex เพิ่ม); ยังค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อเจ้าของเปิด workflow กลับ

## เว็บ Staging: หน้าหลักเว็บแบบสองคอลัมน์ (แบบ 3, PR #713) — 16 ธ.ค. 2026

- **ที่มา:** เจ้าของส่งภาพหน้าหลักบนเว็บมาบอกว่าดูงงและไม่สมส่วน ผมทำตัวอย่าง 3 แบบบน design canvas เจ้าของเลือก "แบบ 3" แล้วสั่ง "รวมและขึ้น Staging"
- **สิ่งที่เปลี่ยน (เว็บจอกว้างเท่านั้น):** คอลัมน์หลักมีตัวเลขโพสต์ 3 ช่องในการ์ดเดียว (บัญชีที่ยังไม่มีโพสต์เห็นการ์ด "เริ่มโพสต์แรกของคุณ" แทน) ตามด้วยตารางโพสต์ล่าสุด คอลัมน์ข้าง 340 px มี "ถัดไป" ช่องทางพร้อมสถานะทีละช่อง (แทนช่อง "เชื่อมแล้ว x / y") และลิงก์ร้าน จอที่แคบกว่าราว 1000 px คอลัมน์ข้างย้ายลงล่าง ไม่มีข้อความใหม่ ทุกข้อความมีครบ 7 ภาษาอยู่แล้ว
- **ตรวจก่อน merge:** `/code-review medium` ไม่พบข้อ Important พบข้อเล็ก 3 ข้อ แก้ 2 ข้อ อีกข้อตรวจภาพที่ 900 px แล้วไม่ต้องแก้; workflow CI ยังปิดอยู่ (`disabled_manually`) จึงรันทุกขั้นของ `ci.yml` บนเครื่อง ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/713#issuecomment-7766582778)): API ผ่าน 7,030 ข้อ, audit ผ่าน, Staging CI guard 21 ผ่าน, `flutter analyze` ไม่มีปัญหา, Flutter ทั้งชุดบน `6aa9e397` ผ่าน 10,777 ตก 1 ข้อ (`ui_copy_catalog_coverage_test`: ป้ายโหลดช่องทางเป็นข้อความใหม่ที่ไม่มีคำแปล) แก้ใน `8ab66d06` ให้ใช้ "Loading channels" ที่มีคำแปลแล้ว และรันเทสต์ข้อนั้นกับเทสต์เว็บและคำแปลซ้ำบน `8ab66d06` ผ่าน 99 ข้อ; merge ตามที่เจ้าของอนุญาตเป็น main `d235fdd9` (ไฟล์เท่ากับ head ที่ตรวจ)
- **เว็บไซต์ Staging:** build จาก `d235fdd9` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `b1e9495c` พร้อมไฟล์ `_headers`; ก่อนอัปโหลดเว็บเสิร์ฟ deployment `28e2622e` จาก `5a62969` (อัปโหลดโดยงานอีกชุดไม่กี่นาทีก่อน) ซึ่งรวมอยู่ใน `d235fdd9` แล้ว; `staging.postdee.link`, `postdee-web-staging.pages.dev` และ `b1e9495c.postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `b90ae301c090c8fd` ตรงกับที่ build (เดิม `1c37227dba8fed37`); `/`, `/app/` และ `main.dart.js` ตอบ `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY`; ใน bundle มี API แค่ `postdee-api-staging.onrender.com`; หน้า `/` และ `/app/` เปิดในเบราว์เซอร์ไม่มี error มีแถบ STAGING; `/#/calendar` ไปที่ `/app/#/calendar` แล้วแอปพาไปหน้าเข้าสู่ระบบเพราะยังไม่ล็อกอิน เหมือน build ก่อนหน้า
- **ตรวจหน้าจอจริงก่อนหน้า:** build เดียวกันนี้ (ต่างกันแค่ค่าเชื่อมต่อ) รันบนเครื่องกับเซิร์ฟเวอร์จำลอง ที่ 1600, 1366, 1024 และ 900 px ทั้งไทยและอังกฤษ บัญชีใหม่และบัญชีที่มีโพสต์ ไม่มีส่วนไหนล้นหรือซ้อน
- **ไม่ได้ทำ:** ไม่ได้ล็อกอินบัญชีจริงบนเว็บ Staging (เป็นของเจ้าของ); API, ค่าตั้งค่า, Firebase, R2, DNS และเว็บ Production ไม่เปลี่ยน; ยังค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อเจ้าของเปิด workflow กลับ

## API Staging: งานดึงยอดวิวเลิกถามโพสต์ที่ถูกลบที่ PostProxy แทนการข้ามทั้งชุด (PR #701) — 16 ธ.ค. 2026

- **ที่มา:** เจ้าของส่งอีเมล Sentry `POSTDEE-API-H` ("PostDee server error", `postStats.sync.getPostStats`) มาถามว่ามีปัญหาไหม; log Staging เวลา 01:25 น. (15 ธ.ค. 18:25 UTC) มี `POST_STATS_SYNC_BATCH_SKIPPED kind: 'bad_response' rows: 2` คือคลิป YouTube ทดสอบ 2 ตัวของการทดสอบจริง PR #689 ที่ลบใน PostProxy dashboard ไปราว 00:02 น.; PostDee ยังเก็บเป็นประวัติที่เผยแพร่แล้ว คำตอบของ PostProxy สำหรับโพสต์ที่ลบจึงทำให้ทั้งชุดพลาด จะแจ้งเตือนซ้ำ 30 วันและโพสต์อื่นในชุดเดียวกันไม่ได้อัปเดตยอด; Production ไม่มีชุดที่ข้ามเลย 12–15 ธ.ค.; เจ้าของสั่ง "แก้เลย"
- **ตัวที่ deploy:** main `ef20590f` (merge PR #701 หลัง `ci.yml` run [`49633443693`](https://github.com/NOI56/PostDeeMobile/actions/runs/49633443693) ของ PR เขียว: Backend API ผ่าน, Flutter Mobile ข้ามตามที่ออกแบบเพราะแก้แต่ `apps/api/` กับเอกสาร; `git diff --name-only 00a038bf ef20590f` ว่าง); deploy [`dep-dcgpp0om7kps739i2vo0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcgpp0om7kps739i2vo0) Live 03:02 น. (15 ธ.ค. 20:02 UTC) แทน `dep-dcgnf60m7kps739bnlg0` (`4dd8235f`, ใช้ย้อนกลับได้); ไม่มี migration ค้าง ("No pending migrations to apply")
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 database และ queue `ok` พร้อม `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอิน 401; ไม่มี log ระดับ warn หรือ error ตั้งแต่ deploy ถึง 04:12 น.
- **ผลกับข้อมูลจริง: PASS** รอบดึงยอด 04:02 น. (21:02:40 UTC) log `Post stats sync gave up a post PostProxy no longer has { code: 'POST_STATS_SYNC_POST_GONE', rows: 1 }` สองครั้ง แล้ว `Post stats sync { calls: 5, updated: 0, checked: 0, skippedBatches: 0, gone: 2 }` (ชุด 2 โพสต์พลาด แบ่งเหลือทีละโพสต์ แต่ละโพสต์ถาม PostProxy ว่ายังมีอยู่ไหมแล้วได้ 404); ไม่มีอีเมล Sentry ใหม่หลัง 01:25 น.; ทั้งสองแถวจะไม่ถูกถามอีก
- **ไม่ได้ทำ:** Production ไม่เปลี่ยน (API Production ยังเป็นโค้ดเดิม); ไม่มี APK หรือเว็บใหม่; การตรวจ `ci.yml` บน main ที่สั่งไว้ ([`49634177219`](https://github.com/NOI56/PostDeeMobile/actions/runs/49634177219)) Backend API ผ่าน แต่ถูกยกเลิกจากบัญชี NOI56 ระหว่างรันเทสต์ Flutter
- **ข้อสังเกต:** ป้ายรุ่นใน Sentry ของ Staging (`SENTRY_RELEASE`) ยังเป็น `postdee-api@a0540a35…` ของ 23 ต.ค. จึงไม่ตรงกับโค้ดที่รันจริง การแก้ต้องเปลี่ยนค่าตั้งค่า Render ซึ่งต้องให้เจ้าของอนุมัติก่อน

## เว็บ Staging: ลบโค้ด ข้อความแปล ไฟล์ และเอกสารที่ไม่ได้ใช้แล้ว (PR #702) — 16 ธ.ค. 2026

- **ที่มา:** เจ้าของถามว่ามีอะไรที่ออกแบบหรือทำไว้แล้วไม่ได้ใช้และควรลบไหม ผมสำรวจแบบอ่านอย่างเดียว แล้วแบ่งเป็นกลุ่ม A (ลบได้อย่างปลอดภัย ลูกค้าไม่เห็นความต่าง), B (เจ้าของตัดสิน) และ C (ไม่แตะ) เจ้าของสั่ง "ลบกลุ่ม A เลย"
- **สิ่งที่ลบ (แอป เว็บ เซิร์ฟเวอร์ และเอกสาร ยังไม่อยู่ใน build ร้านค้าใด):**
  - **ข้อความแปล:** ลบข้อความที่ไม่มีหน้าจอไหนใช้ 183 ประโยค ออกจากทั้ง 7 ภาษา เหลือ 2,792 จาก 2,975
  - **โค้ดแอป:**
    - ตัวเลือกแคปชั่นของชุดคลิปที่ไม่มีทางเปิดถึง
    - ทางซื้อแพ็กเติมใหม่ (เลิกขายตั้งแต่ 24 พ.ย.) ส่วนการยืนยันแพ็กที่จ่ายแล้วยังอยู่
    - ตัวดึงสถิติแบบเก่า และ `listScheduledPosts`
    - ภาพประกอบขั้น onboarding ที่ไม่ได้ใช้
    - ตัวช่วยที่มีแต่เทสต์เรียกใช้
    - คำสั่ง `isAvailable` ใน `ClipCutter.kt`
  - **ไฟล์ในแอป:** ลบ `Prompt-Black.ttf` และย้ายไอคอนสำหรับร้านค้าออกจากตัวแอปไปไว้ที่ `apps/mobile/store_assets/` แอปเล็กลงประมาณ 650 KB
  - **เซิร์ฟเวอร์:** ลบโครงตรวจการซื้อของ Apple/Google Play ที่ไม่เคยถูกเรียก พร้อม dependency `@apple/app-store-server-library`, ลบ hook `plannedRoutes` ที่ว่าง และลบ benchmark เปรียบเทียบการถอดเสียง
    - ไม่เปลี่ยน route, migration หรือ environment variable จึงไม่ได้ deploy API
  - **เอกสาร:** ลบแผนงาน spec และบันทึกทดสอบของฟีเจอร์ตัดต่อด้วย AI ที่เลิกไปแล้ว
  - **เก็บไว้ตามตาราง Retired Features:**
    - หน้าเทมเพลต
    - growth tool store
    - Media3 overlay
    - ฟิลด์ของร่างเก่า
    - คอลัมน์ฐานข้อมูล
- **ตรวจก่อน merge:**
  - ตรวจโค้ดตัวเองด้วย `/code-review medium` ไม่พบข้อ Important พบข้อเล็ก 2 ข้อ ไม่ได้แก้ทั้งสองข้อ
    - หน้าพรีวิวออกแบบที่รันเองยังใช้ข้อความภาษาอังกฤษ 1 ข้อความ
    - เมธอดซื้อแพ็กเติมของ gateway ไม่มีใครเรียกแล้ว
  - GitHub ไม่สร้าง run ให้ PR นี้เลย เพราะเจ้าของปิด workflow CI ไว้ระหว่างรอเรื่องขอเงินคืน (`gh workflow list` แสดง `CI disabled_manually`)
  - จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `b707e363` ซึ่งอยู่บน main `ef20590f` ผ่านครบ 19 ขั้น ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/702#issuecomment-7749264425))
    - เทสต์ API ผ่าน 7,024 ข้อ
    - `flutter test` ผ่าน 10,736 ข้อ ข้าม 15
  - เจ้าของอนุญาตให้ merge จากหลักฐานนี้ ("รวมเลย") เป็น main `b268aa30`
- **ลองบนเครื่องจำลอง:**
  - Pixel_8 ติดตั้ง APK profile x86_64 รุ่น 12335 จาก `b707e363` (SHA-256 `9ed5a0cb…`) ผ่านตัวติดตั้งที่ป้องกันข้อมูล
    - ลดพื้นที่สำรองเป็น 100 MB ชั่วคราว แล้วคืนค่าเดิม `null`
    - UID และข้อมูลเดิมยังอยู่
  - เปลี่ยนแอปเป็นภาษาญี่ปุ่น แล้วเปิดหน้าต่อไปนี้ ทุกหน้าแปลครบ ไม่มีข้อความหลุดเป็นภาษาอังกฤษ
    - บัญชี และหน้าแพ็กเกจ (รวมบรรทัดเครดิตที่ซื้อไว้)
    - สร้างโพสต์ขั้น 1–4 พร้อมหน้าตั้งค่า TikTok
    - กล่องออกโดยไม่บันทึก
    - ลิงก์ร้าน และหน้าปรับแต่ง
  - เปลี่ยนกลับเป็นภาษาไทยแล้ว ฉบับร่างยังมี 24 ชิ้น และไม่ได้โพสต์อะไร
- **เว็บไซต์ Staging:**
  - build จาก `b268aa30` ด้วยค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true` และ `SENTRY_DSN` ว่าง
  - อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `f7bacca7` แทน `1075d75e` (`93abff75`)
    - อัปโหลดครั้งก่อนหน้า `d383c2ea` เป็นไฟล์ชุดเดียวกันแต่ใส่เลข commit ผิด จึงอัปโหลดซ้ำ
  - `main.dart.js` SHA-256 `1f43cbd7cfab7f58…` ชี้ไปที่ `postdee-api-staging.onrender.com` และตรงกับไฟล์ที่ build ทั้งบน `staging.postdee.link` และ `postdee-web-staging.pages.dev`
  - `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
  - ในเบราว์เซอร์ `/` เปิดหน้าแรก และ `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
  - build นี้นำส่วนแอปของ PR #701 ขึ้นเว็บด้วย แต่ PR นั้นแก้แค่ฝั่ง API
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:**
  - ไม่ได้เข้าสู่ระบบบนเว็บด้วยบัญชีจริง และไม่ได้โพสต์จริง
  - ยังไม่ได้ลองภาษาเวียดนาม ฟิลิปปินส์ สเปน และโปรตุเกสบนเครื่อง เทสต์ของแคตตาล็อกตรวจให้แล้ว
  - API Staging ไม่ได้ deploy (PR #702 ไม่เปลี่ยนการทำงานของ API ส่วน PR #701 เป็นงานของอีก session)
  - Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ
  - `ci.yml` บน main ยังค้างอยู่จนกว่าเจ้าของจะเปิด workflow กลับ

## เว็บ Staging: ตั้งค่าทุกช่องทางให้ครบที่ขั้นช่องทาง รวมการยืนยันเงื่อนไขของ TikTok (PR #699) — 16 ธ.ค. 2026

- **ที่มา:** เจ้าของส่งภาพหน้าจอ 3 ภาพจากแอป Staging ภาพแรกเป็นหน้าตรวจทานที่ขึ้น "ตั้งค่า TikTok ยังไม่ครบ" และ "ข้อกำหนดการใช้เพลง TikTok: ยังไม่ยืนยัน" ทั้งที่ตั้ง TikTok ไว้ที่ขั้นช่องทางแล้ว ภาพที่สองเป็นหน้าตั้งค่า TikTok ที่ขึ้น "รอข้อมูลบัญชี TikTok ล่าสุดก่อนตั้งค่าโพสต์ตรง" ภาพที่สามเป็นแถว TikTok ที่ขึ้น "ตรวจสอบบัญชี TikTok และตัวเลือกการโพสต์อีกครั้ง" เจ้าของสั่งให้ตั้งค่าทุกอย่างให้เรียบร้อยที่ขั้นช่องทางก่อนไปเลือกคลิป และไม่ต้องกลับมาแก้ทีหลัง
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):**
  - หน้าตั้งค่า TikTok ที่ขั้นช่องทางถามครบในครั้งเดียว รวมการยืนยันเงื่อนไขการใช้เพลงและนโยบาย Branded Content เดิมถามข้อนี้ตอนตรวจทาน
  - ความยินยอมของ TikTok ผูกกับตัวเลือกของ TikTok เท่านั้น การเปลี่ยนคลิป แคปชั่น หน้าปก เวลา หรือช่องทางไม่ล้างค่าที่ตั้งไว้แล้ว
  - เปิดหน้าตั้งค่าซ้ำ ช่องที่ติ๊กยังอยู่ ตราบใดที่ข้อมูลบัญชีเท่าเดิม
  - เปลี่ยนคลิปแล้วคำตอบของทุกช่องทางยังอยู่ ยกเว้นชื่อ YouTube ที่พิมพ์เอง ซึ่งกลับไปใช้ชื่อจากแคปชั่น
  - ตอนส่งยังอ่านข้อมูลบัญชี TikTok ใหม่ทุกครั้ง แอปถามซ้ำเฉพาะกรณีเปลี่ยนบัญชีหรือข้อมูลบัญชีเปลี่ยน เปิดร่าง ใช้ชุดช่องทาง หรือเข้าสู่ระบบใหม่
  - ลบข้อความ "ยืนยันเงื่อนไขตอนตรวจทาน" ที่ไม่ใช้แล้วออกจากทั้ง 7 ภาษา
  - ไม่เปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:**
  - ตรวจโค้ดตัวเองด้วย `/code-review medium` ไม่พบข้อ Important พบข้อเล็ก 2 ข้อ
    - คำตอบเรื่อง AI และแบรนด์ของ TikTok ติดไปกับคลิปใหม่ ตั้งใจให้เป็นแบบนี้ตามคำสั่งเจ้าของ และหน้าตรวจทานแสดงทุกคำตอบก่อนกดยืนยัน
    - บันทึกใน README ชี้ไปที่บันทึกที่ยังไม่มี แก้แล้ว
  - GitHub Actions เริ่มงานไม่ได้ run `49619839558` จบโดยไม่มี step ทั้งสอง job มีหมายเหตุว่าบัญชีติดเรื่องค่าบริการ และ PR ไม่แก้ `.github/`
  - จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `e1dbfd38` ซึ่งอยู่บน main `fd89a6af` ผ่านครบ 19 ขั้น `flutter test` ผ่าน 10,799 ข้อ ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/699#issuecomment-7746830810))
  - รอบเต็มรอบแรกบน `09f3c127` ล้ม 3 ข้อ เป็นเทสต์ของกฎเดิมใน `platform_publish_settings_test.dart` แก้แล้วก่อนรอบที่ผ่าน
  - merge เป็น main `93abff75`
- **ลองบนเครื่องจำลอง:**
  - Pixel_8 ติดตั้ง APK profile x86_64 รุ่น 12334 จาก `09f3c127` (SHA-256 `ce19d09e…`) ผ่านตัวติดตั้งที่ป้องกันข้อมูล เจ้าของอนุญาตให้ลดพื้นที่สำรองเป็น 100 MB ชั่วคราว และคืนค่าเดิม `null` แล้ว
  - UID 10197 และที่เก็บข้อมูลเดิมไม่เปลี่ยน การล็อกอินและร่าง 24 ชิ้นยังอยู่
  - บัญชี Pro: ตั้ง TikTok ครั้งเดียวที่ขั้นช่องทาง แถวขึ้นว่า "โพสต์ตรง · ทุกคน"
  - ไปเลือกคลิป เขียนแคปชั่น แล้วไปตรวจทาน ไม่มีหน้า TikTok เด้งขึ้น และหน้าตรวจทานขึ้นว่า "ข้อกำหนดการใช้เพลง TikTok: ยืนยันแล้ว"
  - กรณีต่อไปนี้ TikTok ยังพร้อมทุกกรณี และชื่อ YouTube เปลี่ยนตามแคปชั่นใหม่
    - เปลี่ยนคลิปและแก้แคปชั่น
    - เปลี่ยนเป็นตั้งเวลาแล้วเปลี่ยนเวลา
    - เปิดหน้าตั้งค่า TikTok ซ้ำแล้วปิดโดยไม่บันทึก
  - ไม่ได้กดยืนยันส่ง และออกโดยไม่บันทึก
- **เว็บไซต์ Staging:**
  - build จาก `93abff75` ด้วยค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true` และ `SENTRY_DSN` ว่าง
  - อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `1075d75e` แทน `cc0ba5f1` (`94590d0a`)
  - `main.dart.js` SHA-256 `aacfbaf8e02f937a…` ชี้ไปที่ `postdee-api-staging.onrender.com` และตรงกับไฟล์ที่ build ทั้งบน `staging.postdee.link` และ `postdee-web-staging.pages.dev`
  - `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
  - ในเบราว์เซอร์ `/` เปิดหน้าแรก ส่วน `/#/calendar` และ `/app/` ไปจบที่หน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
  - build นี้นำส่วนแอปของ PR #692 และ #698 ขึ้นเว็บ Staging ด้วย
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:**
  - ไม่ได้โพสต์จริงด้วยบัญชีจริง และไม่ได้เข้าสู่ระบบบนเว็บด้วยบัญชีจริง
  - TikTok ยังไม่เคยตรวจว่าการยืนยันเงื่อนไขเพลงก่อนเลือกคลิปผ่านกฎของ TikTok หน้าตรวจทานยังแสดงข้อความยอมรับเงื่อนไขก่อนกดส่ง
  - ลูกค้าในแอป Play จะเห็นการแก้นี้เมื่อมี build ร้านค้ารุ่นถัดไป
  - API Staging ไม่ได้ deploy
  - Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ
  - `ci.yml` บน main ยังค้าง 1 รอบจนกว่า Actions จะกลับมา

## API Staging: บันทึกเหตุผลทุกครั้งที่เซิร์ฟเวอร์ต้องลองส่งโพสต์ให้ PostProxy ใหม่ (PR #697) — 16 ธ.ค. 2026

- **ที่มา:** ในการทดสอบจริงของ PR #689 (หัวข้อถัดไป) ตอนที่ 2 ของชุดคลิปไปถึง PostProxy ช้ากว่าตอนที่ 1 ราว 2 นาที บันทึกของ PostProxy เอง (Publishing Log) ระบุว่าสร้างโพสต์ตอน 16:49:02 และ 16:51:03 UTC โดยไม่มีคำเตือนหรือข้อผิดพลาด ความช้าจึงอยู่ในเซิร์ฟเวอร์ของเรา แต่เซิร์ฟเวอร์ลองส่งใหม่แบบเงียบ เหตุผลเก็บไว้แค่ในฐานข้อมูล ซึ่งเชื่อมต่อจากภายนอกไม่ได้ จึงพิสูจน์สาเหตุไม่ได้ เจ้าของสั่ง "ได้ แก้เลย"
- **สิ่งที่ขึ้น:** ทุกครั้งที่ต้องลองส่งใหม่ จะมี log ระดับ warn `PostProxy create retry` บอก `platform`, `attempt`, `reason` (เช่น `api_conflict_409`, `request_timeout`, `local_media_url_unavailable`) และ `retryInSeconds`; ไม่มีเจ้าของ โพสต์ หรือข้อความจาก PostProxy; ไม่เปลี่ยน route เวลา หรือ environment variable; ไม่มี migration
- **หลักฐาน:** GitHub Actions ยังติดเรื่องค่าบริการ (run 49600609013 ทั้งสอง job 0 ขั้น) PR #697 merge ด้วยการรันทุกขั้นของ Backend API ใน `ci.yml` ในเครื่อง (API 7,033 ผ่าน) ตามความเห็นหลักฐานใน PR; ตรวจโค้ดตัวเอง `/code-review medium` ไม่มีข้อ Important
- **Deploy:** [`dep-dcgnf60m7kps739bnlg0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcgnf60m7kps739bnlg0) commit `4dd8235f` (Merge PR #697) Live 16 ธ.ค. 00:25:09 น. (15 ธ.ค. 17:25:09 UTC) แทน `dep-dcgmgvsipgvc73841k4g` (`612f0d8d`); log: "66 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, `Free plan publisher: postpeer`, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2, ไม่มี error หรือ warn
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`); `GET /posts` และ `/publishing/readiness` ไม่ล็อกอิน 401; `POST /webhooks/postproxy` ที่ไม่มีลายเซ็น 401 `POSTPROXY_WEBHOOK_SIGNATURE_INVALID`
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่รู้สาเหตุของ 2 นาทีนั้น log ใหม่จะบอกเหตุผลเมื่อเกิดอีกครั้ง ถ้าส่งช้าแต่ไม่มี log นี้ แปลว่าไม่ได้เกิดจากการลองใหม่ ต้องดูรอบการทำงานของคิวต่อ; ไม่ได้ deploy Production; `ci.yml` บน main ยังค้าง 1 รอบจนกว่า Actions จะกลับมา

## ทดสอบจริงบน Staging: ตอนของชุดคลิปที่เวลาผ่านไประหว่างอัปโหลด ตั้งเวลาใหม่แล้วโพสต์ขึ้น YouTube ได้ (PR #689) — 15–16 ธ.ค. 2026

- **ที่มา:** หลังอัปเดตเซิร์ฟเวอร์รอบ #684 ผมถามว่า "ให้ผมทดสอบ #689 โดยตั้งเวลาโพสต์ชุดคลิปสั้นๆ ไปที่บัญชีทดสอบของคุณบน Staging แล้วลบโพสต์ทิ้งหลังตรวจเสร็จไหมครับ?" เจ้าของตอบ "ได้ ทดสอบเลย"
- **สถานะรวม: PASS** (Production ไม่เปลี่ยน)
- **ตัวที่ทดสอบ:** API Staging main `612f0d8d` ([`dep-dcgmgvsipgvc73841k4g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcgmgvsipgvc73841k4g)); แอป Staging 12333 จาก main `ee5cebd4` ซึ่งมี PR #689 (`c8627f34`) แล้ว, APK sha256 `5c589d81…` ตรงกับที่ติดตั้ง, อีมูเลเตอร์ Pixel_8 (นาฬิกาเครื่องเป็น GMT เวลาในแอปจึงช้ากว่าเวลาไทย 7 ชม.); บัญชีทดสอบแพ็กเกจ Pro; ช่องทางเดียวคือ YouTube Shorts "Amir Alex" (กลุ่ม PostProxy `L1FeJy`) แบบสาธารณะ (ทุกโพสต์เป็นสาธารณะตั้งแต่ PR #690)
- **คลิปทดสอบ:** `postdee-set-test-689-190s.mp4` ยาว 3:10 นาที 1080×1920 sha256 `6e8198c8…` (ตัวอักษร "STAGING TEST" กับเลขวินาทีวิ่ง) แอปแบ่งให้ YouTube เป็น 2 ตอน 0:00–1:35 และ 1:35–3:10; แคปชั่นพิมพ์เอง "[STAGING TEST] PostDee 2026-12-15 #689 scheduled set test" ไม่ใช้เครดิต AI
- **ทำให้เกิดอาการเดียวกับลูกค้า:** ตั้งตอนที่ 1 เวลา 23:45 น. ตอนที่ 2 เวลา 23:59 น.; ตั้งแต่ 23:44:00 น. หน่วงการอัปโหลดของอีมูเลเตอร์เหลือ 48 kbps (`adb emu network speed 48:0`) แล้วกด "ยืนยันตั้งเวลา 2 ตอน" ตอน 23:44:08 น.; ไฟล์ตอนที่ 1 อัปโหลดเสร็จ 23:44:55 น. แต่คำขอสร้างโพสต์ถึงเซิร์ฟเวอร์หลัง 23:45:00 น. เซิร์ฟเวอร์ตอบ `SCHEDULE_MUST_BE_FUTURE` แอปขึ้น "ส่งโพสต์ไม่สำเร็จ / เวลาตั้งโพสต์ต้องเป็นเวลาในอนาคต"; คืนความเร็วเน็ตเป็นปกติ 23:45:09 น.
- **ผลแต่ละขั้น:**
  1. หน้าตรวจทานของชุด: แถวตอนที่ 1 เวลาเป็นสีแดง "เวลาผ่านไปแล้ว" และ "จะเช็กก่อนว่าส่งไปหรือยัง เพื่อไม่ส่งซ้ำ" ปุ่มล่างเป็น "ส่งส่วนที่เหลือ"
  2. กด "ส่งส่วนที่เหลือ": ขึ้น "เวลาโพสต์ของคลิปนี้ผ่านไปแล้ว เลือกเวลาใหม่แล้วส่งต่อได้เลย ไม่ต้องอัปโหลดซ้ำ" (ก่อน PR #689 ขึ้น "ยังยืนยันผลการส่งครั้งก่อนไม่ได้" ทุกครั้งและส่งต่อไม่ได้เลย)
  3. เปิดตอนที่ 1 กด "เลือกเวลาใหม่": แอปถามเซิร์ฟเวอร์แล้วขึ้น "คลิปนี้ยังไม่ได้ส่ง เลือกวันและเวลาใหม่ได้เลย" และเปิดวันเวลาให้แก้; ตั้งเป็น 23:54 น.
  4. กด "ส่งส่วนที่เหลือ" ตอน 23:48:46 น.: ตอนที่ 1 ไปจาก "ตรวจความพร้อม" ถึง "กำลังสร้างโพสต์" โดยไม่มีขั้นอัปโหลด ส่วนตอนที่ 2 อัปโหลด 2.9 MB ตามปกติ แล้วขึ้น "PostDee รับครบทั้งชุดแล้ว" (23:54 และ 23:59 น.)
  5. ไม่อัปโหลดซ้ำ: ใน R2 bucket `postdee-staging` มีไฟล์ของคลิปนี้แค่ 2 ไฟล์ ตอนที่ 1 เมื่อ 23:44:55 น. (2,940,365 ไบต์) และตอนที่ 2 เมื่อ 23:49:16 น. (3,064,171 ไบต์) ไม่มีไฟล์ตอนที่ 1 ชุดที่สองตอนส่งใหม่
  6. ขึ้นจริงตรงเวลา: PostProxy `G1tevoY` (ตอนที่ 1) สร้าง 23:49 น. ขึ้น YouTube 23:54 น. (`PjAVyi-09ao`); `M9tBk4P` (ตอนที่ 2) สร้าง 23:51 น. ขึ้น 23:59 น. (`zZX4lXgnMNA`); ทั้งคู่เป็นสาธารณะใน "Amir Alex" (oEmbed ตอบชื่อคลิปและช่อง); log Staging มี `PostProxy webhook {"type":"platform_post.published",…,"outcome":"processed"}` เวลา 23:54:06 น.; รายละเอียดโพสต์ในแอปขึ้น "เผยแพร่แล้ว" และปุ่ม "เปิดใน YouTube Shorts" ทั้งสองตอน
  7. เครดิตโพสต์: 796 → 794 หักแค่ 2 ตอน ครั้งที่เซิร์ฟเวอร์ปฏิเสธไม่หัก
- **ลบโพสต์ทดสอบ (เจ้าของอนุญาตไว้):** 16 ธ.ค. ราว 00:02 น. ลบทั้ง 2 โพสต์ใน PostProxy dashboard ด้วย "Delete on platforms" ("Delete from PostProxy" ติ๊กไว้เสมอ เอาออกไม่ได้); 00:04 น. ทั้งสองวิดีโอบน YouTube ขึ้น "Video unavailable" และ oEmbed ตอบ 404; PostDee ยังเก็บ 2 โพสต์ไว้เป็นประวัติที่เผยแพร่แล้ว (แถวที่จบแล้วไม่ถูกอ่านซ้ำจาก PostProxy จึงไม่เปลี่ยนเป็นล้มเหลว)
- **ข้อสังเกต (ยังไม่แก้):** (ก) ตอนที่ 2 ไปถึง PostProxy ราว 2 นาทีหลังจาก PostDee รับ (รับราว 23:49:25 น. สร้างที่ PostProxy 23:51 น.) ขณะที่ตอนที่ 1 ไปถึงภายในไม่กี่วินาที; ไม่มี log ระดับ warn หรือ error และยังทันเวลา แต่หาสาเหตุไม่ได้เพราะฐานข้อมูล Staging ปิดการเชื่อมจากภายนอก (อาจเป็นการสร้างซ้ำตามรอบ retry 30 วินาที, 1 นาที); (ข) หลังส่งครบทั้งชุด หน้าแรกยังขึ้นการ์ด "ทำชุดคลิปต่อ / ถัดไป: ตรวจทั้งชุด" ซึ่งเปิดหน้า "ผลการส่งทั้งชุด" ที่ยังเขียนว่า "เข้าคิวแล้ว" แม้โพสต์ขึ้นแล้ว
- **ยังไม่ได้ทดสอบ:** มือถือจริง (POCO); ตั้งเวลาจริงกับ TikTok, Instagram, Facebook และ Threads; push ผลโพสต์ (Staging เป็น mock); PR #661 (เครื่องหมาย Google Photos) ยังต้องใช้มือถือจริง

## API Staging: แจ้งสมาชิกเมื่อแพลตฟอร์มตัดการเชื่อมต่อบัญชี และ AI ทำตามกฎความยาวและแฮชแท็กของแต่ละช่องทาง (PR #683, PR #684) — 15 ธ.ค. 2026

- **ที่มา:** เจ้าของสั่ง "อัปเดตให้ฉันเลย" ให้อัปเดตเซิร์ฟเวอร์ Production และเปิดรับการแจ้งเตือนจาก PostProxy; ขึ้น Staging ก่อนตามขั้นตอน (deploy Staging อยู่ในสิทธิ์ที่เจ้าของให้ไว้)
- **สิ่งที่ขึ้น:** ส่วน API ที่ต่างจาก Staging เดิม (`991c2bfc`) มี PR #683 (แคปชั่น AI ตัดความยาวและแฮชแท็กตามกฎของแต่ละช่องทางในโค้ด) และ PR #684 (`profile.disconnected` / `profile.connected` จาก PostProxy, คอลัมน์ `SocialConnection.providerDisconnectedAt`, push `social_connection_disconnected`, รายการช่องทางบอก `reconnectReason: disconnected`); migration `20261215120000_social_connection_provider_disconnected` เพิ่มคอลัมน์ว่างหนึ่งคอลัมน์ ไม่แก้ข้อมูลเดิม; ไม่มี environment variable ใหม่ (`env.ts` ไม่เปลี่ยน; `render.yaml` เปลี่ยนแค่คอมเมนต์)
- **หลักฐาน:** GitHub Actions ยังติดเรื่องค่าบริการ ทุก PR ที่ขึ้นรอบนี้ merge ด้วยการรันทุกขั้นของ `ci.yml` ในเครื่อง (PR #683, #684 และ #692 ตามความเห็นหลักฐานในแต่ละ PR); commit ที่ deploy `612f0d8d` (Merge PR #694) ต่างจากโค้ดที่ตรวจแล้วแค่เอกสาร (PR #693 `apps/mobile/README.md` ผ่านการตรวจในเครื่องเช่นกัน, PR #694 `docs/PRODUCTION.md`)
- **Deploy:** [`dep-dcgmgvsipgvc73841k4g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcgmgvsipgvc73841k4g) commit `612f0d8d` Live 15 ธ.ค. 23:20:48 น. (16:20:48 UTC) แทน `dep-dce8bclbedkc73ek29m0` (`991c2bfc`); log: "66 migrations found", "Applying migration `20261215120000_social_connection_provider_disconnected`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, `Free plan publisher: postpeer`, `AI caption slots` 3, `PostDee API listening on port 10000`, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`, `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2, ไม่มี error หรือ warn
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` และ `/publishing/readiness` ไม่ล็อกอิน 401; `POST /ai-edits/prepare` 410; `POST /webhooks/postproxy` ที่ไม่มีลายเซ็น 401 `POSTPROXY_WEBHOOK_SIGNATURE_INVALID`
- **PostProxy webhook "PostDee Staging":** เพิ่ม `profile.connected` และ `profile.disconnected` ใน app.postproxy.dev → Webhooks (เจ้าของล็อกอินเอง ผมติ๊กและบันทึก "Webhook updated successfully.") ตอนนี้มี 8 รายการ (`post.processed`, `post.imported`, `platform_post.published`, `platform_post.failed`, `platform_post.failed_waiting_for_retry`, `media.failed`, `profile.connected`, `profile.disconnected`) สถานะ Active ความลับเดิมไม่เปลี่ยน
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีการหลุดการเชื่อมต่อจริงจากแพลตฟอร์มให้เห็น event จริง (ทดสอบด้วยระบบจำลองในเครื่องแล้ว, `apps/mobile/README.md` 15 ธ.ค.); push ของ Staging เป็น mock (`PUSH_SENDER=mock`) จึงเห็นการแจ้งเตือนจริงได้เฉพาะ Production; ไม่ได้ build เว็บ Staging ใหม่ (ส่วนแอปของ PR #684 อยู่บนเว็บ Staging แล้วจาก build `94590d0a`); `ci.yml` บน main ยังค้าง 1 รอบจนกว่า Actions จะกลับมา

## เว็บ Staging: ทุกโพสต์ส่งเป็นสาธารณะทั้ง 5 ช่องทาง (PR #690) — 15 ธ.ค. 2026

- **ที่มา:** เจ้าของถามว่าทั้ง 5 ช่องทางตั้งสาธารณะหรือส่วนตัวได้เหมือนกันไหม แล้วตัดสินใจว่าผู้ขายไม่โพสต์แบบร่างหรือแบบส่วนตัว จึงให้ทุกโพสต์ส่งเป็นสาธารณะทั้งแพ็กเกจฟรีและแพ็กเกจเสียเงิน และสั่ง "แก้ตามนั้นเลย" พร้อมกำหนดว่าช่องทางที่ตั้งล่วงหน้าไม่ได้ต้องตั้งให้เสร็จก่อนกด "ถัดไป" ไปเลือกคลิป ส่วนช่องทางที่ไม่ต้องตั้งอะไรกดถัดไปได้เลย
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** YouTube เป็นสาธารณะเสมอ ไม่มีเมนูเลือกการมองเห็นแล้ว (ยังถามเรื่องเนื้อหาสำหรับเด็กและเนื้อหาที่ทำด้วย AI ตามที่ YouTube กำหนด); TikTok โพสต์ตรงเมื่อเซิร์ฟเวอร์เปิดโพสต์ตรง ไม่มีปุ่มเลือก "ส่งเป็นร่างเข้า TikTok" แล้ว จะส่งเป็นร่างเฉพาะตอนโพสต์ตรงปิดอยู่ บัญชีแพ็กเกจเสียเงินเป็นสาธารณะตายตัว บัญชีแพ็กเกจฟรียังต้องเลือก "ใครดูได้" เองทุกโพสต์ตามกฎของ TikTok; Facebook เผยแพร่บนเพจเสมอ ไม่มีตัวเลือกเก็บเป็นร่างบนเพจ; Instagram และ Threads ไม่มีตัวเลือกอยู่แล้ว; ค่าที่เครื่องจำ ชุดช่องทาง ร่าง และ "โพสต์อีกครั้ง" ที่บันทึกแบบเดิมถูกเปลี่ยนเป็นสาธารณะตอนเปิด โดยร่างเดิมที่ไม่ได้แก้ไม่ถูกถามให้บันทึก; การกู้ผลโพสต์ที่ส่งไปแล้วยังส่งค่าเดิมที่บันทึกไว้; ปุ่มถัดไปในขั้นเลือกช่องทางหยุดเฉพาะ TikTok (ตั้งค่าทุกโพสต์) และ YouTube (สองคำถามจนกว่าเครื่องจะจำคำตอบ); ข้อความครบ 7 ภาษา; ไม่มีการเปลี่ยน API, migration หรือ environment variable (เซิร์ฟเวอร์ยังรับร่างและวิดีโอส่วนตัวจากแอปรุ่นเก่า) จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) ไม่พบปัญหาสำคัญ มีข้อเล็ก 2 ข้อที่ไม่แก้ (ข้อความร่างบนเพจเดิมยังใช้ในเทสต์และแอปรุ่นเก่า, ความยาว TikTok บนเว็บตรวจซ้ำตอนบันทึกอยู่แล้ว) และตรวจซ้ำเฉพาะการแก้โค้ดหลังการตรวจ (ตัวเช็กว่าร่างถูกแก้ไหม) ไม่พบปัญหา; GitHub Actions เริ่มงานไม่ได้ (run `49510064491` บน head จบ `failure` ไม่มี step และทั้งสอง job มีหมายเหตุว่าบัญชีติดเรื่องค่าบริการ, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `5f0388b3` ซึ่งอยู่บน main `c8627f34`: API ผ่านทุกขั้น (vitest 383 ไฟล์ 7,032 ผ่าน ข้าม 231), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,795 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/690#issuecomment-7731048935)); รอบแรกบน head `2aacdd2c` ล้ม 54 ข้อจากเทสต์ที่ยังคาดตัวเลือกเดิม และร่างเก่าที่ถูกเปลี่ยนเป็นสาธารณะแล้วดูเหมือนถูกแก้ แก้แล้วก่อนรอบที่ผ่าน; merge เป็น main `94590d0a`
- **เว็บไซต์ Staging:** build จาก `94590d0a` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `cc0ba5f1` แทน `becce77c` (`593e02f9`); `main.dart.js` SHA-256 `aec55602668bf56f…` ชี้ `postdee-api-staging.onrender.com` ไม่มี host ของ Production และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev` (`staging.postdee.link` ตอบไฟล์เก่า `832932a2…` ในครั้งแรกแล้วตอบไฟล์ใหม่ในครั้งถัดไป); `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/` เปิดหน้าแรกโดยไม่โหลดไฟล์แอป, `/#/calendar` ไปจบที่ `/app/` ซึ่งเปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console; build นี้พาส่วนแอปของ PR ที่ merge หลัง build ก่อนหน้าขึ้นเว็บ Staging ด้วย (PR #680, #681, #687, #688, #689)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บและไม่ได้โพสต์จริงด้วยบัญชีจริง จึงยังไม่เห็นโพสต์สาธารณะจริงบนแต่ละช่องทาง (ตรวจด้วย widget test และเทสต์ของคำขอที่ส่ง); ยังไม่ได้ build แอปหรือลองบนมือถือ ลูกค้าในแอป Play จะเห็นเมื่อมี build ร้านค้ารุ่นถัดไป; API Staging ไม่ได้ deploy (งานนี้ไม่มีส่วน API); Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ

## เว็บ Staging: ช่องแคปชั่นบนเว็บไม่ถูกเติมด้วยข้อความแม่แบบเมื่อ AI เขียนไม่สำเร็จ (PR #682) — 15 ธ.ค. 2026

- **ที่มา:** การตรวจหน้าสร้างโพสต์บนเว็บพบว่า เมื่อ AI เขียนแคปชั่นไม่สำเร็จ เซิร์ฟเวอร์ตอบข้อความแม่แบบ `[เขียนเรื่องที่เห็นจริงในคลิปของคุณที่นี่]` โดยไม่คิดเครดิต แอปมือถือไม่ใส่ข้อความนี้ลงช่องแคปชั่นและแจ้งผู้ขายแทน แต่เว็บใส่ลงช่องแคปชั่นเหมือนเป็นคำตอบของ AI ผู้ขายจึงอาจโพสต์ข้อความแม่แบบออกไปโดยไม่ตั้งใจ
- **สิ่งที่แก้ (เว็บ; แอปมือถือทำงานเหมือนเดิม ยังไม่อยู่ใน build ร้านค้าใด):** เมื่อคำตอบเป็นข้อความแม่แบบ (`isFallback`) เว็บไม่ใส่ลงช่องแคปชั่น ไม่เปิดหน้าต่างผลลัพธ์ และแสดงกล่องแจ้งแบบเดียวกับมือถือ ("AI วิเคราะห์คลิปไม่สำเร็จ ข้อความเดิมยังอยู่ ลองใหม่ได้ภายหลัง" หรือ "AI ยังจับเนื้อหาคลิปได้ไม่พอ…" ต่อท้ายด้วย "ไม่ใช้เครดิต AI" เมื่อไม่ถูกคิดเครดิต); ข้อความที่ผู้ขายพิมพ์ไว้และคำตอบ AI ครั้งก่อนยังอยู่ และคำตอบที่สำเร็จครั้งถัดไปล้างกล่องแจ้ง; ใช้ข้อความเดิมของมือถือซึ่งมีครบ 7 ภาษา จึงไม่มีข้อความใหม่ (ตัวสร้างข้อความย้ายไป `caption_fallback_notice.dart` ให้มือถือกับเว็บใช้ร่วมกัน); เว็บเลิกส่ง `platforms` ในคำขอแคปชั่น เพราะเว็บใช้แคปชั่นเดียวกับทุกช่องทางและไม่เคยใช้ `platformCaptions` ที่ได้กลับมา แคปชั่นหลัก ชื่อ YouTube และเครดิตที่คิดไม่เปลี่ยน; เอกสาร: ค่าเริ่มต้นเวลารอ AI ใน `docs/RENDER_ENVIRONMENT_KEYS.md` และ `API.md` แก้เป็น `55000` / `85000` ให้ตรงกับโค้ด และแถว `AI_CAPTION_SMART_ENABLED` ใน `API.md` กับ comment ใน `render.yaml` บอกว่าโหมด Smart เปิดใน Production ตั้งแต่ 1 ธ.ค. 2026 (แก้ข้อความอย่างเดียว ไม่ได้เปลี่ยนค่าใด); ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) ไม่พบปัญหา; GitHub Actions เริ่มงานไม่ได้ (run `49361417752` จบ `failure` ไม่มี step และทั้งสอง job มีหมายเหตุว่าบัญชีติดเรื่องค่าบริการ, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `941e92a2` ซึ่งอยู่บน main `f181e42f`: API ผ่านทุกขั้น (vitest 381 ไฟล์ 6,960 ผ่าน ข้าม 230), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,690 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/682#issuecomment-7711733032)); ระหว่างนั้น main ขยับอีกสองครั้ง (PR #678, PR #684) เจ้าของตอบ "Yes, merge" ให้ merge หลังตรวจ `analyze` กับเทสต์ที่เกี่ยวข้องบน main ล่าสุดโดยไม่รันชุดเต็มอีกรอบ: head `16c44a7b` บน main `c2f5f3d2` ได้ `analyze` ไม่มีปัญหา, เทสต์ที่เกี่ยวข้อง 250 ข้อผ่าน และ API ผ่านทุกขั้น (vitest 383 ไฟล์ 7,032 ผ่าน ข้าม 231) ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/682#issuecomment-7715915546)); merge เป็น main `593e02f9`
- **เว็บไซต์ Staging:** build จาก `593e02f9` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `becce77c` แทน `f9080680` (`4aff186e`); `main.dart.js` SHA-256 `832932a2927ae84d…` ชี้ `postdee-api-staging.onrender.com` ไม่มี host ของ Production มีข้อความแจ้งของ AI และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/` เปิดหน้าแรกโดยไม่โหลดไฟล์แอป และ `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console; build นี้พาส่วนแอปของ PR ที่ merge หลัง build ก่อนหน้าขึ้นเว็บ Staging ด้วย (PR #672, #676, #678, #679, #684)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บ จึงยังไม่เห็นกล่องแจ้งกับคำตอบ AI ที่ล้มเหลวจริง (ตรวจด้วย widget test 12 ข้อและการค้นข้อความในไฟล์ที่ build); ชุดเทสต์ Flutter เต็มไม่ได้รันซ้ำบนโค้ดที่รวม PR #678 และ #684 ก่อน merge PR #682 โดยรันเต็มอีกครั้งเป็นการตรวจของ PR ที่เพิ่มบันทึกนี้ (ผลอยู่ใน PR นั้น); API Staging ยังรัน `991c2bfc` (PR #654) จึงยังไม่มีส่วน API ของ PR #683 และ #684 ที่อยู่บน main (ไม่ใช่งานนี้); ยังไม่ได้ build แอปหรือลองบนมือถือ; Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ และเว็บ `postdee.app` ยังเติมข้อความแม่แบบแบบเดิมจนกว่าเจ้าของจะอนุมัติให้อัปโหลด

## เว็บ Staging: หน้าเช็กบัญชีมืออาชีพ Instagram พร้อมภาพขั้นตอน (PR #675) — 14 ธ.ค. 2026

- **ที่มา:** หลัง PR #671 เจ้าของอยากให้บอกลูกค้าว่าแต่ละแอปต้องเตรียมอะไร สอนเปลี่ยนเป็นบัญชีมืออาชีพเป็นภาพทีละขั้น และบอกว่าเชื่อมไม่ได้เพราะอะไร Instagram ไม่ส่งเหตุผลกลับมา แอปจึงฟันธงไม่ได้ เจ้าของดูตัวอย่าง 3 แบบแล้วเลือก "แบบ 3" (เช็กก่อน แล้วค่อยสอน)
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** ปุ่ม "ดูวิธีเปลี่ยนเป็นบัญชีมืออาชีพ" ใต้กล่อง Instagram ในหน้าอธิบายก่อนเชื่อม และใต้กล่องแจ้งหลังเชื่อม Instagram แล้วไม่ได้บัญชี (Threads ไม่มี) เปิดแผ่นที่ถามว่าหน้าโปรไฟล์มีปุ่ม "แดชบอร์ดมืออาชีพ" ไหม พร้อมภาพวาดโปรไฟล์ที่วงปุ่มนั้นสีเขียว; "ไม่มีปุ่มนี้" แสดง 5 ขั้นเป็นการ์ดเลื่อนข้างพร้อมภาพวาด (รูปโปรไฟล์, เมนูสามขีด, ประเภทบัญชีและเครื่องมือ, เปลี่ยนเป็นบัญชีมืออาชีพ, เลือกธุรกิจหรือครีเอเตอร์); "มีปุ่มนี้" บอกสาเหตุอื่นที่พบบ่อย (ใช้รหัสผ่าน Instagram ไม่ใช่ปุ่ม Facebook, ลืมรหัสผ่าน, เลือกบัญชีให้ถูก); ปุ่มเชื่อมต่อในแผ่นจะไปต่อจากหน้าอธิบาย หรือเริ่มเชื่อม Instagram ใหม่จากกล่องแจ้ง (ไม่เริ่มถ้า Instagram เชื่อมแล้ว); ภาพเป็นภาพวาด ไม่ใช่ภาพแคปจาก Instagram; ข้อความครบ 7 ภาษา; ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) พบข้อเล็ก 2 ข้อ แก้ 1 ข้อ (ไม่เริ่มเชื่อมซ้ำถ้า Instagram เชื่อมแล้ว) อีกข้อคือชื่อปุ่มของ Instagram ในแต่ละภาษายังไม่ได้เทียบกับแอปจริง; GitHub Actions เริ่มงานไม่ได้ (run `49324686106` บน head จบ `failure` ไม่มี step และทั้งสอง job มีหมายเหตุว่าบัญชีติดเรื่องค่าบริการ, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `afba6bc7` ซึ่งอยู่บน main `271ac1c9`: API ผ่านทุกขั้น (vitest 380 ไฟล์ 6,936 ผ่าน ข้าม 230), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,645 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/675#issuecomment-7705249113)); merge เป็น main `4aff186e`
- **เว็บไซต์ Staging:** build จาก `4aff186e` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `f9080680`; `main.dart.js` SHA-256 `c6d63032a6e986be…` ชี้ `postdee-api-staging.onrender.com` มีข้อความใหม่ และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev` (pages.dev ตอบไฟล์เก่าในครั้งแรกจาก cache แล้วตอบไฟล์ใหม่ในครั้งถัดไป); `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/` เปิดหน้าแรกโดยไม่โหลดไฟล์แอป และ `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บและไม่ได้ลองเชื่อม Instagram ด้วยบัญชีจริง (หน้าใหม่ตรวจด้วยเทสต์และภาพที่ render จากโค้ดในเครื่อง); ชื่อเมนูของ Instagram ในภาพและข้อความยังไม่ได้เทียบกับแอป Instagram จริง; ยังไม่ได้ build แอปหรือลองบนมือถือ; Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ

## เว็บ Staging: บอกให้เข้า Instagram ด้วยรหัสผ่าน Instagram ไม่ใช่ผ่าน Facebook (PR #671) — 14 ธ.ค. 2026

- **ที่มา:** เจ้าของส่งภาพจากแอป Production: ผู้ทดสอบกดเชื่อม Instagram แล้วเข้าสู่ระบบผ่าน Facebook ด้วยรหัสผ่าน Facebook หน้าของ Instagram ค้างที่ "ตอนนี้เราจะเปลี่ยนเส้นทางคุณ… โปรดรอ" log `Social connection trace` ของ Production ตรงกัน: `connect_url_issued` เวลา 07:01:51 UTC แล้ว `no_new_integration` เวลา 07:02:46 โดยไม่มีบรรทัด `return` เจ้าของสั่ง "เพิ่มเลย"
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** บรรทัดที่สองของหน้าอธิบายก่อนเชื่อม Instagram บอกให้เข้าสู่ระบบด้วยชื่อผู้ใช้และรหัสผ่าน Instagram อย่าเข้าผ่าน Facebook เพราะหน้าอาจค้าง; กล่องหลังเชื่อม Instagram แล้วกลับมาโดยไม่มีบัญชีบอกให้เชื่อมอีกครั้งแบบเดียวกัน และถ้าจำรหัสไม่ได้ให้กดลืมรหัสผ่านในหน้านั้น; ข้อความครบ 7 ภาษา; คำว่า "ลืมรหัสผ่าน" "รหัสผ่าน" และ "มืออาชีพ" ไม่ถูกตัดคร่อมบรรทัด; Threads, TikTok, YouTube และ Facebook เหมือนเดิม; ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) ไม่พบปัญหา; GitHub Actions เริ่มงานไม่ได้ (run `49265960584` บน head จบ `failure` ไม่มี step และทั้งสอง job มีหมายเหตุว่าไม่ได้เริ่มเพราะบัญชีติดเรื่องค่าบริการ, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `d8e64b44` ซึ่งอยู่บน main `ae29fb8e`: API ผ่านทุกขั้น (vitest 380 ไฟล์ 6,936 ผ่าน ข้าม 230), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,630 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/671#issuecomment-7698908123)); head ก่อนหน้า `84d0f735` ล้มเฉพาะเทสต์จับเวลา 2 ตัวที่ผ่านเมื่อรันเดี่ยว และรอบซ้ำหยุดเพราะเครื่องหน่วยความจำเต็ม; merge เป็น main `07d22fdf`
- **เว็บไซต์ Staging:** build จาก `07d22fdf` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `ff009c18`; `main.dart.js` SHA-256 `2ea93e6b58278fd7…` ชี้ `postdee-api-staging.onrender.com` มีข้อความใหม่ และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/` เปิดหน้าแรกโดยไม่โหลดไฟล์แอป, `/#/calendar` ไปจบที่ `/app/` ซึ่งเปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console; build นี้มีงาน PR #673 (ภาพเคลื่อนไหวตอนรอ AI ในช่องแคปชันแยกช่องทาง) ซึ่งยังไม่เคยขึ้นเว็บ Staging ด้วย
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บและไม่ได้ลองเชื่อม Instagram ด้วยบัญชีจริง (ข้อความใหม่ตรวจด้วยเทสต์และการค้นในไฟล์ที่ build); ยังไม่ได้ build แอปหรือลองบนมือถือ ผู้ทดสอบในแอป Production จะเห็นข้อความใหม่เมื่อมี build ร้านค้ารุ่นถัดไป; Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ

## เว็บ Staging: คำแนะนำการเชื่อม Instagram และ Threads (PR #667) — 13 ธ.ค. 2026

- **ที่มา:** เจ้าของถามว่าทำไม Instagram กับ Threads เชื่อมยากที่สุด log `Social connection trace` ของ Production ช่วง 10–13 ธ.ค. 2026 แสดงว่า TikTok และ YouTube เชื่อมสำเร็จทุกครั้ง แต่ Instagram (3 ครั้ง) และ Threads (2 ครั้ง) จบที่ `connect_url_issued` แล้ว `no_new_integration` ทุกครั้งโดยไม่มีบรรทัด `return` แปลว่าผู้ขายค้างอยู่บนหน้าของ Instagram เอง และแอปไม่บอกอะไรเลย เจ้าของสั่ง "ทำเลย" แล้วสั่ง "อัปโหลดเลย" ให้ขึ้นเว็บ Staging
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** หน้าอธิบายก่อนเชื่อม Instagram บอกว่าบัญชีส่วนตัวเชื่อมไม่ได้ และเปลี่ยนเป็นบัญชีมืออาชีพได้ฟรี; หน้าอธิบายของ Threads บอกว่าบัญชี Instagram ต้องมีโปรไฟล์ Threads; ทั้งสองบอกให้เตรียมรหัสผ่าน Instagram; เมื่อเชื่อม Instagram หรือ Threads แล้วกลับมาโดยไม่มีบัญชี (หรือเชื่อมไม่สำเร็จด้วย `SOCIAL_CONNECTION_FAILED`) หน้าเชื่อมต่อช่องทางขึ้นกล่องบอกสิ่งเดียวกัน และบอกให้กด "ลืมรหัสผ่าน" ในหน้านั้นถ้าเข้าสู่ระบบไม่ผ่าน (บนเว็บขึ้นเมื่อกด "เชื่อมต่อเสร็จแล้ว" เท่านั้น); ข้อความครบ 7 ภาษา; คำว่า "ครีเอเตอร์" ไม่ถูกตัดคร่อมบรรทัดอีก; TikTok, YouTube และ Facebook เหมือนเดิม; ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) ไม่พบปัญหาสำคัญ มีข้อเล็ก 1 ข้อที่ปล่อยไว้ (คำแนะนำเรื่องโปรไฟล์ Threads และปุ่มลืมรหัสผ่านยังไม่ได้เทียบกับหน้าจริงของ Meta); GitHub Actions ยังเริ่มงานไม่ได้ (run `49105408395` บน head จบ `startup_failure`, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `92ab2de2` ซึ่งอยู่บน main `b4ce52d0`: API ผ่านทุกขั้น (vitest 380 ไฟล์ 6,936 ผ่าน ข้าม 230), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,618 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/667#issuecomment-7671580697)); merge เป็น main `70f1b928`
- **เว็บไซต์ Staging:** build จาก `70f1b928` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `ced9c721`; `main.dart.js` SHA-256 `8e78a4f16354ecb0…` ชี้ `postdee-api-staging.onrender.com` มีข้อความใหม่ และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/` เปิดหน้าแรกโดยไม่โหลดไฟล์แอป, `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING และ `/#/calendar` ไปจบที่ `/app/` ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บและไม่ได้ลองเชื่อม Instagram หรือ Threads ด้วยบัญชีจริง (หน้าจอใหม่ตรวจด้วยเทสต์และภาพที่ render ในเครื่อง); ยังไม่ได้ build แอปหรือลองบนมือถือ; Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ

## เว็บ Staging: การ์ดบัญชีในปฏิทินสำหรับ Pro/Business ที่ได้แพ็กเกจจากแอดมิน (PR #668) — 13 ธ.ค. 2026

- **ที่มา:** เจ้าของต่อมือถือ POCO (แอป Play รุ่น 2025) ให้เช็ก บัญชี Business ที่ได้แพ็กเกจจากหน้าแอดมินไม่เห็นการ์ดบัญชีในปฏิทิน เพราะรอบแรก (PR #663) แสดงเฉพาะคนที่ซื้อบัญชีเพิ่มได้ตอนนี้ และแพ็กเกจที่ไม่ได้ซื้อผ่านร้านค้าแอปซื้อบัญชีเพิ่มไม่ได้ (`TRIAL_ONLY`) เจ้าของสั่ง "แก้เลย"
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** ปฏิทินที่มีบัญชีเดียวและซื้อไม่ได้จะอ่าน `GET /billing/extra-account-sets` เพิ่ม ถ้าเป็น Pro/Business ที่ยังไม่ได้ชำระเงิน การ์ดบัญชีจะขึ้น และหน้าต่าง "เลือกบัญชี" มีแถว "ซื้อแพ็กเกจก่อน แล้วซื้อบัญชีเพิ่มได้" พร้อมบรรทัด "แพ็กเกจที่ยังไม่ได้ชำระเงินซื้อบัญชีเพิ่มไม่ได้" กดแล้วไปหน้าแพ็กเกจ (บนเว็บบอกให้สมัครในแอปมือถือ); หน้าเชื่อมต่อช่องทางไม่บอกสมาชิก Business ว่า "สมัคร Pro ขึ้นไป…" อีก; Starter trial, Basic, Starter และตอนปิดขายยังไม่เห็นการ์ดเหมือนเดิม; ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) ไม่พบปัญหาสำคัญ มีข้อเล็ก 2 ข้อที่ปล่อยไว้; GitHub Actions ยังเริ่มงานไม่ได้ (run `49092355223` บน head จบ `startup_failure`, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `03cf8b72` ซึ่งอยู่บน main `d598affe`: API ผ่านทุกขั้น (vitest 380 ไฟล์ 6,936 ผ่าน ข้าม 230), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,604 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/668#issuecomment-7670086774)); merge เป็น main `32858ad2`
- **เว็บไซต์ Staging:** build จาก `32858ad2` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `25ba2d5d`; `main.dart.js` SHA-256 `39961f5cecba6984…` ชี้ `postdee-api-staging.onrender.com` และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บ และยังไม่ได้ลองบนมือถือ (POCO ใช้แอป Play รุ่น 2025 ซึ่งยังไม่มีการแก้นี้) ทุกข้อตรวจด้วยเทสต์; Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ

## เว็บ Staging: การ์ดบัญชีในปฏิทินสำหรับคนที่ซื้อบัญชีเพิ่มได้ และบรรทัดบัญชีเพิ่มในหน้าแพ็กเกจ (PR #663) — 13 ธ.ค. 2026

- **ที่มา:** เจ้าของอยากให้สมาชิก Pro/Business เห็นในปฏิทินโพสต์ว่าดูแยกทีละบัญชีได้ ให้ตัวเลือกบัญชีหน้าตาเหมือนหน้าเชื่อมต่อช่องทาง และให้ลูกค้าใหม่รู้จากหน้าแพ็กเกจว่าบัญชีเพิ่มได้อะไร เจ้าของดูตัวอย่างแล้วสั่ง "เริ่มรอบแรกเลย" (รอบ 2 คือลิงก์ร้านแยกตามบัญชี ยังไม่เริ่ม)
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** ปฏิทินขึ้นการ์ดบัญชีแม้มีบัญชีเดียว ถ้าสมาชิกยังซื้อบัญชีเพิ่มได้ (มีบัญชีเดียวยังเห็นทุกโพสต์เหมือนเดิม) หน้าต่าง "เลือกบัญชี" มีแถว "ซื้อบัญชีเพิ่ม" พร้อมบรรทัด "แต่ละบัญชีมีช่องทางและปฏิทินโพสต์ของตัวเอง" บนมือถือพาไปหน้าเชื่อมต่อช่องทางและเปิดหน้าซื้อให้เลย บนเว็บบอกให้ซื้อในแอปมือถือ; หน้าเชื่อมต่อช่องทางมีบรรทัดเดียวกันใต้แถวซื้อ; หน้าแพ็กเกจมีบรรทัดใต้ "ซื้อบัญชีเพิ่มได้ N บัญชี" ของ Pro และ Business; หน้าแรกเว็บไซต์มีบรรทัดบัญชีเพิ่มในการ์ด Pro และ Business ครบ 7 ภาษา; ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** ตรวจโค้ดระดับกลาง (`/code-review medium`) ไม่พบปัญหาสำคัญ มีข้อเล็ก 2 ข้อ แก้ 1 ข้อ; GitHub Actions ยังเริ่มงานไม่ได้ (run `49020254443` บน head จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `877d9bef` ซึ่งอยู่บน main `73f42abf`: API ผ่านทุกขั้น (vitest 380 ไฟล์ 6,936 ผ่าน ข้าม 230), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,573 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/663#issuecomment-7659602691)); merge เป็น main `3b576271`
- **เว็บไซต์ Staging:** build จาก `3b576271` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `ef2d4ca9`; `main.dart.js` SHA-256 `1f377a381e7ab8ab…` ชี้ `postdee-api-staging.onrender.com` และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/` ขึ้นบรรทัดใหม่ในการ์ด Pro และ Business, `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING และ `/#/calendar` ไปจบที่ `/app/` ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เข้าสู่ระบบด้วยบัญชีจริงบนเว็บเพื่อดูการ์ดบัญชีในปฏิทิน และไม่ได้ลองซื้อบัญชีเพิ่มจริงจากปฏิทินบนมือถือ ทุกข้อตรวจด้วยเทสต์; ยังไม่ได้ build แอปหรือลองบนมือถือ; Production (API, เว็บ `postdee.app`, แอปใน Play) ยังไม่ได้แตะ

## API Staging: โหมดมาตรฐานส่งตัวไฟล์คลิปแทนลิงก์ (PR #654) — 12 ธ.ค. 2026

- **ที่มา:** บันทึก `AI caption trace` (PR #647) แสดงว่าโมเดลหลักของโหมดมาตรฐาน (`gemini-2.5-flash-lite`) นับโทเคนคลิปเป็น 0 เมื่อ Staging ส่งคลิปเป็นลิงก์ (`AI_CAPTION_MEDIA_INPUT=url`) และใช้เวลาอ่านคลิป 8–10 วินาทีกับคลิป 1 นาที (หมดเวลาที่ 31 วินาทีกับคลิป 4 นาที) จนโมเดลสำรอง 3.1 ที่แพงกว่าเริ่มที่วินาทีที่ 8 แทบทุกครั้ง; เจ้าของอนุมัติให้ทดสอบตรงด้วยคีย์ฟรีในเครื่อง 4 คำขอ (คลิปตัวอย่างสาธารณะ 12.6 วินาที): 2.5 ผ่านลิงก์อธิบายคลิปถูก แต่ใช้ 9.8 วินาที และ Google ไม่รายงานโทเคนคลิปเลย (แม้ใน `totalTokenCount`); 3.1 ผ่านลิงก์ 5.5 วินาที นับวิดีโอ 1,134 โทเคน; 2.5 แบบตัวไฟล์ 3.0 วินาที นับวิดีโอ 3,419 + เสียง 404; ลิงก์ไปไฟล์ที่ไม่มีจริงได้ `400 Cannot fetch content from the provided URL` แปลว่า 2.5 โหลดลิงก์จริง สรุป: 2.5 ดูคลิปจากลิงก์ได้ แต่ช้ากว่าส่งตัวไฟล์ราว 3 เท่า (PR #652 ที่จะบันทึกโทเคนเพิ่มจึงปิดโดยไม่ merge)
- **สิ่งที่แก้ (API, PR #654):** ในโหมด `url` ส่งคลิปเป็นลิงก์เฉพาะแบบที่โมเดลหลักไม่ใช่ตระกูล Gemini 1 หรือ 2 (`apps/api/src/modules/captions/captionClipLinks.ts`, อ่านจาก `GEMINI_CAPTION_MODEL` และ `GEMINI_CAPTION_SMART_MODEL`): ฉลาดพิเศษ (3.5) ยังส่งลิงก์ ส่วนมาตรฐาน (2.5) ดาวน์โหลดคลิปส่งเป็นตัวไฟล์เหมือนโหมด `inline` และ trace บอก `mediaInput` ตามจริง; ไม่มีการเปลี่ยน request/response ราคา environment variable หรือ migration; Production (inline) ไม่เปลี่ยน; Staging ไม่ได้ตั้ง `AI_CAPTION_MAX_CONCURRENT` จำนวนช่องจึงคำนวณจากหน่วยความจำแบบเก็บคลิปไว้อยู่แล้ว (`AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}`)
- **ตรวจก่อน merge:** `/code-review medium` ไม่พบปัญหา; GitHub Actions ยังเริ่มงานไม่ได้ (run [48890556941](https://github.com/NOI56/PostDeeMobile/actions/runs/48890556941) จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ Backend API ใน `ci.yml` บนเครื่องที่ head `9788eac3` บน main `acbe606d` ผ่านทุกขั้น (vitest 380 ไฟล์ 6,936 ผ่าน ข้าม 230) ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/654#issuecomment-7638532896)); PR แก้แค่ `apps/api/` กับเอกสาร จึงไม่มีขั้น Flutter; merge เป็น main `991c2bfc`
- **Deploy:** [`dep-dce8bclbedkc73ek29m0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dce8bclbedkc73ek29m0) commit `991c2bfc` (Merge PR #654) Live 12 ธ.ค. 06:23:58 น. (11 ธ.ค. 23:23:58 UTC) แทน `dep-dce630ou01pc73e8vgjg` (`c6fb21dd`); ส่วน API ที่เปลี่ยนมีเฉพาะ PR #654 (PR #649 ที่อยู่ระหว่างกลางแก้แค่แอปกับเอกสาร); log: "65 migrations found", "No pending migrations to apply.", ไม่มี error หรือ warn หลังเริ่มระบบ, `Proxy chain shape` `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอิน 401
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีแคปชั่นโหมดมาตรฐานจริงบน Staging หลัง deploy (ต้องดู trace ครั้งถัดไปว่า `mediaInput: "inline"` และ 2.5 ตอบภายใน 8 วินาทีโดยไม่เรียกโมเดลสำรอง); ไม่ได้ build หรือติดตั้ง APK; ไม่แตะ Production และไม่เปลี่ยน environment variable; `ci.yml` บน main ยังค้างอยู่ 1 รอบจนกว่า Actions จะกลับมา

## API Staging: นับโทเคนและต้นทุนจริงของแคปชั่น AI (PR #647) — 12 ธ.ค. 2026

- **ที่มา:** เจ้าของอยากรู้ต้นทุนจริงของแคปชั่น AI แต่ละครั้ง แทนตัวเลขประมาณ
- **สิ่งที่แก้ (API, PR #647):** log `AI caption trace` ใส่ `tokens` ในแต่ละคำขอของ `requests` (โทเคนขาเข้าแยกตามชนิดสื่อ, ขาออก, thinking, cached) รวมคำขอของโมเดลสำรองด้วย และเพิ่ม `tokenUsage` สรุปต่อแคปชั่นพร้อม `estimatedUsd` ซึ่งคิดจากตารางราคาในโค้ด (`apps/api/src/modules/captions/captionTokenUsage.ts`, ราคาอ่านจากหน้าราคาของ Google เมื่อ 12 ธ.ค. 2026); ลูกค้าไม่เห็นอะไรเปลี่ยน ไม่มี migration และไม่มี environment variable ใหม่ (ดู `API.md` หัวข้อ "Caption trace log")
- **ตรวจก่อน merge:** `/code-review medium` ไม่มีข้อ Important (nit 1 ข้อ: คำขอที่จบ `network_error` นับเป็น `unmeteredRequests` คงไว้ตามเดิม); GitHub Actions ยังเริ่มงานไม่ได้ (ทุก run จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ Backend API ใน `ci.yml` บนเครื่องที่ head `6090be46` บน main `ae64f037` ผ่านทุกขั้น (vitest 6,932 ผ่าน ข้าม 230 ใน 3 จาก 4 รอบ; อีกรอบตก 1 เทสต์ที่ไม่ได้เก็บชื่อไว้) ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/647#issuecomment-7634353548)); PR แก้แค่ `apps/api/` กับเอกสาร จึงไม่มีขั้น Flutter; merge เป็น main `c6fb21dd`
- **Deploy:** [`dep-dce630ou01pc73e8vgjg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dce630ou01pc73e8vgjg) commit `c6fb21dd` (Merge PR #647) Live 12 ธ.ค. 03:49:38 น. (11 ธ.ค. 20:49:38 UTC) แทน `dep-dcdfkk3ncjis73fv6na0` (`e613ace9`); ส่วน API ที่เปลี่ยนมีเฉพาะ `apps/api/src/modules/captions/`; log: "No pending migrations to apply.", ไม่มี error หรือ warn หลังเริ่มระบบ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอิน 401
- **วัดต้นทุนจริงบน Pixel_8:** ใช้แอป Staging 12326 ที่ติดตั้งอยู่แล้ว (ไม่ได้ build หรือติดตั้งใหม่), บัญชีทดสอบ Pro, เลือก TikTok ช่องเดียวและไม่ได้กดส่ง; คลิปทดสอบสูตรขนมปังยาว 1 นาทีและ 4 นาที (มีตัวหนังสือบนจอและมีเสียง); Staging ส่งคลิปเป็นลิงก์ (`mediaInput: "url"`); 2.5 = `gemini-2.5-flash-lite`, 3.1 = `gemini-3.1-flash-lite`, 3.5 = `gemini-3.5-flash-lite`; thinking เป็น 0 ทุกครั้ง; เงินบาทคิดที่ประมาณ 34 บาทต่อดอลลาร์

  | เวลา (11 ธ.ค. UTC) | โหมด | คลิป | ผล | โมเดลที่ถูกคิดเงิน | โทเคนเข้า / ออก | `estimatedUsd` | ≈ บาท |
  | --- | --- | --- | --- | --- | --- | --- | --- |
  | 21:08:01 | ฉลาดพิเศษ | 1 นาที | สำเร็จ | 3.5 อย่างเดียว | 15,656 / 727 | 0.006514 | 0.22 |
  | 21:15:44 | มาตรฐาน | 1 นาที | สำเร็จ | 2.5 ตอบ; 3.1 สำรองถูกยกเลิกก่อนตอบ (ไม่มีตัวเลข) | 7,476 / 1,057 | 0.001170 | 0.04 |
  | 21:31:22 | มาตรฐาน | 1 นาที | สำเร็จ | 2.5 ตอบ; 3.1 สำรองอ่านคลิปเสร็จแล้วถูกทิ้ง (0.004721) | 24,501 / 1,383 | 0.005899 | 0.20 |
  | 21:20:09 | มาตรฐาน | 4 นาที | ล้มเหลว ไม่ได้แคปชั่น ไม่หักเครดิต | 2.5 หมดเวลาที่ 31 วินาที; 3.1 อ่านคลิปแล้วตอบผิดรูปแบบ | 31,289 / 417 | 0.008448 | 0.29 |
  | 21:23:46 | ฉลาดพิเศษ | 4 นาที | สำเร็จ | 3.5 อย่างเดียว | 35,610 / 718 | 0.012478 | 0.42 |

- **ข้อสังเกต:**
  - ต้นทุนของโหมดมาตรฐานขึ้นกับว่าโมเดลสำรองทำงานจนถูกคิดเงินหรือไม่ (0.04 กับ 0.20 บาท สำหรับคลิปเดียวกัน); โมเดลสำรองเริ่มที่วินาทีที่ 8 ทั้ง 3 ครั้ง เพราะ 2.5 อ่านคลิปนาน 8–31 วินาที
  - คำขอที่ถูกยกเลิกกลางทาง (`unmeteredRequests`) ไม่มีตัวเลขโทเคน Google อาจคิดเงินบางส่วน ต้นทุนจริงจึงอาจสูงกว่า `estimatedUsd` เล็กน้อย
  - ทั้งสองครั้งที่ส่งคลิป 1 นาทีทั้งไฟล์เป็นลิงก์ 2.5 นับโทเคนคลิปเป็น 0 (นับแค่ภาพนิ่ง 10 ภาพ) ส่วน 3.1 กับคลิปเดียวกันนับวิดีโอ 5,460 โทเคน ตรวจต่อแล้ว (ดูหัวข้อ PR #654 ด้านบน): 2.5 ดูคลิปจากลิงก์ได้จริง แต่ Google ไม่รายงานโทเคนคลิปของ 2.5 และ 2.5 อ่านลิงก์ช้ากว่าตัวไฟล์ราว 3 เท่า; ต้นทุนของ 2.5 ในตารางจึงต่ำกว่าจริงเท่าค่าคลิปที่ไม่ได้รายงาน (คลิป 1 นาทีราว 0.07 บาท ถ้า Google คิดเงินส่วนนั้น)
  - ไม่มีโทเคนเสียง (`audio`) แยกออกมาเลยแม้คลิปมีเสียง (3.5 ตรวจพบเสียงพูดภาษาอังกฤษในคลิป 4 นาที) ดูเหมือนเสียงของวิดีโอถูกนับรวมใน `video`; 3.5 คิดราคาเท่ากันทุกชนิดจึงไม่กระทบ แต่ 3.1 และ 2.5 คิดเสียงแพงกว่า ตัวเลขประมาณของสองรุ่นนี้จึงอาจต่ำไปเล็กน้อย
  - พบบั๊กในแอป (แก้ต่อใน PR #653 สำหรับคลิปที่เลือก และ PR #655 สำหรับคลิปที่ตัดต่อและรูปปก): พื้นที่ `/data` ของ emulator เหลือน้อย Android จึงล้าง cache ของแอปราวทุก 1 นาที ซึ่งลบคลิปที่เลือกไว้ (`cache/picked_clips`); ถ้าล้างระหว่างที่ AI เขียน แอปหักเครดิตแต่ไม่แสดงผลเลย และถ้าล้างก่อนกด "ใช้แคปชั่นนี้" ช่องแคปชั่นยังว่างหลังกด; ทั้งสองแบบข้อความผิดพลาดของรอบก่อนยังค้างอยู่ (เห็น 3 ครั้ง: ฉลาดพิเศษ 1 นาที, ฉลาดพิเศษ 4 นาที, มาตรฐาน 1 นาทีรอบ 21:31)
- **สถานะที่ทิ้งไว้:** ไม่ได้ build หรือติดตั้ง APK; APK 12326 บน Pixel_8 hash `667519ce…` เท่าเดิม; ไม่ได้โพสต์; ปิดโพสต์ทดสอบด้วย "ออกโดยไม่บันทึก" ฉบับร่าง 22 รายการและ "ชุดคลิป วันนี้ 14:55" ยังอยู่; เครดิต AI ของบัญชีทดสอบใช้ไป 6 (366 → 360), เครดิตโพสต์ 796 เท่าเดิม; ไม่แตะ Production และไม่เปลี่ยน environment variable
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** วัดแค่คลิปทดสอบ 2 ความยาวบน Staging; ยังไม่มีตัวเลขจาก Production; อัตราแลกเปลี่ยนเป็นค่าประมาณ

## API Staging และแอป 12321: ประโยคเปิดของแต่ละตอนในชุดคลิปที่แบ่ง (PR #622, PR #624) — 11 ธ.ค. 2026

- **ที่มา:** เจ้าของเห็นว่าชุดคลิปที่แบ่งโพสต์ (Facebook Reels 3 ตอน, YouTube Shorts 2 ตอน) มีแคปชั่นเหมือนกันทุกตอน หลังใส่เลขตอน (PR #620) เจ้าของเลือกแบบ B: ให้ AI เขียนประโยคเปิดสั้น ๆ ของแต่ละตอนจากสิ่งที่ได้ยินและเห็นในช่วงเวลาของตอนนั้น โดยไม่คิดเครดิตเพิ่ม แล้วสั่ง "ติดตั้งได้เลย" ให้ลองบน Pixel_8
- **สิ่งที่แก้ (API, PR #622):** `POST /captions/generate-from-clip` รับ `parts` (2–30 ตอน) และ `selectedFrameSeconds` แบบไม่บังคับ และตอบ `partOpenings` เฉพาะเมื่อส่ง `parts` มา ราคาเท่าเดิม; แอปรุ่นเก่าไม่ส่ง `parts` จึงได้ prompt และคำตอบแบบเดิม (ดู `API.md` หัวข้อ "Part openings for split clip sets")
- **สิ่งที่แก้ (แอป, PR #622):** ใต้สวิตช์ "ใส่เลขตอนในแคปชั่น" มีการ์ด "ประโยคเปิดของแต่ละตอน" ช่องละตอน AI เติมให้ตอนกดใช้แคปชั่น และผู้ขายแก้หรือลบเองได้ (ไม่เกิน 80 ตัวอักษร); ตอนส่ง แต่ละตอนขึ้นต้นด้วย "(ตอน n/t) ประโยคเปิด" แล้วตามด้วยแคปชั่นหลักบรรทัดถัดไป; ข้อความใหม่ครบ 7 ภาษา
- **สิ่งที่แก้ (API, PR #624):** ลองจริงครั้งแรกบน Staging พบว่า Instagram ไม่ได้ประโยคเปิด เพราะตอนของ Instagram ทับช่วงเวลากับตอนของ TikTok ได้ประโยคเดียวกัน แล้วถูกตัดทิ้งเป็นประโยคซ้ำ (log `"parts":5,"partOpenings":3`) จึงแก้ให้นับว่าซ้ำเฉพาะเมื่อชนกับตอนที่ช่วงเวลาไม่ทับกัน (ตอนที่ทับกันเป็นคนละช่องทาง คนดูไม่เห็นทั้งสองตอน) และ log `AI caption trace` เพิ่ม `openingChecks` (จำนวนที่ AI เขียน, ที่ไม่มีหลักฐาน, ที่ผิดกฎ, ที่ซ้ำ) เป็นตัวเลขเท่านั้น; ไม่มี migration และไม่มี environment variable ใหม่ทั้งสอง PR
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (ทุก run จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่อง: PR #622 ที่ head `51ba7117` บน main `155f15df` ผ่านทุกขั้น (vitest 379 ไฟล์ 6,903 ผ่าน ข้าม 230; `flutter analyze` ไม่มีปัญหา; `flutter test` ผ่าน 10,283 ข้าม 15) ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/622#issuecomment-7596199814)) รอบแรกบน `769228f2` ตกเทสต์ 3 ตัวที่เกิดจากงานนี้ (ช่องประโยคเปิดที่ว่างทำให้แอปบันทึกชุดคลิปตอนออกจากแอปทั้งที่ไม่ได้แก้, และหน้าแคปชั่นยาวขึ้น) แก้แล้วรันครบใหม่, merge เป็น main `410eba33`; PR #624 แก้แค่ `apps/api/` กับเอกสาร รันทุกขั้นของ Backend API ที่ head `71458776` บน main `a1704b65` ผ่านทุกขั้น (vitest 6,914 ผ่าน ข้าม 230) ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/624#issuecomment-7597494199)), merge เป็น main `e613ace9`
- **Deploy:** [`dep-dcdeu2fb9u1s73b7erhg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcdeu2fb9u1s73b7erhg) commit `410eba33` (Merge PR #622) Live 11 ธ.ค. 01:29:03 น. (10 ธ.ค. 18:29:03 UTC) แทน `dep-dcd4dgs0916s73bbclfg` (`f973f62b`); ต่อด้วย [`dep-dcdfkk3ncjis73fv6na0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcdfkk3ncjis73fv6na0) commit `e613ace9` (Merge PR #624) Live 11 ธ.ค. 02:17:06 น. (10 ธ.ค. 19:17:06 UTC); ส่วน API ที่เปลี่ยนมีเฉพาะ `apps/api/src/modules/captions/`; log: "No pending migrations to apply.", เริ่มด้วย `publisher=postproxy` และ `Free plan publisher: postpeer`, ไม่มี error หลังเริ่มระบบ
- **ตรวจหลัง deploy:** ทั้งสองรอบ `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอิน 401
- **แอปบน Pixel_8:** APK 12321 (profile, x86_64, `--build-number=8321`) build จาก main `410eba33` ใน worktree แยก `E:\PostDeeBuild\apk-src-12321`; SHA-256 `a98e1cfe926c7b5e665810663bd0f07ef0596db511e9200b595842120599c868` (136,631,908 bytes); ก่อนติดตั้งเช็กแล้วว่าเครื่องยังเป็น 12320 (`1873fe7f…`) ตัวที่บันทึกไว้; ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate`: UID 10197 เดิม, 12320 → 12321, hash ในเครื่องตรงกับไฟล์ที่ build; เปิดแอปแล้วยังล็อกอิน (Pro) และฉบับร่างเดิมอยู่ครบ; แอปนี้ยังไม่มี PR #623 (คลิปแนวนอน) ที่เข้า main ทีหลัง
- **ลองกับ AI จริง:** คลิปทดสอบ 25 นาที 3 ช่วง (ผสมแป้ง / นวดแป้ง / อบขนมปัง, เสียงพูดภาษาอังกฤษ, ตัวหนังสือบนจอ) แบ่งเป็น TikTok 3 ตอนและ Instagram Reels 2 ตอน, ภาษาแคปชั่นไทย, โหมดมาตรฐาน; ก่อน PR #624 TikTok ได้ประโยคตรงกับช่วงของตัวเองครบ 3 ตอน ("ผสมไข่และแป้ง…", "นวดแป้ง…นาน 10 นาที…", "อบขนมปังที่อุณหภูมิ 180 องศาเซลเซียส") แต่ Instagram ว่างทั้ง 2 ตอน; หลัง PR #624 ได้ครบ 5 ตอน (log `"partOpenings":5`, `openingChecks` written 5 repeats 0) และหน้าตรวจทานแสดง "(ตอน 1/2) ผสมไข่และแป้งสาลีในชามใบใหญ่" ตามด้วยแคปชั่นหลัก; ไม่ได้กดส่ง ชุดคลิปค้างเป็นฉบับร่างในบัญชีทดสอบ; ทั้งสองครั้งโมเดลหลักใช้เวลาเกิน 8 วินาทีจนโมเดลสำรองตอบแทน (คำขอละประมาณ 27–30 วินาที)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้โพสต์จริง; ไม่ได้ลองบนมือถือจริง (ลองบน emulator เท่านั้น); ตอนของ Instagram ที่คร่อมสองช่วงได้ประโยคของช่วงแรกเท่านั้น; การกด "คืนข้อความก่อนใช้ AI" ไม่คืนประโยคเปิด; ไม่ได้อัปโหลดเว็บ Staging (เว็บไม่มีการแบ่งคลิป); Production (API และแอป) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## API Staging: กดรีเฟรชแล้วบัญชีที่เชื่อมค้างไว้ตอน Android ปิดแอปถูกบันทึก (PR #603) — 10 ธ.ค. 2026

- **ที่มา:** ผลตรวจจาก ChatGPT วันที่ 10 ธ.ค. ข้อ 2: ถ้า Android ปิด PostDee ระหว่างที่ผู้ขายกดอนุญาตในเบราว์เซอร์ บัญชีที่เชื่อมจะไม่ถูกบันทึก เพราะรหัสยืนยันการเชื่อม (nonce) อยู่แค่ในหน้าเชื่อมช่องทางที่ถูกปิดไปแล้ว เจ้าของเลือกแก้ที่เซิร์ฟเวอร์อย่างเดียว เพื่อให้แอปที่ติดตั้งแล้วได้ผลโดยไม่ต้องรอ build ใหม่
- **สิ่งที่แก้ (API):** `POST /social-connections/refresh` ที่ไม่มี nonce จะดูคำขอเชื่อมที่ยังไม่หมดอายุของสมาชิกคนนั้นเอง และบันทึกให้เฉพาะเมื่อสำเร็จชัดเจน: PostPeer (แพ็กเกจฟรี) ต้องมีบัญชีใหม่ของช่องทางนั้นแค่บัญชีเดียวในโปรไฟล์ของสมาชิก; PostProxy (แพ็กเกจเสียเงิน) ต้องมีบัญชีของช่องทางนั้นในกลุ่มของชุดบัญชีที่ใช้งานได้ (`active`) ยังไม่ได้บันทึกไว้ และมีรหัสบัญชีแล้ว (Facebook ต้องซิงก์เพจเสร็จและมีเพจเดียว); บันทึกเข้าชุดบัญชีของคำขอนั้นด้วยการเขียนแบบเทียบก่อนเขียนเดิม กรณีอื่นทั้งหมดไม่แตะคำขอและตอบเหมือนเดิม (ยังรอ, ต้องเลือกเพจ Facebook, เพจกำลังซิงก์, บัญชีเป็นของสมาชิกอื่น, PostProxy ตอบว่าบัญชีอยู่กลุ่มอื่น ซึ่งเกิดได้เพราะ Staging และ Production ใช้บัญชี PostProxy เดียวกัน, ล้มเหลว, หมดอายุ, TikTok ตรง); รูปแบบคำตอบและรหัส error ไม่เปลี่ยน; log `Social connection trace` มี outcome ใหม่ `completed_without_nonce`; ไม่มี migration และไม่มี environment variable ใหม่
- **ข้อจำกัดที่พบระหว่างทำ:** แอปรุ่นที่ติดตั้งอยู่ (ถึง 2021) ส่งรีเฟรชแบบไม่มี nonce เฉพาะตอนผู้ขายกดปุ่มรีเฟรชในหน้าเชื่อมช่องทาง ส่วนการเปิดหน้านั้นใช้ `GET /social-connections` ซึ่งไม่บันทึกอะไร จึงต้องกดรีเฟรชภายใน 10 นาที ถ้ากด "เชื่อมต่อ" ใหม่ก่อน ระบบจะเริ่มคำขอใหม่เหมือนเดิม
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48487569054` จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) PR แก้แค่ `apps/api/` กับเอกสาร จึงรันทุกขั้นของ Backend API ใน `ci.yml` บนเครื่องที่ head `780edab5` ซึ่งอยู่บน main `ec09fc75`: ผ่านทุกขั้น (vitest 377 ไฟล์ 6,823 ผ่าน ข้าม 230) และชุดเทสต์ฐานข้อมูลจริง `socialConnectionLinking.database.test.ts` บน PostgreSQL ชั่วคราวผ่าน 28 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/603#issuecomment-7577436234)); รอบแรกบน head `31b7c61f` ตกเทสต์เดียว (ชื่องานใหม่ 2 ชื่อยังไม่อยู่ในรายการแท็กของ Sentry) แก้แล้วรันครบใหม่; merge เป็น main `f973f62b`
- **Deploy:** [`dep-dcd4dgs0916s73bbclfg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcd4dgs0916s73bbclfg) commit `f973f62b` (Merge PR #603) Live 10 ธ.ค. 13:31:08 น. (06:31:08 UTC) แทน `dep-dccu355bedkc73f3ujh0` (`ff62bf6e`); ระหว่างสองรุ่นนี้ส่วน API เปลี่ยนเฉพาะงานนี้; log: "65 migrations found", "No pending migrations to apply.", เริ่มด้วย `publisher=postproxy` และ `Free plan publisher: postpeer`, `Proxy chain shape` resolved 2 ตรงกับ `cf-connecting-ip` 2, ไม่มี error หลังเริ่มระบบ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอิน 401
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้ลองเชื่อมบัญชีจริงแล้วปิดแอประหว่างทาง (ตรวจด้วยเทสต์เท่านั้น); ไม่ได้อัปโหลดเว็บ Staging (เว็บไม่เปลี่ยน); Production API ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## เว็บ Staging: เตือนก่อนซื้อซ้ำระหว่างรอชำระ แจ้งเตือนที่แตะแล้วนับว่าอ่าน และปุ่มเลือกร้านในหน้าสถิติกลับมาหลังรีเฟรช (PR #600) — 10 ธ.ค. 2026

- **ที่มา:** เจ้าของให้ ChatGPT หาจุดที่อาจมีปัญหาตอนใช้งานจริงอีก 4 ข้อ ตรวจกับโค้ดแล้วจริงทั้ง 4 ข้อ เจ้าของสั่ง "แก้ตามนี้เลย" ให้แก้ข้อ 1 (แบบเตือนแต่ไม่ล็อก), 3 และ 4 ในแอปก่อนสร้างรุ่น 2021 ส่วนข้อ 2 (การเชื่อมบัญชีหายถ้า Android ปิดแอประหว่างกดอนุญาตในเบราว์เซอร์) เก็บไว้แก้ที่เซิร์ฟเวอร์แยกทีหลัง
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** แอปจำ "รอร้านค้าแอปยืนยันการชำระเงิน" ไว้ในเครื่องแยกตามบัญชี 7 วัน ปิดเปิดแอปใหม่ก็ไม่ลืม และถ้ากดซื้อแพ็กเกจระหว่างนั้น จะขึ้นหน้าต่าง "มีแพ็กเกจที่รอชำระเงินอยู่" ให้เลือก "ยกเลิก" หรือ "ซื้อต่อ" (ไม่ล็อกปุ่มอีกต่อไป) ข้อความครบ 7 ภาษา ตัวจำหายเมื่อแพ็กเกจที่รอเริ่มใช้ ครบ 7 วัน หรือลบบัญชี; แจ้งเตือนที่แตะจากหน้าจอมือถือนับว่าอ่านแล้ว; หน้าสถิติที่เปิดตอนเน็ตหลุดได้ปุ่มเลือกร้านกลับมาเมื่อดึงลงรีเฟรชหรือกด "ลองใหม่"; ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48482097403` จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `5b7bf292` ซึ่งอยู่บน main `5731bdb1`: API ผ่านทุกขั้น (vitest 377 ไฟล์ 6,807 ผ่าน ข้าม 229), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,216 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/600#issuecomment-7576469607)); รอบแรกบน head `58f0e590` ตกเทสต์ลบบัญชี 5 ตัว เพราะขั้นล้างตัวจำตอนลบบัญชีไปรอค่าที่ค้างมาจากเทสต์ก่อน แก้ให้อ่านค่าในเครื่องเองแล้วรันครบใหม่; merge เป็น main `993fea1d`
- **เว็บไซต์ Staging:** build จาก `993fea1d` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `9fad3c66`; `main.dart.js` SHA-256 `f9965f18934131a6…` ชี้ `postdee-api-staging.onrender.com` และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/app/` เปิดหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้ลองซื้อแบบจ่ายทีหลังจริง ไม่ได้แตะแจ้งเตือนจริงบนมือถือ และไม่ได้เปิดหน้าสถิติตอนเน็ตหลุดจริง ทุกข้อตรวจด้วยเทสต์; ยังไม่ได้ build แอปหรือลองบนมือถือ; Production (API, เว็บ `postdee.app`, แอปรุ่น 2021) ยังไม่ได้แตะ

## API และเว็บ Staging: แก้จุดที่พบก่อนสร้างแอปรุ่น 2021 (PR #593) — 10 ธ.ค. 2026

- **ที่มา:** เจ้าของขอให้ตรวจบั๊กและความพร้อมใช้งานจริงอีกรอบก่อนสร้างแอปรุ่น 2021 ผลตรวจ (เก็บในเครื่องที่ `output/release-check-2021/README.md`) สรุปว่ายังไม่พร้อม เจ้าของสั่ง "แก้เลย" และ "รวมทั้งสองข้อ" (เครดิตฟรีไม่นับรวมเดือนแรกที่จ่ายเงิน และลดจำนวนชุดบัญชีเพิ่มได้ในแอป)
- **สิ่งที่แก้ (API):** โพสต์ตั้งเวลาของสมาชิกที่จ่ายเงินไม่ถูกยกเลิกตอนต่ออายุ ถ้าการแจ้งต่ออายุมาช้า (ผ่อนผัน 24 ชั่วโมงเฉพาะแพ็กเกจที่ยัง `ACTIVE` และชุดบัญชีเพิ่มที่ยังต่ออายุอยู่); โพสต์ที่ตั้งเวลาไว้นานกว่า 30 นาทีถูกเช็กผลครั้งแรก 10 นาทีหลังรับงาน; โพสต์แพ็กเกจฟรีจบสถานะทันทีเมื่อช่องทางสุดท้ายเสร็จ; เครดิตโพสต์ที่คืนข้ามเดือนนับในเดือนที่คืน; โพสต์ที่ใช้เครดิตต้อนรับไม่นับรวมเดือนแรกที่จ่ายเงิน; สมาชิกที่ซื้อชุดบัญชีเพิ่มเต็มเพดานแล้วลดจำนวนได้; ข้อความตายตัวของน้องดีตามภาษาของแอปสมาชิก (7 ภาษา) และปิดเบอร์โทรทุกรูปแบบก่อนส่งให้ AI
- **Migration:** `20261210120000_post_unit_returns_free_welcome` เพิ่มอย่างเดียว คือตาราง `MonthlyPostUnitReturn` (ลบตามบัญชีผู้ใช้) และคอลัมน์ `Post.freeWelcome` ค่าเริ่มต้น `false`; โค้ดรุ่นก่อนไม่อ่านทั้งสองอย่าง จึงย้อนกลับได้โดยไม่ต้องถอย migration; ไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** คลิปที่ยังคัดลอกไม่เสร็จไม่ไปโผล่ในร่างอื่น; เปิดร่างอื่นทับงานที่ยังไม่บันทึกจะถามก่อน; ผล AI ที่จ่ายแล้วเก็บไว้กับร่างและบันทึกเองตอนแอปถูกปิดเบื้องหลัง; วันสุดท้ายที่ตั้งเวลาได้ปรับเวลาให้อยู่ในช่วงที่อนุญาต; เลือกได้ 14 ประเทศเกาะที่ขายแพ็กเกจอย่างเดียว (ไม่ส่ง SMS); Business ที่เครดิตหมดเห็นข้อความว่าเครดิตใหม่มาเดือนหน้า ไม่มีปุ่มอัปเกรด; ลดจำนวนชุดบัญชีเพิ่มได้ในแอป; ลบบัญชีแล้วล้างร่างโปรไฟล์และความยินยอม AI ในเครื่อง; ชื่อช่องแจ้งเตือนภาษาสเปนและโปรตุเกส; สคริปต์ build รุ่นร้านค้าไม่ยอมสร้างถ้าปิดระบบซื้อ ไม่มี Google client id เปิดโหมด Staging หรือเลข build ต่ำกว่า 2021
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48422043453` และ `48425932728` จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `f40c312f` ซึ่งอยู่บน main `70ab6555`: API ผ่านทุกขั้น (vitest 377 ไฟล์ 6,807 ผ่าน ข้าม 229), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,206 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/593#issuecomment-7569075440)); รอบแรกบน head `624f9064` ตกเทสต์เดียว (ชื่องานใหม่ 2 ชื่อยังไม่อยู่ในรายการแท็กของ Sentry) แก้แล้วรันครบใหม่; ระหว่างนั้น main ได้ #591, #592 (วัดผลโฆษณา TikTok) และ #594 จึงรวมเข้ามา ส่วนที่ชนกันในสคริปต์ build รุ่นร้านค้า skill สองตัว และไฟล์ประวัติ เก็บไว้ทั้งสองฝั่ง แล้วรันครบทุกครั้ง; merge เป็น main `ff62bf6e`
- **Deploy:** [`dep-dccu355bedkc73f3ujh0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccu355bedkc73f3ujh0) commit `ff62bf6e` (Merge PR #593) Live 10 ธ.ค. 06:19:15 น. (9 ธ.ค. 23:19:15 UTC) แทน `dep-dcctcqq9lscs73bku0s0` (`6e2fd84b`); log แสดง `Applying migration 20261210120000_post_unit_returns_free_welcome` และ `All migrations have been successfully applied.` ไม่มี error หลังเริ่มระบบ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (`database: ok`, `queue: ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอิน 401
- **เว็บไซต์ Staging:** build จาก `ff62bf6e` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `cb10293a`; `main.dart.js` (SHA-256 `4d5df296870ebb79…`) ชี้ `postdee-api-staging.onrender.com` และตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้ลองซื้อ ต่ออายุ หรือลดชุดบัญชีจริงใน Play (การผ่อนผันต่ออายุและการลดจำนวนตรวจด้วยเทสต์เท่านั้น); ไม่ได้โพสต์จริง; ยังไม่ได้สร้าง APK หรือลองบนมือถือ; โพสต์ต้อนรับที่สร้างก่อน deploy ยังนับรวมเดือนแรกเหมือนเดิม (ไม่ได้ย้อนแก้ข้อมูลเก่า); Production (API, เว็บ `postdee.app`, แอปรุ่น 2021) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## API Staging: นโยบายความเป็นส่วนตัวฉบับ 1.4 เรื่องการวัดผลโฆษณาบน TikTok (PR #592) — 10 ธ.ค. 2026

- **ที่มา:** เจ้าของจะยิงแอด TikTok แบบ App Install ให้คนกดไปโหลดแอปใน Google Play และสั่ง "ใส่เลย" ให้เพิ่มชุดวัดผลของ TikTok ในแอปรุ่นถัดไป พร้อมแก้นโยบายความเป็นส่วนตัวและแบบฟอร์มความเป็นส่วนตัวใน Play
- **สิ่งที่แก้ (API):** หน้า `/privacy` และ `/privacy/en` เป็นนโยบายความเป็นส่วนตัวฉบับ 1.4 (มีผล 11 ธ.ค. 2026) ที่อธิบายการวัดผลโฆษณาของ PostDee บน TikTok ในแอป Android ไม่มี migration และไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอป ยังไม่อยู่ใน build ร้านค้าใด):** แอป Android รุ่น store ส่งเหตุการณ์ติดตั้ง เปิดแอป กลับมาวันถัดไป สมัครบัญชีใหม่ และการซื้อผ่าน Google Play ให้ TikTok เฉพาะเมื่อ `production.local.json` มี `TIKTOK_APP_ID` (ตอนนี้ยังไม่มี จึงปิดอยู่) และเริ่มหลังเข้าสู่ระบบและยืนยันอายุ 18+ แล้วเท่านั้น; Staging, iOS และเว็บไม่มีระบบนี้; manifest คงสิทธิ์ `AD_ID` กลับมา; สรุปนโยบายในแอปครบ 7 ภาษา
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48420614638` ที่สั่งเองจบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `b12f10d3` ซึ่งอยู่บน main `496fa814`: API ผ่านทุกขั้น (vitest 375 ไฟล์ 6,730 ผ่าน ข้าม 225), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,147 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/592#issuecomment-7567942975)); `flutter build apk --release` คอมไพล์และผ่าน R8 พร้อม keep rule ของ TikTok (ไม่มี `-dontoptimize`) หยุดที่ขั้นเซ็นแอปเพราะ worktree ไม่มี keystore; main ได้เอกสาร #591 เพิ่มระหว่างนั้น; merge เป็น main `6e2fd84b`
- **Deploy:** [`dep-dcctcqq9lscs73bku0s0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcctcqq9lscs73bku0s0) commit `6e2fd84b` (Merge PR #592) Live 10 ธ.ค. 05:31:41 น. (9 ธ.ค. 22:31:41 UTC) แทน `dep-dccq2son74is738dms20` (`9e6f830a`); ระหว่างสองรุ่นนี้ส่วน API เปลี่ยนแค่ `legalDocuments.generated.ts` และเทสต์ของมัน
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", ไม่มี log ระดับ error หรือ warn ช่วง deploy; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินตอบ 401; `/privacy` แสดง "เวอร์ชัน 1.4" และมีคำว่า TikTok 18 ครั้ง, `/privacy/en` แสดง "Effective date 11 December 2026" และ "Version 1.4"
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** `postdee.link/privacy` (Production) ยังเป็นฉบับ 1.3 จนกว่าจะ deploy API Production ซึ่งต้องรอเจ้าของอนุมัติ และควรทำก่อนส่ง bundle รุ่นแรกที่มีการเปลี่ยนนี้เข้ารีวิว; ไม่ได้อัปโหลดเว็บ Staging (เว็บเปลี่ยนแค่ข้อความสรุปนโยบาย); ยังไม่มี TikTok App ID ชุดวัดผลจึงยังไม่เคยทำงานบนมือถือ; คำตอบ Advertising ID และ Data safety ใน Play Console ยังไม่ได้แก้ (ต้องแก้ก่อนส่ง bundle รุ่นถัดไปเข้ารีวิว ตาม `docs/PLAY_STORE_LISTING.md`)

## เว็บ Staging: ส่งใหม่ไปชุดบัญชีเดิม เช็กเครดิตก่อนอัปโหลด และเก็บแคปชั่น AI ที่จ่ายแล้วไว้เปิดดูซ้ำ (PR #586) — 10 ธ.ค. 2026

- **ที่มา:** เจ้าของให้ ChatGPT หาจุดที่อาจมีปัญหาตอนใช้งานจริงมา 5 ข้อ ตรวจกับโค้ดแล้วจริง 4 ข้อ เจ้าของสั่ง "แก้เลย ส่วนข้อ 2 ไม่ต้องแก้ก็ได้" (ข้อ 2 คือการบันทึกร่างอัตโนมัติตอนสลับแอป ซึ่งเป็นการออกแบบตาม launch audit B4)
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** "ส่งใหม่เฉพาะช่องทางที่ไม่สำเร็จ" ส่งไปชุดบัญชีของโพสต์เดิม ถ้าชุดนั้นใช้ไม่ได้แล้วจะหยุดให้เลือกบัญชีเอง ไม่ย้ายไปบัญชี 1 เอง (มือถือและเว็บ); หน้าสร้างโพสต์บนเว็บอ่านเครดิตใหม่หลังโพสต์และก่อนอัปโหลดทุกครั้ง; คำตอบ AI บนเว็บเก็บไว้เปิดซ้ำได้ด้วย "ดูผล AI ที่สร้างไว้ · ไม่ใช้เครดิตเพิ่ม" และถ้ามีข้อความเดิมจะให้เลือกก่อนแทนการเขียนทับ; ร่างที่บันทึกครั้งแรกไม่จบ (แอปถูกปิดหรือเครื่องเต็มระหว่างคัดลอกคลิป) ถูกลบเมื่อเปิดรายการร่าง ไม่มีการเปลี่ยน API, migration หรือ environment variable จึงไม่ได้ deploy API
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48388955513` ที่สั่งเองจบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `01275c1f` ซึ่งอยู่บน main `c13c7c43`: API ผ่านทุกขั้น (vitest 375 ไฟล์ 6,729 ผ่าน ข้าม 225), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,127 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/586#issuecomment-7563542863)); รอบก่อนหน้าบน head `3a9e8192` มีเทสต์จอแคบของหน้าสร้างโพสต์บนเว็บ 4 ตัวที่เขียนตามพฤติกรรมเดิม (AI เขียนทับข้อความทันที) แก้เทสต์ให้เลือกแคปชั่นในหน้าต่างก่อนแล้วรันครบใหม่; merge เป็น main `40aecd84`
- **เว็บไซต์ Staging:** build จาก `40aecd84` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `8faa764b`; `main.dart.js` SHA-256 `4ffae24622f1eccf…` ตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev` (ที่อยู่หลักเสิร์ฟไฟล์เก่าจาก cache ครั้งแรก แล้วตรงกันในไม่กี่วินาที); `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/app/` เปิดหน้าหลักพร้อมแถบ STAGING (เบราว์เซอร์ล็อกอินบัญชีทดสอบไว้แล้ว) และหน้าสร้างโพสต์แสดงส่วนวิดีโอ ช่องทาง แคปชั่น และเวลาโพสต์ ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ไม่ได้เลือกไฟล์ กด AI หรือโพสต์จริงบนเว็บ (จะใช้เครดิตและโพสต์ลงบัญชีจริง) และไม่ได้ลอง "ส่งใหม่" กับบัญชีที่มีหลายชุดบัญชี ทุกข้อตรวจด้วยเทสต์; ยังไม่ได้ build แอปหรือลองบนมือถือ; Production (API, เว็บ `postdee.app`, แทร็กใน Play) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## API และเว็บ Staging: เปิด 13 ประเทศในละตินอเมริกา ภาษาสเปนและโปรตุเกสทุกรุ่น และขายแพ็กเกจ 14 ประเทศเกาะโดยไม่ส่ง SMS (PR #583, #584) — 10 ธ.ค. 2026

- **ที่มา:** เจ้าของสั่งเปิดเม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว และบราซิล ("ถ้างั้นคุณทำให้ฉันให้เรียบร้อยเลย", 9 ธ.ค.) และขายแพ็กเกจในฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน และเกรเนดา โดยไม่ส่ง SMS ยืนยันเบอร์ที่นั่น ("เปิดเลย", 10 ธ.ค.)
- **สิ่งที่แก้ (API):** หน้าข้อกำหนด (`/terms`, `/terms/en`) และนโยบาย (`/privacy`, `/privacy/en`) เพิ่มชื่อ 13 + 14 ประเทศ ข้อกำหนดฉบับเต็มเพิ่มประโยคว่าในประเทศที่แอปยังยืนยันหมายเลขโทรศัพท์ไม่ได้จะไม่มีเครดิตฟรีต้อนรับ แต่สมัครแพ็กเกจที่ชำระเงินได้ตามปกติ ไม่เปลี่ยนเลขฉบับ (ข้อกำหนด 1.4 นโยบาย 1.2) ไม่มี migration และไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** เลือกภาษาสเปนและโปรตุเกสได้ทุกรุ่นและทุกเว็บ; หน้ายืนยันเบอร์มี 36 ประเทศ; เบอร์ `+` หรือภูมิภาคของมือถือใน 14 ประเทศเกาะแสดงข้อความว่าประเทศนี้ยังไม่มีเครดิตฟรี พร้อมปุ่ม "ดูแพ็กเกจ" และไม่ส่ง SMS; สรุปข้อกำหนดและนโยบายในแอปทั้งเจ็ดภาษามีรายชื่อใหม่
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run ของ PR #584 `48372375358` จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องก่อน merge ทั้งสอง PR ([หลักฐาน PR #583](https://github.com/NOI56/PostDeeMobile/pull/583#issuecomment-7560322756) บน main `faf70a1f`, [หลักฐาน PR #584](https://github.com/NOI56/PostDeeMobile/pull/584#issuecomment-7561355252) ที่ head `d337ea63` บน main `a1afef66`); รอบของ PR #584: API ผ่านทุกขั้น (vitest 375 ไฟล์ 6,729 ผ่าน ข้าม 225), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,104 ข้าม 15; merge เป็น main `a1afef66` และ `8ccf5f67`
- **Deploy:** [`dep-dccpo2fb9u1s739ns4hg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccpo2fb9u1s739ns4hg) commit `8ccf5f67` (Merge PR #584) Live 10 ธ.ค. 01:22:31 น. (9 ธ.ค. 18:22:31 UTC) แทน `dep-dccogit9el5s73cibaj0` (`86fa5578`)
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, "Free plan publisher: postpeer", `PostDee API listening on port 10000`; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินตอบ 401; `/terms` แสดงฉบับ 1.4, "ฟิจิ ตองกา ซามัว" และประโยคเรื่องประเทศที่ยังยืนยันหมายเลขโทรศัพท์ไม่ได้; `/terms/en` มี "Grenada"; `/privacy/en` มี "Brazil, Fiji, Tonga, Samoa, the Maldives"
- **เว็บไซต์ Staging:** build จาก `8ccf5f67` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `e5ea273b`; `main.dart.js` SHA-256 `cb0d1f9da7d5c1c0…` ตรงกับไฟล์ที่ build ทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; หน้าแรกขึ้นหัวข้อ "ลงครั้งเดียว ขายได้ทุกที่" โดยไม่โหลดไฟล์แอป และเมนูภาษามี `es-419` กับ `pt-BR`; ลิงก์เก่า `/#/calendar` พาไป `/app/#/calendar` แล้วแอปเปิด (เบราว์เซอร์ที่ใช้ตรวจล็อกอิน Staging อยู่แล้ว จึงเปิดหน้าหลักพร้อมแถบ STAGING ไม่ใช่หน้าเข้าสู่ระบบ)
- **พบระหว่างตรวจ (มีมาก่อน ไม่ได้เกิดจากรอบนี้):** console ของแอปบนเว็บมี error CORS ตอนโหลดรูปหน้าปกโพสต์จากถัง R2 `postdee-staging` เพราะกฎ CORS `postdee-website-uploads` อนุญาตแค่ `PUT` (อัปโหลด) ไม่มี `GET` รายการโพสต์บนเว็บจึงไม่มีรูปหน้าปก ถัง Production `postdee` ตั้งแบบเดียวกัน การแก้กฎ CORS ต้องได้รับอนุมัติจากเจ้าของ ยังไม่ได้แก้
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ดูข้อความ "ยังไม่มีเครดิตฟรี" บนมือถือจริงหรือบนเว็บ (ตรวจด้วยเทสต์; ไม่ได้ออกจากระบบบัญชีในเบราว์เซอร์); ไม่ได้ build แอป; Firebase Staging, RevenueCat และ environment ไม่ได้แตะ; Production (API, เว็บ `postdee.app`, แทร็ก Production ใน Play) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ และรุ่น 2021 ยังไม่ได้ build ตามที่เจ้าของสั่งให้รอ

## API และเว็บ Staging: ตั้งเวลาล่วงหน้า Starter 10 วัน Pro 15 วัน Business 30 วัน และการ์ดแพ็กเกจอ่านง่ายขึ้น (PR #580) — 9 ธ.ค. 2026

- **ที่มา:** เจ้าของบอกว่าคำอธิบายแพ็กเกจ Starter / Pro / Business "ดูงงๆ" และสั่งลดวันตั้งเวลาล่วงหน้า: Starter (199) จาก 14 เป็น 10 วัน, Pro (299) จาก 30 เป็น 15 วัน, Business (399) 30 วันเท่าเดิม
- **สิ่งที่แก้ (API):** `maxScheduleAheadDaysByPlan` = Basic 0, Starter 10, Pro 15, Business 30; โพสต์ที่ระบบรับไว้แล้วคงเวลาเดิม เฉพาะการตั้งหรือเลื่อนเวลาใหม่ที่ใช้กติกาใหม่; สถานะแพ็กเกจ (`GET /billing/subscription`) มี `maxScheduleAheadDays` และคำตอบ `SCHEDULE_LIMIT_EXCEEDED` มี `maxScheduleAheadDays` ข้างข้อความเดิม; ข้อมูลแพ็กเกจของน้องดีใช้ตัวเลขใหม่อัตโนมัติ; ข้อกำหนดการใช้บริการฉบับ 1.4 (มีผล 9 ธ.ค. 2026 ทั้งไทยและอังกฤษ หัวข้อ 11 และประวัติ) ไม่มี migration และไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** หน้าแพ็กเกจมีบรรทัดบอกว่าเหมาะกับร้านแบบไหนใต้ชื่อแพ็กเกจ, การ์ด Starter / Pro / Business เรียงหัวข้อเดียวกัน (เครดิตโพสต์ → เครดิตแคปชั่น AI → ตั้งเวลาล่วงหน้า → ลิงก์ร้าน → ของแถม → บัญชีเพิ่ม), กติกาวันละ 15 โพสต์ขึ้นครั้งเดียวใต้การ์ดทั้งหมดแทนที่จะอยู่ใต้ Business ใบเดียว ครบ 7 ภาษา; ตัวเลือกวันที่ตั้งเวลา (สร้างโพสต์ ชุดคลิป เวลาแยกช่องทาง ปฏิทิน และหน้าสร้างโพสต์บนเว็บ) ใช้ตัวเลขจากเซิร์ฟเวอร์ ถ้าเซิร์ฟเวอร์รุ่นเก่าไม่ส่งมาใช้ 10 / 15 / 30; คำถามที่พบบ่อย สรุปข้อกำหนดในแอป และการ์ดแพ็กเกจบนหน้าแรกเว็บบอก 10 และ 15 วัน
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48355273815` ที่สั่งเองจบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `877c505e` ซึ่งอยู่บน main `fd8690d8`: API ผ่านทุกขั้น (vitest 375 ไฟล์ 6,729 ผ่าน ข้าม 225), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 10,024 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/580#issuecomment-7559039322)); merge เป็น main `86fa5578`
- **Deploy:** [`dep-dccogit9el5s73cibaj0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccogit9el5s73cibaj0) commit `86fa5578` (Merge PR #580) Live 9 ธ.ค. 23:58:35 น. (16:58:35 UTC) แทน `dep-dccm2vjrjlhs73ef5h40` (`aa064023`)
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, "Free plan publisher: postpeer", `PostDee API listening on port 10000`; `/health` 200, `/ready` 200, `GET /posts` ไม่ล็อกอินตอบ 401; `/terms` แสดง "เวอร์ชัน 1.4" และ "ไม่เกิน 10 วันสำหรับแพ็กเกจ Starter, 15 วันสำหรับ Pro", `/terms/en` แสดง "Version 1.4"
- **เว็บไซต์ Staging:** build จาก `86fa5578` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `a1132fa4`; `main.dart.js` SHA-256 `1f32a51093d7d353…` ตรงกับไฟล์ที่ build; `/` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; `site/copy.js` แสดง "ตั้งเวลาล่วงหน้าได้ 10 วัน" (ที่อยู่หลักเสิร์ฟไฟล์เก่าจาก cache อยู่ราวหนึ่งนาทีก่อนเปลี่ยน)
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ดูหน้าแพ็กเกจบนเครื่องจริงหรือ build แอป (ตรวจจากภาพที่เทสต์วาดและเทสต์ทุกภาษา); แอปที่ติดตั้งอยู่แล้ว (รวม AAB 2020) ยังแสดง 14 / 30 วันบนการ์ดจนกว่าจะออก build ใหม่ ถ้าสมาชิก Starter เลือกวันที่ 11–14 เซิร์ฟเวอร์จะปฏิเสธและแอปรุ่นเก่าแสดงข้อความ 14 / 30 วันแบบเดิม (โพสต์ไม่ถูกสร้าง ไม่เสียเครดิต); Production (API และเว็บ `postdee.app`) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## API และเว็บ Staging: ผู้ช่วยตอบแชตชื่อ "น้องดี" (ภาษาอื่น "Dee") และบันทึกผลการตอบทุกครั้ง (PR #576) — 9 ธ.ค. 2026

- **ที่มา:** เจ้าของเปิดผู้ช่วยใน `/admin` ของ Staging แล้ว และถามว่าควรเปลี่ยนชื่อ Dot ให้ใช้ได้หลายประเทศไหม "dot" ในภาษาเวียดนามที่ไม่มีวรรณยุกต์อ่านเป็น "dốt" (โง่) ได้ เจ้าของเลือก "เปลี่ยนเป็นน้องดี" ให้ตรงกับแบรนด์และสติกเกอร์น้องดี
- **สิ่งที่แก้ (API):** คำสั่งของผู้ช่วยใช้ชื่อน้องดี (ภาษาอื่น Dee) บอกชื่อเฉพาะคำตอบแรกหรือเมื่อถูกถามว่าใครตอบ และรู้ว่าข้อความเก่าอาจเรียกว่า Dot; ข้อความสำเร็จรูป (ตอบไม่ได้ / ครบจำนวนต่อวัน) ใช้น้องดีหรือ Dee; หน้าแอดมิน (การ์ด สวิตช์ ฟองแชต ประวัติ) ใช้น้องดี; log ใหม่ `Support bot trace` หนึ่งบรรทัดต่อการตอบ (ผล `answered`/`handed_off`/`empty_reply`/`failed`/`daily_limit` ภาษา ความยาวคำตอบ เวลา บันทึกได้หรือไม่ และแต่ละคำขอไป Gemini ว่าโมเดลไหน ผลอะไร กี่มิลลิวินาที ไม่มีรหัสหรือข้อความสมาชิก); นโยบายความเป็นส่วนตัวฉบับ 1.2 (มีผล 9 ธ.ค. 2026 ทั้งไทยและอังกฤษ) เปลี่ยนแค่ชื่อผู้ช่วย ไม่มี migration และไม่มี environment variable ใหม่ ในโค้ดยังเรียก Dot
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** ป้ายผู้ส่ง "น้องดี · ผู้ช่วย AI" / "Dee · AI helper" บรรทัดกำลังพิมพ์ คำแนะนำด้านบน และบรรทัด "ถามน้องดีต่อได้" ครบ 7 ภาษา (ยังมี "ตอบโดย AI" ทุกคำตอบ); สรุปนโยบายในแอปทุกภาษาแสดงวันที่มีผล 9 ธ.ค. 2026
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48316990761` ที่สั่งเองจบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `335ef4a1` ซึ่งอยู่บน main `27bebed4`: API ผ่านทุกขั้น (vitest 375 ไฟล์ 6,728 ผ่าน ข้าม 225), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 9,993 ข้าม 15; รอบแรกที่ถูกตัดกลางคันมีเทสต์สร้างโพสต์ `uploader_publish_retry_reuse_test.dart` ล้มหนึ่งตัวขณะ process เทสต์ API ที่ค้างจากรอบก่อนยังกินเครื่อง (รันเดี่ยวผ่าน 3/3 และ PR ไม่แตะไฟล์นั้น) ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/576#issuecomment-7553758294)); merge เป็น main `aa064023`
- **Deploy:** [`dep-dccm2vjrjlhs73ef5h40`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccm2vjrjlhs73ef5h40) commit `aa064023` (Merge PR #576) Live 9 ธ.ค. 21:12:50 น. (14:12:50 UTC) แทน `dep-dccghg6q1p3s738482a0` (`278668ea`); `SUPPORT_BOT_PROVIDER=gemini` คงเดิม
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, "Free plan publisher: postpeer", `PostDee API listening on port 10000`; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินตอบ 401; `/privacy` แสดง "วันที่มีผล 9 ธันวาคม 2026", "เวอร์ชัน 1.2" และ "ผู้ช่วยตอบแชตอัตโนมัติ (น้องดี)"
- **เว็บไซต์ Staging:** build จาก `aa064023` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `e8b1bf9a`; `main.dart.js` SHA-256 `cfb151075c3a26b1…` ตรงกันทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ `/app/` แสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่มีบรรทัด `Support bot trace` เพราะยังไม่มีใครถามในแชตหลัง deploy จึงยังไม่รู้ว่า Gemini ตอบสำเร็จและคุณภาพภาษาไทยเป็นอย่างไร; ยังไม่ได้ลองป้ายใหม่บนเครื่องจริงหรือ build แอป; Production (API, environment variable และเว็บ `postdee.app`) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## API และเว็บ Staging: Dot ตอบแชทด้วย Gemini ด้วยน้ำเสียงแบบทีมงาน และแชทกับทีมงานใช้ได้เฉพาะแพ็กเกจที่ชำระเงิน (PR #574) — 9 ธ.ค. 2026

- **ที่มา:** เจ้าของอยากให้ AI ตอบแชทลูกค้าแทนแบบ "เหมือนคน" (เดิมคิดจะใช้ OpenBot 5 ตัว หรือ ChatGPT Plus) เลือกใช้ Dot ของ PostDee เองบนเซิร์ฟเวอร์ ("โอเค ใช้ Dot") และสั่งเพิ่มว่าแชทกับทีมงานใช้ได้เฉพาะแพ็กเกจที่ชำระเงิน (Starter/Pro/Business รวมช่วงทดลองจากแอดมิน) แพ็กเกจฟรีติดต่อทางอีเมล `postdee.support@gmail.com`
- **สิ่งที่แก้ (API):** `SUPPORT_BOT_PROVIDER=gemini` ใช้ `GEMINI_API_KEY` เดิมของแคปชั่น โมเดลหลัก `gemini-3.5-flash-lite` (`GEMINI_SUPPORT_BOT_MODEL`) ลองโมเดลสำรอง `gemini-3.1-flash-lite` (`GEMINI_SUPPORT_BOT_FALLBACK_MODEL`, `none` = ไม่ใช้) ได้หนึ่งครั้งภายในเวลารวม 20 วินาที; คำสั่งของ Dot ให้ตอบสั้นแบบทีมงานคุยในแชท ไม่มีหัวข้อ/รายการ/อีโมจิ และไม่อ้างว่าเป็นคน (ข้อความของ Dot ยังมีป้าย "ตอบโดย AI"); เส้นทางเขียนของแชท (`POST /support/chat/messages`, `/images`, `/typing`, `/handoff`) ตอบ `403 SUPPORT_CHAT_PAID_PLAN_REQUIRED` กับแพ็กเกจฟรี (ดูจากแพ็กเกจที่เก็บไว้เท่านั้น อ่านแพ็กเกจไม่ได้ให้ผ่าน) และ `GET /support/chat` มี `access { canSend, supportEmail, reason? }`; ข้อกำหนดการใช้บริการ 1.3 (มีผล 9 ธ.ค. 2026) ทั้งไทยและอังกฤษ ไม่มี migration
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** สมาชิกแพ็กเกจฟรีเห็นแผงอีเมล (ปุ่ม "ส่งอีเมล" และ "คัดลอกอีเมล") แทนช่องพิมพ์ ครบ 7 ภาษา; แอปรุ่นที่ติดตั้งอยู่แล้วแสดงข้อความภาษาไทยจาก `403` แทน
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48252721510` ที่สั่งเองจบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่อง: API บน `bb89839d` (vitest 375 ไฟล์ 6,720 ผ่าน ข้าม 225 และขั้นอื่นผ่านทั้งหมด), Flutter บน head `5a4307d8` ซึ่งรวม main `830631cd` (`analyze` ไม่มีปัญหา, `flutter test` ผ่าน 9,993 ข้าม 15); รอบแรก `flutter analyze` เจอชื่อค่าคงที่อีเมลซ้ำกับหน้าเข้าสู่ระบบเว็บ แก้ใน `5a4307d8` ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/574#issuecomment-7544205415)); merge เป็น main `278668ea`
- **Deploy:** [`dep-dccgfn6q1p3s73842vm0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccgfn6q1p3s73842vm0) commit `278668ea` (Merge PR #574) Live 9 ธ.ค. 14:50:35 น. (07:50:35 UTC) แทน `dep-dccfcvutlv9c73cu366g` (`d7d9e80e`)
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, "Free plan publisher: postpeer", `PostDee API listening on port 10000`; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินตอบ 401; `/terms` แสดง "วันที่มีผล 9 ธันวาคม 2026" และ "เวอร์ชัน 1.3", `/terms/en` แสดง "Version 1.3"
- **Environment variable (เจ้าของอนุมัติให้ตั้งค่าหนึ่งตัวบน Staging เพื่อเปิดลอง Dot):** `SUPPORT_BOT_PROVIDER` เปลี่ยนเป็น `gemini` (ใช้ `GEMINI_API_KEY` ที่มีอยู่แล้ว ไม่ได้เพิ่มค่าลับ) ทำให้ deploy [`dep-dccghg6q1p3s738482a0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccghg6q1p3s738482a0) commit เดิม `278668ea` Live 14:54:20 น. (07:54:20 UTC) log เริ่มระบบปกติเหมือนรอบก่อน (ไม่มี error จากการตรวจค่าตั้ง ซึ่งจะหยุดการเริ่มระบบถ้าไม่มีคีย์) และ `/health`, `/ready` ตอบ 200
- **เว็บไซต์ Staging:** build จาก `278668ea` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `12fa52d1`; `main.dart.js` SHA-256 `b396bb766301a99d…` ตรงกันทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev`; `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; ในเบราว์เซอร์ หน้าแรกแสดงหัวข้อและเมนูเจ็ดภาษา เปิด `/#/calendar` แล้วโหลดใหม่ไปจบที่ `/app/` หน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** สวิตช์ Dot ใน `/admin` ต้องให้เจ้าของ (บทบาท owner) เปิดเอง; ยังไม่ได้ถามคำถามภาษาไทยจริงกับ Gemini (ทดลองบนเครื่องไม่ได้เพราะอ่านคีย์ในเครื่องไม่ได้) จึงยังไม่รู้คุณภาพคำตอบ; ยังไม่ได้ลองแผงอีเมลบนเครื่องจริงหรือ build แอป; Production (API, environment variable และเว็บ `postdee.app`) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ และถ้า Production ขึ้นหลัง 9 ธ.ค. อาจต้องเลื่อนวันที่มีผลของข้อกำหนด 1.3

## API และเว็บ Staging: Business โพสต์ได้ 700 ต่อเดือน และจำกัดการซื้อบัญชีเพิ่มตามแพ็กเกจ (9 ธ.ค. 2026)

- **ที่มา:** เจ้าของสั่งวันที่ 9 ธ.ค.: Business เปลี่ยนจากโพสต์ไม่จำกัดเป็น 700 เครดิตโพสต์ต่อเดือน และการซื้อบัญชีเพิ่มจำกัดตามแพ็กเกจ คือ Pro ซื้อเพิ่มได้ 1 บัญชี, Business ได้ 5 บัญชี, Starter (199 บาท) และ Basic ซื้อไม่ได้ (เดิมทุกแพ็กเกจที่ชำระเงินซื้อได้ถึง 9 รวม 10 บัญชี) ราคาบัญชีเพิ่มไม่เปลี่ยน
- **สิ่งที่แก้ (API):** `monthlyPostUnitLimits.BUSINESS = 700` (สถานะแพ็กเกจของ Business ตอบ `unlimitedPosts: false`, `monthlyPostLimit: 700` และใช้เครดิตเสริมที่เหลือได้เหมือน Starter/Pro); `maxExtraAccountSetsByPlan` = Basic 0, Starter 0, Pro 1, Business 5; บัญชีที่ซื้อไว้เกินเพดานยังเชื่อมอยู่แต่ถูกล็อก; `GET /billing/extra-account-sets` มีเหตุผลใหม่ `PLAN_LIMIT`, `maxSets`/`maxBoughtSets` ตามแพ็กเกจ, `maxBoughtSetsByPlan` และแสดงสินค้าเฉพาะจำนวนที่ซื้อได้; สถานะแพ็กเกจเพิ่ม `extraAccountSetsByPlan` ขณะเปิดขายบัญชีเพิ่ม; ข้อกำหนดการใช้บริการฉบับ 1.2 (มีผล 9 ธ.ค. 2026) ทั้งไทยและอังกฤษ ไม่มี migration และไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** หน้าแพ็กเกจแสดง Business "โพสต์ 700 เครดิต/เดือน" และบรรทัด "ซื้อบัญชีเพิ่มได้ 1/5 บัญชี" กับ Starter "ซื้อบัญชีเพิ่มไม่ได้"; หน้าเลือกบัญชีและหน้าซื้อบัญชีเพิ่มรองรับ `PLAN_LIMIT` และใช้คำว่า "สมัคร Pro ขึ้นไป"; สรุปข้อกำหนดในแอปทุกภาษา; หน้าแรกเว็บไซต์บรรทัด Business ทั้ง 7 ภาษา
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48242394194` ของ PR #570 จบ `startup_failure` ไม่มี job, PR ไม่แก้ `.github/`) จึงรันทุกขั้นของ `ci.yml` บนเครื่องที่ head `a6ab7022` ซึ่งรวม main `100303a6` แล้ว: API ผ่านทุกขั้น (vitest 6,710 ผ่าน ข้าม 225), Flutter `analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 9,989 ข้าม 15 ([หลักฐานใน PR](https://github.com/NOI56/PostDeeMobile/pull/570#issuecomment-7542628000)); merge เป็น main `d7d9e80e`
- **Deploy:** [`dep-dccfcvutlv9c73cu366g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dccfcvutlv9c73cu366g) commit `d7d9e80e` (Merge PR #570) Live 9 ธ.ค. 13:36:32 น. (06:36:32 UTC) แทน `dep-dcc2e8e7bikc739aggs0` (`75de6fd5`)
- **ตรวจหลัง deploy:** log: "64 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, `PostDee API listening on port 10000`; `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินตอบ 401; `/terms` แสดง "วันที่มีผล 9 ธันวาคม 2026" และ "เวอร์ชัน 1.2", `/terms/en` แสดง "Version 1.2"
- **เว็บไซต์ Staging:** build จาก `d7d9e80e` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` deployment `f3502015`; `main.dart.js` SHA-256 `d17caeb11384acd2…` ตรงกันทั้ง `staging.postdee.link` และ `postdee-web-staging.pages.dev` (หลังรอให้ Pages กระจายไฟล์ราวหนึ่งนาที); `/` และ `main.dart.js` ตอบ `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; `site/copy.js` บรรทัด Business เป็น "700 โพสต์ต่อเดือน" / "700 posts a month"
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองบนเครื่องจริงหรือ build แอป ยังไม่ได้ซื้อบัญชีเพิ่มจริงใน Test Store; ชุดทดสอบฐานข้อมูลจริง (`extraAccountSets.database.test.ts` แก้ตามเพดานใหม่แล้ว) ยังไม่ได้รัน; Production (API และเว็บ `postdee.app`) ยังไม่ได้แตะ ต้องรอเจ้าของอนุมัติ

## API และเว็บ Staging: โพสต์ที่แยกส่งทีละช่องทางในการกดส่งครั้งเดียวแสดงเป็นแถวเดียวในรายการโพสต์ (PR #563) — 8 ธันวาคม 2026

- **ที่มา:** เจ้าของเห็นคลิปที่ตัดให้พอดีแล้วส่งไป TikTok กับ YouTube Shorts ขึ้นเป็นสองแถวใน "โพสต์ล่าสุด" ของหน้าหลัก ทั้งที่กดส่งครั้งเดียว เจ้าของตัดสินใจให้รวมเป็นแถวเดียว ("เริ่มทำเลย")
- **สิ่งที่แก้ (API):** `POST /posts` รับ `sendGroupId` (ไม่บังคับ ตัวอักษรชุดเดียวกับ `clientRequestId` ยาว 1–128) เก็บในคอลัมน์ใหม่ `Post.sendGroupId` (ว่างได้) และส่งกลับในทุกการอ่านโพสต์ ใช้เพื่อแสดงผลอย่างเดียว ไม่นับเป็นส่วนของคำขอโพสต์ จึงไม่เปลี่ยนการโพสต์ การหักเครดิต หรือการนับโควตา ค่าผิดรูปแบบตอบ `400 INVALID_SEND_GROUP_ID` และไม่สร้างโพสต์ มี migration `20261208180000_post_send_group` (เพิ่มคอลัมน์ว่างได้หนึ่งคอลัมน์) ไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** โพสต์แยกตามช่องทางของการส่งครั้งเดียว (ตัดคลิปให้พอดีบางช่องทาง หรือตั้งเวลาแยกช่องทาง) ส่ง `sendGroupId` เดียวกัน รายการโพสต์รวมโพสต์ที่มีกลุ่มเดียวกันและเวลาเดียวกันเป็นแถวเดียว แสดงทุกช่องทางและสถานะรวม (ส่งได้บางช่องทางขึ้น "ส่งบางส่วน") ใช้ใน "โพสต์ล่าสุด" ของหน้าหลัก (อ่าน 15 โพสต์ให้ครบสามแถว; เว็บอ่าน 30 ให้ครบหกแถว) การ์ดโพสต์ถัดไป โพสต์ทั้งหมด (และตารางบนเว็บ) และปฏิทิน (มือถือและเว็บ รวมตัวเลขนับ) แตะแถวรวมแล้วขึ้นแผ่น "เลือกช่องทาง" ก่อนเปิดรายละเอียดโพสต์ของช่องทางนั้น โพสต์เดียวเปิดทันทีเหมือนเดิม ตัวกรองช่องทางยังแสดงโพสต์ของช่องทางนั้น ข้อความใหม่ 2 ข้อความมีครบทุกภาษาของแอป โพสต์ที่ส่งก่อนการแก้นี้ไม่มีกลุ่มและยังแยกแถวเหมือนเดิม (ไม่เดาจากแคปชั่นหรือเวลา)
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48094379183` ที่สั่งเองจบ `startup_failure` ไม่มี job, PR ไม่ได้แก้ `.github/`) รันครบทุกขั้นของ `ci.yml` ในเครื่องบน head `fc1affcf` (มี main `2c69833d`) ผ่านหมด: เทสต์ API 6,705 ข้อ (ข้าม 225), `flutter analyze` ไม่มีปัญหา, เทสต์แอป 9,948 ข้อ (ข้าม 15), Staging CI guard ผ่าน, `npm audit` ผ่านระดับ high และรัน migration ทั้งหมดกับฐานข้อมูลทดสอบชั่วคราวพร้อมชุดเทสต์ฐานข้อมูลของโพสต์ 40 ข้อผ่าน หลักฐานอยู่ในคอมเมนต์ของ PR #563 merge เป็น `75de6fd5` (ไฟล์ตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcc2e8e7bikc739aggs0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcc2e8e7bikc739aggs0) commit `75de6fd5` (Merge PR #563) Live 8 ธ.ค. 22:51:32 น. (15:51:32 UTC) ก่อนหน้าคือ `d73f0e3d` (`dep-dcbsohs9v7es73cet870`, PR #556) ระหว่างสองรุ่นมีโค้ดเฉพาะ PR #563 (PR #557–#562 แก้แต่เอกสาร)
- **ตรวจหลัง deploy:** log: "64 migrations found", "Applying migration `20261208180000_post_send_group`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000", "In-process publish scheduler started (PUBLISH_QUEUE=memory)" ไม่มี log ระดับ warning หรือ error ตั้งแต่เริ่ม deploy `/health` และ `/ready` 200 (`/ready` มี `Cache-Control: no-store`) `GET /posts` ที่ไม่ได้ล็อกอินตอบ 401
- **เว็บไซต์ Staging:** build จาก `75de6fd5` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `ad324dea`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `da007781` (build จาก `d73f0e3d`) `staging.postdee.link` และ `postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `61306583568f1bee` ตรงกับที่ build (เดิม `f1e5d7f23cfd75e0`; ชื่อ `staging.postdee.link` เปลี่ยนตามหลังประมาณหนึ่งนาที) และมี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY` `main.dart.js` ชี้ไป `postdee-api-staging.onrender.com` เท่านั้น
- **ตรวจในเบราว์เซอร์:** หน้าแรก `staging.postdee.link` แสดงหัวข้อและเมนูภาษาเจ็ดภาษา ไม่มี error ใน console เปิด `/#/calendar` แล้วโหลดใหม่ไปจบที่ `/app/` ซึ่งแสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING (ยังไม่ได้ล็อกอิน) ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองบนเครื่องจริงหรือ build แอป ยังไม่ได้ส่งโพสต์แยกช่องทางจริงผ่าน Staging เพื่อดูแถวรวม (ต้องใช้แอปรุ่นใหม่และบัญชีจริง) และยังไม่ได้ล็อกอินบนเว็บดูรายการโพสต์ ไม่แตะ Production, environment, Firebase หรือ Google Play API Production (ต้องรัน migration ด้วย และต้อง deploy API ก่อนแอป) และเว็บ Production (`postdee.app`) ยังเป็นรุ่นเดิมจนกว่าเจ้าของจะอนุมัติ

## API และเว็บ Staging: ตรวจก่อนเปิดใช้จริงกลุ่ม B ข้อ B6–B24 (แจ้งเตือนถูกปิด, วันต่ออายุแพ็กเกจ, ทางไปหน้าแพ็กเกจ, ที่เก็บในมือถือเต็ม, หน้าลิงก์ร้าน, ประกาศภาษาอังกฤษ) (PR #556) — 8 ธันวาคม 2026

- **ที่มา:** รายงานตรวจก่อนเปิดใช้จริงวันที่ 8 ธ.ค. กลุ่ม B ข้อที่เหลือ B6–B24 เจ้าของสั่ง "เริ่มเลย"
- **สิ่งที่แก้ (API):** (B16) PostPeer ไม่รับคีย์ของ PostDee (`401`) ถือเป็นการปฏิเสธแบบเดียวกับเครดิตหมด: โพสต์รอในคิวแทนการล้มเหลว หยุดส่งทาง PostPeer 10 นาที (`PUBLISH_PROVIDER_UNAUTHORIZED`) โพสต์แพ็กเกจเสียเงินที่ส่งทาง PostProxy ยังเดินต่อ ผู้ดูแลได้ push `team_publishing_paused` เมื่อการปฏิเสธทำให้โพสต์ค้าง (เครดิตหรือคีย์: ทันที; `503`/`429`: หลังค้าง 30 นาที; ไม่เกินชั่วโมงละครั้งต่อสาเหตุ) (B19) ลิงก์ไฟล์ที่ส่งให้ผู้ให้บริการโพสต์ของโพสต์ตั้งเวลาใช้ได้ถึงเวลาโพสต์ + 24 ชม. ไม่เกิน 7 วัน (B20) แจ้งเตือนร่าง TikTok บอกว่าร่างรออยู่ใน TikTok (B18) หน้าลิงก์ร้าน: ชื่อตัวพิมพ์ใหญ่พาไปชื่อตัวเล็ก (`301`), ไม่พบร้านได้หน้า 404 แบบมีหน้าตาตามภาษาผู้เปิด, มีแท็กตัวอย่างลิงก์ Open Graph/Twitter (B22) ประกาศสถานะบริการมีหัวข้อและข้อความภาษาอังกฤษเพิ่มได้ (ต้องมีทั้งคู่หรือไม่มีเลย) ฟอร์มแอดมินมีช่องใหม่สองช่อง `GET /support/status` เพิ่ม `titleEn`/`messageEn` มี migration `20261208103000_service_incident_english` (เพิ่มคอลัมน์ว่างได้สองคอลัมน์และ CHECK ทั้งคู่หรือไม่มีเลย) ไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** การ์ดเปิดแจ้งเตือนเมื่อถูกปิด หน้าบัญชีบอกวันต่ออายุ/วันหมด/ชำระเงินไม่ผ่าน การซื้อแบบจ่ายทีหลังแสดงแถว "รอร้านค้ายืนยัน" เครดิตโพสต์หมดหรือแพ็กเกจฟรีตั้งเวลาได้ปุ่ม "ดูแพ็กเกจ" (หน้าตรวจชุดคลิปด้วย) ที่เก็บในมือถือเต็มได้ข้อความชัด หน้าตัดต่อคลิปไม่ให้จอดับระหว่างทำไฟล์ ดูรายละเอียดโพสต์จากปฏิทินและการ์ดโพสต์ถัดไปในหน้าหลัก โพสต์ทั้งหมดแสดงเวลาที่ถูกต้อง หน้าหลักออฟไลน์มีประกาศเดียวพร้อมปุ่ม "ลองใหม่" คู่มือเชื่อม TikTok บอกว่าอาจเห็นชื่อบริษัทพาร์ทเนอร์ แท่งสถิติวันล่าสุดตามวันของมือถือ ประกาศภาษาอังกฤษในภาษาอื่นที่ไม่ใช่ไทย ช่วยเหลือ "ไม่ได้รับ SMS?" เว็บมีลิงก์ Google Play ซ่อนไว้จนกว่าจะใส่ลิงก์ร้านค้า ข้อความใหม่ 25 ข้อความมีครบทุกภาษาของแอป
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48027965663` ของ PR นี้จบ `startup_failure` ไม่มี job, PR ไม่ได้แก้ `.github/`) รันครบทุกขั้นของ `ci.yml` ในเครื่องบน head `05ff5518` (มี main `23e8a88c`) ผ่านหมด: เทสต์ API 6,697 ข้อ (ข้าม 225), `flutter analyze` ไม่มีปัญหา, เทสต์แอป 9,932 ข้อ (ข้าม 15), Staging CI guard 21 ข้อ, `npm audit` ผ่านระดับ high และตรวจหน้าลิงก์ร้านด้วยเบราว์เซอร์จริง 910 ข้อผ่าน หลักฐานอยู่ในคอมเมนต์ของ PR #556 merge เป็น `d73f0e3d` (ไฟล์ตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcbsohs9v7es73cet870`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcbsohs9v7es73cet870) commit `d73f0e3d` (Merge PR #556) Live 8 ธ.ค. 16:24:08 น. (09:24:08 UTC) ก่อนหน้าคือ `00bfac06` (`dep-dcbr9glg1s2s73agcfe0`, PR #553) ระหว่างสองรุ่นมีโค้ดเฉพาะ PR #556 (PR #554–#555 แก้แต่เอกสาร)
- **ตรวจหลัง deploy:** log: "63 migrations found", "Applying migration `20261208103000_service_incident_english`", "All migrations have been successfully applied.", `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000", "In-process publish scheduler started (PUBLISH_QUEUE=memory)" ไม่มี log ระดับ warning หรือ error ตั้งแต่เริ่ม deploy `/health` และ `/ready` 200, `/support/status` 200 (ไม่มีประกาศ) `/p/Cartoon-Test-0311` ตอบ `301` ไป `/p/cartoon-test-0311` (200, มี `og:title` และ `twitter:card`) ร้านที่ไม่มีตอบ 404 หน้า "Store link not found | PostDee" พร้อม `noindex`
- **เว็บไซต์ Staging:** build จาก `d73f0e3d` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `da007781`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `337754e0` (build จาก `00bfac06`) `staging.postdee.link` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `f1e5d7f23cfd75e0` ตรงกับที่ build (เดิม `35bb80a6205b6964`) และมี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`
- **ตรวจในเบราว์เซอร์:** หน้าแรก `staging.postdee.link` มีลิงก์ Google Play 3 จุด ซ่อนอยู่ทั้งหมด (`PLAY_STORE_URL` ยังว่าง) เปิด `/app/` แสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองบนเครื่องจริงหรือ build แอป (`MainActivity.kt` และ `ClipPicker.kt` ยังต้อง build APK เพื่อยืนยันว่าคอมไพล์ผ่าน) ยังไม่ได้สร้างประกาศภาษาอังกฤษจริงในหน้าแอดมิน Staging ยังไม่ได้ทดสอบโพสต์ตั้งเวลาล่วงหน้าหลายวันกับบัญชีจริง (B19 รอเจ้าของ) หน้า 404 ของลิงก์ร้านยังไม่อยู่ในชุดตรวจเบราว์เซอร์ คำแปลยังไม่ได้ให้เจ้าของภาษาตรวจ ไม่แตะ Production, environment, Firebase หรือ Google Play API Production (ต้องรัน migration ด้วย) และเว็บ Production (`postdee.app`) ยังเป็นรุ่นเดิมจนกว่าเจ้าของจะอนุมัติ

## API และเว็บ Staging: ตรวจก่อนเปิดใช้จริงกลุ่ม C (ความเรียบร้อย ให้ดูเป็นมืออาชีพ, C1–C22) (PR #553) — 8 ธันวาคม 2026

- **ที่มา:** รายงานตรวจก่อนเปิดใช้จริงวันที่ 8 ธ.ค. กลุ่ม C ข้อ C1–C22 เจ้าของสั่ง "เริ่มทำเลย" และเลือกชื่อฟีเจอร์ "ลิงก์ร้าน" (ไทย) / "Store link" (ภาษาอื่น)
- **สิ่งที่แก้ (API):** (C19) `GET /` และ `HEAD /` บนโดเมนลิงก์สั้นตอบ `301` ไป `https://postdee.app/` (`Cache-Control: public, max-age=3600`) แทนหน้าเก่าภาษาไทยอย่างเดียว หน้ากฎหมายมีหัวที่ชื่อ "PostDee" ลิงก์ไป postdee.app และลิงก์ "กลับไปหน้าแรกของ PostDee" ท้ายหน้า ท้ายหน้าลิงก์ร้าน "สร้างลิงก์ร้านด้วย PostDee" (เจ็ดภาษา) กดไป postdee.app ได้ (C1) ข้อความบนเซิร์ฟเวอร์ใช้ "ลิงก์ร้าน" / "Store link" (หน้าขอลบบัญชี หน้าลิงก์ร้าน ข้อความ `LINK_IN_BIO_UNAVAILABLE` หน้าแอดมิน) นโยบายและข้อกำหนดเปลี่ยนแค่ชื่อฟีเจอร์ ยังเป็นฉบับ 1.1 (C22) ความรู้ของผู้ช่วยแชท (ยังปิดอยู่) บอกว่าแพ็กเกจเป็นรายเดือนอย่างเดียว มี Threads และไม่ขายเครดิตเพิ่ม ไม่มี migration ไม่มี environment variable ใหม่ Staging ไม่มีโดเมนลิงก์สั้น จึงไม่เห็นการพาไป postdee.app บน Staging
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** ชื่อ "ลิงก์ร้าน" ทุกที่ เลิกต่อประโยคไทยด้วย " · " เอาไอคอนเกินออก กล่องยืนยันหน้าตาเดียวกัน (ปุ่มลบสีแดง) แจ้งเตือนแยกสีสำเร็จ/ต้องดู/ไม่สำเร็จ หน้าบัญชีแสดงเลขเวอร์ชัน ไม่โชว์รหัสโพสต์ดิบ โพสต์ที่ส่งได้บางช่องทางขึ้นเครื่องหมายเตือนสีเหลือง หน้าผลตั้งเวลาบอกเวลาที่จะโพสต์ หน้าแพ็กเกจบอก "อัปเกรดเป็น"/"เปลี่ยนเป็น" และเวลาที่มีผล ชุดบัญชีเพิ่มมี Threads เมนูกฎหมายญี่ปุ่นขึ้นเฉพาะภาษาญี่ปุ่นหรือเบอร์ +81 ลูกค้าใหม่เห็นปุ่มเชื่อมช่องทางเป็นปุ่มหลัก เว็บแสดงเครื่องหมายโหลดแทนจอขาว ลบหน้าจอเก่าที่ไม่มีใครใช้ ข้อความใหม่ 31 ข้อความมีครบทุกภาษาของแอป
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `48011936646` ของ PR นี้จบ `startup_failure` ไม่มี job, PR ไม่ได้แก้ `.github/`) รันครบทุกขั้นของ `ci.yml` ในเครื่องบน head `5271e78a` (มี main `0c92d82c`) ผ่านหมด: เทสต์ API 6,637 ข้อ (ข้าม 224), `flutter analyze` ไม่มีปัญหา, เทสต์แอป 9,838 ข้อ (ข้าม 15), Staging CI guard 21 ข้อ, `npm audit` ผ่านระดับ high และตรวจหน้าลิงก์ร้านด้วยเบราว์เซอร์จริง 910 ข้อผ่าน head แรก `a876a9c0` ตกเทสต์แอป 11 ข้อที่ยังจำข้อความหรือกล่องยืนยันแบบเก่า แก้แล้วรันใหม่ทั้งหมด หลักฐานอยู่ในคอมเมนต์ของ PR #553 merge เป็น `00bfac06` (โค้ดตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcbr9glg1s2s73agcfe0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcbr9glg1s2s73agcfe0) commit `00bfac06` (Merge PR #553) Live 8 ธ.ค. 14:43:33 น. (07:43:33 UTC) ก่อนหน้าคือ `9d455921` (`dep-dcbh4v3m8hqs739jj5ug`, PR #547) ระหว่างสองรุ่นมีโค้ดเฉพาะ PR #553 (PR #548–#552 แก้แต่เอกสาร)
- **ตรวจหลัง deploy:** `/ready` 200, `/privacy` มีลิงก์ "PostDee" และ "กลับไปหน้าแรกของ PostDee" ไป `https://postdee.app/`, log: "62 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000", "In-process publish scheduler started (PUBLISH_QUEUE=memory)" ไม่มี log ระดับ warning หรือ error ตั้งแต่เริ่ม deploy
- **เว็บไซต์ Staging:** build จาก `00bfac06` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `337754e0`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `8c59f90e` (build จาก `9d455921`) `staging.postdee.link` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `35bb80a6205b6964` ตรงกับที่ build (เดิม `06de6d1a5643742c`) และมี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`
- **ตรวจในเบราว์เซอร์:** หน้าแรก `staging.postdee.link` ใช้คำว่า "ลิงก์ร้าน" ในรูปตัวอย่างแอป เปิด `/app/` แสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING เครื่องหมายโหลดหายไปเมื่อแอปขึ้น (เห็นจางอยู่ช่วงสั้นก่อนแอปขึ้นเต็ม) เปิด `/#/calendar` แล้วไปจบที่ `/app/` ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองบนเครื่องจริงหรือ build แอป ยังไม่ได้ดูหน้าที่ต้องล็อกอิน (หน้าบัญชี เลขเวอร์ชันบนเว็บ แจ้งเตือน หน้าแพ็กเกจ) บน Staging จริง การพาจาก `postdee.link` ไป `postdee.app` จะเห็นได้บน Production เท่านั้น คำแปลยังไม่ได้ให้เจ้าของภาษาตรวจ ไม่แตะ Production, environment, Firebase หรือ Google Play API Production และเว็บ Production (`postdee.app`) ยังเป็นรุ่นเดิมจนกว่าเจ้าของจะอนุมัติ

## API และเว็บ Staging: ตรวจก่อนเปิดใช้จริงกลุ่ม B (สถานะโพสต์อัปเดตเอง, โพสต์ของแพ็กเกจฟรีไม่ค้างหรือถูกตัดสินผิด, บันทึกร่างเมื่อแอปไปอยู่เบื้องหลัง, ยืนยันตัวตนก่อนลบบัญชี) (PR #547) — 8 ธันวาคม 2026

- **ที่มา:** รายงานตรวจก่อนเปิดใช้จริงวันที่ 8 ธ.ค. กลุ่ม B ข้อ B1–B5 เจ้าของสั่ง "เริ่มแก้ B1–B5" และให้รวมงานแล้วส่ง Google Play ครั้งเดียว
- **สิ่งที่แก้ (API):** (B3) โพสต์ของแพ็กเกจฟรีที่ส่งผ่าน PostPeer บันทึกเลขโพสต์ของ PostPeer ก่อนรอผล ถ้ารอครบประมาณ 2 นาทีแล้วยังไม่จบ ช่องทางนั้นและโพสต์ค้างเป็น `PUBLISHING` แล้วระบบเช็กผลเบื้องหลังด้วยการอ่านอย่างเดียว (นาทีละครั้งใน 15 นาทีแรก ทุก 5 นาทีจนครบ 2 ชั่วโมง แล้วทุก 10 นาที) ครบ 24 ชั่วโมงยังไม่รู้ผลจะจบเป็น "ยังยืนยันผลไม่ได้" และไม่คืนเครดิต (B2) โพสต์ฟรีที่ค้าง `PUBLISHING` เกิน 15 นาทีหลังเริ่มส่ง เช่นเพราะเซิร์ฟเวอร์รีสตาร์ท จะถูกปิดงานตอนเริ่มระบบและในรอบเดียวกัน ช่องทางที่ไม่มีเลขโพสต์เป็น "ยังยืนยันผลไม่ได้" (ไม่คืนเครดิต) โพสต์ที่ค้างตั้งแต่ 24 ชั่วโมงขึ้นไปจบเงียบโดยไม่ส่งแจ้งเตือน PostPeer ตอบ `502`/`504` ตอนสร้างโพสต์ถือว่ายังไม่รู้ผลแทนที่จะเป็นไม่สำเร็จ แจ้งเตือนของโพสต์ที่ยังยืนยันผลไม่ได้มีหัวข้อ "ยังยืนยันผลโพสต์ไม่ได้" และบอกให้เช็กในแอปช่องทางนั้นก่อนโพสต์ใหม่ ครบเจ็ดภาษา ไม่มี migration ไม่มี environment variable ใหม่ PostProxy และ BullMQ ไม่เปลี่ยน
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** (B1) เมื่อแจ้งเตือนผลโพสต์เข้า หน้าแรก โพสต์ทั้งหมด ปฏิทิน และรายละเอียดโพสต์อ่านข้อมูลใหม่เอง และหน้าแรกกับโพสต์ทั้งหมดเช็กอีกครั้งหลังเวลาตั้งโพสต์ไม่นาน (B4) หน้าสร้างโพสต์บันทึกร่างเมื่อแอปไปอยู่เบื้องหลัง "ออกโดยไม่บันทึก" ลบร่างที่เกิดจากการบันทึกนี้อย่างเดียว (B5) สมาชิก Google หรืออีเมลที่ล็อกอินนานกว่า 3 นาทีต้องเลือกบัญชี Google เดิมหรือใส่รหัสผ่านอีกครั้งก่อนลบบัญชี ทั้งในแอปและบนเว็บ ข้อผิดพลาดตอนลบแสดงเป็นการ์ดที่ไม่หายเอง ข้อความใหม่ 13 ข้อความมีครบทุกภาษาของแอป
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run `47907650879` ของ PR นี้จบ `startup_failure` ไม่มี job, branch อื่นเหมือนกัน, PR ไม่ได้แก้ `.github/`) รันครบทุกขั้นของ `ci.yml` ในเครื่องบน head `b615c8b0` (มี main `4945132a`) ผ่านหมด: เทสต์ API 6,636 ข้อ (ข้าม 224), `flutter analyze` ไม่มีปัญหา, เทสต์แอป 9,819 ข้อ (ข้าม 15), Staging CI guard 21 ข้อ, `npm audit` ผ่านระดับ high head ก่อนหน้า `49b13768` ตกเทสต์ API หนึ่งข้อ (ชื่อ operation ใหม่ของ Sentry ไม่อยู่ในรายการ) แก้แล้วรันใหม่ทั้งหมด หลักฐานอยู่ในคอมเมนต์ของ PR #547 merge เป็น `9d455921` (โค้ดตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcbh4v3m8hqs739jj5ug`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcbh4v3m8hqs739jj5ug) commit `9d455921` (Merge PR #547) Live 8 ธ.ค. 03:11:07 น. (7 ธ.ค. 20:11:07 UTC) ก่อนหน้าคือ `fdfb9b71` (`dep-dcbflmgn74is73bss740`, PR #542) ระหว่างสองรุ่นมีโค้ดเฉพาะ PR #547 (PR #543–#546 แก้แต่เอกสาร)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`) จึงไม่มีโพสต์ค้างที่ต้องให้คนตรวจ, `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log: "62 migrations found", "No pending migrations to apply.", `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000", "In-process publish scheduler started (PUBLISH_QUEUE=memory)" ไม่มี log ระดับ warning หรือ error ตั้งแต่เริ่ม deploy
- **เว็บไซต์ Staging:** build จาก `9d455921` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `8c59f90e`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `0db45894` (build จาก `fdfb9b71`) `staging.postdee.link` และ `postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `06de6d1a5643742c` ตรงกับที่ build (เดิม `989723b4f4bb8f2a`) ทั้ง `/` และ `main.dart.js` มี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
- **ตรวจในเบราว์เซอร์:** หน้าแรก `staging.postdee.link` แสดงหัวข้อ ภาษาเจ็ดภาษา และปุ่มเข้าสู่ระบบ เปิด `/#/calendar` แล้วโหลดใหม่ไปจบที่ `/app/` ซึ่งแสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING (ยังไม่ได้ล็อกอิน) ไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองบนเครื่องจริง (การยืนยันตัวตนด้วย Google และรหัสผ่านก่อนลบบัญชี หน้าจออัปเดตเองหลังโพสต์ตั้งเวลาจริง ร่างที่รอดเมื่อแอปถูกปิด) ยังไม่ได้โพสต์จริงด้วยบัญชีแพ็กเกจฟรีที่ใช้เวลาเกิน 2 นาที (ทดสอบด้วย mock เท่านั้น) ยังไม่ได้ build แอปหรือติดตั้งบนเครื่อง ไม่แตะ Production, environment, Firebase หรือ Google Play API Production และเว็บ Production (`postdee.app`) ยังเป็นรุ่นเดิมจนกว่าเจ้าของจะอนุมัติ

## API และเว็บ Staging: ตรวจก่อนเปิดใช้จริงกลุ่ม A (เว็บแพ็กเกจฟรี, ข้อกำหนดและนโยบาย 1.1, ช่วงผ่อนผันการต่ออายุของ Google Play, ข้อความในแอป) (PR #542) — 8 ธันวาคม 2026

- **ที่มา:** รายงานตรวจก่อนเปิดใช้จริงวันที่ 8 ธ.ค. (`output/launch-audit-2026-12-08/README.md`) กลุ่ม A ข้อ 1–7 เจ้าของสั่ง "เริ่มแก้เลย"
- **สิ่งที่แก้ (API):** (1) เมื่อ RevenueCat ส่ง `BILLING_ISSUE` ที่มี `grace_period_expiration_at_ms` อยู่ในอนาคต สิทธิ์แพ็กเกจของสมาชิกอยู่ต่อจนจบช่วงผ่อนผัน แทนที่จะหลุดเป็นแพ็กเกจฟรีตอนรอบบิลจบ ถ้าอ่านสถานะล่าสุดจาก RevenueCat ได้จะใช้สถานะนั้น ถ้าไม่ได้จะยืดวันหมดอายุที่เก็บไว้ได้อย่างเดียว (`onlyExtendStoredPeriod`) เฉพาะเมื่อแพ็กเกจยัง ACTIVE เป็นแพ็กเกจเดิม การสมัครเดิม และวันหมดอายุเดิมอยู่ก่อนวันจบช่วงผ่อนผัน ไม่ลดสิทธิ์และไม่เปลี่ยนแพ็กเกจ (2) หน้า `/terms` และ `/privacy` เป็นฉบับ 1.1 มีผลวันที่ 8 ธันวาคม 2026: ที่อยู่ติดต่อเหลือที่เดียว ลบบัญชีได้ที่ `postdee.link/account-deletion` ภาษาง่ายขึ้น ข้อมูลตรงกับปัจจุบัน (Business, Threads, ภาษาญี่ปุ่น) และมีบันทึกการเปลี่ยนแปลง (3) หน้า `/account-deletion` ปรับข้อความ ไม่มี route, field หรือ error code ใหม่ ไม่มี migration และไม่มี environment variable ใหม่
- **สิ่งที่แก้ (แอปและเว็บ ยังไม่อยู่ใน build ร้านค้าใด):** หน้าแรกของเว็บบอกแพ็กเกจฟรีตรงกับของจริง ("ฟรี 5 โพสต์ + 5 แคปชั่น AI ใช้ได้ 30 วันหลังยืนยันเบอร์", TikTok และ YouTube Shorts, ยังไม่มีการตั้งเวลา) ครบเจ็ดภาษา ข้อความ "เติมเครดิต" ในแอปเปลี่ยนเป็นทางเลือกที่มีจริง (ใช้โหมดมาตรฐาน อัปเกรดแพ็กเกจ หรือรอรอบเดือนถัดไป) ข้อความที่เคยหลุดเป็นภาษาอังกฤษในภาษาเวียดนาม ฟิลิปปินส์ ญี่ปุ่น สเปน และโปรตุเกสมีคำแปลครบ (มีเทสต์กันหลุดใหม่) ปุ่มรูปโปรไฟล์ในหน้าแก้โปรไฟล์ที่กดแล้วไม่เกิดอะไรถูกเอาออก และเลขเวอร์ชันแอปเป็น `1.0.0` แอปจะได้ทั้งหมดนี้กับ build ร้านค้ารุ่นถัดจาก 2016
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (ทุก branch จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) รันครบทุกขั้นของ `ci.yml` ในเครื่องบน head `11bec2c9` (มี main `01a6d8de`) ผ่านหมด: เทสต์ API 6,577 ข้อ (ข้าม 224), `flutter analyze` ไม่มีปัญหา, เทสต์แอป 9,747 ข้อ (ข้าม 15), Staging CI guard 21 ข้อ, `npm audit` ผ่านระดับ high หลักฐานอยู่ในคอมเมนต์ของ PR #542 merge เป็น `fdfb9b71` (โค้ดตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcbflmgn74is73bss740`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcbflmgn74is73bss740) commit `fdfb9b71` (Merge PR #542) Live 8 ธ.ค. 01:30:11 น. (7 ธ.ค. 18:30:11 UTC) ก่อนหน้าคือ `1cc1730a` (`dep-dcb7iih7lnhs73dsi5ig`, PR #529) โค้ด API ระหว่างสองรุ่นต่างกันเฉพาะ PR #542 (PR #511, #533, #537–#541 ที่อยู่ระหว่างทางแก้แต่แอปและเอกสาร)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, หน้า `/terms`, `/privacy` และ `/account-deletion` ได้ 200 และ `/terms` กับ `/privacy` แสดงวันที่ "8 ธันวาคม 2026" กับลิงก์ `postdee.link/account-deletion`, log: "62 migrations found", "No pending migrations to apply.", "PostDee API listening on port 10000" ไม่มี log ระดับ warning หรือ error ตั้งแต่เริ่ม deploy
- **เว็บไซต์ Staging:** build จาก `fdfb9b71` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `0db45894`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `9d99e0f0` ที่ build จาก `a7792f1b` `staging.postdee.link`, `postdee-web-staging.pages.dev` และ `0db45894.postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `989723b4f4bb8f2a` ตรงกับที่ build (เดิม `ae04660e968ca9e7`) หน้าแรกมี `x-robots-tag: noindex, nofollow`, `cache-control: no-cache`, `x-frame-options: DENY`, `x-content-type-options: nosniff` และ `referrer-policy: strict-origin-when-cross-origin`
- **ตรวจในเบราว์เซอร์:** หน้าแรก `staging.postdee.link` ส่วนแพ็กเกจแสดง Basic "ฟรี 5 โพสต์ + 5 แคปชั่น AI ใช้ได้ 30 วันหลังยืนยันเบอร์", "TikTok และ YouTube Shorts", "ยังไม่มีการตั้งเวลา" และ Starter "เพิ่ม Instagram Reels, Facebook Reels, Threads และสถิติโพสต์" คำถาม "ใช้ฟรีได้จริงไหม" ตอบเรื่อง 5 โพสต์ + 5 แคปชั่น AI รับได้ครั้งเดียวต่อเบอร์ `/app/` แสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING ทั้งสองหน้าไม่มี error ใน console
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่เคยมีเหตุการณ์ช่วงผ่อนผันจริงจาก Google Play มาที่ Staging (ทดสอบด้วยเทสต์อัตโนมัติเท่านั้น) และยังไม่มีเวลาเผื่อสำหรับการต่ออายุที่มาช้ากว่ารอบบิลไม่กี่นาที ข้อกำหนดและนโยบายฉบับ 1.1 ยังไม่ผ่านทนาย คำแปลภาษาอื่นยังไม่ผ่านเจ้าของภาษา ยังไม่ได้ build แอปหรือติดตั้งบนเครื่อง ไม่แตะ Production, environment, Firebase หรือ Google Play เว็บ Production (`postdee.app`) และ API Production ยังเป็นข้อความเดิมจนกว่าเจ้าของจะอนุมัติ

## API Staging: เลือกระดับแจ้งเตือนความจุเข้ามือถือทีมงานได้ และสติกเกอร์/รูปในแชตไม่เป็นกล่องเปล่าในแอปรุ่นเก่า (PR #529) — 7 ธันวาคม 2026

- **ที่มา:** ผลข้างเคียงสองจุดของการ deploy Production `e725e2ea` เมื่อ 5 ธ.ค. เจ้าของสั่ง "เริ่มไล่แก้ไขเลย" เมื่อ 7 ธ.ค. (1) แจ้งเตือนความจุ (`team_capacity_alert`) เด้งเข้ามือถือเจ้าของระบบและผู้ดูแลทุกระดับ ปิดหรือลดไม่ได้ (2) สมาชิกที่ส่งสติกเกอร์หรือรูปจากแอปรุ่นใหม่หรือเว็บ แล้วเปิดแชตเดียวกันในแอปรุ่นก่อน PR #470 (Play build ถึง 2014) เห็นเป็นกล่องข้อความเปล่า
- **สิ่งที่แก้ (API):** หน้าแอดมิน "ความจุและการขาย" มีหัวข้อ "แจ้งเตือนเข้ามือถือทีมงาน" ให้เจ้าของระบบเลือก แจ้งทุกระดับ / แจ้งเฉพาะระดับ มีปัญหา / ไม่แจ้งเข้ามือถือ ผ่าน `POST /admin/api/capacity/alert-push` (`{ mode }` เป็น `ALL`, `PROBLEM_ONLY` หรือ `OFF`) ส่วน `POST /admin/api/capacity/report` มี `alertPush` เพิ่ม ตัวตรวจความจุอ่านค่านี้รอบละครั้ง ถ้าอ่านไม่ได้จะไม่ส่งอะไรในรอบนั้น เปลี่ยนเฉพาะการเด้งเข้ามือถือ หน้าความจุและหน้าสุขภาพระบบยังแสดงทุกระดับ การเปลี่ยนค่าลงประวัติด้วยชนิดเดิม `CAPACITY_SETTINGS_SAVE` ค่าเก็บเป็นแถวที่สอง (`alertPush`) ของตาราง `AdminCapacitySetting` ไม่ใช่ key ในแถว `global` เพราะโค้ดรุ่นก่อนตรวจแถว `global` แบบเข้ม ถ้า rollback แล้วเจอ key แปลกจะอ่านเป็นค่าเริ่มต้น (เปิดขายทุกแพ็กเกจ) ส่วนแชตช่วยเหลือ ฝั่งสมาชิก (`GET /support/chat` และสอง route ที่ส่งข้อความ) ใส่อีโมจิแทนใน `body` ของข้อความสติกเกอร์และรูป (เช่น 🙏, 📷) แอปที่อ่าน `kind` ไม่แสดงข้อความนี้ ค่าที่เก็บในฐานข้อมูลยังว่างเหมือนเดิม และหน้าแอดมินยังได้ค่าว่าง
- **สิ่งที่แก้ (แอป ยังไม่อยู่ใน build ใด):** แตะแจ้งเตือน `team_capacity_alert` จากแถบแจ้งเตือนหรือรายการในแอป แล้วเปิดหน้าแอดมิน (`<API base URL>/admin`) ในเบราว์เซอร์ของเครื่อง ไม่มีข้อความใหม่ จะไปกับ build ร้านค้ารุ่นถัดจาก 2015
- **แก้ข้อมูลที่บันทึกผิด:** หน้าแอดมินส่งได้แต่ข้อความ ไม่มีปุ่มส่งสติกเกอร์หรือรูป (บันทึกวันที่ 5 ธ.ค. ใน `docs/PRODUCTION.md` เคยเขียนผิด แก้แล้วใน PR เดียวกัน) มีแต่สมาชิกที่ส่งสติกเกอร์และรูป จึงไม่ต้องมีคำเตือนฝั่งแอดมิน
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47705958838](https://github.com/NOI56/PostDeeMobile/actions/runs/47705958838) จบ `startup_failure` ไม่มี job เหมือน run ของ branch อื่นในวันเดียวกัน และ PR ไม่ได้แก้ `.github/`) รันครบ 19 ขั้นของ `ci.yml` ในเครื่องบน head `f82fe840` (มี main `76a5abd2`) ผ่านครบในรอบเดียว: เทสต์ API 6,548 ข้อ (ข้าม 224), `flutter analyze` ไม่มีปัญหา, เทสต์แอป 9,738 ข้อ (ข้าม 15), `npm audit` ผ่านระดับ high (มี 1 รายการระดับ low) ระหว่างทดสอบ `main` ขยับ 5 ครั้ง (PR #531, #530 กับ #532, #535, #534, #536) รวมเข้า branch แล้วรันครบ 19 ขั้นใหม่ทุกครั้ง มีหนึ่งรอบ (head `94983ca2`) ที่เทสต์แอปตก 1 ข้อใน `tiktok_video_preparer_test.dart` ("a render whose progress stops is stopped and the next step runs") ขณะแชตอื่นรันเทสต์แอปอีกสองชุดบนเครื่องเดียวกัน งานนี้ไม่ได้แตะโค้ดส่วนนั้น ไฟล์นั้นรันเดี่ยวผ่าน 96/96 สามครั้ง และทั้งชุดผ่านในสองรอบถัดมา ชุดทดสอบฐานข้อมูลแบบ opt-in (`capacity.database.test.ts`, `capacityAlertSource.database.test.ts`) บน PostgreSQL 18 ชั่วคราวในเครื่อง (`127.0.0.1:55491`) ผ่าน 6 ข้อ และก่อนมี migration เทสต์แถวใหม่ตกด้วยรหัส 23514 ตามที่ควรเป็น หลักฐานอยู่ในคอมเมนต์ของ PR #529 merge ด้วย `--match-head-commit` เป็น `1cc1730a` (โค้ดตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Migration:** `20261207110000_admin_capacity_alert_push_row` ขยายเงื่อนไข id ของตาราง `AdminCapacitySetting` ให้รับ `global` และ `alertPush` ไม่เปลี่ยนข้อมูล โค้ดรุ่นก่อนใช้ต่อได้เพราะอ่านเขียนเฉพาะ `global` เดิมชื่อ `20261207100000_...` แต่เลขเวลาซ้ำกับ `20261207100000_free_welcome_grant` ของ PR #534 ที่เข้า `main` ก่อน จึงเลื่อนให้เรียงหลังทุกรายการบน `main` (SQL เหมือนเดิม และยังไม่เคยรันบนฐานข้อมูลที่ใช้ร่วมกัน)
- **Deploy:** [`dep-dcb7iih7lnhs73dsi5ig`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcb7iih7lnhs73dsi5ig) commit `1cc1730a` (Merge PR #529) Live 7 ธ.ค. 16:17:29 น. (09:17:29 UTC) ก่อนหน้าคือ `6d552c67` (`dep-dcb71de8bjmc73ceabog`, PR #534) โค้ด API ระหว่างสองรุ่นต่างกันที่ PR #529 และ PR #536 (แก้เฉพาะเทสต์)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, `POST /admin/api/capacity/alert-push` ที่ไม่ได้ล็อกอินได้ 401, ไฟล์ `/admin/assets/admin-capacity.js` ที่ Staging ส่งมามีตัวเลือกใหม่แล้ว, log: "62 migrations found", "Applying migration `20261207110000_admin_capacity_alert_push_row`", "All migrations have been successfully applied." ตามด้วย `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000" และ "In-process publish scheduler started" ไม่มี log ระดับ warning หรือ error
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้เปิดหน้าแอดมินของ Staging แบบล็อกอิน (ต้องใช้บัญชีเจ้าของระบบ) จึงยังไม่ได้ลองบันทึกตัวเลือกและดูบรรทัดประวัติบนระบบจริง ยังไม่ได้ส่งแจ้งเตือนความจุจริงเข้ามือถือหรือแตะบนเครื่องจริง ยังไม่ได้เปิดแชตที่มีสติกเกอร์ด้วยแอปรุ่นเก่าจริง ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play Production ยังไม่มีตัวเลือกนี้และแอปถึง build 2014 ยังเห็นกล่องเปล่า จนกว่าเจ้าของจะอนุมัติ deploy Production (migration จะรันใน `preDeployCommand` ก่อนเริ่ม API)

## API Staging: แพ็กเกจฟรีได้ 5 โพสต์ + 5 แคปชั่น AI ครั้งเดียว ใช้ได้ 30 วันหลังยืนยันเบอร์ (PR #534) — 7 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่งเมื่อ 7 ธ.ค. ให้เพิ่มเครดิตโพสต์เป็น 5 และเครดิตแคปชั่น AI เป็น 5 แต่ไม่ให้เติมใหม่ทุกเดือน ให้ได้ครั้งเดียวต่อการยืนยันเบอร์ เจ้าของเลือก: ใช้ได้ 30 วัน, หนึ่งเบอร์รับได้ครั้งเดียวแม้ลบบัญชีแล้วสมัครใหม่, สมาชิกฟรีเดิมได้ด้วยโดยนับจากวันอัปเดต
- **สิ่งที่แก้:** ตาราง `FreeWelcomeGrant` ใหม่ (migration `20261207100000_free_welcome_grant` เพิ่มอย่างเดียว) เก็บเบอร์เป็นรหัสทางเดียวที่มีกุญแจลับ ไม่เก็บตัวเบอร์ แถวยังอยู่หลังลบบัญชี (`userId` เป็น null) Basic นับโพสต์เฉพาะในช่วง 30 วันของสิทธิ์ และใช้แคปชั่น AI จากเครดิตต้อนรับ (Standard 1, Smart 2) `GET /billing/subscription` และ `GET /captions/quota` มี `freeWelcome` คำตอบปฏิเสธของ `POST /posts` และ `generate-from-clip` มี `freeWelcomeStatus` ไม่มี environment variable ใหม่ แอป ข้อกำหนดการใช้บริการ และนโยบายความเป็นส่วนตัว (ไทย + อังกฤษ) แก้ใน PR เดียวกัน
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47766307222](https://github.com/NOI56/PostDeeMobile/actions/runs/47766307222) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) รันครบ 19 ขั้นของ `ci.yml` ในเครื่องบน head `94e42d2f` (มี main `f802e331`) ผ่านหมด: เทสต์ API 6,516 ข้อ (ข้าม 223) และ Flutter 9,728 ข้อ (ข้าม 15) หลักฐานอยู่ในคอมเมนต์ของ PR #534 merge ด้วย `--match-head-commit` เป็น `6d552c67` (โค้ดตรงกับ head ที่ทดสอบ) ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcb71de8bjmc73ceabog`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcb71de8bjmc73ceabog) commit `6d552c67` (Merge PR #534) Live 7 ธ.ค. 15:40:51 น. (08:40:51 UTC) ก่อนหน้าคือ `ad4e270f` (`dep-dcb4is0jo6nc73dddic0`) โค้ด API ระหว่างสองรุ่นต่างกันเฉพาะ PR #534 (PR #532 และ #535 ที่อยู่ระหว่างทางแก้แต่แอปและเอกสาร)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` และ `GET /billing/subscription` ที่ไม่ได้ล็อกอินได้ 401, log: migration 61 รายการ ใช้ `20261207100000_free_welcome_grant` สำเร็จ ขึ้น `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000" และ "In-process publish scheduler started" ไม่มี error, `Proxy chain shape` มี `resolved` 2 ตรงกับ `cf-connecting-ip` 2, หน้า `/terms` และ `/privacy` ของ Staging แสดงข้อความเครดิตฟรีต้อนรับแล้ว
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองกับบัญชีที่ยืนยันเบอร์จริงบนเครื่อง (รับสิทธิ์, โพสต์ครบ 5, แคปชั่น AI, ลบบัญชีแล้วสมัครใหม่ด้วยเบอร์เดิม) ยังไม่ได้ build แอปหรือติดตั้ง APK ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play Production ยังเป็นแพ็กเกจฟรีแบบ 3 โพสต์ต่อเดือน

## API Staging: จำนวนแคปชั่น AI พร้อมกันขยายได้ถึง 64 ตามหน่วยความจำของเครื่อง (PR #530) — 7 ธันวาคม 2026

- **ที่มา:** เจ้าของต้องการให้แค่อัปเกรดเครื่อง API บน Render แล้วจำนวนแคปชั่น AI ที่ทำพร้อมกันได้เพิ่มเอง โดยไม่ต้องแก้โค้ด ระบบคำนวณจากหน่วยความจำอยู่แล้วตั้งแต่ 28 พ.ย. แต่ติดเพดาน 16 ทำให้เครื่อง 2 GB กับ 4 GB ได้ 16 เท่ากัน ตรวจโควตา Gemini ใน Google AI Studio ด้วยกันกับเจ้าของแล้ว (โปรเจกต์ที่มีคีย์ของ PostDee อยู่ Tier 1, ทุกรุ่นได้ 4,000 ครั้ง และ 4 M input token ต่อนาที, ช่วงพีค 28 วันใช้ 5–9 ครั้ง และ 34K–42K token ต่อนาที) เจ้าของตอบคำถาม "ให้ผมยกเพดานจาก 16 เป็น 64 แล้วขึ้น Staging เลยไหมครับ?" ว่า "ยกเป็น 64 เลย"
- **สิ่งที่แก้ (API อย่างเดียว):** `captionSlotsMax` เป็น 64 และ `AI_CAPTION_MAX_CONCURRENT` รับ 1–64 เครื่อง 512 MB ได้ 3 เท่าเดิม, 2 GB ได้ 22, 4 GB ได้ 48, ประมาณ 5.4 GB ขึ้นไปได้ 64 ไม่เปลี่ยนคำตอบของ API ไม่มี migration และไม่ได้ตั้ง environment variable
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47710362159](https://github.com/NOI56/PostDeeMobile/actions/runs/47710362159) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) รันทุกขั้นของ Backend API ในเครื่องบน head `5deb1515` (มี main `f8f86f68`) ผ่านครบ เทสต์ 6,469 ข้อ (ข้าม 223) "Flutter Mobile" ข้ามตามที่ออกแบบ หลักฐานอยู่ในคอมเมนต์ของ PR #530 merge ด้วย `--match-head-commit` เป็น `ad4e270f` ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcb4is0jo6nc73dddic0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcb4is0jo6nc73dddic0) commit `ad4e270f` (Merge PR #530) Live 7 ธ.ค. 12:53:14 น. (05:53:14 UTC) ก่อนหน้าคือ `cd5d0c70` (`dep-dcaio1dg1s2s73b930eg`) โค้ด API ระหว่างสองรุ่นต่างกันเฉพาะ PR #530 (PR อื่นที่อยู่ระหว่างทางแก้แต่แอปหรือเอกสาร)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log: migration 60 รายการ ไม่มีรายการค้าง และขึ้น `AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}` คือเครื่อง Staging 512 MB ยังได้ 3 ตามที่ควร
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่เคยรันบนเครื่องที่ใหญ่กว่า 512 MB จึงยังไม่เห็นตัวเลข 22 หรือ 48 จริง และยังไม่เคยวัดว่าแคปชั่น 48 งานพร้อมกันใช้หน่วยความจำตามที่คาด (80 MB ต่องาน) ยืนยันไม่ได้ 100% ว่าคีย์ที่ Production ใช้อยู่ในโปรเจกต์ Gemini ที่ตรวจโควตา (ไม่ได้เปิดค่าลับใน Render) ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play (ภายหลังในวันเดียวกัน Production อัปเดตเป็น main `0ddd740f` ซึ่งรวม PR #530 แล้ว และยังได้ 3 งานพร้อมกันบนเครื่อง 512 MB ดู `docs/PRODUCTION.md`)

## API Staging: log บอกว่าระบบเชื่อมต่อตอบอะไรตอนเชื่อมช่องทางไม่สำเร็จ (PR #524) — 6 ธันวาคม 2026

- **ที่มา:** เจ้าของแจ้งว่าลูกค้าที่บัญชี Google ยังไม่มีช่อง YouTube กดเชื่อม YouTube แล้วไม่มีอะไรเกิดขึ้น แอปเตือนให้สร้างช่องแล้วใน PR #513 แต่ PostProxy ไม่ได้บอกในเอกสารว่าจะตอบกรณีนี้ด้วยรหัสอะไร เจ้าของตอบคำถาม "ให้ผมเพิ่มการบันทึกรหัสข้อผิดพลาดนี้ไหม?" ว่า "เพิ่มเลย"
- **สิ่งที่แก้ (API อย่างเดียว เฉพาะ log):** บรรทัด `Social connection trace` ของ `return` เพิ่ม `providerErrorCode` คือ `error_code` ที่ PostProxy ส่งมาจริงเมื่อไม่ใช่รหัสที่ PostDee รู้จัก (เดิมเห็นแค่ `unknown`) บรรทัด `refresh` ที่จบ `pending`, `provider_failed` เพราะโปรไฟล์ inactive หรือ `no_new_integration` ขณะที่กลุ่มมีโปรไฟล์ของช่องทางนั้น เพิ่ม `providerProfileStatus` และ `providerInactiveReason` ค่าที่ไม่ใช่รูปแบบรหัส (ตัวอักษร ตัวเลข `_` `.` `-` ไม่เกิน 64 ตัว) บันทึกเป็น `unreadable` เพราะ route ขากลับเปิดสาธารณะ ไม่เก็บลงฐานข้อมูล ไม่เปลี่ยนคำตอบของ API ไม่มี migration หรือ environment variable แพ็กเกจฟรี (PostPeer) ส่งกลับแอปตรง จึงยังไม่มีบรรทัด `return`
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47633685971](https://github.com/NOI56/PostDeeMobile/actions/runs/47633685971) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) รัน 15 ขั้นของ Backend API ในเครื่องบน head `0f5b99d1` (มี main `4aa9b472`) ผ่านครบ เทสต์ 6,467 ข้อ (ข้าม 223) "Flutter Mobile" ข้ามตามที่ออกแบบ (`ci-changed-areas` ตอบ `mobile=false`) หลักฐานอยู่ในคอมเมนต์ของ PR #524 merge ด้วย `--match-head-commit` เป็น `cd5d0c70` ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcaio1dg1s2s73b930eg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcaio1dg1s2s73b930eg) commit `cd5d0c70` (Merge PR #524) Live 6 ธ.ค. 16:35:25 น. (09:35:25 UTC) ก่อนหน้าคือ `ae85e5b5` (`dep-dcag2g68bjmc73a0oi70`) โค้ด API ระหว่างสองรุ่นต่างกันเฉพาะ PR #524 (PR #513 ที่อยู่ระหว่างทางแก้แต่แอป)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log: migration 60 รายการ ไม่มีรายการค้าง ขึ้น `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000" และ "In-process publish scheduler started" ไม่มี error, `Proxy chain shape` มี `resolved` 2 ตรงกับ `cf-connecting-ip` 2 เปิด route ขากลับแบบไม่มี attempt สองครั้ง: `error_code=trace_check_20261206` ขึ้น `providerErrorCode":"trace_check_20261206"` และข้อความที่มีช่องว่างกับ `<b>` ขึ้น `providerErrorCode":"unreadable"` ทั้งคู่ `outcome` `return_unknown` และไม่ได้แตะ attempt ของใคร
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้เชื่อม YouTube ด้วยบัญชี Google จริงที่ไม่มีช่อง (ต้องใช้บัญชีแบบนั้น) จึงยังไม่รู้ว่า PostProxy ตอบอะไร ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play Production ยังไม่มี log ใหม่นี้

## API Staging: แจ้งเตือนผลโพสต์บอกชื่อช่องทางที่ส่งไม่สำเร็จ (PR #521) — 6 ธันวาคม 2026

- **ที่มา:** หลัง PR #518 (ผลโพสต์เด้งที่ด้านบน) ข้อความแจ้งเตือนของโพสต์ที่สำเร็จบางช่องทางยังบอกแค่ "บางช่องทาง" ไม่บอกว่าช่องไหน กรณีของเจ้าของคือโพสต์แพ็กเกจฟรีที่ TikTok ขึ้นแต่ YouTube Shorts ไม่ผ่าน
- **สิ่งที่แก้ (API อย่างเดียว):** แจ้งเตือนผลโพสต์แบบ "สำเร็จบางช่องทาง" และ "ไม่สำเร็จ" ระบุชื่อช่องทางที่ส่งไม่สำเร็จ 1–3 ช่อง เช่น "YouTube Shorts ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด" ครบ 7 ภาษาของ push (th/en/vi/tl/ja/es/pt) เรียงตามลำดับคงที่ TikTok, YouTube Shorts, Instagram Reels, Facebook Reels, Threads หัวข้อแจ้งเตือนเหมือนเดิม ส่วน `data` ของ push (`type`, `outcome`, `postId`, `userId`) ไม่เปลี่ยน กรณีที่ยังใช้ข้อความเดิม: ล้มเหลว 4 ช่องขึ้นไป, โพสต์ตั้งเวลาที่แพ็กเกจเสียเงินหมดแล้ว (`PAID_PLAN_REQUIRED` ทุกช่อง), ข้อผิดพลาดระหว่างส่งทั้งโพสต์ และข้อมูลที่ระบบไม่รู้จัก ข้อความไม่เอ่ยชื่อผู้ให้บริการส่งโพสต์ ไม่มี migration, route, environment variable หรือการแก้แอป ข้อจำกัด: หน้ารายการแจ้งเตือนในแอปแปลภาษาให้เฉพาะข้อความเดิม ข้อความที่มีชื่อช่องทางจะคงภาษาตอนที่ได้รับ
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47617525567](https://github.com/NOI56/PostDeeMobile/actions/runs/47617525567) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) PR แก้แต่ `apps/api/` กับเอกสาร (`ci-changed-areas` ตอบ `mobile=false`) รัน 15 ขั้นของ Backend API ในเครื่องผ่านครบบน head `edd660e2` (มี main `5d4eeed6`) เทสต์ 6,463 ข้อ (ข้าม 223) หลักฐานอยู่ในคอมเมนต์ของ PR #521 merge ด้วย `--match-head-commit` เป็น `ae85e5b5` ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcag2g68bjmc73a0oi70`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcag2g68bjmc73a0oi70) commit `ae85e5b5` (Merge PR #521) Live 6 ธ.ค. 13:33:03 น. (06:33:03 UTC) ก่อนหน้าคือ `144c9eb9` (`dep-dcaflth7lnhs73bce4e0`) โค้ด API ระหว่างสองรุ่นต่างกันเฉพาะ PR #521 (PR #520 ที่อยู่ระหว่างทางแก้แต่เอกสาร)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log: migration 60 รายการ ไม่มีรายการค้าง ขึ้น `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000" และ "In-process publish scheduler started" ไม่มี error, `Proxy chain shape` มี `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** Staging ใช้ `PUSH_SENDER=mock` จึงไม่มี push จริงไปถึงเครื่องที่ต่อ Staging ข้อความใหม่จึงยังไม่เคยแสดงบนเครื่องจริงหรือเครื่องจำลอง (มีแต่เทสต์อัตโนมัติ) ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play Production ยังเป็น `144c9eb9` ซึ่งยังใช้ข้อความเดิม

## API Staging: แพ็กเกจเสียเงินได้เครดิตคืนเมื่อแพลตฟอร์มแจ้งว่าโพสต์ไม่สำเร็จ (PR #517) — 6 ธันวาคม 2026

- **ที่มา:** หลัง PR #512 เจ้าของถามว่าแพ็กเกจที่ลูกค้าสมัครแล้ว ถ้าโพสต์ไม่สำเร็จจะคืนเครดิตไหม คำตอบคือคืนเฉพาะกรณีที่โพสต์ยังไปไม่ถึงแพลตฟอร์ม (กับโควตา YouTube เต็ม) แต่ถ้าแพลตฟอร์มรับไปแล้วแจ้งว่าไม่สำเร็จจะไม่คืน เจ้าของตอบคำถาม "ให้ผมแก้ให้แพ็กเกจเสียเงินคืนเครดิตเมื่อแพลตฟอร์มแจ้งว่าโพสต์ไม่สำเร็จไหมครับ?" ว่า "แก้เลย"
- **สิ่งที่แก้ (API อย่างเดียว):** PostProxy `platform_post.failed` และผล `failed` ที่ตัวตรวจผลอ่านกลับมา คืนเครดิตทุกแพลตฟอร์ม (เดิมคืนเฉพาะโควตา YouTube เต็ม ข้อความของกรณีนั้นยังเหมือนเดิม) ผล `deleted`/`pending_deletion` และผลที่ไม่ยืนยันใน 72 ชั่วโมงยังไม่คืน เพราะโพสต์อาจเคยขึ้นแล้ว TikTok แบบส่งตรง (`TIKTOK_PUBLISHER=direct` ยังไม่เปิดที่ไหน) สถานะ `FAILED` จาก TikTok คืนเครดิตด้วย ผลข้างเคียงที่ตั้งใจ: ช่องทางที่ล้มเหลวและได้เครดิตคืนแล้วไม่นับเป็น "ส่งถึงแล้ว" โพสต์ที่ช่องทางอื่นยังรออยู่จึงยกเลิกได้ ไม่มี migration, route, environment variable หรือการแก้แอป โพสต์ที่ล้มเหลวก่อนหน้านี้ไม่ได้คืนย้อนหลัง
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47614701952](https://github.com/NOI56/PostDeeMobile/actions/runs/47614701952) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) รัน 15 ขั้นของ Backend API ในเครื่องผ่านครบสองรอบ: head `12b7ad5d` (มี main `60cf89da`) และหลังรวม main `7d91b550` (PR #518 ของงานอื่น) เข้ามาเป็น head `cab71e6b` เทสต์ 6,446 ข้อ (ข้าม 223) หลักฐานอยู่ในคอมเมนต์ของ PR #517 merge ด้วย `--match-head-commit` เป็น `144c9eb9` ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcaflth7lnhs73bce4e0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcaflth7lnhs73bce4e0) commit `144c9eb9` (Merge PR #517) Live 6 ธ.ค. 13:06:14 น. (06:06:14 UTC) ก่อนหน้าคือ `fff7b78a` (`dep-dcaeeq8u01pc73crto5g`) โค้ด API ระหว่างสองรุ่นต่างกันเฉพาะ PR #517 (PR #518 ที่อยู่ระหว่างทางแก้แต่แอป)
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log: migration 60 รายการ ไม่มีรายการค้าง ขึ้น `Social publishing startup: mode=enabled; publisher=postproxy`, "Free plan publisher: postpeer", "PostDee API listening on port 10000" และ "In-process publish scheduler started" ไม่มี error, `Proxy chain shape` มี `resolved` 2 ตรงกับ `cf-connecting-ip` 2 ระหว่างสลับรุ่น `/health` ตอบ 200 ตลอด
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองโพสต์จริงที่แพลตฟอร์มปฏิเสธแล้วดูเครดิตกลับ (มีแต่เทสต์อัตโนมัติ) ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play Production ยังเป็น `fff7b78a` ซึ่งยังไม่คืนเครดิตกรณีนี้

## API Staging: คืนเครดิตโพสต์ของช่องทางที่โพสต์ไม่สำเร็จ ในแพ็กเกจฟรี (PR #512) — 6 ธันวาคม 2026

- **ที่มา:** เจ้าของแจ้ง (6 ธ.ค.) ว่าแพ็กเกจฟรี (Basic) โดนหักเครดิตโพสต์ทั้งที่โพสต์ไม่สำเร็จ หน้าสร้างโพสต์ขึ้น "เหลือ 1 เครดิตโพสต์" ต้นเหตุคือโพสต์ของแพ็กเกจฟรีส่งผ่านตัวส่งในเซิร์ฟเวอร์ (PostPeer, `SOCIAL_FREE_PLAN_PUBLISHER=postpeer`) ซึ่งไม่เคยคืนเครดิตเลย มีแต่โพสต์ของแพ็กเกจเสียเงิน (PostProxy) ที่คืนให้ ตัวอย่างคือโพสต์ "test" ของเจ้าของเมื่อ 5 ธ.ค. ที่ TikTok ขึ้นแต่ YouTube ไม่ผ่าน (โควตา YouTube ของผู้ให้บริการเต็ม) แต่ถูกหัก 2 เครดิต กฎจากเจ้าของ: หักเครดิตเฉพาะช่องทางที่โพสต์ออกไปจริง
- **สิ่งที่แก้ (API อย่างเดียว):** ตัวส่งในเซิร์ฟเวอร์และ BullMQ worker คืนเครดิตของช่องทางที่ล้มเหลวแน่นอน (ทุกความล้มเหลว ยกเว้นกรณีที่ไม่รู้ผล เช่นหมดเวลารอ ซึ่งอาจขึ้นไปแล้ว) รวมถึงโพสต์ตั้งเวลาที่ล้มเหลวเพราะแพ็กเกจหมด (`PAID_PLAN_REQUIRED` เดิม "ไม่คืน") และโพสต์ที่จบก่อนส่งถึงผู้ให้บริการ ใช้ขั้นคืนเครดิตเดียวกับ PostProxy (`refundProviderPlatform`, `Post.refundedPlatforms`) จึงคืนช่องทางละครั้งเดียว ผลของช่องทางขึ้น `refunded: true` (แอปมีข้อความ "คืนเครดิตโพสต์ของช่องทางนี้แล้ว" อยู่แล้ว) และยอดใช้รายเดือน ลิมิตต่อวันต่อช่องทาง และตัวเลขในหน้าแอดมินลดตาม ไม่มี migration, route, environment variable หรือการแก้แอป โพสต์ที่ล้มเหลวก่อนการแก้นี้ไม่ได้คืนย้อนหลัง
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47608952860](https://github.com/NOI56/PostDeeMobile/actions/runs/47608952860) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) จึงรัน 15 ขั้นของ Backend API ในเครื่องบน head `45e08d0d` (มี main `107ee4db`) ผ่านครบ เทสต์ 6,445 ข้อ (ข้าม 223) หลักฐานอยู่ในคอมเมนต์ของ PR #512 merge ด้วย `--match-head-commit` เป็น `fff7b78a` ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy:** [`dep-dcaeeq8u01pc73crto5g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dcaeeq8u01pc73crto5g) commit `fff7b78a` (Merge PR #512) Live 6 ธ.ค. 11:42:46 น. (04:42:46 UTC) ก่อนหน้าคือ `e725e2ea` (`dep-dc9f8ljrjlhs7382bho0`) ระหว่างสองรุ่นนี้โค้ด API ต่างกันเฉพาะ PR #512
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log ช่วง deploy: migration 60 รายการ ไม่มีรายการค้าง ขึ้น "Free plan publisher: postpeer", "In-process publish scheduler started" และ "PostDee API listening on port 10000" ไม่มี error, `Proxy chain shape` มี `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้ลองโพสต์จริงที่ล้มเหลวบน Staging แล้วดูเครดิตกลับ (มีแต่เทสต์อัตโนมัติ 12 กรณี) ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play Production ยังเป็น `e725e2ea` ซึ่งยังไม่คืนเครดิตให้แพ็กเกจฟรี

## API Staging: วัดซ้ำแคปชั่น AI หลัง PR #500/#502 และแก้ภาษาของข้อความบนคลิป (PR #504, #505, #506) — 4 ธันวาคม 2026

- **ที่มา:** ตัวตรวจคุณภาพ (PR #500) และคำค้น/แฮชแท็ก (PR #502) ยังไม่เคยวัดกับคลิปจริงหลังแก้ เจ้าของให้วัดบน emulator เพราะ POCO ยังไม่ว่าง และให้แพ็กเกจ Pro กับบัญชี Staging "อิ" ใน emulator เอง (ไม่ได้ซื้อและไม่ได้ให้สิทธิ์ใด ๆ จากฝั่งผู้ช่วย)
- **เครื่องที่ใช้วัด:** emulator Pixel_8 (Android 14, ภาษาเครื่อง en-US) แอป Staging version code 12315 SHA-256 `5368b059011d0f1afcb11b94e8fcc10b3f55121a1b449f65e130db0a15ff0f51` ตรวจก่อนและหลังวัดได้ค่าเดิม ไม่ได้ติดตั้งอะไร ภาษาแอปเป็นไทย ใช้คลิปสังเคราะห์ 15 คลิปชุดเดิม (10 ภาษา) ภายหลัง POCO ต่อกับเครื่องแล้วแต่บัญชี Staging ในนั้นเป็น Basic (ใช้ AI แคปชั่นไม่ได้) จึงไม่ได้ใช้และไม่ได้แตะ
- **ผลวัดซ้ำ (API Staging ที่ `1b1eb77b`, 22:16–22:49 น., บันทึก 31 ผล, ใช้ 39 เครดิต AI ทุกครั้งได้คำตอบใน 15.5–28.5 วินาที):** มัธยฐานเวลาที่ผู้ใช้รอ มาตรฐาน 21.2 → 23.85 วินาที ฉลาดพิเศษ 18.8 → 18.75 วินาที
  - ดีขึ้น: (1) ความยาวในภาษาที่ใช้ตัวละติน ตัวเลือกแรกอังกฤษ 226 → 122 ตัวอักษร สเปน 228 → 142 ตัวเลือกแรกไม่เกิน 150 ทุกคลิปยกเว้นคลิปตากาล็อก (157) ตัวเลือกรองบางข้อยังเกินเล็กน้อย (152–177) (2) คำชมที่คลิปไม่ได้พูดหายเกือบหมด (3) ข้อเสียอยู่ครบทุกตัวเลือกใน 4 คลิป ยังเป็น 2 จาก 3 ตัวเลือกในอีก 4 คลิป (5) แฮชแท็กชื่อรุ่นในแคปชั่นไทยอยู่ครบ (`#NovaSoundPro`) (6) คลิปที่มีแต่ข้อความญี่ปุ่น โปรตุเกส อินโดนีเซีย อังกฤษ ได้แคปชั่นภาษานั้นทั้งสองโหมด แฮชแท็กตัวอักษรเกาหลีในโหมดฉลาดพิเศษหายไป คลิปว่างยังไม่เขียนและไม่หักเครดิต
  - คำค้น: แฮชแท็กที่เป็นประโยคหายไป แคปชั่นแยกช่องทางได้ 3–4 แฮชแท็กต่อช่อง (เดิม 2) และ Threads 1 แท็ก คำหลักอยู่ในประโยคแรกเกือบทุกข้อ "คำค้นที่ AI แนะนำ" และชื่อ YouTube Shorts ตรงกับคลิป
  - ยังไม่ดีขึ้น: (4) มาตรฐานยังอ่านข้อความไทยบนคลิปผิด "เดรสลินิน" เป็น "เดรสสลิม" 4 จาก 4 ครั้ง (ฉลาดพิเศษอ่านถูก) การสั่งให้คัดทีละตัวอักษรอย่างเดียวจึงไม่พอ ฉลาดพิเศษยังได้ 1–3 แฮชแท็กในบางคลิป มาตรฐานยังมีแฮชแท็กเชิงบรรยายบางตัว (`#pedaslevel3`, `#299บาท`) คำสั่ง "ยาวขึ้น" กับขายแบบนุ่มยังยาวราว 275 ตัวอักษร และมาตรฐานยังสะกด "เพาเวอร์แบงค์"
  - แย่ลงหรือเกิดใหม่: ข้อความตากาล็อกบนคลิปได้แคปชั่นอังกฤษ 3 จาก 3 ครั้ง (ก่อน PR #500 ได้ตากาล็อก) และแคปชั่นมาตรฐาน 1 จาก 3 ครั้งของคลิปข้อความไทยลงท้ายด้วยประโยคบรรยายหน้าตาคลิป ("ข้อความสีเข้มบนพื้นหลังอ่อน")
- **จำนวนครั้งที่เรียก AI ไม่เพิ่ม:** เทียบบรรทัด `AI caption trace` ช่วงก่อนแก้ (16:40–17:21 น.) กับหลังแก้ (22:14–22:52 น.) ช่วงละ 31 บรรทัด มาตรฐานเริ่มรุ่นสำรองตอนวินาทีที่ 8 อยู่ 22 จาก 23 ครั้งก่อนแก้ และ 21 จาก 23 ครั้งหลังแก้ รุ่นสำรองได้ตอบ 2 และ 1 ครั้ง ขั้นอ่านคลิปของมาตรฐานมัธยฐาน 9,515 → 10,041 มิลลิวินาที เวลารวมฝั่ง API มัธยฐาน 13,317 → 13,688 (มาตรฐาน) และ 9,782 → 8,625 (ฉลาดพิเศษ) ข้อสังเกต: คลิปชุดนี้ขั้นอ่านคลิปของมาตรฐานนานเกิน 8 วินาทีเกือบทุกครั้งอยู่แล้วตั้งแต่ก่อนแก้ รุ่นสำรองจึงถูกเรียกเกือบทุกคำขอ
- **สิ่งที่แก้ (API อย่างเดียว ไม่เพิ่มจำนวนครั้งที่เรียก AI):** ต้นเหตุของภาษาตากาล็อกคือขั้นอ่านคลิปติดป้ายประโยคตากาล็อกที่มีคำอังกฤษปนว่าเป็นอังกฤษ แล้วกฎของ PR #500 บังคับอังกฤษตามป้าย แก้ 3 รอบ วัดบน Staging ทุกรอบ
  - PR #504: เมื่อคลิปไม่มีเสียงพูดและป้ายเป็นอังกฤษ ให้ขั้นเขียนเลือกภาษาตามประโยคบนคลิปเอง โค้ดตรวจแค่ว่าต้องเป็นตัวละติน และห้ามบรรยายหน้าตาคลิป ผล: ตากาล็อกถูก 2 จาก 2 แต่คลิปข้อความอังกฤษถูกปฏิเสธ 2 จาก 2 (ไม่หักเครดิต) เพราะมาตรฐานเขียนกลับเป็นไทยตามค่าเริ่มต้น "ภาษาของแอป"
  - PR #505: ระบุว่าเป็นอังกฤษพร้อมข้อยกเว้นสำหรับภาษาอื่นที่มีคำอังกฤษปน และเพิ่ม `languages` ในบรรทัด `AI caption trace` (รหัสภาษาที่ขั้นอ่านคลิปรายงาน กฎที่ใช้ และภาษาที่ขั้นเขียนประกาศ เป็นรหัสภาษาเท่านั้น) ผล: อังกฤษถูก 2 จาก 2 แต่ตากาล็อกกลับเป็นอังกฤษ 2 จาก 2 และ trace ยืนยันว่าทั้ง 4 คำขอ `onScreen: "en"`, `written: "en"`
  - PR #506 (รุ่นที่ใช้อยู่): กลับไปให้ขั้นเขียนเลือกภาษาตามประโยคบนคลิป แต่สำหรับคลิปแบบนี้เปลี่ยนค่าเริ่มต้นของคำสั่งเขียนจากภาษาของแอปเป็นอังกฤษ และตัดคำเตือน "ไม่เลือกอังกฤษเพราะชื่อแบรนด์" ออก คลิปแบบอื่นใช้ค่าเริ่มต้นเดิม ผล: ตากาล็อกถูก 2 จาก 2 และอังกฤษถูก 2 จาก 2
  - วัดเพิ่มสำหรับสามรอบนี้ 13 ครั้ง ใช้ 11 เครดิต (สองครั้งที่ถูกปฏิเสธไม่หักเครดิต) รวมทั้งงานวัดซ้ำ 50 เครดิต บัญชีเหลือเครดิตรายเดือน 70 จาก 120 และเครดิตซื้อเพิ่ม 300
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47370981301](https://github.com/NOI56/PostDeeMobile/actions/runs/47370981301), [47374859277](https://github.com/NOI56/PostDeeMobile/actions/runs/47374859277), [47377523145](https://github.com/NOI56/PostDeeMobile/actions/runs/47377523145) จบ `startup_failure` ไม่มี job และทั้งสาม PR ไม่ได้แก้ `.github/`) จึงรัน 15 ขั้นของ Backend API ในเครื่องบน head ของแต่ละ PR ผ่านครบทุกครั้ง: #504 head `ca5ef6ef` (มี main `abeca752`) เทสต์ 6,432 ข้อ, #505 head `c1ba9663` (มี main `7fb44fe6`) 6,433 ข้อ, #506 head `355ae1b2` (มี main `f85ac487`) 6,433 ข้อ หลักฐานอยู่ในคอมเมนต์ของแต่ละ PR และ merge ด้วย `--match-head-commit` ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมา
- **Deploy (สามครั้ง ตามลำดับ):** [`dep-dc9e9kjm8hqs7394fkdg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc9e9kjm8hqs7394fkdg) commit `7fb44fe6` (Merge PR #504) Live 4 ธ.ค. 23:07:21 น. (16:07:21 UTC); [`dep-dc9ej1mi0phs73aetklg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc9ej1mi0phs73aetklg) commit `f85ac487` (Merge PR #505) Live 23:27:14 น. (16:27:14 UTC); [`dep-dc9epid9fdbs7382itj0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc9epid9fdbs7382itj0) commit `008dab97` (Merge PR #506) Live 23:41:04 น. (16:41:04 UTC) และเป็นรุ่นที่ Live อยู่ ก่อนหน้าทั้งหมดนี้ Live คือ `1b1eb77b` (PR #502, `dep-dc9cdvvlk1mc73eg3ld0`) โค้ด API ที่ต่างจากรุ่นนั้นมีเฉพาะไฟล์ใน `apps/api/src/modules/captions/` ไม่มี migration ไม่มี environment variable ใหม่
- **ตรวจหลัง deploy (ทุกครั้ง):** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log ช่วง deploy: พบ migration 60 รายการ ไม่มีรายการค้าง ขึ้น "PostDee API listening on port 10000" และไม่มี error
- **สถานะ emulator หลังวัด:** แอป Staging อยู่หน้าหลัก ฉบับร่าง "ฉบับร่าง 2 ธ.ค. 21:26" ของงานอื่นอยู่ครบและไม่ได้เปิด โพสต์ทดสอบออกโดยไม่บันทึก ตั้งค่า AI เป็นค่าเริ่มต้น (ภาษาอัตโนมัติ, มาตรฐาน) ลบคลิปทดสอบใน `/sdcard/Movies/PostDeeCapQ` และรายการในคลังวิดีโอแล้ว บัญชี "อิ" ยังเป็น Pro ตามที่เจ้าของให้ไว้
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ข้อ 4 (มาตรฐานอ่านข้อความไทยบนคลิปผิด) ยังไม่ได้แก้ ทางแก้ที่เหลือน่าจะเพิ่มค่า AI ต่อคำขอ จึงรอเจ้าของตัดสินใจจากตัวเลขก่อน ภาษาของข้อความบนคลิปวัดซ้ำแค่ภาษาละ 2 ครั้งกับคลิปสังเคราะห์และเฉพาะโหมดมาตรฐาน ภาษาอื่นที่ปนคำอังกฤษ (เช่น มลายู อินโดนีเซีย) ยังไม่ได้วัด ประโยคบรรยายหน้าตาคลิปไม่พบอีกในการวัดซ้ำ 1 ครั้งซึ่งน้อยเกินจะยืนยัน ยังไม่ได้วัดบนมือถือจริง ไม่ได้ build แอป ไม่ได้อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play และไม่ได้โพสต์จริง Production ยังเป็นโค้ดแคปชั่นรุ่นก่อน PR #500

## API Staging: คำค้นและแฮชแท็กของแคปชั่น AI (PR #502) — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของถามเรื่อง SEO ของแคปชั่นที่ AI คิดในแอปมือถือ จึงอ่านแคปชั่น 32 ครั้งชุดเดิม (ก่อน PR #500) ในมุมการค้นหา พื้นฐานดี: ชื่อสินค้าหรือเรื่องหลักอยู่ในประโยคแรกเกือบทุกแคปชั่น แฮชแท็กตรงเรื่อง ใช้ภาษาเดียวกับแคปชั่นและไม่เกิน 5 รายการ พบจุดอ่อน 4 ข้อ: (1) มาตรฐานแต่งแฮชแท็กที่ไม่มีใครค้น เช่น `#ของถูกและไม่ดี`, `#เผ็ดระดับ3` (2) ฉลาดพิเศษให้แฮชแท็ก 1–2 รายการในบางคลิป และแคปชั่นแยกช่องทางได้ช่องละ 1–2 รายการ (3) แท็กกว้างเกินไป เช่น `#beauty`, `#Tech` (4) สองโหมดสะกดคำหลักต่างกัน เจ้าของอนุมัติให้แก้บน Staging แล้วค่อยวัดบน POCO
- **สิ่งที่แก้ (PR #502, API อย่างเดียว ไม่เพิ่มจำนวนครั้งที่เรียก AI ต่อคำขอ):** คำสั่งเขียน (ซึ่งขั้นตรวจทานได้รับด้วย) ให้คำหลักที่คนใช้ค้นหาอยู่ในประโยคแรกของทุกข้อความ ให้สะกดคำทับศัพท์และชื่อประเภทสินค้าแบบที่คนค้นทั่วไปและสะกดเหมือนกันทุกช่อง (ชื่อแบรนด์ ชื่อรุ่น และข้อความบนคลิปสะกดตามคลิป) และให้มีแฮชแท็ก 3–5 รายการที่เป็นคำค้นจริง (ประเภทสินค้า หมวดเนื้อหา แบรนด์หรือรุ่น สถานที่) เลือกคำเจาะจงก่อนคำกว้าง ห้ามแท็กที่เป็นประโยคหรือวลีที่แต่งขึ้นเอง; แฮชแท็กของแต่ละช่องทางใช้กฎเดียวกัน (Threads ยังมีหัวข้อเดียว) และโค้ดเติมช่องทางที่มีไม่ถึง 3 รายการจากรายการแฮชแท็กหลักโดยไม่แต่งขึ้นใหม่ รายละเอียดอยู่ใน `API.md` หัวข้อ "Caption quality guards (2026-12-04)" ข้อ "Search wording"
- **ตรวจก่อน merge:** GitHub Actions ยังเริ่มงานไม่ได้ (run [47348318630](https://github.com/NOI56/PostDeeMobile/actions/runs/47348318630) จบ `startup_failure` ไม่มี job และ PR ไม่ได้แก้ `.github/`) จึงรัน 15 ขั้นของ Backend API ในเครื่องบน head `e6e5d91a` (มี main `f134e5ad` อยู่ข้างใน): ผ่านครบ เทสต์ 6,426 ผ่าน 223 ข้าม (เทสต์ฐานข้อมูลที่ต้องเปิดเอง) `npm audit` ไม่พบช่องโหว่ PR แก้เฉพาะ `apps/api/` กับเอกสาร จึงข้าม job "Flutter Mobile" ตามที่ตั้งใจ หลักฐานอยู่ในคอมเมนต์ของ PR แล้ว merge เป็น `1b1eb77b`
- **Deploy:** [`dep-dc9cdvvlk1mc73eg3ld0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc9cdvvlk1mc73eg3ld0) commit `1b1eb77b` (Merge PR #502) Live 4 ธ.ค. 20:59:55 น. (13:59:55 UTC) ก่อนหน้านี้ Live คือ `1796c868` (PR #500, `dep-dc99o6ec6qcc738advn0`) โค้ด API ที่ต่างจากรุ่นก่อนหน้ามีเฉพาะไฟล์แคปชั่นของ PR นี้ ไม่มี migration ใหม่
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log ช่วง deploy: พบ migration 60 รายการ ไม่มีรายการค้าง ขึ้น "PostDee API listening on port 10000" และไม่มี error
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้วัดกับคลิปจริงหลังแก้ ทั้งของ PR #500 และ PR นี้ เพราะ POCO ยังไม่ได้ต่อกับเครื่อง (emulator Pixel_8 ใช้แทนไม่ได้ บัญชีในนั้นเป็น Basic ซึ่งไม่มีสิทธิ์ AI แคปชั่น) รอบวัดซ้ำ 15 คลิปจะวัดสองเรื่องพร้อมกัน และจะดู "คำค้นที่ AI แนะนำ" กับชื่อคลิป YouTube ซึ่งรอบแรกไม่ได้เก็บไว้; การที่แฮชแท็กเป็นคำที่คนค้นจริงหรือไม่เป็นกฎในคำสั่ง ไม่ได้ตรวจด้วยโค้ด; ไม่ deploy Production ไม่เปลี่ยน environment ไม่สร้าง APK ใหม่ (แอป 10320 ใช้ได้ทันที) ไม่ได้โพสต์จริง; ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน

## API Staging: ตัวตรวจคุณภาพแคปชั่น AI (PR #500) และแอป 10320 บน POCO — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของขอให้ตรวจว่าแคปชั่นที่ AI คิดให้คลิปหลายแบบหลายภาษาถูกหลักหรือยัง เพราะแอปเปิดหลายประเทศ จึงวัดของจริงบน Staging ก่อน แล้วเจ้าของอนุมัติให้แก้จุดอ่อนที่วัดได้บน Staging (Production ยังไม่ได้ขอ)
- **แอปที่ใช้วัด:** profile build ของ `main` `b70fc969` (PR #498 บน #499 และ #497 ไฟล์ที่ git ติดตามตรงกับ commit) สร้างด้วย `postdee-staging.ps1 -Command build-profile-apk --build-number=8320 --target-platform=android-arm64 --split-per-abi` ได้ version code 10320 SHA-256 `baac2894240a18b663489931eb8690bacb7af59e14990fa06bb432a598d47d23` (สำเนาอยู่ที่ `E:\PostDeeBuild\apk-10320`) ติดตั้งบน POCO M6 Pro ราว 16:38 น. ด้วยตัวอัปเดตของโปรเจกต์ (`Invoke-PostDeeAndroidApkUpdate`) ก่อนติดตั้งเป็น 10310 (SHA-256 ขึ้นต้น `82ede440`) UID 10212 เท่าเดิม ล็อกอินและฉบับร่างอยู่ครบ SHA-256 ของไฟล์ที่ติดตั้งตรงกับ APK ทั้งหลังติดตั้งและหลังวัด (17:21 น.) ไม่แตะแอป Production (2013) ในเครื่อง
- **ผลวัดก่อนแก้ (API Staging ที่ `a46f3429`, 32 ครั้ง, ภาษาแอปเป็นไทย, ใช้เครดิต AI ของบัญชี Staging 39 เครดิต จาก 114 เหลือ 75):** ใช้คลิปสังเคราะห์ 15 คลิป (ไทยและอังกฤษมีเสียงพูด ส่วนเวียดนาม ตากาล็อก ญี่ปุ่น สเปน โปรตุเกส อินโดนีเซีย และอาหรับเป็นข้อความบนภาพกับเพลง กับคลิปว่างหนึ่งคลิป) ทุกครั้งตอบใน 16.5–28.3 วินาที ไม่มีหมดเวลา ข้อมูลดิบอยู่ที่ `E:\PostDeeWork\caption-quality\results`
  - ทำได้ดีทั้งสองโหมด: ยึดตามที่คลิปบอก ตัวเลขและราคาถูก ไม่ทำตามคำสั่งที่ฝังไว้ในคลิป คลิปว่างไม่เขียนและไม่หักเครดิต ภาษาที่ผู้ขายเลือกเองถูก 5 จาก 5 ครั้ง แคปชั่นแยกตามช่องทางได้ 5 แบบในราคา 1 เครดิต
  - จุดอ่อนที่วัดได้ 7 ข้อ: (1) มาตรฐานเขียนตัวเลือกแรกยาวเกิน 150 ตัวอักษรในภาษาที่ใช้ตัวละติน (อังกฤษ 226, สเปน 228, ตากาล็อก 205) (2) มาตรฐานเติมคำชมที่คลิปไม่ได้พูด (3) ตัวเลือกที่ 2–3 มักตัดข้อเสียที่ตัวเลือกแรกเก็บไว้ (4) มาตรฐานอ่านข้อความไทยบนภาพผิด 2 จาก 2 ครั้ง ("เดรสลินิน" เป็น "เดรสสลิม") (5) แคปชั่นไทยไม่มีแฮชแท็กชื่อแบรนด์ (6) คลิปที่มีข้อความบนภาพแต่ไม่มีเสียงพูดได้ภาษาไม่คงที่ (เวียดนาม ตากาล็อก สเปน อาหรับได้ภาษานั้น แต่ญี่ปุ่น โปรตุเกส อินโดนีเซีย อังกฤษได้ภาษาไทยตามภาษาแอป) ทั้งสองโหมด (7) ฉลาดพิเศษได้แฮชแท็กที่ผสมตัวอักษรสองภาษาในคำเดียวหนึ่งครั้ง
- **สิ่งที่แก้ (PR #500, API อย่างเดียว ไม่เพิ่มจำนวนครั้งที่เรียก AI ต่อคำขอ):** ตัวเลือกแรกที่ยาวเกินกำหนดถูกแทนด้วยตัวเลือกที่ยาวที่สุดที่ยังไม่เกิน และขั้นตรวจทานได้รับรายการข้อความที่ยาวเกินพร้อมจำนวนตัวอักษร; คำสั่งเขียนห้ามเติมคำชมที่หลักฐานไม่ได้บอก ให้บอกราคาเป็นตัวเลขโดยไม่ตัดสินว่าถูกหรือแพง และให้ทุกตัวเลือกเก็บข้อเสียหลักเมื่อคลิปมีข้อเสีย; ขั้นอ่านคลิปต้องคัดลอกข้อความบนภาพทีละตัวอักษร; ให้มีแฮชแท็กชื่อแบรนด์หรือชื่อรุ่นหนึ่งรายการ และตัดแฮชแท็กที่ผสมตัวอักษรต่างภาษาในคำเดียว; คลิปที่ไม่มีเสียงพูดใช้ภาษาของข้อความที่ผู้สร้างใส่บนคลิปเมื่อมีข้อความยาวราวหนึ่งประโยค (ภาษาที่ผู้ขายเลือกเองยังชนะเสมอ); โหมดอัตโนมัติตรวจตัวอักษรของแคปชั่นกับภาษาที่ตรวจพบทุกภาษา ถ้าไม่ตรงจะได้แม่แบบที่ไม่หักเครดิตแทนแคปชั่นผิดภาษา รายละเอียดอยู่ใน `API.md` หัวข้อ "Caption quality guards (2026-12-04)"
- **ตรวจก่อน merge:** GitHub Actions เริ่มงานไม่ได้ (run [47318912388](https://github.com/NOI56/PostDeeMobile/actions/runs/47318912388) จบ `startup_failure` ไม่มี job เหมือน branch อื่น และ PR ไม่ได้แก้ `.github/`) จึงรัน 15 ขั้นของ Backend API ในเครื่องบน head `33b0db05` (มี main `b70fc969` อยู่ข้างใน): ผ่านครบ เทสต์ 6,417 ผ่าน 223 ข้าม (เทสต์ฐานข้อมูลที่ต้องเปิดเอง) `npm audit` ไม่พบช่องโหว่ PR แก้เฉพาะ `apps/api/` กับเอกสาร จึงข้าม job "Flutter Mobile" ตามที่ตั้งใจ หลักฐานอยู่ในคอมเมนต์ของ PR แล้ว merge เป็น `1796c868`
- **Deploy:** [`dep-dc99o6ec6qcc738advn0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc99o6ec6qcc738advn0) commit `1796c868` (Merge PR #500) Live 4 ธ.ค. 17:56:55 น. (10:56:55 UTC) ก่อนหน้านี้ Live คือ `a46f3429` (PR #490, `dep-dc8tapjm8hqs73b89ahg`) โค้ด API ที่ต่างจากรุ่นก่อนหน้ามีไฟล์แคปชั่น 4 ไฟล์ของ PR นี้ กับ `legalDocuments.generated.ts` จาก PR #493 ไม่มี migration ใหม่
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401, log ช่วง deploy: พบ migration 60 รายการ ไม่มีรายการค้าง ขึ้น "PostDee API listening on port 10000" และไม่มี error
- **สถานะ POCO หลังวัดรอบแรก:** แอป Staging อยู่หน้าหลัก ฉบับร่างเดิม 7 รายการและ "ชุดคลิป วันนี้ 15:18" อยู่ครบ ตั้งค่า AI กลับเป็นค่าเริ่มต้น (ภาษาอัตโนมัติ, มาตรฐาน, ให้ AI เลือก · สั้น, ปิดแคปชั่นแยกช่องทาง) ลบคลิปทดสอบ 15 คลิปออกจากเครื่องแล้ว build ถัดไปของ POCO ต้องเป็น 10321 ขึ้นไป
- **ยังไม่ได้ทำ / ยังไม่พิสูจน์:** ยังไม่ได้วัดซ้ำด้วยคลิปชุดเดิมหลังแก้ (ขณะบันทึก POCO ไม่ได้ต่อกับเครื่อง) จึงยังไม่มีตัวเลขก่อน/หลัง โดยเฉพาะข้อ 4 ที่แก้ด้วยคำสั่งอย่างเดียว ถ้าวัดแล้วยังอ่านผิด การแก้ที่แรงกว่านี้อาจเพิ่มต้นทุนต่อคำขอและต้องถามเจ้าของก่อน; ภาษาอื่นนอกจากไทยและอังกฤษวัดจากข้อความบนภาพ ไม่ใช่เสียงพูดจริง และยังไม่มีเจ้าของภาษาอ่าน; ไม่ deploy Production ไม่เปลี่ยน environment ไม่สร้าง APK ใหม่ (แก้ฝั่ง API อย่างเดียว แอป 10320 ใช้ได้ทันที) ไม่ได้โพสต์จริง; ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน

## แอป Staging บน POCO: AI แคปชั่นกับคลิปยาวและชุดคลิปที่แบ่งแล้ว (PR #498) — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของแจ้งจากแอป Production (2013) ว่าหลังแบ่งคลิป โหมดฉลาดพิเศษ (2 เครดิต) ค้างที่ "กำลังเตรียมคลิปให้ AI ดู" ราวหนึ่งนาทีแล้วขึ้น "AI ยังไม่ว่างตอนนี้" ส่วนโหมดมาตรฐาน (1 เครดิต) ใช้ได้ วัดบน POCO M6 Pro ด้วยคลิป 4:00 นาที (1080x1920, 30 fps, keyframe ทุก 2.0 วินาที): เตรียมคลิป 64–68 วินาที ส่งคลิป 5 วินาที AI จึงเหลือราว 21 วินาทีจากเวลารวม 90 วินาที ทั้งที่ต้องใช้ราว 25 วินาที เซิร์ฟเวอร์ปิดคำขอโดยไม่หักเครดิต แอปแก้สามอย่าง (รายละเอียดใน `apps/mobile/README.md` วันที่เดียวกัน): คลิปยาวถอดเฉพาะ keyframe, เริ่มเตรียมคลิปทันทีที่ชุดคลิปมาถึงขั้นแคปชั่นและเตรียมอีกรอบหลังครั้งที่ล้มเหลว, เวลา 60/90 วินาทีเริ่มนับใหม่ตอนส่งคำขอ ฝั่ง API ไม่เปลี่ยน จึงไม่มีการ deploy
- **APK:** profile build ของ branch `claude/caption-split-prep` ที่ commit `cddc2252` (มี main `c8142e4f` อยู่ข้างใน ไฟล์ที่ git ติดตามตรงกับ commit) สร้างด้วย `postdee-staging.ps1 -Command build-profile-apk --build-number=8308 --target-platform=android-arm64 --split-per-abi` ได้ version code 10308 SHA-256 `f5d17cb246ac5aea69c0d605a5ab4875a95e7df0dffcce52f365e417219321fb` (สำเนาอยู่ที่ `E:\PostDeeBuild\apk-10308`)
- **ติดตั้ง:** POCO M6 Pro ก่อนติดตั้งเป็น 10307 (SHA-256 ขึ้นต้น `b3328449`, อัปเดตล่าสุด 2 ธ.ค.) ติดตั้งทับด้วยตัวอัปเดตของโปรเจกต์ (`Invoke-PostDeeAndroidApkUpdate`) UID 10212 เท่าเดิม ล็อกอิน แพ็กเกจ Pro และฉบับร่างอยู่ครบ ตรวจ SHA-256 ของไฟล์ที่ติดตั้งตรงกับ APK ทั้งหลังติดตั้งและหลังทดสอบ ไม่แตะแอป Production ในเครื่อง
- **ผลทดสอบ (Wi-Fi, คลิป 4:00 นาที 232.8 MB แบ่งเป็น 5 ตอน ใช้เวลาแบ่งราว 18 วินาที แล้วเข้าขั้นแคปชั่นเอง):**
  - ฉลาดพิเศษ เลือกโหมดแล้วกดสร้างทันที (ยังไม่มีอะไรเตรียมไว้): เตรียมคลิปจบที่ 14 วินาทีหลังกด ส่งคลิป 3 วินาที AI เขียน 14 วินาที ได้ตัวเลือกแคปชั่นที่ 31 วินาที แคปชั่นอ่านข้อความบนภาพในคลิปได้ถูก
  - ฉลาดพิเศษ ปิดแล้วเปิดชุดคลิปที่บันทึกไว้จากหน้าหลัก รอในขั้นแคปชั่น 25 วินาทีแล้วกด: ไม่เห็นช่วงเตรียมคลิป (ภายใน 5 วินาทีหลังกดเป็น "กำลังส่งคลิปให้ AI" แล้ว) ได้ตัวเลือกที่ 21.5 วินาที
  - มาตรฐาน เลือกโหมดแล้วกดสร้างทันที: เตรียมคลิป 8 วินาที ส่งคลิป 6 วินาที AI เขียน 13 วินาที ได้ตัวเลือกที่ 26 วินาที
  - `AI caption trace` ของ API Staging: ฉลาดพิเศษสองครั้ง `clientTimeoutMs` 89,999 `deadlineMs` 85,000 `totalMs` 13,353 และ 14,226 ไฟล์ที่ส่ง 4,160,843 ไบต์; มาตรฐาน `clientTimeoutMs` 59,999 `deadlineMs` 55,000 `totalMs` 13,670 ไฟล์ที่ส่ง 2,084,960 ไบต์ ทุกครั้ง `ok` พร้อมภาพนิ่ง 10 ภาพ
- **สถานะเครื่องหลังทดสอบ:** แอป Staging อยู่หน้าหลัก โหมด AI กลับเป็นมาตรฐานเหมือนก่อนทดสอบ ใช้เครดิต AI ของบัญชี Staging ไป 5 เครดิต (เหลือ 114) มีฉบับร่าง "ชุดคลิป วันนี้ 15:18" ที่สร้างจากการทดสอบค้างอยู่ในเครื่อง 1 ชุด build ถัดไปของ POCO ต้องเป็น 10309 ขึ้นไป
- **ไม่ได้ทำ:** ไม่ deploy API ไม่อัปโหลดเว็บ ไม่แตะ Production, environment, Firebase หรือ Google Play ไม่ได้โพสต์จริง ลูกค้าจะได้การแก้นี้เมื่อมี build ขึ้น store รุ่นถัดไป
- **ยังไม่ได้พิสูจน์:** ครั้งที่ล้มเหลวจริงบนเครื่องแล้วแอปเตรียมคลิปรอรอบใหม่ (มีเทสต์ครอบ) เน็ตมือถือ เครื่องรุ่นอื่น และคลิปที่ keyframe ห่างกว่า 10 วินาที ซึ่งยังถอดทุกเฟรมเหมือนเดิม

## เว็บไซต์ Staging: หน้าเข้าสู่ระบบมีบรรทัดช่วยเหลือ ปุ่มดาวน์โหลดแอป Threads ชื่อแท็บ และข้อความตอนโหลด (PR #489) — 4 ธันวาคม 2026

- **ที่มา:** กลุ่มที่สามจากการตรวจหน้า `postdee.app/app/` (ข้อ 12–16) เจ้าของสั่ง "ต่อเลย" ทุกข้อมีเฉพาะบนเว็บ หน้าเข้าสู่ระบบของแอปมือถือไม่เปลี่ยน: (12) ใต้บรรทัดข้อกำหนดมีบรรทัด "เข้าสู่ระบบไม่ได้? เขียนถึงเราที่ postdee.support@gmail.com" ที่อยู่อีเมลแสดงเป็นตัวหนังสือและกดเพื่อเปิดแอปอีเมลได้ ถ้าเปิดไม่ได้จะมีข้อความแจ้งพร้อมที่อยู่อีเมลซ้ำ (13) คนที่เปิดจากเบราว์เซอร์บนมือถือ Android เห็นบรรทัด "ตัดคลิปและสมัครแพ็กเกจทำได้ในแอปมือถือ" กับปุ่มขอบ "ดาวน์โหลดแอปจาก Google Play" หน้า Google Play ยังเป็นการทดสอบแบบปิด ปุ่มนี้จึงแสดงเฉพาะ build Staging จนกว่าจะตั้ง `postDeePlayListingIsPublic` เป็น `true` (มีรายการใน `LAUNCH_CHECKLIST.md`) คอมพิวเตอร์และ iPhone ไม่เห็น (14) โลโก้ Threads เป็นช่องทางที่ห้าทั้งจอกว้างและจอแคบ และประโยคใต้คำโปรยบอกครบห้าช่องทางเหมือนหน้าแรก (15) แท็บเบราว์เซอร์เขียนว่า "เข้าสู่ระบบ | PostDee" (Staging เป็น "PostDee Staging") ตามภาษาที่เลือก และหน้าเว็บมีคำอธิบายภาษาไทยนำ พร้อมแท็กสำหรับการแชร์ลิงก์ (`og:` และ `twitter:card`) หน้าแรกเปลี่ยนคำอธิบายตามภาษาของผู้เข้าชม (16) ระหว่างโหลดแอปที่ `/app/` ใต้โลโก้มีข้อความ "กำลังโหลด…" ตามภาษาของผู้เข้าชมกับแถบเล็กที่ขยับ ถ้าเกิน 10 วินาทีข้อความเปลี่ยนเป็นบอกว่าอินเทอร์เน็ตช้า ข้อความใหม่มีครบภาษาไทย อังกฤษ เวียดนาม ฟิลิปปินส์ และญี่ปุ่น รวมถึงสเปนและโปรตุเกสที่เลือกได้เฉพาะ Staging ไม่มี environment variable ใหม่ ไม่ได้แก้ API
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run [47202492780](https://github.com/NOI56/PostDeeMobile/actions/runs/47202492780) ของ PR จบ `startup_failure` ไม่มี job เหมือน branch อื่นในคืนเดียวกัน และ PR ไม่ได้แก้ `.github/`) จึงรวมด้วยผลในเครื่องครบทั้ง 19 ขั้นของ `ci.yml` บน head `380cae86` ที่มี main `a46f3429` (API 6,379 ผ่าน, audit 0 ช่องโหว่, Staging CI guard 21 ผ่าน, analyze ไม่มีปัญหา, Flutter 9,377 ผ่าน) ตามความเห็นใน PR #489 ระหว่างตรวจ `main` ขยับสามครั้ง ทุกครั้งรวม `main` เข้า branch แล้วรันใหม่: PR #485 (ภาษาสเปนและโปรตุเกส) แก้ไฟล์หน้าแรกชุดเดียวกัน ชนกันสามไฟล์ (`apps/mobile/README.md`, `web/index.html`, `web/site/copy.js`) เก็บไว้ทั้งสองฝั่ง และเติมคำแปลสเปนกับโปรตุเกสของข้อความใหม่ คำอธิบายเว็บ และข้อความตอนโหลดให้สองงานเข้ากัน, PR #491 (บันทึกในไฟล์นี้) ไม่ชน, PR #490 (จำกัดยอดขายแพ็กเกจ) ชนเฉพาะบันทึกใน `apps/mobile/README.md` เก็บไว้ทั้งสองฝั่ง รอบแรก ๆ ขั้นเทสต์ของแอปล้มสองครั้งเพราะเครื่องหน่วยความจำไม่พอ (มีงานชุดอื่นรันเทสต์พร้อมกัน ไม่มีเทสต์ข้อไหนตก) และรอบหนึ่งมีเทสต์หน้าตัดคลิป 1 ข้อตกแบบสุ่มตอนเครื่องหนัก (ไฟล์นั้นงานนี้ไม่ได้แตะ รันเดี่ยวผ่าน 35/35 สองรอบ) จึงไม่นับรอบนั้นและรันใหม่ทั้งชุดจนผ่านครบ merge commit `a7792f1b` มีไฟล์เท่ากับ head ที่ตรวจ ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **เว็บไซต์ Staging:** build จาก `a7792f1b` ในโฟลเดอร์สะอาด (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `9d99e0f0`) พร้อมไฟล์ `_headers` ราว 12:33 น. วันที่ 4 ธ.ค. 2026 ตามเวลาไทย ก่อนอัปโหลดเว็บเสิร์ฟ deployment `d015b318` ที่ build จาก `51bb5a94` (PR #485 อัปโหลดโดยงานอีกชุด) ซึ่งรวมอยู่ใน commit นี้แล้ว `staging.postdee.link`, `postdee-web-staging.pages.dev` และ `9d99e0f0.postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `ae04660e968ca9e7` ตรงกับที่ build (เดิม `8b60f2945db712a9`) `site/copy.js`, `site/site.css`, `site/site.js`, `manifest.json` และ `flutter_bootstrap.js` ที่ `staging.postdee.link` ตรงกับที่ build หน้า `/`, `/app/` และ `tokushoho` ที่ `postdee-web-staging.pages.dev` ตรงกับไฟล์ที่ build ส่วนที่ `staging.postdee.link` ต่างเฉพาะการซ่อนที่อยู่อีเมลที่ Cloudflare ใส่ให้เอง (ลิงก์อีเมลกับสคริปต์ถอดรหัส) เหมือนเดิม `/`, `/app/` และ `main.dart.js` ของทั้งสองโฮสต์มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ใน bundle มี API แค่ `postdee-api-staging.onrender.com` เว็บรุ่นนี้มีโค้ดฝั่งแอปของ PR #490 ติดมาด้วยเพราะอยู่บน `main` แล้ว (เว็บไม่ขายแพ็กเกจ และโค้ดนั้นอ่านค่าจากคำตอบเดิมของ API จึงไม่ต้องรอ API รุ่นใหม่)
- **ตรวจในเบราว์เซอร์:** `staging.postdee.link/app/` พร้อมแถบ STAGING ไม่มี error ใน console: ตอนเปิดหน้าเห็นข้อความ "กำลังโหลด…" ก่อนแอปขึ้น แท็บเขียนว่า "เข้าสู่ระบบ | PostDee Staging" จอ 1440x900 ฝั่งซ้ายมีโลโก้ห้าช่องทางรวม Threads กับประโยคห้าช่องทาง ใต้บรรทัดข้อกำหนดมีบรรทัดช่วยเหลือพร้อมที่อยู่อีเมล จอแคบ (กว้าง 800) มีแถวโลโก้ห้าช่องทางกับบรรทัดช่วยเหลือ จำลองมือถือ Android (375x812) เห็นบรรทัด "ตัดคลิปและสมัครแพ็กเกจทำได้ในแอปมือถือ" ปุ่ม "ดาวน์โหลดแอปจาก Google Play" และบรรทัดช่วยเหลือถัดลงไป เปลี่ยนเป็นภาษาสเปนแล้วแท็บเป็น "Iniciar sesión | PostDee Staging" ข้อความใหม่ทุกบรรทัดเป็นภาษาสเปน (ปุ่ม "Descarga la app en Google Play") ข้อความตอนโหลดตรวจด้วยการรันบล็อกและสคริปต์จากหน้าที่เสิร์ฟจริงครบทุกภาษา (ไทย อังกฤษ เวียดนาม ฟิลิปปินส์ ญี่ปุ่น สเปน โปรตุเกส และภาษาที่ไม่รู้จักได้ภาษาอังกฤษ) หน้าแรก `/` ภาษาสเปน: คำอธิบายเว็บเปลี่ยนเป็นประโยคภาษาสเปน และแท็กแชร์ชี้ไปที่ไอคอนของเว็บจริง เสร็จแล้วคืนค่าภาษาและขนาดจอของเบราว์เซอร์ตามที่พบ ส่วนข้อความ "อินเทอร์เน็ตช้า" หลัง 10 วินาที ตรวจกับ build ของ branch ในเครื่องก่อน merge
- **ไม่ได้ทำ:** ไม่แตะ Production (`postdee.app` ยังเป็นหน้าเข้าสู่ระบบเดิมจนกว่าเจ้าของจะอนุมัติ และ bundle ที่เสิร์ฟอยู่ยังไม่มีงานของ PR #479, #484 และ #489) ไม่แตะ API, environment, Firebase, R2, DNS หรือการตั้งค่า Cloudflare ไม่ได้สร้าง APK ไม่ได้กดปุ่ม Google Play หรือลิงก์อีเมลบน Staging (เปิดแอปหรือเว็บอื่น)
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เปิดในเบราว์เซอร์ของโทรศัพท์จริง (ที่ตรวจคือการจำลองมือถือ Android ในเบราว์เซอร์คอมพิวเตอร์) ยังไม่ได้ดูว่าลิงก์อีเมลเปิดแอปอีเมลจริงได้ ยังไม่ได้ดูหน้าตาการ์ดแชร์ลิงก์ในแอปแชต (ไอคอนในแท็กชี้ไปที่ `postdee.app`) ยังไม่ได้ดูธีมมืด หน้าเข้าสู่ระบบภาษาโปรตุเกสยังไม่ได้เปิดดูบนจอ (มีเทสต์กับข้อความตอนโหลดที่ตรวจแล้ว) คำแปลสเปนและโปรตุเกสของบรรทัดใหม่ยังไม่มีเจ้าของภาษาตรวจ เหมือนคำแปลส่วนอื่นของสองภาษานี้ รายการย่อยจากการตรวจหน้า (การซูมบนมือถือ และกรอบโฟกัสที่จาง) ยังไม่ได้ทำเพราะเจ้าของยังไม่ได้สั่ง

## API Staging และเว็บไซต์ Staging: ภาษาสเปนและภาษาโปรตุเกส (บราซิล) เลือกได้เฉพาะ Staging (PR #485) — 4 ธันวาคม 2026

- **ที่มา:** เจ้าของอยากเพิ่มภาษาสเปน (ละตินอเมริกา) และภาษาโปรตุเกส (บราซิล) โดยให้ดูบน Staging ก่อนตัดสินใจเปิดจริง ("โอเคถ้างั้นเริ่มทำเลย") แอปลงทะเบียน `es` ("Español") และ `pt` ("Português (Brasil)") แบบ `selectable: AppConfig.isStagingBuild` จึงเลือกได้เฉพาะแอป Staging และเว็บ Staging ส่วนแอปและเว็บ Production ยังไม่เห็น แปลข้อความของแอปครบทุกข้อความ (แปลด้วยเครื่องพร้อมอภิธานศัพท์ ยังไม่ผ่านเจ้าของภาษา) รวมชื่อเดือนและวัน สรุปนโยบายความเป็นส่วนตัวและข้อกำหนดในแอป ชื่อประเทศ การแจ้งเตือน หน้าร้าน และหน้าแรกของเว็บ ไม่ได้เปิดประเทศใหม่ (รายชื่อประเทศของเบอร์โทร นโยบาย SMS ของ Firebase และราคาใน Play ไม่เปลี่ยน) ไม่มี migration และไม่มี environment variable ใหม่
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run [47174027155](https://github.com/NOI56/PostDeeMobile/actions/runs/47174027155) ของ PR จบ `startup_failure` ไม่มี job เหมือน branch อื่นในคืนเดียวกัน และ PR ไม่ได้แก้ `.github/`) จึงรวมด้วยผลในเครื่องครบทั้ง 19 ขั้นของ `ci.yml` บน head `4e352952` ที่มี main `a5b8073c` (API 6,204 ผ่าน, audit 0 ช่องโหว่, Staging CI guard 21 ผ่าน, analyze ไม่มีปัญหา, Flutter 9,300 ผ่าน) ตามความเห็นใน PR #485 รอบ API test แรกบน head นี้เสีย worker หนึ่งตัวเพราะหน่วยความจำหมด (ไดรฟ์ C: เต็ม) จึงรันซ้ำบน head เดิมแล้วผ่านครบ ระหว่างตรวจรอบแรก (head `44a5b333`) `main` ได้ PR #484 ที่มีข้อความใหม่หนึ่งข้อความ จึงรวม `main` เข้า branch แปลข้อความนั้น แล้วรันครบใหม่ทั้งชุด merge commit `51bb5a94` มีไฟล์เท่ากับ head ที่ตรวจ ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **API Staging:** deploy [`dep-dc8rrvgn74is73b4iuv0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc8rrvgn74is73b4iuv0) จาก `51bb5a94` Live เวลา 02:09 น. วันที่ 4 ธ.ค. 2026 ตามเวลาไทย (19:09 UTC วันที่ 3 ธ.ค.) ก่อนหน้านี้รัน `f7760e47` (PR #470, `dep-dc8hurdg1s2s73a29kq0`) migration: พบ 58 รายการ ไม่มีรายการค้าง ตรวจแล้ว: `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ที่ไม่ได้ล็อกอินได้ 401 หน้าร้านที่ไม่มีอยู่ตอบตามภาษาเบราว์เซอร์: `es-MX` เป็น "No se encontró la página de la tienda", `pt-BR` เป็น "Página da loja não encontrada", `ja` เป็นภาษาญี่ปุ่น และ `*` ยังเป็นภาษาอังกฤษ พร้อม `Vary: Accept-Language` และ `no-store` log หลังเริ่มระบบไม่มี error หรือ warning
- **เว็บไซต์ Staging:** build จาก `51bb5a94` ในโฟลเดอร์สะอาด (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `d015b318`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `c77a94a4` ที่ build จาก `67d5558f` (PR #484) ซึ่งรวมอยู่ใน commit นี้แล้ว `staging.postdee.link`, `postdee-web-staging.pages.dev` และ `d015b318.postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 `8b60f2945db712a9…` ตรงกับ build ส่วน `/` และ `main.dart.js` มี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow` (หลังอัปโหลดไม่กี่วินาทีสองโดเมนหลักยังส่งไฟล์เดิม แล้วเปลี่ยนเป็นไฟล์ใหม่เอง)
- **ตรวจในเบราว์เซอร์:** หน้าแรก `staging.postdee.link` มี "Español" และ "Português (Brasil)" ในเมนูภาษา เลือก Español แล้วทั้งหน้าเป็นภาษาสเปน (`lang="es-419"`) ไม่มี error ใน console `/app/` แสดงหน้าเข้าสู่ระบบภาษาสเปนพร้อมแถบ STAGING เมนูภาษาของแอปมีทั้งสองภาษา เลือก Português (Brasil) แล้วหน้าเปลี่ยนเป็นภาษาโปรตุเกส ไม่มี error ใน console ลิงก์เก่า `/#/calendar` ยังพาไป `/app/#/calendar` (เมื่อยังไม่ล็อกอินแอปแสดงหน้าเข้าสู่ระบบ)
- **ไม่ได้ทำ:** ไม่แตะ Production (API Production ยังรัน `d9128a4e` ซึ่งยังไม่รู้จัก `es`/`pt`, `postdee.app` และแอป Production ยังซ่อนสองภาษานี้) ไม่แตะ environment, Firebase, R2, DNS หรือการตั้งค่า Cloudflare ไม่ได้สร้างหรือติดตั้ง APK (Pixel_8 และ POCO ต้องถามเจ้าของก่อน) ไม่ได้เปิดประเทศใหม่
- **ยังไม่ได้พิสูจน์:** ยังไม่มีเจ้าของภาษาตรวจคำแปลทั้งสองภาษา ยังไม่ได้ดูบนมือถือจอเล็กของจริง ยังไม่ได้ดูในแอป Staging บนโทรศัพท์ (ต้องใช้ APK Staging รุ่นใหม่) ยังไม่ได้ดูการแจ้งเตือนภาษาสเปนหรือโปรตุเกสบนเครื่องจริง ยังไม่ได้ล็อกอินด้วยบัญชีจริงบนเว็บ Staging หลังอัปโหลด

## เว็บไซต์ Staging: หน้าเข้าสู่ระบบและหน้าเอกสารอ่านง่ายขึ้น (PR #484) — 4 ธันวาคม 2026

- **ที่มา:** กลุ่มที่สองจากการตรวจหน้า `postdee.app/app/` (ข้อ 7–11 เรื่องอ่านง่ายสบายตา) เจ้าของสั่ง "เริ่มเลย": (7) บรรทัดเหนือปุ่ม บรรทัดใต้ปุ่ม และบรรทัดข้อกำหนด/นโยบายบนหน้าเข้าสู่ระบบของเว็บใหญ่ขึ้นจาก 12 เป็น 14 px และสีเข้มขึ้น แอปมือถือยัง 12 px (8) หน้าต่างเข้าสู่ระบบด้วยอีเมลกว้างเท่าการ์ดเข้าสู่ระบบ (400 px จากเดิมราว 280 px ยังหดตามจอมือถือ) หัวข้อตัวหนา และตอนสร้างบัญชีมีบรรทัด "อย่างน้อย 6 ตัวอักษร" ใต้ช่องรหัสผ่าน (9) เว็บจอแคบมีแถวโลโก้ 4 ช่องทางเหนือการ์ด (10) หน้าข้อกำหนดการใช้บริการและนโยบายความเป็นส่วนตัวแสดงหัวข้อตัวหนา ย่อหน้า และรายการแบบมีจุดนำ แทนตัวหนังสือก้อนเดียว ข้อความในเอกสารไม่เปลี่ยนแม้แต่ตัวเดียว (มีเทสต์ยืนยันว่าแยกแล้วต่อกลับได้เท่าเดิมทุกภาษา) (11) หน้าต่างเตี้ย ฝั่งซ้ายของจอกว้างตัดโลโก้ช่องทางออกก่อน แล้วตัดย่อหน้า ที่เหลือเลื่อนได้พร้อมโลโก้ PostDee จึงไม่ทับกันและไม่ถูกตัด ข้อ 8 และ 10 เปลี่ยนในแอปมือถือด้วย ข้อ 7, 9 และ 11 มีเฉพาะบนเว็บ ไม่มี environment variable ใหม่ ไม่ได้แก้ API
- **CI:** GitHub Actions ยังเริ่มไม่ได้ (run [47154322562](https://github.com/NOI56/PostDeeMobile/actions/runs/47154322562) ของ PR จบ `startup_failure` ไม่มี job เหมือน branch อื่นในวันเดียวกัน และ PR ไม่ได้แก้ `.github/`) จึงรวมด้วยผลในเครื่องครบทั้ง 19 ขั้นของ `ci.yml` บน head `11a6c8c0` ที่มี main `1ff3052c` (API 6,169 ผ่าน, audit 0 ช่องโหว่, Staging CI guard 21 ผ่าน, Flutter 9,268 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #484 ระหว่างตรวจรอบแรก (ผ่านครบ 19 ขั้นบน head `dc0e7053`) `main` ได้ PR #483 (ภาษาญี่ปุ่นในทุก build และเปิดตลาดญี่ปุ่น) เข้ามา ซึ่งแก้ข้อความเอกสารกฎหมาย ข้อความภาษาญี่ปุ่น และเทสต์เอกสารชุดเดียวกัน จึงรวม `main` เข้า branch (ชนกันเฉพาะบันทึกใน `apps/mobile/README.md` เก็บไว้ทั้งสองฝั่ง โค้ดกับเทสต์รวมกันได้เอง) แล้วรันครบใหม่ทั้งชุด merge commit `67d5558f` มีไฟล์เท่ากับ head ที่ตรวจ ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **เว็บไซต์ Staging:** build จาก `67d5558f` ในโฟลเดอร์สะอาด (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `c77a94a4`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ deployment `0dac576a` ที่ build จาก `1ff3052c` (PR #483 อัปโหลดโดยงานอีกชุด) ซึ่งรวมอยู่ใน commit นี้แล้ว `staging.postdee.link`, `postdee-web-staging.pages.dev` และ `c77a94a4.postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `cbecf7fe189b5f5d` ตรงกับที่ build (เดิม `d9fc3e165910c616`) `site/copy.js`, `site/site.css`, `site/site.js`, `manifest.json` และ `flutter_bootstrap.js` ที่ `staging.postdee.link` ตรงกับที่ build หน้า `/`, `/app/` และ `tokushoho` ที่ `postdee-web-staging.pages.dev` ตรงกับไฟล์ที่ build ส่วนที่ `staging.postdee.link` ต่างเฉพาะการซ่อนที่อยู่อีเมลที่ Cloudflare ใส่ให้เอง (ลิงก์อีเมลกับสคริปต์ถอดรหัส) เหมือนเดิม `/`, `/app/` และ `main.dart.js` ของทั้งสองโฮสต์มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ใน bundle มี API แค่ `postdee-api-staging.onrender.com`
- **ตรวจในเบราว์เซอร์:** `staging.postdee.link/app/` พร้อมแถบ STAGING ไม่มี error ใน console: หน้าเข้าสู่ระบบจอกว้าง (ภาษาญี่ปุ่นที่เบราว์เซอร์จำไว้) บรรทัดใต้ปุ่มและบรรทัดข้อกำหนดตัวใหญ่ขึ้น กด "เข้าสู่ระบบด้วยอีเมล" แล้วหน้าต่างกว้างเท่าการ์ด หัวข้อตัวหนา โหมดเข้าสู่ระบบไม่มีบรรทัดบอกความยาวรหัสผ่าน สลับเป็นสร้างบัญชีแล้วมีบรรทัดนี้ใต้ช่องรหัสผ่าน กดลิงก์ข้อกำหนดการใช้บริการแล้วเห็นหัวข้อตัวหนา รายการมีจุดนำและย่อหน้าเว้นระยะ (รายชื่อประเทศมีญี่ปุ่นตาม PR #483) เปลี่ยนเป็นภาษาไทยแล้วดูที่ 900x420: ฝั่งซ้ายเหลือหัวข้อกับข้อดี 3 ข้อ ไม่ทับโลโก้ PostDee และที่ 375 px: มีแถวโลโก้ 4 ช่องทางระหว่างคำโปรยกับการ์ด เสร็จแล้วตั้งภาษากลับเป็นญี่ปุ่นตามที่พบ ส่วนจอ 1440, 1024x500, 900x420 ภาษาฟิลิปปินส์ และหน้าข้อกำหนดภาษาไทยตั้งแต่ต้นจนจบ ตรวจกับ build ของ branch ในเครื่องก่อน merge
- **ไม่ได้ทำ:** ไม่แตะ Production (`postdee.app` ยังเป็นหน้าเข้าสู่ระบบเดิมจนกว่าเจ้าของจะอนุมัติ และ bundle ที่เสิร์ฟอยู่ยังไม่มีงานของ PR #479 กับ #484) ไม่แตะ API, environment, Firebase, R2, DNS หรือการตั้งค่า Cloudflare ไม่ได้สร้าง APK
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ล็อกอินหรือสร้างบัญชีจริงบนเว็บ Staging หลังอัปโหลด (ขั้นตอนล็อกอินไม่ได้แก้ แก้เฉพาะหน้าตาหน้าต่าง) ยังไม่ได้ดูหน้าต่างอีเมลและหน้าเอกสารในแอปมือถือบนเครื่องจริง ยังไม่ได้ดูธีมมืด ภาพที่ถ่ายบน Staging ถ่ายตอนแผงเบราว์เซอร์ถูกซ่อน จึงมีโลโก้ตอนโหลดค้างจาง ๆ ในภาพ ซึ่งไม่เกิดเมื่อเปิดหน้าจริง ข้อเสนอกลุ่มที่สามจากการตรวจหน้า (ลิงก์ช่วยเหลือ ปุ่มดาวน์โหลดแอป ไอคอน Threads ชื่อแท็บ ข้อความตอนโหลด) ยังไม่ได้ทำ

## เว็บไซต์ Staging: หน้าเข้าสู่ระบบของเว็บชัดขึ้นสำหรับคนที่เพิ่งเข้ามา (PR #479) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของให้ตรวจหน้า `postdee.app/app/` ว่าควรปรับตรงไหนให้ใช้ง่ายและสบายตา แล้วสั่ง "เริ่มลงมือแก้เลย" สำหรับกลุ่มที่ทำให้สับสน 6 ข้อ: (1) บรรทัดใต้ปุ่มภาษาไทยเคยบอกว่า "เชื่อมบัญชีครั้งเดียว" ซึ่งไม่ตรงกับภาษาอังกฤษ เปลี่ยนเป็น "ยังไม่มีบัญชี? ใช้ปุ่มด้านบนได้เลย เริ่มใช้ฟรี" (2) หัวข้อจอกว้างเป็น "เข้าสู่ระบบหรือสมัครใช้ฟรี" เพราะปุ่ม "เริ่มใช้ฟรี" ของหน้าแรกพามาที่หน้านี้ (3) มีเมนูเปลี่ยนภาษาบนหน้าเข้าสู่ระบบของเว็บ (4) มีลิงก์ "กลับหน้าแรก" และโลโก้ที่กดกลับหน้าแรกได้ เปิดในแท็บเดิม (5) บรรทัดเหนือปุ่มเป็น "บัญชีเดียวใช้ได้ทั้งบนเว็บและแอปมือถือ" และซ่อนบนจอกว้างที่ฝั่งซ้ายบอกเรื่องเดียวกันอยู่แล้ว (6) ชื่อเอกสารภาษาไทยเป็น "ข้อกำหนดการใช้บริการ" ชื่อเดียวทุกที่ แถบลิงก์กับเมนูภาษามีเฉพาะบนเว็บ แอปมือถือไม่มี แต่ข้อความข้อ 1, 5 และ 6 เปลี่ยนในแอปมือถือด้วย ไม่มี environment variable ใหม่ ไม่ได้แก้ API
- **CI:** GitHub Actions เริ่มไม่ได้ (run [47128657754](https://github.com/NOI56/PostDeeMobile/actions/runs/47128657754) ของ PR จบ `startup_failure` ไม่มี job เหมือน branch อื่นในวันเดียวกัน และ PR ไม่ได้แก้ `.github/`) จึงรวมด้วยผลในเครื่องครบทั้ง 19 ขั้นของ `ci.yml` บน head `466c2bda` ที่มี main `fdca38de` (API 6,169 ผ่าน, audit 0 ช่องโหว่, Staging CI guard 21 ผ่าน, Flutter 9,210 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #479 ระหว่างตรวจรอบแรก `main` ได้ PR #478 (หน้าแรก) เข้ามา จึงรวม `main` เข้า branch (ชนกันเฉพาะบันทึกใน `.agents/skills/postdee-ui-design/references/web.md` เก็บไว้ทั้งสองฝั่ง) แล้วรันครบใหม่ทั้งชุด merge commit `84e5a635` มีไฟล์เท่ากับ head ที่ตรวจ ยังค้างรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน
- **เว็บไซต์ Staging:** build จาก `84e5a635` ในโฟลเดอร์สะอาด (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `418a72cc`) พร้อมไฟล์ `_headers` ก่อนอัปโหลดเว็บเสิร์ฟ build ของ `349c97dd` (PR #478) ซึ่งรวมอยู่ใน commit นี้แล้ว `staging.postdee.link` และ `postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `2449d2b7fae9352a` ตรงกับที่ build (เดิม `a39892edf19a2056`) `site/copy.js`, `site/site.css`, `site/site.js`, `manifest.json` และ `flutter_bootstrap.js` ที่ `staging.postdee.link` ตรงกับที่ build หน้า `/` และ `/app/` ที่ `postdee-web-staging.pages.dev` ตรงกับ `index.html` ที่ build `/`, `/app/` และ `main.dart.js` ของทั้งสองโฮสต์มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY` ใน bundle มี API แค่ `postdee-api-staging.onrender.com`
- **ตรวจในเบราว์เซอร์:** `staging.postdee.link/app/` แสดงหน้าเข้าสู่ระบบใหม่พร้อมแถบ STAGING: ลิงก์ "กลับหน้าแรก" กับเมนูภาษาอยู่มุมขวาบน หัวข้อ "เข้าสู่ระบบหรือสมัครใช้ฟรี" บรรทัดใต้ปุ่มใหม่ และลิงก์ "ข้อกำหนดการใช้บริการ" ไม่มี error ใน console กด "กลับหน้าแรก" แล้วไปที่ `/` ในแท็บเดิม หน้าแรกไม่โหลดโค้ดแอป ไม่มีแถบเลื่อนแนวนอน และยังแสดงปุ่ม "เข้าสู่ระบบ" กับ "เริ่มใช้ฟรี" ตาม PR #478 เมนูภาษามีไทย English Tiếng Việt Filipino (Tagalog) และ 日本語 เลือก English แล้วทั้งหน้าเปลี่ยนเป็นอังกฤษ แล้วสลับกลับเป็นไทย จอแคบ 375 px แถบอยู่ด้านบนสุด มีบรรทัด "บัญชีเดียวใช้ได้ทั้งบนเว็บและแอปมือถือ" เปิด `/#/calendar` ใหม่แล้วไปที่ `/app/` และแสดงหน้าเข้าสู่ระบบ ส่วนจอ 1440, 900x420 และ 600 px ภาษาฟิลิปปินส์ และการกดโลโก้กลับหน้าแรก ตรวจกับ build ของ branch ในเครื่องก่อน merge
- **ไม่ได้ทำ:** ไม่แตะ Production (`postdee.app` ยังเป็นหน้าเข้าสู่ระบบเดิมจนกว่าเจ้าของจะอนุมัติให้อัปโหลด) ไม่แตะ API, environment, Firebase, R2, DNS หรือการตั้งค่า Cloudflare ไม่ได้สร้าง APK
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ล็อกอินด้วยบัญชีจริงบนเว็บ Staging หลังอัปโหลด (ปุ่มล็อกอินและป๊อปอัปไม่ได้แก้) ยังไม่ได้ดูหน้าเข้าสู่ระบบในแอปมือถือบนเครื่องจริง (ข้อความเปลี่ยนสองบรรทัดกับชื่อเอกสาร) ยังไม่ได้ดูธีมมืด ข้อเสนอกลุ่มที่เหลือจากการตรวจหน้า (ตัวหนังสือสีเทาเล็ก หน้าต่างล็อกอินด้วยอีเมลแคบ จอเตี้ยตัดเนื้อหา ลิงก์ช่วยเหลือ ปุ่มดาวน์โหลดแอป ไอคอน Threads) ยังไม่ได้ทำ

## เว็บไซต์ Staging: หน้าแรกแสดงปุ่ม "เข้าสู่ระบบ" กับทุกคน (PR #478) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของถามว่าทำไมหน้าแรกเขียน "เปิดแอป" ทั้งที่เว็บทั่วไปเขียนว่าเข้าสู่ระบบ แล้วสั่ง "เปลี่ยนเลย" เดิมคนที่ยังล็อกอินค้างในเบราว์เซอร์เห็น "เปิดแอป" แทน "เข้าสู่ระบบ" และ "เริ่มใช้ฟรี" 4 จุด ตอนนี้ทุกคนเห็น "เข้าสู่ระบบ" กับ "เริ่มใช้ฟรี" เหมือนกัน คนที่ล็อกอินค้างไว้กดแล้วเข้าหน้าหลักที่ `/app/` ได้เลย ไม่มี environment variable ใหม่ ไม่ได้แก้ API
- **CI:** GitHub Actions เริ่มไม่ได้ (run [47122743132](https://github.com/NOI56/PostDeeMobile/actions/runs/47122743132) ของ PR จบ `startup_failure` ไม่มี job) จึงรวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `77a7000f` ที่มี main `f75af20a` (API 6,169 ผ่าน, audit 0 ช่องโหว่, Staging CI guard 21 ผ่าน, Flutter 9,200 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #478 merge commit `349c97dd` มีไฟล์เท่ากับ head ที่ตรวจ
- **เว็บไซต์ Staging:** build จาก `349c97dd` ในโฟลเดอร์สะอาด อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `ab5d8767`; รอบแรก `3826a205` เป็นไฟล์ชุดเดียวกันแต่ใส่ป้าย commit ผิด จึงอัปโหลดซ้ำด้วยป้ายที่ถูก) `main.dart.js` SHA-256 ขึ้นต้น `a39892edf19a2056` เท่ากับรอบก่อน ไฟล์หน้าแรก (`index.html`, `site/*`, `manifest.json`) ที่ `staging.postdee.link` และ `postdee-web-staging.pages.dev` ตรงกับที่ build (หน้า HTML ของ `staging.postdee.link` ต่างเฉพาะลิงก์อีเมลติดต่อสองจุดที่ระบบป้องกันอีเมลของโดเมนเข้ารหัสไว้) พร้อม `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
- **ตรวจในเบราว์เซอร์:** ใส่ค่าล็อกอินจำลองในเบราว์เซอร์แล้วเปิด `staging.postdee.link/` ปุ่มที่เห็นคือ "เข้าสู่ระบบ" และ "เริ่มใช้ฟรี" 4 ปุ่ม ไม่มีคำว่า "เปิดแอป" ไม่มี error ใน console (ลบค่าจำลองแล้ว)
- **ไม่ได้ทำ:** ไม่แตะ API, environment, Firebase, R2, DNS หรือการตั้งค่า Cloudflare ไม่ได้สร้าง APK

## เว็บไซต์ Staging: หน้าแรกแบบเว็บไซต์ที่ `/` และย้ายแอปไปที่ `/app/` (PR #474) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของบอกว่าเว็บดูเหมือนแอปมือถือ อนุมัติแบบตัวอย่างแล้วสั่ง "เริ่มทำหน้าแรกเลย" หน้าแรกเป็น HTML ธรรมดา 4 ภาษา (ไทย อังกฤษ เวียดนาม ฟิลิปปินส์) มีหัวข้อหลัก ภาพหน้าจอคอมกับมือถือ ช่องทาง 5 แห่ง 3 ขั้นตอน ฟีเจอร์ แพ็กเกจพร้อมราคาอ้างอิงไทย คำถามที่พบบ่อย และลิงก์เอกสารกฎหมาย แอปย้ายไปอยู่ที่ `/app/` ลิงก์เก่าแบบ `/#/...` ส่งต่อไป `/app/#/...` ไม่มี environment variable ใหม่ ไม่ได้แก้ API
- **CI:** GitHub Actions เริ่มไม่ได้ (run [47108470766](https://github.com/NOI56/PostDeeMobile/actions/runs/47108470766) ของ PR จบ `startup_failure` ไม่มี job เหมือน branch อื่น) จึงรวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `bb4a82e8` ที่มี main `fe2c25fe` (API 6,169 ผ่าน, audit 0 ช่องโหว่, Staging CI guard 21 ผ่าน, Flutter 9,199 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #474 merge commit `1f8909fb` มีไฟล์เท่ากับ head ที่ตรวจ
- **เว็บไซต์ Staging:** build จาก `1f8909fb` ในโฟลเดอร์สะอาด อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `c271b497`) `main.dart.js` SHA-256 ขึ้นต้น `a39892edf19a2056` เท่ากับรอบก่อนเพราะโค้ดแอปไม่เปลี่ยน ส่วน `site/copy.js`, `site/site.css`, `site/site.js` และ `manifest.json` ที่ `staging.postdee.link` และ `postdee-web-staging.pages.dev` ตรงกับที่ build ทุกไฟล์ หน้า `/` และ `/app/` ที่ `postdee-web-staging.pages.dev` ตรงกับ `index.html` ที่ build ส่วน `staging.postdee.link` ต่างเฉพาะลิงก์อีเมลติดต่อสองจุดที่ระบบป้องกันอีเมลของโดเมนเข้ารหัสไว้และถอดกลับเป็น `mailto:` ในเบราว์เซอร์ `/`, `/app/` และ `main.dart.js` มี `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`
- **ตรวจในเบราว์เซอร์:** `staging.postdee.link/` แสดงหน้าแรกภาษาไทย ไม่โหลดโค้ดแอป ไม่มี error ใน console ไม่มีแถบเลื่อนแนวนอน ปุ่ม "เข้าสู่ระบบ" ชี้ไป `/app/` เปิด `/#/calendar` ใหม่แล้วไปที่ `/app/` และแสดงหน้าเข้าสู่ระบบพร้อมแถบ STAGING ไม่มี error การสลับภาษา ขนาดจอ 1440, 1200, 1024 และ 375 px และปุ่ม "เปิดแอป" สำหรับคนที่ล็อกอินอยู่ ตรวจกับ build เดียวกันในเครื่องก่อน merge
- **ไม่ได้ทำ:** ไม่แตะ Production (`postdee.app`) ไม่แตะ API, environment, Firebase, R2, DNS หรือการตั้งค่า Cloudflare ไม่ได้สร้าง APK
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ล็อกอินด้วยบัญชีจริงจาก `/app/` บนเว็บ Staging (ป๊อปอัปล็อกอินยังเป็นโดเมนเดิม จึงไม่ควรต่างจากเดิม) สมาชิกใหม่ที่สมัครจากเว็บต้องยืนยันเบอร์ในแอปมือถือก่อนได้โพสต์ฟรี 3 โพสต์ต่อเดือน

## API Staging และเว็บไซต์ Staging: แชทกับทีมงานส่งสติกเกอร์ รูปภาพ และเห็นจุดกำลังพิมพ์ (PR #470) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของอนุมัติแบบเมื่อ 3 ธ.ค. ("ตกลง เริ่มเลย" และเลือกสติกเกอร์แบบ 1 น้องดี) แชทกับทีมงานในแอปและแชทช่วยเหลือในหน้าแอดมินได้สามอย่าง ได้แก่ สติกเกอร์น้องดี 8 แบบที่แอปวาดเอง, รูปภาพ (JPEG, PNG หรือ WebP ไม่รับวิดีโอ มือถือย่อด้านยาวเหลือ 1600 px และไม่เกิน 1 MB เซิร์ฟเวอร์ลบ GPS และข้อมูลแฝงก่อนเก็บ ส่งได้ 20 รูปต่อสมาชิกต่อ 24 ชั่วโมง เก็บ 30 วันแล้วแชทขึ้น "รูปหมดอายุแล้ว" ลบทันทีเมื่อลบบัญชี และ Dot ไม่เห็นรูป) และจุดกำลังพิมพ์ทั้งสองฝั่ง ไม่มี environment variable ใหม่
- **Deploy:** [`dep-dc8hurdg1s2s73a29kq0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc8hurdg1s2s73a29kq0) commit `f7760e47` (Merge PR #470) Live 3 ธ.ค. 14:52:52 น. (07:52:52 UTC) ก่อนหน้านี้ Live คือ `d9128a4e` (PR #469, `dep-dc8h4n7lot8c73apcib0`)
- **Migration:** ใช้ `20261203130000_support_chat_media` สำเร็จ (58 migrations, "All migrations have been successfully applied") เพิ่มเวลาพิมพ์ล่าสุดของสองฝั่งใน `SupportThread`, ชนิดข้อความ (`TEXT`, `STICKER`, `IMAGE`) กับรหัสสติกเกอร์ใน `SupportMessage` และตาราง `SupportImage` ให้สติกเกอร์และรูปมีข้อความว่างได้ (ข้อความธรรมดายังต้องยาว 1 ถึง 1000 ตัวอักษร) และเพิ่มเงื่อนไขว่าสติกเกอร์ต้องมีรหัสสติกเกอร์ ข้อความเดิมทั้งหมดผ่านเงื่อนไขใหม่ตอน migrate
- **CI:** GitHub Actions เริ่มไม่ได้ (run [47059215154](https://github.com/NOI56/PostDeeMobile/actions/runs/47059215154) ของ PR จบ `startup_failure` ไม่มี job เหมือน branch อื่น) จึงรวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `e009ec96` ที่มี main `d9128a4e` (API 6,169 ผ่าน, audit 0 ช่องโหว่, Flutter 9,193 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #470 ชุดเทสต์ API ที่รันพร้อมงานอื่นของเครื่องมีเทสต์จับเวลา 1 ถึง 2 ตัวในส่วนที่ PR ไม่ได้แก้ล้มสองรอบ รอบที่บันทึกเป็นหลักฐานรันด้วย `--maxWorkers=2` และผ่านทั้งหมด merge commit มีไฟล์เท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`), `GET /posts` และ `GET /support/chat` ไม่ล็อกอินได้ 401, `POST /support/chat/typing`, `POST /support/chat/images` และ `POST /admin/api/support/thread-state` ไม่ล็อกอินได้ 401, `GET /admin/stickers/hello.svg` ได้ 200 `image/svg+xml` และรหัสที่ไม่มีได้ 404, log เริ่มระบบปกติ (`publisher=postproxy`, `Free plan publisher: postpeer`, group cleanup `dry_run`) ไม่มี error หรือ warning, `Proxy chain shape` resolved 2 ตรงกับ `cf-connecting-ip` 2
- **เว็บไซต์ Staging:** build จาก `f7760e47` ในโฟลเดอร์สะอาด อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `858b4244`) `staging.postdee.link` และ `postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `a39892edf19a2056` ตรงกับที่ build พร้อม `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow` ทั้ง `/` และ `main.dart.js` ไฟล์ชี้ไป API Staging เท่านั้นและมีรูปสติกเกอร์ หน้าเข้าสู่ระบบเปิดได้พร้อมแถบ STAGING ไม่มี error ใน console
- **ไม่ได้ทำ:** ไม่แตะ Production หรือ environment ไม่ได้สร้าง APK
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ส่งสติกเกอร์ ส่งรูป หรือดูจุดกำลังพิมพ์บนมือถือจริงและบนเว็บด้วยบัญชีจริง (ตรวจแล้วเฉพาะเทสต์ ภาพจากเทสต์ และหน้าแอดมินใน browser preview) ส่วนการลบรูปเมื่อครบ 30 วันเพิ่งเริ่มนับจากรูปแรกที่ส่ง เจ้าของต้องแก้แบบฟอร์ม Data safety ใน Play Console เองตามขั้นตอนใน `docs/PLAY_STORE_LISTING.md` ก่อนปล่อยฉบับที่มีรูปขึ้น store

## API และเว็บไซต์ Staging: ลบไฟล์อัปโหลดที่ไม่ได้ใช้ และอัปโหลดคลิปใหม่ตอนส่งถ้าไฟล์เดิมถูกลบ (PR #469) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่ง "เริ่มทำให้ฉันเลย" กับข้อ ก6 ของผลตรวจรอบ 4: ไฟล์คลิปที่อัปโหลดแล้วแต่ไม่ได้ผูกกับโพสต์ใดค้างอยู่ในที่เก็บไฟล์ตลอดไป PR #469 ให้ระบบปล่อยไฟล์ที่อัปโหลดเสร็จแล้วไม่ถูกใช้เกินราว 8 วันเข้าคิวลบ และให้แอปอัปโหลดคลิปใหม่เองตอนกดส่ง ถ้าไฟล์เดิมของฉบับร่างถูกลบไปแล้ว
- **Deploy:** [`dep-dc8h4n7lot8c73apcib0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc8h4n7lot8c73apcib0) commit `d9128a4e` (Merge PR #469) Live 3 ธ.ค. 13:57:01 น. (06:57:01 UTC); ก่อนหน้านี้ Live คือ `79d414e1` (PR #465, `dep-dc88l359el5s73ffodp0`)
- **Migration:** ใช้ `20261203120000_managed_upload_session_completed_index` สำเร็จ (57 migrations, "All migrations have been successfully applied") เพิ่มดัชนีให้การค้นไฟล์อัปโหลดที่เสร็จแล้ว ไม่แก้ข้อมูลเดิม
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure` ไม่มี job เหมือน branch อื่น); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` (API 6,131 ผ่าน, audit 0 ช่องโหว่, Flutter 9,171 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #469
- **ตรวจหลัง deploy:** `/health` และ `/ready` 200; log เริ่มระบบปกติ (`PostDee API listening on port 10000`) ไม่มี error; รอบกวาดครั้งแรก 07:07 UTC ขึ้น `Unused uploads released { count: 983 }` คือไฟล์ทดสอบเก่าที่ค้างบน Staging ถูกปล่อยเข้าคิวลบ
- **เว็บไซต์ Staging:** build จาก `d9128a4e` (ค่า `staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN` ว่าง) อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `fcfc738d`) พร้อมไฟล์ `_headers`; `staging.postdee.link` และ `postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `fb40ab2a513ef1e6` (เดิม `357fb4bb…` จาก `79d414e1`) พร้อม `cache-control: no-cache`, `x-robots-tag: noindex, nofollow` และ `x-frame-options: DENY`; ใน bundle มี API แค่ `postdee-api-staging.onrender.com`; หน้าเข้าสู่ระบบเปิดได้ มีแถบ STAGING ไม่มี error ใน console
- **ไม่ได้ทำ:** ไม่แตะ environment; ยังไม่ได้ลองฉบับร่างที่ไฟล์ถูกลบแล้วกดส่งบนมือถือจริงหรือบนเว็บ (ต้องใช้บัญชีจริง)

## API Staging เว็บไซต์ Staging และแอป 12303: ชุดแก้ผลตรวจรอบ 4 ที่เหลือ (PR #465) — 3 ธันวาคม 2026

- **ที่มา:** งานเดียวกับหัวข้อถัดลงไป (เจ้าของอนุมัติล่วงหน้าเฉพาะงานคืนนี้: "ไล่ทำอันนี้ต่อให้เสร็จครบทุกอย่างเลยอะไรที่คุณต้องขออนุมัติฉันอนุมัติล่วงหน้าเลยนะ") PR #465 รวมผลตรวจรอบ 2 ถึง 4 ที่เหลือ: โพสต์ของสมาชิกที่จ่ายเงินไม่ต้องรอโพสต์ของสมาชิกฟรี (ก2), ผู้ให้บริการโพสต์ปฏิเสธโพสต์ของคนหนึ่งไม่หยุดโพสต์ของคนอื่น และขอให้เชื่อมต่อใหม่หลังปฏิเสธ 5 ครั้งเท่านั้น (config 7), ลบโพสต์ที่ขึ้นแล้วอย่างน้อย 1 ช่องทางจะเก็บโพสต์ไว้และตอบ `409 POST_ALREADY_PUBLISHED` (ก7), แจ้งเตือน "โพสต์ไม่สำเร็จ" ของสมาชิกฟรีครั้งเดียวเมื่อพลาดจริง (ต14), เลือกรูปหน้าร้านบนเว็บได้ (ก3), แจ้งเตือนที่มาตอนแอปอยู่เบื้องหลังเข้ารายการในแอป (ก4), วันที่นัดโพสต์ถูกต้องข้ามช่วงเปลี่ยนเวลาออม (ก5) และข้อแก้ย่อยตามบันทึกใน `docs/history/README-history.md`; ไม่มี schema, migration หรือ environment variable ใหม่
- **Deploy:** [`dep-dc88l359el5s73ffodp0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc88l359el5s73ffodp0) commit `79d414e1` (Merge PR #465) Live 3 ธ.ค. 04:17:24 น. (2 ธ.ค. 21:17:24 UTC); ก่อนหน้านี้ Live คือ `f2163995` (PR #463, `dep-dc87uj6k1f9s73fu1ukg`)
- **Migration:** ไม่มีใหม่ (56 migrations)
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure` ไม่มี job เหมือน branch อื่น); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `86436c39` ที่มี main `f2163995` (API 6,123 ผ่าน, audit 0 ช่องโหว่, Flutter 9,162 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #465; merge commit มี tree เท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`); ไม่ล็อกอินได้ 401 ตามที่ควร และ `POST /ai-edits/prepare` ได้ 410; log เริ่มระบบปกติ (`publisher=postproxy`, `Free plan publisher: postpeer`); `Proxy chain shape` resolved 2 ตรงกับ `cf-connecting-ip` 2; ไม่มี error หรือ warning ใน log ตั้งแต่ 19:30 UTC ถึงก่อนเริ่ม Production
- **เว็บไซต์ Staging:** build จาก `79d414e1` อัปโหลดขึ้น Cloudflare Pages `postdee-web-staging` (deployment `4f133c81`); `staging.postdee.link` และ `postdee-web-staging.pages.dev` เสิร์ฟ `main.dart.js` SHA-256 ขึ้นต้น `357fb4bbc5dfd249` พร้อม `cache-control: no-cache` และ `x-robots-tag: noindex, nofollow`; หน้าเข้าสู่ระบบเปิดได้ ไม่มี error ใน console
- **แอป:** APK Staging 12303 (build-number 8303, x86_64 debug) จาก `79d414e1` sha256 `5ee2b40540f0908926b26545046b9194be71f08e5c0d8fb84dd46539ce7afee0` เก็บที่ `E:\PostDeeBuild\apk-12303`; ติดตั้งบน emulator Pixel_8 ด้วยตัวอัปเดตที่รักษาข้อมูล (ก่อนติดตั้งเครื่องยังเป็น 12302 ของงานนี้ hash ตรง จึงไม่มีงานอื่นใช้เครื่องอยู่); ล็อกอินและฉบับร่างยังอยู่, หน้าแจ้งเตือนเปิดได้ (ว่าง เพราะเครื่องนี้ไม่มี push), ปฏิทินโหลดปกติ, เปิดฉบับร่างในหน้าสร้างโพสต์และบันทึกร่างได้ ("บันทึกร่างในเครื่องแล้ว"); hash ของแอปที่ติดตั้งยังเป็น 12303 หลังตรวจ
- **ไม่ได้ทำ:** ไม่แตะ environment; ไม่ได้โพสต์จริงหรือทดสอบ push จริง
- **ยังไม่ได้พิสูจน์:** แจ้งเตือนที่มาตอนแอปอยู่เบื้องหลัง (ก4) และฉบับร่างที่จำชุดบัญชี (ส1) บนมือถือจริง; การโพสต์จริงผ่านผู้ให้บริการโพสต์กับกฎ 403 ใหม่; ร้านทดสอบบน Staging ยังมีปุ่มอีเมลที่เพิ่มไว้ตอนตรวจ ส3

## API Staging: หน้าแอดมินชุด 3 (PR #462) และชุดแก้ผลตรวจรอบ 4 ชุดแรก (PR #463) — 3 ธันวาคม 2026

- **ที่มา:** เจ้าของสั่งให้ทำงานที่ค้างให้ครบระหว่างนอน (อนุมัติล่วงหน้าเฉพาะงานคืนนี้): PR #462 หน้าแอดมินชุด 3 (ค้นหาสมาชิกแบบละเอียดและส่งออก CSV, โน้ตภายในของสมาชิก, ประวัติการทำงานของแอดมินรวมที่เดียว) และ PR #463 ชุดแก้ผลตรวจรอบ 4 ข้อหลัก: ฉบับร่างและชุดคลิปจำชุดบัญชีที่เลือก (ส1), ลบบัญชีที่ค้างงานของเจ้าของเกิน 2 ชั่วโมงตอบ `409 ACCOUNT_DELETION_NEEDS_REVIEW` แทนการค้าง (ส2), หน้าร้านที่มีปุ่มอีเมลหรือเบอร์โทรเปิดแก้ไขได้อีกครั้ง (ส3), อัปโหลดบนเน็ตช้าไม่หมดเวลาถ้ายังมีความคืบหน้า (ก1) และรายชื่อประเภทข้อผิดพลาดในระบบเฝ้าระวังครบ (ต9)
- **Deploy:** [`dep-dc87uj6k1f9s73fu1ukg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc87uj6k1f9s73fu1ukg) commit `f2163995` (Merge PR #463 ซึ่งมี PR #462 `9b57b985` อยู่ด้วย) Live 3 ธ.ค. 03:29:21 น. (20:29:21 UTC 2 ธ.ค.); ก่อนหน้านี้ Live คือ `c00ae518` (PR #460, `dep-dc85rou8bjmc73ch3o4g`); PR #461 (แก้จากการเดินทดสอบบน POCO) อยู่ใน main ก่อนหน้าแล้วและขึ้นมาพร้อมกันรอบนี้
- **Migration:** ใช้ `20261203100000_admin_notes_action_log` สำเร็จ (56 migrations, "All migrations have been successfully applied"): ดัชนี `User(createdAt, id)`, ตาราง `AdminMemberNote` และ `AdminActionLog` (ลบตามสมาชิก) และคัดลอกประวัติประกาศ สวิตช์ Dot และการตั้งค่าต้นทุนล่าสุดเข้าบันทึกการทำงาน
- **CI:** GitHub Actions เริ่มไม่ได้ (run ของทั้งสอง PR และ branch อื่นจบ `startup_failure` ไม่มี job); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml`: PR #462 บน head `17837b24` (API 6,017 ผ่าน, audit 0 ช่องโหว่, Flutter ข้ามตามที่ออกแบบเพราะแก้แค่ `apps/api/` กับเอกสาร) และ PR #463 บน head `3a02f104` ที่มี main `9b57b985` (API 6,075 ผ่าน, audit 0 ช่องโหว่, Flutter 9,102 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นในแต่ละ PR; merge commit มีโค้ดเท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`); `GET /auth/me`, `GET /posts`, `GET /account/deletion-readiness` และ `POST /admin/api/directory/search` ไม่ล็อกอินได้ 401; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, group cleanup `dry_run`, listening ปกติ ไม่มี error; `Proxy chain shape` resolved 2 ตรงกับ `cf-connecting-ip` 2
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์ในขั้นนี้

## API Staging: หน้าแอดมิน "รายได้" "การเติบโต" และ "ตรวจสุขภาพระบบ" (PR #460) — 3 ธันวาคม 2026

- **ที่มา:** ชุดที่ 2 ของงานทำเว็บแอดมินให้ครบ ต่อจากหน้า "ต้นทุนและกำไร" (PR #456) ที่เจ้าของสั่งให้ไล่ทำทีละชุด งานค้างอยู่ในแชตอื่น เจ้าของสั่ง "เริ่มไล่แก้เลย" จึงทำต่อจนจบ: เพิ่มหน้าอ่านอย่างเดียว 3 หน้า ได้แก่ "รายได้" (เจ้าของระบบเท่านั้น, `POST /admin/api/revenue/report`) ประมาณรายได้ต่อเดือนจากแพ็กเกจที่ใช้อยู่ตามราคาอ้างอิงที่บันทึกในหน้าต้นทุนและกำไร พร้อมชุดบัญชีเสริม รอบบิลที่จะถึง แพ็กเกจที่เพิ่งสิ้นสุด และสิทธิ์ทดลองที่กลายเป็นการซื้อ; "การเติบโต" (`POST /admin/api/growth/report`) สมัครใหม่ การใช้งาน แนวโน้มรายวัน 30 หรือ 90 วัน ขั้นการเริ่มใช้งาน และสมาชิกตามสัปดาห์ที่สมัคร; และ "ตรวจสุขภาพระบบ" (`POST /admin/api/health/report`) ตรวจ 10 รายการว่ามีอะไรค้างหรือล้มเหลว พร้อมผลการส่งตามช่องทาง อ่านจากฐานข้อมูลของ PostDee เท่านั้น ไม่เรียกผู้ให้บริการภายนอก; เจ้าของระบบเห็น 14 หน้า ผู้ดูอย่างเดียวเห็น 12 หน้า; รายละเอียดใน `docs/ADMIN_CONSOLE.md` หัวข้อ "Revenue page", "System health page" และ "Growth page"
- **Deploy:** [`dep-dc85rou8bjmc73ch3o4g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc85rou8bjmc73ch3o4g) commit `c00ae518` (Merge PR #460) Live 3 ธ.ค. 01:06:59 น. (2026-12-02 18:06:59 UTC); ก่อนหน้านี้ Live คือ `d17b17fb` (PR #457, `dep-dc84avjm8hqs73e4ubtg`); ระหว่างนั้น main ได้แค่บันทึก Staging (PR #458, #459) กับงานนี้
- **Migration:** ไม่มีใหม่ (55 migrations, "No pending migrations to apply"); ไม่มีตารางหรือ environment variable ใหม่
- **CI:** GitHub Actions เริ่มไม่ได้ (run `46935505621` ของ branch นี้จบ `startup_failure` ไม่มี job เหมือน branch อื่น); รวมด้วยผลในเครื่องครบทุกขั้นของงาน Backend API บน head `790feff2` ที่มี main `cecfd1dd` (API 5,869 ผ่าน, audit 0 ช่องโหว่) ตามความเห็นใน PR #460; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ `apps/api/` กับเอกสาร; merge commit มีโค้ดเท่ากับ head ที่ตรวจ; ชุดทดสอบของแอดมินรวมชุดฐานข้อมูลบน PostgreSQL 18 ชั่วคราว (`adminRevenueDatabase`, `adminGrowthDatabase`, `adminHealthDatabase` และชุดเดิม) ผ่าน 30 ไฟล์ 314 ข้อ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอินได้ 401; `POST /admin/api/revenue/report`, `/admin/api/growth/report` และ `/admin/api/health/report` ไม่ล็อกอินได้ 401; `/admin/assets/admin-revenue.js`, `admin-growth.js` และ `admin-health.js` 200 (`text/javascript`) และชื่อไฟล์ที่ไม่ตรงรูปแบบได้ 404; หน้า `/admin` โหลดไฟล์หน้าใหม่ครบ; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ, `Proxy chain shape` resolved 2 ตรงกับ `cf-connecting-ip` 2 ไม่มี error
- **ตรวจก่อน deploy:** เปิดหน้าจริงในเบราว์เซอร์กับข้อมูลจำลอง (`admin:preview`) ที่ความกว้าง 1280 และ 390 px: ทั้ง 3 หน้าแสดงครบ ไม่มี error ใน console และไม่มีแถบเลื่อนแนวนอน; ตัวอย่างของผู้ดูอย่างเดียวไม่มีเมนู "ต้นทุนและกำไร" และ "รายได้"
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์; ไม่มี APK ใหม่ (งานนี้เป็นเว็บแอดมินอย่างเดียว แอปมือถือไม่เปลี่ยน)
- **ยังไม่ได้พิสูจน์:** การเปิด 3 หน้านี้บน Staging ด้วยบัญชีเจ้าของจริงและข้อมูลจริงของ Staging (ต้องล็อกอิน Google ของเจ้าของ); หน้า "รายได้" ใช้ราคาเริ่มต้นและขึ้นคำเตือนจนกว่าเจ้าของจะบันทึกราคาจริงในหน้า "ต้นทุนและกำไร"

## API Staging: ดูยอดวิวย้อนหลัง 90 วัน (PR #457) — 2 ธันวาคม 2026

- **ที่มา:** เจ้าของขอช่วงเวลาที่ยาวกว่า 7 และ 30 วัน แล้วสั่ง "เพิ่ม 90 วันเลย" (PR #457): `GET /post-stats/summary` และ `GET /post-stats/posts` รับ `range=90d` (เทียบกับ 90 วันก่อนหน้า), คำตอบสรุปมีช่องใหม่ `ranges` บอกช่วงที่เซิร์ฟเวอร์ตอบได้ แอปจึงโชว์ปุ่ม "90 วัน" เฉพาะเมื่อเซิร์ฟเวอร์รองรับ; ระบบยังอ่านยอดของแต่ละโพสต์ถึง 30 วันหลังโพสต์เหมือนเดิม เพราะผู้ให้บริการโพสต์หยุดอัปเดตตัวเลขหลังจากนั้น; Threads เรียงหลัง Facebook ในรายการแยกตามแอป
- **Deploy:** [`dep-dc84avjm8hqs73e4ubtg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc84avjm8hqs73e4ubtg) commit `d17b17fb` (Merge PR #457) Live 2 ธ.ค. 23:22:46 น. (16:22:46 UTC); ก่อนหน้านี้ Live คือ `597509d5` (PR #456 หน้าต้นทุนและกำไรของแอดมิน, `dep-dc83pv49v7es7381ovk0`)
- **Migration:** ไม่มีใหม่ (55 migrations, "No pending migrations to apply")
- **CI:** GitHub Actions เริ่มไม่ได้ (run ของ branch นี้และ branch อื่นจบ `startup_failure` ไม่มี job); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `cff447c8` ที่มี main `597509d5` (API 5,779 ผ่าน, audit 0 ช่องโหว่, Flutter 9,020 ผ่าน, analyze ไม่มีปัญหา) ตามความเห็นใน PR #457; merge commit มีโค้ดเท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` และ `GET /post-stats/summary?range=90d` ไม่ล็อกอินได้ 401; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ ไม่มี error; `Proxy chain shape` resolved 2 ตรงกับ `cf-connecting-ip` 2
- **แอป:** ยังไม่ได้ build APK ที่มีปุ่ม 90 วัน; มือถือ POCO เป็น 10306 จาก main `e59ca671` (ตรวจบนเครื่องแล้ว 22:33 น.: รูปปกในโพสต์ยอดวิวสูงสุดขึ้นจริง กดแล้วเปิดรายละเอียดโพสต์ และประโยคบอกว่านับอะไรแสดงทั้งหน้าหลักและหน้าสถิติ)
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์
- **ยังไม่ได้พิสูจน์:** ปุ่ม 90 วันบนมือถือจริงกับข้อมูล Staging

## API Staging: หน้าแอดมิน "ต้นทุนและกำไร" สำหรับเจ้าของระบบ (PR #456) — 2 ธันวาคม 2026

- **ที่มา:** เจ้าของอยากให้เว็บแอดมินครบเครื่องและคำนวณได้ว่าต้นทุนต่อคนตอนนี้เท่าไร แล้วสั่งให้ไล่ทำทีละชุด ชุดแรก (PR #456) เพิ่มหน้า "ต้นทุนและกำไร" ที่เห็นเฉพาะเจ้าของระบบ: เจ้าของกรอกยอดบิลรายเดือนจริงครั้งเดียว ระบบแบ่งตามการใช้ที่บันทึกไว้ แล้วแสดงต้นทุนรวม ต้นทุนต่อสมาชิก รายได้สุทธิประมาณการ กำไร จุดคุ้มทุน จำนวนชุดบัญชีที่ใช้เทียบกับที่รวมในค่าเหมา และสมาชิกที่ต้นทุนสูงสุด 20 อันดับ; เส้นทางใหม่ `POST /admin/api/costs/report` และ `POST /admin/api/costs/settings` (เจ้าของเท่านั้น) และจุดต่อขยายสำหรับเพิ่มหน้าแอดมินใหม่ (`adminExtensions.ts`, `web/admin-<name>.js`); รายละเอียดใน `docs/ADMIN_CONSOLE.md` หัวข้อ "Cost and profit page"
- **Deploy:** [`dep-dc83pv49v7es7381ovk0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc83pv49v7es7381ovk0) commit `597509d5` (Merge PR #456) Live 2 ธ.ค. 22:46:31 น. (15:46:31 UTC); ก่อนหน้านี้ Live คือ `e59ca671` (PR #454, `dep-dc831b40916s738mcl80`); ระหว่างนั้น main ได้แค่บันทึก Staging (PR #455) กับงานนี้
- **Migration:** ใช้ `20261202120000_admin_cost_settings` สำเร็จ (55 migrations, "All migrations have been successfully applied"): สร้างตาราง `AdminCostSetting` ตารางเดียว เก็บยอดที่เจ้าของกรอก ไม่มีข้อมูลสมาชิก และไม่แก้ตารางเดิม
- **CI:** GitHub Actions เริ่มไม่ได้ (run `46917884217` `startup_failure` ไม่มี job เหมือน branch อื่นในวันเดียวกัน); รวมด้วยผลในเครื่องครบทุกขั้นของงาน Backend API บน head `7ef4736d` ที่มี main `908b4beb` (API 5,777 ผ่าน, audit 0 ช่องโหว่) ตามความเห็นใน PR #456; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ `apps/api/` กับเอกสาร; merge commit มีโค้ดเท่ากับ head ที่ตรวจ; รอบแรกของชุดทดสอบล้ม 1 ข้อที่จับเวลา 30 มิลลิวินาทีใน `src/modules/account/prismaOwnerOperationCoordinator.test.ts` (ไฟล์ที่งานนี้และ main ไม่ได้แตะ รันเดี่ยวผ่าน 8 จาก 8 รอบ) จึงรันครบทุกขั้นใหม่ตั้งแต่ต้นและผ่านทั้งหมด; ชุดทดสอบฐานข้อมูลของแอดมินบน PostgreSQL 18 ชั่วคราว (`adminCostDatabase` 5, `adminDatabase` 8, `adminUsageDatabase` 11, `adminAccountDeletionDatabase` 4) ผ่าน 28 ข้อ และ `prisma migrate diff` ไม่พบส่วนต่างระหว่างฐานข้อมูลที่ migrate แล้วกับ schema
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอินได้ 401; `POST /admin/api/costs/report` และ `/admin/api/costs/settings` ไม่ล็อกอินได้ 401; `/admin/assets/admin-costs.js` 200 (`text/javascript`) และชื่อไฟล์ที่ไม่ตรงรูปแบบได้ 404; หน้า `/admin` โหลดไฟล์หน้าใหม่; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ, `Proxy chain shape` resolved 2 ไม่มี error หรือ warning
- **ตรวจก่อน deploy:** เปิดหน้าจริงในเบราว์เซอร์กับข้อมูลจำลอง (`admin:preview`) ที่ความกว้าง 1280 และ 390 px: รายงาน กรอกยอด ตรวจทาน บันทึก ป้าย "ขาดทุน" เฉพาะลูกค้าจ่ายเงิน ไม่มี error ใน console และ token ของผู้ดูแลระดับดูอย่างเดียวได้ 403
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์; ไม่มี APK ใหม่ (งานนี้เป็นเว็บแอดมินอย่างเดียว แอปมือถือไม่เปลี่ยน); ไม่มี environment variable ใหม่ (`ADMIN_COST_RATES_JSON` ยังใช้กับหน้ารายงานเท่านั้น)
- **ยังไม่ได้พิสูจน์:** การเปิดหน้านี้บน Staging ด้วยบัญชีเจ้าของจริงและข้อมูลจริงของ Staging (ต้องล็อกอิน Google ของเจ้าของ); ยังไม่มีการกรอกยอดบิลจริง หน้านี้จึงใช้ค่าเริ่มต้นและขึ้นคำเตือนจนกว่าเจ้าของจะบันทึก

## API Staging: รูปปกในโพสต์ยอดวิวสูงสุด กดเปิดโพสต์ได้ และประโยคบอกว่านับอะไร (PR #454) — 2 ธันวาคม 2026

- **ที่มา:** เจ้าของให้เลือกเองว่าระบบยอดวิวควรปรับอะไร แล้ว "ทำให้ฉันหน่อย" (PR #454): `GET /post-stats/posts` ส่ง `thumbnailUrl` ของแต่ละโพสต์ (ลิงก์ชั่วคราวไปยังรูปปกเล็กที่เซิร์ฟเวอร์เก็บไว้ ไม่ใช่รูปหน้าปกหรือวิดีโอ) เซ็นเฉพาะไฟล์ในโฟลเดอร์ของเจ้าของบัญชี ถ้าเซ็นไม่ได้หรือช้ากว่า 1.5 วินาทีจะไม่ส่งช่องนี้แต่ยังแสดงโพสต์; ตัวเซ็นลิงก์ย้ายไป `apps/api/src/modules/posts/optionalPreviewUrl.ts` ใช้ร่วมกับ `GET /posts` และ `GET /posts/:id` พฤติกรรมเดิม
- **Deploy:** [`dep-dc831b40916s738mcl80`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc831b40916s738mcl80) commit `e59ca671` (Merge PR #454) Live 2 ธ.ค. 21:53:54 น. (14:53:54 UTC); ก่อนหน้านี้ Live คือ `01934f86` (PR #451, `dep-dc81q217lnhs738lltk0`); ระหว่างนั้น main ได้บันทึก Staging (PR #452) และหน้าสถิติฝั่งแอป (PR #453) ซึ่งไม่แตะ API
- **Migration:** ไม่มีใหม่ (54 migrations, "No pending migrations to apply"); อ่านคอลัมน์ `Post.thumbnailS3Key` ที่มีอยู่แล้ว
- **CI:** GitHub Actions เริ่มไม่ได้ (ไม่มี run เกิดขึ้นสำหรับ branch นี้ และ run ล่าสุดของ branch อื่นกับ main เป็น `startup_failure`); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `2df5afa4` ที่มี main `5da1e401` (API 5,706 ผ่าน, audit 0 ช่องโหว่, Flutter 9,013 ผ่าน) ตามความเห็นใน PR #454; merge commit มีโค้ดเท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` และ `GET /post-stats/posts?range=7d` ไม่ล็อกอินได้ 401; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ ไม่มี error หรือ warning
- **แอป:** เตรียม APK 10306 (sha256 `bc8f0980…9600`) จาก main `e59ca671` ไว้ที่ `E:\PostDeeBuild\apk-10306` ยังไม่ได้ติดตั้งลงมือถือ (รอเจ้าของอนุมัติ); มือถือ POCO ยังเป็น 10305 จาก main `5da1e401`
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์
- **ยังไม่ได้พิสูจน์:** รูปปกจริงในหน้าสถิติและการกดเปิดโพสต์บนมือถือจริง

## API Staging: ดูยอดวิวแยกตามบัญชี (PR #451) และคำตอบแชตช่วยเหลือเรียงตามข้อความ (PR #444) — 2 ธันวาคม 2026

- **ที่มา:** เจ้าของถามว่าสมาชิกที่มีหลายบัญชีดูยอดวิวของ "บัญชี 2" ได้ไหม แล้วสั่ง "เพิ่มให้หน่อย" (PR #451): `GET /post-stats/summary` และ `GET /post-stats/posts` รับ `accountSet` (1..10) แบบไม่บังคับ ตอบกลับพร้อม `accountSet` ที่เลือก และโพสต์ในอันดับมี `accountSet` ของตัวเอง; โพสต์ที่ไม่มีชุดบัญชี (ก่อน 27 พ.ย.) นับเป็นชุดบัญชีหลักตามปฏิทิน; ค่าไม่ถูกต้องได้ `400 INVALID_POST_STATS_ACCOUNT_SET`; ไม่ส่ง `accountSet` ได้ผลรวมทุกบัญชีเหมือนเดิม (การ์ดหน้าแรก)
- **Deploy:** [`dep-dc81q217lnhs738lltk0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc81q217lnhs738lltk0) commit `01934f86` (Merge PR #451) Live 2 ธ.ค. 20:30:13 น. (13:30:13 UTC); ก่อนหน้านี้ Live คือ `a5b0495f` (PR #437); โค้ด API ระหว่างสองรุ่นเปลี่ยนแค่สถิติโพสต์ (#451) และร้านเก็บแชตช่วยเหลือที่เก็บคำตอบไว้หลังข้อความที่ตอบ (#444, merge `bf03a085`) ซึ่งขึ้น Staging ในรอบนี้ด้วย
- **Migration:** ไม่มีใหม่ (54 migrations, "No pending migrations to apply"); ตัวกรองอ่าน `Post.accountSet` ที่มีอยู่แล้ว
- **CI:** GitHub Actions เริ่มไม่ได้ (run `46888926108` `startup_failure` ไม่มี job); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `5ddc03c3` ที่มี main `aa96bee4` (API 5,705 ผ่าน, audit 0 ช่องโหว่, Flutter 9,007 ผ่าน) ตามความเห็นใน PR #451; merge commit มีโค้ดเท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` และ `GET /post-stats/summary?range=7d&accountSet=2` ไม่ล็อกอินได้ 401; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ, `Proxy chain shape` resolved 2 ไม่มี error หรือ warning
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์; ไม่ได้สร้าง APK ใหม่ ตัวเลือกบัญชีในหน้าสถิติจะเห็นในแอปรุ่นถัดไป
- **ยังไม่ได้พิสูจน์:** หน้าสถิติกับข้อมูลจริงของบัญชีที่มี 2 ชุดบัญชีขึ้นไปบนมือถือจริง (Staging ทดสอบมีชุดบัญชีเดียว)

## โพสต์จริงทดสอบการตัดและเรนเดอร์แบบเร็ว (PR #442) — 2 ธันวาคม 2026

- **ผล:** PASS ทั้ง 2 โพสต์ ครบ 4 รายการบนแพลตฟอร์ม เจ้าของเปิดดูใน TikTok และ YouTube Studio แล้วยืนยันว่า "เห็นครบ เล่นได้"
- **อนุมัติ:** เจ้าของสั่ง "โพสต์ทดสอบเลย" ส่งเฉพาะ TikTok แบบร่างใน TikTok (`INBOX_DRAFT`) และ YouTube Shorts แบบส่วนตัว (Private) ไม่มีโพสต์สาธารณะ
- **แอป:** POCO M6 Pro, Staging APK 10300 (sha256 `0aebcc745fd7d97b…5efc`) จาก main `bbe1440f` ซึ่งรวม PR #442 (ตัดตอนส่งด้วยทางเร็ว + Media3 render), #441 (ไฟล์ไม่เกิน 1080p) และ #443 (อัปโหลด 3 ส่วนพร้อมกัน); API Staging `a5b0495f` (`dep-dc7ihvafngtc73ed76n0`), ผู้ส่งต่อ PostProxy
- **บัญชี:** Staging Pro, เครดิตโพสต์ 250 → 246 (4 รายการ นับครั้งเดียว)
- **โพสต์ A — ตัดอัตโนมัติแบบคัดลอกตรง:** คลิปทดสอบ 1080x1920 30 FPS คงที่ ยาว 10:20 (sha256 `31b94629…`) ตัดอัตโนมัติ TikTok 0:00–9:59.5 และ YouTube 0:00–2:59.5 แคปชั่น "STAGING TEST PostDee 2026-12-02 A copy trim" กดส่ง 13:09:49 → PostDee รับแล้ว 13:10:23 (34 วินาที: ตัดไม่ถึง 20 วินาที อัปโหลด 85 MB); webhook `platform_post.published` 13:11:07 และ 13:13:01 น.
- **โพสต์ B — Media3 render:** คลิปทดสอบแนวนอน 1920x1080 เฟรมเรตไม่คงที่ ยาว 1:00 (sha256 `1f6010c1…`) แคปชั่น "STAGING TEST PostDee 2026-12-02 B landscape render" กดส่ง 13:12:41 → รับแล้ว 13:13:59 (78 วินาที: ไฟล์ TikTok ราว 30 วินาที ไฟล์ 9:16 เติมขอบดำของ YouTube ราว 30 วินาที อัปโหลด 95 MB); webhook `platform_post.published` 13:15:07 และ 13:16:02 น.
- **ก่อนหน้านี้:** เช้าวันเดียวกันบน APK 10284 (FFmpeg) การตัดคลิป 9:59.5 + 2:59.5 ชุดเดียวกันใช้ราว 5 นาทีก่อนเริ่มอัปโหลด
- **เก็บกวาด:** คลิปทดสอบลบออกจากมือถือแล้ว เจ้าของลบร่างใน TikTok 2 รายการและวิดีโอส่วนตัวใน YouTube 2 รายการเอง
- **ยังไม่ได้ทดสอบ:** Instagram Reels, Facebook Reels และ Threads ด้วยไฟล์จากทางเร็วหรือ Media3; คลิปตัดอัตโนมัติจากคลิปที่ถ่ายจากกล้อง (เฟรมเรตไม่คงที่) ไป TikTok ซึ่งยังใช้ FFmpeg ตามที่ออกแบบ; ไม่แตะ Production

## API Staging: อัปเดต websocket-driver แก้ช่องโหว่ร้ายแรง (PR #437) — 2 ธันวาคม 2026

- **ที่มา:** `npm audit --omit=dev --omit=optional --audit-level=high` เริ่มล้มทุก PR เพราะประกาศช่องโหว่ใหม่ระดับ critical ของ `websocket-driver` <=0.7.5 (GHSA-c4gv-fww2-jp3r, GHSA-v36f-rjg3-3v46, GHSA-9g4r-f5gq-qjrr) ที่มาจาก `firebase-admin` → `@firebase/database` → `faye-websocket`; API ไม่ได้เปิด websocket ให้ลูกค้าเชื่อม จึงเสี่ยงจริงต่ำ แก้เฉพาะ `apps/api/package-lock.json` (`websocket-driver` 0.8.3, `websocket-extensions` 0.3.0)
- **Deploy:** [`dep-dc7ihvafngtc73ed76n0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc7ihvafngtc73ed76n0) commit `a5b0495f` (Merge PR #437) Live 2 ธ.ค. 03:08:53 น. (2026-12-01 20:08:53 UTC); ก่อนหน้านี้ Live คือ `8e228499` (PR #434); ระหว่างนั้น main ได้แค่เอกสาร (PR #438)
- **Migration:** ไม่มีใหม่ ("No pending migrations to apply")
- **CI:** GitHub Actions เริ่มไม่ได้ (run `46733405440` `startup_failure`); ผลในเครื่องครบทุกขั้นของงาน Backend API บน head `957ff9bd` (API 5,691 ผ่าน, audit 0 ช่องโหว่) ตามความเห็นใน PR #437; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แต่ `apps/api/`
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอินได้ 401; log มี `Proxy chain shape` resolved 2 ไม่มี error
- **ไม่ได้ทำ:** Production ยังใช้ `websocket-driver` 0.7.5 จนกว่าเจ้าของอนุมัติ deploy; ไม่แตะ environment หรือเว็บไซต์

## API Staging: เลิกใช้ลายน้ำอัตโนมัติ ข้อกำหนดไม่พูดถึงลายน้ำแล้ว (PR #434) — 2 ธันวาคม 2026

- **ที่มา:** เจ้าของตัดสินใจว่าไม่ต้องมีลายน้ำ และให้เอาเรื่องลายน้ำออกจากแพ็กเกจ (PR #434) ฝั่ง API เปลี่ยนแค่หน้าข้อกำหนดที่สร้างจากเอกสาร (`legalDocuments.generated.ts`): รายการบริการเหลือ "เลือกหน้าปกและพรีวิววิดีโอบนอุปกรณ์" / "Choose a cover and preview the video on your device"
- **Deploy:** [`dep-dc7iahdg1s2s73e2ciq0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc7iahdg1s2s73e2ciq0) commit `8e228499` (Merge PR #434) Live 2 ธ.ค. 02:53:13 น. (2026-12-01 19:53:13 UTC); ก่อนหน้านี้ Live คือ `d7e41d28` (PR #427)
- **Migration:** ไม่มีใหม่ (54 migrations, "No pending migrations to apply")
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure`, run `46724678023` ไม่มี job); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `96e75159` (API 5,691 ผ่าน, mobile 8,847 ผ่าน) ตามความเห็นใน PR #434; merge commit มีโค้ดเท่ากับ head ที่ตรวจ
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอินได้ 401; `/terms` ไม่มีคำว่า "ใส่ลายน้ำ" และฉบับอังกฤษไม่มี "add a watermark"; log มี `Proxy chain shape` resolved 2 ไม่มี error
- **ไม่ได้ทำ:** ไม่แตะ Production (หน้าข้อกำหนดของ Production ยังเป็นฉบับเดิมจนกว่าเจ้าของอนุมัติ deploy), ไม่แตะ environment หรือเว็บไซต์; แอปที่ติดตั้งอยู่เลิกใส่ลายน้ำและเลิกแสดงบรรทัดในแพ็กเกจ Starter หลังอัปเดตแอปเท่านั้น

## API Staging: สีหน้า Store link อ่านง่ายขึ้น 6 แบบ (PR #427) — 2 ธันวาคม 2026

- **ที่มา:** ชุดตรวจหน้า Store link ด้วยเบราว์เซอร์จริง (Playwright + axe-core, `docs/STORE_LINK_BROWSER_CHECKS.md`) พบตัวหนังสือตัดกับพื้นไม่ถึง 4.5:1 ใน 6 แบบ เจ้าของอนุมัติให้ปรับสีเข้มขึ้นเล็กน้อย
- **Deploy:** [`dep-dc7g7ju1egvs73c8gf5g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc7g7ju1egvs73c8gf5g) commit `d7e41d28` (Merge PR #427) Live 2 ธ.ค. 00:30:23 น. (1 ธ.ค. 17:30:23 UTC) แทน `b9482321` (`dep-dc770o8m7kps73df97t0`); โค้ด API ระหว่างสองรุ่นเปลี่ยนเฉพาะหน้า Store link และไฟล์เทสต์ `renderConfig.test.ts`
- **Migration:** ไม่มีใหม่ (54 migrations, "No pending migrations to apply")
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure`, run `46701304454` ไม่มี job); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` บน head `55a96391` ที่มี main `7f9bede8` (API 5,691 ผ่าน, Flutter +8850 ผ่าน, หลักฐานใน PR #427) และชุดตรวจเบราว์เซอร์ 910/910 ผ่าน
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 (database, queue `ok`, `Cache-Control: no-store`); `GET /posts` ไม่ล็อกอินได้ 401; `/profile-fonts/anuphan-regular.ttf` 200; log เริ่มระบบ `publisher=postproxy`, `Free plan publisher: postpeer`, listening ปกติ ไม่มี error; หน้าทดสอบ `/p/cartoon-test-0311` และ `/p/postdee-demo-20261005` ได้ 200 และใช้ป้าย "โปรวันนี้" แบบไม่จาง (สไตล์ใหม่)
- **ไม่ได้ทำ:** ไม่แตะ Production, environment หรือเว็บไซต์; ไม่ได้สร้าง APK ใหม่ ตัวอย่างหน้าร้านในแอปจะเห็นสีใหม่ในแอปรุ่นถัดไป
- **ยังไม่ได้พิสูจน์:** ดูด้วยตาบนมือถือจริง

## Staging ใช้บัญชี PostProxy ร่วมกับ Production, ลิงก์ร้านย้ายออก และเว็บทดสอบย้ายไป `staging.postdee.link` — 1 ธันวาคม 2026

- **ที่มา:** เจ้าของเลือกใช้บัญชี PostProxy แบบเสียเงินบัญชีเดียวกับ Production และลบรหัส TikTok Sandbox (BYOK) ออก (`docs/PRODUCTION.md`, หัวข้อเปิดการโพสต์ 1 ธันวาคม) จากนั้นสั่งย้าย `postdee.link` ไป Production และให้เว็บจริงอยู่ที่ `app.postdee.link`
- **Environment ของ `postdee-api-staging`:**
  - `POSTPROXY_TIKTOK_PRIVATE_ONLY=false` (เดิม `true`) เพราะไม่มีแอป TikTok ของ PostDee ใน PostProxy แล้ว → deploy `dep-dc7646vlk1mc739l60ng` จาก main `57f4cf37` Live 06:00 UTC (13:00 น.)
  - `PUBLIC_STORE_LINK_BASE_URL` เป็นค่าว่าง ลิงก์ร้านของ Staging กลับไปใช้ `https://postdee-api-staging.onrender.com/<slug>` → deploy `dep-dc770o8m7kps73df97t0` จาก main `b9482321` Live 07:01 UTC (14:01 น.); custom domain `postdee.link` และ `www.postdee.link` ย้ายไป `postdee-api` (Production)
- **บัญชี PostProxy:** Staging และ Production ใช้บัญชี Business เดียวกัน ห้ามใส่รหัส BYOK ในบัญชีนี้ระหว่างที่ Production ใช้อยู่; การทดสอบ BYOK ต้องใช้บัญชี PostProxy แยก
- **เว็บทดสอบ:**
  - เพิ่ม `staging.postdee.link` (CNAME proxied → `postdee-web-staging.pages.dev`) ให้โปรเจกต์ Pages `postdee-web-staging` ใน Firebase Staging (authorized domain) และในกฎ CORS `postdee-website-uploads` ของถัง `postdee-staging` ก่อนย้าย
  - ย้าย `app.postdee.link` ไปเว็บ Production (`docs/PRODUCTION.md`) แล้วเอาโดเมนนี้ออกจาก Firebase Staging และจากกฎ CORS ของถัง `postdee-staging`; ตอนนี้ Firebase Staging อนุญาต `localhost`, โดเมนของโปรเจกต์เอง, `postdee-api-staging.onrender.com`, `postdee-web-staging.pages.dev`, `staging.postdee.link` และกฎ CORS อนุญาต `https://staging.postdee.link`, `https://postdee-web-staging.pages.dev`, `http://localhost:5273`
  - `staging.postdee.link` และ `postdee-web-staging.pages.dev` ยังเป็น deployment `fb183353` (`main.dart.js` SHA-256 ขึ้นต้น `6759a33b7d4e6e76`) ไม่ได้อัปโหลดใหม่ในรายการนี้
- **ไม่มี** migration หรือ API ใหม่ในรายการนี้

## เว็บไซต์ Staging อัปเดตเป็น main `57f4cf37` — 1 ธันวาคม 2026

- **ที่มา:** เจ้าของขอให้ดูเว็บไซต์ พบว่า `app.postdee.link` ยังเป็น build วันที่ 29 พ.ย. (deployment `678f72cb`, `main.dart.js` SHA-256 ขึ้นต้น `38e998cd`) จึงขาดงานที่รวมหลังจากนั้น (แพ็กเกจฟรี PR #412, สถิติโพสต์หน้าแรก PR #413, Threads PR #414, ความเห็นผู้ทดสอบ PR #405 และการลบโค้ดตัดต่อ AI) และยังโหลดฟอนต์คำบรรยายของระบบตัดต่อ AI ที่เลิกแล้วราว 1.1 MB ทุกครั้งที่เปิดเว็บ เจ้าของสั่ง "อัปเดตเลย"
- **Source:** main `57f4cf37` (Merge PR #418) ใน worktree สะอาดแบบ detached `E:\PostDeeWork\web-main-57f4cf37`; โค้ดใน `apps/mobile` เท่ากับ `b82edbb3` (PR #415–#418 แก้แต่เอกสาร); Flutter 3.44.1; build เหมือนเดิม (`staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN=` ว่าง) ผ่านใน 75 วินาที; `_headers` เดิม
- **Deploy:** Cloudflare Pages `postdee-web-staging` deployment `fb183353` (อัปโหลดใหม่ 7 จาก 225 ไฟล์); `main.dart.js` บน `app.postdee.link` และ `postdee-web-staging.pages.dev` ตรงกับไฟล์ที่ build (SHA-256 ขึ้นต้น `6759a33b7d4e6e76`); `/` และ `main.dart.js` มี `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`, `x-frame-options: DENY`, `x-content-type-options: nosniff`
- **ตรวจในเบราว์เซอร์:** หน้าเข้าสู่ระบบขึ้นพร้อมแถบ STAGING ไม่มี error ใน console; ฟอนต์ที่โหลดเหลือ Anuphan, Prompt และ MaterialIcons (ฟอนต์คำบรรยายและ BaiJamjuree ไม่โหลดแล้ว)
- **CI:** โค้ดนี้รวมเข้า main ด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` (หลักฐานใน PR #414) เพราะ GitHub Actions เริ่มไม่ได้; `ci.yml` ไม่ build เว็บ การ build ครั้งนี้จึงเป็นการตรวจ compile ฝั่งเว็บ
- **ไม่มี** การเปลี่ยน API, environment, migration, Firebase, DNS หรือการตั้งค่า Cloudflare; ไม่มีเว็บ Production
- **ยังไม่ได้พิสูจน์:** ล็อกอินบัญชีจริงบนเว็บ (เจ้าของล็อกอินเอง) และหน้าหลังล็อกอิน: การ์ดสถิติหน้าแรก, Threads และแพ็กเกจฟรีบนเว็บ

## API Staging: สถิติโพสต์บนหน้าแรก (PR #413) และเปิด `POST_STATS_SYNC` — 1 ธันวาคม 2026

- **ที่มา:** เจ้าของเลือกการ์ดสถิติแบบ ข และสั่งทำทั้ง 3 เรื่องข้ามคืนพร้อมอนุญาตล่วงหน้า ("ไม่ต้องมาขออนุญาตฉัน... อนุญาตล่วงหน้า")
- **Environment (อนุญาตล่วงหน้าโดยเจ้าของ):** `POST_STATS_SYNC=on` บน `postdee-api-staging` เท่านั้น; Production ไม่แตะ
- **Deploy:** [`dep-dc6u6qflk1mc738fha10`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc6u6qflk1mc738fha10) commit `ccf7d2fd` (Merge PR #413) Live 1 ธ.ค. 03:59:44 น. (30 พ.ย. 20:59:44 UTC) แทน `a029b9be`; เกิดจากการแก้ environment ด้านบน
- **Migration:** `20261201100000_post_stats` (เพิ่มคอลัมน์ใน `PlatformPublish` และตาราง `PlatformPublishStatsDay`) applied, 53 migrations
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure`, run `46511615620`); รวมด้วยผลในเครื่องครบทุกขั้นของ `ci.yml` (API 5,644 ผ่าน 0 พัง เมื่อรันเดี่ยว; มือถือ 8,787 ผ่าน, 1 ข้อจับเวลาใน `clip_segmenter_test.dart` ที่ PR นี้ไม่ได้แตะ รันเดี่ยวผ่าน 82/82) หลักฐานใน PR #413
- **ตรวจหลัง deploy:** log เริ่มระบบ `publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, `Free plan publisher: postpeer`; listening ปกติ
- **ยังไม่ได้พิสูจน์:** ตัวเลขจริงจาก PostProxy บนโพสต์ทดสอบ (รอบแรกของ sync หลังเริ่ม 7 นาที), หน้าจอบนมือถือ (APK ใหม่)

## API Staging: ลูกค้าฟรีโพสต์ผ่าน PostPeer (PR #412) และเปิด `SOCIAL_FREE_PLAN_PUBLISHER` — 1 ธันวาคม 2026

- **ที่มา:** PostProxy คิดเงินกลุ่มตลอดอายุแม้ว่าง และถือว่าการวนเชื่อม/ตัดเพื่อเลี่ยงค่าบริการผิดข้อตกลง เจ้าของตัดสินใจให้ลูกค้าฟรี (TikTok, YouTube Shorts) โพสต์ผ่าน PostPeer ลูกค้าที่จ่ายเงินผ่าน PostProxy และอนุญาตล่วงหน้าให้ทำและทดสอบ
- **Deploy 1:** [`dep-dc6tujou01pc73em37qg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc6tujou01pc73em37qg) commit `a029b9be` (Merge PR #412) Live 30 พ.ย. 20:42:13 UTC แทน `310542c1`, สวิตช์ยังปิด; `/health` 200, `/ready` 200, `GET /posts` ไม่ล็อกอิน 401
- **Environment (อนุญาตล่วงหน้าโดยเจ้าของ):** `SOCIAL_FREE_PLAN_PUBLISHER=postpeer` บน Staging เท่านั้น (`POSTPEER_API_KEY` มีอยู่แล้ว ไม่ได้แตะค่า); `POSTPEER_TIKTOK_APP_ID` ไม่ได้ตั้ง (ใช้แอป TikTok ของ PostPeer เอง)
- **Deploy 2:** [`dep-dc6tvi3rjlhs7385kang`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc6tvi3rjlhs7385kang) commit `a029b9be` Live 20:44:19 UTC; log `Free plan publisher: postpeer`; ไม่มี migration
- **CI:** Actions เริ่มไม่ได้ (run `46507625599`); ผลในเครื่องครบทุกขั้น (API 5,589 ผ่าน, มือถือ 8,738 ผ่านทั้งหมด) หลักฐานใน PR #412
- **ยังไม่ได้พิสูจน์:** เชื่อมและโพสต์จริงของลูกค้าฟรีผ่าน PostPeer, การล็อก Instagram/Facebook และการพาไปเชื่อมใหม่หลังซื้อบนมือถือ

## API Staging: ลบกลุ่ม PostProxy ที่ว่างและไม่มีใครใช้เร็วขึ้น (PR #406) — 1 ธันวาคม 2026

- **ที่มา:** PostProxy ตอบเจ้าของเมื่อ 1 ธ.ค. ว่ากลุ่มบัญชีโดนคิดเงินตลอดอายุแม้ไม่มีช่องทางเชื่อมอยู่ (ต่างจากที่หน้าราคาเขียน) และการเชื่อม/ตัดหรือลบ/สร้างกลุ่มวนเพื่อเลี่ยงค่าบริการถือว่าผิดข้อตกลง เจ้าของสั่ง "แก้เลย" ให้ลบกลุ่มที่ว่างและไม่มีใครใช้เร็วขึ้น
- **Deploy:** [`dep-dc6qvhgu01pc739nevng`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc6qvhgu01pc739nevng) commit `310542c1` (Merge PR #406) Live 1 ธ.ค. 00:19:28 น. (30 พ.ย. 17:19:28 UTC) แทน `32ca1ee0` (`dep-dc6jodmc6qcc73cg16l0`); ไม่มีการแก้ environment
- **ของใหม่ฝั่ง API:** กฎ 5 ของการเก็บกวาดกลุ่ม: กลุ่มที่ไม่มีช่องทางที่ PostProxy และชุดนั้นไม่มีบัญชีที่บันทึกไว้ (เริ่มเชื่อมแล้วไม่ทำต่อ หรือยกเลิกทุกช่องทาง) ลบได้เมื่อรอบถัดไปยืนยันว่าว่างจริง ไม่ต้องรอ 14 วัน และไม่มีแจ้งเตือน; ชุดที่ยังมีบัญชีบันทึกไว้ยังรอ 14 วันเหมือนเดิม; กลุ่มที่สร้างแล้วเก็บไม่ได้และลบไม่สำเร็จจะรายงาน (`SOCIAL_POSTPROXY_UNKEPT_GROUP`) ไม่มี migration ใหม่ (`No pending migrations to apply.`, 52 migrations)
- **ผลบน Staging:** Staging ใช้ `SOCIAL_GROUP_CLEANUP=dry_run` จึงแค่เขียน log `SOCIAL_GROUP_CLEANUP_DRY_RUN` ว่าจะลบกลุ่มไหน ไม่ลบจริง
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure` ไม่มี job, run `46471238598`); รวมตามกฎ "When GitHub Actions cannot start at all" ด้วยผลในเครื่องทุกขั้นของงาน Backend ใน `ci.yml` บน head `da57ff69` (ชุดเทสต์ API 5,561 ผ่าน 0 พัง, lint, typecheck, build, prisma validate, audit ผ่าน) หลักฐานอยู่ในคอมเมนต์ของ PR #406 ค้างรัน `ci.yml` บน main หนึ่งรอบเมื่อ Actions กลับมา
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 database/queue `ok` พร้อม `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอิน 401; webhook PostProxy ไม่มีลายเซ็น 401; log เริ่มระบบ `publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, `Proxy chain shape` resolved 2 = `cf-connecting-ip` 2; ไม่มี error
- **ยังไม่ได้ทำ/พิสูจน์:** ยังไม่ได้อ่าน log dry-run รอบชั่วโมงถัดไป; Production ไม่แตะ (ยังไม่ใช้ PostProxy); ไม่มี APK ใหม่

## API Staging: สวิตช์ TikTok "เฉพาะฉัน" (PR #399) — 30 พฤศจิกายน 2026

- **ที่มา:** เจ้าของเตรียมใช้แอป TikTok ของ PostDee กับ PostProxy (BYOK) เพื่อให้หน้าเชื่อม TikTok ขึ้นชื่อ PostDee ระหว่างที่ TikTok ยังไม่ตรวจแอป (รวม Sandbox `PostDee Review Demo`) TikTok รับเฉพาะโพสต์ "เฉพาะฉัน" เจ้าของอนุญาต "Yes, do it" ให้ deploy main และเปิดสวิตช์บน Staging
- **Environment (เจ้าของอนุญาต):** `POSTPROXY_TIKTOK_PRIVATE_ONLY=true` บน `postdee-api-staging` เท่านั้น; Production ไม่แตะ
- **Deploy:** [`dep-dc6jodmc6qcc73cg16l0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc6jodmc6qcc73cg16l0) commit `32ca1ee0` (Merge PR #399) Live 30 พ.ย. 16:06:27 น. (09:06:27 UTC) แทน `913b9d71` (`dep-dc5vpi61egvs73dg21ag`); เกิดจากการแก้ environment ด้านบน
- **ของใหม่ฝั่ง API:** สวิตช์ PR #399 และการเก็บกวาดตามกฎ lint (PR #388/#389) ไม่มี migration ใหม่ (`No pending migrations to apply.`, 52 migrations)
- **CI:** GitHub Actions เริ่มไม่ได้ (`startup_failure` ไม่มี job) ทั้งโปรเจกต์วันนี้; PR #399 รวมตามที่เจ้าของอนุญาตโดยใช้ผลในเครื่องของ `6d9a5a1b` (lint, tsc, build, ชุดเทสต์ API 5,556 ผ่าน 0 พัง)
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 database/queue `ok` พร้อม `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอิน 401; log เริ่มระบบ `publisher=postproxy`, `Social group cleanup startup: mode=dry_run`, `Proxy chain shape` resolved 2 = `cf-connecting-ip` 2; ไม่มี error
- **ยังไม่ได้ทำ/พิสูจน์:** ยังไม่ใส่รหัส Sandbox ใน PostProxy BYOK (เจ้าของวางเอง), ยังไม่ได้เปิดหน้าตั้งค่า TikTok ในแอปเพื่อดูตัวเลือก "เฉพาะฉัน", ยังไม่ได้โพสต์ทดสอบ; ไม่มี APK ใหม่

## เว็บไซต์ Staging แบบหน้าเว็บจริง (PR #379) — 29 พฤศจิกายน 2026

- **ที่มา:** เจ้าของบอกว่าเว็บเหมือนมือถือเกินไป อนุมัติแบบหน้าเว็บ 9 หน้า ("ใช้แบบนี้ เริ่มเลย")
- **Source:** main `bd76ea63` (Merge PR #379) — build จาก worktree `claude/web-native-ui` ที่ tree เดียวกับ main (`2f1e880c`); build เหมือนเดิม (`staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN=` ว่าง) และ `_headers` เดิม
- **Deploy:** Cloudflare Pages `postdee-web-staging` deployment `678f72cb`; `main.dart.js` บน `app.postdee.link` ตรงกับไฟล์ที่ build (SHA-256 ขึ้นต้น `38e998cd26f5175f`), `cache-control: no-cache`, `x-robots-tag: noindex, nofollow`; หน้าเข้าสู่ระบบแบบใหม่ขึ้นปกติ
- **CI:** PR เขียวทั้งสองงานที่ `8f8f5144`; หลังรวม main `4f537451` รันชุดเทสต์มือถือทั้งหมดในเครื่องผ่าน แล้วสั่ง CI บน main หนึ่งรอบ (run `46242266967`)
- **ไม่มี** การเปลี่ยน API, environment หรือ migration
- **ยังไม่ได้พิสูจน์:** ล็อกอินบัญชีจริงบนเว็บแบบใหม่ (เจ้าของล็อกอินเอง), แท็บชุดบัญชีและการเชื่อมช่องทางด้วยข้อมูลจริง

## เว็บไซต์ Staging ระยะที่ 2: สร้างและตั้งเวลาโพสต์จากเว็บ (PR #375) — 29 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง "เริ่มระยะที่ 2"
- **R2:** เจ้าของอนุญาตให้ตั้ง CORS ที่ถัง `postdee-staging` (กฎ `postdee-website-uploads`: PUT จาก `https://app.postdee.link`, `https://postdee-web-staging.pages.dev`, `http://localhost:5273`, header `content-type`, เปิด `ETag`) ถัง Production `postdee` ไม่แตะและไม่มี CORS
- **Source:** branch `claude/web-phase2` commit `7a1f5ced` (มี main `22a60c68` อยู่แล้ว, PR #375 ยังไม่ merge ตอนอัปโหลด); build เหมือนระยะที่ 1 (`staging.local.json`, `POSTDEE_STAGING_BUILD=true`, `SENTRY_DSN=` ว่าง) และ `_headers` เดิม
- **Deploy:** Cloudflare Pages `postdee-web-staging` deployment `57e06fa9` แทนเวอร์ชันระยะที่ 1; ตรวจ `main.dart.js` มีหน้าสร้างโพสต์ใหม่ และ `cache-control: no-cache`; หน้าเข้าสู่ระบบขึ้นไม่มี error ใน console
- **ไม่มี** การเปลี่ยน API, environment หรือ migration
- **ยังไม่ได้พิสูจน์:** อัปโหลดเข้า R2 และสร้างโพสต์จริงจากเว็บ (ต้องให้เจ้าของล็อกอิน), เชื่อมช่องทางจากเว็บในเบราว์เซอร์จริง

## เว็บไซต์ Staging ที่ `app.postdee.link` (Cloudflare Pages, ระยะที่ 1 ดูข้อมูลอย่างเดียว, PR #369) — 29 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอยากให้มีเว็บที่ใช้บัญชีเดียวกับแอป และสั่ง "เตรียมเลย" สำหรับ Staging บน Cloudflare Pages ที่ `app.postdee.link`
- **ที่ตั้ง:** Cloudflare Pages โปรเจกต์ `postdee-web-staging` (บัญชีเดียวกับโซน `postdee.link`) production branch `main`; DNS `app` CNAME → `postdee-web-staging.pages.dev` แบบ proxied; custom domain active ใบรับรองออกแล้ว ใช้ได้ทั้ง `https://app.postdee.link` และ `https://postdee-web-staging.pages.dev`
- **Source:** branch `claude/web-phase1` commit `9a26f1a7` (PR #369 ยังไม่ merge ตอนอัปโหลด ซึ่งมี main `e41993a0` อยู่แล้ว); เว็บนี้ไม่ใช้ API ใหม่ จึงไม่ต้อง deploy API
- **Build:** `flutter build web --release` ด้วย `staging.local.json` + `POSTDEE_STAGING_BUILD=true` + `SENTRY_DSN=` (ว่าง); ชี้ API Staging `postdee-api-staging.onrender.com`; ไฟล์ `_headers` ใส่ `noindex`, `nosniff`, `X-Frame-Options: DENY` และ `Cache-Control: no-cache`
- **Deploy ล่าสุด:** `9d0044b5` (deployment id ขึ้นต้นด้วยค่านี้) สำเร็จ; ก่อนหน้านั้นมี 3 รอบระหว่างแก้ (`69c9ac5a`, `a89c6c23`, `f77bb203`)
- **Firebase:** สร้างเว็บแอป "PostDee Web Staging" ในโปรเจกต์ Staging และเพิ่ม authorized domains `app.postdee.link`, `postdee-web-staging.pages.dev` ในโปรเจกต์ Staging (ผ่าน Chrome ของเจ้าของ ตามที่เจ้าของเลือก)
  - **ผิดพลาดที่ต้องรู้:** ตอนแรกผมเพิ่มสองโดเมนนี้ในโปรเจกต์ Production (`postdee-3c163`) ด้วย เพราะไฟล์ตั้งค่าเว็บเดิมชี้ Production และรอบอัปโหลดแรก (`69c9ac5a`, `a89c6c23`) ก็ยังชี้ Production อยู่ แก้แล้วใน commit `9a26f1a7`; เจ้าของสั่ง "ลบเลย" แล้วผมลบสองโดเมนออกจาก Production แล้ว เหลือ 4 รายการเดิม (`localhost`, `postdee-3c163.firebaseapp.com`, `postdee-3c163.web.app`, `postdee-api.onrender.com`)
- **Cloudflare zone:** ตั้ง Browser Cache TTL ของโซน `postdee.link` เป็น "Respect Existing Headers" (เดิม 4 ชั่วโมง) เพื่อให้เบราว์เซอร์ดึงเว็บเวอร์ชันใหม่ทันทีหลังอัปโหลด; host ที่ผ่าน proxy ในโซนนี้มีแค่ `app` ส่วนลิงก์ร้านที่ `postdee.link` เป็น DNS only จึงไม่ได้รับผล
- **สิทธิ์อัปโหลด:** เครื่องนี้ล็อกอิน Wrangler ด้วยสิทธิ์ `account:read user:read pages:write` เท่านั้น (เจ้าของกด Allow เอง)
- **ตรวจแล้ว:** `/`, `main.dart.js` และ `canvaskit.wasm` ตอบ 200 ทั้งสองโดเมนพร้อม header ที่ตั้งไว้; หน้าเข้าสู่ระบบขึ้นพร้อมแถบ STAGING ไม่มี error ใน console; Firebase ที่ใช้คือโปรเจกต์ Staging และปุ่ม Google เปิด popup ของ `project-798caf7e-85b8-45e3-af7.firebaseapp.com`
- **ยังไม่ได้พิสูจน์:** ล็อกอินด้วยบัญชีจริงบนเว็บ (เจ้าของต้องกดเอง), การเชื่อมช่องทางจากเว็บ, เว็บบนมือถือจริง
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production API หรือ environment ใดบน Render; ไม่มีเว็บ Production

## Deploy main `a8ccfab7` (เสียงแจ้งผลโพสต์: ส่ง `outcome` ใน push และขอเสียงแจ้งเตือนของเครื่อง, PR #362) — 28 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอยากให้มีเสียง "ติ๊ง" ตอนส่งคลิปเสร็จ ตอนโพสต์ขึ้น และอีกเสียงตอนล้มเหลว เลือกเสียงจากตัวอย่างเอง (ติ๊งเดียวโน้ต C6 = สำเร็จ, โน้ตเดียวกันต่ำลงหนึ่งช่วง C5 = ต้องเข้าไปดู) แล้วสั่งให้ทำโดยใช้ Opus 5.5
- **สิ่งที่เปลี่ยนบน API:**
  - push `publish_result` มี `outcome` เพิ่มใน data (`PUBLISHED`, `PARTIAL_PUBLISHED` หรือ `FAILED`) ให้แอปที่เปิดอยู่เลือกเสียงได้ โดยไม่ต้องดึงโพสต์ใหม่; key เดิมไม่เปลี่ยน แอปรุ่นเก่าไม่สนใจ key ใหม่
  - push ทุกประเภทขอเสียงแจ้งเตือนเริ่มต้นของเครื่อง (`android.notification.sound` และ `apns.payload.aps.sound` = `default`) ก่อนหน้านี้ iPhone แสดง push แบบไม่มีเสียง โหมดเงียบและห้ามรบกวนของเครื่องยังมีผลเหมือนเดิม
- **สิ่งที่เปลี่ยนในแอป (ยังไม่มีใน APK ที่ติดตั้งเครื่องใด):** `PostDeeSounds` เล่นเสียงสำเร็จ/ล้มเหลวในหน้าส่งโพสต์และเมื่อ push ผลโพสต์เข้ามาตอนเปิดแอป; สวิตช์ บัญชี → "เสียงในแอป" (เปิดเป็นค่าเริ่มต้น ครบ th/en/vi/tl); Android เล่นผ่าน `ResultSounds.kt` (SoundPool ใช้ระดับเสียงแจ้งเตือน ไม่แย่งเสียงเพลง); `PARTIAL_PUBLISHED` เปลี่ยนจากสั่นแบบสำเร็จเป็นสั่นแบบล้มเหลว; iPhone ยังไม่มีตัวเล่นเสียงในแอป
- **Migration:** ไม่มี ("51 migrations found", "No pending migrations to apply.")
- **Source/CI:**
  - main **`a8ccfab7cd5d0b909b5d1b2bf74f62883916c27f`** = merge PR #362 head `f85b4302` (feature `a0313ada` รวม main `a3eb8b15`) และ tree ของ `a8ccfab7` เท่ากับ `f85b4302` ทุกไฟล์
  - CI ของ PR #362 [46119593554](https://github.com/NOI56/PostDeeMobile/actions/runs/46119593554) ผ่านทั้ง Backend API และ Flutter Mobile บน `f85b4302`
  - ในเครื่อง: API ผ่าน 5,866 ตก 1 (`app.test.ts` เทสต์ Dot อ่านสัญญาณ Sentry; รันไฟล์นั้นซ้ำผ่าน 19/19 ทั้งบน branch และบน main ที่ไม่ได้แก้) `typecheck`, `build`, `prisma:validate` ผ่าน; `flutter analyze` สะอาด แอปทั้งชุดผ่าน 8,708 ข้าม 15 ตก 0
  - ไฟล์ API ที่ต่างจาก `dd4c5f6b` (ที่ Staging รันก่อนหน้า) มีเพียง `apps/api/src/modules/notifications/` 5 ไฟล์ (`firebasePushSender.ts`, `publishNotifier.ts` และเทสต์)
- **Deploy:** [`dep-dc58ofc9v7es739knhv0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc58ofc9v7es739knhv0) Live 15:11:11 น. / 08:11:11 UTC แทน `dep-dc57kb6i0phs73cn98hg` (`dd4c5f6b`)
  - log ตอนเริ่ม: "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced", "Social group cleanup startup: mode=dry_run", `AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}` และไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401
- **APK ที่เตรียมไว้ (ยังไม่ได้ติดตั้ง):** 10284 profile arm64 (`--build-number=8284 --split-per-abi`) SHA-256 `153e247ca9ded6eb5b9767933fca64c098ace68fa99c0b8aab87b75602312b53` จาก `f85b4302` (tree เดียวกับ main `a8ccfab7`) ไฟล์เสียงทั้งสองอยู่ใน APK แบบไม่บีบอัด
- **ยังไม่ได้พิสูจน์:** เสียงบนมือถือจริง (ความดัง, เงียบเมื่อเปิดโหมดเงียบ/ห้ามรบกวน, เพลงจากแอปอื่นไม่หยุด); push ผลโพสต์จริงที่มี `outcome`; เสียงแจ้งเตือนบน iPhone
- **สถานะที่ทิ้งไว้:** ไม่ได้ติดตั้ง APK บนเครื่องใด; ไม่แตะ Production; ไม่เปลี่ยน environment variable

## Deploy main `dd4c5f6b` (ลดเวลารอในแอป: หน้าแรกขอเฉพาะโพสต์ที่ยังรอเวลา, PR #359 และ #360 รวม #355, #357, #358) — 28 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอให้ตรวจว่าแอปควรปรับตรงไหนให้ใช้งานเร็วขึ้น แล้วสั่งให้เลือกข้อที่ดีและแก้เลย โดยให้ Opus 5.5 เป็นคนแก้
- **สิ่งที่เปลี่ยนบน API (PR #359):**
  - `GET /posts?scheduled=true&upcoming=true` ส่งเฉพาะโพสต์ `QUEUED` ของเจ้าของบัญชีที่ตั้งเวลาไว้ตั้งแต่เวลาเซิร์ฟเวอร์ลบ 2 นาที เรียงจากเร็วสุด สูงสุด 10 รายการ (`limit` 1–50 เปลี่ยนได้) หน้าแรกใช้ทำการ์ด "โพสต์ถัดไป" แทนการดึงโพสต์ตั้งเวลาทั้งประวัติ
  - คำขอที่ไม่มี `upcoming=true` ทำงานเหมือนเดิม; แอปรุ่นเก่ายังใช้ได้ และแอปใหม่กับเซิร์ฟเวอร์เก่าก็ยังใช้ได้เพราะแอปกรองเองอยู่แล้ว
  - ตัวจัดการ `GET /posts` อ่านผลการโพสต์และชุดบัญชีพร้อมกันแทนทีละอย่าง
- **สิ่งที่เปลี่ยนในแอป (ยังไม่มีใน APK ใด):** แท็บลิงก์ร้านไม่ล็อกตอนกลับเข้าแท็บ, แท็บบัญชีโหลดเมื่อเปิดดูครั้งแรก, แถบภาพหน้าตัดคลิปโหลดทีละ 3 ภาพ, ขั้นตอนเปิดแอปทำพร้อมกัน (PR #359); หน้าโลโก้ขั้นต่ำ 1.0 วินาทีและสร้างหน้าแรกไว้ใต้หน้าโลโก้, ใช้การเชื่อมต่อร่วมกันทั้งแอป, ตอนกดโพสต์คัดลอกและตรวจคลิปรอบเดียว (PR #360) และงานของ PR #355, #357, #358 จากเซสชันอื่น
- **Migration:** ไม่มี ("51 migrations found", "No pending migrations to apply.")
- **Source/CI:**
  - main **`dd4c5f6b808384d80bf08a44faa679b51393b74c`** = merge PR #360 ต่อจาก #359 (`68d6091f`)
  - CI ของ PR #360 [46114975064](https://github.com/NOI56/PostDeeMobile/actions/runs/46114975064) ผ่านทั้ง Backend API และ Flutter Mobile บน `44e12252` ซึ่งมี main `68d6091f` อยู่แล้ว และ tree ของ `dd4c5f6b` เท่ากับ `44e12252` ทุกไฟล์
  - ไฟล์ API ที่ต่างจาก `b00f7e12` (ที่ Staging รันก่อนหน้า) มีเพียง `apps/api/src/modules/posts/` 5 ไฟล์ของ PR #359
- **Deploy:** [`dep-dc57kb6i0phs73cn98hg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc57kb6i0phs73cn98hg) Live 13:53:58 น. / 06:53:58 UTC แทน `dep-dc538fe1egvs73ads3sg` (`b00f7e12`)
  - log ตอนเริ่ม: "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced", "Social group cleanup startup: mode=dry_run", `AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}`; `Proxy chain shape` ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2 และไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` และ `GET /posts?scheduled=true&upcoming=true` ที่ไม่มี token ได้ 401
- **ยังไม่ได้พิสูจน์:** การเรียก `upcoming=true` ด้วยบัญชีจริงบน Staging (มีเทสต์ทั้ง memory store และ fake Prisma แต่ยังไม่ได้รันกับฐานข้อมูลจริง); เวลาที่เร็วขึ้นบนมือถือจริง
- **สถานะที่ทิ้งไว้:** ไม่ได้สร้างหรือติดตั้ง APK; ไม่แตะ Production; ไม่เปลี่ยน environment variable (`AI_CAPTION_MEDIA_INPUT=url` ยังอยู่บน Staging ตามรอบก่อน)

## Deploy main `b00f7e12` (รองรับคนใช้พร้อมกันมากขึ้น: คืนสิทธิ์โพสต์เมื่อ YouTube เต็มลิมิต แคปชั่นใช้หน่วยความจำน้อยลง รอคิวตามเวลาที่เหลือ จำนวนงานตามหน่วยความจำ และเปิดโหมดลิงก์, PR #348, #349, #351–#354) — 28 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่าถ้ามีคนใช้พร้อมกันเยอะ (คิดแคปชั่นและโพสต์พร้อมกัน) จุดไหนยังมีปัญหา แล้วสั่งแก้ทีละข้อ และอนุมัติให้เปิด `AI_CAPTION_MEDIA_INPUT=url` บน Staging เท่านั้นเพื่อทดสอบ
- **สิ่งที่เปลี่ยนบน API:**
  - PR #348: โพสต์ YouTube Shorts ที่ล้มเพราะลิมิตอัปโหลด (เช่น `quotaExceeded`, `uploadLimitExceeded` ในรายละเอียดจาก PostProxy) ได้ข้อความ "The YouTube upload limit was reached…" และคืนสิทธิ์โพสต์ (`refundable`) ทั้งจาก webhook และตัวตรวจซ้ำ
  - PR #349 (อีกเซสชัน): `Social connection trace` ระบุขั้นที่ PostProxy ปฏิเสธ และแอปบอกชัดขึ้นว่าการเชื่อมบัญชีใช้ไม่ได้ชั่วคราว
  - PR #352: ประกอบข้อมูลที่ส่งให้ Gemini เป็น bytes ครั้งเดียว ลดหน่วยความจำต่อแคปชั่นจากราว 187 MB เหลือราว 80 MB
  - PR #353: สวิตช์ใหม่ `AI_CAPTION_MEDIA_INPUT` (`inline` ค่าเริ่มต้น หรือ `url`) โหมด `url` ส่งลิงก์ชั่วคราวของคลิปให้ Gemini ดึงเอง (`fileData`) แทนการโหลดคลิปเข้าเซิร์ฟเวอร์ อ่านขนาดคลิปด้วย `Range: bytes=0-0` และ `AI caption trace` มี `mediaInput`
  - PR #354: ถ้าไม่ตั้ง `AI_CAPTION_MAX_CONCURRENT` ระบบคำนวณจำนวนแคปชั่นพร้อมกันจากหน่วยความจำของเครื่อง (80 MB ต่องาน กันไว้ 250 MB สูงสุด 16) และเขียน log ตอนเริ่มเป็น `AI caption slots`
  - PR #351: การรอคิวแคปชั่นรอได้เท่าที่ยังทำเสร็จทันเวลาของแอป (ต้องเหลืออย่างน้อย 10 วินาทีสำหรับมาตรฐาน และ 20 วินาทีสำหรับฉลาดพิเศษ) และ trace มี `slotWaitMs`
- **สิ่งที่เปลี่ยนในแอป (PR #351):** ถ้าแคปชั่นใช้เวลานานกว่าปกติ (มาตรฐาน 30 วินาที ฉลาดพิเศษ 60 วินาที) จะขึ้น "ตอนนี้มีคนใช้ AI เยอะ อาจรอนานกว่าปกติเล็กน้อย" จนได้ผลหรือหมดเวลา ครบ th/en/vi/tl
- **Migration:** ไม่มี ("51 migrations found", "No pending migrations to apply.")
- **Source/CI:**
  - main **`b00f7e124ade9301b3b3e4f2f882c4dafaf845b4`** = merge PR #351 ต่อจาก #348 (`e6a235e2`), #352 (`6eb06148`), #353 (`8bf6109e`) และ #354 (`1a71f98d`) โดย #354 และ #351 ชนกับ PR ก่อนหน้าบางบรรทัด รวมโดยเก็บทั้งสองฝั่ง
  - CI ของทุก PR ผ่าน และ CI บน main (workflow_dispatch) [46073368879](https://github.com/NOI56/PostDeeMobile/actions/runs/46073368879) ผ่านทั้ง Backend API และ Flutter Mobile บน `b00f7e12` ก่อน deploy
  - ในเครื่องหลังรวม: API build ผ่าน และเทสต์ผ่านทั้งชุด ยกเว้นตัวที่รู้ว่ามักพังเมื่อเครื่องโหลดหนัก (`profilePlatformCatalog.test.ts`, `sentryFatal`/`sentryMonitoring`) ซึ่งรันแยกแล้วผ่าน; `flutter analyze` สะอาด และเทสต์แอปส่วนแคปชั่นและโพสต์ผ่าน 225 ข้อ
- **Deploy:**
  1. [`dep-dc5372t6e07s7398lg9g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc5372t6e07s7398lg9g) Live 08:52:36 น. / 01:52:36 UTC แทน `dep-dc4u273l550s73ao1isg` (`c55af27e`) ยังเป็นโหมด `inline`
  2. ตั้ง `AI_CAPTION_MEDIA_INPUT=url` (เจ้าของอนุมัติ เฉพาะ Staging) ทำให้ deploy ใหม่ [`dep-dc538fe1egvs73ads3sg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc538fe1egvs73ads3sg) ด้วย commit เดิม Live 08:55:34 น. / 01:55:34 UTC
  - log ตอนเริ่มทั้งสองรอบ: "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced", "Social group cleanup startup: mode=dry_run", `AI caption slots {"slots":3,"source":"memory","memoryLimitMb":512}`; `Proxy chain shape` ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2 และไม่พบ log error
- **ตรวจหลัง deploy (ทั้งสองรอบ):** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401
- **วิธีถอยโหมดลิงก์:** ลบ `AI_CAPTION_MEDIA_INPUT` หรือตั้งเป็น `inline` บน `postdee-api-staging` แล้วรอ deploy ใหม่ ไม่ต้องถอยโค้ด
- **ยังไม่ได้พิสูจน์:**
  - โหมดลิงก์กับแคปชั่นจริง ยังรอเจ้าของคิดแคปชั่นบนมือถือ 1 ครั้งแบบมาตรฐาน และ 1 ครั้งแบบฉลาดพิเศษ แล้วอ่าน `AI caption trace` ว่าได้ `mediaInput` เป็น `url` และ `outcome` เป็น `ok`
  - ข้อความรอคิวของ PR #351 ยังไม่อยู่ในแอปที่ติดตั้งบน POCO (10280 = main `6eb06148`) ส่วนที่เปลี่ยนบนเซิร์ฟเวอร์ใช้กับแอปรุ่นนั้นได้เลย
  - การคืนสิทธิ์เมื่อ YouTube เต็มลิมิตยังไม่เคยเจอจริง (มีเทสต์ครอบแล้ว); การใช้พร้อมกันหลายคนจริง; Production
- **สถานะที่ทิ้งไว้:** ไม่ได้สร้างหรือติดตั้ง APK; ไม่แตะ Production (ไม่มี `AI_CAPTION_MEDIA_INPUT` จึงเป็น `inline`); environment variable ที่เปลี่ยนบน Staging มีเพียง `AI_CAPTION_MEDIA_INPUT`

## Deploy main `c55af27e` (AI แคปชั่นรอได้นานขึ้น 60/90 วินาที และดึงภาพนิ่งพร้อมกัน 4 ภาพ, PR #345 และ #346) — 28 พฤศจิกายน 2026

- **ที่มา:** เจ้าของบอกว่าลูกค้ารอได้นานกว่า 30 วินาที จึงให้เพิ่มเวลา (เลือก มาตรฐาน 60 วินาที / ฉลาดพิเศษ 90 วินาที) และก่อนหน้านั้นให้ทำให้การดึงภาพนิ่งเร็วขึ้น
- **สิ่งที่เปลี่ยนบน API (PR #346):** ค่าเริ่มต้น `CAPTION_GENERATION_TIMEOUT_MS` 25,000 → 55,000 และ `CAPTION_SMART_GENERATION_TIMEOUT_MS` 50,000 → 85,000 (ไม่ได้ตั้งค่าใน environment ของ Staging จึงใช้ค่าเริ่มต้น) `clientTimeoutMs` ของแอปยังทำให้เซิร์ฟเวอร์หยุดก่อนแอปเลิกรอ 3 วินาทีเหมือนเดิม
- **สิ่งที่เปลี่ยนในแอป:** เวลารอจากกดปุ่ม 30/60 → 60/90 วินาที ข้อความในหน้าตั้งค่า AI เป็น "ส่วนใหญ่ได้ผลภายใน 30 วินาที" (มาตรฐาน) และ "ใช้เวลานานขึ้น (ส่วนใหญ่ไม่เกิน 1 นาที)" (ฉลาดพิเศษ) ครบ th/en/vi/tl (PR #346); ดึงภาพนิ่งพร้อมกัน 4 ภาพแทนทีละภาพ (PR #345)
- **Deploy นี้รวมด้วย:** PR #342 (เชื่อมช่องทางในแผ่นลงชื่อเข้าใช้บน iPhone) ซึ่ง Staging รันอยู่แล้วที่ `08d58dd8`
- **Source/CI:** main **`c55af27eb648d51ed5ec90a6d553f6a94d6938a6`** = merge PR #346 head `b5142f6b` (CI ของ PR ผ่านทั้ง Backend API และ Flutter Mobile ที่ `9c44f9e7` แล้วรวม main `acc631e8` ซึ่งไม่มีไฟล์ซ้ำกัน); PR #345 merge เป็น `e3339e7d` หลัง CI ผ่านที่ `804df0ad`; CI บน main (workflow_dispatch) [46060121324](https://github.com/NOI56/PostDeeMobile/actions/runs/46060121324) Backend API ผ่านก่อน deploy; ในเครื่อง: API 5,796 ผ่าน (`sentryFatal.test.ts` หมดเวลาเพราะเครื่องรันเทสต์แอปพร้อมกัน รันแยกผ่าน 4/4) แอปทั้งชุด 8,438 ผ่าน 0 ตก
- **Deploy:** [`dep-dc4u273l550s73ao1isg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc4u273l550s73ao1isg) Live 03:00:57 น. / 20:00:57 UTC (27 พ.ย.) แทน `dep-dc4tedec6qcc73etkmu0` (`08d58dd8`)
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401
- **เครื่องทดสอบ:** มือถือ POCO M6 Pro ติดตั้ง APK 10275 (profile arm64, `--build-number=8275 --split-per-abi`, SHA-256 `8c1b9e9b4770c28e9061344d340f8c9ad335b7854f13a92cded7c60f5903fd3b`, source main `c55af27e` ตรงตัว) ด้วยตัวติดตั้งที่เก็บข้อมูล UID 10212 คงเดิม แทนรุ่นทดสอบ 10270
- **ผลบนเครื่อง:** หน้าตั้งค่า AI แสดงข้อความใหม่ทั้งสองโหมด; สร้างแคปชั่นมาตรฐานคลิป 24 MB ได้ผล trace `clientTimeoutMs` 54,093 `deadlineMs` 51,084 (= เวลาที่แอปเหลือลบ 3 วินาที ต่ำกว่าเพดานใหม่ 55 วินาที) `frames` 10 `outcome` ok `totalMs` 10,852
- **ผลวัดการดึงภาพนิ่ง (PR #345, รุ่นทดสอบก่อน merge):** คลิปที่มีภาพหลักทุก 1 วินาที 10 ภาพเสร็จใน 2.3 วินาที (เดิมราว 4.7) คลิปที่ภาพหลักห่าง 8 วินาที 9.5 วินาที (เดิม 10.7) ลองรวมการถอดรหัสตามภาพหลัก (12.7 วินาที) และตัวถอดรหัสฮาร์ดแวร์ (11.1 วินาที) แล้วไม่ได้ใช้
- **ยังไม่ได้พิสูจน์:** กรณีหมดเวลาจริงที่ 60/90 วินาที; เน็ตมือถือ; Production
- **สถานะที่ทิ้งไว้:** POCO อยู่หน้าหลัก โหมด AI มาตรฐาน ชุดคลิปของเจ้าของไม่ถูกแตะ ลบคลิปทดสอบแล้ว ส่งต่อให้เซสชันระบบเพิ่มหลายบัญชี; ไม่แตะ Production ไม่แก้ environment variable

## Deploy main `08d58dd8` (เชื่อมช่องทางบน iPhone ผ่านหน้าลงชื่อเข้าใช้ในแอป, PR #342) — 28 พฤศจิกายน 2026

- **ที่มา:** ต่อจาก PR #339 (แผน A ที่เจ้าของเลือก) บน iPhone การเชื่อมช่องทางเปิด Safari แยกออกไปและไม่กลับเข้าแอปเอง PR #342 ทำให้เปิดในหน้าลงชื่อเข้าใช้ของระบบในแอปแทน หลัง merge เจ้าของสั่ง "Deploy to Staging"
- **สิ่งที่เปลี่ยนบน API:** `POST /social-connections/:platform/connect` รับ `returnTarget` เพิ่มอีกสองค่า คือ `ios` และ `ios-staging` ทั้งสองค่าส่งกลับลิงก์เดียวกับ Android (`postdee://social-connect/return` และ `postdee-staging://social-connect/return`) ทั้ง PostPeer `redirectUri`, `302` ของหน้ากลับจาก PostProxy และ callback ของ TikTok ตรง ค่าอื่นยังได้ `400 SOCIAL_CONNECTION_RETURN_TARGET_INVALID` เหมือนเดิม งานนี้ไม่มี migration และไม่แก้ environment variable
- **สิ่งที่เปลี่ยนในแอป (ไม่มีผลกับ API):** iPhone เปิดหน้าเชื่อมต่อใน `ASWebAuthenticationSession` ผ่าน plugin ใน `ios/Runner/AppDelegate.swift` และเช็กกับ API ครั้งเดียวเมื่อหน้านั้นปิด แอป iPhone ที่ต่อกับ API รุ่นเก่าที่ยังไม่รู้จัก `ios` จะขอลิงก์ใหม่โดยไม่ส่ง target แล้วเปิด Safari แบบเดิม
- **Deploy นี้รวมด้วย:** PR #344 (ปฏิทินแยกตามชุดบัญชี) ซึ่งเป็นงาน API ด้วย และมี migration ใหม่ 1 ตัว คือ `20261127180000_post_account_set` (เพิ่มคอลัมน์ `Post.accountSet` แบบ nullable ไม่ backfill ไม่แตะข้อมูลเดิม) ส่วน PR #339, #340, #341 และ #345 เป็นงานแอปเท่านั้น
- **Source/CI:**
  - main **`08d58dd8da6df67b35a19384dd4f9701944934e6`** = merge PR #342 head `ecb3aa65`
  - CI ของ PR [46050838907](https://github.com/NOI56/PostDeeMobile/actions/runs/46050838907) ผ่านทั้ง Backend API และ Flutter Mobile บน `6173380c`
  - `ecb3aa65` = `6173380c` + main `e3339e7d` (PR #345 แก้แอป 2 ไฟล์) จึง `git diff --name-only 6173380c 08d58dd8 -- apps/api` ว่าง แปลว่าโค้ด API ที่ deploy คือโค้ดที่ CI ทดสอบแล้ว
  - main `a4777349` (รวม #344 และ migration ของมัน) ผ่าน CI บน main [46049720604](https://github.com/NOI56/PostDeeMobile/actions/runs/46049720604)
  - CI กันพลาดบน main `08d58dd8` [46055258126](https://github.com/NOI56/PostDeeMobile/actions/runs/46055258126): Backend API ผ่านแล้ว ส่วน Flutter Mobile ยังรันอยู่ตอนบันทึก
  - iOS build [46043864405](https://github.com/NOI56/PostDeeMobile/actions/runs/46043864405) ผ่านบน `4909c1ec`
  - ในเครื่อง: แอปทั้งชุด 8,420 ผ่าน 0 ตก (บน `4909c1ec`) และ API ทั้งชุดผ่าน ยกเว้น `profilePlatformCatalog.test.ts` ที่หมดเวลาเพราะเครื่องโหลดหนัก รันแยกแล้วผ่าน 20/20
- **Deploy:** [`dep-dc4tedec6qcc73etkmu0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc4tedec6qcc73etkmu0) Live 02:18:36 น. (28 พ.ย.) / 19:18:36 UTC (27 พ.ย.) แทน `dep-dc4rt0vf3r2c73ch99ig` (`3ece2b6d`)
  - log การ migrate: "51 migrations found", "Applying migration `20261127180000_post_account_set`" และ "All migrations have been successfully applied."
  - log ตอนเริ่มทำงาน: "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced" และ "Social group cleanup startup: mode=dry_run"
  - `Proxy chain shape` ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2 และไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` ได้ 200; `GET /ready` ได้ 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401; `POST /social-connections/TIKTOK/connect` พร้อม `returnTarget: "ios"` ที่ไม่มี token ได้ 401 ก่อนสร้างอะไร
- **ยังไม่ได้พิสูจน์:**
  - ยังไม่มีแอป iPhone ที่ต่อกับ Staging (iOS build ใน CI ต่อกับ Production และไม่ได้ติดตั้งที่ไหน) จึงยังไม่ได้ลองเชื่อมช่องทางจริงด้วย `ios`
  - ยังไม่ได้ลองบน iPhone จริงเลย ทั้งหน้าลงชื่อเข้าใช้ การกลับเข้าแอปเอง และการกดยกเลิก
  - ปฏิทินแยกตามชุดบัญชี (#344) ไม่ได้ตรวจบนเครื่องในรอบนี้
- **สถานะที่ทิ้งไว้:** ไม่ได้สร้างหรือติดตั้ง APK; ไม่แตะ Production; ไม่แก้ environment variable; ไม่ได้ลบ branch `claude/ios-connect-auth-session` และ `claude/connect-in-app-sheet`

## Deploy main `3ece2b6d` (AI แคปชั่นเร็วขึ้น ไม่หักเครดิตหลังแอปเลิกรอ โหมดฉลาดพิเศษใช้ได้, PR #337) — 28 พฤศจิกายน 2026

- **ที่มา:** เจ้าของบอกว่า AI แคปชั่นขึ้นหมดเวลาบ่อย ทดสอบบนมือถือ POCO จริงแล้วพบว่า AI ตอบใน 6–13 วินาที แต่มือถือใช้เวลาเตรียมและอัปโหลดเกือบหมด 30 วินาที และเจอปัญหาอีก 3 อย่าง: หักเครดิตตอนวินาทีที่ 30 ทั้งที่แอปบอก "ไม่เสียเครดิต", โหมดฉลาดพิเศษพังทุกครั้งกับคลิปเกิน 13.5 MB, ภาพนิ่งหายหมดเมื่อการอัปโหลดชนกันบนเซิร์ฟเวอร์
- **สิ่งที่เปลี่ยนบน API:** `POST /captions/generate-from-clip` รับ `clientTimeoutMs` (เวลาที่แอปยังรอได้) แล้วตั้งเส้นตายเป็นค่าน้อยกว่าระหว่างเวลาของโหมดกับ `clientTimeoutMs - 3 วินาที`; `AI caption trace` เพิ่ม `deadlineMs` และ `clientTimeoutMs`; การสร้าง upload session ที่ชนกัน (Prisma P2034) ลองใหม่ได้ 6 ครั้งพร้อมรอสั้นๆ แทน 3 ครั้งทันที
- **สิ่งที่เปลี่ยนในแอป:** ส่ง `clientTimeoutMs`; เริ่มเตรียมคลิปบนเครื่องทันทีที่เปิดขั้นแคปชั่น (เฉพาะแพ็กเกจที่จ่ายเงิน ยังไม่ส่งอะไรออกจากเครื่อง); อัปโหลดภาพนิ่งพร้อมคลิปทีละ 5; ภาพนิ่งที่ส่งไม่ได้ลองใหม่ 1 ครั้งแล้วข้ามเฉพาะภาพนั้น; เพิ่มรายการงาน FFmpegKit จาก 10 เป็น 200 (ไลบรารีลบงานที่เก่าสุดทิ้งแม้ยังทำอยู่ ทำให้วิดีโอย่อของโหมดฉลาดพิเศษถูกลบ)
- **Deploy นี้รวมด้วย:** ไม่มีงานอื่น (Staging เดิมรัน `04b37ab0` แล้ว ส่วน `66922737` เป็นเอกสาร)
- **Source/CI:** main **`3ece2b6d006943a4ec3604a9f2cc1bba7eb193b6`** = merge PR #337 head `3ad4474d` (รวม main `04b37ab0` แล้ว) [CI 46034432649](https://github.com/NOI56/PostDeeMobile/actions/runs/46034432649) ผ่าน Backend API และ Flutter Mobile; merge ต่างจาก head ที่ทดสอบเฉพาะ `docs/STAGING.md`; ในเครื่อง: API ทั้งชุด 5,761 ผ่าน (`sentryFatal.test.ts` 4 ตัวหมดเวลาเพราะเครื่องรันเทสต์แอปพร้อมกัน รันแยกผ่าน 18/18), แอปทั้งชุดบน head 8,394 ผ่าน 0 ตก, `flutter analyze` สะอาด
- **Deploy:** [`dep-dc4rt0vf3r2c73ch99ig`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc4rt0vf3r2c73ch99ig) Live 00:33:27 น. / 17:33:27 UTC (27 พ.ย.) แทน `dep-dc4quu97lnhs739hjnhg` (`04b37ab0`); "No pending migrations to apply." (50 migrations); log เริ่มต้นปกติ `publisher=postproxy`
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401
- **เครื่องทดสอบ:** มือถือ POCO M6 Pro ติดตั้ง APK 10253 (profile arm64, `--build-number=8253 --split-per-abi`, SHA-256 `de26a77e182a47d218bfd915bd70aae0c3ce057aa0c8200413d4d6060bb316a6`, source main `3ece2b6d` ตรงตัว) ด้วยตัวติดตั้งที่เก็บข้อมูล UID 10212 คงเดิม แทน 10252 ของเซสชันแบ่งคลิป (PR #341) ส่วน APK 10252 ที่ผมสร้างจาก `3ece2b6d` ไม่ได้ติดตั้ง
- **ผลบนเครื่อง (Wi-Fi, บัญชี Pro):**
  - มาตรฐาน คลิป 24 MB 20 วินาที (ภาพหลักห่าง 8 วินาที, ก่อนแก้หมดเวลา 2 ครั้ง) กดสร้างราว 3 วินาทีหลังเปิดขั้นแคปชั่น ได้แคปชั่นราว 22.8 วินาที; trace `deadlineMs` 14,951 `clientTimeoutMs` 17,957 `frames` 10 `outcome` ok `totalMs` 9,774
  - ฉลาดพิเศษ คลิป 42 MB 22 วินาที (ก่อนแก้ขึ้น "เตรียมวิดีโอ…ไม่สำเร็จ" ทุกครั้ง) ได้แคปชั่นราว 19 วินาที; trace `deadlineMs` 44,975 `clientTimeoutMs` 47,982 `frames` 10 (รอบทดสอบก่อนแก้การลองใหม่ได้ `frames` 0) `mediaBytes` 794,562 `outcome` ok `totalMs` 6,229 หัก 2 เครดิต
- **ยังไม่ได้พิสูจน์:** กรณีหมดเวลาจริงหลังแก้ (เซิร์ฟเวอร์ตอบ 504 ไม่หักเครดิตก่อนแอปเลิกรอ) เพราะไม่มีรอบไหนช้าพอ มีเทสต์ครอบแล้ว; เน็ตมือถือแทน Wi-Fi; Production
- **สถานะที่ทิ้งไว้:** POCO อยู่หน้าหลัก โหมด AI มาตรฐาน ชุดคลิปของเจ้าของไม่ถูกแตะ ลบคลิปทดสอบแล้ว เครดิต AI ใช้ไป 3 ในรอบนี้; ไม่แตะ Production ไม่แก้ environment variable

## Deploy main `04b37ab0` (AI ตั้งชื่อคลิป YouTube แยกจากแคปชั่น, PR #336) — 27 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่าแคปชั่นจาก AI จะยาวเกินที่แต่ละแอปรับได้ไหม ผลตรวจคือไม่เกิน แต่พบว่าชื่อคลิป YouTube อัตโนมัติตัดจากบรรทัดแรกของแคปชั่นที่ 100 ตัวอักษร ซึ่งตัดกลางคำภาษาไทย เจ้าของสั่ง "ทำเลย"
- **สิ่งที่เปลี่ยนบน API:** คำขอแคปชั่น AI ขอ `youtubeTitle` เพิ่ม (ควรไม่เกิน 60 ตัวอักษร ห้ามเกิน 100 ภาษาเดียวกับแคปชั่น ไม่มีแฮชแท็ก อีโมจิ `<` `>`) คำตอบมีฟิลด์ `youtubeTitle` เฉพาะเมื่อผ่านการตรวจ ชื่อที่ไม่ผ่านถูกทิ้งโดยแคปชั่นยังสำเร็จและหักเครดิตเท่าเดิม `searchTitle` ยังเท่ากับแคปชั่น ไม่มีการเปลี่ยนคำขอ ไม่มีการเปลี่ยน environment variable
- **Deploy นี้รวมด้วย:** PR #324 และ #325 (TikTok ตรงขั้น 1–2, API) ที่ merge แล้วแต่ยังไม่เคยขึ้น Staging ปิดอยู่เพราะ `TIKTOK_PUBLISHER` ค่าเริ่มต้นเป็น `postproxy`; migration ใหม่ 1 ตัว `20261126100000_tiktok_credentials` (เพิ่มตาราง `TikTokCredential` ว่าง ไม่แตะข้อมูลเดิม) และ PR #335 (แอปเท่านั้น)
- **Source/CI:** main **`04b37ab028dc299b49d3d6eacac10cc32de655fa`** = merge PR #336 head `77fe0a25` (ซึ่งรวม main `eac2d180` แล้ว) CI run [46027295733](https://github.com/NOI56/PostDeeMobile/actions/runs/46027295733) ผ่าน Backend API และ Flutter Mobile; `git diff --name-only 77fe0a25 04b37ab0` ว่าง; บนเครื่อง เทสต์แอปทั้งชุดผ่าน 8,385 ข้อ (ข้าม 15) และเทสต์ API หมวดแคปชั่นผ่าน 820 ข้อ
- **Deploy:** [`dep-dc4quu97lnhs739hjnhg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc4quu97lnhs739hjnhg) Live 23:29:07 น. / 16:29:07 UTC แทน `dep-dc3qqil6e07s73dagss0` (`4bf63c4a`); "50 migrations found", "Applying migration `20261126100000_tiktok_credentials`", "All migrations have been successfully applied."; log เริ่มทำงานขึ้น "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced" และ "Social group cleanup startup: mode=dry_run"; ไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200; `GET /posts` ที่ไม่มี token ได้ 401
- **เครื่องทดสอบ:** มือถือ POCO M6 Pro ติดตั้ง APK 10250 (profile arm64, `--build-number=8250 --split-per-abi`, SHA-256 `5efe6ef265b9a34f497c5bce54c2399cafb54520bfe5417a082d359f032be34b`, source main `04b37ab0`) ด้วยตัวอัปเดตแบบปลอดภัย 10247 → 10250 (10247 เป็นรุ่นทดสอบของ PR #337 จากอีกเซสชัน ซึ่งตกลงลำดับกันไว้แล้ว) UID 10212 ข้อมูลแอปเหมือนเดิม
- **ผลบนเครื่อง:** คลิปทดสอบเสียงพูดไทย 45 วินาที กดสร้างแคปชั่นโหมดมาตรฐาน (1 เครดิต) แล้วเลือกใช้ ฉบับร่างที่บันทึกมี `youtubeAiTitle` = "การเพิ่มขึ้นของอาชญากรรมที่พุ่งเป้าไปที่กลุ่มคนเอเชียและคนไทย" (61 ตัวอักษร คำครบ) ส่วนชื่อแบบเดิมจะตัดแคปชั่นบรรทัดแรกที่ "...เสียดสีเกิดขึ" (กลางคำ); ลบฉบับร่างทดสอบ คลิปทดสอบ และสคริปต์ช่วยออกจากเครื่องแล้ว
- **ยังไม่ได้ทำ:** ไม่ได้เปิดหน้าตั้งค่า YouTube บนเครื่องเพราะบัญชี YouTube ในเครื่องต้องเชื่อมใหม่ (ตรวจข้อความ "AI ตั้งชื่อนี้จากคลิป" ด้วยเทสต์เท่านั้น); ไม่ได้โพสต์จริง; ช่องแก้แคปชั่นในหน้าตรวจทานชุดคลิปยังใช้ชื่อจากบรรทัดแรก (ข้อจำกัดที่บันทึกใน README); Production ไม่ถูกแตะ

## ทดลอง App Check โหมดบล็อกจริง (`enforce`) แล้วกลับเป็นโหมดเฝ้าดู — 25 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติขั้นถัดไปของแผน App Check (ข้อ 3 "Staging enforce" ใน `docs/superpowers/plans/2026-11-23-app-check.md`) หลังเปิดโหมดเฝ้าดูบน Staging
- **Environment variable (เจ้าของอนุมัติ):** `APP_CHECK_MODE=enforce` ชั่วคราว แล้วกลับเป็น `monitor`; `APP_CHECK_ALLOWED_APP_IDS` ไม่เปลี่ยน ไม่มีการเปลี่ยนโค้ด ไม่มี migration
- **Source:** main **`28eb57e64d0e849cd9408f9cbc4829dac3b28b50`** (ต่างจาก `9ee16498` เฉพาะ `docs/STAGING.md`)
- **Deploy enforce:** [`dep-dc3gbheq1p3s738pksug`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc3gbheq1p3s738pksug) Live 23:00:27 น. / 16:00:27 UTC แทน `dep-dc3g3f7lot8c73a2ahl0`; "No pending migrations to apply."; log เริ่มทำงานปกติ ไม่พบ log error
- **Deploy กลับเป็น monitor:** [`dep-dc3gdclg1s2s73ddb0gg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc3gdclg1s2s73ddb0gg) Live 23:04:24 น. / 16:04:24 UTC; หลังเปิดแอปใหม่ log ขึ้น `App Check trace {"mode":"monitor","outcome":"valid",...}`; `GET /ready` 200, `GET /posts` ที่ไม่มี token ได้ 401
- **ผลช่วง enforce (Pixel_8, APK 12217 SHA-256 `ff5e6724…`, ไม่ได้ติดตั้งใหม่):** เปิดแอปใหม่แล้วหน้าหลัก ปฏิทิน ลิงก์ร้าน บัญชี เชื่อมต่อช่องทาง และหน้าสร้างโพสต์โหลดข้อมูลครบ ไม่มีข้อความผิดพลาด; log ของ API ขึ้น `{"mode":"enforce","outcome":"valid","appId":"1:948899042298:android:945921b397cb7f261a4a43",...}` 20 บรรทัด (เพดานตัวอย่างต่อชั่วโมง) และไม่มี `missing`, `invalid` หรือ `unavailable`; hash ที่ติดตั้งยังตรงหลังตรวจ ข้อมูลและล็อกอินเหมือนเดิม
- **เส้นทางที่ต้องไม่ถาม App Check (ช่วง enforce):** `GET /health` 200; `GET /ready` 200; หน้าแอดมิน `GET /admin` 200; หน้าร้านสาธารณะ `https://postdee.link/cartoon-test-0311` 200; `https://postdee.link/privacy` 200; `POST /billing/revenuecat/webhooks` ที่ไม่มีรหัสได้ 401 `REVENUECAT_WEBHOOK_UNAUTHORIZED` (ไม่ใช่ `APP_NOT_VERIFIED`); `DELETE /account` และ `GET /posts` ที่ไม่มี token ได้ 401 จากการตรวจล็อกอิน ซึ่งทำงานก่อน App Check
- **ยังไม่ได้พิสูจน์บนเครื่องจริง:** คำขอที่ล็อกอินแล้วแต่ไม่มีบัตร App Check ได้ 403 `APP_NOT_VERIFIED` และแอปแสดงข้อความใหม่แทนการออกจากระบบ ตรวจด้วยเทสต์ของ PR #318 เท่านั้น เพราะช่วงทดลองไม่มีเครื่องที่ไม่มีบัตร: มือถือ POCO (Staging 10214 ซึ่งยังไม่มีโค้ด App Check) ไม่ได้ต่ออยู่ และ Pixel_8 ล้างบัตรเฉพาะส่วนไม่ได้โดยไม่เสียข้อมูล; Render `list_logs` ไม่คืน request log จึงดูรหัสตอบกลับจาก log ไม่ได้
- **ผลต่อคนอื่น:** แจ้งอีกสองเซสชันก่อนและหลังทดลอง ทั้งสองไม่ได้ใช้ Pixel_8 หรือ Staging ในช่วงนั้น; Production ไม่ถูกแตะ

## Deploy main `9ee16498` และเปิด App Check โหมดเฝ้าดู (PR #318) — 25 พฤศจิกายน 2026

- **ที่มา:** เจ้าของให้เริ่มทำ Play Integrity จากหน้า "ได้รับการปกป้องด้วย Google Play" และอนุมัติ "ตั้งค่าได้" ทั้งการตั้งค่า Firebase และการเปิดโหมดเฝ้าดูบน Staging
- **สิ่งที่เปลี่ยน:** PR #318 (App Check บน API และแอป ค่าเริ่มต้นปิด) รวมถึง PR #313 และ #316 ที่เป็นงานฝั่งแอป ไม่มี migration
- **Environment variable (เจ้าของอนุมัติ):** `APP_CHECK_MODE=monitor`, `APP_CHECK_ALLOWED_APP_IDS=1:948899042298:android:945921b397cb7f261a4a43` (แอป Android Staging) ใช้ `FIREBASE_SERVICE_ACCOUNT_JSON` ที่มีอยู่แล้ว
- **Source/CI:** main **`9ee1649804def964264a5a82e07fd0a5263307da`** (tree ตรงกับ PR #318 head `264dad21`) CI ผ่าน Backend API และ Flutter Mobile
- **Deploy:** [`dep-dc3g3f7lot8c73a2ahl0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc3g3f7lot8c73a2ahl0) Live 22:43:15 น. / 15:43:15 UTC แทน `dep-dc36nnh5efls73b0eu80` (`417ca171`) เกิดจากการเปลี่ยน environment variable
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401
- **Firebase Staging:** เริ่ม App Check แล้ว และลงทะเบียน debug token ของ Pixel_8 ชื่อ "Pixel_8 emulator (Staging)" (เจ้าของวางค่าเอง) แอป Android Staging ยังไม่ได้ลงทะเบียน attestation provider ตัวอื่น
- **เครื่องทดสอบ:** Pixel_8 ติดตั้ง APK 12217 (profile x86_64, `--build-number=8217 --split-per-abi`, SHA-256 `ff5e67242516d8a7ac665e1f66487a469ccd6733cc7b57ae469345f9bbca3b13`, source `264dad21`) ด้วยตัวอัปเดตแบบปลอดภัย 12216 → 12217 UID 10197 ข้อมูลแอปเหมือนเดิม (`files` 2,489,888 KB, `app_flutter` 109,012 KB, 129 ไฟล์ใน `publish-drafts`)
- **ผล:** หลังเปิดแอปใหม่ log ของ API ขึ้น `App Check trace {"mode":"monitor","outcome":"valid","appId":"1:948899042298:android:945921b397cb7f261a4a43","platform":"android",...}` 8 บรรทัดที่ 22:46:15 น. ไม่มี token ใน log ก่อนลงทะเบียน token แอปได้ 403 "App attestation failed" จาก Firebase ตามคาด
- **ยังไม่ได้ทำ:** โหมด `enforce`; App Check บน Production (ต้องมีรุ่น 2007 ขึ้นไปที่มีโค้ดนี้ และต้องให้เจ้าของอนุมัติ); iOS DeviceCheck (ต้องใช้กุญแจจากบัญชี Apple) Production ไม่ถูกแตะ

## Deploy main `417ca171` (บอกว่าบัญชีที่เชื่อมไม่ได้อยู่ที่ไหน และรายการช่องทางไม่หายเมื่อเชื่อมไม่สำเร็จ, PR #314) และผลโพสต์จริงผ่าน PostProxy — 25 พฤศจิกายน 2026

- **ที่มา:** จุดเล็ก 3 จุดจากการทดสอบ PostProxy วันที่ 24 พ.ย. เจ้าของสั่งให้แก้ก่อนแล้วทดสอบตั้งเวลาโพสต์ต่อ: (1) PostProxy ไม่ยอมเชื่อมบัญชีที่ค้างอยู่ในกลุ่มอื่น (`account_is_already_connected`) แต่แอปบอกว่า "เชื่อมกับบัญชี PostDee อื่นแล้ว" (2) หลังการเชื่อมครั้งนั้นล้มเหลว ทุกแถวช่องทางขึ้น "รอสถานะ" จนกว่าจะกดลองใหม่ (3) หน้าบัญชียังแสดง Pro หลังแพ็กเกจหมดระหว่างเปิดหน้าเชื่อมต่อช่องทาง (เดิมรายงานว่าเป็นหน้าสร้างโพสต์ ภาพหน้าจอยืนยันว่าหน้าสร้างโพสต์แสดงถูกแล้ว)
- **สิ่งที่เปลี่ยนบน API:** คำตอบ `409 SOCIAL_ACCOUNT_ALREADY_LINKED` จาก `account_is_already_connected` เพิ่ม `linkedTo`: `OWN_SET` พร้อม `setNumber` เมื่อ `platform_id` ตรงกับบัญชี PostProxy ของผู้ใช้เองบนช่องทางเดียวกัน ไม่เช่นนั้นเป็น `ELSEWHERE` (ไม่เปิดให้ย้ายบัญชีจาก URL เหมือนเดิม) ไม่มี migration ไม่มีการเปลี่ยน environment variable; deploy นี้รวม PR #306 (Production รันได้โดยไม่มีคีย์ ElevenLabs) ที่ merge แล้วแต่ยังไม่เคยขึ้น Staging
- **สิ่งที่เปลี่ยนในแอป (APK 12214):** ข้อความบอกชื่อชุดบัญชีของตัวเองที่ถือบัญชีนั้นอยู่ หรือบอกว่ายังเชื่อมอยู่ที่อื่น (ติดต่อทีมงานเป็นทางสุดท้าย); การเชื่อมที่ล้มเหลวแสดงเหตุผลเหนือรายการช่องทางเดิมแทนการซ่อนทุกแถว; หน้าบัญชีอ่านแพ็กเกจใหม่เมื่อปิดหน้าเชื่อมต่อช่องทาง
- **Source/CI:** main **`417ca171cdad3ce8f032f2975ba67515db9ea8a1`** = merge PR #314 head `1938cefe` [CI 45546068945](https://github.com/NOI56/PostDeeMobile/actions/runs/45546068945) ผ่าน Backend API และ Flutter Mobile; `git diff --name-only 1938cefe 417ca171` คือไฟล์ของ PR #312 (`google-services.json`, `production_config_files_test.dart`, เอกสาร) ซึ่ง CI ของ #312 ผ่านแล้ว และไฟล์ใต้ `apps/api` ไม่ต่างกันเลย; บนเครื่อง API build ผ่าน เทสต์ socialConnections + postProxy ผ่าน 586 ข้อ (ข้ามเทสต์ฐานข้อมูลจริง), แอปเทสต์ connections + profile ผ่าน 383 ข้อ และ `flutter analyze` ไฟล์ที่แก้ไม่มีปัญหา
- **Deploy:** [`dep-dc36nnh5efls73b0eu80`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc36nnh5efls73b0eu80) Live 12:03:52 น. / 05:03:52 UTC แทน `dep-dc2hpdk0916s73a611rg` (`78119208`); "49 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced" และ "Social group cleanup startup: mode=dry_run"; ไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401; `POST /webhooks/postproxy` ที่ไม่มีลายเซ็นได้ 401
- **เครื่องทดสอบ:** Pixel_8 ติดตั้ง APK 12214 (profile x86_64, `--build-number=8214 --split-per-abi`, SHA-256 `1a6a2a09b3ae6cff1d1591cb46c8289b982f486a7343170762a0a4e1fbfb6b1b`, source `1938cefe` บน main `91c0a6f0`; ต่างจาก main `417ca171` เฉพาะไฟล์ของ PR #312) ด้วยตัวอัปเดตแบบปลอดภัย 12213 → 12214, UID 10197 ที่เก็บภายในเครื่อง ข้อมูลแอปเหมือนเดิม (`files` 2,489,872 KB, `app_flutter` 109,012 KB, 129 ไฟล์ใน `publish-drafts`) และ hash ที่ติดตั้งตรงกัน; ก่อนเปิด emulator ต้องลบโฟลเดอร์ `build` เก่า 6 โฟลเดอร์ (~10.8 GB) บนไดรฟ์ D: ตามที่เจ้าของอนุมัติ เพราะเหลือพื้นที่ 1.5 GB
- **โพสต์จริงผ่าน PostProxy (24 พ.ย.):** เชื่อม TikTok "Welcome", YouTube "Amir Alex" และ Instagram ใหม่ผ่าน PostProxy ในชุดบัญชี 1; TikTok ส่งเป็นร่างเข้า inbox สำเร็จ (webhook `platform_post.published` 09:44:01 น.), YouTube Shorts แบบส่วนตัวและ Instagram Reels เผยแพร่สำเร็จ (09:52:08 และ 09:53:16 น.) แอปแสดง "ส่งเป็นร่างแล้ว" และ "ส่งสำเร็จหลายรูปแบบ"
- **ตั้งเวลาโพสต์ผ่าน PostProxy (25 พ.ย.):** ซื้อ Pro จากร้านทดสอบ แล้วสร้างโพสต์ YouTube Shorts "Amir Alex" แบบส่วนตัว ตั้งเวลา 11:54 น. (04:54 UTC) เมื่อ 11:49 น.; แอปขึ้น "จัดคิวส่งตามเวลาแล้ว" และหน้ารายละเอียด "รอส่งตามเวลา"; 11:55 น. หน้ารายละเอียดเปลี่ยนเป็น "ส่วนตัว 04:54" พร้อมลิงก์ "เปิดใน YouTube Shorts"
- **ข้อสังเกตจากร้านทดสอบ:** Pro จากร้านทดสอบวันนี้อยู่ได้ 10 นาที (ซื้อ 11:37 น. หมด 11:47 น. ตาม RevenueCat) และเวลา 11:42:29 น. RevenueCat บันทึกการหมดอายุของสิทธิ์ Pro แบบโปรโมชันที่ผู้ช่วยให้ไว้เมื่อวาน ช่วงนั้นเซิร์ฟเวอร์ตอบแอปว่าตั้งเวลาไม่ได้ชั่วคราว ส่วนเวลา 11:48 น. เซิร์ฟเวอร์ยังนับเป็น Pro แม้ RevenueCat หมดแล้ว (ยังไม่ได้รับ webhook หมดอายุ) จึงตั้งเวลาได้; ห้ามให้สิทธิ์แบบโปรโมชันกับบัญชีทดสอบ Staging เพราะบังการซื้อในร้านทดสอบ
- **ยังไม่ได้พิสูจน์:** ข้อความใหม่ "อยู่ในชุดบัญชีของคุณ" และ "ยังเชื่อมอยู่ที่อื่น" กับรายการช่องทางที่ไม่หายหลังเชื่อมไม่สำเร็จ ยังไม่ได้เห็นบนเครื่อง (ต้องมีการเชื่อมจริงที่ PostProxy ปฏิเสธ) ตรวจด้วยเทสต์เท่านั้น; Facebook Reels ผ่าน PostProxy; แก้ไข เลื่อน หรือยกเลิกโพสต์ที่ตั้งเวลาไว้; ข้อตรวจกับ PostProxy จริง 6 ข้อในแผน; ซื้อชุดบัญชีเพิ่มแล้วเชื่อมชุดที่ 2; ระบบลบกลุ่มแบบลบจริง; `list_logs` ของ Render ไม่คืน log ใดเลยในช่วงเช้า (คืนเฉพาะช่วง deploy) จึงไม่มีหลักฐาน webhook ของโพสต์ตั้งเวลาจาก log
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่แตะมือถือ POCO; Pixel_8 ยังเปิดอยู่และล็อกอินบัญชีทดสอบ

## Deploy main `78119208` (กติกาแพ็กเกจใหม่: ชุดบัญชีซื้อเท่านั้น, Business โพสต์ไม่จำกัด, เลิกขายแพ็กเสริม, วันละ 15 โพสต์ต่อบัญชี, PR #301) — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของตัดสินใจ 24 พ.ย.: ทุกแพ็กเกจได้ 1 ชุดบัญชี เพิ่มได้ด้วยการซื้อเท่านั้น (99/89/79 บาท รวมสูงสุด 10 ชุด เฉพาะแพ็กเกจที่ชำระเงิน); Business โพสต์ไม่จำกัด (แคปชั่น AI คง 220); เลิกขายแพ็กเสริม; แต่ละบัญชีโพสต์ได้ไม่เกิน 15 โพสต์ต่อช่องทางใน 24 ชั่วโมง (TikTok ส่งเป็นร่างได้ไม่เกิน 5)
- **สิ่งที่เปลี่ยนบน API:** `maxSocialAccountSetsByPlan` เป็น 1 ทุกแพ็กเกจ และรายการชุดบัญชีไม่แสดงชุดว่างที่ล็อกอีก; billing status เพิ่ม `unlimitedPosts`, `platformDailyPostLimits`, `platformDailyDraftLimits`; `GET /billing/addons` ตอบว่าปิดการขายเสมอ (การยืนยันและ webhook ยังเติมเครดิตที่จ่ายแล้ว); `POST /posts`, การเลื่อนเวลา และโพสต์ทันทีตอบ `409 PLATFORM_DAILY_LIMIT_REACHED` เมื่อเกินเพดาน; เพิ่ม `POST /posts/daily-limit-check` ให้แอปเช็กก่อนส่งคลิปที่แบ่งไว้และโพสต์แยกช่องทาง; ข้อกำหนด (ไทย/อังกฤษ) อัปเดตแล้ว ฉบับยังเป็น 1.0 ไม่มี migration ไม่มีการเปลี่ยน environment variable
- **Source/CI:** main **`7811920823194983694e72ab51bdc6375024938c`** = merge PR #301 head `9e93e43e` โดย tree ของ merge เท่ากับ head (`git diff --name-only` ไม่มีไฟล์ต่างกัน) [CI 45325974045](https://github.com/NOI56/PostDeeMobile/actions/runs/45325974045) ผ่าน Backend API และ Flutter Mobile; บนเครื่อง API build ผ่าน และเทสต์ทั้งชุดผ่าน 5,575 ข้อ (ข้าม 160 ข้อที่ต้องใช้ฐานข้อมูลจริง); แอป `flutter analyze` ไม่มีปัญหา และเทสต์ทั้งชุดผ่าน 8,142 ข้อ (3 ข้อใน `terms_english_test.dart` ที่เก็บข้อความข้อกำหนดเก่าแก้แล้ว รันซ้ำผ่าน 42 ข้อ)
- **Deploy:** [`dep-dc2hpdk0916s73a611rg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc2hpdk0916s73a611rg) Live 12:13:57 น. / 05:13:57 UTC แทน `dep-dc2f4oc0916s739u5jog` (`1a9742c0`, PR #291); "49 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced", "Social group cleanup startup: mode=dry_run" และ "In-process publish scheduler started (PUBLISH_QUEUE=memory)"; ไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` และ `GET /billing/addons` ที่ไม่มี token ได้ 401; `POST /posts/daily-limit-check` ที่ไม่มี token ได้ 401 (ก่อน deploy ได้ 404); `https://postdee.link/terms` และ `/terms/en` แสดงข้อความเพดานวันละ 15 โพสต์ต่อช่องทาง; "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ผลต่อบัญชีทดสอบ:** บัญชีที่ใช้ชุด 2 หรือ 3 ฟรีจาก Pro/Business ตอนนี้ชุดเหล่านั้นถูกล็อก (ยังเชื่อมอยู่ ไม่ถูกลบ) จนกว่าจะซื้อชุดเพิ่ม และโพสต์ที่รอส่งกับชุดที่ล็อกจะไม่ถูกส่ง; `SOCIAL_GROUP_CLEANUP` ยังเป็น `dry_run` จึงไม่มีการลบกลุ่ม PostProxy จริง
- **เครื่องทดสอบ:** Pixel_8 ติดตั้ง APK 12213 (profile x86_64, `--build-number=8213`, SHA-256 `a59fe5a3da50a348eda23947ad6844bdf8d53b4f13ce1afa3a6374607f53d493`, main `78119208`) ด้วยตัวอัปเดตแบบปลอดภัย 12211 → 12213 หลังเซสชันที่ถือเครื่องปล่อยให้ใช้, UID 10197 ข้อมูลแอปและฉบับร่างเหมือนเดิมก่อนและหลังติดตั้ง (200 ไฟล์, manifest md5 `37e72ef0…`); บัญชี stopper2444 (เซิร์ฟเวอร์เห็นเป็น Basic) หน้าเชื่อมต่อช่องทางแสดงการ์ดเลือกบัญชี "บัญชี 1" พร้อมไอคอนช่องทาง 4 ตัวและ "ใช้อยู่ 1 จาก 1 บัญชี", แผ่น "เลือกบัญชี" แสดงบัญชี 1 (เลือกอยู่) บัญชี 2 (ล็อก) และแถวท้าย "สมัครแพ็กเกจเพื่อซื้อบัญชีเพิ่ม", เลือกบัญชี 2 แล้วขึ้น "บัญชีนี้เกินแพ็กเกจ" (สลับกลับบัญชี 1 โดยไม่กด "ใช้บัญชีนี้แทน"); หน้าเลือกแพ็กเกจไม่มีแท็บแพ็กเกจเสริม การ์ด Business ขึ้น "โพสต์หลายช่องทางไม่จำกัด" และ AI 220 เครดิต/เดือน
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ลองซื้อบัญชีเพิ่ม (บัญชีมีสิทธิ์ Pro แบบโปรโมชันฝั่งแอปถึง 25 พ.ย. ทำให้ซื้อแพ็กเกจในร้านทดสอบไม่ได้) และหน้าสร้างโพสต์ไม่แสดงตัวเลือกบัญชีเพราะ Basic ใช้ได้บัญชีเดียว; ยังไม่ได้ลองโพสต์ให้เกินเพดานกับบัญชีจริง; คำสั่ง Prisma ที่นับเพดานรายวันยังไม่ได้ทดสอบกับฐานข้อมูลจริง
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่แตะมือถือ POCO (อีกเซสชันใช้อยู่); คืน Pixel_8 ให้เซสชันทดสอบโพสต์ตั้งเวลา

## Deploy main `233e0d26` (หน้าขอลบบัญชีที่ `postdee.link/account-deletion`, PR #292) — 24 พฤศจิกายน 2026

- **ที่มา:** แบบฟอร์ม "ความปลอดภัยของข้อมูล" ใน Google Play Console ต้องมีลิงก์ขอลบบัญชีสาธารณะ ลิงก์เดิมบน Production (`postdee-api.onrender.com`) ใช้ไม่ได้เพราะ Production ถูกหยุดไว้ และลิงก์ Staging มีคำว่า staging ในชื่อ เจ้าของอนุมัติให้ทำ
- **สิ่งที่เปลี่ยนบน API:** short-link host ปล่อย `GET`/`HEAD /account-deletion` (มีหรือไม่มี `/` ท้าย) ไปยังหน้าเดิม และเพิ่ม `account-deletion` เป็นชื่อร้านที่จองไว้ ไม่มี migration ไม่มีการแก้แอป
- **Source/CI:** main **`233e0d2680d35badef1fa0ba0662f84321fc61aa`** = merge PR #292 head `d834fc90` โดย tree ของ merge เท่ากับ head (`git diff --name-only` ไม่มีไฟล์ต่างกัน) [CI 45251149704](https://github.com/NOI56/PostDeeMobile/actions/runs/45251149704) ผ่าน Backend API ส่วน Flutter Mobile ข้ามตามเงื่อนไขไฟล์ (แก้เฉพาะ API และเอกสาร); เทสต์ใหม่ไม่ผ่านก่อนแก้ (404) แล้วผ่าน, ชุด linkInBio/legal/accountDeletionPage/rate-limit ผ่าน 1,239 ข้อ, `tsc --noEmit` ผ่าน
- **Deploy:** [`dep-dc29f2tg1s2s73dpcr80`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc29f2tg1s2s73dpcr80) Live 02:45:37 น. / 19:45:37 UTC (23 พ.ย.) แทน `dep-dc294fvf3r2c73frd9ig` (`00bb55fb`); "49 migrations found", "No pending migrations to apply."
- **ตรวจหลัง deploy:** `https://postdee.link/account-deletion` และ `/account-deletion/` ได้ 200 (หัวเรื่อง "ขอลบบัญชี PostDee" มีอีเมล `postdee.support@gmail.com`), `/account-deletion/en` ได้ 404 ตามที่ออกแบบ; `/privacy` และ `/terms` ยัง 200; `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok`; `GET /posts` ที่ไม่มี token ได้ 401
- **ยังไม่ได้พิสูจน์:** โดเมน `postdee.link` ผูกกับ Staging service เท่านั้น ก่อนเปิดให้ลูกค้าจริงต้องย้ายไป Production (ลิงก์นโยบาย ข้อกำหนด และลบบัญชีที่กรอกใน Play Console ใช้โดเมนนี้)
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้างหรือติดตั้ง APK

## Deploy main `00bb55fb` (นโยบายความเป็นส่วนตัวและข้อกำหนด 1.0 ที่ `postdee.link/privacy` และ `/terms`, PR #284) — 24 พฤศจิกายน 2026

- **ที่มา:** Google Play Console ต้องการ URL นโยบายความเป็นส่วนตัวสาธารณะ และ URL ข้อกำหนดการใช้บริการสำหรับการยืนยันสถานะผู้ค้าระดับแอป เจ้าของอนุมัติเอกสารฉบับ 1.0 (มีผล 24 พ.ย. 2026) และสั่งให้ดำเนินการต่อ
- **สิ่งที่เปลี่ยนบน API:** เสิร์ฟ `GET /privacy`, `/terms`, `/privacy/en`, `/terms/en` เป็น HTML ที่สร้างจาก `docs/*.md` (`apps/api/src/modules/legal`) และ short-link host `postdee.link` ปล่อยทั้ง 4 path นี้ผ่าน ไม่มี migration; ในแอป สรุปเอกสารลงท้ายด้วยลิงก์ฉบับเต็มและวันที่ (มีผลเมื่อสร้าง APK ใหม่)
- **Source/CI:** main **`00bb55fb4fac9c48254c5783914390ad79d8b4ef`** = merge PR #284 head `0bef4a1e` กับ main `6770ea75` (PR #288) [CI 45240232018](https://github.com/NOI56/PostDeeMobile/actions/runs/45240232018) ผ่านทั้ง Backend API และ Flutter Mobile บน `0bef4a1e`; `git diff --name-only 0bef4a1e 00bb55fb` คือไฟล์ของ PR #288 (เอกสาร, `render.staging.yaml` และ `renderStagingConfig.test.ts`) ซึ่ง CI ของ #288 ผ่านแล้ว; ก่อน merge รันเทสต์บนโค้ดที่รวมกันในเครื่อง (`renderStagingConfig`, legal, linkInBio, accountDeletionPage) ผ่าน 1,228 ข้อ และ `tsc --noEmit` ผ่าน
- **Deploy:** [`dep-dc294fvf3r2c73frd9ig`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc294fvf3r2c73frd9ig) Live 02:23:07 น. / 19:23:07 UTC (23 พ.ย.) แทน `dep-dc28rv9ksfps73de67ng` (`6770ea75`); "49 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing startup: mode=enabled; publisher=postproxy" และ "In-process publish scheduler started (PUBLISH_QUEUE=memory)"; ไม่พบ log error/fatal
- **ตรวจหลัง deploy:** `https://postdee.link/privacy`, `/terms`, `/privacy/en`, `/terms/en` ได้ 200 `text/html` (หน้าไทยมีหัวเรื่อง "นโยบายความเป็นส่วนตัวของ PostDee" และวันที่ 24 พฤศจิกายน 2026); `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401; "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้สร้าง APK ที่มีลิงก์เอกสารฉบับเต็มในแอป; `postdee.link/account-deletion` ยังไม่เปิด (short-link host ปล่อยเฉพาะหน้าเอกสาร 4 หน้า) จึงยังไม่มีลิงก์ลบบัญชีบนโดเมนนี้สำหรับ Data safety
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้างหรือติดตั้ง APK

## เปลี่ยน Staging เป็น PostProxy และเปิดชุดบัญชีเพิ่ม (main `6770ea75`) — 24 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติ ("อนุมัติ") ให้เปลี่ยนผู้ให้บริการโพสต์ของ Staging เป็น PostProxy เปิดชุดบัญชีเพิ่ม และติดตั้ง APK ใหม่ เพื่อลองเชื่อมบัญชี โพสต์จริง และซื้อด้วยร้านทดสอบ
- **ตั้งค่า:** เจ้าของให้ Codex สร้าง API key "PostDee Staging" (ทุกกลุ่ม) และ webhook ของ PostProxy ไปที่ `https://postdee-api-staging.onrender.com/webhooks/postproxy` (6 เหตุการณ์: `post.processed`, `post.imported`, `platform_post.published`, `platform_post.failed`, `platform_post.failed_waiting_for_retry`, `media.failed`) แล้วใส่ `POSTPROXY_API_KEY` และ `POSTPROXY_WEBHOOK_SECRET` แบบ "Save only" (ผู้ช่วยไม่ได้เห็นหรือจัดการค่าลับ); ผู้ช่วยตั้ง `PUBLIC_API_BASE_URL=https://postdee-api-staging.onrender.com`, `SOCIAL_PUBLISHER=postproxy` (เดิม `postpeer`) และ `SOCIAL_EXTRA_SETS_ENABLED=true` ในครั้งเดียว; ไม่ได้ตั้ง `SOCIAL_GROUP_CLEANUP` (จึงเป็น `off`); บน Staging ไม่มีคีย์ `POSTPEER_*_ACCOUNT_ID` ที่จะทำให้เริ่มทำงานไม่ได้ (ตรวจแค่ชื่อคีย์)
- **Deploy:** [`dep-dc28rv9ksfps73de67ng`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc28rv9ksfps73de67ng) จากการเปลี่ยน environment ที่ main `6770ea75` (PR #288 เอกสารและ `render.staging.yaml` เท่านั้น CI ผ่าน) Live 02:04:52 น. / 19:04:52 UTC (23 พ.ย.) แทน `dep-dc27vghksfps73dbjtrg` (`f8d577af`); "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced" และ "Social group cleanup startup: mode=off"; ไม่พบ log error/warn
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts`, `GET /social-connections`, `GET /social-connections/TIKTOK/publishing-options` และ `GET /billing/extra-account-sets` ที่ไม่มี token ได้ 401; `POST /webhooks/postproxy` ที่ไม่มีลายเซ็นได้ 401 `POSTPROXY_WEBHOOK_SIGNATURE_INVALID` (ไม่ใช่ 503 จึงมี secret แล้ว)
- **เครื่องทดสอบ:** Pixel_8 ติดตั้ง APK 12210 (profile x86_64, SHA-256 `8811ea926bfc1448c5c6fa9e1459633f1b8a7c73058e068c1783cc85eb5f85d5`, main `f8d577af`) ด้วยตัวอัปเดตแบบปลอดภัย 12209 → 12210, UID 10197 ที่เก็บภายในเครื่อง ข้อมูลแอปและฉบับร่างเหมือนเดิมก่อนและหลังติดตั้ง; หน้าเชื่อมต่อช่องทางยังแสดง TikTok, YouTube และ Instagram ที่เชื่อมผ่าน PostPeer เป็น "เชื่อมแล้ว" แม้กดรีเฟรช (การตรวจความพร้อมก่อนโพสต์ถือว่าต้องเชื่อมใหม่) จึงต้องตัดการเชื่อมต่อแล้วเชื่อมใหม่ผ่าน PostProxy; บัญชีทดสอบยังเป็นแพ็กเกจ Basic
- **แพ็กเกจ PostProxy:** Free โพสต์ได้ 10 ครั้งต่อเดือน (ใช้ไป 2) และกลุ่มบัญชี 2 กลุ่ม (ใช้ไป 1) รอบใหม่ 20 ธันวาคม 2026 พอทดสอบหนึ่งชุดบัญชี; ทดสอบหลายชุดต้องใช้แพ็กเกจ Business ($49 ต่อเดือน ให้เจ้าของซื้อเอง)
- **ย้อนกลับ:** ตั้ง `SOCIAL_PUBLISHER=postpeer` และ `SOCIAL_EXTRA_SETS_ENABLED=false` (โพสต์ที่สร้างให้ PostProxy แล้วยังทำงานต่อด้วย key ที่มีอยู่); ถ้ามีคนซื้อชุดบัญชีแล้วและจะย้อนเป็นรุ่นเก่ากว่า PR #285 ให้ตั้ง `SOCIAL_GROUP_CLEANUP=dry_run` ก่อน
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เชื่อมบัญชีผ่าน PostProxy, โพสต์จริง, รับ webhook จริง หรือซื้อชุดบัญชีด้วยร้านทดสอบ; ข้อตรวจกับ PostProxy จริงในแผน (Design §8) ยังไม่ได้ทำ
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production; มือถือ POCO ของเจ้าของไม่ได้แตะ (อีกเซสชันถืออยู่)

## Deploy main `f8d577af` (TikTok โพสต์ตรงผ่าน PostProxy, PR #286) — 24 พฤศจิกายน 2026

- **สิ่งที่เปลี่ยนบน API:** ทำงานเฉพาะเมื่อ `SOCIAL_PUBLISHER=postproxy` และ `TIKTOK_DIRECT_POST_ENABLED=true` (Staging ยังไม่ได้ตั้งทั้งคู่ จึงตอบเหมือนเดิม): ตัวเลือก TikTok อ่านจากการเชื่อมต่อ PostProxy ที่บันทึกไว้ (สาธารณะเท่านั้น สูงสุด 600 วินาที), `POST /posts` รับโพสต์ตรง, outbox ส่ง `privacy_status`, `disable_*`, `made_with_ai` และตัวเลือกแบรนด์; ตอนปิดสวิตช์ ระบบตรวจตารางเวลาลบโพสต์ตรงที่รออยู่ที่ PostProxy และคืนหน่วยโพสต์ ไม่มี migration
- **Source/CI:** main **`f8d577af4f8a677c53569deea8809b0cffad05d2`** = merge head `7d9fd045` บน main `9e0ece87` (head รวม main นั้นไว้แล้ว); CI run 45223561384 บน `7d9fd045` ผ่าน Backend API และ Flutter Mobile; บนเครื่อง API ผ่านทั้งชุด 5,522 ข้อ (5 ข้อ Sentry ที่จับเวลาไม่ผ่านเฉพาะตอนรันพร้อมกัน ผ่าน 18/18 เมื่อรันเดี่ยว), Flutter analyze ไม่มีปัญหา และเทสต์แอปที่เกี่ยวข้อง 101 ไฟล์ผ่าน 1,666 ข้อบนโค้ดที่รวม PR #287 แล้ว; การตรวจโค้ดแยกอิสระไม่พบจุดที่ต้องแก้ และสองข้อควรแก้ในตัวตรวจตารางเวลาแก้แล้วพร้อมเทสต์
- **Deploy:** [`dep-dc27vghksfps73dbjtrg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc27vghksfps73dbjtrg) Live 01:04:07 น. (24 พ.ย.) / 18:04:07 UTC (23 พ.ย.) แทน `dep-dc25ueks728c73aasfug` (`5855fb11`); "49 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started (PUBLISH_QUEUE=memory)"; ไม่พบ log error/fatal
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts`, `GET /social-connections`, `GET /social-connections/TIKTOK/publishing-options` และ `GET /billing/extra-account-sets` ที่ไม่มี token ได้ 401
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้โพสต์จริงผ่าน PostProxy/TikTok (ต้องเปิด `SOCIAL_PUBLISHER=postproxy` และ `TIKTOK_DIRECT_POST_ENABLED` ซึ่งต้องให้เจ้าของอนุมัติ); ยังไม่มี APK ที่มีหน้าตั้งค่า TikTok แบบใหม่; การถือว่าบรรทัด "การโพสต์ถือว่ายอมรับเงื่อนไขการใช้เพลงของ TikTok" เป็นความยินยอมเรื่องเพลงรอเจ้าของยืนยัน
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้างหรือติดตั้ง APK

## Deploy main `5855fb11` (ซื้อชุดบัญชีเพิ่มแบบรายเดือน, PR #285) — 23 พฤศจิกายน 2026

- **สิ่งที่เปลี่ยนบน API:** ตารางใหม่ `ExtraAccountSetSubscription` (migration `20261124090000_extra_account_sets`), webhook ของ RevenueCat สำหรับสินค้าชุดบัญชีเพิ่ม, `GET/POST /billing/extra-account-sets`, ตัวอ่านจำนวนชุดบัญชีตัวเดียวทุกจุด และกฎลบกลุ่ม PostProxy ข้อ 4 (อ่าน RevenueCat ใหม่ก่อนเตือนหรือลบทุกครั้ง และเก็บกลุ่มของชุดที่ยังจ่ายเงินอยู่เสมอ); ทั้งหมดอยู่หลัง `SOCIAL_EXTRA_SETS_ENABLED` ซึ่งปิดเป็นค่าเริ่มต้นและ Staging ยังไม่ได้ตั้ง คำตอบของ API จึงเหมือนเดิม
- **Source/CI:** main **`5855fb11cbf73204c109becdc49178567ffd08f3`** = merge head `f5bfe88b` บน main `d3f7cf4b` (main ไม่ขยับระหว่างรอ); CI run 45125428245 บน `f5bfe88b` ผ่าน Backend API และ Flutter Mobile; บนเครื่อง API ผ่านทั้งชุด 5,508 ข้อ (5 ข้อ Sentry ที่จับเวลาไม่ผ่านเฉพาะตอนรันพร้อมกัน ผ่าน 18/18 เมื่อรันเดี่ยว), ชุดฐานข้อมูลจริงผ่าน 54/54 และ 30/30 บน PostgreSQL ชั่วคราว, แอปผ่านทั้งชุด 8,097 ข้อ; การตรวจโค้ดแยกอิสระพบสองจุดที่ลบกลุ่มของชุดที่ลูกค้ายังจ่ายอยู่ แก้แล้วพร้อมเทสต์
- **Deploy:** [`dep-dc25ueks728c73aasfug`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc25ueks728c73aasfug) Live 22:45:23 น. / 15:45:23 UTC แทน `dep-dc1sc659fdbs73bo6pvg` (`d3f7cf4b`); "49 migrations found", "Applying migration `20261124090000_extra_account_sets`", "All migrations have been successfully applied."; ไม่พบ log error
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` และ `GET /billing/extra-account-sets` ที่ไม่มี token ได้ 401
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เปิด `SOCIAL_EXTRA_SETS_ENABLED` บน Staging (ต้องให้เจ้าของอนุมัติ) จึงยังไม่ได้ลองซื้อด้วยร้านทดสอบของ RevenueCat (สินค้า สิทธิ์ และชุดสินค้าสร้างไว้แล้ว); ยังไม่มี APK ที่มีหน้าซื้อชุดบัญชีเพิ่ม
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้างหรือติดตั้ง APK
## เปิดการลบบัญชีค้างไว้บน Staging และทดสอบลบบัญชีในแอป — 23 พฤศจิกายน 2026

- **เหตุผล:** เจ้าของขอให้เปิดระบบลบบัญชีก่อนมีผู้ทดสอบบน Google Play (Google Play บังคับให้ลบบัญชีได้ และนโยบายความเป็นส่วนตัวฉบับ 1.0 สัญญาไว้) เปิดเฉพาะ Android ก่อน iOS ยังไม่เปิด
- **ตั้งค่า:** เพิ่มบทบาท Firebase Authentication Admin ให้ `postdee-admin-verifier` ในโปรเจกต์ Firebase ของ Staging (`project-798caf7e-85b8-45e3-af7`; เดิมมี Firebase Authentication Viewer และ Firebase Cloud Messaging API Admin ซึ่งยังอยู่ครบ) แล้วตั้ง `FIREBASE_AUTH_DELETE_ENABLED=true` และ `UPLOAD_PROTOCOL_MODE=multipart` บน `postdee-api-staging` (ค่าอื่นไม่เปลี่ยน) ก่อนตั้งค่าได้ถามเซสชันทดสอบโพสต์แล้วว่าไม่ได้ใช้ Staging; แอปทุกรุ่นตั้งแต่ ก.ค. 2026 อัปโหลดแบบ multipart อยู่แล้ว
- **Deploy:** [`dep-dc1sc659fdbs73bo6pvg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc1sc659fdbs73bo6pvg) จากการเปลี่ยน environment ที่ main `d3f7cf4b` (ฝั่ง API เหมือน `cd782df5` ทุกไฟล์) Live 11:51:54 น. / 04:51:54 UTC; "No pending migrations to apply."; activation guard ผ่าน; `GET /health` 200, `GET /ready` 200 (database/queue `ok`), `GET /posts` และ `GET /account/deletion-readiness` ที่ไม่มี token ได้ 401
- **ทดสอบลบบัญชี:** emulator `PostDee_Pixel_7_API_34` (ไม่ใช่ Pixel_8) ติดตั้ง APK 12208 (sha256 `8de361ef…`, main `d3f7cf4b`) บัญชีทดลอง `postdee.support@gmail.com` (Basic, ไม่มีช่องทางโซเชียล) เป็นบัญชี Google เดียวในเครื่อง ตรวจอีเมลบนหน้าบัญชีก่อนกดลบทุกครั้ง
  - เตรียมข้อมูล: เผยแพร่หน้าร้าน "DeleteTest" ที่ `postdee.link/pddeltest1123` พร้อมโลโก้ PNG วงกลมแดงและลิงก์ทดสอบ ก่อนลบหน้าร้าน 200 และโลโก้ 200 `image/png` 3,674 B
  - ครั้งแรกระบบไม่ให้ลบเพราะล็อกอินนานเกิน 5 นาที ("Sign out and sign in again, then delete your account within 5 minutes") ตรงตามที่ออกแบบ; ออกจากระบบแล้วล็อกอินใหม่ ลบสำเร็จ 16:53:56 UTC แอปขึ้น "Account deleted and signed out" และกลับไปหน้าล็อกอิน
  - หลังลบ `postdee.link/pddeltest1123`, `/p/pddeltest1123` และ `/p/pddeltest1123/images/logo` ได้ 404 ทั้งหมด; ไม่พบ log error/warn ในช่วงนั้น
  - API ตอบสำเร็จหลังลบตัวตนใน Firebase แล้วเท่านั้น (ถ้าลบไม่ได้จะตอบ `503 ACCOUNT_IDENTITY_DELETE_FAILED`) ข้อความสำเร็จจึงยืนยันว่าตัวตนใน Firebase ถูกลบ ไม่ได้เปิดดูรายชื่อผู้ใช้ใน Firebase console ซ้ำ
- **ยังไม่ได้พิสูจน์:** การลบกลุ่มหรือโปรไฟล์บัญชีโซเชียลที่ผู้ให้บริการ (Staging ยังไม่ได้ใช้ PostProxy และบัญชีทดลองไม่มีช่องทางที่เชื่อมไว้) และการลบบนมือถือจริง
- **สถานะที่ทิ้งไว้:** Staging **เปิด**การลบบัญชีค้างไว้ บัญชีที่ล็อกอินบน Staging ทุกบัญชีลบได้จริงจากแอป (แอปถามยืนยันและให้ล็อกอินซ้ำภายใน 5 นาทีเสมอ); Production ไม่ได้แตะ (ยังปิด ต้องให้เจ้าของอนุมัติแยก); emulator Pixel 7 ยังมีแอป `com.postdee.postdee_mobile` รุ่นเก่า (versionCode 1, ก.ค. 2026) ซึ่งเจ้าของเผลอเปิดก่อน ไม่ได้ลบออก

## Deploy main `cd782df5` (รายงานการใช้งานของผู้ดูแลไม่นับหน่วยที่คืน, PR #280) — 23 พฤศจิกายน 2026

- **สิ่งที่เปลี่ยนบน API:** รายงานการใช้งานและรายละเอียดสมาชิกในคอนโซลผู้ดูแลไม่นับหน่วยโพสต์ที่คืนให้ลูกค้าแล้วใน `quotaPostUnits` และมีช่องใหม่ `refundedPostUnits` ("คืนหน่วย (ไม่ได้ส่งถึงแพลตฟอร์ม)") พร้อมเอกสารและ skill ของ PostProxy ไม่มี migration และไม่มีการแก้แอป
- **Source/CI:** main **`cd782df5758c4c0002270ab4ca024e4749db8cca`** = merge PR #281 (บันทึกนี้ของ deploy ก่อนหน้า) บน merge PR #280 `8435e23a` ที่ tree เท่ากับ head `bcfd56b5`; `git diff --name-only bcfd56b5 cd782df5` มีแค่ `docs/STAGING.md` CI ของ PR #280 ผ่าน Backend API ส่วน Flutter Mobile ข้ามตามเงื่อนไขไฟล์ (แก้เฉพาะ API และเอกสาร); ชุดทดสอบผู้ดูแลผ่าน 112 ข้อ และชุดฐานข้อมูลจริงของผู้ดูแลผ่าน 23 ข้อบน PostgreSQL 18 ชั่วคราว
- **Deploy:** [`dep-dc1rl56tlv9c73cu00c0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc1rl56tlv9c73cu00c0) Live 11:02:50 น. / 04:02:50 UTC แทน `dep-dc1rhsijnfac739iuis0` (`dd13c58a`); "48 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started (PUBLISH_QUEUE=memory)"; ไม่พบ log error/fatal
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` และ `POST /admin/api/view` ที่ไม่มี token ได้ 401; "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เปิดหน้ารายงานในคอนโซลผู้ดูแลบน Staging (ต้องล็อกอินผู้ดูแล); Pixel_8 ยังเป็น APK 12207 จาก `dd13c58a` ซึ่งโค้ดแอปตรงกับ main นี้
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้างหรือติดตั้ง APK

## Deploy main `dd13c58a` (ระบบ PostProxy ขั้น 2–4: เชื่อมบัญชี โพสต์ และลบกลุ่มอัตโนมัติ, PR #267, #275, #277) — 23 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งเปลี่ยนผู้ให้บริการโพสต์จาก PostPeer เป็น PostProxy และให้ PostProxy ถือเวลาตั้งโพสต์เอง (`docs/superpowers/plans/2026-11-22-postproxy-switch.md`) เซสชันตรวจสอบและทดสอบแอปรีวิว PR ทั้งสามและพบปัญหาที่แก้แล้วพร้อมเทสต์ (ลบบัญชีแล้วกลุ่ม PostProxy ค้าง, โพสต์ทันทีของโพสต์เก่าเกิน 24 ชั่วโมง, ระบบหยุดเพราะผู้ให้บริการล่ม, ช่วงแก้ไขโพสต์ในโหมด PostPeer ฯลฯ) เจ้าของตัดสินให้คืนหน่วยโพสต์ทุกกรณีที่โพสต์ไม่ได้ส่งถึงแพลตฟอร์ม
- **สิ่งที่เปลี่ยนบน API:** ทั้งหมดทำงานเฉพาะเมื่อ `SOCIAL_PUBLISHER=postproxy` ซึ่ง Staging ยังไม่ได้ตั้ง (ไม่มี `POSTPROXY_*`): กลุ่ม PostProxy หนึ่งกลุ่มต่อชุดบัญชี, route กลับจากหน้าเชื่อมบัญชี, เลือก Facebook Page, outbox สร้างโพสต์ที่ PostProxy, webhook ผลโพสต์, ตัวตรวจผลที่มาช้า, ช่วงแก้ไข 6 นาทีและยกเลิก 5 นาทีก่อนเวลา, คืนหน่วยโพสต์ครั้งเดียวต่อช่องทาง และระบบลบกลุ่มของลูกค้าที่เลิกใช้ (`SOCIAL_GROUP_CLEANUP` ค่าเริ่มต้น `off`) ในโหมด PostPeer ที่ Staging ใช้อยู่: โพสต์มี `changeRules` `{60, null, null}` และการลบบัญชีลบกลุ่ม PostProxy ก่อน (ไม่มีกลุ่มบน Staging จึงไม่มีผล)
- **Source/CI:** main **`dd13c58acc3b31538eb64f18241f5907c0c02c9a`** เป็นการ merge head `5241c8fe` (ซึ่งรวม main `e0f05df8` ของ PR #278 ไว้แล้ว) tree ของ merge เท่ากับ head และ `git diff --name-only 5241c8fe dd13c58a` ไม่มีไฟล์ต่างกัน [CI 45104386933](https://github.com/NOI56/PostDeeMobile/actions/runs/45104386933) ผ่านทั้ง Backend API และ Flutter Mobile
- **ทดสอบบนเครื่อง:** API ผ่าน 5,391 ข้อบน #275 และผ่านทั้งชุดบน #277 ยกเว้นข้อที่ไม่เสถียรเดิม (Dot/Sentry และ Sentry ที่จับเวลา ซึ่งไม่ผ่านบน main เดิมในเครื่องนี้ด้วย); Mobile ผ่าน 8,010 ข้อ; ชุดฐานข้อมูลจริง `POSTDEE_POSTPROXY_DB_TEST_URL` (publishing 21 กรณีและ group cleanup) และ social linking ผ่านบน PostgreSQL 18 ชั่วคราว
- **Deploy:** [`dep-dc1rhsijnfac739iuis0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc1rhsijnfac739iuis0) Live 10:55:55 น. / 03:55:55 UTC แทน `dep-dc1h0i142hec73ab88ug` (`c3c4ca6e`); "48 migrations found", ใช้ `20261122180000_postproxy_connections`, `20261122190000_postproxy_publishing` และ `20261123100000_postproxy_group_cleanup` สำเร็จ; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started (PUBLISH_QUEUE=memory)"; ไม่พบ log error/fatal หลังเริ่มทำงาน
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts`, `GET /social-connections` และ `GET /social-connections/publishing-readiness` ที่ไม่มี token ได้ 401; `POST /webhooks/postproxy` ได้ 503 (ยังไม่ตั้งค่า ตามที่ออกแบบ); "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้เปิด `SOCIAL_PUBLISHER=postproxy` (ต้องให้เจ้าของซื้อแพ็กเกจ PostProxy ใส่ API key ใน Render เอง ลงทะเบียน webhook และอนุมัติการโพสต์จริง) จึงยังไม่ได้ทดสอบการเชื่อมบัญชีหรือโพสต์ผ่าน PostProxy จริง; เซสชันตรวจสอบสร้าง APK 12207 จาก `dd13c58a` เพื่อตรวจโหมด PostPeer บน Pixel_8
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้างหรือติดตั้ง APK (เซสชันตรวจสอบเป็นผู้ติดตั้ง)

## Deploy main `c3c4ca6e` (ลบไฟล์ของโพสต์ที่ถูกลบออกจากที่เก็บไฟล์, PR #269) — 22 พฤศจิกายน 2026

- **ที่มา:** เซสชันตรวจสอบและทดสอบแอปพบว่า `DELETE /posts/:id` ลบแค่แถวในฐานข้อมูล ไฟล์วิดีโอ สำเนาแต่ละช่องทาง (`platformVideoS3Keys` สูงสุด 3 ไฟล์ต่อโพสต์ตั้งแต่ PR #263) หน้าปก และภาพตัวอย่างของโพสต์ที่ถูกลบจึงค้างใน R2 จนกว่าจะลบบัญชี เพราะงานลบไฟล์ 7 วันหาไฟล์ได้จากโพสต์ที่ยังอยู่เท่านั้น
- **สิ่งที่เปลี่ยนบน API:** ตอนลบโพสต์ที่ยังรอส่ง ระบบบันทึกทุกไฟล์ที่โพสต์ใช้ลงตารางใหม่ `ReleasedPostMedia` ในขั้นเดียวกับที่ลบแถว (migration `20261122170000_released_post_media`) คำขอไม่เรียกที่เก็บไฟล์เลย งานลบไฟล์ 7 วันตัวเดิมลบไฟล์นั้นหลังลบโพสต์ 24 ชั่วโมง เฉพาะเมื่อไม่มีโพสต์อื่นของเจ้าของใช้ไฟล์นั้น ถ้ายังมีโพสต์ใช้ ไฟล์ตามรอบของโพสต์นั้นแทน ลบไม่สำเร็จจะลองใหม่รอบถัดไป โพสต์ใหม่ที่ใช้ไฟล์ที่เริ่มลบแล้วได้ `409 UPLOAD_MEDIA_EXPIRED` (ภาพตัวอย่างได้ `409 POST_THUMBNAIL_INVALID` แอปส่งใหม่โดยไม่แนบภาพ) และตัวช่วยลองใหม่ของธุรกรรมเจ้าของลองใหม่เมื่อคำสั่ง SQL ดิบชนกัน (`P2010` 40001/40P01)
- **Source/CI:** main **`c3c4ca6e13383c433b337106e7e1794eff9b1a59`** เป็นการ merge head `c74766a4` (ซึ่งรวม main `dac4ef6b` ของ PR #270 ไว้แล้ว) โดย `git diff --name-only c74766a4 c3c4ca6e` ไม่มีไฟล์ต่างกัน [CI 45040445800](https://github.com/NOI56/PostDeeMobile/actions/runs/45040445800) ผ่าน Backend API ส่วน Flutter Mobile ข้ามตามที่ออกแบบ (PR แก้แค่ `apps/api` กับเอกสาร)
- **ทดสอบบนเครื่อง:** API ผ่าน 5,184 ข้อ (8 ข้อที่จับเวลา คือ Sentry และชุดรูป/เทมเพลตหน้าร้าน ผ่านเมื่อรันเดี่ยว) build, `tsc` และ `prisma validate` ผ่าน; ใช้ migration ทั้ง 45 ไฟล์บน PostgreSQL 18 ชั่วคราว ชุดฐานข้อมูลจริง `POSTDEE_TEST_DATABASE_URL` ผ่าน 48 จาก 49 ข้อ (ข้อที่ไม่ผ่านคือ `linkInBioThemeAccess.database` ซึ่งอ่าน cache แผนของหน้าร้านจาก PR #245 ไม่เกี่ยวกับงานนี้) และ `ADMIN_TEST_DATABASE_URL` ผ่าน 41/41 รวมการลบบัญชีกับตารางใหม่
- **Deploy:** [`dep-dc1h0i142hec73ab88ug`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc1h0i142hec73ab88ug) Live 22:57:03 น. / 15:57:03 UTC แทน `dep-dc1fkiafngtc73fh94a0` (`2a060fa0`); "45 migrations found", ใช้ `20261122170000_released_post_media` สำเร็จ; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"; ไม่พบ log error/fatal หลังเริ่มทำงาน
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` และ `DELETE /posts/:id` ที่ไม่มี token ได้ 401; "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **การลบไฟล์ครั้งแรก:** ไม่ลบไฟล์ที่ค้างอยู่เดิม เพราะโพสต์ที่ถูกลบก่อน deploy นี้ไม่ได้ถูกบันทึก จะลบเฉพาะไฟล์ของโพสต์ที่ถูกลบหลัง deploy นี้ 24 ชั่วโมงหลังลบ งานลบไฟล์รอบแรก (ประมาณ 15:59 UTC) ไม่มี log `Post media expiry incomplete` และไม่มี log ของแอปเลยถึง 16:00 UTC (งานนี้เขียน log เฉพาะเมื่อลบได้หรือลบไม่สำเร็จ)
- **ยังไม่ได้พิสูจน์:** ยังไม่ได้ลองลบโพสต์จริงบน Staging แล้วรอ 24 ชั่วโมงให้ไฟล์ถูกลบ; ไฟล์อัปโหลดที่ไม่เคยมีโพสต์ใช้ (รวมไฟล์สำหรับ AI แคปชัน) ยังเก็บไว้จนลบบัญชี รอเจ้าของตัดสินใจระยะเวลา
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK (ไม่ต้องแก้แอป)

## Deploy main `2a060fa0` (โพสต์คลิปทุกแนวด้วยคุณภาพสูงสุดของแต่ละช่องทาง, PR #263) — 22 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งให้ลูกค้าโพสต์คลิปแนวนอนหรือแนวตั้งได้เหมือนโพสต์ในแอปของแพลตฟอร์มเอง ถ้าคลิปเกินมาตรฐานให้ลดลงแค่ถึงค่าสูงสุดที่ช่องทางนั้นรับ และเลือกให้ไฟล์ที่ต้องแปลงใช้ค่าคุณภาพที่แพลตฟอร์มแนะนำ (1080p 8/12 Mbps ที่ 30/60 FPS) เซสชันตรวจสอบและทดสอบแอปรีวิว 3 รอบ แก้ครบแล้วได้ "no blockers"
- **สิ่งที่เปลี่ยนบน API:** `POST /posts` และ `POST /posts/submissions/recover` รับ `platformVideoS3Keys` แบบเลือกส่งได้ (ช่องทาง → ไฟล์อัปโหลด) ตรวจความเป็นเจ้าของและสถานะ READY เหมือน `videoS3Key` ผิดรูปแบบได้ `400 INVALID_PLATFORM_VIDEO_KEYS`; คอลัมน์ใหม่ `Post.platformVideoS3Keys` (JSONB, migration `20261122120000_post_platform_video_keys`); worker ส่ง `platformVideoS3Keys[platform] ?? videoS3Key`; การลบไฟล์หลัง 7 วันและหลังโพสต์ลบทุกไฟล์ใน map; อัปโหลดวิดีโอทั่วไปรับได้ทุกสัดส่วน (รูปยังต้อง 9:16) แอปรุ่นเก่าที่ไม่ส่ง field นี้ทำงานเหมือนเดิม
- **Source/CI:** main **`2a060fa0cca7f5c6f1b6d3bf29766a25da437fee`** เป็นการ merge head `c7faf680` บนฐาน `d00cbe38` โดย tree ของ merge เท่ากับ head ที่ CI ตรวจ [CI 45019667364](https://github.com/NOI56/PostDeeMobile/actions/runs/45019667364) ผ่านทั้ง Backend API และ Flutter Mobile
- **ทดสอบบนเครื่อง:** Flutter analyze ไม่มีปัญหา, `flutter test` ทั้งชุดบน `c7faf680` ผ่าน 7,818 ข้อ ข้าม 17 ข้อ; API ผ่าน 5,169 ข้อ (6 ข้อที่จับเวลา คือ Sentry 5 และ profilePlatformCatalog 1 ผ่านเมื่อรันเดี่ยว 38 ข้อ) build, `tsc` และ `prisma validate` ผ่าน; ชุดฐานข้อมูลจริง `postMediaRetention.database`, `postClaim.database`, `duePostRead.database` ผ่านบน PostgreSQL 18 ชั่วคราว
- **Deploy:** [`dep-dc1fkiafngtc73fh94a0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc1fkiafngtc73fh94a0) Live 21:22:25 น. / 14:22:25 UTC แทน `dep-dc1crvetlv9c73boqk9g` (`5facda4a`); "44 migrations found", ใช้ `20261122120000_post_platform_video_keys` สำเร็จ; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"; ไม่พบ log error/fatal หลังเริ่มทำงาน
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ที่ไม่มี token ได้ 401; "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้พิสูจน์:** ยังไม่มี APK ที่ส่ง `platformVideoS3Keys` เซสชันตรวจสอบจะสร้าง APK จาก main นี้และทดสอบบน Pixel_8 ด้วยคลิป 7 แบบ (แนวนอน 1080p, 1080p60, 4K, HDR10, HLG, หมุน 90 องศา, FPS ไม่คงที่); ยังไม่ได้โพสต์จริงด้วยบัญชีโซเชียล (ต้องขออนุญาตเจ้าของ); ยังไม่ได้ทดสอบ iOS
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## Deploy main `5facda4a` (เก็บสไตล์แคปชัน AI กับบัญชี, PR #264 และระบบพื้นฐาน PostProxy, PR #265) — 22 พฤศจิกายน 2026

- **ที่มา:** ขั้นที่ 3 ของระบบจำสไตล์ (`docs/superpowers/plans/2026-11-22-caption-style-memory.md`) เจ้าของสั่งผ่านเซสชันตรวจสอบและทดสอบแอป และเลือก "แยกทั้งสองอย่าง" (แยกสไตล์ตามชุดบัญชีและตามภาษาแคปชัน) เซสชันตรวจสอบรีวิว PR #264 แบบอ่านอย่างเดียว พบปัญหา (ข้อความยาวมากทำให้เซิร์ฟเวอร์ค้าง, บันทึกทับหลังโหลดไม่สำเร็จ, สไตล์ที่เก็บในเครื่องหาย) แก้ใน `b9271e22` แล้วตรวจซ้ำได้ "no blockers"
- **สิ่งที่เปลี่ยนบน API:**
  - ตารางใหม่ `CaptionStyleMemory` หนึ่งแถวต่อบัญชี ลบตามเมื่อลบผู้ใช้ (migration `20261122160000_caption_style_memory`) และ route `GET /caption-style-memory`, `PUT /caption-style-memory/slots/:accountSet/:captionLanguage`, `PUT /caption-style-memory/settings`, `POST /caption-style-memory/import` (รายละเอียดใน `API.md` หัวข้อ "Caption Style Memory") ตัวอย่างถูกตัดลิงก์ อีเมล ไอดีไลน์ เบอร์โทร และแฮชแท็กก่อนเก็บ และข้อความดิบเกิน 2,000 ตัวอักษรถูกปฏิเสธก่อนตัด
  - PR #265 ของอีกเซสชันมาด้วยใน main นี้: `User.lastActiveAt`, ตาราง `ProviderWebhookEvent` (migration `20261122150000_postproxy_foundation`) และ `POST /webhooks/postproxy` ซึ่งยังไม่ทำงานเพราะ Staging ไม่มี `POSTPROXY_*`
- **Source/CI:** main **`5facda4a0d4f11c3aba9c2059e7e8c26cdb3a6be`** เป็นการ merge head `c6a53ecc` (ซึ่งรวม main `0531e955` ของ PR #265 ไว้แล้ว) โดย `git diff --name-only c6a53ecc 5facda4a` ไม่มีไฟล์ต่างกัน [CI 45006457763](https://github.com/NOI56/PostDeeMobile/actions/runs/45006457763) ผ่านทั้ง Backend API และ Flutter Mobile
- **ทดสอบบนเครื่อง:** API ผ่าน 5,134 ข้อ (ไม่ผ่าน 2 ข้อของ Sentry ที่จับเวลา ผ่านเมื่อรันเดี่ยว 18 ข้อ) build, `tsc` และ `prisma validate` ผ่าน; ใช้ migration ทั้ง 43 ไฟล์บน PostgreSQL 18 ชั่วคราว `prisma migrate diff` ไม่พบความต่าง และชุดฐานข้อมูลจริงใหม่ `POSTDEE_CAPTION_STYLE_DB_TEST_URL` ผ่าน (เขียนพร้อมกัน 8 ครั้ง, นำเข้าครั้งเดียว, ลบตามผู้ใช้); Flutter analyze ไม่มีปัญหา และ `flutter test` ทั้งชุดบน `b9271e22` ผ่าน 7,604 ข้อ ข้าม 17 ข้อ
- **Deploy:** [`dep-dc1crvetlv9c73boqk9g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc1crvetlv9c73boqk9g) Live 18:13:21 น. / 11:13:21 UTC แทน `dep-dc14niff3r2c73bk76mg` (`d0a22919`); "43 migrations found", ใช้ `20261122150000_postproxy_foundation` และ `20261122160000_caption_style_memory` สำเร็จ; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"; ไม่มี log ระดับ error/fatal ถึง 11:25 UTC
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts`, `GET /caption-style-memory` และ `PUT /caption-style-memory/slots/1/th` ที่ไม่มี token ได้ 401; `POST /webhooks/postproxy` ได้ 503 (ยังไม่ตั้งค่า ตามที่ออกแบบ); "Proxy chain shape" ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้พิสูจน์:** ยังไม่มี APK ที่เรียก route ใหม่ (แอปเดิมไม่เรียกและยังเก็บสไตล์ในเครื่อง) เซสชันตรวจสอบจะสร้าง APK จาก main ที่รวมแล้วและทดสอบบน Pixel_8 รวมถึงการอัปโหลดสไตล์เดิมครั้งแรกและการแยกตามชุดบัญชีและภาษา
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## Deploy main `d0a22919` (ถอยงานโพสต์คลิปแนวนอนออก, PR #253) — 22 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งเอา PR #249 (โพสต์คลิปแนวนอน) และ PR #250 (แกลเลอรีวิดีโอ Android) ออก PR #250 ยังไม่ได้ merge จึงปิดไปโดยเก็บ branch ไว้ ส่วน PR #249 และ PR #252 ที่แก้ต่อจากกันถูกถอยออกใน [PR #253](https://github.com/NOI56/PostDeeMobile/pull/253) แอปและ API กลับไปรับเฉพาะคลิปแนวตั้ง 9:16 เหมือนก่อน PR #249
- **Source/CI:** main **`d0a2291940909db735d9f4d7a7c5d8bfeaf8cfc8`** เป็นการ merge head `31cf847c` บนฐาน `bc936e9d` โดย `git diff --name-only 31cf847c d0a22919` ไม่มีไฟล์ต่างกัน [CI 44970885741](https://github.com/NOI56/PostDeeMobile/actions/runs/44970885741) ผ่านทั้ง Backend API และ Flutter Mobile ในเครื่อง API ผ่าน 4,941 ข้อ (ข้าม 111 ข้อที่ต้องเปิดทดสอบแยก) build และ `prisma validate` ผ่าน Flutter analyze ไม่พบปัญหา และชุดทดสอบหน้าสร้างโพสต์กับพรีวิวผ่าน 289 ข้อ
- **Deploy:** [`dep-dc14niff3r2c73bk76mg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dc14niff3r2c73bk76mg) Live เวลา 08:57:44 น. / 01:57:44 UTC แทน `dep-dbvffeec6qcc73b4njo0` (`dedf91af`) Prisma พบ 41 migration และไม่มี migration ค้าง คอลัมน์ `Post.portraitVideoS3Key` กับ migration `20261118180000_post_portrait_video` ยังอยู่โดยไม่มีโค้ดใช้ เพราะ Staging ใช้ migration นี้ไปแล้ว ตัวตรวจความพร้อมของการโพสต์ผ่าน (`mode=enabled; publisher=postpeer`, คิวว่าง) และตัวจัดคิวโพสต์ใน API เริ่มทำงาน ไม่พบ log ระดับ error/fatal ในช่วง deploy
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (`database` และ `queue` เป็น `ok`, `Cache-Control: no-store`), `/posts` ที่ไม่มี token 401 และ `Proxy chain shape` มีค่า `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ยังไม่ได้ทำ:** ยังไม่ได้สร้างหรือติดตั้ง APK ใหม่ Pixel_8 ยังเป็น build profile 12199 ที่มีโพสต์แนวนอน และ POCO M6 Pro อาจยังเป็น build 10202 จาก PR #250 ส่วนแอปรุ่นเก่าที่ยังส่ง `portraitVideoS3Key` มา API จะไม่สนใจค่านั้นและใช้ `videoS3Key` กับทุกช่องทาง Production ไม่ได้แตะ

## Deploy main `dedf91af` (โพสต์คลิปแนวนอน, PR #249) — 19 พฤศจิกายน 2026

- **สิ่งที่เปลี่ยน:** แอปรับคลิปแนวนอนและแสดงพรีวิวตามช่องทาง TikTok กับ Instagram Reels ใช้ภาพแนวนอน ส่วน YouTube Shorts กับ Facebook Page Reels ใช้ไฟล์ 9:16 ที่วางภาพเดิมตรงกลางและเติมขอบดำ ฐานข้อมูลเพิ่ม `Post.portraitVideoS3Key` แบบเลือกส่งได้เพื่อเก็บไฟล์ 9:16 สำหรับโพสต์ทันที ตั้งเวลา และส่งซ้ำ
- **Source/CI:** main **`dedf91afad6668710195511bcb2d569af6948e7b`** รวม [PR #249](https://github.com/NOI56/PostDeeMobile/pull/249) จากฐาน `c8f31a14` โดย GitHub Compare ยืนยันว่าไฟล์ตรงกับ head `81ffdf80131d7266f922022c00406cb96a35db6d` ทุกไฟล์ [CI 44493188148](https://github.com/NOI56/PostDeeMobile/actions/runs/44493188148) ผ่านทั้ง Backend API และ Flutter Mobile
- **ทดสอบในเครื่อง:** API ผ่าน 4,944 ข้อ (ข้าม 111 ข้อที่ต้องเปิดทดสอบแยก) ชุด PostgreSQL สำหรับการเปลี่ยนแปลงนี้ผ่าน 16 ข้อหลังใช้ migration บนฐานข้อมูลทดสอบชั่วคราว Flutter analysis และชุดทดสอบที่เกี่ยวข้อง 255 ข้อผ่าน ตรวจ FFmpeg บนเดสก์ท็อปด้วยคลิป 1920×1080 ได้ไฟล์ H.264 1080×1920 กับเสียง AAC และภาพอยู่กึ่งกลาง
- **Deploy:** [`dep-dbvffeec6qcc73b4njo0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbvffeec6qcc73b4njo0) Live เวลา 20:22:22 น. / 13:22:22 UTC แทน `dep-dbucg56k1f9s739rpvh0` (`5f765278`) Prisma ใช้ migration `20261118180000_post_portrait_video` สำเร็จ ตัวตรวจความพร้อมของการโพสต์ผ่าน และตัวจัดคิวโพสต์ใน API เริ่มทำงาน ตรวจ log ระดับ error/fatal ในช่วง deploy แล้วไม่พบรายการ
- **ตรวจหลัง deploy:** Render ใช้ `/health` เป็น health check และยืนยันสถานะ Live สภาพแวดล้อมที่ใช้ตรวจเข้าถึง URL Staging โดยตรงไม่ได้ จึงยังไม่ได้ยืนยัน HTTP และเฮดเดอร์ของ `/health`, `/ready` และ `/posts` บน Staging ส่วนการตรวจ API ในเครื่องได้ 200, 200 (`database` และ `queue` เป็น `ok`, `Cache-Control: no-store`) และ 401 เมื่อไม่มี token ตามลำดับ
- **ยังไม่ได้ทดสอบ:** มี APK Debug สำหรับตรวจ build ด้วยคีย์แยก แต่ยังไม่ได้ติดตั้งบนเครื่องจำลองหรือทดสอบโพสต์ด้วยบัญชีโซเชียลจริง

## Deploy main `5f765278` (แคปชัน AI รอคิว, แยกขีดจำกัดคำขอของคนที่ใช้ IP ร่วมกัน, cache หน้าร้าน, PR #245) — 18 พฤศจิกายน 2026

- **ที่มา:** ข้อ 4–6 จากการตรวจกรณีมีผู้ใช้มาก เจ้าของสั่ง "เริ่มทำอันนี้ก่อนเลย" แล้วกด "Yes, after CI"
- **สิ่งที่เปลี่ยน:**
  - แคปชัน AI ที่เจอช่องเต็ม รอได้ถึง 10 วินาที (มาก่อนได้ก่อน รอได้ไม่เกิน 50 คำขอ) ก่อนตอบ `AI_MEDIA_BUSY` ระหว่างรอยังไม่ถือไฟล์และยังไม่หักเครดิต
  - ขีดจำกัดรวมนับแยก 3 กลุ่มต่อ IP: คำขอไม่ล็อกอิน 300, คำขอที่มี token และผู้เข้าชมหน้าร้าน กลุ่มละ 3,000 (`RATE_LIMIT_ADDRESS_MAX_REQUESTS` ค่าใหม่ ไม่ต้องตั้ง); คำขอที่ล็อกอินแล้วนับต่อบัญชีอีก 300
  - หน้าร้าน: เก็บข้อมูลหน้าและแพ็กเกจเจ้าของไว้ 10 วินาที รูปไว้ 10 นาที (สูงสุด 64 รูป); รูปตอบ `private, max-age=300` พร้อม `ETag` และตอบ `304` เมื่อรูปไม่เปลี่ยน; HTML ยัง no-store
- **Source/CI:** main **`5f7652788048e972437affa8389eb2c0bf41d5b5`** (merge PR #245 head `846877ad`); [CI 44178916209](https://github.com/NOI56/PostDeeMobile/actions/runs/44178916209) ผ่าน (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ API และเอกสาร); tree ของ main เท่ากับ head ที่ CI ตรวจ (`7d6eabed`) ซึ่งรวม main `a8782653` (PR #242/#244) ไว้แล้ว
- **ทดสอบบนเครื่อง:** `tsc`, build, helper `tsc` และ `prisma validate` ผ่าน; เทสต์ API ทั้งชุดบนโค้ดที่รวมแล้วผ่าน 4,940 ข้อ ไม่ผ่าน 1 ข้อคือ `sentryFatal` (จับเวลา ผ่านเมื่อรันเดี่ยว)
- **Deploy:** [`dep-dbucg56k1f9s739rpvh0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbucg56k1f9s739rpvh0) Live 04:34:30 น. / 21:34:30 UTC วันที่ 17 (ก่อนหน้าคือ `dep-dbuc30gm7kps73bv8f20` ที่ `508b39e6`); "40 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"; ไม่มี error
- **ตรวจหลัง deploy:**
  - `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอินได้ 401
  - กลุ่มขีดจำกัด: `GET /posts` ไม่มี token ได้ `RateLimit-Limit: 300`; มี token ปลอมได้ `3000` (แล้วถูกปฏิเสธ 401); หน้าร้าน `/p/postdee-demo-20261005` ได้ `3000` และ HTML ยัง `no-store`
  - รูปโลโก้ร้านทดสอบ: ครั้งแรก 200 (19,164 bytes, 0.40 วินาที) พร้อม `Cache-Control: private, max-age=300` และ ETag; ส่ง `If-None-Match` ได้ 304 ไม่มีข้อมูล (0.065 วินาที); ขอซ้ำแบบปกติ 200 ใน 0.064 วินาที (จาก cache ไม่อ่านที่เก็บไฟล์); รูปที่ไม่มีได้ 404 `no-store` ไม่มี ETag
- **ยังไม่ได้พิสูจน์:** ไม่ได้ทดสอบแคปชัน AI ที่ต้องรอคิวจริงบน Staging (ต้องยิงพร้อมกันหลายคำขอด้วยบัญชีที่มีเครดิต) และไม่ได้ทดสอบกับคนหลายคนบนเครือข่ายเดียวกันจริง
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## Deploy main `508b39e6` (ภาพตัวอย่างเล็กของโพสต์บนเซิร์ฟเวอร์ และข้อความเมื่อไฟล์ถูกลบ, PR #242) — 18 พฤศจิกายน 2026

- **ที่มา:** POCO M6 Pro ของเจ้าของเห็นแต่ช่องว่างแทนภาพของโพสต์ 20-23 ต.ค. เพราะระบบลบคลิปและหน้าปกหลังโพสต์เสร็จ 7 วัน (PR #234/#236) และเครื่องใหม่ไม่เคยเก็บภาพไว้; เจ้าของเลือก "เก็บภาพเล็กไว้บนเซิร์ฟเวอร์" แล้วสั่งเพิ่มข้อความบอกผู้ขายเมื่อไฟล์ถูกลบ และสั่ง "รอ CI แล้ว merge + deploy"
- **สิ่งที่เปลี่ยน:**
  - คอลัมน์ใหม่ `Post.thumbnailS3Key` (migration `20261118090000_post_thumbnail` เพิ่มคอลัมน์ว่างคอลัมน์เดียว) และการอัปโหลด `purpose: "post-thumbnail"` (JPEG ไม่เกิน 256 KiB)
  - `POST /posts` รับ `thumbnailS3Key` แบบไม่บังคับ ถ้าใช้ไม่ได้ตอบ `POST_THUMBNAIL_INVALID` แล้วแอปส่งโพสต์เดิมซ้ำโดยไม่มีภาพ; ภาพนี้ไม่ถูกส่งไปแพลตฟอร์ม
  - `GET /posts` และ `GET /posts/:id` ที่ขอ `includeMedia=true` ส่ง `thumbnailUrl` แม้หลังลบไฟล์แล้ว; รอบลบ 7 วันไม่แตะภาพนี้ การลบบัญชีลบพร้อมไฟล์อื่นของบัญชี
  - แอป (ยังไม่มี APK): อัปโหลดภาพเล็กตอนส่งโพสต์; Post details บอกว่าไฟล์ถูกลบแล้วและดูคลิปได้ที่ไหน บอกวิธีส่งใหม่ และบอกวันที่ระบบยังเก็บไฟล์ของโพสต์ที่ล้มเหลว; มีคำถามใหม่ในหน้าช่วยเหลือ; นโยบายความเป็นส่วนตัว 4 ภาษาอัปเดตแล้ว
- **Source/CI:** main **`508b39e6e02ee2610104a35aaa37c7f9fdbed39a`** (merge PR #242 head `da4d434e` เข้ากับ main `52d52a0d`); [CI 44167364257](https://github.com/NOI56/PostDeeMobile/actions/runs/44167364257) ผ่านครบ (Backend API และ Flutter Mobile) บน `da4d434e`; ส่วนที่ main เพิ่มมาคือเอกสาร `docs/STAGING.md` และ `docs/RENDER_ENVIRONMENT_KEYS.md` (PR #243) และเทสต์ที่อ่าน `STAGING.md` ผ่านบนโค้ดที่รวมแล้ว
- **ทดสอบบนเครื่อง:** เทสต์ API ทั้งชุดผ่าน 4,920 ข้อ (ข้าม 111 ข้อที่ต้องใช้ฐานข้อมูลจริง); ชุดฐานข้อมูลจริงบน fixture 55441 ผ่าน 36 ข้อ; `flutter analyze` ไม่มีปัญหา; `flutter test` ทั้งชุดบน `da4d434e` ผ่าน 7,388 ข้อ ข้าม 17 ข้อ
- **Deploy:** [`dep-dbuc30gm7kps73bv8f20`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbuc30gm7kps73bv8f20) Live 04:06:29 น. / 21:06:29 UTC วันที่ 17 (ก่อนหน้าคือ `dep-dbubbkec6qcc73d7nhsg` ที่ `256f90b8`); "40 migrations found", "Applying migration `20261118090000_post_thumbnail`", "All migrations have been successfully applied."; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` และ `POST /uploads` ไม่ล็อกอินได้ 401; "Proxy chain shape" ได้ `resolved` 2 เท่ากับ `cf-connecting-ip` 2; ไม่มี error หลังขึ้นจนถึง 21:09 UTC รวมรอบลบไฟล์รอบแรก
- **ยังไม่ได้พิสูจน์:** ยังไม่เคยอัปโหลดภาพเล็กจริงไป R2 บน Staging และยังไม่เห็นบนเครื่อง ต้องใช้ APK ที่สร้างจาก main นี้ส่งโพสต์ แล้วเปิดดูจากอีกเครื่อง; โพสต์ที่ไฟล์ถูกลบไปก่อนหน้านี้ (เช่นโพสต์ 20-23 ต.ค.) จะไม่มีภาพนี้
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## ตั้ง `PUBLISH_MAX_CONCURRENT=16` และ deploy main `256f90b8` — 18 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่าถ้ามีโพสต์ตั้งเวลาเดียวกันจำนวนมาก จะให้ออกเร็วขึ้นได้อย่างไร คำตอบคือเพิ่มจำนวนโพสต์ที่ตัวจัดคิวส่งพร้อมกันจากค่าเริ่มต้น 4 (ยังไม่ต้องใช้ BullMQ/Redis) เจ้าของอนุญาตค่า **16** บน Staging ("Yes, set 16")
- **สิ่งที่เปลี่ยน:** เพิ่ม environment variable `PUBLISH_MAX_CONCURRENT=16` บน `postdee-api-staging` เท่านั้น (เดิมไม่ได้ตั้ง จึงใช้ 4); Render แก้แบบรวมกับค่าเดิม ไม่แตะค่าอื่น และสั่ง deploy ใหม่ให้เอง
- **Source/CI:** การ deploy ครั้งนี้ใช้ main ล่าสุด **`256f90b89bf59fca228f26f3501014a36b539976`**; โค้ด API (`apps/api`) เหมือน `9efbbdf5` ทุกไฟล์ ส่วนที่เพิ่มคือ PR #240 และ #241 ที่แก้แอปมือถือกับเอกสาร ทั้งสองผ่าน CI ครบ (Backend API และ Flutter Mobile) และ merge ตรงกับ head ที่ CI ตรวจ (`111529f8`, `d4d6d984`)
- **Deploy:** [`dep-dbubbkec6qcc73d7nhsg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbubbkec6qcc73d7nhsg) Live 03:16:46 น. / 20:16:46 UTC วันที่ 17 (ก่อนหน้าคือ `dep-dbu8l1ifngtc73e2tsq0` ที่ `9efbbdf5`); "39 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอินได้ 401; ระบบเริ่มทำงานได้จึงยืนยันว่าค่า 16 อยู่ในช่วงที่รับได้ (นอก 1–32 ระบบจะไม่ยอมเริ่ม)
- **ยังไม่ได้พิสูจน์:** ไม่มี log ที่พิมพ์ค่านี้ออกมา และ Staging มีโพสต์น้อยเกินกว่าจะเห็นความต่าง; ยังไม่รู้ว่าผู้ให้บริการโพสต์รับพร้อมกันได้กี่โพสต์ ถ้าตอนคนใช้เยอะเห็น `Social publishing paused` กับ `PUBLISH_PROVIDER_RATE_LIMITED` ให้ลดค่าลง
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production (ยังไม่มีค่านี้) ไม่แก้ environment variable อื่น ไม่สร้าง APK

## Deploy main `9efbbdf5` (โพสต์ยังรอคิวเมื่อ PostPeer ปฏิเสธ แทนการขึ้นว่าล้มเหลว, PR #238) — 18 พฤศจิกายน 2026

- **ที่มา:** การตรวจกรณีมีผู้ใช้มากพบว่า เมื่อ PostPeer ปฏิเสธเพราะเครดิตหมด (402), ส่งถี่เกิน (429) หรือระบบไม่พร้อม (503) โพสต์ของลูกค้าจะถูกตัดสินว่าล้มเหลวทันทีและเสียสิทธิ์โพสต์ของเดือนนั้น; เจ้าของสั่ง "แก้ข้อ 1 เลย" แล้วสั่ง "รอ CI แล้วขึ้น Staging"
- **สิ่งที่เปลี่ยน:**
  - PostPeer 402/429/503 กลายเป็นการปฏิเสธที่รู้ชนิด (`NO_CREDITS`, `RATE_LIMITED`, `UNAVAILABLE`); TikTok Direct Post + 503 ยังถือว่าไม่รู้ผล เหมือนเดิม
  - โพสต์ที่ทุกช่องถูกปฏิเสธกลับไปรอคิว (`QUEUED`) โดยไม่บันทึกผลช่องใดและไม่แจ้งลูกค้า
  - ตัวจัดคิวหยุดส่งชั่วคราว: เครดิตหมด 10 นาที (แจ้งเตือนเข้า Sentry ครั้งเดียวต่อรอบหยุด), ระบบไม่พร้อม 60 วินาที, ส่งถี่เกิน 30 วินาทีหรือตาม `Retry-After` ไม่เกิน 10 นาที
  - โพสต์ที่เลยเวลาโพสต์มาเกิน 24 ชั่วโมงแล้วยังถูกปฏิเสธ จะล้มเหลวเหมือนเดิม
- **Source/CI:** main **`9efbbdf527d9b7a63f7fd902c73282bf4b933ec2`** (merge PR #238 head `90e33638`); [CI 44133206386](https://github.com/NOI56/PostDeeMobile/actions/runs/44133206386) ผ่าน (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ API และเอกสาร); tree ของ main เท่ากับ head ที่ CI ตรวจ (`bb813571`)
- **ทดสอบบนเครื่อง:** `tsc` ทั้งโปรเจกต์, build และ helper `tsc` ผ่าน; เทสต์ API ทั้งชุดผ่าน 4,896 ข้อ ไม่ผ่าน 0 ข้อ (ข้าม 110 ข้อที่ต้องใช้ฐานข้อมูลจริง); เทสต์ใหม่ครอบคลุมการแปลงรหัสของ PostPeer, การรอคิวของโพสต์ที่ถูกปฏิเสธ, การหยุดชั่วคราวพร้อมแจ้งเตือนครั้งเดียว และการล้มเหลวหลังเลย 24 ชั่วโมง
- **Deploy:** [`dep-dbu8l1ifngtc73e2tsq0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbu8l1ifngtc73e2tsq0) Live 00:12:01 น. / 17:12:01 UTC วันที่ 17 (ก่อนหน้าคือ `dep-dbu7tkmtlv9c739afing` ที่ `c8089deb`); "39 migrations found", "No pending migrations to apply."; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอินได้ 401; ยังไม่มี log หยุดส่งหรือ error หลังขึ้น
- **ยังไม่ได้พิสูจน์:** ยังไม่เคยให้ PostPeer ตอบ 402/429/503 จริงบน Staging (ต้องทดสอบด้วยบัญชีจริงซึ่งต้องขออนุญาตเจ้าของ)
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## Deploy main `c8089deb` (ปิดช่องโหว่จังหวะชนกันของระบบลบไฟล์ และไม่ถอดเครื่องหมายลบ, PR #236) — 17 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy `81c65d49` ผู้ช่วยอีกฝ่าย (พลอย) ตรวจโค้ดพบความเสี่ยง 2 กรณี:
  - **โพสต์ใหม่ชนกับรอบลบ:** `POST /posts` ตรวจไฟล์ที่ถูกลบก่อนเริ่มบันทึกโพสต์ ถ้ารอบลบทำเครื่องหมายแทรกเข้ามาระหว่างนั้น โพสต์ใหม่จะชี้ไฟล์ที่กำลังถูกลบ
  - **ลบได้บางไฟล์:** ลบคลิปได้แต่ลบหน้าปกไม่ได้ ระบบจะถอดเครื่องหมายออก โพสต์จึงดูเหมือนไฟล์ครบทั้งที่คลิปหายไปแล้ว
  - ไม่พบว่าไฟล์ของลูกค้าหาย และ Production ไม่เคยรันระบบลบนี้; เจ้าของสั่ง "แก้เลย" แล้วสั่ง "รอ CI แล้วขึ้น Staging"
- **สิ่งที่เปลี่ยน:**
  - ตรวจไฟล์ที่ถูกลบซ้ำในขั้นตอนบันทึกโพสต์ ภายใต้ล็อกบัญชีเดียวกับรอบลบ
  - เครื่องหมาย `mediaDeletedAt` ไม่ถูกถอดอีก; คอลัมน์ใหม่ `mediaPurgedAt` บันทึกว่าลบครบแล้ว
  - ทุกรอบตามลบโพสต์ที่ยังลบค้างก่อน แล้วจึงลบโพสต์ใหม่; ถ้าลบล้มรอบนั้นจะหยุดรับโพสต์ใหม่
- **Source/CI:** main **`c8089debff384e7540836ccac6eb28a3e5fa276d`** (merge PR #236 head `981d8f47`); [CI 44123857625](https://github.com/NOI56/PostDeeMobile/actions/runs/44123857625) ผ่าน (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ API และเอกสาร); tree ของ main เท่ากับ head ที่ CI ตรวจ (`f6ff374e`)
- **ทดสอบบนเครื่อง:**
  - เทสต์ API ทั้งชุดผ่าน 4,921 ข้อ ไม่ผ่าน 0 ข้อ รวมชุดทดสอบฐานข้อมูลจริง 9 ชุด
  - เทสต์ใหม่ให้รอบลบกับการสร้างโพสต์ชนกัน 20 รอบบน PostgreSQL จริง: ก่อนแก้สำเร็จทั้งคู่ 17 รอบ หลังแก้ 0 รอบ
  - `prisma migrate diff` ไม่พบความต่าง
- **Deploy:** [`dep-dbu7tkmtlv9c739afing`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbu7tkmtlv9c739afing) Live 23:22:03 น. / 16:22:03 UTC (ก่อนหน้าคือ `dep-dbu6ltmk1f9s73afj8ug` ที่ `81c65d49`); "39 migrations found", "Applying migration `20261117160000_post_media_purge_tracking`"; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอินได้ 401
- **รอบลบแรก:** 23:24:00 น. / 16:24:00 UTC log `Post media expired { posts: 0, retried: 15 }`
  - โพสต์ทดสอบ 15 โพสต์ที่ลบไปรอบก่อนถูกสั่งลบซ้ำ (ไฟล์หายไปแล้ว คำสั่งลบจึงสำเร็จทันที) แล้วบันทึกว่าลบครบ
  - ไม่มีโพสต์ใหม่ถึงกำหนดลบ และไม่มี log `POST_MEDIA_EXPIRY_INCOMPLETE`
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## Deploy main `81c65d49` (ลบไฟล์วิดีโอและหน้าปกของโพสต์ที่จบแล้วเกิน 7 วัน, PR #234) — 17 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามเรื่องค่าเก็บไฟล์วิดีโอ แล้วสั่ง "ทำเลย เก็บ 7 วัน"; ก่อน deploy แจ้งแล้วว่ารอบแรกจะลบไฟล์ของโพสต์ทดสอบที่จบเกิน 7 วันทันทีและกู้คืนไม่ได้ เจ้าของตอบ "ขึ้น Staging เลย"
- **สิ่งที่เปลี่ยน:** งานในตัว API ลบไฟล์วิดีโอและหน้าปกของโพสต์ที่จบแล้ว (สำเร็จ สำเร็จบางช่องทาง หรือไม่สำเร็จ) เกิน 7 วัน ทำงาน 2 นาทีหลังเปิดแล้วทุก 30 นาที; ไฟล์ที่ยังมีโพสต์อื่นรอส่งหรือเพิ่งจบไม่ถึง 7 วันใช้ร่วมอยู่จะไม่ถูกลบ; รูปลิงก์ร้านไม่ถูกแตะ; แถวโพสต์ยังอยู่และได้ `mediaDeletedAt`; โพสต์ใหม่ที่ชี้ไฟล์ที่ถูกลบแล้วได้ `409 UPLOAD_MEDIA_EXPIRED`
- **Source/CI:** main **`81c65d499990bc56c89b616449779df187f52b6e`** (merge PR #234 head `a74b0087`); [CI 44107411434](https://github.com/NOI56/PostDeeMobile/actions/runs/44107411434) ผ่าน (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ API และเอกสาร); tree ของ main เท่ากับ head ที่ CI ตรวจ (`f8ae6fae`); เทสต์ API ทั้งชุดบนเครื่องผ่าน 4,869 ข้าม 107 ไม่ผ่าน 0; ชุดทดสอบฐานข้อมูลจริง 9 ชุดผ่าน 36 เทสต์
- **Deploy:** [`dep-dbu6ltmk1f9s73afj8ug`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbu6ltmk1f9s73afj8ug) Live 21:57:20 น. / 14:57:20 UTC (ก่อนหน้าคือ `dep-dbtmckd9fdbs73dhuv30` ที่ `1cbabbfc`); "38 migrations found", "Applying migration `20261117120000_post_media_retention`" เสร็จในราว 0.1 วินาที; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"
- **ตรวจหลัง deploy:** `GET /health` 200; `GET /ready` 200 พร้อม database และ queue `ok` และ `Cache-Control: no-store`; `GET /posts` ไม่ล็อกอินได้ 401
- **รอบลบแรก:** 21:59:17 น. / 14:59:17 UTC log `Post media expired { posts: 15 }` คือลบไฟล์ของโพสต์ทดสอบ 15 โพสต์ ไม่มี log `POST_MEDIA_EXPIRY_INCOMPLETE`
- **ยังไม่ได้ตรวจ:** ดูโพสต์เก่าในแอปว่าไม่มีภาพตัวอย่างแล้ว และข้อความ `UPLOAD_MEDIA_EXPIRED` บนเครื่อง (ยังไม่มี APK ที่มีข้อความนี้)
- **สถานะที่ทิ้งไว้:** ไม่แตะ Production ไม่แก้ environment variable ไม่สร้าง APK

## ติดตั้ง APK 12197 (main `85192817`: คำไทยไม่ถูกตัดกลางคำ ปุ่ม Google ตามกฎแบรนด์ และพื้นที่แตะ 48 dp, PR #231) — 17 พฤศจิกายน 2026

- **ที่มา:** ผลตรวจทั้งแอปด้วยเช็กลิสต์ ui-ux-pro-max วันที่ 17 พ.ย. ข้อ 1–3 แก้ใน PR #231 จากนั้นเจ้าของสั่ง "สร้าง APK ลงเครื่อง"
- **Source/CI:** main **`851928177da5bac3602d3a90a07b04b6aac97335`** (merge ของ PR #231, head `0f6a79c0`); [CI 44011913392](https://github.com/NOI56/PostDeeMobile/actions/runs/44011913392) ผ่านทั้ง Backend API และ Flutter Mobile; ชุดทดสอบเต็มบนเครื่อง 7,334 ผ่าน; tree ของ main เท่ากับชุดที่ทดลอง merge ไว้ (`b904c004`); ก่อนติดตั้ง `ls-remote` ยังเป็น `85192817`
- **Staging API:** ไม่ได้ deploy เพราะ PR #231 แก้เฉพาะ `apps/mobile`
- **ก่อนติดตั้ง:** อีมูเลเตอร์ปิดอยู่ จึงเปิด Pixel_8 ใหม่ด้วย `-no-snapshot-load`; เครื่องรัน APK **12196** (SHA-256 `00f32fae…`) ตรงกับบันทึกล่าสุด ไม่มี session อื่นทำงานหรือรอใช้เครื่อง
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12197** (`build-profile-apk --build-number=8197 --target-platform android-x64 --split-per-abi`) สร้างใน worktree `E:\PostDeeBuild\apk-12197` (detached ที่ `85192817`; ไฟล์ที่ยังไม่ commit มีเฉพาะไฟล์ปลั๊กอิน Windows 3 ไฟล์จาก `pub get`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,680,459 bytes, SHA-256 **`d56263c439a864ffa9b266351a7c4441d95c48f2ffb0c8b818431647b920d7b2`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังดูเสร็จ
  - `Invoke-PostDeeAndroidApkUpdate` (สคริปต์หยุดเองถ้า APK บนเครื่องไม่ใช่ `00f32fae…`): 12196 → 12197, UID **10197**, internal volume เดิม
  - ข้อมูลในเครื่องเท่าเดิมทั้งก่อนติดตั้ง หลังติดตั้ง และหลังดูเสร็จ: 149 ไฟล์, 85 JSON, 45 manifest, md5 `85d7cddd…`; `/data` เหลือ 1.6 GB
- **ตรวจบนเครื่อง (โหมดสว่าง ภาษาไทย ขนาดตัวหนังสือปกติ ดูภาพหน้าจอก่อนแตะทุกครั้ง):** แอปเปิดได้ มีแถบ STAGING ล็อกอินค้างอยู่
  - **พื้นที่แตะ (วัดจากโครงสร้างการเข้าถึงด้วย `uiautomator dump`):** หน้าหลัก กระดิ่ง 48×48 dp, รูปโปรไฟล์ 48×48 dp, แถวแพ็กเกจสูง 72 dp (บัญชีนี้มีหลายบรรทัด); โพสต์ทั้งหมด ปุ่มกรองทั้ง 3 สูง 48 dp
  - **เชื่อมต่อช่องทาง:** บนจอปกติปุ่มยังอยู่ข้างชื่อทุกแถว ("Instagram Reels" ไม่ถูกตัด)
- **ภาพหลักฐาน:** 4 ภาพในเครื่องของเจ้าของที่ `D:\PostDeeMobile\artifacts\ui-fixes-1-3-2026-11-17\device-apk-12197\` และภาพก่อน/หลังแบบออฟไลน์ที่ `..\compare\` (ไม่ได้ commit)
- **ยังไม่ได้ตรวจบนเครื่อง:** ปุ่ม Google (บัญชีล็อกอินอยู่ จึงไม่เห็นหน้าล็อกอิน); คำไทยที่ไม่ถูกตัดเมื่อตัวหนังสือใหญ่หรือจอเล็ก (ต้องเปลี่ยนขนาดตัวหนังสือของระบบ); หน้ายืนยันอายุ (ยืนยันไปแล้ว); โหมดมืด ภาษาอื่น และเครื่องจริง ทั้งหมดนี้ยืนยันด้วยเทสต์อัตโนมัติและภาพที่วาดออฟไลน์เท่านั้น
- **สถานะที่ทิ้งไว้:** แอปอยู่หน้าหลัก; APK ตัวถัดไปต้องใช้เลขรุ่นมากกว่า 8197; ไม่แตะ Production ไม่แก้ environment variable

## ติดตั้ง APK 12196 (main `a94836d7`: ป้ายบนจอเล็ก หัวการ์ดหน้าหลัก และข้อความซ้ำตอนโหลดไม่สำเร็จ, PR #230) — 17 พฤศจิกายน 2026

- **ที่มา:** ผลตรวจสีและการจัดวางวันที่ 16 พ.ย. ข้อ 9–11 แก้ใน PR #230 (ข้อ 12 ไม่ใช่ปัญหาจริง เพราะข้อมูลจำลองที่ใช้ตรวจมีสถานะ `SCHEDULED` ซึ่งเซิร์ฟเวอร์ไม่เคยส่ง) จากนั้นเจ้าของสั่ง "ลง APK ดูเลย"
- **Source/CI:** main **`a94836d7637eb16c38e722f9f5bc3e616b4eed11`** (merge ของ PR #230, head `0bfac2b6`); [CI 44005847516](https://github.com/NOI56/PostDeeMobile/actions/runs/44005847516) ผ่าน (Backend API และ Flutter Mobile ซึ่งรันชุดทดสอบเต็ม); tree ของ main เท่ากับ head ที่ CI ตรวจ; fetch ซ้ำหลัง build `main` ยังเป็น `a94836d7`
- **Staging API:** ไม่ได้ deploy เพราะ PR #230 แก้เฉพาะ `apps/mobile`
- **ก่อนติดตั้ง:** เครื่องรัน APK **12195** (SHA-256 `81b6b822…`) ตรงกับบันทึกล่าสุด ไม่มีการแตะจอราว 33 นาที และไม่มี session อื่นทำงานหรือรอใช้เครื่อง
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12196** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8196`) สร้างใน worktree `E:\PostDeeWork\ui-color-layout-review` (detached ที่ `a94836d7`; ไฟล์ที่ยังไม่ commit มีเฉพาะไฟล์ปลั๊กอิน Windows 3 ไฟล์จาก `pub get` ซึ่งไม่อยู่ใน build ของ Android), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,682,337 bytes, SHA-256 **`00f32fae99c701357feb0fe9e0b6120dd088a238303deccf86c9f1c9ac74bfd9`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังดูเสร็จ
  - `Invoke-PostDeeAndroidApkUpdate`: 12195 → 12196 (03:37:45 UTC), UID **10197**, internal volume เดิม
  - ข้อมูลในเครื่องเท่าเดิมทั้งก่อนติดตั้ง หลังติดตั้ง และหลังดูเสร็จ: 149 ไฟล์, 85 JSON, 45 manifest, md5 `85d7cddd…`, shared_prefs 13 ไฟล์
- **ตรวจบนเครื่อง (โหมดสว่าง ภาษาไทย ขนาดตัวหนังสือปกติ ดูภาพหน้าจอก่อนแตะทุกครั้ง แตะเฉพาะแท็บล่าง):** แอปเปิดได้ มีแถบ STAGING ล็อกอินค้างอยู่
  - **หน้าหลัก:** การ์ดช่องทางแสดงโลโก้ 3 ช่องทางเรียงบรรทัดเดียวใต้ "เชื่อมแล้ว 3/4 ช่องทาง" การ์ดไม่สูงขึ้น
  - **ลิงก์ร้าน:** แถบด้านล่างแบ่ง 2:3 "ตรวจและเผยแพร่" กว้างกว่า "บันทึกร่าง" (ภาพก่อนติดตั้งยังแบ่งครึ่งเท่ากัน)
  - **ปฏิทิน:** ชื่อ "Facebook" ในตัวกรองมีขนาดเท่าชื่ออื่นบนจอปกติ ไม่ถูกย่อ; ตัวกรองกลับเป็น "ทั้งหมด" เพราะแอปเริ่มใหม่หลังติดตั้ง
- **ภาพหลักฐาน:** 4 ภาพและภาพรวม 1 ภาพในเครื่องของเจ้าของที่ `D:\PostDeeMobile\artifacts\ui-color-layout-review-2026-11-16\device-apk-12196\` (ไม่ได้ commit)
- **ยังไม่ได้ตรวจบนเครื่อง:** หัวการ์ด "โพสต์คลิปถัดไป" (บัญชีนี้มีฉบับร่าง หน้าหลักจึงแสดงการ์ด "ทำโพสต์ต่อ"); ข้อความตอนโหลดไม่สำเร็จในหน้าบัญชีและหน้าลิงก์ร้าน (ต้องทำให้การโหลดล้มเหลว); ป้ายตัวกรองและลูกศรบนจอเล็กกับตัวหนังสือใหญ่ (ต้องเปลี่ยนขนาดตัวหนังสือของระบบ); โหมดมืด ภาษาอื่น และเครื่องจริง ทั้งหมดนี้ยืนยันด้วยเทสต์อัตโนมัติและภาพที่วาดออฟไลน์เท่านั้น
- **สถานะที่ทิ้งไว้:** แอปอยู่หน้าปฏิทิน; APK ตัวถัดไปต้องใช้เลขรุ่นมากกว่า 8196; ไม่แตะ Production ไม่แก้ environment variable

## ติดตั้ง APK 12195 (main `76698bf9`: ภาพขยับรอบ 2 PR #224 และสีที่อ่านง่ายขึ้น PR #225) — 17 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่ามีอะไรยังไม่เข้า main, push หรือ deploy; ผลคือ Staging API เป็นปัจจุบันแล้ว แต่ APK บนเครื่องยังไม่มี PR #224 และ #225 เจ้าของจึงสั่ง "Build APK now"
- **Source/CI:** main **`76698bf91a95022ba35930977c8736b5cad8eebc`** (merge ของ PR #225); CI ของ PR #225 ผ่าน (Backend API และ Flutter Mobile); fetch ซ้ำก่อนติดตั้ง `main` ยังเป็น `76698bf9` และ `git merge-base --is-ancestor origin/main HEAD` ผ่าน
- **Staging API:** ไม่ได้ deploy เพราะหลัง `1cbabbfc` (PR #226) ไม่มีการแก้ `apps/api` หรือ `render.yaml`; Staging ยังรัน `1cbabbfc` ตามบันทึกด้านล่าง
- **ก่อนติดตั้ง:** เครื่องรัน APK **12194** (SHA-256 `cf8a25da…`) ตรงกับบันทึกล่าสุด; session "ปรับปรุงสีและการจัดวางเลเยอร์" (ผู้ติดตั้ง 12194) ตอบปล่อยเครื่องก่อนติดตั้ง
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12195** (`build-profile-apk --build-number=8195 --target-platform android-x64 --split-per-abi`) สร้างใน worktree `E:\PostDeeBuild\apk-12195` (detached ที่ `76698bf9`; ไฟล์ที่ยังไม่ commit มีเฉพาะไฟล์ปลั๊กอิน Windows 3 ไฟล์ที่ `pub get` สร้าง ซึ่งไม่อยู่ใน build ของ Android), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,682,333 bytes, SHA-256 **`81b6b82294aada725fb483ae19f5431fe3fd151dc08675ffc4c48a9ff9148e3d`** ตรงกับ APK บนเครื่องหลังติดตั้ง
  - `Invoke-PostDeeAndroidApkUpdate`: 12194 → 12195 (20:53:17 UTC 16 พ.ย.), UID **10197**, internal volume เดิม
  - รอบแรกสร้างโดยไม่มี `--split-per-abi` จึงได้เลขรุ่น 8195 ซึ่งต่ำกว่า 12194; Android ปฏิเสธ (`INSTALL_FAILED_VERSION_DOWNGRADE`) โดยไม่แตะเครื่อง ตรวจซ้ำแล้วยังเป็น 12194 `cf8a25da…`; build ที่ติดตั้งจริงต้องมี `--split-per-abi` เพื่อให้ได้ 4000 + เลข build
  - ข้อมูลในเครื่องเท่าเดิมก่อนและหลังติดตั้ง: 149 ไฟล์, 85 JSON, 45 manifest, md5 `85d7cddd…`, shared_prefs 13 ไฟล์
- **ตรวจบนเครื่อง:** เปิดแอปได้ มีแถบ STAGING ล็อกอินค้างอยู่ หน้าหลักโหลดข้อมูลจาก Staging ได้ ("แพ็กเกจ Basic", เครดิตเติมโพสต์ 550 · AI 300, ฉบับร่าง "ทำโพสต์ต่อ", "เชื่อมแล้ว 3/4 ช่องทาง", โพสต์ล่าสุด); ชื่อแท็บที่เลือกในแถบเมนูล่างเป็นเขียวเข้ม
- **ยังไม่ได้ตรวจบนเครื่อง:** ภาพขยับ 5 จุดของ PR #224 และจุดอื่นของ PR #225 (เครื่องหมายถูกในขั้นเลือกช่องทาง, กล่องเตือนในโหมดมืด); โหมดมืด; เครื่องจริง
- **สถานะที่ทิ้งไว้:** แอปอยู่หน้าหลัก; APK ตัวถัดไปต้องใช้เลขรุ่นมากกว่า 8195; ไม่แตะ Production ไม่แก้ environment variable

## Deploy main `1cbabbfc` (ตัวตั้งเวลาอ่านเฉพาะโพสต์ที่ถึงเวลา และตั้งจำนวนงานพร้อมกันได้, PR #226) — 17 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่าระบบรับคนได้กี่คน แล้วสั่ง "ทดสอบโหลดจริง" และ "แก้เลย"
- **ปัญหา (วัดจากการทดสอบโหลดบนเครื่อง main `d087a1ab` จำกัด API 0.5 CPU และฐานข้อมูล 0.1 CPU ตามแพ็กเกจ Render, ผู้ใช้จำลอง 20,000 คน โพสต์ 1,000,000 รายการ):** ตัวตั้งเวลาโพสต์ถามหาโพสต์ที่ถึงเวลาโดยไล่อ่านโพสต์ทุกรายการ ใช้ 8.3 วินาทีต่อรอบ จนฐานข้อมูลไม่มีแรงเหลือ แอปตอบได้แค่ 5 คำขอต่อวินาทีและมีข้อผิดพลาด `500`; จำนวนโพสต์ที่ส่งพร้อมกัน (4) และ AI แคปชั่นพร้อมกัน (2) เขียนตายตัวในโค้ด
- **สิ่งที่เปลี่ยน:**
  - index ใหม่ `Post (status, scheduledAt, id)` (migration `20261117090000_post_due_poll_index` เพิ่ม index อย่างเดียว ไม่แตะข้อมูล)
  - อ่านโพสต์ "โพสต์เลย" ก่อน แล้วอ่านโพสต์ตั้งเวลาที่ถึงเวลาตามเวลาและ id ทั้งสองส่วนเรียงแบบ (`scheduledAt`, `id`) เพื่อให้ PostgreSQL ใช้ index ได้จริง
  - `PUBLISH_MAX_CONCURRENT` (1–32 ค่าเริ่มต้น 4) และ `AI_CAPTION_MAX_CONCURRENT` (1–16 ค่าเริ่มต้น 2) ปรับได้จาก environment variable; **ยังไม่ได้ตั้งบน Staging** จึงทำงานเหมือนเดิม
- **ผลวัดซ้ำบนข้อมูลชุดเดิม:** คำถามตรวจโพสต์เหลือไม่ถึง 0.12 มิลลิวินาที; ไม่มีข้อผิดพลาดถึง 60 คำขอต่อวินาที; 80 คำขอต่อวินาทีฐานข้อมูล 0.1 CPU เต็ม (ขีดเดิม ไม่ได้เกิดจากการแก้นี้); ทำ 400 โพสต์ให้ถึงเวลาพร้อมกัน ส่งครบใน 15 วินาที (ผู้ให้บริการจำลอง)
- **Source/CI:** main **`1cbabbfc58febe48173cb3801144328a04762f0b`** (merge PR #226 head `1a1650a1`); [CI 43948411722](https://github.com/NOI56/PostDeeMobile/actions/runs/43948411722) ผ่าน (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้เพราะแก้แค่ API และเอกสาร); `git diff --name-only 1a1650a1 1cbabbfc` ว่าง; เทสต์ API ทั้งชุดบนเครื่องผ่าน 4,853 ข้าม 102 และไม่ผ่าน 1 ที่ `prismaOwnerOperationCoordinator.test.ts` (ส่วนลบบัญชี ไม่เกี่ยว รันเดี่ยวผ่าน 3/3); ชุดทดสอบฐานข้อมูลจริง `POSTDEE_TEST_DATABASE_URL` ทั้ง 8 ชุดผ่าน 31 เทสต์ รวม `duePostRead.database.test.ts` ใหม่
- **Deploy:** [`dep-dbtmckd9fdbs73dhuv30`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbtmckd9fdbs73dhuv30) Live 03:25:12 น. / 20:25:12 UTC 16 พ.ย. (ก่อนหน้าคือ `dep-dbtabsei0phs73f5jt40` ที่ `d087a1ab`); "37 migrations found", "Applying migration `20261117090000_post_due_poll_index`" เสร็จในราว 0.1 วินาที; log เริ่มทำงานขึ้น "Social publishing activation guard passed: publish backlog is empty" และ "In-process publish scheduler started"; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียก `GET /posts` โดยไม่ล็อกอินได้ 401, ไม่มี log error ถึงราว 20:27 UTC, `Proxy chain shape` ได้ `resolved` 2 ตรงกับ `cf-connecting-ip` 2
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ หรือรหัสข้อผิดพลาด; แอปที่ติดตั้งอยู่ใช้ได้ต่อ ไม่ต้องสร้าง APK
- **ยังไม่ได้ทำ:** ไม่ได้ตั้ง `PUBLISH_MAX_CONCURRENT` หรือ `AI_CAPTION_MAX_CONCURRENT` บนบริการใด (ต้องให้เจ้าของอนุญาต); ไม่ได้ส่งโพสต์จริงทดสอบ; ยังไม่ได้วัดบน CPU และหน่วยความจำ 256 MB ของ Render เอง; ไม่แตะ Production

## ติดตั้ง APK 12194 (main `8eaad9a4`: ขอบแถบเมนูล่าง พื้นปุ่มรอง ขอบตัวเลือกที่เลือกอยู่ และระยะการ์ดปฏิทิน, PR #221) — 16 พฤศจิกายน 2026

- **ที่มา:** เจ้าของให้ตรวจสีและการจัดวางของแอป แล้วสั่ง "แก้ 4 จุดแรก" (PR #221) และ "ลง APK ดูเลย"
- **Source/CI:** main **`8eaad9a4f19ace328a8a82762619c7931f25664e`** (merge ของ PR #221, head `795b2115`); CI ของ PR ผ่านใน [CI 43885933222](https://github.com/NOI56/PostDeeMobile/actions/runs/43885933222) (Backend API และ Flutter Mobile) และชุดทดสอบ mobile เต็มบนเครื่องผ่าน 7,183 / ข้าม 17 / ล้ม 0 บน `795b2115`; `main` ต่างจาก head นั้นเฉพาะ `docs/STAGING.md` ของ PR #222 และ `production_config_files_test.dart` ผ่านบนโค้ดที่รวมแล้ว; fetch ซ้ำหลัง build `main` ยังเป็น `8eaad9a4`
- **Staging API:** ไม่ได้ deploy เพราะ PR #221 แก้เฉพาะ `apps/mobile` และ skill; Staging ยังรัน `d087a1ab` ตามบันทึกด้านล่าง
- **ก่อนติดตั้ง:** เครื่องรัน APK **12193** (SHA-256 `189c28a3…`) ตรงกับบันทึกล่าสุด แอปอยู่หน้าหลัก ไม่มีการแตะจอราว 21 นาที; session "AI caption cancellation credits" ตอบปล่อยเครื่องก่อนติดตั้ง
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12194** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8194`) สร้างใน worktree `E:\PostDeeWork\ui-color-layout-review` (detached ที่ `8eaad9a4`; ไฟล์ที่ยังไม่ commit มีเฉพาะไฟล์ปลั๊กอิน Windows 3 ไฟล์ที่ `pub get` สร้าง ซึ่งไม่อยู่ใน build ของ Android), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,551,265 bytes, SHA-256 **`cf8a25da73a9d8f8604e2578dd6039c69e684b8f29ce9ac47b92e6e600a92e4d`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังดูเสร็จ
  - `Invoke-PostDeeAndroidApkUpdate`: 12193 → 12194 (15:04:44 UTC), UID **10197**, internal volume เดิม
  - ข้อมูลในเครื่องเท่าเดิมทั้งก่อนติดตั้ง หลังติดตั้ง และหลังดูเสร็จ: 149 ไฟล์, 85 JSON, 45 manifest, md5 `85d7cddd…`
- **ตรวจบนเครื่อง (โหมดสว่าง ภาษาไทย ดูภาพหน้าจอก่อนแตะทุกครั้ง แตะเฉพาะแท็บล่าง ลูกศรสัปดาห์ วันที่ และ "วันนี้"):** แอปเปิดได้ มีแถบ STAGING ล็อกอินค้างอยู่ และโหลดข้อมูลจาก Staging ได้
  - **แถบเมนูล่าง:** มีเส้นขอบบางด้านบน การ์ดสีขาวที่เลื่อนอยู่ข้างใต้ไม่กลืนกับแถบแล้ว
  - **ปฏิทิน:** "สัปดาห์" และตัวกรอง "ทั้งหมด" ที่เลือกอยู่เป็นเขียวจางมีขอบเขียว; "+ สร้างโพสต์" มีพื้นขาว; วันที่ 14 พ.ย. ที่มี 3 โพสต์ การ์ดเว้นระยะจากกันชัดเจน
  - **ลิงก์ร้าน:** "+ เพิ่มลิงก์" และ "บันทึกร่าง" มีพื้นขาว
- **สิ่งที่สังเกต (ไม่ได้เกิดจากการแตะของ session นี้):** ภาพหน้าจอก่อนติดตั้ง (15:04:32 UTC) หน้าหลักยังขึ้น "แพ็กเกจ Starter เหลือ 665 เครดิตโพสต์" ซึ่งเป็นหน้าที่ยังไม่ได้โหลดใหม่ตั้งแต่การลองของ PR #219 แต่หลังอัปเดตและเปิดแอปใหม่ หน้าหลักขึ้น "แพ็กเกจ Basic" พร้อม "เครดิตเติมคงเหลือ: โพสต์ 550 เครดิต · AI 300 เครดิต" ต่อเนื่องถึง 15:07 UTC; session นี้ไม่ได้เปิดหน้าแพ็กเกจ หน้าสร้างโพสต์ หรือปุ่มเกี่ยวกับการซื้อ; session "AI caption cancellation credits" (ผู้ซื้อ `postdee_starter_monthly` ผ่าน Test Store ราว 14:38:40 UTC) อธิบายว่าแพ็กเกจจาก Test Store หมดอายุเร็วกว่าของจริง และ API ตัดสินแพ็กเกจจากข้อมูลผู้สมัครของระบบซื้อ: เซิร์ฟเวอร์ยังเป็น Starter ถึง 14:40-14:41 UTC และเป็น Basic แล้วเมื่อราว 15:05 UTC จึงอยู่ได้ไม่ถึงราว 26 นาที ยังไม่ได้วัดระยะเวลาที่แน่นอน; session นี้ไม่ได้ตรวจสาเหตุเองจาก log; ผู้ที่ต้องใช้ AI แคปชั่นบนบัญชีนี้ต้องซื้อ Starter ผ่าน Test Store ใหม่ (ต้องให้เจ้าของอนุญาต) และทำให้เสร็จภายในไม่กี่นาที
- **ภาพหลักฐาน:** ภาพหน้าจอ 6 ภาพและภาพรวม 1 ภาพในเครื่องของเจ้าของที่ `D:\PostDeeMobile\artifacts\ui-color-layout-review-2026-11-16\device-apk-12194\` (ไม่ได้ commit)
- **ยังไม่ได้ตรวจบนเครื่อง:** โหมดมืด; แท็บแพ็กเกจหลัก/เสริม ตัวเลือกวิธีส่ง TikTok ชุดช่องทางที่บันทึกไว้ และปุ่มเลือกเวลาโพสต์ (เห็นจากภาพที่วาดออฟไลน์เท่านั้น); ภาษาอังกฤษ เวียดนาม และตากาล็อก; เครื่องจริง
- **สถานะที่ทิ้งไว้:** แอปอยู่หน้าหลัก ปฏิทินกลับมาที่สัปดาห์ปัจจุบัน; APK ตัวถัดไปต้องใช้เลขรุ่นมากกว่า 8194; ไม่แตะ Production ไม่แก้ environment variable

## ติดตั้ง APK 12193 และลองยกเลิก AI แคปชั่นแบบเสียเครดิตบนเครื่อง (main `d087a1ab`, PR #219) — 16 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งให้ลูกค้าที่ยกเลิกระหว่าง AI คิดแคปชั่นเสียเครดิตตามโหมดที่เลือก และมีคำเตือนบอกจำนวนเครดิตก่อน จากนั้นเลือกเพิ่มว่า ยกเลิกก่อนคลิปถึง AI ก็เสียเครดิต และออกจากหน้าจอแทนการกดยกเลิกก็เสียเครดิต จึงทำ PR #219 หลังขึ้น Staging แล้วเจ้าของสั่ง "สร้าง APK ลองเลย" และ "ซื้อผ่าน Test Store"
- **Source/CI:** main **`d087a1abe49af421e3660fdb9f0c2a28cc071d0a`** (merge ของ PR #219, head `106c3443`; merge และ deploy โดย Codex ก่อน session นี้กลับมาทำ); CI ของ PR ผ่านใน [CI 43810638464](https://github.com/NOI56/PostDeeMobile/actions/runs/43810638464) (Backend API และ Flutter Mobile); `git diff --name-only 106c3443 d087a1ab` ว่าง; fetch ซ้ำก่อนติดตั้ง `main` ยังเป็น `d087a1ab`
- **Staging API:** [`dep-dbtabsei0phs73f5jt40`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbtabsei0phs73f5jt40) Live 13:44:25 น. / 06:44:25 UTC ที่ `d087a1ab` (ก่อนหน้าคือ `dep-dbt7sjlg1s2s7391bdk0` ที่ `3eaa090e`); session นี้ตรวจซ้ำเอง: `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` ได้ 401 และ `POST /captions/generate-from-clip/cancel` ได้ 401 (เส้นทางที่ไม่มีได้ 404), "36 migrations found", "No pending migrations to apply.", ไม่มี log error, `Proxy chain shape` ยัง `resolved` 2
- **ก่อนติดตั้ง:** เครื่องรัน APK **12192** (SHA-256 `d09ef14a…`) ตรงกับบันทึกล่าสุด หน้าจออยู่ที่หน้าโฮมของเครื่อง; แจ้ง session Claude ที่ busy 2 ตัวก่อนติดตั้ง session "ปรับปรุงสีและการจัดวางเลเยอร์" ตอบว่าไม่ได้ใช้เครื่อง และหยุด `flutter test` ชุดเต็มของตัวเองระหว่างที่ลองบนเครื่อง
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12193** (`build-profile-apk --target-platform=android-x64 --split-per-abi --build-number=8193`) สร้างใน worktree `E:\PostDeeBuild\apk-12193` (detached ที่ `d087a1ab`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,551,265 bytes, SHA-256 **`189c28a309babb9ea01e1c203893eb1beb2f66f6e842e47ae8c74487cabc137b`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังลองเสร็จ
  - `Invoke-PostDeeAndroidApkUpdate`: 12192 → 12193 (14:33:34 UTC), UID **10197**, internal volume เดิม
  - ข้อมูลในเครื่องเท่าเดิมทั้งก่อนติดตั้ง หลังติดตั้ง และหลังลองเสร็จ: 149 ไฟล์, 45 manifest, md5 `85d7cddd…`
- **บัญชีทดสอบ:** ตอนเปิดแอปบัญชีเป็น Basic ปุ่ม AI เป็น "ดูแพ็กเกจเพื่อใช้ AI" จึงเริ่ม AI แคปชั่นไม่ได้ เจ้าของสั่งซื้อผ่าน Test Store: หน้าต่าง "Test Store Purchase" สินค้า `postdee_starter_monthly` ราคา $0.99 กด "Test valid purchase" แล้วขึ้น "สมัคร Starter สำเร็จ" (ไม่มีการจ่ายเงินจริง) ยอด AI เป็น 336 เครดิต (รายเดือน 36 / 50 และเครดิตเติม 300)
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง, คลิปทดสอบ 8 วินาที, โหมดมาตรฐาน 1 เครดิต):**
  - **ยกเลิกตอน AI กำลังเขียน:** กด "ยกเลิก" แล้วขึ้นแผ่นคำเตือน "ยกเลิกตอนนี้จะเสีย 1 เครดิต" ข้อความ "AI ยังทำแคปชั่นไม่เสร็จ ถ้ายกเลิก คุณจะไม่ได้แคปชั่นนี้ และไม่ได้เครดิตคืน" ปุ่มหลัก "รอ AI ต่อ" และปุ่ม "ยกเลิก เสีย 1 เครดิต" กดยืนยันขณะปุ่ม AI ขึ้น "AI กำลังเขียนแคปชั่น" ได้ข้อความ "ยกเลิกแล้ว ข้อความเดิมยังอยู่ ใช้ไป 1 เครดิต" ยอด 336 → **335** ทันที; log ฝั่ง API: `AI caption trace` `outcome` `seller_cancelled`, `status` 409, งานของโมเดลหลักและโมเดลสำรองเป็น `aborted`
  - **ยกเลิกก่อนคลิปถึง AI:** กด "ยกเลิก" ภายใน 1 วินาทีขณะปุ่มขึ้น "กำลังส่งคลิปให้ AI" แล้วยืนยันทันที ได้ข้อความ "ใช้ไป 1 เครดิต" ยอด 335 → **334**; log: `AI caption cancel trace {"tier":"standard","started":false,"chargedCredits":1}` และไม่มี `AI caption trace` ของรอบนี้ (คำขอสร้างแคปชั่นไม่ถูกส่ง)
  - **กดปุ่มปิดหน้าสร้างโพสต์ระหว่าง AI ทำงาน:** ขึ้นแผ่นคำเตือนเดียวกัน เลือก "รอ AI ต่อ" แล้วยังอยู่หน้าเดิมและงานเดินต่อ ยอดคง 334 รอบนี้โมเดลหลักตอบ 503 และแอปปิดคำขอเมื่อครบ 30 วินาที (`AI caption trace` `outcome` `client_closed`) ขึ้น "AI ยังไม่ว่างตอนนี้ ข้อความเดิมยังอยู่ ลองใหม่อีกครั้ง ไม่เสียเครดิต" ยอดยังเป็น **334** ตามเดิม
  - ออกจากหน้าสร้างโพสต์ด้วย "ออกโดยไม่บันทึก" ไม่มีฉบับร่างเพิ่ม
- **ภาพหลักฐาน:** 6 ภาพในเครื่องของเจ้าของที่ `D:\PostDeeMobile\artifacts\caption-cancel-charge-2026-11-16\` (ไม่ได้ commit)
- **ยังไม่ได้ตรวจ:** กดยืนยันจากคำเตือนที่เปิดด้วยปุ่มปิดแล้วออกจากหน้าจริง; เปลี่ยนคลิป เปิดฉบับร่าง หรือลบฉบับร่างที่เปิดอยู่ระหว่าง AI ทำงาน; โหมดฉลาดพิเศษ (2 เครดิต); ภาษาอังกฤษ เวียดนาม และตากาล็อก; กรณีแอปติดต่อเซิร์ฟเวอร์ไม่ได้ตอนยกเลิก; เครื่องจริง (ลองบนอีมูเลเตอร์เท่านั้น); ทั้งหมดนี้ยืนยันด้วยเทสต์อัตโนมัติเท่านั้น
- **สถานะที่ทิ้งไว้:** บัญชีทดสอบบน Pixel_8 เป็น Starter จาก Test Store และใช้เครดิต AI ไป 2 เครดิตจากการลอง; แอปอยู่หน้าหลัก; APK ตัวถัดไปต้องใช้เลขรุ่นมากกว่า 8193 และต้องมี `main` `d087a1ab` ไม่เช่นนั้นคำเตือนจะหายจากเครื่อง; ไม่แตะ Production ไม่แก้ environment variable

## Deploy main `3eaa090e` (ปลดล็อกรูปหน้าร้านเมื่อการเผยแพร่ถูกปฏิเสธ, PR #215) — 16 พฤศจิกายน 2026

- **ที่มา:** Codex ตรวจ `main` `d99b6256` แล้วรายงาน 2 จุด เจ้าของให้ Claude ตรวจซ้ำ: จุดรูปหน้าร้านติดล็อกถูกต้องและยังไม่ได้แก้ ส่วนจุดสถานะส่งโพสต์หลังย้ายบัญชีแก้ไปแล้วใน PR #213 (`f1662d0e`) ก่อนหน้านี้ จากนั้นเจ้าของสั่ง "แก้เลย"
- **ปัญหา:** `POST /link-in-bio/publish` ใส่ reference ชั่วคราว `publication_<uuid>` ให้รูปทุกรูปที่หน้าใช้ และเดิมลบออกเฉพาะตอนเผยแพร่สำเร็จ การเผยแพร่ที่ล้มเหลวทุกครั้งจึงทิ้ง reference ค้างไว้ รวมถึงกรณีถูกปฏิเสธชัดเจนอย่าง `409 LINK_IN_BIO_SLUG_TAKEN` รูปหนึ่งรับได้ 32 reference พอเต็มจะเผยแพร่ด้วยรูปนั้นไม่ได้ (`400 LINK_IN_BIO_IMAGE_INVALID`) แม้ชื่อไม่ซ้ำแล้ว และรูปที่มี reference ค้างจะไม่ถูกลบตามรอบ จึงกินโควตา 20 รูปของเจ้าของ
- **สิ่งที่เปลี่ยน:**
  - ถูกปฏิเสธชัดเจน (4xx จาก store ซึ่งไม่มีการเขียนข้อมูล) → ลบ reference ของคำขอนั้นทันที
  - ล้มเหลวแบบอื่น (อาจไม่รู้ผล) → คง reference ไว้ตามเดิม
  - เผยแพร่สำเร็จ → ล้าง reference `publication_<uuid>` ที่ค้างของเจ้าของทั้งหมด ภายใน owner image lock
  - รูปที่ reference เต็ม 32 แล้ว → ล้าง reference ค้างของรูปนั้นเมื่อมีการเผยแพร่ที่ใช้รูปนั้นครั้งถัดไป จึงกลับมาเผยแพร่ได้
- **Source/CI:** main `3eaa090eccce6cff709964f269c297b24690efd2` (merge PR #215 head `4574a9b0`); CI ของ PR ผ่านใน [CI 43800489430](https://github.com/NOI56/PostDeeMobile/actions/runs/43800489430) (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้); ก่อน merge เทียบ `git ls-remote` กับฐานที่ทดสอบ (`91cf2024`) ในคำสั่งเดียวกัน หลัง merge parent แรกคือ `91cf2024` และไฟล์ทั้งหมดเท่ากับ `4574a9b0`; เทสต์ API ทั้งชุดบนเครื่อง (Node 24.11) ที่ `4574a9b0` รัน 2 รอบ: รอบแรกมี 1 เทสต์ไม่ผ่าน (ไม่ได้เก็บชื่อไว้) รอบสองผ่าน 4,797 ข้าม 97 ไม่ผ่าน 0
- **Deploy:** [`dep-dbt7sjlg1s2s7391bdk0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbt7sjlg1s2s7391bdk0) Live 10:55:08 น. / 03:55:08 UTC (ก่อนหน้าคือ `dep-dbt0usui0phs73ecnt3g` ที่ `f1662d0e`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable; log ตอนเริ่มทำงานขึ้น "found 0 vulnerabilities"; รอบนี้พาโค้ด API ของ PR #204 จาก session อื่นขึ้น Staging ด้วย (รายการหน้าร้านในหน้าแอดมิน และลิงก์รายงานบนหน้าร้าน) เพราะอยู่บน `main` ก่อนแล้วและถูกทดสอบรวมอยู่ใน CI ของ PR #215
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` และ `GET /link-in-bio` ได้ 401, ไม่มี log error ถึง 03:55:58 UTC
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ ไม่มี migration; แอปที่ติดตั้งอยู่ใช้ได้ต่อ; ร้านที่รูปติดล็อกไปแล้วจะกลับมาเผยแพร่ได้เองเมื่อกดเผยแพร่ครั้งถัดไป
- **ยังไม่ได้ทำ:** แอปยังรู้ว่าชื่อซ้ำก็ต่อเมื่อกดเผยแพร่; ยังไม่ได้จำลองให้ล็อกเต็มบน Staging (ยืนยันด้วยเทสต์ที่ใช้ store ในหน่วยความจำ); ไม่ได้ทดสอบบนมือถือ (ไม่มีการแก้แอป); ไม่แตะ Production

## Deploy main `f1662d0e` (กู้คืนอัปโหลดที่รวมไฟล์ล้มเหลว และส่งโพสต์ตามรายการช่องทางล่าสุด, PR #213) — 16 พฤศจิกายน 2026

- **ที่มา:** Codex ตรวจ `main` `79aeac38` แล้วพบ 2 จุดที่อาจเกิดบั๊ก เจ้าของให้ Claude ตรวจซ้ำ (ยืนยันจากโค้ดว่าถูกทั้งสองจุด) แล้วสั่ง "แก้เลย" ทั้งสองจุดเป็นเรื่องความเสถียร ไม่ใช่ข้อมูลรั่วหรือโพสต์ผิดบัญชี
- **จุดที่ 1 อัปโหลด:** เดิมถ้าที่เก็บไฟล์รวมชิ้นส่วนไม่สำเร็จ งานจะค้างสถานะ `COMPLETING` ถาวร สั่งรวมซ้ำหรือยกเลิกไม่ได้ และตัวเก็บกวาดไม่จัดการ ตอนนี้:
  - ที่เก็บไฟล์ปฏิเสธชัดเจนและยังไม่มีไฟล์ → งานกลับเป็น `UPLOADING` และตอบ `409 UPLOAD_COMPLETION_FAILED` สั่งรวมใหม่หรือยกเลิกได้
  - เรียกแล้วล้มเหลวแต่ไฟล์มีอยู่ครบขนาด → ถือว่าสำเร็จ
  - ไม่รู้ผลและยังไม่มีไฟล์ → คง `COMPLETING` 2 นาทีตามเดิม เลยแล้วจึงเปิดให้สั่งรวมใหม่หรือยกเลิกได้ และตัวเก็บกวาดจัดการให้
  - การรวมไฟล์ที่ยังวิ่งอยู่ในโปรเซสเดียวกันจะไม่ถูกเปิดใหม่ ไม่ว่าจะนานแค่ไหน
- **จุดที่ 2 ส่งโพสต์:** หลัง claim โพสต์ ตัวส่งอ่านรายการช่องทางและบัญชีปลายทางจากโพสต์ที่บันทึกไว้ (เดิมอ่านแค่แคปชันกับการตั้งค่า) ช่องทางที่ถูกตัดออกหลังบัญชีถูกย้ายจึงไม่ถูกส่งและไม่ถูกนับว่าล้มเหลว
- **Source/CI:** main `f1662d0ed3afdd353b40797b0258df0e1dc3cb59` (merge PR #213 head `8d3ffc92`); CI ของ PR ผ่านใน [CI 43755204944](https://github.com/NOI56/PostDeeMobile/actions/runs/43755204944) (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้); ก่อน merge เทียบ `git ls-remote` กับฐานที่ทดสอบ (`ce4ae5d7`) ในคำสั่งเดียวกัน หลัง merge parent แรกคือ `ce4ae5d7` และไฟล์ทั้งหมดเท่ากับ `8d3ffc92`; เทสต์ API ทั้งชุดบนเครื่อง (Node 24.11) ที่ `8d3ffc92` ผ่าน 4,780 ข้าม 97 ไม่ผ่าน 0
- **Deploy:** [`dep-dbt0usui0phs73ecnt3g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbt0usui0phs73ecnt3g) Live 03:02:20 น. / 20:02:20 (15 พ.ย.) UTC (ก่อนหน้าคือ `dep-dbt0a0ui0phs73eavbsg` ที่ `5363ee8c` ของ PR #206 จาก session อื่น; ตอนบันทึก `main` คือ `461b823d` จาก PR #204 ซึ่งยังไม่ได้ deploy ในรอบนี้); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` ได้ 401, log ตอนเริ่มทำงานขึ้น "found 0 vulnerabilities", ไม่มี log error หรือคำเตือนของตัวเก็บกวาดอัปโหลด ถึง 03:29 (16 พ.ย.) UTC
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ ไม่มี migration; มีรหัสข้อผิดพลาดใหม่ 1 ตัวคือ `409 UPLOAD_COMPLETION_FAILED`; แอปที่ติดตั้งอยู่เมื่อเจอรหัสนี้จะสั่งยกเลิกงาน (ซึ่งตอนนี้ทำได้) แล้วแจ้งว่าล้มเหลวเหมือนเดิม
- **ยังไม่ได้ทำ:** แอปยังอัปโหลดใหม่ทั้งไฟล์หลังการรวมล้มเหลว ไม่ได้สั่งรวมซ้ำบนงานเดิม (ต้องแก้แอป); ยังไม่ได้จำลองกับที่เก็บไฟล์จริงหรือการย้ายบัญชีจริง (ยืนยันด้วยเทสต์ที่ใช้ตัวจำลอง); รายการงานในคิวอาจยังแสดงช่องทางที่ถูกตัด; ไม่ได้ทดสอบบนมือถือ (ไม่มีการแก้แอป); ไม่แตะ Production

## ติดตั้ง APK 12192 (main `5363ee8c`: ภาพขยับช่วงรอ AI เขียนแคปชั่น หน้าแนะนำการใช้งาน และการ์ดหน้าหลัก, PR #206) — 16 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอให้ไล่ดูว่าจุดไหนของแอปควรมีภาพขยับ ดูตัวอย่าง 3 จุดแล้วเลือก "แบบ A แล้วกับเล่นครั้งเดียว" จึงทำ PR #206 จากนั้นเจ้าของตอบ "Merge เลย" และ "ติดตั้งเลย"
- **Source/CI:** main **`5363ee8c`** (merge ของ PR #206, head `75fc2f04`) ตอน merge job "Flutter Mobile" ของ PR ยังรันอยู่ จึงยังไม่เห็นผล CI หลักฐานในเครื่อง: `flutter analyze` ผ่าน และ `flutter test` ทั้งชุดบน `75fc2f04` ผ่าน 7,104 ข้าม 17 ไม่ผ่าน 0; `apps/mobile` บน main เท่ากับ head นั้นทุกไฟล์
- **ก่อนติดตั้ง:** เครื่องรัน APK **12191** (SHA-256 `dc65bb8d…`) ตรงกับบันทึกล่าสุด ไม่มีใครแตะเครื่องราว 54 นาที ไม่มีงาน `run-as` หรือ build อื่นค้าง; session Claude อื่น 5 ตัว (4 idle, 1 busy กับงาน `postdee.link` ฝั่ง API) ส่งข้อความแจ้ง session ที่ busy ก่อนติดตั้งแล้ว ไม่มีคำตอบคัดค้าน
- **Source:** build ใน worktree `E:\PostDeeBuild\apk-12192` (detached ที่ `5363ee8c`); fetch ซ้ำก่อนติดตั้ง main ขยับเป็น `79aeac38` ด้วยไฟล์เอกสารเท่านั้น (`docs/GO_LIVE.md`, `docs/RENDER_ENVIRONMENT_KEYS.md`, `docs/STAGING.md`) ส่วน `apps/mobile` เท่ากันทุกไฟล์
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12192** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8192`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,551,265 bytes, SHA-256 **`d09ef14ab17477eab852c30413a7e3f598d6a2db3f0200f2038e6295a9af8b37`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังเปิดแอป
  - `Invoke-PostDeeAndroidApkUpdate`: 12191 → 12192 (19:23 UTC วันที่ 15), UID **10197**, internal volume เดิม
- **รักษาข้อมูล:** `files/` 2,265,376 KB, `app_flutter/` 109,012 KB, 149 ไฟล์, JSON 85, `manifest.json` ของร่าง 45 ไฟล์ (md5 รวม `85d7cddd…`) เท่ากันทั้งก่อนติดตั้ง หลังติดตั้ง และหลังเปิดแอปครั้งแรก; `/data` ว่าง 1.7 GB
- **ตรวจบนเครื่อง:** การเปิดแอปครั้งแรกหลังติดตั้งช้า (คำสั่งเปิดครั้งแรกไม่ขึ้น ครั้งที่สองค้างที่ splash ราว 30 วินาที, load average ของ emulator ราว 10) จากนั้นเข้าหน้าหลัก: ล็อกอินอยู่ มีแถบ STAGING แพ็กเกจ Pro เหลือ 795 เครดิตโพสต์ เชื่อมแล้ว 3/4 ช่องทาง และรายการโพสต์ล่าสุดโหลดได้
- **ตรวจภาพช่วงรอ AI บนเครื่อง (เพิ่มภายหลังในวันเดียวกัน ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เจ้าของตอบ "กดให้เลย" จึงกด "สร้างโพสต์ใหม่" → เลือกคลิปทดสอบ 8 วินาทีที่มีอยู่ในเครื่อง (`postdee-staging-test-2026-11-14.mp4`) → ขั้น "แคปชั่น" ช่องแคปชั่นว่าง เหลือ 407 เครดิต AI → กด "สร้างแคปชั่น · 1 เครดิต"
  - แอปขึ้นกล่องขอความยินยอม "ให้ AI ช่วยเขียนแคปชั่น" (ถามครั้งเดียวต่อบัญชี) จึงหยุดและถามเจ้าของก่อน เจ้าของตอบ "กดยอมรับแทนได้" แล้วจึงกด "ยอมรับและเขียนแคปชั่น" บัญชีบนเครื่องนี้จึงให้ความยินยอมแล้ว
  - อัดหน้าจอ 30 วินาที: ช่วงเตรียมคลิปราว 18 วินาที ปุ่มเป็นพื้นเขียวอ่อนตัวหนังสือเขียวเข้ม ("กำลังเตรียมคลิปให้ AI" แล้ว "กำลังส่งคลิปให้ AI") ป้าย "แคปชั่นหลัก" ลอยขึ้นขอบบน คลิปเล็กอยู่ต้นบรรทัดแรกในช่องและแถบเล่นวิ่งวน แถวสถานะแสดงไอคอนนิ่งกับปุ่ม "ยกเลิก"; ช่วง "AI กำลังเขียนแคปชั่น" ราว 8 วินาที เส้นข้อความ 4 บรรทัดถูกเขียนทีละบรรทัดพร้อมขีดนำ แล้วมีแสงวิ่งผ่านและเริ่มเขียนรอบใหม่ ช่องแคปชั่นไม่เปลี่ยนขนาด
  - AI ตอบก่อนกดยกเลิกทัน จึงใช้เครดิต AI ไป 1 เครดิต (407 → 406); แผ่น "เลือกแคปชั่นที่ชอบ" เปิดตามเดิม ปิดโดยไม่เลือก แล้วออกด้วย "ออกโดยไม่บันทึก" ข้อมูลในเครื่องเท่าเดิม (45 manifest, md5 `85d7cddd…`, 149 ไฟล์) และ SHA-256 ของ APK บนเครื่องยังตรง
  - ยังไม่ได้ตรวจ: โหมดมืด ตัวหนังสือขนาดใหญ่ การรอนานกว่า 30 วินาที และมือถือจริง
- **ยังไม่ได้เห็นบนเครื่อง (อีก 2 จุด):**
  - การ์ดหน้าหลักแบบไม่มีร่างไม่ขึ้น เพราะบัญชีบนเครื่องมีร่างค้าง จึงเห็นการ์ด "ทำโพสต์ต่อ" แทน
  - หน้าแนะนำการใช้งานขึ้นเฉพาะการเข้าใช้ครั้งแรก เครื่องนี้ผ่านไปแล้ว (ต้องล้างข้อมูลแอปจึงจะเห็น ซึ่งไม่ได้ทำ)
  - หลักฐานที่มีแทน: ภาพ render จากโค้ดจริง 30 ภาพ (โหมดสว่าง โหมดมืด จอ 320 px และตัวหนังสือ 1.3 เท่า) ในเครื่องเจ้าของที่ `artifacts/motion-graphics-2026-11-16` (ไม่อยู่ใน repo)
- **API/Production:** งานนี้แก้แต่แอป ไม่มีการ deploy และไม่มี environment variable ถูกแก้; ไม่ได้แตะ Production
- **ส่งต่อเครื่อง:** เครื่องว่าง ไม่มีงานรอคิว; build ถัดไปต้องใช้เลขมากกว่า 8192

## เปิดลิงก์ร้านแบบสั้น `postdee.link` บน Staging (`PUBLIC_STORE_LINK_BASE_URL`) — 16 พฤศจิกายน 2026

- **ที่มา:** ผูกโดเมนเสร็จแล้ว (ดูหัวข้อถัดไป) เจ้าของตอบ "Set it on Staging"
- **ค่าที่ตั้ง:** `PUBLIC_STORE_LINK_BASE_URL=https://postdee.link` บน `postdee-api-staging` เพิ่มเป็น key ใหม่ ไม่ได้แตะ key อื่น
- **Deploy:** การตั้งค่าทำให้ Render deploy อัตโนมัติ เป็น [`dep-dbt0a0ui0phs73eavbsg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbt0a0ui0phs73eavbsg)
  - Live 02:17:44 น. (16 พ.ย.) / 19:17:44 (15 พ.ย.) UTC
  - ก่อนหน้าคือ `dep-dbt04jmc6qcc73abkvsg` ที่ `9d766018`
  - Render เลือก build จาก main ล่าสุด `5363ee8c` (PR #206 งานภาพเคลื่อนไหวในแอป) แต่ `git diff --name-only 9d766018 5363ee8c -- apps/api render.staging.yaml` ว่าง โค้ดเซิร์ฟเวอร์จึงเหมือนเดิมทุกไฟล์ และ `9d766018` มีหลักฐาน CI ใน [CI 43749995644](https://github.com/NOI56/PostDeeMobile/actions/runs/43749995644)
  - "36 migrations found", "No pending migrations to apply."
  - เซิร์ฟเวอร์ขึ้นได้ปกติ แปลว่าค่านี้ผ่านการตรวจตอนเริ่มทำงาน
- **ตรวจ (19:17:59 UTC):**
  - บน `postdee.link`:
    - `/health` 200
    - `/no-such-shop-check` และ `/p/no-such-shop-check` 404 "Store page not found"
    - `/link-in-bio`, `/posts`, `/admin` ตอบ 404 หน้าร้านไม่พบ ตามที่ออกแบบ: path ชั้นเดียวบนโดเมนนี้ถือเป็นชื่อร้าน และทุกเส้นทาง API ไม่เปิดบนโดเมนนี้
    - `/` 404 ว่าง
  - บน `postdee-api-staging.onrender.com` (เหมือนเดิม):
    - `/health` 200 และ `/ready` 200 (database และ queue `ok`)
    - `/posts` และ `/link-in-bio` 401
    - `/no-such-shop-check` 404 ของ Express
  - `Proxy chain shape` ได้ `resolved` 2 เท่ากับตำแหน่งของ `cf-connecting-ip`
  - ไม่มี log error ถึง 19:18:20 UTC
- **ยังไม่ได้ตรวจ:**
  - หน้าร้านที่เผยแพร่จริงบน `https://postdee.link/<slug>` (รูป ฟอนต์ ลวดลาย): ไม่รู้ชื่อร้านที่เผยแพร่อยู่ และฐานข้อมูล Staging ไม่รับการเชื่อมต่อจากภายนอก จึงไม่ได้เปิดดู
  - คำตอบ `publicUrl` ของ `/link-in-bio` ที่ล็อกอินแล้ว: ต้องใช้บัญชีจริง
- **ผลกับแอป:**
  - แอปที่ติดตั้งอยู่ (APK 12191 ลงไปไม่มี PR #200) ยังแสดงลิงก์ `onrender.com/p/...` และใช้ได้ต่อ
  - APK ที่ build จาก `483c7723` ขึ้นไป (เช่น 12192 จาก `5363ee8c` ที่ session งานภาพเคลื่อนไหวกำลังจะลง Pixel_8) จะแสดง `postdee.link/<ชื่อร้าน>`
- **ไม่แตะ Production**

## ผูกโดเมน `postdee.link` กับ Staging (ยังไม่เปิดลิงก์ร้านแบบสั้น) — 16 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy PR #200 เจ้าของตอบ "Yes, attach to Staging" (ผูก `postdee.link` กับ Staging และตั้ง DNS) ทำผ่าน Chrome ของเจ้าของตามที่เจ้าของเลือก เพราะ browser ในแอป Claude ไม่ได้ล็อกอิน Render
- **Render (`postdee-api-staging`):** เพิ่ม custom domain `postdee.link`; Render เพิ่ม `www.postdee.link` ให้เอง (redirect ไป `postdee.link`)
  - ผลตอน 19:12 UTC (15 พ.ย.): `postdee.link` Verified + Certificate Issued; `www.postdee.link` Verified และใบรับรองยัง Pending
  - Render Subdomain ยังเปิดอยู่ จึงยังเรียก `postdee-api-staging.onrender.com` ได้เหมือนเดิม
- **Cloudflare DNS (`postdee.link`):**
  - เพิ่ม CNAME `@` และ CNAME `www` ทั้งคู่ชี้ไป `postdee-api-staging.onrender.com` แบบ DNS only (ไม่ proxy) TTL Auto
  - ไม่มีระเบียน AAAA และระเบียนอีเมลเดิม (MX 3 รายการ, SPF, DKIM) ยังอยู่ครบ รวมเป็น 7 ระเบียน
  - ไม่ได้แก้โหมด SSL/TLS ของโซน เพราะระเบียนไม่ได้ผ่าน proxy จึงไม่มีผล
- **ตรวจ (19:12:26 UTC):**
  - `https://postdee.link/health` 200 และ `/ready` 200 (database และ queue `ok`) ใบรับรองผ่านการตรวจ
  - `https://postdee.link/p/no-such-shop-check` 404 "Store page not found"
  - `https://www.postdee.link/health` ตอบ 301 ไป `https://postdee.link/health`
  - `postdee-api-staging.onrender.com/health` ยัง 200
  - DNS สาธารณะ (1.1.1.1) ตอบ `postdee.link` เป็นที่อยู่ของ Render
- **สถานะ:** ยังไม่ได้ตั้ง `PUBLIC_STORE_LINK_BASE_URL` แอปจึงยังแสดงลิงก์ `onrender.com/p/...` และระหว่างนี้ `postdee.link` ตอบทุกเส้นทางของ API เหมือนโดเมน API ตามที่ `docs/GO_LIVE.md` ระบุไว้; ไม่มีการ deploy ใหม่; ไม่แตะ Production
- **ขั้นต่อไป (ต้องให้เจ้าของอนุมัติ):**
  - ตั้ง `PUBLIC_STORE_LINK_BASE_URL=https://postdee.link` บน Staging
  - สร้าง APK ที่มีการตรวจโดเมนใหม่
  - ก่อนเปิดตัว ย้ายโดเมนไป Production

## Deploy main `9d766018` (อัปเดต package ของ API ที่มีช่องโหว่ที่รู้จัก, PR #205) — 16 พฤศจิกายน 2026

- **ที่มา:** ข้อ 5 จากการตรวจบั๊กและช่องโหว่ เจ้าของสั่ง "เริ่มเลย" `npm audit --omit=dev` รายงาน 8 package ใต้ 3 ประกาศ ไม่มีระดับสูง: `fast-xml-parser` (ต่ำ, มากับ AWS SDK) และ `glob` / `minimatch` (ปานกลาง, มากับ `@sentry/node` และ Firestore client เสริมของ Firebase Admin)
- **สิ่งที่เปลี่ยน:** `npm audit fix` แบบไม่บังคับ ขยับ `fast-xml-parser` 5.7.3 → 5.12.1 และ `@aws-sdk/xml-builder` 3.972.27 → 3.972.43; ขยับรุ่นที่ตรึงของ `@sentry/node` จาก `11.8.0` เป็น `11.12.0`; แก้เฉพาะ `package.json` (1 บรรทัด), `package-lock.json` (25 รุ่น) และไฟล์ประวัติ ไม่มีการแก้ซอร์สโค้ด
- **ผล audit:** คำสั่งที่ CI ใช้ (`npm audit --omit=dev --omit=optional` ซึ่งตรงกับชุดที่รันจริง) จาก 6 รายการ (ต่ำ 2 ปานกลาง 4) เหลือ 0; ชุดเต็มที่รวม package เสริมจาก 8 เหลือ 4 ปานกลาง (`glob`, `minimatch`, `rimraf`, `google-gax` ใน Firestore client เสริมซึ่งถูกตัดออกก่อน API เริ่มทำงาน และ npm ไม่มีรุ่นแก้ในช่วงที่รับได้)
- **Source/CI:** main `9d766018a0c92f748f1e0e1c601b6b1f1846f3ac` (merge PR #205 head `e29ba4c1`); CI ของ PR ผ่านใน [CI 43749995644](https://github.com/NOI56/PostDeeMobile/actions/runs/43749995644) (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้); ระหว่างรอ CI รอบแรก (`84282249`, ผ่าน) PR #200 ของ session อื่นเข้า `main` เป็น `483c7723` จึงนำ `main` เข้ามารวมเป็น `e29ba4c1` แล้วให้ CI รันใหม่ก่อน merge; `main` ตอน merge คือ `7f2b2038` ซึ่งเพิ่มจาก `483c7723` แค่บันทึกใน `docs/STAGING.md` (PR #207); หลัง merge ไฟล์ทั้งหมดเท่ากับ `e29ba4c1` ยกเว้น `docs/STAGING.md`; เทสต์ API ทั้งชุดบนเครื่อง (Node 24.11) ที่ `e29ba4c1` ผ่าน 4,748 ข้าม 97 ไม่ผ่าน 0 รวมเทสต์ที่เปิด SDK จริงแล้วตรวจว่าไม่มีข้อมูลส่วนตัวหลุดออกไป
- **Deploy:** [`dep-dbt04jmc6qcc73abkvsg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbt04jmc6qcc73abkvsg) Live 02:06:15 น. / 19:06:15 (15 พ.ย.) UTC (ก่อนหน้าคือ `dep-dbt02p3bc2fs73co0e90` ที่ `483c7723` ของ PR #200); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` ได้ 401, log ตอนเริ่มทำงานขึ้น "audited 253 packages" และ "found 0 vulnerabilities" (deploy `dep-dbsudvff3r2c73bdok0g` ของ PR #198 ขึ้น "audited 260 packages" และ "6 vulnerabilities (2 low, 4 moderate)"), ไม่มี log error ถึง 19:06:49 UTC
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ ไม่มี migration; แอปที่ติดตั้งอยู่ใช้ได้ต่อ; `sentry_flutter` ฝั่งแอปไม่เปลี่ยน
- **ยังไม่ได้ทำ:** ยังไม่ได้ยืนยันว่ารายงานข้อผิดพลาดจาก SDK รุ่นใหม่ไปถึง Sentry จริง (ไม่ได้สร้างข้อผิดพลาดทดสอบ); 4 รายการระดับปานกลางใน package เสริมยังอยู่; ไม่ได้ทดสอบบนมือถือ (ไม่มีการแก้แอป); ไม่แตะ Production

## Deploy main `483c7723` (ลิงก์ร้านแบบสั้น postdee.link ยังปิดอยู่, PR #200) — 16 พฤศจิกายน 2026

- **ที่มา:** เจ้าของซื้อโดเมน `postdee.link` ไว้ใช้เป็นลิงก์ร้านสั้นๆ สำหรับวางใน bio และเลือกแบบสั้น `https://postdee.link/mina-shop` ("แบบสั้น /mina-shop") หลัง merge เจ้าของสั่ง "Deploy to Staging"
- **สิ่งที่เปลี่ยน:** มีค่าตั้ง `PUBLIC_STORE_LINK_BASE_URL` แบบไม่บังคับ เมื่อตั้งค่าแล้ว:
  - คำตอบของ `/link-in-bio` จะมี `publicUrl` (`<origin>/<slug>`) เพิ่มมา ส่วน `publicPath` ยังเป็น `/p/<slug>` เหมือนเดิม เพื่อให้แอปที่ติดตั้งอยู่ใช้ต่อได้
  - โดเมนนั้นเปิดได้เฉพาะหน้าร้าน (`/<slug>`) รูปและฟอนต์ของหน้าร้าน และ `/health` ส่วนเส้นทางอื่นตอบ 404
  - ชื่อร้าน `health` ถูกสงวนไว้
  - ถ้าไม่ตั้งค่านี้ ทุกอย่างทำงานเหมือนเดิม และรอบนี้ไม่ได้ตั้ง
- **Source/CI:** main `483c7723ef67997c529118a17c253c43972aadc6` (merge PR #200 head `0826d9a2`)
  - CI ของ PR ผ่านทั้ง Backend API และ Flutter Mobile ใน [CI 43745027243](https://github.com/NOI56/PostDeeMobile/actions/runs/43745027243)
  - `git diff --name-only 0826d9a2 483c7723` มีแค่ `docs/RENDER_ENVIRONMENT_KEYS.md` (เอกสารล้วน)
  - ก่อนกด deploy ตรวจ `git ls-remote` แล้ว main เป็น `483c7723`
- **Deploy:** [`dep-dbt02p3bc2fs73co0e90`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbt02p3bc2fs73co0e90) Live 02:02:09 น. (16 พ.ย.) / 19:02:09 (15 พ.ย.) UTC (ก่อนหน้าคือ `dep-dbsuob3l550s739i2vng` ที่ `b164a65f`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` และ `GET /link-in-bio` ได้ 401, `GET /p/no-such-shop-check` ได้ 404 "Store page not found", `GET /my-shop` บนโดเมน API ได้ 404 (ผลทุกข้อเหมือนกับที่วัดก่อน deploy ตอน 19:01:24 UTC เพราะยังไม่ได้ตั้งค่า); `Proxy chain shape` หลังขึ้นใหม่ได้ `resolved` 2 เท่ากับตำแหน่งของ `cf-connecting-ip`; ไม่มี log ระดับ error หรือ warn ถึง 19:02:25 UTC
- **ความเข้ากันได้:** เมื่อไม่ตั้ง `PUBLIC_STORE_LINK_BASE_URL` เส้นทาง รูปแบบคำขอ และคำตอบเหมือนเดิมทุกอย่าง แอปที่ติดตั้งอยู่ยังแสดงลิงก์ `onrender.com/p/...` และใช้ได้ต่อ
- **ยังไม่ได้ทำ (ต้องให้เจ้าของอนุมัติก่อนทุกข้อ):**
  - ผูกโดเมน `postdee.link` กับ service นี้บน Render
  - เพิ่ม CNAME `@` และ `www` ใน Cloudflare (DNS only, ไม่มี AAAA, SSL Full)
  - ตั้ง `PUBLIC_STORE_LINK_BASE_URL=https://postdee.link`
  - ไม่ได้สร้าง APK ที่มีการตรวจโดเมนใหม่
  - ไม่แตะ Production

## Deploy main `b164a65f` (คืนเงินแล้วตัดสิทธิ์ Starter/Pro ทันที, PR #201) — 16 พฤศจิกายน 2026

- **ที่มา:** ข้อ 2 จากการตรวจบั๊กและช่องโหว่ เจ้าของสั่ง "แก้ต่อเลย" RevenueCat แจ้งการคืนเงินค่าสมาชิกเป็นเหตุการณ์ `CANCELLATION` (ชนิดเดียวกับการปิดต่ออายุ) และเอกสารของเขาไม่ได้บอกว่าจะมี `EXPIRATION` ตามมา webhook เดิมมองข้าม `CANCELLATION` ของ Starter/Pro ลูกค้าที่ได้เงินคืนจึงใช้แพ็กเกจต่อได้จนหมดรอบที่บันทึกไว้ (นานสุดราว 1 ปีสำหรับรายปี) ส่วน Business ตรวจจากสถานะสมาชิกจริงอยู่แล้ว
- **สิ่งที่เปลี่ยน:** `CANCELLATION`, `REFUND` และ `REFUND_REVERSED` ของ Starter/Pro ตัดสินจาก subscriber snapshot ล่าสุดเท่านั้น: ไม่เหลือสิทธิ์ → เป็น Basic ทันที, ยังมีสิทธิ์ (ปิดต่ออายุธรรมดา) → ใช้ต่อจนหมดรอบ, คืนเงินถูกยกเลิก → คืนแพ็กเกจ, ถามสถานะไม่สำเร็จ → `502` ให้ RevenueCat ส่งใหม่, ไม่มี `REVENUECAT_REST_API_V1_KEY` หรือไม่มี `id`/`event_timestamp_ms` → ตอบ `202` และไม่เปลี่ยนอะไรเหมือนเดิม
- **Source/CI:** main `b164a65f4cec17726691dafc25676d1a178c9b1b` (merge PR #201 head `ef6dc1c0`); CI ของ PR ผ่านใน [CI 43741129654](https://github.com/NOI56/PostDeeMobile/actions/runs/43741129654) (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้); ก่อน merge เทียบ `git ls-remote` กับฐานที่ทดสอบ (`800c3a5f`) ในคำสั่งเดียวกัน หลัง merge parent แรกคือ `800c3a5f` และไฟล์ทั้งหมดเท่ากับ `ef6dc1c0`; เทสต์ API ทั้งชุดบนเครื่อง (Node 24.11) ที่ `ef6dc1c0` ผ่าน 4,720 ข้าม 97 ไม่ผ่าน 0
- **Deploy:** [`dep-dbsuob3l550s739i2vng`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbsuob3l550s739i2vng) Live 00:32:10 น. / 17:32:10 (15 พ.ย.) UTC (ก่อนหน้าคือ `dep-dbsudvff3r2c73bdok0g` ที่ `0c6f23ee`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` ได้ 401, เรียก webhook โดยไม่มี token ได้ 401 `REVENUECAT_WEBHOOK_UNAUTHORIZED` (เส้นทาง webhook เปิดอยู่และมี token ตั้งไว้), ไม่มี log error ถึง 17:32:36 UTC
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ ไม่มี migration; แอปที่ติดตั้งอยู่ใช้ได้ต่อ
- **ยังไม่ได้ทำ:** ยังไม่ได้ทดสอบคืนเงินจริงผ่านร้านค้าทดสอบ (อยู่ในรายการ `docs/PLAY_STORE_LISTING.md` ข้อ 9); ยังไม่ได้ยืนยันว่า Staging และ Production ตั้ง `REVENUECAT_REST_API_V1_KEY` ไว้จริง (มองไม่เห็นค่า) ถ้าไม่มี ระบบจะทำงานแบบเดิม; ยังไม่เห็นว่า subscriber API ของ RevenueCat รายงานสิทธิ์ที่ถูกคืนเงินอย่างไร; ไม่ได้ทดสอบบนมือถือ (ไม่มีการแก้แอป); ไม่แตะ Production

## Deploy main `0c6f23ee` (เพดานรวมนับตามผู้เรียกจริง: `trust proxy` 1 → 2, PR #198) — 16 พฤศจิกายน 2026

- **ที่มา:** ส่วนที่สองของงานเพดานคำขอ (ส่วนแรกคือ PR #196 ด้านล่าง) ผลวัด `Proxy chain shape` บน Staging ชี้ว่าที่อยู่จริงของผู้เรียกอยู่ลำดับที่ 2 จากขวาเสมอ จึงเปลี่ยน `trust proxy` จาก 1 เป็น 2 เพื่อให้เพดานรวมของทั้ง API, `/auth`, `/ai-edits` และ `/admin/api/*` นับตามผู้เรียกจริง แทนที่จะใช้ร่วมกันตามที่อยู่ของตัวกลาง
- **Source/CI:** main `0c6f23ee49b9a52c27e9d5edc4547f87fa071430` (merge PR #198 head `c0f27e23`); CI ของ PR ผ่านใน [CI 43739022046](https://github.com/NOI56/PostDeeMobile/actions/runs/43739022046) (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้); ก่อน merge เทียบ `git ls-remote` กับฐานที่ทดสอบ (`a90d2cc7`) ในคำสั่งเดียวกัน หลัง merge parent แรกคือ `a90d2cc7` และไฟล์ทั้งหมดเท่ากับ `c0f27e23`; เทสต์ API ทั้งชุดบนเครื่อง (Node 24.11) ที่ `c0f27e23` ผ่าน 4,708 ข้าม 97 ไม่ผ่าน 0
- **Deploy:** [`dep-dbsudvff3r2c73bdok0g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbsudvff3r2c73bdok0g) Live 00:09:38 น. / 17:09:38 (15 พ.ย.) UTC (ก่อนหน้าคือ `dep-dbsu5im7bikc73cggr50` ที่ `1180d525`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` ได้ 401, ไม่มี log error ถึง 17:10:16 UTC
- **ผลหลังแก้:**
  - `Proxy chain shape`: ได้ 2 บรรทัด คือคำขอปกติ (`forwardedEntries` 2) และคำขอที่ใส่ค่าปลอม 2 ค่า (`forwardedEntries` 4) ทั้งคู่ได้ `resolved` 2 เท่ากับตำแหน่งของ `cf-connecting-ip` (ก่อนแก้ `resolved` เป็น 1)
  - ตัวนับเพดานรวม (`RateLimit-Remaining` ของ `GET /support/status` 10 ครั้งติดกันจากเครื่องเดียว): ก่อนแก้ (17:04:50 UTC, 15 พ.ย.) ได้ 299, 299, 298, 299, 298, 297, 297, 296, 296, 295 คือกระจายไปอย่างน้อย 3 ถัง; หลังแก้ได้ 299, 298, 297, 296, 295, 294, 293, 292, 291, 290 (17:10:06 UTC) คือลดทีละหนึ่ง นับในถังเดียว
  - ใส่ `X-Forwarded-For` ปลอม: อีก 5 ครั้งติดกัน แต่ละครั้งใส่ค่าปลอม 2 ค่าที่ไม่ซ้ำกัน ได้ 289, 288, 287, 286, 285 คือยังนับในถังเดิม ค่าปลอมไม่มีผล
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ; เพดานของเส้นทางที่ล็อกอินยังนับต่อบัญชีตามเดิม; แอปที่ติดตั้งอยู่ใช้ได้ต่อ
- **ยังไม่ได้ทำ:** Production ถูกพักไว้และยังไม่ได้วัด (หลัง deploy ครั้งแรกต้องเห็น `resolved` เท่ากับตำแหน่งของ `cf-connecting-ip`); ผู้ใช้ที่ออกอินเทอร์เน็ตผ่านที่อยู่เดียวกันยังใช้เพดานรวมร่วมกัน; ไม่ได้ทดสอบบนมือถือ (ไม่มีการแก้แอป); ไม่ได้สร้าง APK

## Deploy main `1180d525` (เพดานคำขอนับตามบัญชี และ log วัดชั้นตัวกลาง, PR #196) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอให้ตรวจบั๊กและช่องโหว่ของแอป แล้วสั่ง "ดู log ก่อน", "ทดสอบ Staging", "แก้เลย" และ "ทำต่อเลย" การทดสอบบน Staging วันเดียวกันพบว่า `trust proxy = 1` ทำให้ `req.ip` เป็นที่อยู่ของตัวกลาง เพดานคำขอจึงถูกใช้ร่วมกันระหว่างลูกค้า PR #196 เปลี่ยนเพดานของเส้นทางที่ต้องล็อกอินให้นับต่อบัญชี และเพิ่ม log `Rate limit trace` กับ `Proxy chain shape`
- **Source/CI:** main `1180d5259c14dc90fea62e9edcb5a6b4e8ed0790` (merge PR #196 head `22ef8b3c`); CI ของ PR ผ่านใน [CI 43710530760](https://github.com/NOI56/PostDeeMobile/actions/runs/43710530760) (Backend API; Flutter Mobile ข้ามตามที่ออกแบบไว้)
  - ตอนตรวจก่อน merge `main` ยังเป็น `d467a8af` แต่ PR #195 (`1bd0debe`, 23:21:00 น.) และ PR #194 (`259e0c1f`, 23:21:09 น.) ของ session อื่นถูก merge ก่อน PR #196 (23:21:15 น.) ไม่กี่วินาที ผลรวมของสามงานจึงยังไม่เคยผ่าน CI พร้อมกัน
  - สองงานนั้นแก้แต่แอปมือถือและเอกสาร: `apps/api` ของ `1180d525` เท่ากับ `22ef8b3c` ทุกไฟล์ (`git diff --name-only 22ef8b3c 1180d525 -- apps/api` ว่าง)
  - จึงสั่ง `ci.yml` บน `main` เองก่อน deploy: [CI 43735158442](https://github.com/NOI56/PostDeeMobile/actions/runs/43735158442) ผ่านทั้ง Backend API และ Flutter Mobile ที่ `1180d525`; เทสต์ API ทั้งชุดบนเครื่อง (Node 24.11) ที่ `1180d525` ผ่าน 4,706 ข้าม 97 ไม่ผ่าน 0
- **Deploy:** [`dep-dbsu5im7bikc73cggr50`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbsu5im7bikc73cggr50) Live 23:51:42 น. / 16:51:42 UTC (ก่อนหน้าคือ `dep-dbsk92t6e07s73a3vnq0` ที่ `c09afb4d`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable; จาก `c09afb4d` ถึง `1180d525` โค้ดใน `apps/api/src` เปลี่ยนเฉพาะงานนี้
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts`, `GET /social-connections` และ `GET /captions/quota` ได้ 401, ไม่มี log error ถึง 16:53:48 UTC
- **ผลวัดชั้นตัวกลาง (`Proxy chain shape`):** ส่งคำขออ่านอย่างเดียวไป `/ready` 3 แบบ (ปกติ, ใส่ `X-Forwarded-For` ปลอม 1 ค่า, ปลอม 2 ค่า โดยใช้ที่อยู่สำหรับเอกสาร) ได้ 3 บรรทัด
  - `forwardedEntries` เป็น 2, 3 และ 4 ตามลำดับ; `peer` เป็น `private`; `resolved` เป็น 1 ทุกบรรทัด
  - `cf-connecting-ip` และ `true-client-ip` อยู่ลำดับที่ 2 จากขวาทุกบรรทัด ค่าปลอมถูกดันไปลำดับที่ 3 ขึ้นไป
  - สรุป: ที่อยู่จริงของผู้เรียกอยู่ลำดับที่ 2 จากขวาเสมอ ส่วนลำดับที่ 1 ที่ระบบใช้อยู่เป็นของตัวกลาง ค่า `trust proxy` ที่ถูกคือ 2 (รอบนี้ยังไม่ได้แก้)
- **ความเข้ากันได้:** ไม่เปลี่ยนเส้นทาง รูปแบบคำขอหรือคำตอบ และ `429 RATE_LIMITED`; แอปที่ติดตั้งอยู่ใช้ได้ต่อ
- **ยังไม่ได้ทำ:** เพดานรวมของทั้ง API, `/auth`, `/ai-edits` และ `/admin/api/*` ยังนับตามที่อยู่ของตัวกลาง; ยังไม่มีบรรทัด `Rate limit trace` เพราะไม่มีการปฏิเสธในช่วงตรวจ; ไม่ได้ทดสอบบนมือถือ (ไม่มีการแก้แอป); ไม่ได้สร้าง APK; ไม่แตะ Production

## ติดตั้ง APK 12191 (PR #192 ปุ่มยกเลิกตอน AI คิดแคปชั่น บน main `db548805`) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอ "เวลาคิดแคปชั่น เพิ่มระบบยกเลิกให้หน่อย" จึงทำ PR #192 (ปุ่ม "ยกเลิก" ข้างแถวรอ AI; กดแล้วตัดคำขอ เซิร์ฟเวอร์คืนเครดิตเองเมื่อแอปตัดก่อนได้คำตอบ) จากนั้นเจ้าของตอบ "Yes, install it"
- **Source/CI:** PR #192 head **`2d95855c`** (= main `db548805` + `4c072dde`) ยังไม่ merge; CI ของ PR เริ่ม job ได้แล้ว (ไม่ติดเรื่องค่าใช้จ่าย Actions) แต่ยังรันอยู่ตอนติดตั้ง หลักฐานในเครื่อง: `flutter analyze` ผ่าน และ `flutter test` ทั้งชุดบนโค้ดที่รวมแล้วผ่าน 6,994 ข้าม 17 ไม่ผ่าน 0
- **ก่อนติดตั้ง:** เครื่องรัน APK **12190** (SHA-256 `c863b4d8…`) ของ session PR #189 ซึ่งบันทึกไว้ว่าส่งเครื่องต่อแล้วและไม่มีคิว; session Claude อื่นทั้ง 7 อยู่ในสถานะ idle
- **Source:** build ใน worktree `.claude/worktrees/caption-cancel` ที่ `2d95855c` จึงมี PR #186, #188 และ #189 ครบ; fetch ซ้ำก่อนติดตั้ง main ยังเป็น `db548805`
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12191** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8191`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,420,161 bytes, SHA-256 **`dc65bb8da29191c2465941951bfe3afd69c4d72484f9cfca6d1bfaa512612920`** ตรงกับ APK บนเครื่องหลังติดตั้ง
  - `Invoke-PostDeeAndroidApkUpdate`: 12190 → 12191 (10:22 UTC), UID **10197**, internal volume เดิม
- **รักษาข้อมูล:** `files/` 2,265,376 KB, 149 ไฟล์, JSON 85, ไฟล์ JSON ใน `files/publish-drafts` 52 ไฟล์ (md5 รวม `1f470421…`), md5 รวมของ JSON ทั้งหมดนอก `post_thumbnails` (`78917d37…`) และ `shared_prefs` 13 ไฟล์ เท่ากันก่อนและหลังติดตั้ง
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เหลือ 795 เครดิตโพสต์) → การ์ด "ทำโพสต์ต่อ" กด "ทำต่อ" (ร่าง "QA VI-TL 2026-11-14 | Keep this caption unchanged.", คลิป 5 วินาที) → ขั้น "แคปชั่น" (เหลือ 407 เครดิต AI) → กด "สร้างแคปชั่น · 1 เครดิต": ปุ่มใหญ่ขึ้น "กำลังส่งคลิปให้ AI" และแถวรอ "กำลังเตรียมแคปชั่นจากคลิปที่เลือก" มีปุ่ม "ยกเลิก" ทางขวา → กด "ยกเลิก": ปุ่มกลับเป็น "สร้างแคปชั่น · 1 เครดิต" ทันที มีบรรทัดเงียบ "ยกเลิกแล้ว ข้อความเดิมยังอยู่ ไม่เสียเครดิต" แคปชั่นเดิมไม่เปลี่ยน และราว 2 วินาทีต่อมาขึ้น "กำลังโหลดโควตา..." ตามที่ออกแบบ
- **เหตุการณ์:** ระหว่างรอยอดเครดิตโหลดเสร็จ หน้าจอเลื่อนไปขั้น "ช่องทาง" แล้วเปิดตั้งค่า TikTok โดยที่ session นี้ไม่ได้แตะ (session Claude อื่นทั้งหมด idle จึงน่าจะเป็นเจ้าของกำลังลองใช้) จึงหยุดแตะเครื่องทันที ไม่ได้บันทึกร่างหรือส่งโพสต์จากฝั่ง session นี้
- **ยังไม่ได้ตรวจบนเครื่อง:** ยอดเครดิต AI หลังยกเลิก (หน้าจอถูกเปลี่ยนก่อนโหลดเสร็จ), การยกเลิกช่วง "AI กำลังเขียนแคปชั่น" ซึ่งเป็นทางที่เซิร์ฟเวอร์คืนเครดิต (ตรวจด้วยเทสต์ที่ใช้ socket จริงและโค้ด API เดิม), ภาษาอื่น, โหมดมืด และมือถือจริง
- **API/Production:** งานนี้แก้แต่แอป ไม่มีการ deploy และไม่มี environment variable ถูกแก้; ไม่ได้แตะ Production
- **ส่งต่อเครื่อง:** ตอนบันทึก เครื่องอยู่ในมือผู้ใช้ ไม่มีงานอื่นรอคิว

## ติดตั้ง APK 12190 (local build รวม PR #189 ภาพตัวอย่างโพสต์/ร่างในเครื่อง + PR #188 + PR #186 บน main `0679e127`) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของถามว่ามีวิธีไม่ให้ภาพโพสต์โหลดใหม่ตลอดไหม แล้วสั่ง "ทำขั้นที่ 1 เลย" (PR #189: เก็บภาพเล็ก 288x512 ของแต่ละโพสต์/ร่างไว้ในเครื่อง) จากนั้นตอบ "ลงเครื่องได้เลย"
- **Source/CI:** PR #189 head `ca047609` (main `b7639c2f` + งานนี้) ยังไม่ merge; GitHub ไม่เริ่ม job ของ PR นี้ ("recent account payments have failed or your spending limit needs to be increased") จึงไม่มีผล CI หลักฐานในเครื่อง: `flutter analyze` ผ่าน และ `flutter test` ทั้งชุดบนการรวมกับ main `3a76003c` ผ่าน 6,925 ไม่ผ่าน 2 (เทสต์จับเวลา `api_request_deadline_test` กับเคส timeout 5 ms ใน `calendar_legacy_cover_frame_test` ระหว่างที่ session อื่นรันเทสต์ทั้งชุดพร้อมกัน; รันแยก 3 รอบผ่านทุกครั้ง)
- **ก่อนติดตั้ง:** เครื่องรัน APK **12180** (SHA-256 `e64d1421…`, local build `ae47682a` = main `0679e127` + PR #188 + PR #186) ของ session PR #188 ซึ่งส่งเครื่องต่อให้ตามลำดับที่ตกลงกัน
- **Source:** เพื่อไม่ให้ปุ่มยกเลิก (#186) และหน้าดูคลิปแบบใหม่ (#188) หายจากเครื่อง จึง build จาก local commit **`d9d5eb89`** = `ae47682a` + PR #189 `ca047609` (ไม่ push; ขัดกันแค่ `apps/mobile/README.md` เก็บทั้งสองฝั่ง) ใน worktree แบบ detached `E:\PostDeeBuild\post-thumbnail-cache` (ไดรฟ์ D: เต็มตอนเริ่ม build); `flutter analyze` ผ่าน และเทสต์ที่ทับกัน 156 ตัว (ภาพตัวอย่าง, หน้ารายละเอียดโพสต์, ร่างและการส่ง, หน้าดูคลิป, privacy) ผ่าน; fetch ซ้ำก่อนติดตั้ง main ยังเป็น `0679e127`
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12190** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8190`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 150,203,535 bytes, SHA-256 **`c863b4d8a8ed901c2c86ef1a0d5073800805563c6c4739f2855e7b9befd35ac4`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12180 → 12190, UID **10197**, internal volume เดิม
- **รักษาข้อมูล:** `files/` 2,265,328 KB, 146 ไฟล์, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`5d87a969…`) เท่ากันก่อนและหลังติดตั้ง และหลังตรวจ (ไม่นับโฟลเดอร์ใหม่ `files/post_thumbnails/` ที่แอปสร้าง)
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เหลือ 795 เครดิตโพสต์) → "โพสต์ล่าสุด" 3 แถวขึ้นภาพเฟรมวินาทีที่ 1 ("00:00:01.000") และแอปบันทึกภาพ 3 ไฟล์ใน `files/post_thumbnails/<hash บัญชี>/` (โพสต์ 2 ภาพ 6,968 bytes เพราะโพสต์แยกช่องทางใช้คลิปเดียวกัน + ร่าง 1 ภาพ 1,088 bytes) → การ์ด "ทำโพสต์ต่อ" ขึ้นสีเขียวล้วน ซึ่งตรงกับเนื้อคลิปร่างจริง (คลิปทดสอบ 5 วินาที 360x640; ffmpeg บนเครื่อง PC ให้ภาพ 1,088 bytes เท่ากัน) → ปิดแอป (force-stop) แล้วเปิดใหม่: พอรายการโหลดเสร็จ ภาพขึ้นทันที และไม่มีการสร้างภาพใหม่ (ยังเป็น 3 ไฟล์เดิม) → แท็บปฏิทิน วันที่ 14 พ.ย.: 3 แถวขึ้นภาพเดียวกันภายใน 2 วินาที (เฟรมเดียวกับหน้าหลัก) → แตะแถวแรกเข้า "รายละเอียดโพสต์": ภาพตัวอย่างขนาดใหญ่ขึ้นจากภาพที่เก็บไว้ คมพอ และมีปุ่มเล่นซ้อน → กลับหน้าหลัก ไม่ได้บันทึกร่าง ส่งโพสต์ หรือเปลี่ยนค่าใด
- **ยังไม่ได้ตรวจบนเครื่อง:** การทำภาพตอนกดส่งโพสต์ใหม่ (ไม่ได้โพสต์จริง; ตรวจด้วยเทสต์), โพสต์ที่มีหน้าปกที่เลือกเอง (อ่าน JPEG ผ่าน loopback bridge), การลบภาพตอนลบบัญชี, ภาษาอื่น, โหมดมืด และมือถือจริง
- **API/Production:** งานนี้แก้แต่แอป ไม่มีการ deploy และไม่มี environment variable ถูกแก้; ไม่ได้แตะ Production
- **ส่งต่อเครื่อง:** session PR #188 แจ้งว่าไม่ต้องใช้ Pixel_8 ต่อแล้ว ตอนบันทึกนี้ไม่มีงานอื่นรอคิว

## ติดตั้ง APK 12177 (main `b7639c2f`: แถว TikTok ในการ์ดความยาวคลิปสั้นเท่าช่องทางอื่น, PR #187) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของบอกว่าแถว TikTok ในการ์ด "ความยาวคลิปที่แต่ละช่องทางรับได้" ยาวกว่าช่องทางอื่น (4 บรรทัด เทียบกับ 2) จึงย้ายโหมดส่ง ("ส่งเป็นร่าง"/"โพสต์ตรง") ไปไว้ข้างชื่อ TikTok และแสดงบรรทัด "โพสต์ตรง: …" เฉพาะตอนที่บัญชีโพสต์ตรงได้น้อยกว่าการส่งร่าง หรือตอนตรวจบัญชีไม่สำเร็จ ทำเป็น PR #187 จากนั้นเจ้าของตอบ "Install on Pixel_8"
- **Source/CI:** PR #187 merge เป็น main **`b7639c2f`** ตามคำสั่ง "Merge now" ของเจ้าของ **โดยไม่มีผล CI** เพราะ GitHub ไม่ยอมเริ่ม job ("recent account payments have failed or your spending limit needs to be increased") หลักฐานแทน CI: head `9b1b4dfe` (รวม main `554db791` แล้ว) ผ่าน `flutter analyze` และ `flutter test` ทั้งชุดในเครื่อง 6,940 ผ่าน 0 ไม่ผ่าน; tree ของ `b7639c2f` เท่ากับ `9b1b4dfe`
- **ก่อนติดตั้ง:** เครื่องรัน APK **12176** (SHA-256 `7b7256c5…`, profile x86_64 จาก exact main `554db791` ของ PR #185) ซึ่ง session "ประเทศที่รับได้" ติดตั้งไว้ 08:07 UTC; session นั้นตรวจหน้ายืนยันเบอร์เสร็จและส่งเครื่องต่อให้ ก่อนหน้านั้นเป็น 12175 (debug ของ PR #186 ที่ยังไม่ merge) ซึ่งเจ้าของยอมให้ทับ; ตกลงลำดับกับ session PR #188 แล้ว (งานนี้ก่อน แล้ว PR #188 = 12180, PR #189 = 12190)
- **ดิสก์:** build ครั้งแรกล้มเหลวเพราะไดรฟ์ D: เต็ม (0 MB) เจ้าของอนุมัติให้อีก session ลบโฟลเดอร์ build เก่า 46 โฟลเดอร์ หลังจากนั้น D: ว่างราว 33 GB จึง build ใหม่
- **Source:** build ใน worktree แบบ detached `.worktrees/apk-12177` ที่ exact main **`b7639c2f`** (= `554db791` + PR #187); fetch ซ้ำหลัง build และก่อนติดตั้ง main ยังเป็น commit เดิม
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12177** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8177`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,354,937 bytes, SHA-256 **`b66e5f5f4d92439e26d7a7843ff725cca8265b5da7c841cb43568fa65fc623ae`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12176 → 12177 (08:25 UTC), UID **10197**, internal volume เดิม
- **รักษาข้อมูล:** ไฟล์ใน `files/` 146, JSON 85, draft manifest **45**, md5 รวมของ manifest (`85d7cddd…`) และ `shared_prefs` 13 ไฟล์ เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.7 GB
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เหลือ 795 เครดิตโพสต์) → ปุ่ม "+" → ขั้น "คลิป" ก่อนเลือกคลิป การ์ดขึ้น "TikTok · ส่งเป็นร่าง" / "สูงสุด 600 วินาที" และระหว่างตรวจบัญชีมี "กำลังตรวจบัญชี TikTok..." ชั่วคราว พอตรวจเสร็จแถว TikTok เหลือ 2 บรรทัดเท่าแถวอื่น ไม่มีบรรทัด "โพสต์ตรง" (บัญชีนี้ได้ 600 วินาทีเท่ากัน) → เลือกคลิปทดสอบ 8 วินาที: "คลิปนี้ยาว 8 วินาที · ส่งผ่าน PostDee" และทุกแถวเป็น 2 บรรทัด "สูงสุด 600 วินาที ✓ ผ่านเกณฑ์เวลา" / "3–90 วินาที ✓ …" / "3–900 วินาที ✓ …" / "สูงสุด 180 วินาที ✓ …" → ปิดแล้วเลือก "ออกโดยไม่บันทึก" (ฉบับร่างยังเป็น 13 ไม่ได้ส่งโพสต์ ไม่ใช้เครดิต)
  - ภาพอยู่ที่ `.worktrees/tiktok-length-row/artifacts/tiktok-length-row/` (ภาพจากเครื่อง `device-pixel8-12177.png` และภาพจำลองไทย/อังกฤษ/โหมดมืด)
- **เหตุการณ์:** 08:28 UTC ตัวเลือกรูปของระบบ (Media) ค้างและขึ้น "Media isn't responding" ตอน load ของเครื่องจำลองขึ้นถึงราว 13 เลือก "Wait" แล้วกลับมาใช้ได้ในราว 30 วินาที ไม่ใช่แอป PostDee
- **ยังไม่ได้ตรวจบนเครื่อง:** โหมดโพสต์ตรง, กรณีบัญชีโพสต์ตรงได้น้อยกว่า 600 วินาที (ตรวจด้วยเทสต์และภาพจำลอง), ตัวหนังสือขนาดใหญ่, ภาษาอื่น, โหมดมืด และมือถือจริง
- **API/Production:** งานนี้แก้แต่แอป ไม่มีการ deploy และไม่มี environment variable ถูกแก้; ไม่ได้แตะ Production
- **ส่งต่อเครื่อง:** หลังตรวจส่ง Pixel_8 ต่อให้ session PR #188 แล้ว

## ติดตั้ง APK 12174 (main `7885197f`: ชุดช่องทางสูงสุด 3 ชุด, ป้าย AI ของ Instagram/Facebook, แจ้งกฎ TikTok) — 15 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy PR #179 เจ้าของตอบ "Build and install"
- **ก่อนติดตั้ง:** เครื่องรัน APK 12173 ของงานนี้เอง (SHA-256 `2f2a051c…`) ไม่มี session อื่นทำงานอยู่ ไม่มีงาน `run-as` หรือ `base64` ของคนอื่น และไม่มีการแตะเครื่องราว 19 นาที
- **Source:** build ใน worktree แบบ detached `.worktrees/apk-12174` ที่ exact main **`7885197f`** (= `c09afb4d` ของ PR #179 + บันทึก PR #181; รวม PR #167 และ #175 แล้ว); fetch ซ้ำหลัง build และก่อนติดตั้ง main ยังเป็น commit เดิม
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12174** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8174`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,354,933 bytes, SHA-256 **`2dd4d817c28f1a51e26babcd083a3691daa44894be64e50fe39bd9670508187f`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12173 → 12174, UID **10197**, internal volume เดิม
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ใน `files/` 146, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`85d7cddd…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.7 GB
- **ตรวจบนเครื่อง:** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING) → สร้างโพสต์ → ขั้น "ช่องทาง": แถบ "ชุดช่องทางที่บันทึกไว้" โหลดจาก Staging ได้ ขึ้นปุ่ม "+ บันทึกชุดนี้" และคำอธิบาย (ไม่มีชุดในบัญชี) → ติ๊ก TikTok → "ตั้งค่าช่องทาง": ด้านบนขึ้น "จำได้เฉพาะวิธีส่ง ส่วนใครดูได้ การโต้ตอบ และการยืนยันต่าง ๆ บันทึกไม่ได้ ต้องเลือกเองทุกคลิปตามกฎของ TikTok" (เครื่องจำโหมด "โพสต์ตรง" ไว้จากก่อนหน้า ช่อง "ใครดูวิดีโอนี้ได้" ยังว่างให้เลือกเอง) → กด "ยกเลิก" ไม่บันทึกค่า → ล้างการเลือกแล้วปิดหน้าสร้างโพสต์ ไม่ได้บันทึกร่าง ชุดช่องทาง หรือโพสต์
  - ภาพอยู่ที่ `artifacts/presets-three-2026-11-15/device/` ใน root checkout
- **ข้อสังเกต:** ตอนตรวจ APK 12173 (04:31 UTC) บัญชีนี้มีชุดช่องทาง 5 ชุด ("บันทึก 1"–"บันทึก 5") แต่หลังติดตั้ง 12174 (~05:44 UTC) ไม่มีชุดเหลือ ระหว่างนั้นมีการใช้เครื่องราว 05:24 UTC; PR #179 ไม่มีโค้ดลบชุด (จำกัดแค่การสร้างใหม่) ภายหลังเจ้าของยืนยันว่าลบเอง (session อื่นตอบว่าไม่ได้ลบ) จึงไม่ใช่บั๊ก
- **ยังไม่ได้ตรวจบนเครื่อง:** การบันทึก/ใช้ชุดที่มี TikTok โพสต์ตรง (บรรทัดเตือน TikTok), เพดาน 3 ชุด, ป้าย AI ของ Instagram/Facebook ที่จำไว้ (บันทึกค่าจะเปลี่ยนค่าที่เจ้าของจำไว้ จึงตรวจด้วยเทสต์), การโพสต์จริง, ภาษาอื่น, โหมดมืด และมือถือจริง; ยังไม่เห็นผล CI รอบสุดท้ายของ PR #179 (`e772bf75`)
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ในขั้นนี้; ไม่ได้แตะ Production

## Deploy main `c09afb4d` (ชุดช่องทางสูงสุด 3 ชุด, จำป้าย AI ของ Instagram/Facebook, แจ้งเรื่องกฎ TikTok, PR #179) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอให้เหลือ TikTok เป็นช่องเดียวที่บันทึกไม่ได้และแจ้งว่าเป็นกฎของ TikTok, ให้จำป้าย AI ของ Instagram/Facebook ได้ (ตรวจ Meta developer policies แล้วไม่ห้ามเมื่อผู้ใช้เห็นและยืนยันก่อนโพสต์) และให้บันทึกชุดได้สูงสุด 3 ชุด จากนั้นสั่ง "merge เลย" ก่อน CI รอบสุดท้ายจบ
- **Source/CI:** main `c09afb4d0b5a11c5e0611f431ddbc832844efec0` (merge PR #179 head `e772bf75`) — merge ตามคำสั่งเจ้าของก่อน CI บน `e772bf75` จบ; หลักฐาน: บน `1e97a934` Backend API ผ่านใน [CI 43680553997](https://github.com/NOI56/PostDeeMobile/actions/runs/43680553997) และชุดเทสต์เต็มบนเครื่องผ่าน (mobile 6,865; API 4,674 + timeout 4 ข้อในไฟล์ที่ไม่เกี่ยวซึ่งรันแยกผ่าน); `e772bf75` เพิ่มแค่ main `f4cf353e` (PR #167 แอปและเอกสาร) และ `apps/api` เหมือน `1e97a934` ทุกไฟล์; หลังรวม analyze สะอาดและเทสต์ที่เกี่ยวข้อง 187 ข้อผ่าน; ระหว่าง Staging เดิม (`982f6a5c`) กับ commit นี้ API เปลี่ยนเฉพาะ PR #179
- **Deploy:** [`dep-dbsk92t6e07s73a3vnq0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbsk92t6e07s73a3vnq0) Live 12:36:41 น. / 05:36:41 UTC (ก่อนหน้าคือ `dep-dbsj6hrbc2fs73bnl56g` ที่ `982f6a5c`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` และ `GET /channel-presets` ได้ 401, ไม่มี log error ถึง 05:37:21 UTC
- **ความเข้ากันได้:** `GET /channel-presets` ตอบ `limit: 3`; บัญชีที่มีเกิน 3 ชุด (บัญชีทดสอบบน Pixel_8 มี 5) ยังเห็นและลบได้ แต่สร้างใหม่ไม่ได้จนต่ำกว่า 3; ชุด Instagram/Facebook รับทั้งแบบ 1 ค่าเดิมและ 2 ค่าที่มี `isAiGenerated`; แอปที่ติดตั้งอยู่ (APK 12173) ใช้ได้ต่อ
- **ยังไม่ได้ทำ:** ยังไม่ได้สร้าง APK ใหม่หรือติดตั้งลง Pixel_8; ยังไม่เห็นผล CI ของ `e772bf75`; ไม่ได้โพสต์จริง; ไม่แตะ Production

## ติดตั้ง APK 12171 และ 12172 (PR #167: ป้ายแพ็กเกจปัจจุบันและร้านทดสอบบน Staging) แล้วลองเปลี่ยนแพ็กเกจ — 15 พฤศจิกายน 2026

- **ที่มา:** หลังทดสอบซื้อรายปีด้วยร้านทดสอบเมื่อ 14 พ.ย. (การ์ดที่ซื้อขึ้น "เปลี่ยนเป็นรายปี" แบบกดไม่ได้ และเปลี่ยนแพ็กเกจไม่ได้) เจ้าของสั่ง "แก้ต่อเลย" แล้วตอบ "ได้ ทำต่อเลย" ให้ติดตั้งลง Pixel_8 และลองเปลี่ยนแพ็กเกจ
- **Source:** branch `claude/yearly-paywall-fixes` ใน `.worktrees/yearly-fixes`; APK 12171 จาก `6196686a` (= main `b7b31151` + PR #167) และ APK 12172 จาก `fdb872f8` (= main `e5f9cefe` + PR #167 รวมการแก้ ownership ของร้านทดสอบ); ทั้งสองครั้ง fetch ซ้ำแล้ว `origin/main` เป็นบรรพบุรุษของ commit ที่ build; ไฟล์ที่ไม่ได้ commit มีแค่ `windows/flutter/generated_plugin*` ที่ `pub get` สร้าง
  - PR #167 merge แล้วเป็น main **`76960bd9`** (เนื้อหาเท่ากับ head `c63d7c85`) ตามคำสั่ง "merge" ของเจ้าของ หลัง CI [43677725891](https://github.com/NOI56/PostDeeMobile/actions/runs/43677725891) ผ่านที่ `df1d68a9`; main จากนั้นมีแค่ PR #175 (ไฟล์สรุปข้อกำหนดในแอป ไม่ทับกับ PR นี้) จึงรวมเข้ามาที่ `c63d7c85` และรัน `flutter analyze` กับเทสต์ส่วนข้อกำหนด/แพ็กเกจ/การซื้อ 546 รายการในเครื่องผ่าน ไม่ได้รัน CI ซ้ำที่ head สุดท้าย
- **APK ที่ติดตั้ง:** guarded profile x86_64 ทั้งสองรุ่น (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`
  - **12171** (`--build-number=8171`): 133,289,397 bytes, SHA-256 `3a02adc0b15cfdf1ebc0b6bb7af5fdf7a9e1b5981d8b21f48eed722fbc5cf847`; 12170 → 12171 ราว 03:32 UTC, UID **10197**
  - **12172** (`--build-number=8172`): 133,289,401 bytes, SHA-256 `ab65cbcfdd0685fe0bf11da4801af223b1b75e40465da7f61e1943afbe885483`; 12171 → 12172 ราว 03:50 UTC, UID **10197**; ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - เลข 8170 ที่ build ไว้ก่อน (`00544a3a…`, จาก `d3f8442b`) ไม่ได้ติดตั้ง เพราะอีก session ใช้เลข 12170 ไปก่อน
- **ก่อนติดตั้ง:** ไม่มี session อื่นทำงานอยู่ ไม่มีงาน `run-as` ของคนอื่น; ส่งข้อความแจ้ง session ที่เพิ่งติดตั้ง 12170 และ session ชุดบัญชีก่อนใช้เครื่อง
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, JSON 86, draft manifest **45** และ md5 รวมของ manifest (`85d7cddd…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจทั้งสองรุ่น (จำนวนไฟล์ 184 → 185 หลังระบบรีสตาร์ท manifest ไม่เปลี่ยน)
- **เหตุการณ์:** หลังติดตั้ง 12171 ระบบ Android ของเครื่องจำลองรีสตาร์ทหนึ่งรอบ ("Can't find service: activity", load average สูงถึง 24) จึงรอให้ load ต่ำกว่า 4 ก่อนเปิดแอป; APK และข้อมูลยังครบ
- **ตรวจบนเครื่อง (ร้านทดสอบของ RevenueCat ไม่มีเงินจริง ดูภาพหน้าจอก่อนแตะทุกครั้ง):**
  - Starter รายปีที่ซื้อเมื่อวานหมดแล้ว เพราะร้านทดสอบให้รายปีอายุ 1 ชั่วโมง จึงซื้อ Starter รายปีใหม่ (03:39 UTC) ขึ้น "สมัคร Starter สำเร็จ" ภายในราว 40 วินาที
  - 12171: การ์ด Starter รายปีที่ซื้อขึ้น "แพ็กเกจปัจจุบัน" ไม่มีปุ่ม (แก้จุดที่พบเมื่อวานได้) แต่แท็บรายเดือนก็ขึ้นปัจจุบันด้วย และ "อัปเกรดเป็น Business" ยังขึ้นข้อความกู้คืนการซื้อ; อ่านข้อมูลสมาชิกที่ SDK เก็บไว้ในเครื่องแบบอ่านอย่างเดียว พบว่า subscription ของร้านทดสอบไม่มี `ownership_type` (SDK แปลงเป็น unknown) จึงแก้ใน PR เดียวกันให้รับค่า unknown เฉพาะร้านทดสอบในแอป Staging
  - 12172: หน้าแพ็กเกจเปิดที่แท็บรายปีเอง การ์ด Starter รายปีเป็นแพ็กเกจปัจจุบัน และแท็บรายเดือนมี "เปลี่ยนเป็นรายเดือน" ที่กดได้; กด "เปลี่ยนเป็นรายเดือน" และ "อัปเกรดเป็น Business" แล้วคำขอผ่านการตรวจของแอปไปถึง SDK แต่ร้านทดสอบปฏิเสธเองทุกครั้ง (`PurchaseNotAllowedError`: "No active purchase found for product: postdee_starter_yearly") แอปขึ้น "บัญชีหรืออุปกรณ์นี้ยังไม่อนุญาตให้ซื้อ กรุณาตรวจสอบการตั้งค่าร้านค้า" และไม่มีการซื้อเกิดขึ้น
  - สรุป: ร้านทดสอบของ RevenueCat เปลี่ยนแพ็กเกจกลางรอบบน Android ไม่ได้ การสลับรายเดือน/รายปี อัปเกรด และลดแพ็กเกจจริงต้องทดสอบผ่าน Google Play internal testing
  - ภาพอยู่ที่ `artifacts/yearly-plans-2026-11-14/device/` ใน root checkout (`20-…` ถึง `45-…`) และ APK อยู่ที่ `artifacts/yearly-plans-2026-11-14/apk/`
- **หลังจากนั้น:** อีก session ติดตั้ง APK 12173 จาก main `88b93abe` ทับ (ถามก่อนและได้คำตอบ "free") เครื่องจึงยังไม่มีงานของ PR #167 จนกว่าจะ build จาก main `76960bd9` หรือใหม่กว่า; บัญชีทดสอบมี Starter รายปีของร้านทดสอบที่หมดเองราว 04:39 UTC
- **API/Production:** ไม่มีการ deploy (PR #167 แก้แต่แอปและเอกสาร) ไม่มี environment variable ถูกแก้ และไม่ได้แตะ Production

## ติดตั้ง APK 12173 (main `88b93abe`: จำคำตอบ AI ของ YouTube และเอาช่องติ๊กกฎชุมชนออก) — 15 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy PR #173 เจ้าของตอบ "Build and install"
- **ก่อนติดตั้ง:** เครื่องรัน APK 12172 (SHA-256 `ab65cbcf…`) ซึ่งยังไม่มีบันทึกบน main ถามแล้ว session แพ็กเกจรายปีเป็นผู้ติดตั้ง (branch `claude/yearly-paywall-fixes` head `fdb872f8` = main `e5f9cefe` + PR #167 ที่ยังไม่ merge) และตอบว่าตรวจเสร็จแล้ว ใช้เครื่องต่อได้ session ชุดบัญชีก็ยืนยันว่าไม่ได้ใช้เครื่อง; ไม่มีงาน `run-as` หรือ `base64` ของคนอื่น และไม่มีการแตะเครื่องราว 37 นาที
- **Source:** build ใน worktree แบบ detached `.worktrees/apk-12173` ที่ exact main **`88b93abe`** (= `982f6a5c` ของ PR #173 + บันทึก PR #176 + เอกสาร PR #174); fetch ซ้ำหลัง build main ยังเป็น commit เดิม; **ไม่มี** PR #167 (ยังไม่ merge) และ PR #175 (ยังเปิดอยู่)
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12173** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8173`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,289,401 bytes, SHA-256 **`2f2a051c9285d7f261bdb9aba80c10539ff81be119a7130640d2c4cc95b6ff8d`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12172 → 12173, UID **10197**, internal volume เดิม
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ใน `files/` 146, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`85d7cddd…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.5 GB
- **ตรวจบนเครื่อง:** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro) → สร้างโพสต์ → ขั้น "ช่องทาง" (มีตัวเลือก "บัญชี 1/2" และชุดช่องทางที่บันทึกไว้ 5 ชุดที่มีอยู่แล้วในบัญชี ไม่ได้แตะ) → ติ๊ก YouTube Shorts → "ตั้งค่าช่องทาง": ด้านบนขึ้น "เมื่อบันทึก จะจำการมองเห็น กลุ่มผู้ชม และคำตอบเรื่อง AI ให้ช่องนี้บนเครื่องนี้ ตรวจว่าคำตอบเรื่อง AI ตรงกับแต่ละคลิป"; หัวข้อ "ผู้ชมและเนื้อหา" มีคำถามใหม่ "คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?" พร้อมคำอธิบาย "หมายถึงภาพหรือเสียงที่ AI สร้างหรือดัดแปลงให้ดูเหมือนจริง ใช้ AI ช่วยเขียนแคปชั่นอย่างเดียวไม่นับ"; เลื่อนจนสุดแผ่นแล้ว**ไม่มีช่องติ๊ก "ฉันยืนยัน…กฎชุมชน YouTube"** (ไม่มี element แบบ checkbox ในหน้า) → กด "ยกเลิก" ไม่บันทึกค่า → ล้างการเลือกแล้วปิดหน้าสร้างโพสต์ ไม่ได้บันทึกร่างหรือโพสต์
  - ภาพอยู่ที่ `artifacts/youtube-ai-answer-2026-11-15/device/` ใน root checkout
- **ยังไม่ได้ตรวจ:** การจำคำตอบ AI บนเครื่อง (ต้องบันทึกค่า YouTube ซึ่งจะเปลี่ยนค่าที่เจ้าของจำไว้ จึงตรวจด้วยเทสต์เท่านั้น), ชุดช่องทางที่มีคำตอบ AI, การโพสต์ YouTube จริง, ภาษาอื่นนอกจากไทยบนเครื่อง, โหมดมืด และมือถือจริง; บัญชีทดสอบยังมีสมาชิก Starter รายปีจาก Test Store ที่ session แพ็กเกจรายปีบอกว่าจะหมดเองราว 04:39 UTC
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ในขั้นนี้; ไม่ได้แตะ Production

## Deploy main `982f6a5c` (จำคำตอบ AI ของ YouTube และเอาช่องติ๊กกฎชุมชนออก, PR #173) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของตัดสินใจเอาช่องติ๊ก "ฉันยืนยันว่าวิดีโอเป็นไปตามกฎชุมชน YouTube" ออก (เป็นกฎของ PostDee เอง YouTube ไม่ได้บังคับ และไม่เคยส่งไปให้ YouTube) เปลี่ยนคำถามเป็น "คลิปนี้มีภาพหรือเสียงที่ทำด้วย AI ให้ดูเหมือนจริงไหม?" และให้จำคำตอบนี้ได้ถ้าไม่ผิดกฎ YouTube (ตรวจหน้าช่วยเหลือ YouTube และ developer policies แล้วไม่มีข้อห้าม ตราบใดที่ผู้ใช้เห็นและแก้ได้ก่อนโพสต์) จากนั้นสั่ง "Merge when green"
- **Source/CI:** main `982f6a5c46c08eabe0fe7e0f26bfff72316517e9` (merge PR #173) มีไฟล์เหมือน head ของ PR `b61b12f6fd3f3da254ddecef547423d6c5517e50` ทุกไฟล์ ซึ่งผ่านทั้ง Backend API และ Flutter Mobile ใน [CI 43673796131](https://github.com/NOI56/PostDeeMobile/actions/runs/43673796131) และชุดเทสต์เต็มบนเครื่องผ่าน (mobile 6,825, API 4,637); ระหว่าง Staging เดิม (`fbf7179e`) กับ commit นี้ API เปลี่ยนเฉพาะ PR #173 ส่วน PR #171/#172/#170 เป็นแอปหรือเอกสาร
- **Deploy:** [`dep-dbsj6hrbc2fs73bnl56g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbsj6hrbc2fs73bnl56g) Live 11:22:58 น. / 04:22:58 UTC (ก่อนหน้าคือ `dep-dbshoie7bikc73fkoe9g` ที่ `fbf7179e`); "36 migrations found", "No pending migrations to apply."; ไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` และ `GET /channel-presets` ได้ 401, ไม่มี log error ถึง 04:23:44 UTC
- **ความเข้ากันได้:** API รับการตั้งค่า YouTube ทั้งแบบที่มี `communityGuidelinesCertified: true` (แอปที่ติดตั้งอยู่ เช่น APK 12170) และแบบไม่มี (แอปใหม่); ชุดช่องทาง YouTube รับได้ทั้ง 2 ค่าเดิมและ 3 ค่าที่มี `containsSyntheticMedia`
- **ยังไม่ได้ทำ:** ยังไม่ได้สร้าง APK ใหม่หรือติดตั้งลง Pixel_8 (เครื่องยังเป็นแอปที่มีช่องติ๊กเดิม ซึ่งโพสต์ได้ตามปกติ); ไม่ได้โพสต์ YouTube จริง; ไม่แตะ Production

## ติดตั้ง APK 12170 (main `b7b31151`: ขัดเกลาหน้าชุดบัญชี) — 15 พฤศจิกายน 2026

- **ที่มา:** หลังเปิดดูชุดบัญชี "บัญชี 1/2/3" บน APK 12169 เจ้าของสั่งขัดเกลา 4 จุด (PR #171) แล้วตอบ "Merge เลย" และ "Build ลง Pixel_8"
- **Source:** build ใน `.worktrees/channel-load-retry` แบบ detached ที่ exact main **`b7b31151`** (merge PR #171; tree เท่ากับ head `3b584cde` ของ PR); fetch ซ้ำหลัง build และก่อนติดตั้ง main ยังเป็น commit เดิม; ไฟล์ที่ไม่ได้ commit มีแค่ `windows/flutter/generated_plugin*` ที่ `pub get` สร้าง
  - PR #171 merge ตอน CI ([run 43671343677](https://github.com/NOI56/PostDeeMobile/actions/runs/43671343677)) ยังไม่จบ ตามคำสั่งเจ้าของ (ตอนบันทึก Backend API ผ่านแล้ว Flutter Mobile ยังรันอยู่); ในเครื่อง `flutter analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 6,807 ข้าม 17
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12170** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8170`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,289,401 bytes, SHA-256 **`f110173c6452ceeef1cbfd2304e13893b1dc81128ad233555ef356a6c4392fa4`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12169 → 12170, UID **10197**, internal volume เดิม; APK ที่ถูกแทนคือ 12169 (SHA-256 `5fbed191…`)
- **ก่อนติดตั้ง:** session ชุดบัญชีที่ใช้เครื่องร่วมตอบ "free"; ไม่มีงาน `run-as` หรือ `base64` ของคนอื่น
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ใน `files/` 146, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`e226e955…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.6 GB
- **ตรวจบนเครื่องกับ Staging `fbf7179e` (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** หน้าหลัก (ล็อกอินอยู่ แพ็กเกจ Pro เชื่อมแล้ว 3/4) → "จัดการ" → แท็บ "บัญชี 3" (ล็อก): หัวข้อ "ใช้ได้ในแพ็กเกจ Business", ข้อความ "อัปเกรดเพื่อเชื่อมอีกชุด ทั้ง TikTok, YouTube, Instagram และ Facebook" ตัดบรรทัดที่ "และ / Facebook", ปุ่ม "ดูแพ็กเกจ" มีกรอบ และไม่มีปุ่มดินสอ → แท็บ "บัญชี 1" ปุ่มดินสอกลับมา → สร้างโพสต์ → ขั้น "ช่องทาง": "โพสต์ลงบัญชีไหน" เป็นชิป "บัญชี 1 / บัญชี 2" → กด "บัญชี 2" การ์ดสถานะเหลือบรรทัดเดียว "บัญชี 2 ยังไม่ได้เชื่อมช่องทางไหน แตะเพื่อเชื่อมต่อ" ไม่มีย่อหน้า "รองรับ TikTok, …" และไม่มีบรรทัดต่อช่องทาง → กลับ "บัญชี 1" (เชื่อมต่อแล้ว 3 ช่องทาง) → ปิดโดยไม่บันทึกร่าง ไม่ได้เชื่อม เปลี่ยนชื่อ หรือโพสต์
  - ภาพอยู่ที่ `artifacts/account-sets-2026-11-15/device-12170/` ใน root checkout
- **ยังไม่ได้ตรวจ:** บัญชีที่เชื่อมไว้บางช่องทาง (ตรวจด้วยเทสต์เท่านั้น), ภาษาอื่นนอกจากไทยบนเครื่อง, โหมดมืด, มือถือจริง และการเชื่อม TikTok บัญชีที่สองเข้า "บัญชี 2"
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ในขั้นนี้; ไม่ได้แตะ Production

## Deploy main `fbf7179e` (ชุดบัญชี "บัญชี 1/2/3" PR #159 และตรวจช่องทางซ้ำ PR #168) — 15 พฤศจิกายน 2026

- **ที่มา:** หลังติดตั้ง APK 12169 Staging ยังรัน `36d02e3d` ซึ่งไม่มี API ชุดบัญชีของ PR #159 เจ้าของตอบ "Deploy Staging"
- **Source/CI:** main `fbf7179e525ae30356da0b13661c2f7ad87cc85b` (merge PR #169 ที่แก้แค่ `docs/STAGING.md`) ต่อจาก `0cfca9f3` (merge PR #168) ซึ่งมีไฟล์เหมือน head ของ PR `b8eade8e` ทุกไฟล์; head นั้นมี PR #159 (`772895b7`) และ #166 อยู่แล้ว และผ่านทั้ง Backend API และ Flutter Mobile ใน [CI 43628542749](https://github.com/NOI56/PostDeeMobile/actions/runs/43628542749); ระหว่าง Staging เดิม (`36d02e3d`) กับ commit นี้มี PR #165, #166, #159, #168 และ #169
- **Deploy:** [`dep-dbshoie7bikc73fkoe9g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbshoie7bikc73fkoe9g) Live 09:44:51 น. / 02:44:51 UTC (ก่อนหน้าคือ `dep-dbs596rrjlhs73d6sna0` ที่ `36d02e3d`)
  - "36 migrations found" และ apply `20261114170000_social_account_sets` สำเร็จ: เพิ่ม `setNumber` ให้ `SocialConnection` และ `SocialConnectAttempt` (ค่าเริ่มต้น 1), ย้ายบัญชีที่สองขึ้นไปของแพลตฟอร์มเดียวกันไปชุด 2, 3, …, เปลี่ยน index เป็น unique `(userId, platform, setNumber)`, ลบคอลัมน์ `activeSelectedAt` ของ PR #155 (มีแค่บน Staging) และเพิ่มตาราง `SocialAccountSet`
  - ก่อน deploy ตรวจแล้วว่า index `SocialConnection_userId_platform_idx` ที่ migration ลบ ถูกสร้างโดย `20261114120000_social_connection_multi_account` ที่ apply บน Staging ไปแล้ว
  - ไม่แก้ environment variable (`SOCIAL_MULTI_ACCOUNT_ENABLED` ใช้ค่าที่ตั้งไว้ตั้งแต่ 14 พ.ย.; ไม่ได้อ่านค่าซ้ำในขั้นนี้)
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts`, `GET /social-connections`, `GET /channel-presets` และ `PUT /social-connections/account-sets/active` (route ใหม่ของ PR #159) ได้ 401; log ตอนเริ่มมี publishing guard ผ่าน (`mode=enabled; publisher=postpeer`, backlog ว่าง); ไม่มี log error หรือ warning ถึง 02:45:23 UTC
- **ยังไม่ได้ทำ:** ยังไม่ได้เปิดแอปบน Pixel_8 (APK 12169) เพื่อดูตัวเลือก "บัญชี 1/2/3" กับ API นี้; ยังไม่ได้พิสูจน์กับ PostPeer จริงว่าโปรไฟล์เดียวเก็บสองบัญชีของแพลตฟอร์มเดียวกันได้; อ่านฐานข้อมูล Staging ไม่ได้ (ปิดการต่อจากภายนอก) จึงไม่รู้ว่ามีบัญชีถูกย้ายไปชุด 2 กี่แถว; ไม่ได้โพสต์จริง; ไม่แตะ Production

## ติดตั้ง APK 12169 (main `0cfca9f3`: ตรวจช่องทางซ้ำเองหนึ่งครั้ง) — 15 พฤศจิกายน 2026

- **ที่มา:** เจ้าของเจอ "ตรวจสอบช่องทางที่เชื่อมต่อไม่สำเร็จ ลองใหม่อีกครั้ง" ขึ้นสามที่บนขั้นช่องทางหลังกลับจากหน้าเชื่อม Facebook (APK 12168) จึงแก้ใน PR #168 แล้วสั่ง "Merge เลย" ตามด้วย "Build ลง Pixel_8"
- **Source:** build ใน `.worktrees/channel-load-retry` แบบ detached ที่ exact main **`0cfca9f3`** (merge PR #168; tree เท่ากับ head `b8eade8e` ของ PR) ซึ่งรวม PR #159 (ชุดบัญชี), #166 และ #168; fetch ซ้ำหลัง build และก่อนติดตั้ง main ยังเป็น commit เดิม; ไฟล์ที่ไม่ได้ commit มีแค่ `windows/flutter/generated_plugin*` ที่ `pub get` สร้าง (ไม่อยู่ใน APK Android)
  - PR #168 merge ตอน Backend API ผ่านแล้วแต่ Flutter Mobile ยังรันอยู่ ตามคำสั่งเจ้าของ; หลังจากนั้น [CI 43628542749](https://github.com/NOI56/PostDeeMobile/actions/runs/43628542749) บน `b8eade8e` จบด้วยผ่านทั้ง Backend API และ Flutter Mobile; ในเครื่อง `flutter analyze` ไม่มีปัญหา และ `flutter test` ผ่าน 6,805 ข้าม 17
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12169** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8169`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,289,401 bytes, SHA-256 **`5fbed19196fb4e18d095fbb2045e89f2cbdcc59e188fac4e6f791f8255200281`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12168 → 12169, UID **10197**, internal volume เดิม; APK ที่ถูกแทนคือ 12168 (SHA-256 `57987b3d…`)
- **ก่อนติดตั้ง:** ไม่มีงาน `run-as` หรือ `base64` ของคนอื่น ไม่มี build อื่นรันอยู่ เจ้าของแตะเครื่องล่าสุดราว 4 นาทีก่อนเริ่ม และเป็นคนสั่งติดตั้งเอง
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ใน `files/` 146, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`e226e955…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.6 GB
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เชื่อมแล้ว 3/4) → สร้างโพสต์ → ขั้น "ช่องทาง" ขึ้น "เชื่อมต่อแล้ว 3 ช่องทาง" พร้อมรายการ TikTok, YouTube Shorts และ Instagram Reels ไม่มีข้อความผิดพลาด (เส้นทางปกติยังทำงานหลังเพิ่มการลองซ้ำ) ไม่ได้บันทึกร่างหรือโพสต์
- **ยังไม่ได้ตรวจบนเครื่อง:** กรณีโหลดช่องทางล้มจริง (ลองซ้ำเอง, การ์ดสีแดงหลังกด "ถัดไป", ชื่อช่องทางของฉบับร่างในการ์ด) ตรวจด้วยเทสต์เท่านั้น เพราะไม่ได้ปิดเน็ตของ emulator; ภาษาอื่นนอกจากไทย โหมดมืด และมือถือจริง
- **API ไม่ตรงกับ APK:** Staging ยังรัน main `36d02e3d` (`dep-dbs596rrjlhs73d6sna0`) ซึ่งยังไม่มี API ของ PR #159 (ชุดบัญชี) แต่ APK นี้มีโค้ดแอปของ PR #159 แล้ว แอปจึงทำงานแบบบัญชีเดียวตามที่ PR #159 ออกแบบไว้สำหรับ API รุ่นเก่า ตัวเลือก "บัญชี 1/2/3" จะยังไม่ขึ้นจนกว่า Staging จะ deploy main ที่มี PR #159 (มี migration `20261114160000_social_account_sets`)
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ในขั้นนี้; ไม่ได้แตะ Production

## ติดตั้ง APK 12168 (main `40cc9f67`: ชุดช่องทางที่บันทึกไว้) — 14 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy PR #163 เจ้าของตอบ "Build and install" แล้ว "Install now" (ช่วงแรกมีคนใช้เครื่องอยู่ จึงรอคำตอบก่อน; session "TikTok Shorts Reels บัญชีแยก" ยืนยันว่าไม่ได้ใช้เครื่อง)
- **Source:** build ใน worktree แบบ detached `.worktrees/apk-12168` ที่ exact main **`40cc9f67`** (= `36d02e3d` ของ PR #163 + บันทึกเอกสาร PR #165); fetch ซ้ำหลัง build และก่อนติดตั้ง main ยังเป็น commit เดิม; ไฟล์ที่ไม่ได้ commit มีแค่ `windows/flutter/generated_plugin*` ที่ `pub get` สร้าง (ไม่อยู่ใน APK Android)
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12168** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8168`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,289,501 bytes, SHA-256 **`57987b3d904682c5eb2106ba516757fd1b71db528b70925b1ae4cf281cd60f01`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12167 → 12168, UID **10197**, internal volume เดิม; APK ที่ถูกแทนคือ 12167 (SHA-256 `9e8af335…`)
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ใน `files/` 146, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`85d7cddd…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.7 GB
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro) → สร้างโพสต์ → ขั้น "ช่องทาง" มีหัวข้อ "ชุดช่องทางที่บันทึกไว้" ปุ่ม "+ บันทึกชุดนี้" และคำอธิบาย (โหลดจาก Staging ได้ ยังไม่มีชุด) → ติ๊ก TikTok → "บันทึกชุดนี้" ขึ้นกล่อง "ตั้งชื่อชุด" ชื่อเริ่มต้น "บันทึก 1" → บันทึก ได้ชิป "บันทึก 1" ขอบเขียว (ตรงกับที่เลือกอยู่) และปุ่ม "จัดการ" → "ล้างทั้งหมด" ชิปกลับเป็นไม่เลือก → กด "บันทึก 1" TikTok ถูกเลือกกลับ และขึ้น "ใช้ชุด “บันทึก 1” แล้ว" → "จัดการ" แผ่น "ชุดช่องทางที่บันทึกไว้ · 1 จาก 5 ชุด" เมนูมี เปลี่ยนชื่อ / บันทึกทับด้วยช่องทางตอนนี้ / ลบ → ลบ → ยืนยัน "ลบชุด “บันทึก 1” ไหม" → ขึ้น "ลบชุด “บันทึก 1” แล้ว" ชุดทดสอบถูกลบแล้ว (บัญชีไม่มีชุดค้าง) → ล้างการเลือกแล้วปิดหน้าสร้างโพสต์ ไม่ได้บันทึกร่างหรือโพสต์
  - ภาพอยู่ที่ `artifacts/channel-presets-2026-11-14/device/` ใน root checkout
- **พบจุดที่ต้องแก้:** หลังลบชุดที่เพิ่งใช้ ข้อความ "ใช้ชุด “บันทึก 1” แล้ว" ยังค้างอยู่ (และถ้าเปลี่ยนชื่อชุดจะยังแสดงชื่อเดิม) แก้ใน PR เดียวกับบันทึกนี้ ยังไม่อยู่ใน APK 12168
- **ยังไม่ได้ตรวจ:** ชุดที่มีหลายช่องทางหรือหลายบัญชี กรณีบัญชีที่บันทึกไว้หลุดการเชื่อม การโพสต์จริง ภาษาอื่นนอกจากไทยบนเครื่อง โหมดมืด และมือถือจริง
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ในขั้นนี้; ไม่ได้แตะ Production

## Deploy main `36d02e3d` (ชุดช่องทางที่บันทึกไว้ "บันทึก 1 / บันทึก 2", PR #163) — 14 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอระบบบันทึกการตั้งค่าช่องทางเป็นชุด ("บันทึก 1", "บันทึก 2") เก็บไว้กับบัญชีเพื่อให้เปลี่ยนโทรศัพท์แล้วยังอยู่ ได้ 5 ชุดต่อบัญชีเท่ากันทุกแพ็กเกจ จากนั้นสั่ง "เริ่มสร้างเลย" และ "Merge when green"
- **Source/CI:** main `36d02e3d37c6e24f14c05662919b1042a2f9145a` (merge PR #163) ต่างจาก head ของ PR `8fae2bcc60b59f9ff713d943adb6e26f2b707d3c` แค่ `docs/STAGING.md` ซึ่ง head นั้นผ่านทั้ง Backend API และ Flutter Mobile ใน [CI 43589240401](https://github.com/NOI56/PostDeeMobile/actions/runs/43589240401); ระหว่าง Staging เดิม (`e9b84b52`) กับ commit นี้มีแต่ PR #163 และบันทึกเอกสาร
- **Deploy:** [`dep-dbs596rrjlhs73d6sna0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbs596rrjlhs73d6sna0) Live 19:32:48 น. / 12:32:48 UTC (ก่อนหน้าคือ `dep-dbs3hqrrjlhs73d2i5j0` ที่ `e9b84b52`)
  - "35 migrations found" และ apply `20261114160000_add_channel_presets` สำเร็จ (เพิ่มตาราง `ChannelPreset` อย่างเดียว ลบตาม `User` เมื่อลบบัญชี)
  - ไม่แก้ environment variable: ที่เก็บชุดใช้ `TEMPLATE_STORE=prisma` ที่ตั้งไว้อยู่แล้ว
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` และ `GET /channel-presets` ได้ 401, ไม่มี log error หรือ warning ถึง 12:33:13 UTC
- **ยังไม่ได้ทำ:** ยังไม่ได้สร้าง APK หรือติดตั้งลง Pixel_8 (อีก session เพิ่งติดตั้ง APK 12167 และขอให้รอ) จึงยังไม่ได้ลองบันทึก/ใช้ชุดบนเครื่องจริงกับ Staging; ไม่ได้โพสต์จริง; ไม่แตะ Production

## ทดสอบซื้อแพ็กเกจรายปีด้วยร้านทดสอบบน Pixel_8 (APK 12167) — 14 พฤศจิกายน 2026

- **ที่มา:** หลังติดตั้ง APK 12167 เจ้าของตอบ "ลองซื้อทดสอบได้" (ร้านทดสอบของ RevenueCat ไม่มีเงินจริง สินค้ารายปีตั้งไว้ใน PR #161)
- **ก่อนทดสอบ:** APK บนเครื่องยังเป็น 12167 (`9e8af335…`) ไม่มีการแตะเครื่องราว 21 นาที ไม่มีงาน `run-as` ของคนอื่น; บัญชีทดสอบมี Pro จากสิทธิทดลองของแอดมิน และไม่มีแพ็กเกจที่ซื้อ
- **ซื้อ Starter รายปี (11:15 UTC):** หน้าเลือกแพ็กเกจ → รายปี → "สมัคร Starter รายปี" → หน้าต่าง Test Store Purchase แสดง `postdee_starter_yearly`, $9.90, "Phase: $9.90 for P1Y" → "Test valid purchase" → ขึ้น "สมัคร Starter สำเร็จ" ภายในราว 15 วินาที แปลว่าแอปเห็นจาก `GET /billing/subscription` ว่าแพ็กเกจที่ซื้อเป็น STARTER แล้ว (เส้นทาง webhook รายปีบน Staging ทำงาน) หลังซื้อมีข้อความ "สลับรายเดือน/รายปีหรือเปลี่ยนเป็นแพ็กเกจที่เล็กลงจะเริ่มเมื่อรอบที่จ่ายแล้วหมด · อัปเกรดมีผลทันที" ขึ้นตามที่ออกแบบ; หน้าหลักยังแสดง Pro เพราะสิทธิทดลองยังสูงกว่า
- **อัปเกรดเป็น Business (11:16 UTC, กดสองครั้ง):** ขึ้น "กรุณากู้คืนการซื้อ หรือตรวจสอบสมาชิกเดิมในร้านค้าที่สมัครไว้ก่อนเปลี่ยนแพ็กเกจ" ก่อนเปิดหน้าร้าน ไม่มีการซื้อซ้อน ตรงตามโค้ด: การเปลี่ยนแพ็กเกจยอมรับเฉพาะสมาชิกจากร้านของเครื่องนั้น (Google Play บน Android) แต่การซื้อบน Staging มาจาก Test Store จึงทดสอบการเปลี่ยนแพ็กเกจ (สลับรอบบิล อัปเกรด ลดแพ็กเกจ) บน Staging ไม่ได้
- **พบจุดที่ต้องแก้:** เมื่อแอปอ่านรอบบิลปัจจุบันจากร้านไม่ได้ (ที่นี่เพราะ Test Store) การ์ด Starter รายปีที่เพิ่งซื้อไม่ขึ้น "แพ็กเกจปัจจุบัน" และปุ่มเขียน "เปลี่ยนเป็นรายปี" แบบกดไม่ได้ ไม่ทำให้ซื้อซ้ำแต่ข้อความผิด
- **หลังทดสอบ:** APK และข้อมูลเหมือนเดิม (ไฟล์ 176, JSON 86, draft manifest 45, md5 `85d7cddd…`); บัญชีทดสอบมีสมาชิก Starter รายปีจาก Test Store ค้างอยู่ (ยกเลิกได้จาก RevenueCat dashboard ถ้าต้องการ); อ่าน log หรือฐานข้อมูล Staging ยืนยันไม่ได้ เพราะ API ไม่เขียน log ต่อคำขอและฐานข้อมูลปิดการต่อจากภายนอก (ไม่ได้แก้)
  - ภาพอยู่ที่ `artifacts/yearly-plans-2026-11-14/device/` ใน root checkout (`10-…` ถึง `19-…`)
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้; ไม่ได้แตะ Production

## ติดตั้ง APK 12167 (main `d7dec4bf`: แพ็กเกจรายปี) — 14 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy PR #158 เจ้าของตอบ "build ลง Pixel_8" เพื่อดูสวิตช์รายเดือน / รายปีในแอป
- **Source:** build ใน worktree แบบ detached `.worktrees/apk-12167` ที่ exact main **`d7dec4bf`** (= `e9b84b52` ของ PR #158 + บันทึกเอกสาร PR #160); fetch ซ้ำหลัง build แล้ว main ยังเป็น commit เดิม ต่อมา main เป็น `24ba8261` (PR #161) ซึ่งแก้แต่ `docs/GO_LIVE.md` และ `docs/PLAY_STORE_LISTING.md` โค้ดแอปจึงตรงกัน; ไฟล์ที่ไม่ได้ commit มีแค่ `windows/flutter/generated_plugin*` ที่ `pub get` สร้าง (ไม่อยู่ใน APK Android)
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12167** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8167`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,289,405 bytes, SHA-256 **`9e8af335d950734cee490de8767b2c3d92018c2358b5cbed1eae2146b9d6da67`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12166 → 12167, UID **10197**, internal volume เดิม; APK ที่ถูกแทนคือ 12166 (SHA-256 `6d739597…`)
- **ก่อนติดตั้ง:** รอให้ `flutter test` ของอีก session บนเครื่องเดียวกันจบก่อน build (ไม่ build ซ้อนกับ test); ไม่มีงาน `run-as` หรือ `base64` ของคนอื่น ไม่มีการแตะเครื่องราว 20 นาที; ส่งข้อความแจ้ง session "ระบบบันทึกการตั้งค่าช่องทาง" ที่ทำงานอยู่ว่าจะใช้เครื่องช่วงนี้
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ 176, JSON 86, draft manifest **45** และ md5 รวมของ manifest (`85d7cddd…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; `/data` ว่าง 1.7 GB
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เหลือ 798 เครดิตโพสต์) → "อัปเกรด" → หน้าเลือกแพ็กเกจมีสวิตช์ "รายเดือน" / "รายปี · ประหยัดสูงสุด 17%" เปิดที่รายเดือน (Starter $0.99/เดือน) → กดรายปี: Starter, Pro และ Business แสดง "$9.90/ปี" ตัวใหญ่ และบรรทัดเล็ก "เฉลี่ย $0.82/เดือน · ประหยัด 17% เทียบรายเดือน" ปุ่ม "สมัคร Starter รายปี" / "สมัคร Business รายปี" การ์ด Pro ขึ้น "แพ็กเกจปัจจุบัน" ไม่มีปุ่ม (Pro ของบัญชีทดสอบเป็นสิทธิทดลองจากแอดมิน ร้านค้าจึงไม่รู้รอบบิล ตามกติกาจะไม่ให้กดซื้อแพ็กเกจของตัวเอง) ใต้การ์ดมี "ต่ออายุอัตโนมัติทุกปีจนกว่าจะยกเลิก · โควตายังรีเซ็ตทุกเดือน" และท้ายหน้าเป็นข้อความใหม่ "…ยกเลิกการต่ออายุได้ทุกเมื่อใน App Store หรือ Google Play" → ย้อนกลับหน้าหลัก ไม่ได้กดซื้อหรือกู้คืนการซื้อ
  - ราคาเป็นราคาทดสอบของ RevenueCat Test Store (รายเดือน $0.99 และรายปี $9.90 ทุกแพ็กเกจ ตั้งไว้ใน PR #161) ไม่ใช่ราคาจริง
  - ภาพอยู่ที่ `artifacts/yearly-plans-2026-11-14/device/` ใน root checkout (`01-…` ถึง `06-…`)
- **ยังไม่ได้ตรวจ:** การซื้อหรือเปลี่ยนแพ็กเกจจริงแบบ sandbox (สลับรายเดือน/รายปี อัปเกรด ลดแพ็กเกจ) ข้อความ "สลับรายเดือน/รายปี…จะเริ่มเมื่อรอบที่จ่ายแล้วหมด" ที่จะขึ้นเฉพาะสมาชิกที่ซื้อจริง ภาษาอื่นนอกจากไทยบนเครื่อง โหมดมืด และมือถือจริง
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ในขั้นนี้; ไม่ได้แตะ Production

## Deploy main `e9b84b52` (แพ็กเกจรายปีของ Starter, Pro และ Business, PR #158) — 14 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอเพิ่มแบบรายปีข้างแบบรายเดือนของแพ็กเกจที่ชำระเงิน และเลือกส่วนลดราว 17% ("ฟรี 2 เดือน": รายปี = 10 × รายเดือน ราคาอ้างอิงไทย 1,990 / 2,990 / 3,990 บาท) โดยราคาจริงมาจากร้านค้าเสมอ อัปเกรดมีผลทันที ส่วนสลับรายเดือน/รายปีหรือลดแพ็กเกจมีผลเมื่อรอบที่จ่ายแล้วหมด
- **Source/CI:** main `e9b84b52d661fda1a52b5884f5b856abc6918c32` (merge PR #158) มีไฟล์เหมือน head ของ PR `0db6de59abd1f89c6b5c74279034255c95c29577` ทุกไฟล์ ซึ่งผ่านทั้ง Backend API และ Flutter Mobile ใน [CI 43583470745](https://github.com/NOI56/PostDeeMobile/actions/runs/43583470745); CI รอบแรก (`0ee11d61`) ไม่ผ่านที่ขั้น Staging CI configuration guards เพราะใส่รหัสสินค้ารายปีในไฟล์ตัวอย่าง `staging.local.example.json` จึงเอาออก (แอปใช้ค่าเริ่มต้น `postdee_<plan>_yearly`); ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ
- **Deploy:** [`dep-dbs3hqrrjlhs73d2i5j0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbs3hqrrjlhs73d2i5j0) Live 17:34:35 น. / 10:34:35 UTC (ก่อนหน้าคือ `dep-dbs2eat6e07s738kufcg` ที่ `ab35e51e`); "34 migrations found", "No pending migrations to apply." ไม่แก้ environment variable (`REVENUECAT_*_YEARLY_PRODUCT_ID` ใช้ค่าเริ่มต้น)
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts` และ `GET /billing/subscription` ได้ 401, `POST /billing/revenuecat/webhooks` ไม่มี token ได้ 401, publishing guard ผ่าน, ไม่มี log error หรือ warning ถึง 10:35:32 UTC
- **ยังไม่ได้ทำ:**
  - ยังไม่ได้สร้างสินค้ารายปีใน Google Play Console, App Store Connect หรือ RevenueCat (รวม sandbox/Test Store ของ Staging) เจ้าของต้องทำตามรายการใน `docs/PLAY_STORE_LISTING.md` หัวข้อ 9 จนกว่าจะมีสินค้า หน้าแพ็กเกจจะไม่แสดงสวิตช์รายเดือน / รายปี
  - ไม่ได้ส่ง webhook จริงหรือซื้อจริงแบบ sandbox บนมือถือ (การเปลี่ยนแพ็กเกจ ส่วนต่างราคา และเวลาที่มีผลยังพิสูจน์ด้วยเทสต์เท่านั้น)
  - ไม่ได้สร้าง APK และไม่ได้ติดตั้งลง Pixel_8; ไม่แตะ Production

## เปิดหลายบัญชีต่อช่องทางบน Staging และติดตั้ง APK 12166 (main `ab35e51e`) — 14 พฤศจิกายน 2026

- **ที่มา:** หลัง deploy PR #155 เจ้าของตอบ "เปิดบน Staging" เพื่อทดสอบกับบัญชีจริงว่าโปรไฟล์ PostPeer เดียวเก็บ 2 บัญชีของช่องทางเดียวกันได้หรือไม่
- **Environment variable:** ตั้ง `SOCIAL_MULTI_ACCOUNT_ENABLED=true` บน `postdee-api-staging` เท่านั้น (Production ไม่แตะ) Render deploy ให้เองเป็น [`dep-dbs2eat6e07s738kufcg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbs2eat6e07s738kufcg) ที่ main `ab35e51e` (ต่างจาก `2fc077d5` แค่ `docs/STAGING.md`) Live 16:19:00 น. / 09:19:00 UTC; "No pending migrations to apply."; `/health` 200, `/ready` 200 (database และ queue `ok`), `GET /social-connections` ไม่ล็อกอินได้ 401, ไม่มี log error
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12166** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8166`) build ใน worktree แบบ detached `.worktrees/apk-12166` ที่ exact main **`ab35e51e`** (fetch ซ้ำหลัง build แล้ว main ยังเป็น commit เดิม), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,158,333 bytes, SHA-256 **`6d739597a749a871a0ffd343911a9fb52e5fc76c6d01bc629d9fe9160093a1e7`** ตรงกับ APK บนเครื่องหลังติดตั้ง
  - `Invoke-PostDeeAndroidApkUpdate`: 12165 → 12166, UID **10197**, internal volume เดิม; APK ที่ถูกแทนคือ 12165 (SHA-256 `7bb9d6dc…`)
- **ก่อนติดตั้ง:** ไม่มี Claude session อื่นทำงานอยู่ ไม่มีงาน `run-as` หรือ `base64` ของคนอื่น และไม่มีการแตะเครื่องราว 12 นาที เครื่องจำลองโหลดสูง (Play Store และ Chrome ทำงานเบื้องหลัง `media.swcodec` ค้างจากเดิม)
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, ไฟล์ 150, JSON 85, draft manifest **45** และ md5 รวมของ manifest (`e226e955…`) เท่ากันก่อนและหลังติดตั้ง; `/data` ว่าง 1.6 GB
- **ตรวจบนเครื่อง:** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เชื่อมแล้ว 2/4 ช่องทาง) → "จัดการ" → หน้าเชื่อมต่อช่องทาง: TikTok "Welcome" และ YouTube Shorts แต่ละช่องมีปุ่ม "เพิ่มบัญชีอื่น" และ "เชื่อมใหม่" ใต้บัญชี (API ส่ง `canAddAccount` เพราะสวิตช์เปิดและแพ็ก Pro ได้ 2 บัญชี) ไม่ได้กดปุ่มใด
  - ภาพอยู่ที่ `artifacts/multi-account-2026-11-14/device/` ใน root checkout (`01-…` ถึง `03-…`)
- **ยังไม่ได้ทำ:** การเชื่อม TikTok บัญชีที่สอง (เจ้าของต้องล็อกอินเอง) จึงยังไม่รู้ว่า PostPeer เก็บทั้งสองบัญชีหรือทับบัญชีแรก, ตัวเลือกบัญชีในหน้าสร้างโพสต์, การโพสต์จริง, การลดแพ็กแล้วล็อก, มือถือจริง; ไม่แตะ Production

## Deploy main `2fc077d5` (เชื่อมได้หลายบัญชีต่อช่องทางตามแพ็ก ปิดไว้ด้วยสวิตช์, PR #155) — 14 พฤศจิกายน 2026

- **ที่มา:** เจ้าของตัดสินใจให้ Basic และ Starter เชื่อมได้ช่องทางละ 1 บัญชี Pro 2 และ Business 3 โดยหนึ่งโพสต์ลงได้ช่องทางละ 1 บัญชีที่เลือก และเมื่อลดแพ็ก บัญชีที่เกินจะถูกล็อกแต่ไม่ถูกลบ จากนั้นสั่ง "เริ่มทำให้ฉันเลย" และ "merge"
- **Source/CI:** main `2fc077d5057384eaeff08c6978d16c9409d60829` (merge PR #155) มีไฟล์เหมือน head ของ PR `20c355de535f0ed3705da419cf0f1d639b0b6b73` ทุกไฟล์ ซึ่งผ่านทั้ง Backend API และ Flutter Mobile ใน [CI 43576537397](https://github.com/NOI56/PostDeeMobile/actions/runs/43576537397); ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ
- **Deploy:** [`dep-dbs2bi3bc2fs73ackb60`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbs2bi3bc2fs73ackb60) Live 16:12:56 น. / 09:12:56 UTC (ก่อนหน้าคือ `dep-dbs14non74is738iqpo0` ที่ `c3b33edb`)
  - "34 migrations found" และ apply `20261114120000_social_connection_multi_account` สำเร็จ (ลบ unique index `(userId, platform)` เพิ่ม index ธรรมดาและคอลัมน์ `activeSelectedAt`)
  - ไม่แก้ environment variable: `SOCIAL_MULTI_ACCOUNT_ENABLED` ไม่ได้ตั้งไว้ จึงปิดอยู่ ทุกแพ็กยังเชื่อมได้ช่องทางละ 1 บัญชีเหมือนเดิม
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), เรียกโดยไม่ล็อกอิน `GET /posts`, `GET /social-connections` และ `PUT /social-connections/TIKTOK/active-accounts` ได้ 401, ไม่มี log error หรือ warning ถึง 09:14:48 UTC
- **ยังไม่ได้ทำ:**
  - ไม่ได้เปิดสวิตช์ ต้องให้เจ้าของอนุมัติก่อน และต้องลองด้วยบัญชีจริงว่าโปรไฟล์ PostPeer เดียวเก็บ 2 บัญชีของช่องทางเดียวกันได้ (ขั้นตอนอยู่ใน `docs/GO_LIVE.md`)
  - ไม่ได้สร้าง APK และไม่แตะ Production

## Deploy main `c3b33edb` (ไม่รับแจ้งหมดอายุของสมาชิกจากร้านค้าสำหรับบัญชีที่ลบแล้ว, PR #152) — 14 พฤศจิกายน 2026

- **ที่มา:** งานต่อจาก PR #149 ข้อความแจ้ง `EXPIRATION` จาก RevenueCat ไม่ได้ตรวจว่าบัญชี PostDee ยังอยู่ จึงสร้างแถว `ManagedUploadOwner` แบบ `ACTIVE` ของรหัสบัญชีที่ลบแล้วกลับขึ้นมาได้ หลังหลักฐานการลบถูกลบเมื่อครบ 1,092 วัน เจ้าของสั่ง "Fix it"
- **Source/CI:** main `c3b33edb930719b6592e8823c5a4eede29c0ffb5` (merge PR #152) มีไฟล์เหมือน head ของ PR `ebfafe803406ce02f488f3a6e8a084b0746b0b26` ทุกไฟล์ ซึ่งผ่าน Backend API ใน [CI 43572579975](https://github.com/NOI56/PostDeeMobile/actions/runs/43572579975) (Flutter Mobile ข้ามตามตั้งใจเพราะ PR แก้แค่ `apps/api/` กับเอกสาร); main ขยับสองครั้งระหว่างงาน (PR #153 และ PR #150) จึงนำ main เข้ามาใน branch สองครั้งและให้ CI รันใหม่ทุกครั้ง; ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ
- **Deploy:** [`dep-dbs14non74is738iqpo0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbs14non74is738iqpo0) Live 14:50:24 น. / 07:50:24 UTC (ก่อนหน้าคือ `dep-dbs0brrrjlhs73cqdm3g` ที่ `139c6ce5`); "No pending migrations to apply." ไม่แก้ environment variable; commit นี้มีงานแอปของ PR #150 ด้วย แต่ไม่ได้แก้โค้ด API
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินได้ 401, `POST /billing/revenuecat/webhooks` ไม่มี token ได้ 401, publishing guard ผ่าน, ไม่มี log error หรือ warning ถึง 07:50:47 UTC
- **ยังไม่ได้ทำ:** ไม่ได้ส่ง webhook จริงจาก RevenueCat มาทดสอบบน Staging (พฤติกรรมใหม่ตรวจด้วยเทสต์แล้ว) ไม่ได้สร้าง APK และไม่แตะ Production

## ติดตั้ง APK 12165 (PR #150 ยังไม่ merge: ปกเป็นเฟรมที่เลือกอย่างเดียว) — 14 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งเอาระบบแต่งปก (ข้อความ ฟอนต์ สี ตำแหน่ง) ออกและเหลือแค่เลือกเฟรม ([PR #150](https://github.com/NOI56/PostDeeMobile/pull/150)) แล้วสั่ง "ติดตั้งลง Pixel_8" ก่อน merge
- **Source:** branch `claude/cover-frame-only` head **`3db8c51b`** ใน `.worktrees/cover-frame-only` = งานของ PR #150 (`f54c0d4a` โค้ด + `a093ffc6` เอกสาร) รวมกับ main `e84a1a88` (merge แล้วไม่มีไฟล์ชน); `git merge-base --is-ancestor origin/main HEAD` ผ่านหลัง build และ `origin/main` ยังเป็น `e84a1a88`; ไฟล์ใน `apps/mobile` เหมือน `a093ffc6` ทุกไฟล์ (main ใหม่มีแต่ API และเอกสาร); ไม่มีไฟล์แอปที่ยังไม่ commit นอกจาก `windows/flutter/generated_plugin*` ที่ `pub get` สร้าง (ไม่อยู่ใน APK Android)
  - APK ชุดแรก build จาก `a093ffc6` ไม่ได้ติดตั้ง เพราะ main เดินไปเป็น `139c6ce5` ระหว่าง build จึง merge main แล้ว build ใหม่
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12165** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8165`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,158,185 bytes, SHA-256 **`7bb9d6dcb03fbadd029c1b280d8aeaff83bc14b1ce20e22b9e530d1fcb9d1722`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12164 → 12165, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume; APK ที่ถูกแทนคือ 12164 (SHA-256 `584e4181…`)
- **ก่อนติดตั้ง:** ไม่มี Claude session อื่นทำงานอยู่; แอปเปิดค้างที่หน้าสร้างโพสต์ที่ยังว่าง (ไม่ได้เลือกคลิป ไม่มีข้อมูลค้าง) มีคนเลื่อนหน้านั้นราว 06:59 น. (เวลาเครื่อง) แล้วไม่มีการแตะต่อราว 2.7 นาทีก่อนติดตั้ง
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, JSON 86, draft manifest **45** และ md5 รวมของ manifest (`a68df673…`) เท่ากันก่อนติดตั้ง หลังติดตั้ง และหลังตรวจ; จำนวนไฟล์ 174 → 175 หลังตรวจ (manifest ไม่เปลี่ยน)
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปเข้าหน้าหลัก (ล็อกอินอยู่ แถบ STAGING แพ็กเกจ Pro เหลือ 798 เครดิตโพสต์) → สร้างโพสต์ → เลือกคลิปทดสอบ 8 วินาทีจากคลังภาพ ปุ่มขึ้นว่า "เลือกหน้าปก" → หน้า "เลือกหน้าปก" มีแค่ภาพตัวอย่าง แถบเลื่อนเลือกเฟรม กล่อง "การรองรับหน้าปก" 4 บรรทัดตามข้อความใหม่ และปุ่ม "ใช้หน้าปกนี้" ไม่มีช่องข้อความ ฟอนต์ สี หรือตำแหน่ง → เลือกเฟรมราว 3.97 วินาที กด "ใช้หน้าปกนี้" ขึ้น "กำลังสร้างหน้าปก..." แล้วกลับมาที่หน้าสร้างโพสต์พร้อม "บันทึกหน้าปกแล้ว", ปุ่ม "เปลี่ยนหน้าปก" และ "เลือกเฟรมที่ 00:03" ภาพตัวอย่างเป็นเฟรมนั้นโดยไม่มีข้อความเพิ่ม → กดปิดแล้วเลือก "ออกโดยไม่บันทึก" (ไม่ได้บันทึกร่าง ไม่ได้ส่งโพสต์ ไม่ใช้เครดิต)
  - ภาพอยู่ที่ `artifacts/cover-frame-only-2026-11-14/device/` ใน root checkout (`01-…` ถึง `12-…`)
- **ยังไม่ได้ตรวจ:** ฉบับร่างเก่าที่เคยใส่ข้อความบนปก (ไม่ได้เปิดฉบับร่างของเจ้าของ), ภาษาอื่นนอกจากไทยบนเครื่อง, โหมดมืด, การส่งโพสต์จริงและปกที่ไปถึงแต่ละช่องทาง, มือถือจริง
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้; ไม่ได้แตะ Production

## Deploy main `139c6ce5` (ลบหลักฐานการลบบัญชีอัตโนมัติหลัง 1,092 วัน, PR #149) — 14 พฤศจิกายน 2026

- **ที่มา:** ร่างนโยบายความเป็นส่วนตัว หัวข้อ 8 สัญญาว่าเก็บหลักฐานการลบบัญชีไม่เกิน 3 ปี แต่ยังไม่มีอะไรลบให้ เจ้าของสั่งให้ทำก่อนเผยแพร่ ("เริ่มทำพวกนี้ก่อน")
- **Source/CI:** main `139c6ce5a1cb84401e139f1b8660d167efe3fa02` (merge PR #149) มีไฟล์เหมือน head ของ PR `d772c6dc98f7aa7c2e4774efc82e8493939bb79c` ทุกไฟล์ ซึ่งผ่าน Backend API ใน [CI 43568051144](https://github.com/NOI56/PostDeeMobile/actions/runs/43568051144) (Flutter Mobile ข้ามตามตั้งใจเพราะแก้แค่ `apps/api/` กับเอกสาร); ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ
- **Deploy:** [`dep-dbs0brrrjlhs73cqdm3g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbs0brrrjlhs73cqdm3g) Live 13:57:10 น. / 06:57:10 UTC (ก่อนหน้าคือ `dep-dbrve1ui0phs73bmdltg` ที่ `be4a9915`); "33 migrations found", "No pending migrations to apply." ไม่มี migration ใหม่และไม่แก้ environment variable
- **ตรวจ:** `/health` 200, `/ready` 200 (database และ queue `ok`, `Cache-Control: no-store`), `GET /posts` ไม่ล็อกอินได้ 401, publishing guard ผ่าน; รอบลบครั้งแรกรันหนึ่งนาทีหลังเริ่ม (ราว 06:58 UTC) ไม่มี log error หรือ warning ถึง 06:58:55 UTC และไม่มีบรรทัด "Deletion evidence pruned" เพราะยังไม่มีหลักฐานที่เก่าถึง 1,092 วัน
- **ยังไม่ได้ทำ:** ไม่ได้ทดสอบการลบจริงบน Staging (ไม่มีข้อมูลเก่าพอ; การลบที่ขอบเวลาตรวจด้วยเทสต์หน่วยและเทสต์ PostgreSQL แบบ opt-in แล้ว) ไม่ได้สร้าง APK เพราะแอปไม่ได้เปลี่ยน และไม่แตะ Production

## ทดสอบลบบัญชีผ่านปุ่มในแอปบน Staging แล้วปิดกลับ — 14 พฤศจิกายน 2026

- **ที่มา:** ร่างนโยบายความเป็นส่วนตัวสัญญาว่าผู้ใช้ลบบัญชีได้ แต่ระบบปิดการลบไว้ทุกที่ การทดสอบเมื่อ 26 ต.ค. ยังไม่ครอบคลุมการลบไฟล์จริงในที่เก็บไฟล์ การตัดการเชื่อมโซเชียล และการกดผ่านแอป เจ้าของสั่ง "เริ่มเรื่องลบบัญชี" และ "อนุมัติแผนนี้" (เฉพาะ Staging) ไม่มีบัญชีโซเชียลสำรอง จึงทดสอบเท่าที่ได้ และหลังทดสอบสั่ง "ปิดกลับ"
- **เตรียม:** เพิ่มบทบาท Firebase Authentication Admin ให้ `postdee-admin-verifier` ในโปรเจกต์ Firebase ของ Staging (เจ้าของขอให้ทำใน Chrome ของเจ้าของ); ตั้ง `FIREBASE_AUTH_DELETE_ENABLED=true` และ `UPLOAD_PROTOCOL_MODE=multipart` บน `postdee-api-staging` แล้ว deploy [`dep-dbrv0dtg1s2s73dn59mg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbrv0dtg1s2s73dn59mg) ที่ main `be4a9915` (โค้ด API เหมือน `19ff902f` ทุกไฟล์) Live 12:24:29 น. / 05:24:29 UTC; เปิดได้ปกติ จึงยืนยันว่ากุญแจ Firebase ของ Staging มีอยู่
- **เครื่องทดสอบ:** เครื่องจำลองตัวที่สอง `PostDee_Pixel_7_API_34` (`emulator-5556`) ติดตั้ง APK 12164 (SHA-256 `584e4181…` จาก main `95949ddc`) แบบติดตั้งใหม่ ไม่ใช้ Pixel_8 และไม่แตะบัญชีหลัก
- **บัญชีทดสอบ:** บัญชีที่ล็อกอินด้วย Google ซึ่งยังไม่มีข้อมูลใน PostDee (Basic ฟรี ไม่มีช่องทางที่เชื่อม) ตรวจอีเมลในแท็บ Account ก่อนลบทุกครั้ง ระหว่างเตรียมเคยล็อกอินผิดเป็นบัญชีหลักของเจ้าของครั้งหนึ่ง ซึ่งจับได้จากการตรวจนี้และไม่ได้ลบอะไร
- **ก่อนลบ:** บัญชีทดสอบใส่โลโก้ PNG และเผยแพร่หน้าลิงก์ร้าน `/p/pddeltest1114`; หน้าเว็บตอบ 200 และ `/p/pddeltest1114/images/logo` ตอบ 200 `image/png` 3,670 bytes (ไฟล์อยู่ใต้ `uploads/<owner>/` แบบเดียวกับวิดีโอ)
- **ลบ:** กด Delete account ครั้งแรก แอปปฏิเสธด้วยข้อความ "Sign out and sign in again, then delete your account within 5 minutes" (ตัวป้องกันการล็อกอินเก่าทำงาน); ออกจากระบบ ล็อกอินใหม่ แล้วกด "Delete account permanently" เมื่อ 12:48:17 น. / 05:48:17 UTC แอปกลับไปหน้าล็อกอิน
- **หลังลบ:** หน้าลิงก์ร้านและรูปโลโก้ตอบ 404; ในคอนโซล Firebase ของ Staging ไม่มีบัญชีทดสอบแล้ว ส่วนบัญชีหลักของเจ้าของยังอยู่ครบ; log ของ Render ไม่มี error หรือ warning
- **ปิดกลับ:** ตั้ง `FIREBASE_AUTH_DELETE_ENABLED=false` และ `UPLOAD_PROTOCOL_MODE=dual` แล้ว deploy [`dep-dbrve1ui0phs73bmdltg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbrve1ui0phs73bmdltg) ที่ `be4a9915` Live 12:53:35 น. / 05:53:35 UTC; "No pending migrations", publishing guard ผ่าน, `/health` 200, `/ready` 200 (database/queue `ok`), `/posts` และ `DELETE /account` แบบไม่ล็อกอินตอบ 401; ถอดบทบาท Firebase Authentication Admin ออกแล้ว เหลือ Firebase Authentication Viewer และ Firebase Cloud Messaging API Admin เหมือนก่อนทดสอบ
- **ยังไม่ได้พิสูจน์:** การตัดการเชื่อมบัญชีโซเชียลที่ผู้ให้บริการเชื่อมต่อตอนลบ (ไม่มีบัญชีโซเชียลสำรอง), การลบคลิปวิดีโอ (ครั้งนี้เป็นไฟล์รูปใต้พื้นที่เดียวกัน) และการลบบนมือถือจริง; Production ไม่ได้แตะ
- **ค้างอยู่บนเครื่องจำลอง Pixel 7:** บัญชี Google ของเจ้าของ 2 บัญชีถูกเพิ่มไว้ระดับเครื่อง และแอป Staging ยังติดตั้งอยู่ (ไม่ได้ล็อกอิน); ภาพหน้าจออยู่ที่ `artifacts/account-deletion-2026-11-14/` ใน root checkout

## ติดตั้ง APK 12164 (main `95949ddc`: รูปตัวอย่างในหน้ารายละเอียดโพสต์) — 14 พฤศจิกายน 2026

- **ที่มา:** PR #137 (เก็บภาพที่เลื่อนมาจากหน้าหลักไว้ในช่องตัวอย่างของหน้ารายละเอียดโพสต์จนกว่าเฟรมของหน้านั้นจะพร้อม) merge เป็น main `95949ddc` เจ้าของสั่ง "เริ่มเลย" ให้ติดตั้งรุ่นถัดไปหลัง PR #137 เข้า main
- **Source:** exact main **`95949ddc`** ใน worktree ใหม่ `.worktrees/apk-12164` แบบ detached; ต่างจาก APK 12163 (`0f79fd0a`) ฝั่งแอปเฉพาะ `post_video_thumbnail.dart` และเทสต์ของ PR #137; fetch ซ้ำก่อนติดตั้ง `origin/main` ยังเป็น commit เดียวกัน
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12164** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8164`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`, 133,158,221 bytes, SHA-256 **`584e4181b52417f878c817148e08265bb37e5a29ae29b39f68e98b988e636d18`** ตรงกับ APK บนเครื่องหลังติดตั้งและหลังตรวจ
  - `Invoke-PostDeeAndroidApkUpdate`: 12163 → 12164, UID **10197**, internal volume เดิม
- **ก่อนติดตั้ง:** ไม่มี Claude session ใดทำงานอยู่, เครื่องอยู่ที่หน้าแรกของ Android (แอปถูกปิด) และไม่มีการแตะเครื่องราว 4 นาที
- **รักษาข้อมูล:** `files/` 2,265,328 KB, `app_flutter/` 108,528 KB, 146 ไฟล์, JSON 85, draft manifest **45** และ md5 รวมของ manifest ทั้งหมดเท่ากันก่อนและหลังติดตั้ง และหลังตรวจบนเครื่อง; ไฟล์ที่เปลี่ยนมีเฉพาะไฟล์ session ของ Crashlytics/Firebase และ `profileInstalled`
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะ):** หน้าหลักไม่มีแถบสีเทาด้านบน (งาน PR #135 ยังอยู่); แตะแถวโพสต์ล่าสุดเพื่อเปิดรายละเอียดโพสต์ (อ่านอย่างเดียว ไม่แก้ ไม่ลบ ไม่ส่ง) แล้วจับภาพสามช่วง: ราว 1.5 วินาทีหลังแตะ ช่องตัวอย่างยังเป็นกรอบว่างพร้อมปุ่มเล่น (แถวในหน้าหลักเองก็เป็นกรอบว่าง จึงไม่มีภาพให้เลื่อนมา) และราว 4 วินาทีหลังแตะ เฟรมของคลิปขึ้นแทนแล้ว ต่างจาก APK 12160 ที่ช่องตัวอย่างว่างนานอย่างน้อย 3 วินาทีจนกดกลับ
  - หมายเหตุ: ตั้งใจแตะแถว YouTube แถวแรก แต่การ์ด "ทำโพสต์ต่อ" โหลดเสร็จและดันรายการลงก่อนแตะเล็กน้อย จึงเปิดแถว TikTok แถวที่สองแทน ไม่มีผลต่อข้อมูล
  - ภาพอยู่ที่ `artifacts/age-confirmation-2026-11-14/device/` ใน root checkout (`08-…` ถึง `10-…`)
- **ยังไม่ได้ตรวจ:** กรณีที่แถวในหน้าหลักมีรูปปกจริงแล้วเลื่อนเข้าไป (บัญชีนี้ไม่มีโพสต์ที่แสดงรูปปกในหน้าหลักขณะตรวจ), โหมดมืด, มือถือจริง
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ Staging ยังเป็น main `19ff902f`; ไม่ได้แตะ Production

## ติดตั้ง APK 12163 (main `0f79fd0a`: สีแถบระบบของหน้าก่อนเข้าแอป) — 14 พฤศจิกายน 2026

- **ที่มา:** PR #135 ให้หน้าโหลด หน้าล็อกอิน หน้ายืนยันอายุ และหน้าแนะนำการใช้งาน ตั้งสีแถบระบบเอง และให้หน้าหลักขอแถบสถานะแบบโปร่งใส หลัง APK 12160 พบว่าหน้ายืนยันอายุมีแถบสถานะสีเทาและแถบนำทางสีดำ เจ้าของสั่ง "รอ PR #137 ก่อน" แล้วสั่ง "ติดตั้งเมื่อเครื่องว่าง" หลังทราบว่าเครื่องเปลี่ยนเป็น APK 12162 ของ session อื่นแล้ว (debug จาก main `78933945` ไม่มีงานของ PR #137 และ PR #135)
- **Source:** exact main **`0f79fd0a`** (มี PR #135 = `807c400f`, PR #136 และ PR #140) ใน worktree ใหม่ `.worktrees/apk-system-bars` แบบ detached; fetch ซ้ำก่อนติดตั้ง `origin/main` ยังเป็น commit เดียวกัน; PR #137 ยังไม่ merge จึงไม่อยู่ในรุ่นนี้
  - CI ของ PR #135 บน head สุดท้าย `f68c0c41` ([43554450743](https://github.com/NOI56/PostDeeMobile/actions/runs/43554450743)) จบผ่านทั้งสองงานหลัง merge; `flutter test` เต็มชุดในเครื่องบนโค้ดที่ merge ผ่าน **6,616 ข้าม 17 ไม่ผ่าน 0**
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12163** (`build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8163`), package `com.postdee.postdee_mobile.staging`, label "PostDee Staging", Pixel_8 / `emulator-5554`, ขนาด 133,158,221 bytes, SHA-256 **`bce78b9cf5a521438b921946857497d608ebca2d051e41913146385dae201d87`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังเปิดแอป
  - `Invoke-PostDeeAndroidApkUpdate`: 12162 → 12163, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume; APK ที่ถูกแทนคือ 12162 (debug, SHA-256 `5763f8303a68e9b7…`, ติดตั้ง 11:09 น. โดย session อื่น)
- **ก่อนติดตั้ง:** ไม่มี Claude session ใดทำงานอยู่, ไม่มีงานควบคุมเครื่องอัตโนมัติ, หน้าจออยู่ที่หน้าหลัก; ตอน 11:44 น. เครื่องแสดงโพสต์ทดสอบตั้งเวลาของงานตั้งเวลาแยกช่องทาง จึงรอจนโพสต์นั้นถึงเวลาและ session นั้นหยุด (ครั้งสุดท้ายที่มีการแตะเครื่องคือราว 11:48 น.)
- **รักษาข้อมูล:** `files/` **2,265,328 KB**, `app_flutter/` 108,528 KB, 146 ไฟล์, JSON **85**, draft manifest **45** เท่ากันก่อนและหลังติดตั้ง และ md5 รวมของ JSON เท่าเดิมหลังติดตั้ง; หลังเปิดแอปเปลี่ยนเฉพาะ `com.crashlytics.settings.json` และ manifest ล่าสุดยังลงเวลา 01:00 น. วันที่ 14 พ.ย. (ก่อนติดตั้ง); `/data` ว่าง 1.7 GB
- **ตรวจบนเครื่อง (เปิดแอปใหม่แบบ cold start ไม่แตะในแอป):** หน้าโหลดเป็นสีขาวเต็มจอรวมแถบบนและแถบล่าง และหน้าหลักไม่มีแถบสีเทาด้านบนอีก แถบนำทางด้านล่างเป็นสีเดียวกับแถบเมนู; ภาพอยู่ที่ `artifacts/age-confirmation-2026-11-14/device/` ใน root checkout (`02-…` ก่อน, `05-…` และ `06-…` หลัง)
- **ยังไม่ได้ตรวจ:** หน้ายืนยันอายุ หน้าล็อกอิน และหน้าแนะนำการใช้งานบนเครื่อง (บัญชีบนเครื่องยืนยันอายุแล้วและล็อกอินอยู่ จึงไม่ขึ้นหน้าเหล่านี้; ตรวจด้วย widget test เท่านั้น), โหมดมืด, มือถือจริง
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ Staging ยังเป็น main `19ff902f`; ไม่ได้แตะ Production

## ติดตั้ง APK 12160 (main `172ebcb0`: ปุ่มบุ๋ม โมชั่นต่อเนื่อง หน้าโหลดแบบโครงร่าง และหน้ายืนยันอายุ) — 14 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง "ลงบน Pixel_8 ให้เลย" หลัง PR #122 (ปุ่มบุ๋มและโมชั่นต่อเนื่อง) และ PR #130 (หน้าโหลดแบบโครงร่าง) เข้า main ก่อนติดตั้งพบว่าเครื่องมี APK 12158 ของงาน PR #129 (ยังไม่ merge) และงานนั้นสร้าง APK ทดแทนรอไว้ จึงถามเจ้าของก่อน และเจ้าของสั่ง "ติดตั้งทับเลย"
- **Source:** exact main **`172ebcb0d7eb7062b7a8e353aeca1967270b963f`** (merge PR #130) ใน worktree `.worktrees/main-apk` แบบ detached; fetch ซ้ำก่อนติดตั้ง `origin/main` ยังเป็น commit เดียวกัน
  - PR #122 และ PR #130 merge ก่อน CI ฝั่งแอปบน head สุดท้ายจบ ตามคำสั่งเจ้าของ หลัง `flutter test` เต็มชุดในเครื่องผ่าน (6,435 และ 6,504 ข้าม 17 ไม่ผ่าน 0) และ `flutter analyze` ไม่พบปัญหา
- **APK ที่ติดตั้ง:** guarded **profile x86_64 รุ่น 12160** (`postdee-staging.ps1 -Command build-profile-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8160`, ABI offset 4000), package `com.postdee.postdee_mobile.staging`, label "PostDee Staging", Pixel_8 / `emulator-5554`
  - ขนาด 133,027,021 bytes, SHA-256 **`119d4f753df1ec5c4b50866e862c4e30687d3e934a863ee653b376dcffad2106`** ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังเปิดแอป
  - ใช้ profile เพราะ APK บนเครื่องก่อนหน้าเป็น profile อยู่แล้ว และงานรอบนี้เป็นเรื่องจังหวะการกดกับการเคลื่อนไหว
  - ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate`: 12158 → 12160, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume
  - APK ที่ถูกแทนคือ 12158 (SHA-256 `99abbd67be08addd03f52aecafa94d83c98cb0889be3cb238cc9449b3aa9d0b4`, ติดตั้ง 01:56 น. โดยงาน PR #129) **วงกลมสีเขียวหลังแท็บล่างจึงกลับมาบนเครื่อง จนกว่า PR #129 จะเข้า main และมีการติดตั้งรุ่นถัดไป** รุ่นถัดไปต้องใช้ build number สูงกว่า 8160
- **รักษาข้อมูล:** ก่อนและหลังติดตั้งเท่ากันทุกค่า: `files/` **2,265,328 KB**, `app_flutter/` 107,360 KB, ไฟล์ใน `files/` 146 ไฟล์, draft manifest **45 ไฟล์**, JSON **85 ไฟล์** (md5 รวมของทุกไฟล์ `8f71964f9d662329ab0b9e4556ec232a` เท่าเดิม); พื้นที่ว่าง `/data` 1.95 GB → 1.82 GB
- **ตรวจบนเครื่อง:** ก่อนติดตั้งดูภาพหน้าจอ (หน้าหลัก ล็อกอินอยู่ แพ็กเกจ Pro เชื่อม 2/4 ช่องทาง ไม่มีงานค้างบนจอ), load average 1.53, ไม่มีการแตะเครื่องมาราว 7 นาที และไม่มีงาน `run-as`/`uiautomator` ของ session อื่น; build กับ `flutter test` ไม่ได้รันซ้อนกัน
  - เปิดแอปหลังติดตั้ง: ขึ้นแถบ STAGING แล้วแสดงหน้า "ยืนยันอายุก่อนใช้งาน" ของ PR #123 ซึ่งเป็นครั้งแรกที่หน้านี้ขึ้นบน Pixel_8
  - สังเกตบนหน้านั้น: แถบนำทางของระบบด้านล่างเป็นสีดำ ต่างจากหน้าหลักที่เป็นสีพื้นของแอป ยังไม่ได้ตรวจสาเหตุ
- **ตรวจบนเครื่องรอบสอง (03:20 น. และ 06:41 ถึง 06:46 น.; ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เจ้าของสั่ง "กดแทนได้" จึงกด "ยืนยันว่าฉันอายุถึงเกณฑ์" แทนเจ้าของ แอปเข้าหน้าหลัก (ล็อกอินอยู่ แพ็กเกจ Pro เหลือ 800 เครดิตโพสต์) และเมื่อปิดแล้วเปิดใหม่เข้าหน้าหลักทันทีโดยไม่ถามซ้ำ
  - อัดวิดีโอหน้าจอสองช่วงแล้วแยกดูทีละเฟรม เก็บไว้ที่ `artifacts/pixel8-install-12160-2026-11-14/` (อยู่นอก repo)
  - **หน้าโหลดแบบโครงร่าง (PR #130):** กด "ดูทั้งหมด" เห็นโครงร่าง 6 แถวในกรอบของรายการ ตัวกรองอยู่ครบ แล้วรายการจริง 7 โพสต์มาแทนในตำแหน่งเดิม
  - **สลับแท็บแบบจาง (PR #122):** หน้าหลัก → ปฏิทิน → หน้าหลัก มีเฟรมที่หน้าปลายทางจางเข้าทั้งสองทาง
  - **แถวบุ๋ม (PR #122):** กดค้างแถวโพสต์ล่าสุด 0.7 วินาที แถวหดลงราว 3% (ขอบซ้ายของรูปขยับจาก 68 เป็น 82 px บนจอกว้าง 1080 px) ปล่อยแล้วเปิดรายละเอียดโพสต์ตามปกติ
  - **ข้อบกพร่องที่พบของ PR #122 (ยังไม่ได้แก้):** รูปโพสต์เลื่อนจากแถวในหน้าหลักไปถึงช่องตัวอย่างของรายละเอียดโพสต์ แต่เมื่อถึงที่แล้วช่องตัวอย่างกลับว่าง เหลือเพียงปุ่มเล่น นานอย่างน้อย 3 วินาทีจนกดกลับ เพราะหน้าปลายทางต้องโหลดเฟรมของตัวเองใหม่; widget test ใช้ตัวเล่นวิดีโอจำลองที่พร้อมทันทีจึงไม่เห็นอาการนี้
  - **อาการที่มีอยู่เดิม ไม่ได้มาจากรุ่นนี้:** แถบสถานะด้านบนเป็นแถบสีเทาตั้งแต่เปิดแอป (เหมือนภาพ APK 12151 ใน `artifacts/ui-review-2026-11-13/`; โค้ดที่ตั้งสีแถบสถานะไม่ได้ถูกแก้ตั้งแต่ก่อน PR #122); รูปปกฉบับร่างบนหน้าหลักกลายเป็นไอคอนเปล่าหนึ่งครั้งหลังสลับแท็บกลับมา และกลับเป็นปกติเมื่อสลับอีกรอบ (`HomeDraftThumbnail` เลิกพยายามเมื่อโหลดเฟรมไม่ทันใน 5 วินาที และไม่ลองใหม่); หลังเปิดรายละเอียดโพสต์ราวหนึ่งวินาที บรรทัด "ตรวจล่าสุด" โผล่ขึ้นมาดันเนื้อหาลง
  - หลังตรวจ: SHA-256 ของ APK บนเครื่องยังเป็นค่าเดิม, `files/` 2,265,328 KB, draft manifest 45 ไฟล์ และ JSON 85 ไฟล์เท่าเดิม; ไฟล์ที่เปลี่ยนหลังติดตั้งมีเฉพาะไฟล์ session ของ Crashlytics/Firebase (รวม `com.crashlytics.settings.json`) draft manifest ล่าสุดยังเป็นเวลาก่อนติดตั้ง
- **ยังไม่ได้ตรวจ:** จังหวะกดของปุ่มชนิดอื่น (ปุ่มเต็มความกว้าง ชิป ปุ่มไอคอน แถบเมนูล่าง) ไม่ได้จับภาพ; ป้ายสถานะที่จางเปลี่ยน และแถวฉบับร่างที่หุบเมื่อลบ ไม่ได้ลอง (ไม่แก้หรือลบฉบับร่างบนเครื่อง); หน้าโหลดของรายละเอียดโพสต์ที่เปิดจากแจ้งเตือน และของแชตกับทีมงาน; โหมดมืด ภาษาอื่น และมือถือจริง
- **API/Production:** ไม่มีการ deploy และไม่มี environment variable ถูกแก้ Staging ยังเป็น main `19ff902f` ซึ่ง `apps/api` เหมือน main นี้ทุกไฟล์; ไม่ได้แตะ Production

## ยืนยันอายุหลังล็อกอิน (PR #123) — API Live บน Staging — 14 พฤศจิกายน 2026

- **ที่มา:** ร่างข้อกำหนดการใช้บริการจำกัดให้ใช้ได้เฉพาะผู้บรรลุนิติภาวะ (อย่างน้อย 18 ปี; ในไทย 20 ปี) แต่แอปไม่เคยถาม เจ้าของสั่ง "เริ่มเลย" เมื่อ 13 พ.ย. 2026 ให้ทำหน้ายืนยันอายุเป็นงานแรกของการปิดช่องว่างระหว่างร่างเอกสารกับระบบ งานนี้คือ [PR #123](https://github.com/NOI56/PostDeeMobile/pull/123): ผู้ใช้ที่ล็อกอินแล้วยืนยันครั้งเดียวว่าอายุถึงเกณฑ์ (ไม่ถามวันเกิด) ก่อน onboarding และตัวแอป ครบ 4 ภาษา และเซิร์ฟเวอร์เก็บเวลาที่ยืนยันใน `User.ageConfirmedAt` ผ่าน `GET`/`POST /account/age-confirmation`
- **Source/CI:** merge เป็น main **`19ff902fe8eb73145bee3df3775a25a1ef90d837`** เมื่อ 02:40:34 น. วันที่ 14 พ.ย. / 19:40:34 UTC วันที่ 13 พ.ย. 2026 มีไฟล์ตรงกับ head `ec98c080db2b301621f074498fabf7be7e54dafb` ทุกไฟล์ (`git diff --name-only` ไม่มีรายการ) และก่อน merge `main` (`2aaf20f3`) ไม่มีอะไรที่ PR ยังไม่มี
  - **merge ก่อน CI ฝั่งแอปจบ ตามคำสั่งเจ้าของ ("Merge เลยตอนนี้"):** ใน [CI 43491833672](https://github.com/NOI56/PostDeeMobile/actions/runs/43491833672) บน head นี้ งาน Backend API ผ่านแล้ว ส่วนงาน Flutter Mobile ยังรันอยู่ตอน merge และตอน deploy
  - ตรวจในเครื่องบน `ec98c080`: `flutter analyze` ไม่พบปัญหา และ `flutter test` เต็มชุดผ่าน **6,494 ข้าม 17 ไม่ผ่าน 0**
  - `main` ขยับสี่ครั้งระหว่างงาน (PR #120, #121, #124 ถึง #128 และ #122) จึงนำ `main` เข้ามาใน branch สี่ครั้ง; CI รอบที่จบสมบูรณ์รอบเดียวคือ [43454816594](https://github.com/NOI56/PostDeeMobile/actions/runs/43454816594) บน `984d0bf9` (ผ่านทั้งสองงาน แต่ใช้เป็นหลักฐานของโค้ดที่ merge ไม่ได้) รอบบน `dbb9644f` และ `f8250d30` ถูกยกเลิกเมื่อ head เปลี่ยน
  - PR #122 เพิ่มกฎว่าปุ่มที่มีพื้นหรือขอบต้องอยู่ใน `PostDeePressFeedback` จึงห่อปุ่มสองปุ่มและเมนูภาษาของหน้ายืนยันอายุ
  - ภาพเรนเดอร์ offline ขนาด 412x915 พบว่าพื้นหลังไล่สีหยุดใต้ปุ่มสุดท้าย (สูง 702 จาก 915) แก้ให้เต็มจอใน `ec98c080` พร้อมเทสต์ที่ล้มก่อนแก้ ภาพ 4 ภาษาทั้งโหมดสว่างและมืดอยู่ที่ `artifacts/age-confirmation-2026-11-14/` ใน root checkout (ไม่ได้อยู่ใน Git)
- **ตรวจฐานข้อมูลในเครื่องก่อน deploy:** CI ตรวจ Prisma แค่ `validate` จึงรัน `prisma migrate deploy` กับ schema ชั่วคราวบน PostgreSQL 18.1 ในเครื่อง: ใช้ครบ **33 migrations** และคอลัมน์ `ageConfirmedAt` เป็น `timestamp` ที่ว่างได้ จากนั้นรัน `createPrismaUserRepository` ตัวจริงกับ schema นั้น 3 กรณีผ่านหมด (ยืนยันครั้งแรกถูกเก็บและไม่ถูกทับ, ยืนยันพร้อมกันสองคำขอได้เวลาเดียวกัน, ผู้ใช้ที่ไม่มีอยู่ถูกปฏิเสธ) แล้วลบ schema ชั่วคราวและไฟล์เทสต์ชั่วคราว ไม่ได้แตะ schema `public` ของฐานข้อมูล dev
- **Deploy:** [`dep-dbrmh7p5efls73dcnol0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbrmh7p5efls73dcnol0) บน `postdee-api-staging` (`srv-d9bb72ojs32c739osa5g`) จาก exact main `19ff902f` เริ่ม **02:44:31 น. วันที่ 14 พ.ย. / 19:44:31 UTC วันที่ 13 พ.ย. 2026** และ Live **02:45:56 น. / 19:45:56 UTC** แทน `dep-dbrkavu1egvs73cl96gg` / `2a4c51b4`; ก่อนเริ่มอ่าน deploy ล่าสุดและ `origin/main` อีกครั้ง ไม่มีงานอื่นกำลัง deploy
  - ตั้งแต่ `2a4c51b4` ฝั่ง `apps/api` เปลี่ยนเฉพาะงานของ PR #123 (18 ไฟล์) หลักฐานของโค้ดที่ deploy คืองาน Backend API ที่ผ่านบน head เดียวกัน
- **ตรวจหลัง deploy (19:46 UTC):** HTTP อ่านอย่างเดียว ไม่สร้างหรือแก้ข้อมูล
  - `GET /health` ตอบ 200
  - `GET /ready` ตอบ 200 `{"status":"ok","service":"postdee-api","checks":{"database":"ok","queue":"ok"}}` พร้อม `Cache-Control: no-store`
  - `GET /posts` และ `GET /social-connections` แบบไม่ล็อกอิน ตอบ 401
  - `GET` และ `POST /account/age-confirmation` แบบไม่ล็อกอิน ตอบ 401; instance เก่าตอบ 404 จนถึง 19:45:58 UTC และ instance ใหม่ตอบ 401 ตั้งแต่ 19:46:05 UTC
- **Log/migration:** "33 migrations found", "Applying migration `20261113120000_user_age_confirmation`", "All migrations have been successfully applied.", "Social publishing startup: mode=enabled; publisher=postpeer; emptyBacklogGuard=enforced", "Social publishing activation guard passed", "PostDee API listening on port 10000"; ค้น log ระดับ error/warn ตั้งแต่เริ่ม deploy ไม่พบรายการ
- **ยังไม่ได้ทำ/พิสูจน์:** ไม่ได้ build หรือติดตั้ง APK และไม่ได้แตะ Pixel_8 จึงยังไม่มีใครเห็นหน้ายืนยันอายุบนเครื่องจริง (แอปที่ติดตั้งอยู่เป็นรุ่นก่อน PR #123 และไม่เรียกเส้นทางใหม่); ยังไม่ได้เรียก `GET`/`POST /account/age-confirmation` แบบล็อกอินบน Staging เพราะต้องใช้แอปที่ล็อกอินแล้ว; การยืนยันด้วยตัวเองไม่ใช่การพิสูจน์อายุ (คำถาม B2 ใน `docs/LEGAL_REVIEW_QUESTIONS.md`)
  - **อัปเดต 14 พ.ย. 2026 (09:15 น.):** หลังติดตั้ง APK 12160 และกดยืนยันบน Pixel_8 (ดูหัวข้อ APK 12160 ด้านบน) บันทึกยืนยันอายุของบัญชีในเครื่องมี `confirmedAt` 2026-11-13T20:20:37Z และ `recordedOnServer: true` ซึ่งแอปตั้งค่านี้เมื่อ `POST /account/age-confirmation` บน Staging ตอบสำเร็จเท่านั้น จึงถือว่าเส้นทางแบบล็อกอินใช้งานได้จริงแล้ว (อ่านค่าจากเครื่องอย่างเดียว ไม่ได้แตะหน้าจอ; เครื่องมืออ่าน log ของ Render ไม่แสดง request log จึงไม่มีหลักฐานฝั่ง log)
- **Environment/Production:** ไม่มี environment variable ถูกแก้ และไม่ได้แตะ Production (`postdee-api` ยัง suspended)

## ปรับคำแปลเวียดนาม/Filipino ตามบริบท — API Live และ APK 12155 ที่ยังไม่ติดตั้ง — 14 พฤศจิกายน 2026

- **Source/CI:** [PR #125](https://github.com/NOI56/PostDeeMobile/pull/125) ตรวจคำแปลทั้งสองภาษาครบ 2,032 runtime keys ใน 6 catalogs และปรับ 167 keys (เวียดนาม 98 ค่า, Filipino 126 ค่า) พร้อม shared labels, legal summaries และข้อความแจ้งย้ายบัญชี ดู [บันทึกการตรวจ](superpowers/plans/2026-11-13-vi-tl-copy-polish.md)
  - head `a343b41ee673c537fa1f3cec1692e8f0fa66cd5c` ผ่าน [CI 43464748806](https://github.com/NOI56/PostDeeMobile/actions/runs/43464748806) ครบทั้ง workflow ก่อน merge: Mobile **6,350 ผ่าน / 17 ข้าม**, API **4,304 ผ่าน / 88 ข้าม**, analyze/typecheck/build/Prisma/audit ผ่าน
  - main **`2a4c51b49a389aee38130c42a23893b7ef6ca2a6`** มีไฟล์ตรงกับ head ที่ผ่าน CI ทุกไฟล์; ตรวจ main และ deploy ล่าสุดอีกครั้งก่อนเริ่ม ไม่มีงานอื่นกำลัง deploy
- **Deploy:** [`dep-dbrkavu1egvs73cl96gg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbrkavu1egvs73cl96gg) บน `postdee-api-staging` (`srv-d9bb72ojs32c739osa5g`) จาก exact main `2a4c51b4` เริ่ม **00:14:39 น. วันที่ 14 พ.ย. / 17:14:39 UTC วันที่ 13 พ.ย. 2026** และ Live **00:16:08 น. / 17:16:08 UTC** แทน `dep-dbris1rm8hqs73d6a1d0` / `fae242ffe178784fcdf05eaecaeb3be9f96ec4c3`
- **ตรวจหลัง deploy:** HTTP อ่านอย่างเดียว **11 คำขอผ่าน**: `/health` 200, `/ready` 200 (database/queue `ok`, `Cache-Control: no-store`), `/posts` ไม่ล็อกอิน 401 และหน้าเว็บร้านค้าที่ไม่มีอยู่ตอบ 404 ตาม `th/en/vi/tl`, `fil-PH`, `vi-VN`, alias ที่ `q=0` และ weighted wildcard แบบมีช่องว่าง พร้อม `Vary: Accept-Language`/`no-store`; ไม่สร้างหรือแก้ข้อมูลลูกค้า ส่วน published HTML/owner content/CSP ผ่าน compiled HTTP fixture ในเครื่อง **16 คำขอ**
- **Log/migration:** พบ 32 migrations และ `No pending migrations to apply`, startup publishing guard ผ่าน, API ฟัง port 10000; query application error ในช่วง deploy ไม่พบรายการ ไม่มี schema, dependency, environment variable หรือ Production ถูกแก้
- **APK ที่เตรียม:** guarded **profile x86_64 รุ่น 12155** (`--build-number=8155` + ABI offset 4000), source `6efcb04784d41b501f8413ba2070c9dd444baeaa`, package `com.postdee.postdee_mobile.staging`, **132,895,809 bytes**; SHA-256 **`3c4bc1a17da0929ce2abbc23cdf2af91f81e0d4da6f4419c216f6bb0a57599a8`**
  - build จาก checkout สะอาดหลัง fetch และยืนยัน main `13de57abadf39efab21e16e0c74efdc55eb81af2` เป็น ancestor; commit ถัดมาแก้เฉพาะ test/docs และ Mobile runtime/build inputs ตรงกับ main `2a4c51b4`
  - ตรวจ package/รุ่น/ลายเซ็น, AOT/Anuphan fonts, คำแปลใหม่ใน binary และ Firebase Staging `project-798caf7e-85b8-45e3-af7`; helper ตรวจ Staging API/Auth/mock/banner/Test Store billing แล้ว Sentry/experimental hooks ปิด ไม่คัดลอกหรือแสดง key
  - APK แบบ read-only พร้อม `build-receipt.json` และ `staging-locale-smoke-2a4c51b4.json` อยู่ใต้ `D:/PostDeeMobile/.tools/task-artifacts/vi-tl-copy-polish/6efcb04784d41b501f8413ba2070c9dd444baeaa/`
- **ยังไม่ได้ติดตั้ง/พิสูจน์:** ไม่ใช้เครื่องร่วม ไม่แตะ login/drafts/UID/volume; ไม่มี native device/iOS acceptance, OS push, เจ้าของภาษาตรวจรับ, live AI/การโพสต์หรือซื้อด้วยบัญชีจริง และไม่ได้อัปโหลด store หรือเปิดประเทศเพิ่ม การตรวจภาษาเป็น model-assisted editorial review

## ภาษาเวียดนาม/Filipino — API Live และ APK 12154 ที่ยังไม่ติดตั้ง — 13 พฤศจิกายน 2026

- **Source/CI:** [PR #120](https://github.com/NOI56/PostDeeMobile/pull/120) เพิ่มภาษา UI, push และหน้าเว็บร้านค้า รวมเป็น main `0cf486163a4219f1e2575172a0641d13f3980b3c` ซึ่งมีไฟล์ตรงกับ head `8163aa1784f2eec34b244eda19ee45b44cb1f33e` ทุกไฟล์; [CI 43444910617](https://github.com/NOI56/PostDeeMobile/actions/runs/43444910617) จบสำเร็จทั้งสองงานก่อน merge: Mobile **6,330 ผ่าน / 17 ข้าม**, API **4,291 ผ่าน / 88 ข้าม** พร้อม analyze/typecheck/build/Prisma/audit ผ่าน
- **พบและแก้ระหว่างตรวจ Staging:** deploy แรก [`dep-dbrijc0u01pc73bc75m0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbrijc0u01pc73bc75m0) เป็น Live จาก `0cf48616` เมื่อ 22:17:35 น. / 15:17:35 UTC แต่ header แบบ .NET ที่มีช่องว่างหลัง `;` ทำให้ตัวอ่านภาษาเดิมอ่านค่าน้ำหนักผิด จึงแก้ด้วย [PR #121](https://github.com/NOI56/PostDeeMobile/pull/121) โดยไม่เปลี่ยน request ต้นฉบับหรือกฎเลือกภาษา ดู [บันทึก header](superpowers/plans/2026-11-13-store-language-header-whitespace.md)
  - head `2e291259413cfcb374fec9291e3b2ce320646d56` ผ่าน [CI 43453328132](https://github.com/NOI56/PostDeeMobile/actions/runs/43453328132) ก่อน merge เป็น `fae242ffe178784fcdf05eaecaeb3be9f96ec4c3`; merge มีไฟล์ตรงกับ head ทุกไฟล์ Backend API ผ่าน ส่วน Flutter Mobile ข้ามตามกฎ API-only (`mobile=false`)
  - API ชุดแก้ผ่าน **4,303 / ข้าม 88**, route localization **68**, compiled HTTP smoke **16**; typecheck/build/Prisma/seed-config TypeScript ผ่าน ไม่มี migration, dependency, environment หรือ Mobile เปลี่ยน
- **Deploy ที่ Live ล่าสุด:** [`dep-dbris1rm8hqs73d6a1d0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbris1rm8hqs73d6a1d0) บน `postdee-api-staging` (`srv-d9bb72ojs32c739osa5g`) จาก exact main **`fae242ffe178784fcdf05eaecaeb3be9f96ec4c3`** เริ่ม **22:34:31 น. / 15:34:31 UTC** และ Live **22:36:01 น. / 15:36:01 UTC**; deploy ก่อนหน้าคือ `dep-dbrijc0u01pc73bc75m0` / `0cf48616`
- **ตรวจหลัง deploy:** HTTP อ่านอย่างเดียว **11 คำขอผ่าน** ได้แก่ `/health` 200, `/ready` 200 (database/queue `ok`, `Cache-Control: no-store`), `/posts` ไม่ล็อกอิน 401 และ 404 หน้าเว็บร้านค้าครบ `th/en/vi/tl`, `fil-PH`, `vi-VN`, alias ที่ `q=0` และ weighted wildcard รูปแบบ .NET พร้อม `Vary: Accept-Language`/`no-store`; ไม่สร้างหรือแก้โปรไฟล์ลูกค้าบน Staging ส่วน published HTML/owner content/CSP ตรวจผ่าน compiled fixture ในเครื่อง
- **Log/migration:** พบ 32 migrations และ `No pending migrations to apply`, publishing startup guard เดิมผ่าน, API ฟัง port 10000; query application error ในช่วง deploy ชุดแก้ไม่พบรายการ ไม่มี environment variable หรือ Production ถูกแก้
- **APK ที่เตรียม:** guarded **profile x86_64 รุ่น 12154** (`--build-number=8154` + ABI offset 4000), source `8163aa17`, package `com.postdee.postdee_mobile.staging`, **132,895,809 bytes**; SHA-256 **`034f5c9abbd86539da4541e08f3c4311ad5e5f43695614ba163d4cda751cceea`** ตรวจ package/รุ่น/ลายเซ็นและ Firebase resource แล้ว Mobile ทุกไฟล์ตรงกับ main `fae242ff`
  - API Staging, Firebase `project-798caf7e-85b8-45e3-af7` (Auth เปิด/mock ปิด), Staging banner และ RevenueCat Test Store ผ่าน helper guard; Sentry/experimental hooks ปิด ไม่คัดลอกหรือแสดง key
  - เก็บ APK แบบ read-only พร้อม `build-receipt.json` และ `staging-locale-smoke-fae242ff.json` ใต้ `D:/PostDeeMobile/.tools/task-artifacts/vietnamese-filipino-ui/8163aa1784f2eec34b244eda19ee45b44cb1f33e/` ดู [บันทึกภาษา](superpowers/plans/2026-11-13-vietnamese-filipino-ui.md) สำหรับชื่อไฟล์และหลักฐานเต็ม
- **ยังไม่ได้ติดตั้ง/พิสูจน์:** ไม่ใช้เครื่องร่วม ไม่แตะ login/drafts/UID/volume; ยังไม่ได้ native device/iOS, OS push, เจ้าของภาษาตรวจคำแปล, live AI/การโพสต์หรือซื้อด้วยบัญชีจริง และไม่ได้อัปโหลด store หรือเปิดประเทศเพิ่ม

## Deploy Staging API `1640f6f9` และเปิด TikTok โพสต์ตรงบน Staging — 13 พฤศจิกายน 2026

- **ที่มา:** PR #114 เพิ่มสวิตช์ `TIKTOK_DIRECT_POST_ENABLED` (ค่าเริ่มต้นปิด) เจ้าของอนุมัติค่า `true` บน `postdee-api-staging` เมื่อ 13 พ.ย. 2026 เครื่องมือ Render ของ session ใช้ไม่ได้ เจ้าของจึงเปิด Render Dashboard ในเบราว์เซอร์ของตัวเองให้ Claude ทำผ่านหน้าเว็บ
- **Environment variable:** เพิ่ม `TIKTOK_DIRECT_POST_ENABLED=true` บน service `postdee-api-staging` (`srv-d9bb72ojs32c739osa5g`) ด้วย "Save only" ก่อน deploy; ตรวจแล้วว่าก่อนเพิ่มไม่มี key นี้ และหลังบันทึกมี key นี้ในรายการ ไม่ได้เปิดดูหรือแก้ค่าอื่น
- **Deploy:** [`dep-dbrhpbrm8hqs73d3dh50`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbrhpbrm8hqs73d3dh50) แบบ "Deploy a specific commit" ที่ main `1640f6f98cab8c9450e4dfd4443888b4609943d5` เริ่ม 21:20:31 น. (14:20:31 UTC) ใช้เวลา 1 นาที 28 วินาที สถานะ Deploy succeeded / Live เมื่อ 21:21:59 น. (14:21:59 UTC); deploy ก่อนหน้าที่ Live คือ main `07d6f412`
  - หลักฐาน CI: `1640f6f9` ต่างจาก `c04635f8` (merge PR #114) เฉพาะไฟล์เอกสาร และ `c04635f8` มีไฟล์เหมือน `94e4430d` ที่ผ่าน [CI 43433725381](https://github.com/NOI56/PostDeeMobile/actions/runs/43433725381) ทั้งสองงาน
  - ตั้งแต่ `07d6f412` ฝั่ง `apps/api` เปลี่ยนเฉพาะงานของ PR #114 และไม่มี migration ใหม่
- **ตรวจหลัง deploy (14:22 UTC):**
  - `GET /health` ตอบ 200
  - `GET /ready` ตอบ 200 `{"status":"ok","checks":{"database":"ok","queue":"ok"}}` พร้อม `Cache-Control: no-store`
  - `GET /posts`, `GET /social-connections` และ `GET /social-connections/TIKTOK/publishing-options` แบบไม่ล็อกอิน ตอบ 401
  - log ของ deploy: "32 migrations found" และ "No pending migrations to apply", "Social publishing startup: mode=enabled; publisher=postpeer; emptyBacklogGuard=enforced", "PostDee API listening on port 10000"; ค้นคำว่า error ใน log ของ deploy ไม่พบ
- **ตรวจบน Pixel_8 หลังเจ้าของเชื่อม TikTok (21:29 ถึง 21:33 น., APK 12153, ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เจ้าของเชื่อมบัญชี TikTok "Welcome" กับบัญชีบนเครื่องเอง หน้าเชื่อมต่อช่องทางขึ้น 2/4 ช่องทาง
  - ขั้นเลือกคลิป แสดง "TikTok ส่งเป็นร่าง: สูงสุด 600 วินาที" และ "โพสต์ตรง: สูงสุด 600 วินาที" บรรทัดโพสต์ตรงแสดงเฉพาะเมื่อ API ตอบ `directPostEnabled: true` และค่าเพดานมาจาก `GET /social-connections/TIKTOK/publishing-options` ซึ่งตอบได้เฉพาะเมื่อสวิตช์เปิด
  - ขั้นช่องทาง → ตั้งค่าช่องทางของ TikTok: มีหัวข้อ "วิธีส่งวิดีโอ" พร้อมตัวเลือก "ส่งเป็นร่างเข้า TikTok" (เลือกอยู่) และ "โพสต์ตรง"
  - เลือก "โพสต์ตรง": ตัวเลือกของบัญชีโหลดขึ้น (Duet ถูกปิดโดยบัญชี TikTok นี้, Stitch, เนื้อหาเชิงพาณิชย์, เนื้อหาที่สร้างโดย AI, การยืนยันสิทธิ์เพลง) และปุ่มบันทึกยังกดไม่ได้จนกว่าจะเลือกผู้ชม
  - ออกด้วย "ยกเลิก" และ "ออกโดยไม่บันทึก": ไม่ได้บันทึกการตั้งค่า ไม่ได้เลือกคลิป ไม่ได้ส่งโพสต์ หลังตรวจ SHA-256 ของ APK บนเครื่องยังเป็น `bdb92bc6…`, `files/` 2,265,292 KB, draft manifest 44 ไฟล์ และ JSON 84 ไฟล์เท่าเดิม ไม่มี manifest หรือวิดีโอถูกแก้
  - ภาพหน้าจออยู่ที่ `artifacts/tiktok-direct-switch-2026-11-13/` ใน root checkout (ไม่ได้อยู่ใน Git)
- **เหตุการณ์ที่ควรรู้:** ตอนเข้าเครื่องมีกล่อง "Chrome isn't responding" ของแท็บล็อกอิน TikTok ค้างอยู่ กด Wait สองครั้งไม่หาย จึงกด Close app (ปิดเฉพาะ Chrome บนเครื่องจำลอง) ระหว่างตรวจ `dumpsys input` แสดงการแตะจากผู้ใช้อีกคนราว 3 วินาทีก่อนคำสั่งแตะ "โพสต์ตรง" ของ Claude หน้าจอจึงเปลี่ยนก่อน และการแตะของ Claude ไปโดนช่อง "ฉันยืนยันสิทธิ์การใช้เพลง" โดยไม่ตั้งใจ ค่านี้ไม่ถูกบันทึกเพราะออกด้วย "ยกเลิก"
- **ยังไม่ได้พิสูจน์:** การโพสต์ตรงจริงด้วยบัญชีจริง (ยังไม่ได้ส่งโพสต์ใด), สถานะ "ยังยืนยันสิทธิ์เผยแพร่ไม่ได้" ที่แถว TikTok และ YouTube ในขั้นช่องทาง, และหน้าจอตอนสวิตช์ปิดบนเครื่องที่เชื่อม TikTok ไว้ (ชิปถูกซ่อนและข้อความแจ้ง มีเฉพาะ widget test)
- **แอป:** Pixel_8 ยังเป็น APK 12153 (ดูหัวข้อถัดไป) ไม่ต้องติดตั้งใหม่ เพราะแอปอ่านสถานะสวิตช์จาก API
- **Production:** ไม่ได้แตะ และ `render.yaml` ตั้ง `TIKTOK_DIRECT_POST_ENABLED=false`

## ติดตั้ง APK 12153 (สวิตช์ปิด TikTok โพสต์ตรง, PR #114) — 13 พฤศจิกายน 2026

- **ที่มา:** `docs/GO_LIVE.md` และ `API.md` ระบุว่า TikTok โพสต์ตรงเปิดให้คนทั่วไปใช้ได้เมื่อผู้ให้บริการเผยแพร่ผ่านการตรวจ (audit) ของ TikTok แล้ว แต่ในโค้ดไม่มีอะไรปิดได้ เจ้าของสั่ง "ทำเลย" ให้เพิ่มสวิตช์ฝั่งเซิร์ฟเวอร์ที่ปิดเป็นค่าเริ่มต้น งานนี้คือ [PR #114](https://github.com/NOI56/PostDeeMobile/pull/114) (main `c04635f8`) โดย Claude วางแผน/ตรวจและแก้เอกสาร และ Opus 5.5 สองตัวแก้โค้ดฝั่ง API กับฝั่งแอป วันเดียวกันเจ้าของอนุมัติให้ตั้ง `TIKTOK_DIRECT_POST_ENABLED=true` บน `postdee-api-staging` และให้ติดตั้งแอปรุ่นใหม่บน Pixel_8
- **Source/CI:** main `c04635f88456e2cef2196988d977b5818779aeee` (merge PR #114) มีไฟล์เหมือน head ของ PR `94e4430d23ab608ff974472c031d9ffb219c06bd` ทุกไฟล์ ซึ่งผ่าน Backend API และ Flutter Mobile ใน [CI 43433725381](https://github.com/NOI56/PostDeeMobile/actions/runs/43433725381); ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ
  - main ขยับสามครั้งระหว่างงาน (PR #111, PR #113 กับ #116, และ PR #115) จึงนำ main เข้ามาใน branch สามครั้ง; CI รอบแรกบน `8fa0676b` ([43392664838](https://github.com/NOI56/PostDeeMobile/actions/runs/43392664838)) ผ่านแต่ใช้เป็นหลักฐานของโค้ดที่ merge ไม่ได้ และรอบสองบน `44562092` (43431149301) ถูกยกเลิกเมื่อ main ขยับอีกครั้ง
  - ตรวจในเครื่องบน `94e4430d`: `flutter analyze` ไม่พบปัญหา และ `flutter test` ผ่าน 6,250 ข้าม 17 ไม่ผ่าน 0
  - ฝั่ง API ตรวจในเครื่องบน `f3d1ac1e` (main ที่นำเข้าทีหลังไม่ได้แก้ `apps/api`): เทสต์ที่เกี่ยวข้องผ่าน 544 ข้าม 17 และ `npm run build` ผ่าน; เทสต์เต็มชุดผ่าน 4,256 ข้าม 88 ไม่ผ่าน 2 ในไฟล์ที่งานนี้ไม่ได้แตะ (`prismaOwnerOperationCoordinator.test.ts` และ `profilePlatformCatalog.test.ts` หมดเวลา) ซึ่งผ่านเมื่อรันแยก
- **APK ที่ติดตั้ง:** guarded Staging **12153** (`postdee-staging.ps1 -Command build-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8153`, ABI offset 4000) build ใน worktree `.worktrees/legal-in-app-summary` ที่ head ของ PR `94e4430d` ก่อน merge โดย `origin/main` ตอนนั้น (`f49809d0`) เป็น ancestor, package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`
  - ขนาด 176,238,894 bytes, SHA-256 `bdb92bc6b3178421b6e3d634b1197ce6aeead5ca55cc79e160afd33e563d3ba6` ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังตรวจ UI; main `c04635f8` มีไฟล์เหมือน source ทุกไฟล์ เครื่องจึงมีโค้ดของ main
  - ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate`: 12152 → 12153, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume
  - APK ชุดแรกที่ build จาก `44562092` (SHA-256 `1551275e2975f5163785bfff84028b81828cdc2383957c4d24dff284406ea705`) ไม่ได้ติดตั้ง เพราะ main ขยับก่อนถึงขั้นติดตั้ง
- **รักษาข้อมูล:** ก่อนและหลังติดตั้ง `files/` เท่ากันที่ **2,265,292 KB**, draft manifest **44 ไฟล์** และ JSON **84 ไฟล์** ครบ; ไฟล์ที่เปลี่ยนระหว่างตรวจมีเฉพาะไฟล์ session ของ Crashlytics/Firebase 13 ไฟล์ ไม่มีฉบับร่างหรือวิดีโอถูกแก้; พื้นที่ว่าง `/data` 1.8 → 1.6 GB
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** ก่อนติดตั้งดู `adb shell uptime` (load average 1.27) และ `dumpsys power` ว่าไม่มีใครแตะเครื่องมาราว 4.9 ชั่วโมง; build กับ `flutter test` ไม่ได้รันซ้อนกัน
  - เปิดแอปแล้วล็อกอินเอง (แถบ STAGING, แพ็กเกจ Pro, เหลือ 800 เครดิตโพสต์) หน้าหลักโหลดโพสต์ล่าสุดจาก Staging API ได้
  - บัญชี → ข้อกำหนดการใช้งาน แสดงข้อความใหม่ "TikTok เลือกส่งเป็นร่างเพื่อแก้ต่อใน TikTok หรือโพสต์ตรงตามตัวเลือกผู้ชมล่าสุดของบัญชีเมื่อ PostDee เปิดให้ใช้"
- **ยังไม่ได้ทดสอบ:** หน้าตั้งค่า TikTok ที่ไม่มีชิป "โพสต์ตรง", ข้อความแจ้งในแถว TikTok และข้อความเมื่อถูกปฏิเสธ มีเฉพาะ widget test เพราะบัญชีบนเครื่องนี้เชื่อมแค่ YouTube; ภาษาอังกฤษ, โหมดมืด, เครื่องจริง และการโพสต์ด้วยบัญชีจริง
- **API/Staging (ณ เวลาติดตั้ง; ต่อมา 21:22 น. วันเดียวกัน deploy และตั้งค่าแล้ว ดูหัวข้อด้านบน):** ยังไม่ได้ deploy main `c04635f8` ขึ้น Staging และยังไม่ได้ตั้ง `TIKTOK_DIRECT_POST_ENABLED` บน service ใด เพราะเครื่องมือ Render ถูกปิดในการตั้งค่า connector ของ session ที่ทำงานนี้ จึงไม่ได้อ่าน deploy ที่ Live อยู่ด้วย
  - API รุ่นก่อน PR #114 ไม่ส่ง `directPostEnabled` แอป 12153 จึงถือว่าโพสต์ตรงปิดและซ่อนตัวเลือก
  - หลัง deploy main นี้ service ที่ยังไม่มีตัวแปรจะปิดโพสต์ตรง (ค่าเริ่มต้น `false`) ต้องตั้ง `TIKTOK_DIRECT_POST_ENABLED=true` บน `postdee-api-staging` ตามที่เจ้าของอนุมัติ จึงจะกลับมาใช้โพสต์ตรงบน Staging ได้ โดยไม่ต้องออก APK ใหม่
- **Production:** ไม่ได้แตะ และ `render.yaml` ตั้ง `TIKTOK_DIRECT_POST_ENABLED=false`

## ติดตั้ง APK 12152 (ปรับ UI รอบสี่, PR #113) — 13 พฤศจิกายน 2026

- **ที่มา:** เจ้าของอนุมัติให้เปลี่ยนสองจุดที่รอบออกแบบวันที่ 8 พ.ย. 2026 ตั้งใจคงไว้ คือแถว "อัปเดตล่าสุด · รีเฟรช" ในปฏิทิน และลูกศรย้อนกลับในหน้าแรกของแท็บลิงก์ร้าน งานนี้คือ [PR #113](https://github.com/NOI56/PostDeeMobile/pull/113) (main `04465a1e`) โดย Claude วางแผน/ตรวจ และ Opus 5.5 เป็นผู้แก้ไฟล์ แล้วเจ้าของสั่ง "ลง APK จาก main"
- **Source/CI:** main `04465a1ea1389c2c4de41dd1399d1dee41fd1f0b` (merge PR #113) มีไฟล์เหมือน head ของ PR `a88f03c75c98541c291c96d30fdea238c0ae5248` ทุกไฟล์ ซึ่งผ่าน Backend API และ Flutter Mobile ใน [CI 43388609586](https://github.com/NOI56/PostDeeMobile/actions/runs/43388609586); ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ
  - main ขยับสองครั้งระหว่างงาน (PR #110 และ PR #111 ซึ่งแก้ `apps/mobile` ทั้งคู่) จึงนำ main เข้ามาใน branch สองครั้งและให้ CI รันใหม่; CI รอบแรกบน `1b080f26` ([43355167209](https://github.com/NOI56/PostDeeMobile/actions/runs/43355167209)) ผ่านแต่ใช้เป็นหลักฐานของโค้ดที่ merge ไม่ได้
  - ตรวจในเครื่องบน `a88f03c7`: `flutter analyze` ไม่พบปัญหา และ `flutter test` ผ่าน 6,223 ข้าม 17 ไม่ผ่าน 0
  - แก้เฉพาะ `apps/mobile` และ skill `postdee-ui-design` จึงไม่ต้อง deploy API
- **APK ที่ติดตั้ง:** guarded Staging **12152** (`postdee-staging.ps1 -Command build-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8152`, ABI offset 4000) build ใน worktree `.worktrees/ui-pro-round2` ที่ detached ไว้ที่ main `04465a1e` พอดี, package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`
  - ขนาด 176 MB, SHA-256 `0fb7ac6164a3ffff20965b9cdc2fbd23fb3c9432782dd00cfc101607cedbe24d` ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังตรวจ UI; หลังติดตั้ง `origin/main` ยังเป็น `04465a1e` เครื่องจึงมีโค้ดของ main (ปรับ UI ทั้งสี่รอบ, PR #110 และ PR #111)
  - ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate`: 12151 → 12152, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume
  - วันเดียวกันก่อนหน้านี้ติดตั้ง 12151 จาก head ของ PR #113 ก่อน main ขยับ `1b080f26` (SHA-256 `8c5fe04c75cea69a280f1ce5f9bde4a7a7b69657aff94365c77a5c75d5626b11`, `--build-number=8151`, 12150 → 12151) ด้วยวิธีเดียวกัน เพื่อให้เจ้าของดูบนเครื่องก่อน merge; build นั้นยังไม่มีงานของ PR #110 และ PR #111
- **รักษาข้อมูล:** ก่อนและหลังติดตั้งทั้งสองครั้ง `files/` เท่ากันที่ **2,265,292 KB**, draft manifest **44 ไฟล์** และ JSON **84 ไฟล์** ครบ และไม่มีไฟล์ฉบับร่างถูกแก้ระหว่างตรวจ; พื้นที่ว่าง `/data` 1.8 → 1.6 GB ทั้งสองครั้ง
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปแล้วล็อกอินเอง (แถบ STAGING, แพ็กเกจ Pro)
  - 12151: ปฏิทินไม่มีแถว "อัปเดตล่าสุด" และมีไอคอนรีเฟรชท้ายแถว "สัปดาห์ / เดือน / วันนี้" กดแล้วโหลดใหม่ได้; หน้าแรกของแท็บลิงก์ร้านไม่มีลูกศร ชื่อ "ลิงก์ร้าน" อยู่ตำแหน่งเดียวกับ "ปฏิทินโพสต์"; หน้าย่อย "ข้อมูลร้าน" ยังมีลูกศรและกลับมาหน้าแรกของแท็บ
  - 12152: หน้าหลัก (การ์ดชุดคลิปชื่อ "rfdd"), ปฏิทิน (ไอคอนรีเฟรชเป็นสีเทาระหว่างโหลด) และหน้าแรกของแท็บลิงก์ร้าน
- **เหตุการณ์ที่ควรรู้:** APK 12152 ถูก build ซ้อนกับ `flutter test` ทั้งชุดบนเครื่องเดียวกัน ทำให้ emulator ไม่มีแรงเหลือ (load average 18 ถึง 51) ขึ้นกล่อง "System UI isn't responding" สองครั้ง (กด Wait), `screencap` หมดเวลาหนึ่งครั้ง และหน้าหลักขึ้น "ระบบตอบกลับช้าเกินไป" กับ "โหลดคิวโพสต์ไม่สำเร็จ" ชั่วคราว ไม่ใช่ข้อผิดพลาดของแอปและข้อมูลครบ ครั้งต่อไปไม่ build ซ้อนกับ test และดู `adb shell uptime` ก่อนติดตั้งหรือเปิดแอป
  - ระหว่างตรวจ 12152 จอเปลี่ยนโดยไม่มีคำสั่งจาก Claude และ `dumpsys input` แสดงการแตะหลังคำสั่งสุดท้ายราว 20 วินาที จึงถือว่ามีผู้ใช้อีกคนกำลังใช้เครื่องและหยุดส่งคำสั่ง จอค้างที่หน้าสร้างโพสต์ใหม่ที่ยังว่าง
- **ยังไม่ได้ทดสอบ:** ข้อความ "กำลังแสดงข้อมูลเดิมจาก HH:MM" ในปฏิทิน (ต้องให้การโหลดใหม่ล้มเหลว มีเฉพาะ widget test), หน้านโยบายความเป็นส่วนตัวและข้อกำหนด (PR #110), onboarding (PR #111 ซึ่งดูบนเครื่องนี้ไม่ได้ถ้าไม่ล้างข้อมูลแอป), ภาษาอังกฤษ, โหมดมืด และเครื่องจริง
- **API/Production:** งานนี้ไม่ได้ deploy API และไม่ได้แตะ Production

## ติดตั้ง APK 12150 (ปรับ UI รอบสองและรอบสาม, PR #109) — 13 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งให้ตรวจ UI/UX ให้แอปดูเป็นมืออาชีพขึ้น แล้วให้แก้เป็นรอบ ๆ โดย Claude วางแผน/ตรวจ และ Opus 5.5 เป็นผู้แก้ไฟล์ รอบแรกคือ [PR #102](https://github.com/NOI56/PostDeeMobile/pull/102) (main `6fc912e8`) รอบสองและรอบสามรวมอยู่ใน [PR #109](https://github.com/NOI56/PostDeeMobile/pull/109) ซึ่งมี commit ของ [PR #107](https://github.com/NOI56/PostDeeMobile/pull/107) ครบ
- **Source/CI:** main `056a2bf1b07ced011b30b72cfa36f223dc6353d9` (merge PR #109) มีไฟล์เหมือน head ของ PR `efb9739b01e4c205851a068e44248c48c1627efd` ทุกไฟล์ ซึ่งผ่าน Backend API และ Flutter Mobile ใน [CI 43351292280](https://github.com/NOI56/PostDeeMobile/actions/runs/43351292280); ก่อน merge `git diff --name-only HEAD...origin/main` ไม่มีรายการ (main ยังเป็น `5593e4e8`)
  - ตรวจในเครื่องก่อน push: `flutter analyze` ไม่พบปัญหา และ `flutter test` ผ่าน 6,167 ข้าม 17 ไม่ผ่าน 0
  - แก้เฉพาะ `apps/mobile` และ skill `postdee-ui-design` จึงไม่ต้อง deploy API
- **APK ที่ติดตั้ง:** guarded Staging **12150** (`postdee-staging.ps1 -Command build-apk --target-platform=android-x64 --split-per-abi --build-number=8150`, ABI offset 4000) build ใน worktree detached `.worktrees/main-apk` ที่ commit `efb9739b` ก่อน merge (ต้นไม้ไฟล์เท่ากับ main `056a2bf1`), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`
  - ขนาด 176 MB, SHA-256 `87b009d6898a388c245658b8f177993989348a679df4e8f1bf66e12047795286` ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังตรวจ UI
  - ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate`: 12149 → 12150, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume
  - วันเดียวกันก่อนหน้านี้ติดตั้ง 12148 จาก main `6fc912e8` (SHA-256 `d14fad15db217a4ab0a43ab198305ee2ed47143d71878377535ccdb41f5b9f25`) และ 12149 จาก head ของ PR #107 `734dc879` (SHA-256 `e8107bd0f29c6310ea30ea7b4d89d4a74fc30e77ea6144c506f38740fb582647`) ด้วยวิธีเดียวกัน
- **รักษาข้อมูล:** ก่อนและหลังติดตั้งทั้งสามครั้ง `files/` เท่ากันที่ **2,265,292 KB**, draft manifest **44 ไฟล์** และ JSON **84 ไฟล์** ครบ; พื้นที่ว่าง `/data` 1.8 → 1.4 GB
- **ตรวจบนเครื่อง (ดูภาพหน้าจอก่อนแตะทุกครั้ง):** เปิดแอปแล้วล็อกอินเอง (แถบ STAGING, แพ็กเกจ Pro, เชื่อมแล้ว 1/4 ช่องทาง)
  - รอบแรก: ขั้นเลือกช่องทางบอกชื่อช่องทางที่ยังไม่ได้เชื่อมพร้อมปุ่ม "เอาออกจากโพสต์นี้", การ์ดแพ็กเกจ "เหลือ 800 เครดิตโพสต์" พร้อมปุ่ม "รายละเอียดเครดิต", รายละเอียดโพสต์แสดงภาพจากคลิป, ป้ายสถานะมีไอคอนทั้งหน้าหลักและหน้าโพสต์ทั้งหมด, หน้าหลักใช้พื้นหลังเดียวกับแท็บอื่น, "เหลือ 412 เครดิต AI"
  - รอบสอง: แผ่นฉบับร่างแบบใหม่ (ขีดจับ หัวข้อ ปุ่มปิด ช่องรูปเท่ากัน ปุ่ม "ฉบับร่างเก็บอย่างไร"), วันที่รูปแบบ `12 พ.ย. 19:02` / `19 ก.ค. 2026 · 20:19`, ปุ่ม "เปิดใน YouTube Shorts" กับปุ่มคัดลอก, ป้ายสถานะในปฏิทิน, แผ่นเลือกร้านค้าและแผ่นภาษาหน้าตาเดียวกัน
  - รอบสาม: การ์ดหน้าหลักขึ้นชื่อชุดคลิปตามแคปชั่น ("rfdd") ตรงกับแผ่นฉบับร่าง, เปิดฉบับร่างแล้วเหลือสองบรรทัดเล็กแทนกล่องแดงกับกล่องเขียว, ขั้นเลือกช่องทางเหลือแถบเดียวที่เปลี่ยนจากเหลืองเป็นแดงในที่เดิม, หน้าช่วยเหลือและหน้าความปลอดภัยแบบจัดหมวด, หน้าแพ็กเกจของบัญชี Pro (ปุ่ม Starter เป็นปุ่มขอบ, การ์ด Pro มีป้าย "แพ็กเกจปัจจุบัน" ป้ายเดียว, Business เป็นปุ่มเขียวเข้มปุ่มเดียว)
- **เหตุการณ์ที่ควรรู้:** หลังติดตั้ง 12148 Claude ส่งคำสั่งแตะต่อกันโดยไม่ได้ดูหน้าจอก่อน ขณะที่แอปเปิดค้างอยู่ในหน้าแก้ไขชุดคลิป ทำให้ชุดคลิปไม่มีแคปชั่นหนึ่งชุดถูกบันทึกซ้ำ (เวลาบันทึกเปลี่ยนจาก 11 พ.ย. 15:30 เป็น 12 พ.ย. 18:52) เนื้อหาไม่หาย จำนวนฉบับร่างและขนาดรวมเท่าเดิม หลังจากนั้นใช้วิธีดูภาพหน้าจอก่อนแตะทุกครั้ง
- **ยังไม่ได้ทดสอบ:** ไม่ได้กด "เอาออกจากโพสต์นี้" ปุ่มสมัครแพ็กเกจ หรือ "แชทกับทีมงาน"; ไม่ได้ดูแถบแจ้งเตือนในโหมดชุดคลิป แท็บแพ็กเกจเสริม หน้าแพ็กเกจของบัญชี Basic/Starter ภาษาอังกฤษ โหมดมืด และมือถือจริง; ไม่ได้โพสต์จริง
- **API/Production:** ไม่ได้ deploy เพิ่ม Staging ยังเป็น `07d6f412` / `dep-dbr5nimc6qcc73ct7cj0`; Production ไม่ได้แตะ

## Deploy main `07d6f412` (หน้าขอลบบัญชีไม่เอ่ยชื่อผู้ให้บริการ และยืนยัน Render กับที่เก็บโค้ดส่วนตัว) — 13 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง deploy หลังเปลี่ยนที่เก็บโค้ด GitHub เป็นส่วนตัวเมื่อ 13 พ.ย. 2026 เพื่อพิสูจน์ว่า Render ยังดึงโค้ดได้ และนำหน้า `/account-deletion` ฉบับที่เขียนเป็นประเภทผู้ให้บริการแทนชื่อ ([PR #101](https://github.com/NOI56/PostDeeMobile/pull/101)) ขึ้น Staging
- **Source/CI:** main `07d6f4120c5c6901ceb170ef252381a00701ff4a` (merge PR #104, `[skip ci]`) ไฟล์ใต้ `apps/api` และ blueprint เท่ากับ `6fc912e8` ทุกไฟล์ ซึ่งผ่าน Backend API และ Flutter Mobile บน main แล้ว; commit หลังจากนั้นแก้เฉพาะเอกสารและไฟล์ workflow
  - ไฟล์ทั้งหมดเหมือน head ของ PR #104 `89781485` ซึ่ง Backend API ผ่านใน [CI 43337701436](https://github.com/NOI56/PostDeeMobile/actions/runs/43337701436) ส่วน Flutter Mobile ยังรันอยู่ตอน deploy (งานนั้นทดสอบแอปมือถือ ไม่ใช่ API; เจ้าของสั่ง deploy)
  - ตรวจ `origin/main` และ `list_deploys` อีกครั้งก่อนกด deploy: main ยังเป็น `07d6f412` และไม่มี deploy อื่นค้าง
- **API Staging:** deploy [`dep-dbr5nimc6qcc73ct7cj0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbr5nimc6qcc73ct7cj0) Live **07:38:54 น. วันที่ 13 พ.ย. 2026** (00:38:54 UTC) แทน `0bd907a5` / `dep-dbqtmiec6qcc73fvvbo0`; ไม่เปลี่ยน env
  - Build และ start ผ่านหลังที่เก็บโค้ดเป็นส่วนตัว จึงยืนยันว่า Render ยังเข้าถึง repository ได้
- **Migration:** `32 migrations found` และ `No pending migrations to apply.`
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database/queue `ok`, `Cache-Control: no-store`), `GET /posts` และ `GET /billing/subscription` แบบไม่ล็อกอินได้ 401; log เปิดระบบปกติ (`publisher=postpeer`, guard ผ่าน, scheduler เริ่ม) ไม่มี error; ระหว่างสลับเครื่อง `/health` ตอบ 200 ตลอด
  - `/account-deletion` ตอบ 200 ค้นชื่อ Firebase, PostPeer, RevenueCat, Cloudflare, Sentry, Gemini, OpenAI และ ElevenLabs ในหน้าได้ 0 รายการ และข้อความประเภทผู้ให้บริการขึ้นครบทั้งไทยและอังกฤษ
- **ยังไม่ได้ทดสอบ:** ไม่ได้ทดสอบลบบัญชีจริง (สวิตช์ลบฝั่งบริการยังปิด) การโพสต์ การซื้อ หรือ push
- **APK:** ไม่ได้ build หรือติดตั้ง และไม่ได้แตะ Pixel_8; ข้อความในแอปที่แก้ใน PR #101 จะเห็นเมื่อ build APK ใหม่
- **Production:** ไม่ได้ deploy, resume หรือเปลี่ยนค่า

## ติดตั้ง APK 12147 จาก main `0cbc3100` (Pro ทดลองใช้ธีมหน้าลิงก์ได้) — 13 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งให้ลง Pixel_8 หลัง deploy [PR #96](https://github.com/NOI56/PostDeeMobile/pull/96) ขึ้น Staging เพราะแอป 12146 (main `9178753e`) ยังล็อกปุ่มธีมของบัญชี Pro ทดลอง
- **Source:** main `0cbc3100d256021ffe9d46304da6b0365f102a9e` (โค้ดเท่ากับ `0bd907a5` + บันทึก deploy) build ใน worktree detached `.worktrees/main-apk` ที่ตรงกับ `origin/main` ทั้งก่อน build และก่อนติดตั้ง (`merge-base --is-ancestor` ผ่าน)
- **APK ที่ติดตั้ง:** guarded Staging **12147** (`postdee-staging.ps1 -Command build-apk --target-platform=android-x64 --split-per-abi --build-number=8147`, ABI offset 4000), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`
  - ขนาด 176 MB, SHA-256 `771012cd93b88429ea4ac0bf518fac14cf75adeaa3b0a95ee69fe5bf315083a7` ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังตรวจ UI
  - ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate`: 12146 → 12147, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume
  - ครั้งแรก adb ฝั่งเครื่องคอมหยุดก่อนส่ง APK (เครื่องไม่มี log การติดตั้ง แอปเดิมไม่เปลี่ยน) รันตัวติดตั้งเดิมซ้ำแล้วได้ `Success`
- **รักษาข้อมูล:** ก่อนและหลังติดตั้ง `files/` เท่ากันที่ **2,265,292 KB**, `app_flutter` **107,148 KB**, draft manifest **44 ไฟล์** และ JSON **84 ไฟล์** ครบ; พื้นที่ว่าง `/data` 1.8 → 1.6 GB
- **ตรวจบนเครื่อง:** เปิดแอปแล้วล็อกอินเอง (ขึ้นแถบ STAGING, แพ็กเกจ Pro, การ์ดชุดคลิปเดิม, เชื่อมแล้ว 1/4 ช่องทาง)
  - หน้า ลิงก์ร้าน → ตกแต่ง แสดงธีม 3D ที่บันทึกไว้ ("ดินปั้นมิ้นต์") แบบเต็ม ไม่ถูกแทนด้วยแบบเรียบง่าย
  - หมวด 3D และพรีเมียม (20 แบบ) ไม่มีป้ายล็อกหรือข้อความ "สำหรับสมาชิก" (ตรวจข้อความทั้งหน้าด้วย uiautomator ได้ 0 รายการ)
- **ยังไม่ได้ทดสอบ:** ไม่ได้กดบันทึกหรือเผยแพร่ธีมใหม่ จึงไม่ได้แก้หน้าเว็บจริง `/p/cartoon-test-0311`; ไม่ได้ยืนยันในหน้าแอดมินว่า Pro ของบัญชีนี้เป็นสิทธิ์ทดลอง
- **API/Production:** ไม่ได้ deploy เพิ่ม Staging ยังเป็น `0bd907a5` / `dep-dbqtmiec6qcc73fvvbo0`; Production ไม่ได้แตะ

## Deploy main `0bd907a5` (Pro ทดลองจากแอดมินใช้ธีมหน้าลิงก์ได้) — 12 พฤศจิกายน 2026

- **ที่มา:** เจ้าของพบว่าบัญชี Pro ทดลองจากแอดมินยังใช้ธีมหน้าลิงก์ไม่ได้ และเลือกให้สิทธิ์ทดลอง Starter/Pro/Business ที่ยังใช้งานอยู่ใช้ธีมได้เหมือนแพ็กเกจที่ซื้อ ส่วนเครดิตเติมยังใช้ไม่ได้ ([PR #96](https://github.com/NOI56/PostDeeMobile/pull/96))
- **Source/CI:** main `0bd907a5420b72539db0873c8823331e454d6f19` (merge PR #96) มีไฟล์เหมือน head ของ PR `2c02e21b` ซึ่งผ่าน Backend API และ Flutter Mobile ใน [CI 43244004234](https://github.com/NOI56/PostDeeMobile/actions/runs/43244004234)
  - ตรวจ `origin/main` และ `list_deploys` อีกครั้งก่อนกด deploy: main ยังเป็น `0bd907a5` และไม่มี deploy อื่นค้าง
- **API Staging:** deploy [`dep-dbqtmiec6qcc73fvvbo0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbqtmiec6qcc73fvvbo0) Live **22:30:41 น. วันที่ 12 พ.ย. 2026** (15:30:41 UTC) แทน `c50c4985` / `dep-dbqsdc8u01pc73d7h580`; ไม่เปลี่ยน env
- **Migration:** `32 migrations found` และ `No pending migrations to apply.`
- **ตรวจหลัง deploy:** `/health` 200, `/ready` 200 (database/queue `ok`, `Cache-Control: no-store`), `GET /posts` และ `GET /billing/subscription` แบบไม่ล็อกอินได้ 401; log เปิดระบบปกติ (`publisher=postpeer`, guard ผ่าน, scheduler เริ่ม) ไม่มี error
- **ยังไม่ได้ทดสอบ:** ยังไม่ได้ลองเลือกธีมด้วยบัญชี Pro ทดลองจริง แอปเวอร์ชันเดิมบนเครื่องยังล็อกปุ่มธีมจนกว่าจะลง APK ใหม่ที่มีการแก้ฝั่ง Mobile
- **APK:** ไม่ได้ build หรือติดตั้ง และไม่ได้แตะ Pixel_8
- **Production:** ไม่ได้ deploy, resume หรือเปลี่ยนค่า

## ติดตั้ง APK 12145 จาก main `f10497e8` (ย้ายบัญชีโซเชียลหลังยืนยัน) — 12 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่ง build หลังจาก deploy API `c50c4985` (PR #92) ขึ้น Staging แล้ว APK 12144 เดิม (main `d5d398c3`) ยังไม่มีหน้าต่าง "ย้าย {ช่องทาง} มาที่บัญชีนี้?" และบรรทัด "ย้ายไปบัญชี PostDee อื่นเมื่อ …"
- **Source:** exact `origin/main` `f10497e8` = PR #92 + PR #95 (PR #95 แก้เอกสารเท่านั้น); build ใน `.worktrees/social-account-transfer` แบบ detached
  - คำสั่ง: `postdee-staging.ps1 -Command build-apk --target-platform=android-x64 --split-per-abi --build-number=8145` (helper input 8145 + ABI offset 4000)
- **APK:** `aapt` ยืนยัน versionCode **12145**, package `com.postdee.postdee_mobile.staging`, ABI `x86_64`, ขนาด 176 MB
  - SHA-256 `ad614f1d8bebee118618a2dec3608a02773adb92f2b88ddbb72a06e4ea5400cc` ตรงกับไฟล์บนเครื่องทั้งหลังติดตั้งและหลังเปิดแอป
- **ติดตั้ง:** ใช้ `Invoke-PostDeeAndroidApkUpdate` บน Pixel_8 (`emulator-5554`) จาก 12144 (`b4882ee6…`) เป็น 12145
  - UID **10197** และ internal volume เดิม ไม่ถอนแอป ไม่ล้างข้อมูล
  - `files/` **2,265,292 KB** และ JSON **84 ไฟล์** เท่ากันก่อนและหลังติดตั้ง (md5 รวม `40c19cfc…` ตรงกัน)
  - /data เหลือ 1.8 GB ทั้งก่อนและหลังติดตั้ง
- **ตรวจบนเครื่อง:** แอปเปิดได้ มีแถบ STAGING ล็อกอินบัญชีเดิม (Pro, 800 เครดิตโพสต์) และหน้าหลักขึ้น "เชื่อมแล้ว 1/4 ช่องทาง"
  - ระหว่างตรวจ มีการแตะ 1 ครั้งที่ไปเปิดหน้า "โพสต์ทั้งหมด" แทน เพราะเลย์เอาต์ขยับหลังโหลดฉบับร่าง หน้านั้นแสดงข้อมูลอย่างเดียว ไม่มีอะไรเปลี่ยน จากนั้นกดย้อนกลับ
- **ยังไม่ได้ทดสอบ:**
  - ยังไม่ได้กดย้ายบัญชีจริง เพราะการย้ายจะลบ TikTok ออกจากบัญชีหลักและยกเลิกโพสต์ TikTok ที่ตั้งเวลาไว้ของบัญชีนั้น จึงให้เจ้าของเป็นคนกดเอง
  - ยังไม่ได้โพสต์ด้วยบัญชีจริงเพื่อพิสูจน์ว่าสิทธิ์ใหม่ใช้งานได้หลังลบสิทธิ์เดิม
- **API/Production:** API Staging ยัง Live ที่ `c50c4985` (`dep-dbqsdc8u01pc73d7h580`) ไม่ได้แตะ Production

## Deploy main `c50c4985` (ย้ายบัญชีโซเชียลที่ผูกกับคนอื่นได้หลังยืนยัน) — 12 พฤศจิกายน 2026

- **ที่มา:** log `Social connection trace` ยืนยันว่าเชื่อม TikTok บน Pixel_8 ไม่ได้เพราะ `already_linked` คือบัญชี TikTok นี้ผูกกับบัญชี PostDee หลักของเจ้าของอยู่ เจ้าของเลือกให้คนที่เพิ่งล็อกอินโซเชียลสำเร็จ ย้ายบัญชีมาได้หลังกดยืนยันในแอป
  - ใช้กับ TikTok, YouTube Shorts, Instagram Reels และ Facebook Page Reels
  - บัญชีเดิมถูกยกเลิกโพสต์ที่ตั้งเวลาไว้ของช่องทางนั้น และได้แจ้งเตือน
  - การเปลี่ยนนี้คือ [PR #92](https://github.com/NOI56/PostDeeMobile/pull/92) รายละเอียดสัญญา API อยู่ใน `API.md` หัวข้อ "Social account transfer" ส่วนแผนอยู่ที่ [2026-11-12-social-account-transfer](superpowers/plans/2026-11-12-social-account-transfer.md)
- **Source/CI:** main `c50c4985f102a52e9c50ba89e1c966e25083a70c` (merge PR #92) ผ่าน Backend API และ Flutter Mobile ใน [CI 43230646957](https://github.com/NOI56/PostDeeMobile/actions/runs/43230646957)
  - head ของ PR `7e11555e` ผ่านทั้งสองงานใน [CI 43228317833](https://github.com/NOI56/PostDeeMobile/actions/runs/43228317833)
  - ตรวจ `origin/main` และ `list_deploys` อีกครั้งก่อนกด deploy: main ยังเป็น `c50c4985` และไม่มี deploy อื่นค้าง
- **API Staging:** deploy [`dep-dbqsdc8u01pc73d7h580`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbqsdc8u01pc73d7h580) จาก main `c50c4985`
  - Live **21:02:46 น. วันที่ 12 พ.ย. 2026** (14:02:46 UTC) แทน `2b627764` / `dep-dbqo4g8n74is73cpf7j0`
  - ไม่เปลี่ยน env, provider หรือโควตาแพ็กเกจ
- **Migration:** log ยืนยัน `32 migrations found`, `Applying migration 20261112100000_social_connection_transfer` และ `All migrations have been successfully applied.`
  - migration นี้สร้างตาราง `SocialConnectionTransfer` อย่างเดียว ไม่แก้ข้อมูลเดิม
- **ตรวจหลัง deploy:**
  - `/health` ตอบ 200
  - `/ready` ตอบ 200 โดย database/queue เป็น `ok` และมี `Cache-Control: no-store`
  - `GET /posts`, `GET /social-connections` และ `POST /social-connections/transfer` แบบไม่ล็อกอินได้ 401
  - log ตอนเปิดระบบปกติ: `Social publishing startup: mode=enabled; publisher=postpeer; emptyBacklogGuard=enforced`, activation guard ผ่าน, scheduler เริ่มทำงาน และไม่มี log error ในช่วง deploy
- **ยังไม่ได้ทดสอบ:**
  - ยังไม่ได้ย้ายบัญชีจริง ต้องใช้แอปเวอร์ชันใหม่ ซึ่งยังไม่ได้ build จึงยังไม่เห็นหน้าต่างถามก่อนย้าย
  - แอปบนเครื่องตอนนี้ยังขึ้นข้อความแบบเดิม ("ตัดการเชื่อมต่อจากบัญชีเดิมก่อน")
  - ยังไม่รู้ว่าพอลบสิทธิ์ของบัญชีเดิมที่ PostPeer แล้ว บัญชีใหม่ยังโพสต์ได้หรือไม่ ต้องทดสอบด้วยบัญชีจริงผ่าน `postdee-publish-e2e`
- **APK:** ไม่ได้ build หรือติดตั้งใหม่ และไม่ได้แตะ Pixel_8
- **Production:** ไม่ได้ deploy, resume หรือเปลี่ยนค่า service ยัง suspended อยู่

## ติดตั้ง APK 12143 จาก main `e6e1d846` (motion + usability) — 12 พฤศจิกายน 2026

- **ที่มา:** เจ้าของสั่งให้ลง Pixel_8 หลัง merge สองงานจากรอบนี้ ซึ่ง APK 12142 (main `c1909f5e`) ยังไม่มี
  - [PR #86](https://github.com/NOI56/PostDeeMobile/pull/86) (`2b627764`): animation แบบ spring ตอนส่งโพสต์สำเร็จ ปุ่มคัดลอกลิงก์ร้าน และแถบขั้นตอน
  - [PR #90](https://github.com/NOI56/PostDeeMobile/pull/90) (`e6e1d846`): กล่องเช็กความพร้อมขึ้นบนสุดของขั้นคลิป แถบขั้นตอนหลบตอนพิมพ์แคปชั่น และรายการฉบับร่างตั้งชื่อตามเวลาบันทึกพร้อมรูปปก
- **Source/CI:** main `e6e1d846a4` (merge PR #90) build ใน worktree detached `.worktrees/main-apk` ที่ตรงกับ `origin/main` ทั้งก่อน build และก่อนติดตั้ง (`merge-base --is-ancestor` ผ่าน)
  - เจ้าของเลือก merge PR #86 และ #90 ก่อน Flutter Mobile CI ของ PR จบ ทั้งสอง head ผ่าน Mobile suite เต็มในเครื่อง (**5,846** และ **5,856 ผ่าน / 13 ข้าม / 0 ล้มเหลว**)
  - หลัง merge: CI และ Build iOS IPA ของ `2b627764` ผ่านทั้งคู่; Backend API และ Flutter Mobile ของ PR #90 ผ่านทั้งคู่; CI ของ main `e6e1d846` ยังรันอยู่ตอนบันทึกนี้
- **APK ที่ติดตั้ง:** guarded Staging **12143** (`postdee-staging.ps1 -Command build-apk --target-platform=android-x64 --split-per-abi --build-number=8143`, ABI offset 4000), package `com.postdee.postdee_mobile.staging`, Pixel_8 / `emulator-5554`
  - ขนาด 176 MB, SHA-256 `b00f904bdfeebc9b2b96d1e67c3f9c962add6d6a2e611744ecd2c3f94ebadecb` ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังตรวจ UI
  - ติดตั้งด้วย `Invoke-PostDeeAndroidApkUpdate` เมื่อ 19:51 น. (12:51:39 UTC): 12142 → 12143, UID **10197**, internal volume เดิม ไม่ถอนแอป ล้างข้อมูล หรือย้าย volume
- **รักษาข้อมูล:** ก่อนและหลังติดตั้ง `files/` เท่ากันที่ **2,265,292 KB** และ draft manifest **44 ไฟล์** ครบ; พื้นที่ว่าง `/data` 896 → 731 MB
  - ก่อนติดตั้งไม่พบ process อื่นที่ควบคุม emulator อยู่ ส่วน session UI/UX ที่ติดตั้ง 12142 ไว้ปิดไปแล้ว
- **ตรวจบนเครื่อง:** เปิดแอปแล้วยังล็อกอินบัญชีเดิม มีแถบ STAGING และ Home ขึ้น "เหลือ 800 เครดิตโพสต์"
  - รายการฉบับร่างตั้งชื่อร่างที่ไม่มีแคปชั่นตามเวลาบันทึก เช่น "ชุดคลิป 11/11/2026 15:30" ส่วนร่างที่มีแคปชั่นแสดง "· บันทึก วันนี้ 12:41" (นาฬิกา emulator เป็น GMT)
  - เปิดร่างเดียว `4/11/2026 16:00` แล้วกดถัดไป: เส้นระหว่างขั้น 1→2 เติมสีเขียวและขั้นคลิปขึ้น ✓; แตะช่องแคปชั่นแล้วแถบขั้นตอนหลบ ส่วนปุ่มย้อนกลับ/ถัดไปยังอยู่; ปิดร่างโดยไม่แก้ ไม่มี dialog และ manifest ยังครบ 44
  - ลิงก์ร้าน: กดคัดลอกลิงก์แล้วปุ่มขึ้น "✓ คัดลอกแล้ว"; ไม่พบ ANR หรือ crash ของแอป
- **ยังไม่ยืนยันบนเครื่อง:** animation ตอนส่งโพสต์สำเร็จ (ไม่ได้ส่งโพสต์จริง) และกล่องเช็กความพร้อมบนสุด (บัญชีนี้เชื่อมแล้ว 1/4 ช่องทาง กล่องจึงไม่ขึ้น) ซึ่งตรวจด้วย widget tests แล้ว
  - การ์ด "ทำชุดคลิปต่อ" บน Home แสดงชุดคลิป 11/11 17:05 ขณะที่ร่างล่าสุดในรายการคือ "fgrhh" (วันนี้) ลำดับที่ต่างกันนี้มีอยู่ก่อนงานนี้ และยังไม่ได้ตรวจสาเหตุ
- **API/Production:** `apps/api` ของ `e6e1d846` ตรงกับ Staging Live `2b627764` ไม่ต้อง deploy หรือ migration; ไม่แตะ Production (ยัง suspended)

## Deploy main `2b627764` (log การเชื่อมบัญชีโซเชียลทีละครั้ง) — 12 พฤศจิกายน 2026

- **ที่มา:** Pixel_8 เจอ HTTP 409 ตอนเชื่อม TikTok 4 ครั้ง คาดว่าเป็น `ALREADY_LINKED` แต่ยังยืนยันไม่ได้ เจ้าของต้องการ log ฝั่ง API ไว้หาสาเหตุ
  - การเปลี่ยนฝั่ง API ที่ยังไม่ขึ้น Staging มีอย่างเดียวคือ [PR #89](https://github.com/NOI56/PostDeeMobile/pull/89) (`321e281c`): เขียน `Social connection trace` 1 บรรทัดต่อการเชื่อม รีเฟรช และยกเลิกการเชื่อม โดยไม่มีข้อมูลผู้ใช้ (รูปแบบอยู่ใน `API.md` หัวข้อ "Social connection trace log")
  - PR #81 และ #83–#87 ที่รวมหลัง `4fd447c8` แก้เฉพาะแอปมือถือและเอกสาร; `apps/api` ของ `89f8dbf2` กับ `2b627764` เหมือนกัน และไม่มีการเปลี่ยน `render.yaml` / `render.staging.yaml`
- **Source/CI:** main `2b62776408a8194925370f3f31cdb621dd20b122` (merge PR #86) ผ่าน Backend API และ Flutter Mobile ใน [CI 43186751279](https://github.com/NOI56/PostDeeMobile/actions/runs/43186751279); [Build iOS IPA 43186751430](https://github.com/NOI56/PostDeeMobile/actions/runs/43186751430) ผ่านด้วย
  - merge PR #89 `89f8dbf2` ผ่านทั้งสองงานใน [CI 43184904967](https://github.com/NOI56/PostDeeMobile/actions/runs/43184904967)
  - รอ Flutter Mobile ของ `2b627764` เขียวก่อน แล้วตรวจ `origin/main` และ `list_deploys` ซ้ำก่อนกด deploy: main ยังเป็น `2b627764` และไม่มี deploy อื่นค้างอยู่
- **API Staging:** deploy [`dep-dbqo4g8n74is73cpf7j0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbqo4g8n74is73cpf7j0) จาก main `2b627764`
  - Live **16:10:48 น. วันที่ 12 พ.ย. 2026** (09:10:48 UTC) แทน `4fd447c8` / `dep-dbq7rsl9fdbs73dkqhe0`
  - ไม่เปลี่ยน env, provider หรือโควตาแพ็กเกจ
- **Migration:** ไม่มี migration ใหม่; log ยืนยัน `31 migrations found` และ `No pending migrations to apply.`
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 โดย database/queue `ok` และ `Cache-Control: no-store`; `GET /posts`, `GET /social-connections`, `GET /captions/quota` แบบไม่ล็อกอินได้ 401
  - log ตอนเปิดระบบปกติ: `Social publishing startup: mode=enabled; publisher=postpeer; emptyBacklogGuard=enforced`, activation guard ผ่าน, `In-process publish scheduler started (PUBLISH_QUEUE=memory)`; ไม่มี log ระดับ warn/error ในช่วง deploy
- **ยังไม่ได้ทดสอบ:** ยังไม่มีการกดเชื่อมบัญชีหลัง deploy จึงยังไม่เห็นบรรทัด `Social connection trace` จริง ขั้นต่อไปคือลองเชื่อม TikTok บน Pixel_8 อีกครั้ง แล้วค้น log ของ Staging ด้วยคำนี้เพื่อดู `outcome` และ status ของ PostPeer
- **APK:** ไม่ build/ติดตั้งใหม่ เพราะงานนี้แก้เฉพาะ API; ไม่ได้แตะ Pixel_8
- **Production:** ไม่ได้ deploy/resume/เปลี่ยนค่า; service ยัง suspended และ `updatedAt` เดิม 2026-10-05

## รวมงาน Mobile ค้าง 5 กลุ่ม — APK 12141 — 12 พฤศจิกายน 2026

- **ขอบเขตที่เจ้าของอนุญาต:** รวมงานเพิ่มความเร็วแบ่งคลิป (PR #82), ขนาดตอนและความคืบหน้าการแบ่ง, UI/ชื่อฉบับร่าง/ยอดเครดิต, ข้อความล็อกอินและเครดิตไม่พอ/แจ้งเตือนหลังรับโพสต์ และส่งใหม่เฉพาะช่องทางที่ล้มเหลว โดยคง wizard 4 ขั้น หมวดแคปชั่นรายช่องทาง/ตอน เวลาแต่ละตอน และการกู้คำขอเดิม
- **Baseline/source:** verified `origin/main` `aca9d6dfbe79773f3b03a47c508b5b367d1636e4`; branch `codex/integrate-pending-mobile-fixes` ใน worktree เดิม เก็บ source WIP ทุกโฟลเดอร์และ generated Windows files แยกไว้ ไม่แทนทั้งไฟล์จาก branch เก่า
  - รวม commit เดิม PR #82 `41831297` ผ่าน merge `229d4fb7`; ความสามารถจาก WIP ที่เหลือนำมาปรับเฉพาะส่วนบน main ปัจจุบัน ดู [ตารางต้นทางและ commit ที่รวม](superpowers/plans/2026-11-12-pending-mobile-integration.md)
  - APK runtime source `4b698932d7986c91c57e091315c4d8c6cd698178`; CI source `ab57b54c1272d9ffcd9ad65ccc785b050ff9d3d1` มี runtime code ตรงกัน การเปลี่ยนหลัง build เป็น CI/skills/README เท่านั้น
- **การแก้ที่คงไว้:** input seek/bitrate ตามต้นฉบับ/ย้ายเฉพาะตอนที่เข้ารหัสแล้ว และแก้ membership โดยไม่คัดลอกต้นฉบับซ้ำ; ตอนที่เข้ารหัสมี short side ไม่เกิน 1080 โดยไม่ขยายต้นฉบับเล็ก แสดงความคืบหน้าตาม FFmpeg และตรวจผลก่อนครบ 100% แยกช่วงบันทึกร่าง
  - Home แสดงเครดิตโพสต์ที่ใช้ได้เป็นยอดเดียว ชื่อร่างจากแคปชั่นหรือเวลาท้องถิ่น Calendar ใช้ปุ่มสร้างแบบ outlined และ haptics เป็น optional พร้อม reduced-motion/platform-error guards; ไม่สั่นสำเร็จเมื่อกู้สถานะ FAILED/UNKNOWN
  - ข้อผิดพลาด Firebase/เครดิตมีไทยและอังกฤษ ตรวจเครดิตก่อนอัปโหลดใหม่ แต่ไม่ขวางการกู้ receipt ที่อาจถูกคิดเครดิตไปแล้ว ขอสิทธิ์แจ้งเตือนหลัง server รับโพสต์โดยไม่ผูกความสำเร็จของโพสต์กับการตั้งค่าแจ้งเตือน
  - ส่งใหม่เป็น intent ใหม่ รีเฟรชผลเดิมและเลือกเฉพาะช่องทางที่ล้มเหลว คงข้อความร่วม/รายช่องทางและค่าว่าง แต่ไม่ยืม upload/request/schedule เดิม ต้องเลือกวิดีโอและยืนยัน consent ใหม่ ปุ่มยกเลิกกลับรายละเอียดเดิม ส่วนส่งใหม่เสร็จกลับเส้นทางปกติของ shell
- **ตรวจสอบโค้ด:** targeted รวม **472 ผ่าน** ที่ `96aa4d08`; shell รอบสุดท้าย **102 ผ่าน** ที่ `4b698932`; analyze สะอาด; visual UI ไทย/อังกฤษ สว่าง/มืด 320dp/200% **4 กรณี / 12 ภาพ** พร้อมชุดทดสอบเฉพาะแต่ละกลุ่มในแผน
  - [CI 43092377399](https://github.com/NOI56/PostDeeMobile/actions/runs/43092377399) ที่ `ab57b54c` ผ่านทั้ง Mobile **5,829 / ข้าม 13 / 0 ล้มเหลว** และ API **4,196 / ข้าม 82 / 0 ล้มเหลว** พร้อม typecheck/build/Prisma/audit
  - CI รอบก่อน `43091592367` ใช้ stable ที่ขยับรุ่นและพบ deprecation 609 รายการ จึงตรึง Mobile/iOS workflow เป็น Flutter **3.44.1** / Dart **3.12.1** ให้ตรงกับ SDK ในเครื่อง ไม่ปิด diagnostics หรือย้าย Material API ระหว่างส่งมอบ; YAML/skill pointers และ Staging CI guard **21/21 ผ่าน**
- **APK ที่ติดตั้ง:** guarded Staging **12141**, package `com.postdee.postdee_mobile.staging`, ABI `x86_64`, Pixel_8 / `emulator-5554`; helper input build number **8141** + ABI offset **4000** ตรวจรุ่นจริงแล้ว
  - SHA-256 `e57d41d50cb72f3030411ee04a56addbc62bc5a402719ef41a9ebe20a5d6f6e8` ตรงกับ APK ที่ติดตั้งทั้งหลังอัปเดตและหลัง native QA; signer `014e1d98cb4c6161015f33be988d9a9bc43575c3adcf9226f9f8ee6948380cdb` ตรงกับรุ่นก่อน
  - API `https://postdee-api-staging.onrender.com`, Firebase `project-798caf7e-85b8-45e3-af7`, Firebase Auth เปิด/mock ปิด และ RevenueCat Test Store ผ่าน guarded helper; artifact และ receipts อยู่ใน `output/pending-mobile-integration-12141`
- **รักษาข้อมูล:** การติดตั้งปกติครั้งแรกหยุดเพราะพื้นที่ไม่พอและตรวจ JSON/journal **84 ไฟล์ hash ไม่เปลี่ยน** จากนั้นใช้สิทธิ์พักวิดีโอ 8 สำเนาเดิมที่เจ้าของอนุญาตไว้ อัปเดตและคืนครบพร้อม hash/mode/mtime; JSON/journal **84 ไฟล์ตรงก่อนเปิดแอป** ตาม `approved-private-buffer/private-buffer-install-result.json` สถานะ `installed_and_restored`
  - UID **10197** / internal volume เดิม ไม่ถอนแอป ล้างข้อมูล ย้าย volume หรือปรับ userdata ของ emulator หลังเปิดยังมีบัญชีเดิม **12 ฉบับร่าง** และ AI **412 เครดิต**
  - System UI เคย ANR จึง cold boot AVD เดิม `D:/.android/avd/Pixel_8.avd` โดยไม่โหลด snapshot (`-no-snapshot-load -gpu host -no-window`) และไม่เปลี่ยน userdata หลังบูตเปิดแอปและตรวจเส้นทางด้านล่างได้ ไม่ใช่การแก้โค้ด ANR
- **ตรวจ native แล้ว:** Home แสดงเครดิตโพสต์ใช้ได้รวม **800** และชื่อชุดคลิปจากแคปชั่น/เวลาบันทึก; เปิดโพสต์ล้มเหลวจริง → ส่งใหม่ → ขั้น Clip ว่าง → เลือก QA clip 4K 91 วินาที → ขั้น Caption มีข้อความเดิม → Cancel/Discard กลับรายละเอียดเดิม โดยไม่มีการสร้างโพสต์หรือใช้ AI เครดิต
  - ภาพที่ตรวจแล้ว: `pixel8-home-final.png`, `pixel8-failed-detail.png`, `pixel8-post-again.png`, `pixel8-post-again-video.png`, `pixel8-prefilled-caption.png`, `pixel8-cancel-return.png` ใน artifact directory
  - Calendar ผ่านการตรวจบนเครื่อง รวมปุ่มสร้างโพสต์แบบ outlined; คลิปทดสอบแถบสีสังเคราะห์ **91 วินาที / 2160×3840 / 2 fps** แบ่ง Facebook ช่วง **0–6** และ **88–91 วินาที** เห็น progress **0% → 30% → เสร็จ**
  - `ffprobe` ตรวจไฟล์จริงได้ **H.264 / 1080×1920 / 30 fps** ทั้งสองตอน ความยาว **6.0 / 3.0 วินาที** และ **180 / 90 เฟรม**; hash ต้นฉบับ `dea5142f…` ไม่เปลี่ยน ย้อน Clip ↔ Caption ใน wizard เดิมได้ และเลือกหมวด Facebook แล้วเห็นตอน 1/2 และ 2/2
  - ลบผ่าน UI เฉพาะชุดคลิปทดสอบ ต้นฉบับและตอนที่สร้างเพื่อ QA จนกลับมา **12 ฉบับร่างเดิม** หลังทดสอบบัญชี/เครดิตโพสต์ **800** / เครดิต AI **412** คงเดิม JSON ที่เทียบก่อนและหลัง QA **83/84 ไฟล์ hash ตรง** อีกหนึ่งไฟล์คือ settings JSON ของ Crashlytics ที่รีเฟรชตามปกติ; ร่างและ journal เดิมทุกไฟล์ไม่เปลี่ยน ไม่มีไฟล์เดิมหายหรือ JSON ของชุด QA ค้าง
- **ข้อจำกัดสภาพแวดล้อม:** พื้นที่ emulator เหลือประมาณ **600 MB**; ระหว่างตรวจ planner รอบแรกเป็นเวลานาน Android เก็บคืนไฟล์ชั่วคราวจาก picker โดยมี log `installd` ยืนยัน จึงคืน fixture ที่เราใช้ทดสอบ ตรวจ hash แล้วบันทึกผ่าน UI ก่อนทดสอบแบ่งสำเร็จ เป็นพฤติกรรม cache เดิมเมื่อพื้นที่น้อย ไม่ได้แก้ source เพื่อหลบปัญหา
- **ยังไม่ยืนยัน native:** บัญชีมี **0 ช่องทางเชื่อมต่อ** จึงยังไม่ยืนยัน Review/ส่งโพสต์จริงและการขอสิทธิ์แจ้งเตือนหลัง server รับโพสต์บนเครื่อง ชุด widget/storage tests ครอบคลุมโควตา การส่งและ receipt recovery; ไม่มีการส่งโพสต์หรือใช้เครดิต AI ระหว่าง QA
- **สถานะ merge/push:** [PR #84](https://github.com/NOI56/PostDeeMobile/pull/84) รวมเข้า main แล้วที่ `41dbea29ee2b59fa24ce4effd6408d8937198122`; GitHub ยืนยัน [PR #82](https://github.com/NOI56/PostDeeMobile/pull/82) เป็น merged ผ่าน ancestry เดิมด้วย main tree ตรงกับ delivery head `a534f9ff` และ runtime ตรงกับ CI/APK ข้างต้น commit หลังตรวจมีเพียงเอกสาร ใช้ `[skip ci] [skip render]` เพื่อไม่ deploy Production ห้ามตีความ dirty source worktree เดิมเป็นงานที่ยังไม่มีใน main นี้อีก
- **API/ฐานข้อมูล/Production:** API code ตรงกับ Live Staging `4fd447c8` เดิม ไม่มี API/schema/dependency/environment ของแอป/feature flag เปลี่ยน ไม่ต้อง deploy API หรือ migration เพิ่ม และไม่เปลี่ยน Production
  - ตรวจ hosted ล่าสุด: Staging ยัง Live ที่ `dep-dbq7rsl9fdbs73dkqhe0` / `4fd447c8` และ auto-deploy ปิด; `/health` 200, `/ready` 200 (database/queue `ok`), `GET /posts` แบบไม่ล็อกอินได้ 401 ส่วน Production ยังคง suspended

## หน้าสร้างโพสต์ร่วมกันทั้งคลิปปกติและคลิปแบ่ง — 12 พฤศจิกายน 2026

- **สาเหตุ:** หลังคืนหมวดแคปชั่นแล้ว บางส่วนยังใช้ตัวสร้าง UI แยกกัน: ลำดับหมวดของชุดคลิปอิงลำดับตอน, ตัวนับใต้แคปชั่นหลักปรากฏตามช่องทางที่เลือกไว้ล่วงหน้า และ Back/ขั้นคลิปของชุดคลิปยังเรียกออกจากหน้า
- **ขอบเขตที่เจ้าของยืนยัน:** คง 4 ขั้นในหน้าสร้างโพสต์เดียวกัน เอารายการตัวนับใต้แคปชั่นหลักออกทั้งสองแบบ แต่ยังแจ้งข้อความเกินกำหนด คงหมวดช่องทางและแคปชั่น/กำหนดเวลาแยกตอน
- **Baseline:** เริ่มจาก verified `main` / `origin/main` `d9c955cb`; branch `codex/unify-split-wizard-layout` ใน worktree เดิม จากนั้น fetch และรวม main `e4f9c393` (กติกาเริ่มจาก main ร่วมกับ Claude Code) เป็น delivery head `cb5a9714` โดย Mobile/API tree ยังตรงกับ source `3185c0c5`; เก็บงานค้างและ Windows generated plugin files แยกไว้
- **การแก้:** รองรับขั้น 0–3 ใน uploader เดิม แสดงต้นฉบับและตอนที่เตรียมไว้เมื่อย้อนขั้นคลิป ใช้ dropdown, `PublishSchedulePanel`, `PublishReviewSummary` และ footer ร่วมกัน; อ่านสถานะพร้อมจากแต่ละตอน ไม่ใช้ความยาวต้นฉบับตัดสินแทน
- **คงข้อมูล:** ไม่สร้างชุด/เปลี่ยนต้นฉบับใหม่เมื่อย้อนขั้น; คง source backup, แคปชั่นเฉพาะตอนและค่าว่าง, ช่องทางที่เลือก, เวลาแต่ละตอน, request/media IDs, receipts, account guards และการล็อกเมื่อเริ่มส่ง หน้าปกรายตอนยังแก้ได้ในตรวจทาน
- **ตรวจสอบ:** regression ตัวนับยืนยัน RED ก่อนแก้; analyze ไม่มีปัญหา; Mobile suite เต็ม **5,729 ผ่าน / 13 ข้าม / 0 ล้มเหลว** ชุดการส่ง/บัญชี/ร่าง/นำทางที่ขยายผ่าน 82 กรณี และ visual 7/7 พร้อมภาพ 36 ภาพ (ไทย/อังกฤษ สว่าง/มืด จอเล็ก/ตัวอักษรใหญ่)
  - source `3185c0c560bd48384c11b0886c5d1192e09d4442` ใน [PR #83](https://github.com/NOI56/PostDeeMobile/pull/83); [CI 43068186060](https://github.com/NOI56/PostDeeMobile/actions/runs/43068186060) ผ่านทั้ง Mobile และ API (API 4,196 / ข้าม 82 พร้อม typecheck/build/Prisma/audit)
- **Merge/push:** [PR #83](https://github.com/NOI56/PostDeeMobile/pull/83) รวมเข้า remote main แล้วที่ `55a2d2ffe2a78dbcc1e8078043afeeaf05419c09` ด้วย `[skip ci] [skip render]`; ตรวจ Mobile/API tree ของ merge main ตรงกับ source ที่ทดสอบและสร้าง APK `3185c0c5` การเปลี่ยนหลัง source เป็นเอกสารและกติกา main ร่วมกันเท่านั้น
- **APK ที่ติดตั้งแล้ว:** guarded Staging **12140**, package `com.postdee.postdee_mobile.staging`, เฉพาะ ABI `x86_64` ของ Pixel_8 (`emulator-5554`); helper input build number 8140 + Android ABI offset 4000 ตรวจ `aapt` ยืนยันรุ่นจริงแล้ว
  - SHA-256 `5d526195e44dbab69afcb96a6a828612d3bc7b13eb08af3c5cbdf8edd4236014` ตรงกับ APK บนเครื่องทั้งหลังติดตั้งและหลังตรวจ UI; signer ตรงกับ APK 12139 เดิม; Firebase project `project-798caf7e-85b8-45e3-af7`, API Staging และ RevenueCat Test Store ผ่าน helper guard
  - artifact/receipt/ภาพอยู่ใน `output/shared-wizard-12140`; ก่อนหน้านี้พบ APK รุ่น 12140 จากงาน `D:/PostDeeMobile/.worktrees/clip-split-speed` แทรกเข้ามา (`5cca9864...`) จึงหยุดรอเจ้าของตามคำขอ เมื่อเจ้าของสั่งให้ทำต่อแล้วจึงอัปเดตด้วย guarded updater และตรวจ hash ที่ติดตั้งตรงกับ artifact ข้างต้น
  - คืนวิดีโอที่พักไว้ครบ **8 สำเนา** พร้อมตรวจ hash, mode และ mtime; JSON/ร่าง/journal ทั้ง **84 ไฟล์ hash ไม่เปลี่ยนก่อนเปิดแอป** ผลอยู่ใน `retry-after-foreign-install/private-buffer-install-result.json` UID **10197** และ internal volume เดิม ไม่ล้างข้อมูล/ย้าย volume/ถอนแอป ตัว decoder สำหรับคืนไฟล์ใช้พื้นที่ files เพื่อป้องกัน Android เก็บคืน cache ตอนพื้นที่น้อย
  - Emulator เคยมี ANR ทั้งระบบและแอป จึง reboot ตามปกติโดยไม่ wipe ข้อมูล หลังบูตกลับมาแอปเปิดได้ มีแถบ STAGING และบัญชีเดิมพร้อม **12 ฉบับร่าง** เครดิต AI **112 รายเดือน + 300 เติม = 412**; ไม่ได้แก้ระบบล็อกอิน
- **ตรวจบนเครื่อง:** เปิดชุดคลิปเดิมและกด Caption → Clip → Caption ภายใน uploader เดิม ข้อความแคปชั่นยังอยู่และไม่มีรายการตัวนับใต้แคปชั่นหลัก; เปิดแคปชั่นแยกแล้วหมวดเรียง TikTok → YouTube Shorts → Instagram Reels → Facebook Reels และ Facebook แสดงทั้ง 3 ตอนภายในหมวดเดียวกัน
  - คืนสวิตช์แคปชั่นแยกเป็นปิดตามเดิมหลังทดสอบ กดขั้น Channels ได้ใน uploader เดิม และเมื่อกด Review จะคงอยู่ Channels พร้อมแจ้งว่า TikTok ไม่ได้เชื่อมต่อ ตามสถานะบัญชี โดยไม่ได้เชื่อมบัญชีหรือส่งโพสต์
  - ภาพหลัก: `pixel8-split-video-ready.png`, `pixel8-caption-return-ready.png`, `pixel8-split-menu.png`, `pixel8-facebook-parts-list.png`, `pixel8-final-caption.png`, `pixel8-channels.png` และ `pixel8-review-gate.png` ใน artifact directory ข้างต้น
- **ข้อจำกัด:** บัญชีบนเครื่องมี **0/4 ช่องทางเชื่อมต่อ** จึงยังไม่ได้เข้าตั้งเวลาใน Review บนเครื่องจริง; การตั้งเวลารายตอน/ส่ง/กู้ receipts ยืนยันด้วย widget/storage tests ไม่ได้กดสร้าง AI แบบเสียเครดิตหรือส่งโพสต์จริง
- **API/ฐานข้อมูล:** ไม่มี API/schema/dependency/environment/feature flag เปลี่ยน; `API.md` สัญญาเดิมยังใช้ได้ ไม่ต้อง migration หรือ deploy API เพิ่ม และไม่แตะ Production

## ติดตั้ง APK 12139: หมวดแคปชั่นสำหรับคลิปปกติ — 11 พฤศจิกายน 2026

- **สาเหตุ:** PR #80 คืนหมวดช่องทางเฉพาะชุดคลิปแบ่ง แต่คลิปปกติยังแสดง editor ทั้งสี่ช่องทางเรียงกัน จึงเพิ่มตัวเลือกหมวดให้คลิปปกติด้วย เลือกช่องทางแล้วแสดง editor เดียว; คลิปแบ่งยังแสดงตอนของช่องทางนั้น
- **Baseline/merge:** verified `origin/main` `887b7777`; [PR #81](https://github.com/NOI56/PostDeeMobile/pull/81) รวมเป็น main `fbd6c11e9145471e0699e5c5a29b4339203d03f8` โดยใช้ `[skip render]`
  - APK source `bae90f99bf3a96457ed94d925360bc90a3f2db61` มี Mobile/API tree ตรงกับ merge main; ไม่มี API, Android config, package dependency หรือ feature flag เปลี่ยน
  - เก็บข้อความทุกช่องทางและค่าที่ตั้งใจลบว่างไว้ การเปลี่ยนหมวดไม่เปลี่ยน AI targets หรือช่องทางโพสต์ และยังแก้ข้อความระหว่างรอ AI ได้
  - เมื่อข้อความผิดเงื่อนไข จะเปิดหมวดนั้นให้แก้ พร้อม inline error สำหรับช่องว่าง โดยไม่ติด error ให้แคปชั่นหลักที่มีข้อความแล้ว; YouTube ที่มีชื่อคลิปยังใช้คำอธิบายว่างได้
- **ไฟล์หลัก:** `uploader_caption_controls.dart`, `uploader_screen.dart`, regression ใหม่ `uploader_caption_platform_category_test.dart` และปรับ helper/tests เดิมให้เลือกหมวดผ่าน UI; ดูรายการทั้งหมดใน PR
- **ตรวจสอบ:** exact head `bae90f99` ผ่าน [CI 43050415578](https://github.com/NOI56/PostDeeMobile/actions/runs/43050415578)
  - Mobile **5,721 ผ่าน / 13 ข้าม / 0 ล้มเหลว**, API **4,196 ผ่าน / 82 ข้าม / 0 ล้มเหลว** พร้อม analyze/typecheck/build/Prisma/audit
  - regression หมวดใหม่ 10 กรณี; focused รอบสุดท้าย 44/44 ครอบคลุมแคปชั่น, title-only, preview, submission, split และ owner guards
  - local full รอบแรกผ่าน 5,718 / ข้าม 13 และพบ test preview เดิมหนึ่งกรณีที่ยังเลื่อนหา editor ที่ซ่อนอยู่; ปรับให้เลือกหมวดแล้วทั้งไฟล์ผ่าน 4/4 ก่อน CI รอบสุดท้ายผ่านครบ
- **APK ที่ติดตั้ง:** `com.postdee.postdee_mobile.staging` รุ่น **12139**, สร้างด้วย guarded Staging helper; Firebase project `project-798caf7e-85b8-45e3-af7`, API `https://postdee-api-staging.onrender.com`
  - SHA-256 `1411e07e5cfa0d483a5ca569476c37a2e8107969dfd06b5484926132c5eed7ac`
  - local artifact `output/normal-caption-categories-12139/postdee-staging-12139.apk` และ `build-receipt.json`; APK 12138 เป็น candidate ก่อนเก็บ inline error เพิ่ม
- **ติดตั้งและตรวจ native แล้ว:** หลังเจ้าของสั่ง **“ติดตั้งบน Pixel_8”** ตรวจ main/device ใหม่และอัปเดตด้วย guarded updater บน Pixel_8 / `emulator-5554` จากรุ่น **12138 → 12139**; UID **10197** และ internal volume คงเดิม ตรวจ SHA-256 ของ APK บนเครื่องตรงกับ artifact ข้างต้น
  - พื้นที่ติดตั้งไม่พอ เจ้าของอนุญาตให้สำรองและพักไฟล์ทดสอบ 3 ไฟล์ แล้วพักวิดีโอในฉบับร่าง 8 สำเนาชั่วคราว เพิ่มเติมมีไฟล์ QA ของงานนี้อีก 1 ไฟล์ ทั้งหมดคืนครบพร้อมตรวจ SHA-256 ก่อนเปิดแอป; manifest ฉบับร่างทั้ง **44 ไฟล์ hash ไม่เปลี่ยน** ไม่ถอนแอป ไม่ล้างข้อมูล ไม่ย้าย volume และไม่ปรับดิสก์ emulator
  - เปิดแอปได้พร้อมแถบ **STAGING**, ล็อกอินเดิม, ฉบับร่าง **12 รายการ** และโควตา AI **412 เครดิต** (รายเดือน 112 + เติม 300) ตรวจคลิปปกติ: เปิดแคปชั่นแยกแล้วเลือกหมวด TikTok → YouTube Shorts แสดง editor ของหมวดเดียว พร้อมปุ่มสร้างแคปชั่นด้านบนและฟันเฟือง
  - หลักฐาน local `pixel8-normal-categories.png`, `pixel8-category-menu.png`, `pixel8-normal-youtube.png`, `build-receipt.json` และ `private-buffer-install-result.json` ใน artifact directory; รอบนี้ไม่สร้าง AI แบบเสียเครดิตและไม่โพสต์จริง
- **API/ฐานข้อมูล:** ไม่ต้อง deploy API หรือทำ migration; pricing Standard 1 / Smart 2 ต่อครั้งยังใช้ API Staging `4fd447c8` เดิม ไม่ได้เปลี่ยน Production หรือกด AI/โพสต์จริงในการตรวจรอบนี้
- **งานค้างที่รักษาไว้:** ไม่แตะ checkout `D:/PostDeeMobile` ที่มีงานค้าง; Windows plugin registration ที่ Flutter สร้างใหม่ใน worktree ไม่รวมใน commit และ artifact ทั้งหมดอยู่นอก Git

## Deploy main `4fd447c8` (คืนหมวดแคปชั่นคลิปแบ่ง / คิด AI ต่อครั้ง) และ APK 12137 — 11 พฤศจิกายน 2026

- **ที่มา:** รวมคลิปปกติและคลิปแบ่งไว้ใน wizard เดียว ย้ายสร้างแคปชั่นขึ้นบนพร้อมฟันเฟือง และคืนหมวดช่องทางเดิมตามที่เจ้าของยืนยัน: เลือกช่องทางแล้วเห็นตอนของช่องทางนั้น ถ้าไม่แบ่งจะแสดงช่องเดียว มีปุ่มกลับไปใช้แคปชั่นร่วม และตั้งเวลาแต่ละตอนในขั้นตรวจทาน
- **Merge/push:** [PR #80](https://github.com/NOI56/PostDeeMobile/pull/80) รวมเป็น main `4fd447c8b739396824192ec6bfb5a8bbd7884e61` โดยมี `[skip render]`
  - PR head `347227cc` ผ่าน Backend API และ Flutter Mobile ใน [CI 43035479411](https://github.com/NOI56/PostDeeMobile/actions/runs/43035479411)
  - main SHA เดียวกับที่ deploy ผ่านทั้งสองงานใน [CI 43037988763](https://github.com/NOI56/PostDeeMobile/actions/runs/43037988763); [Build iOS IPA 43037988973](https://github.com/NOI56/PostDeeMobile/actions/runs/43037988973) แบบ No Codesign ผ่านด้วย
  - main checkout ที่สะอาดในเครื่อง fast-forward จาก `e4004355` มาเป็น source ล่าสุดแล้ว ไม่แตะ checkout `D:/PostDeeMobile` ที่มีงานค้าง
- **API Staging:** deploy [`dep-dbq7rsl9fdbs73dkqhe0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbq7rsl9fdbs73dkqhe0) จาก main `4fd447c8`
  - Live **21:40:13 น. วันที่ 11 พ.ย. 2026** (14:40:13 UTC) แทน `df2367b4` / `dep-dbp1coijnfac7394goag`
  - ไม่เปลี่ยน env, provider หรือโควตาแพ็กเกจ; Standard ใช้ 1 เครดิตต่อครั้ง และ Smart 2 เครดิตต่อครั้ง ไม่คูณจำนวน 1–4 ช่องทาง
  - API ยอมรับรูปแบบ request และยอดยืนยันเดิมของแอปเก่า แต่หักตามราคาใหม่ที่ต่ำกว่า เก็บ response field เดิมไว้
- **Migration:** ไม่มี migration ใหม่; log ยืนยัน `31 migrations found` และ `No pending migrations to apply.`
- **ตรวจหลัง deploy:** `/health` 200; `/ready` 200 โดย database/queue `ok` และ `Cache-Control: no-store`; `GET /posts`, `GET /captions/quota`, `POST /captions/generate-from-clip` แบบไม่ล็อกอินได้ 401
  - ไม่พบ application error ในช่วงเปิดระบบ; social publishing ยังเป็น `mode=enabled; publisher=postpeer` และ activation guard ผ่าน
- **APK:** `com.postdee.postdee_mobile.staging` รุ่น **12137**, build จาก `347227cc` ซึ่งมีโค้ด Mobile/API ตรงกับ merge main `4fd447c8`
  - SHA-256 `a9dac8a7bb497f5b42d9eb478b093d094d4bb7532ee4467b892e1536f22b97b2` ตรงกับ APK ที่ติดตั้งจริง
  - อัปเดต Pixel_8 (`emulator-5554`) ด้วย `Invoke-PostDeeAndroidApkUpdate`; UID 10197 และ internal volume เดิม ไม่ uninstall/clear data; ยังล็อกอินและมี 9 ฉบับร่างเดิม
  - ตรวจบนเครื่อง: Facebook แสดงตอน 1/2 และ 2/2 ในหมวดเดียวกัน; YouTube ที่ไม่แบ่งแสดง editor เดียว; เปิดแคปชั่นแยกหลัง API Live แล้วโหลดโควตาสำเร็จและไม่มีข้อความรอระบบเครดิตต่อครั้ง
  - เครดิต AI ยังเป็นรายเดือน 112 + เติม 300 = 412 เครดิต; ทดลองสลับหมวดโดยไม่แก้ข้อความเดิมและไม่บันทึกการเปลี่ยนแปลงชั่วคราว
- **ทดสอบในเครื่อง:** Mobile ชุดหมวด 5,711 ผ่าน / 13 ข้าม; regression สุดท้าย 26 ผ่าน; analyze ไม่มีปัญหา; API 4,196 ผ่าน / 82 ข้าม พร้อม typecheck/build/Prisma และ PostgreSQL caption reservation/refund 7/7
- **ข้อจำกัด:** ไม่ได้กด AI แบบเสียเครดิตหรือส่งโซเชียลจริง บนเครื่องยังแสดง 0 ช่องทางที่เชื่อมต่อ จึงยืนยัน scheduling/submission/recovery ด้วย widget/storage tests; ไม่ได้อัปโหลด App Store/Play Store
  - local journal v2 สำหรับการเลือกบางช่องทางยังไม่รองรับการ downgrade แอป เพราะ recovery ของรุ่นเก่าอาจกู้ backup v1; ดู [แผนและข้อจำกัด](superpowers/plans/2026-11-11-unified-caption-wizard.md)
- **Production:** ไม่ได้ deploy/resume/เปลี่ยนค่า; service ยัง suspended และ `updatedAt` เดิม 2026-10-05

## Deploy main `df2367b4` (AI แคปชั่นโหมดมาตรฐานสั้นลง) — 10 พฤศจิกายน 2026

- **ที่มา:** เจ้าของเห็นว่าโหมดมาตรฐาน (1 เครดิต รุ่น 2.5) คิดแคปชั่นยาวเกือบเท่าคำพูดทั้งคลิป ส่วนโหมดฉลาดพิเศษปกติ
  - log `AI caption trace` ยืนยันว่ารอบนั้นเป็น Standard 2.5 สำเร็จใน 10.8 วินาที
  - ขั้นตรวจของ 2.5 เขียนร่างที่สั้นอยู่แล้วทับด้วยคำพูดในคลิป
- **Merge:** PR #74 merge เป็น main `df2367b4` (หัวข้อมี `[skip render]`)
  - CI รอบที่ PR สั่ง (run 42671205605) GitHub ไม่ได้สร้างงาน Backend API ทั้งรอบจึงขึ้น failure (Flutter Mobile ผ่าน) และกดรันซ้ำไม่ได้
  - สั่งรอบใหม่ด้วยมือกับ SHA เดิม `d262616e` (run 42674733045) ผ่านทั้ง Backend API และ Flutter Mobile ก่อน merge สถานะ CLEAN
- **API Staging:** deploy [`dep-dbp1coijnfac7394goag`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbp1coijnfac7394goag) จาก main `df2367b4`
  - Live 01:53 น. วันที่ 10 พ.ย. (18:53 UTC วันที่ 9 พ.ย.) แทน `d9661986` (`dep-dbov0a3ncjis73a30kcg`)
  - ส่วนที่ต่างจากตัวเดิมฝั่ง API มีเฉพาะ PR #74 ส่วน PR #70/#72/#73 แก้แอปมือถือ
  - ไม่ได้เปลี่ยน env และโหมดฉลาดพิเศษยังเปิดอยู่
- **Migration:** ไม่มีที่ค้าง (`31 migrations found` / `No pending migrations to apply.`)
- **ตรวจหลัง deploy:**
  - `/health` ได้ 200 และ `/ready` ได้ 200 (database และ queue ok, `Cache-Control: no-store`)
  - `GET /posts`, `GET /captions/quota` และ `POST /captions/generate-from-clip` แบบไม่ล็อกอินได้ 401
  - log ตอนเปิดระบบไม่มี error และ social publishing ขึ้น `mode=enabled; publisher=postpeer`
- **ทดสอบก่อน deploy:** Gemini จริงด้วยคีย์ฟรีในเครื่อง
  - โหมดมาตรฐานกับคลิปจตุจักรได้ 84 และ 99 ตัวอักษร (เดิม 200–480)
  - รีวิวข้อเสียยังคงคำว่า "ไม่แนะนำให้ซื้อ"
  - โหมดฉลาดพิเศษยังปกติ
- **ยังไม่ได้ทดสอบ:**
  - ยังไม่ได้กดสร้างแคปชั่นบนแอปกับ Staging หลัง deploy (รอเจ้าของลอง)
  - สาเหตุที่โหมดมาตรฐานคืนตัวเลือกแค่ 1 ข้อกับคลิปจตุจักร
- **APK:** ไม่ต้อง build ใหม่ เพราะแก้เฉพาะ API
- **Production:** ไม่ได้แตะ

## APK 12129 จาก main `6a92efaa` (PR #72 และ #73) — 10 พฤศจิกายน 2026

- **ที่มา:** เจ้าของขอให้เปิดแอปและเช็คว่าเป็นตัวล่าสุดไหม พบว่า Pixel_8 ยังเป็น APK 12128 (sha256 `2151d837…`) จาก PR #70 (`eba711ed`) จึงขาด PR #72 (`06075b5f`, เอาเงา กรอบซ้อน และหัวข้อซ้ำออก) และ PR #73 (`be156670`, หน้าเทมเพลตภาษาอังกฤษและหัวกลุ่มคลิปแบบเดียวกัน) ซึ่งแก้เฉพาะแอปมือถือ เจ้าของสั่งให้ติดตั้งตัวล่าสุด
- **API Staging:** ไม่ต้อง deploy ใหม่ เพราะ Staging Live ที่ `d9661986` (`dep-dbov0a3ncjis73a30kcg`) และ `apps/api` ไม่ต่างจาก main `6a92efaa`
- **APK:**
  - build 12129 (`app-x86_64-debug.apk`, sha256 `227743bef11e14877e5e4377a620084e85ce880bd2b235f3c53936f0c4454478`) จาก main `6a92efaa` ด้วย `postdee-staging.ps1 -Command build-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8129` ใน worktree ที่ detached ตรง main
  - ติดตั้งบน Pixel_8 ด้วย `Invoke-PostDeeAndroidApkUpdate`: UID 10197 เดิม และเลข version ขึ้นจาก 12128
  - hash ของ APK ในเครื่องตรงกับไฟล์ที่ build
  - ข้อมูลในแอปยังอยู่: `files/` 1.8 GB, `app_flutter/` 104 MB และร่าง 23 รายการ หลังติดตั้งเหลือที่ว่าง `/data` 924 MB
- **ตรวจบนเครื่อง:**
  - แอปเปิดได้ มีแถบ STAGING ยังล็อกอินอยู่ และหน้าหลักโหลดแพ็กเกจกับโพสต์จาก Staging ได้
  - หน้าแก้ไขโปรไฟล์เป็นแบบของ PR #72: รูปโปรไฟล์วงกลมเรียบ ไม่มีเงา และพื้นหลังเดียวกับธีม ไม่มีแถบขาวด้านบน
  - บัญชีที่ล็อกอินอยู่คือบัญชีทดสอบตัวที่สอง (Pro) ซึ่งถอดการเชื่อม YouTube ไปตั้งแต่ 25 ต.ค. จึงขึ้น "เชื่อมแล้ว 0/4 ช่องทาง" ตามที่ควรเป็น
- **Emulator:** บูตครั้งแรก adb ค้างที่ `offline` และ `kill-server`/`reconnect` ไม่ช่วย จึงปิด emulator แล้วบูตใหม่ด้วย `-no-snapshot-load` ข้อมูลไม่หาย เปิดแอปครั้งแรกขึ้นหน้า login (กู้ session ไม่ทันตอนเน็ตเพิ่งเริ่ม) พอ force-stop แล้วเปิดใหม่ก็เข้าระบบได้
- **ยังไม่ได้ทดสอบ:** หน้าเทมเพลตของ PR #73 บนเครื่อง (ยืนยันจาก hash ว่า APK มาจาก main ชุดเดียวกัน) และยังไม่ได้ลองโพสต์หรือสร้างแคปชั่น
- **Production:** ไม่ได้แตะ

## Deploy main `d9661986` (log เวลา AI แคปชั่นทีละคำขอ) — 9 พฤศจิกายน 2026

- **ที่มา:** หลังแก้ PR #69 เจ้าของลองในแอปแล้วขึ้น "AI ยังไม่ว่างตอนนี้" (หมดเวลา 30/60 วินาที ไม่เสียเครดิต) แต่ Staging ไม่มี log บอกว่าเวลาหมดไปกับขั้นไหน
  - ตอนหมดเวลาหรือแอปเลิกรอ เซิร์ฟเวอร์ไม่เขียนอะไรเลย ส่วนการเริ่มตัวสำรองส่งไป Sentry อย่างเดียว
  - ลองคลิปเดิมในเครื่องแล้ว ตัวสำรองทำงานได้: 2.5 โดน 429 แล้ว 3.1 ตอบใน 13 วินาที
- **Merge:** PR #71 merge เป็น main `d9661986` (หัวข้อมี `[skip render]`)
  - ก่อน merge ผลตรวจผ่านครบ (Backend API และ Flutter Mobile ใน run 42560331462) และสถานะ CLEAN
- **API Staging:** deploy [`dep-dbov0a3ncjis73a30kcg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbov0a3ncjis73a30kcg) จาก main `d9661986`
  - Live 23:10 น. (16:10 UTC) แทน `6b37ebba` (`dep-dbok79brjlhs73bnv40g`)
  - ไม่ได้เปลี่ยน env และโหมดฉลาดพิเศษยังเปิดอยู่
  - หลัง deploy มี PR #70 (`febf83b4`) เข้า main แต่แก้เฉพาะแอปมือถือและ skill ไม่ต้อง deploy API ใหม่
- **Migration:** ไม่มีที่ค้าง (`31 migrations found` / `No pending migrations to apply.`)
- **ตรวจหลัง deploy:**
  - `/health` ได้ 200 และ `/ready` ได้ 200 (database และ queue ok, `Cache-Control: no-store`)
  - `GET /posts`, `GET /captions/quota` และ `POST /captions/generate-from-clip` แบบไม่ล็อกอินได้ 401
  - log ตอนเปิดระบบไม่มี error และ social publishing ขึ้น `mode=enabled; publisher=postpeer`
- **วิธีอ่าน:** ค้นคำว่า `AI caption trace` ใน log ของ `postdee-api-staging` (รูปแบบอยู่ใน `API.md` หัวข้อ "Caption trace log")
  - ถ้าไม่มีบรรทัดนี้ของรอบที่กด แปลว่าคำขอไปไม่ถึง API (แอปหมดเวลาตอนเตรียมหรืออัปโหลดคลิป)
- **ยังไม่ได้ทดสอบ:** ยังไม่มีบรรทัด trace จริงบน Staging เพราะต้องกดสร้างแคปชั่นจากแอปที่ล็อกอินแล้ว (รอเจ้าของลอง)
- **APK:** ไม่ต้อง build ใหม่ เพราะแก้เฉพาะ API
- **Production:** ไม่ได้แตะ

## Deploy main `6b37ebba` (แก้ AI แคปชั่นไม่คิดให้คลิปที่พูดชัด) — 9 พฤศจิกายน 2026

- **ที่มา:** เจ้าของลองบนแอปด้วยคลิปผู้หญิงพูดเรื่องตลาดจตุจักรและนั่งเรือ เสียงพูดชัด แต่ขึ้นว่า "AI ยังจับเนื้อหาคลิปได้ไม่พอ" (ไม่เสียเครดิต) พบสาเหตุ 3 ข้อ:
  - รุ่น 2.5 ตอบว่าข้อมูลไม่พอ เพราะในคลิปไม่มีสินค้า
  - ตัวสำรอง 3.1 บางครั้งตอบ JSON ห่อไว้ใน `[ ]`
  - แฮชแท็กภาษาอังกฤษที่ปนในแคปชั่นไทยทำให้ทั้งแคปชั่นถูกตีตก
- **Merge:** PR #69 merge เป็น main `6b37ebba` (หัวข้อมี `[skip render]`)
  - ก่อน merge ผลตรวจผ่านครบ (Backend API และ Flutter Mobile ใน run 42556978862) และสถานะ CLEAN
- **API Staging:** deploy [`dep-dbok79brjlhs73bnv40g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbok79brjlhs73bnv40g) จาก main `6b37ebba`
  - Live 10:54 น. (03:54 UTC) แทน `1e0472a6` (`dep-dboctf15efls73dguu0g`)
  - ไม่ได้เปลี่ยน env และโหมดฉลาดพิเศษยังเปิดอยู่
- **Migration:** ไม่มีที่ค้าง (`31 migrations found` / `No pending migrations to apply.`)
- **ตรวจหลัง deploy:**
  - `/health` ได้ 200 และ `/ready` ได้ 200 (database และ queue ok, `Cache-Control: no-store`)
  - `GET /posts`, `GET /captions/quota` และ `POST /captions/generate-from-clip` แบบไม่ล็อกอินได้ 401
  - log ตอนเปิดระบบไม่มี error และ social publishing ขึ้น `mode=enabled; publisher=postpeer`
- **ทดสอบก่อน deploy:** ส่งคลิปเดิมพร้อมภาพ 10 ภาพเข้า Gemini จริง (คีย์ฟรีในเครื่อง) รุ่น 2.5, 3.5 และ 3.1 ได้แคปชั่นครบทั้ง 3 รุ่น
- **APK:** ไม่ต้อง build ใหม่ เพราะแก้เฉพาะ API แอปที่ติดตั้งอยู่ใช้ได้เลย (ไม่ได้ติดตั้งแอปใหม่ในรอบนี้)
- **ยังไม่ได้ทดสอบ:** ยังไม่ได้กดสร้างแคปชั่นบนแอปกับ Staging หลัง deploy (รอเจ้าของลอง)
- **Production:** ไม่ได้แตะ

## Merge PR #68 (ระบบหน้าตาเดียวทั้งแอป) และ APK 12127 — 9 พฤศจิกายน 2026

- **ที่มา:** หลังติดตั้ง APK 12126 จาก main หน้าตาแอปดูเหมือนย้อน เพราะงานปรับ UI ยังอยู่ใน PR #68 (`claude/ui-consistency`) ที่ยังไม่ merge ส่วน build 12125 ที่ติดตั้งไว้ก่อนหน้ามาจาก branch นั้น เจ้าของสั่งให้ merge แล้วติดตั้งใหม่
- **Merge:**
  - PR #68 merge เป็น main `fab1d86a` (หัวข้อมี `[skip render]`)
  - ก่อน merge ผลตรวจทุกรายการผ่าน (Backend API, Flutter Mobile, run 42514687953) และสถานะ CLEAN
  - แก้เฉพาะฝั่งแอปและเอกสาร ไม่แตะ API จึงไม่ต้อง deploy Staging ใหม่
- **APK:**
  - build 12127 (`app-x86_64-debug.apk`, sha256 `cb2e02b334e91fefb7450b86addc02b293a9272b789e2426ca4ece71e0bbc1c7`) จาก main `fab1d86a` ด้วย `--build-number=8127`
  - ติดตั้งบน Pixel_8 ด้วย `Invoke-PostDeeAndroidApkUpdate`: UID 10197 เดิม และเลข version ขึ้นจาก 12126
- **ตรวจบนเครื่อง:**
  - หน้าหลักเป็นแบบใหม่ (หัวข้อ "หน้าหลัก" และสถานะ "ส่งสำเร็จ / ส่งไม่สำเร็จ")
  - ยังล็อกอินอยู่ และร่างที่บันทึกไว้ยังอยู่
  - บัญชีแสดงแพ็กเกจ Pro
  - หน้าแคปชั่นมีปุ่ม "โหมด AI" ให้เลือก มาตรฐาน · 1 เครดิต/ช่องทาง และ ฉลาดพิเศษ · 2 เครดิต/ช่องทาง ซึ่งยืนยันว่า Staging เปิดโหมดฉลาดแล้ว
- **ยังไม่ได้ทดสอบ:** ยังไม่ได้กดสร้างแคปชั่นจริง จึงไม่ได้ใช้เครดิตและไม่ได้เรียก Gemini
- **Production:** ไม่ได้แตะ

## Deploy main `126a63ea` (โหมด AI แคปชั่น) และ APK 12126 — 9 พฤศจิกายน 2026

- **API Staging:** deploy [`dep-dboco4uc6qcc73d9pf4g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dboco4uc6qcc73d9pf4g)
  จาก main `126a63ea` (PR #67) Live 02:24 น. วันที่ 9 พ.ย. (19:24 UTC วันที่ 8 พ.ย.)
  แทน `d69a04a4` (`dep-dbmko7vrkulc73ehr7c0`) CI ของ SHA นี้ (CI + Build iOS IPA) ผ่านแล้ว
- **Migration:** ไม่มีที่ค้าง (`31 migrations found` / `No pending migrations to apply.`)
- **ตรวจหลัง deploy:**
  - `/health` 200
  - `/ready` 200 (database และ queue ok, `Cache-Control: no-store`)
  - `GET /posts` และ `GET /captions/quota` แบบไม่ล็อกอิน 401
  - log ตอนเปิดระบบไม่มี error และ social publishing `mode=enabled; publisher=postpeer`
- **ยังไม่ได้ตั้งค่า env:**
  - `AI_CAPTION_SMART_ENABLED` ยังไม่ถูกตั้งบน service ค่าเริ่มต้นคือ `false` โหมดฉลาดพิเศษจึงยังซ่อนอยู่
  - ค่าใน `render.staging.yaml` ไม่ได้ sync เข้า service เอง
  - ส่วนรุ่นของโหมดฉลาดและตัวสำรองใช้ค่าเริ่มต้นในโค้ด (3.5 / 3.1)
- **อัปเดต 02:35 น. (เจ้าของอนุมัติ):** ตั้ง `AI_CAPTION_SMART_ENABLED=true` บน `postdee-api-staging` ระบบ deploy ใหม่เป็น [`dep-dboctf15efls73dguu0g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dboctf15efls73dguu0g)
  - deploy นี้มาจาก main `1e0472a6` ซึ่งต่างจาก `126a63ea` แค่เอกสาร Live 19:35 UTC
  - ผลตรวจ: `/health` 200 และ `/ready` 200 (database/queue ok); `/posts` และ `/captions/quota` แบบไม่ล็อกอินได้ 401
  - log ไม่มี error และไม่มี migration ค้าง ตอนนี้โหมดฉลาดพิเศษเปิดบน Staging แล้ว
  - ยังไม่ได้ดูปุ่มเลือกโหมดในแอป เพราะบัญชีทดสอบเป็น Basic
- **ยังไม่ได้ตรวจ:** ประเภทของ Gemini key บน Staging (ฟรีหรือจ่ายเงิน)
- **APK:**
  - build 12126 (`app-x86_64-debug.apk`, sha256 `1db1092d7c6eb39fe8ceb774fa80136e15da7020247a85ef8aeced98a6ed23be`)
  - สร้างจาก main `126a63ea` ด้วย `postdee-staging.ps1 -Command build-apk --no-pub --target-platform=android-x64 --split-per-abi --build-number=8126` (ใช้ค่า define จาก `staging.local.example.json`)
  - ติดตั้งบน Pixel_8 (`emulator-5554`) ด้วย `Invoke-PostDeeAndroidApkUpdate`: UID 10197 เดิม และเลข version ขึ้นจาก 12125
  - 12125 เดิมเป็น build จาก branch `claude/ui-consistency` (PR #68 ที่ยังไม่ merge) ไม่ใช่ main
  - แอปเปิดได้ มีแถบ STAGING ยังล็อกอินอยู่ และร่างที่บันทึกไว้ยังอยู่
- **ยังไม่ได้ทดสอบ:** หน้า AI แคปชั่นบนแอป เพราะบัญชีทดสอบเป็น Basic และโหมดฉลาดยังปิดอยู่
- **Production:** ไม่ได้แตะ (suspended, merge มี `[skip render]`)

## โหมด AI แคปชั่น มาตรฐาน / ฉลาดพิเศษ — 8 พฤศจิกายน 2026 (แผนก่อน deploy)

- ค่าที่ `render.staging.yaml` ตั้งไว้: `GEMINI_CAPTION_MODEL=gemini-2.5-flash-lite`,
  `GEMINI_CAPTION_SMART_MODEL=gemini-3.5-flash-lite`,
  `GEMINI_CAPTION_FALLBACK_MODEL=gemini-3.1-flash-lite`, `AI_CAPTION_SMART_ENABLED=true`
  Production (`render.yaml`) ตั้ง `AI_CAPTION_SMART_ENABLED=false` จนกว่าเจ้าของอนุมัติ
- ค่าที่ไม่ต้องตั้ง (ใช้ค่าเริ่มต้นในโค้ด): `GEMINI_CAPTION_HEDGE_DELAY_MS=8000`,
  `GEMINI_CAPTION_SMART_HEDGE_DELAY_MS=16000`, `CAPTION_GENERATION_TIMEOUT_MS=25000`,
  `CAPTION_SMART_GENERATION_TIMEOUT_MS=50000`
- ลำดับ: deploy API ก่อน (แอปเก่าไม่ส่ง `captionTier` = มาตรฐานเหมือนเดิม) แล้วค่อยติดตั้ง APK ใหม่
  แอปจะแสดงปุ่มเลือกโหมดเมื่อ `/captions/quota` บอกว่า Smart เปิดอยู่เท่านั้น
- ก่อนให้ลูกค้าจริงใช้: Gemini key ต้องเปิดบิลลิ่ง (free tier 20 ครั้ง/วัน/รุ่น และ Google ใช้สื่อไปพัฒนาได้)
- ยังไม่ได้ตรวจบน Staging: เวลาจริงจากกดปุ่มถึงได้ผล และเวลาเตรียมวิดีโอย่อบนมือถือจริง

## ภาษาแจ้งเตือน/แคปชั่นตามภาษาแอป และหน้าแคปชั่นหลักของชุดคลิป — 6 พฤศจิกายน 2026

- เจ้าของสั่ง `main push deploy` สำหรับงานที่ค้าง: ก่อนเริ่ม Staging รัน
  `66dd84d0` ขณะที่ main อยู่ที่ `d1121d58` (PR #65 ยังไม่ deploy) และสาขาในเครื่อง
  ของ Codex `codex/clip-split-soft-motion` (11 commits บน `e4004355`) ยังไม่ push
  สาขาอื่นที่ค้างตรวจแล้วว่าถูกแทนที่บน main แล้ว (PR #52/#53/#55, #43, #63,
  readability ของลิงก์ร้าน, บันทึก PR #64) จึงไม่นำมารวม
- รวมสาขา Codex บน main ล่าสุดเป็น [PR #66](https://github.com/NOI56/PostDeeMobile/pull/66)
  merge commit `d69a04a4a0f365ad4c68055b59ac62e08d8b9d54` พร้อม `[skip render]`
  conflict มีเฉพาะ `API.md`, `ARCHITECTURE.md`, `apps/mobile/README.md` (ทั้งสองฝั่ง
  เพิ่มหัวข้อตามวันที่) จึงเก็บไว้ทั้งคู่ เรียงใหม่ก่อน; `uploader_screen.dart`
  auto-merge และยังส่ง `appLanguage` ของ PR #65 ในคำขอแคปชั่นคลิปจุดเดียวที่มี
  ไม่มีไฟล์ถูกลบ ไม่มีไฟล์ API เปลี่ยนจาก `d1121d58`
- Local บน tree ที่ merge: `flutter analyze` ไม่มีปัญหา (28.9 วินาที) และ Mobile
  เต็มชุด **5,629 ผ่าน / 13 opt-in ข้าม** ไม่มี failure;
  [CI PR](https://github.com/NOI56/PostDeeMobile/actions/runs/42155078891) และ
  [CI main](https://github.com/NOI56/PostDeeMobile/actions/runs/42156576560)
  ของ SHA นี้ผ่านทั้ง Backend API และ Flutter Mobile ก่อน deploy
- Staging `postdee-api-staging` (branch main, auto-deploy off) แทน `66dd84d0` /
  `dep-dbm6vn88v5cc73dooom0` ด้วย
  [deploy `dep-dbmko1gm7kps73bl574g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbmko1gm7kps73bl574g)
  เริ่ม **10:39:50 น. ไทย / 03:39:50 UTC** และ Live
  **10:41:27 น. ไทย / 03:41:27 UTC** ตรง SHA `d69a04a4`
- Startup instance `9kvvs` พบ 31 migrations และ apply
  `20261105010000_device_token_language` สำเร็จ (เพิ่มคอลัมน์ `DeviceToken.language`
  แบบ nullable ไม่มี backfill; token เดิมยังได้ push ภาษาไทย);
  publishing guard ผ่าน (`publisher=postpeer`, backlog ว่าง) ฟัง port 10000
  ด้วย memory scheduler ไม่พบ error/warn log ช่วง 03:39:50–03:42:04 UTC
- หลัง Live: `/health` 200, `/ready` 200 พร้อม database/queue `ok` และ `no-store`,
  unauthenticated `/posts` 401 และ `POST /devices` 401
- Claude Code ได้รับคำสั่ง deploy เดียวกันจากเจ้าของและ trigger ห่างกัน 26 วินาที
  จึงมี [deploy `dep-dbmko7vrkulc73ehr7c0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbmko7vrkulc73ehr7c0)
  ของ SHA `d69a04a4` เดียวกันเข้าคิวต่อ เริ่ม **10:41:28 น. ไทย / 03:41:28 UTC**
  และ Live **10:42:54 น. ไทย / 03:42:54 UTC** แทน `dep-dbmko1gm7kps73bl574g`
  (ตอนนี้ deactivated) โค้ดจึงเหมือนเดิม มีแค่รีสตาร์ทเพิ่มหนึ่งรอบ
  Instance `pgs9n` พบ 31 migrations และ `No pending migrations to apply`;
  error/warn app logs ช่วง 03:39:50–03:44:32 UTC ว่าง (`hasMore: false`);
  ตรวจซ้ำหลัง Live: `/health` 200, `/ready` 200 (database/queue `ok`, `no-store`),
  unauthenticated `/posts` 401 ถ้าต้อง rollback ให้อ้าง deploy ตัวนี้ว่าเป็นตัวที่ Live
- เจ้าของสั่งต่อให้สร้าง APK: build จาก main `a24f1ee1` (runtime เดียวกับ
  `d69a04a4`; ต่างกันแค่เอกสาร) ผ่าน helper Staging ด้วย `--no-pub
  --target-platform=android-x64 --split-per-abi --build-number=8119` ได้ package
  `com.postdee.postdee_mobile.staging`, versionCode **12119**, `0.1.0-staging`,
  175,997,958 bytes; helper ใช้ Staging example config และ RevenueCat Test Store
  (ไม่แสดง key) APK SHA-256
  `4bfeb0ff9b0a5a5ae2ef77947563e96ea753292158480de2eb93e73b21753c09`
  เก็บไว้ที่ `E:/PostDeeBuildArchive/main-a24f1ee1-12119/app-x86_64-12119.apk`
- Guarded updater บน AVD `Pixel_8` (`emulator-5554`): **12118 → 12119**
  UID **10197** และ internal volume เดิม ไม่ uninstall/clear data; installed APK hash
  ตรงตัวที่ build (lastUpdateTime 03:54:17 UTC) ไฟล์ส่วนตัวของแอป 188 ไฟล์
  ก่อน/หลังติดตั้ง: **185/185 ไฟล์ข้อมูลตรงทุก byte** ต่างเฉพาะ 3 ไฟล์
  `app_flutter/flutter_assets` ที่เป็นโค้ดแอปเอง
- เปิด native: แถบ STAGING, บัญชี Basic เดิม, เครดิตเติม 550/300 และร่าง
  `1000001341.mp4` ยังอยู่, โพสต์ล่าสุดโหลดได้; `POST_NOTIFICATIONS` granted;
  logcat ของ app PID ไม่พบ fatal/unhandled/Flutter exception/overflow
- ยังไม่ได้ทำ: ยืนยัน `DeviceToken.language` ใน DB ไม่ได้เพราะฐานข้อมูล Staging
  ปิดการเชื่อมต่อจากภายนอก (ไม่ได้แก้ allowlist), ไม่ได้กดทดสอบหน้าแบ่งคลิป/แคปชั่น
  ใหม่บน 12119 (Codex ทดสอบ native บน 12117/12118 ไว้แล้ว), ไม่ทดสอบ push
  ภาษาอังกฤษบนเครื่องจริง, live AI, real-store purchase หรือ real-account publishing
  Production ยัง user-suspended ไม่ deploy/resume หรือเปลี่ยนค่า

## รวมงานแบ่งคลิป หมวดพรีเมียม และเอกสารหลายประเทศ — 5 พฤศจิกายน 2026

- เจ้าของสั่ง `main push Deploy` จึงรวมงานบนฐานสด `c5a418ae` เป็น
  `66dd84d06119db3c90ec35d72c6073e7e2a20740` แล้ว fast-forward/push main
  โดยคง `[skip render]`: แบ่งคลิปในเครื่อง, ตรวจเป็นชุด, แคปชั่นร่วม,
  ตั้งเวลาแยกและเลือกช่วงต้นฉบับแต่ละส่วน, ชื่อหมวดพรีเมียม/ระยะปุ่ม,
  เอกสารหลายประเทศและหลักฐานแพ็กเกจ/PR #64 ไม่มี endpoint, schema,
  migration, dependency, environment หรือ feature flag เปลี่ยน
  งานภาษา/ราคา/เว็บร้านของ PR #64 และระบบเดิมอยู่ครบ ไม่พบไฟล์ลบจาก baseline
- ตรวจโลโก้ซ้ำพบว่า main มีครอป/ลาก/ซูมและไทย–อังกฤษอยู่แล้ว จึงไม่ port
  ไฟล์ค้างจากสาขาเก่าทับระบบใหม่ Tests โลโก้เดิมผ่าน 32/32;
  ไฟล์ที่ผู้ใช้แก้ค้างใน worktrees ต้นทางยังอยู่ครบ
- [CI 42021275487](https://github.com/NOI56/PostDeeMobile/actions/runs/42021275487)
  ของ SHA นี้ผ่านก่อน push main/deploy: API **4,040 ผ่าน / 80 opt-in ข้าม**,
  Mobile **5,561 ผ่าน / 10 optional ข้าม**, analyze, typecheck, build,
  Prisma, catalog/artwork guards และ audit gate ผ่าน การรันนี้เป็น manual CI
  บนสาขารวมที่ SHA เดียวกับ main ไม่ได้สร้าง APK ใน CI
- Local: Mobile targeted 200/200 และ analyze ผ่าน; API เต็มชุดบน Node
  **22.23.3** ผ่าน 4,040/80 ข้าม พร้อม typecheck/build/Prisma/helpers;
  catalog และ artwork 152/152 ผ่าน ไม่รัน opt-in database suites เพราะไม่มี
  SQL/schema เปลี่ยน รอบ API แรกบน PATH Node 24 ถูกหยุดหลังพบ test failure
  จึงใช้ผลเต็มชุด Node 22 ที่กำหนดและ CI ของ SHA นี้เป็นหลัก
- Staging `postdee-api-staging` ใน My Workspace ยืนยัน branch main/manual-off
  ก่อน trigger แทน `c5a418ae` / `dep-dbm6eedg1s2s73c8q6vg` ด้วย
  [deploy `dep-dbm6vn88v5cc73dooom0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbm6vn88v5cc73dooom0)
  เริ่ม **19:00:30 น. ไทย / 12:00:30 UTC** และ Live
  **19:02:16 น. ไทย / 12:02:16 UTC** ตรง SHA `66dd84d0`
- Startup instance `zbv5r` พบ 30 migrations และ `No pending migrations to apply`;
  publishing activation/backlog guard ผ่าน ฟัง port 10000 ด้วย memory scheduler
  ตรวจ application error/warn logs ช่วง 12:00:30–12:02:34 UTC ว่าง (`hasMore: false`)
  หลัง Live `/health` 200, `/ready` 200 พร้อม database/queue `ok` และ `no-store`,
  unauthenticated `/posts` 401
- Hosted GET ก่อน/หลัง deploy ผ่าน **12/12**: TH/EN regional/base priority,
  q/order, wildcard/q=0, absent/unsupported และ invalid slug 404 สองภาษา;
  `html lang`, footer, `Vary`, `no-store`, CSP/nonce ผ่าน ค่าแฮชเนื้อหาร้าน
  ลิงก์/URL หมวด ธีม รูป และ HTML ที่ตัด nonce ออกตรงกับ baseline ทุกกรณี
  ทั้งหมดเป็น GET ไม่แก้ข้อมูลร้านค้า
- สร้าง APK จาก SHA เดียวกันผ่าน helper Staging ด้วย `--no-pub`,
  `--target-platform=android-x64 --split-per-abi --build-number=8113` ได้
  package `com.postdee.postdee_mobile.staging`, versionCode **12113**,
  `0.1.0-staging`, minSdk 24 / targetSdk 36, 175,936,234 bytes;
  helper ตรวจ Staging API/Firebase auth/mock-off/RevenueCat Test Store ผ่าน
  ลายเซ็นตรงกับแอปเดิม APK SHA-256
  `2bc7a6fc7f21251a19f46f779a77ffbfa348fd0a2a413ce30c8fbee9bb3ffdc5`
- Guarded updater บน `emulator-5554`: **12112 → 12113** โดย UID **10197**
  และ internal volume เดิม ไม่ uninstall/clear data; ตรวจ **18:59:16 น. ไทย**
  ก่อนเปิดแอป installed APK hash ตรงตัวสร้าง และข้อมูล **144/144 ไฟล์ hash ตรง**
  เปิด native พบ STAGING บัญชี Basic เดิม เครดิตเติม 550/300 และร่าง 16 รายการ;
  เปิดชุดร่างเดิม 3 คลิปใน shared-caption editor แล้วกลับได้ ร่างยังครบ 16
  ไม่เรียก AI/ซื้อ/ส่งโพสต์ ตรวจ app-PID logcat ล่าสุด 2,500 บรรทัดไม่พบ
  fatal/unhandled/Flutter exception/overflow ไม่ถือว่าเป็น performance acceptance
- หลักฐานอยู่ใน `E:/PostDeeTaskScratch/pending-20261105/` และ APK ที่
  `E:/PostDeeBuildArchive/pending-main-12113/app-x86_64-12113.apk`;
  receipts: `guarded-update-receipt.json`, `hosted-before-deploy.json`,
  `hosted-after-deploy.json`, ภาพ native และ test/build logs
- Production ตรวจอ่านอย่างเดียว ยัง user-suspended ที่ `a43ce6aa` /
  `dep-d9g4dl58nd3s73enhf60` ไม่ deploy/resume หรือเปลี่ยนค่า ไม่มี migration ใหม่
  ยังไม่ทดสอบ real-account publishing, live AI, real-store purchase,
  physical-device/iOS หรือ release readiness; ต้องรักษาร่าง/ไฟล์ชุดคลิปเดิมไว้
  บันทึกหลังส่งมอบนี้เปลี่ยนเอกสารเท่านั้น ไม่ต้อง deploy runtime ซ้ำ

## รองรับหลายประเทศและลำดับภาษาเว็บร้านค้า — 5 พฤศจิกายน 2026

- เจ้าของอนุมัติ merge [PR #64](https://github.com/NOI56/PostDeeMobile/pull/64)
  และ deploy เฉพาะ Staging เมื่อยืนยันว่า Production ไม่อัปเดตอัตโนมัติ
  รวม head `e1d609a10c08a9beb80553e98cb00e38b2eabb41` บน main
  `8a340638` เป็น `c5a418aec41c281638c6c31cfc3ec10a7e9fa3ae`
  โดยระบุ `[skip render]` ใน merge commit; tree `7276d0cd` ตรงกับชุดที่
  Claude Code ตรวจและทดสอบไว้ ไม่มี conflict หรือการเปลี่ยน workflow/deploy config
- [CI ของ merge commit](https://github.com/NOI56/PostDeeMobile/actions/runs/42016804293)
  ผ่านก่อน deploy: API **4,040 ผ่าน / 80 opt-in ข้าม**, Flutter
  **5,291 ผ่าน / 10 optional ข้าม**, analyze ไม่มีปัญหา (19.4 วินาที),
  typecheck/build/Prisma validation และ audit gate ระดับ high ผ่าน
  [iOS build](https://github.com/NOI56/PostDeeMobile/actions/runs/42016804262)
  ผ่านและสร้าง unsigned artifact เท่านั้น ยังไม่ใช่การติดตั้งหรือเผยแพร่บน iPhone
- ตรวจ main และบริการสดก่อน trigger: My Workspace
  `tea-d45nsamuk2gs73cmhol0`, `postdee-api-staging`
  `srv-d9bb72ojs32c739osa5g`, branch main, manual/off, previews off
  แทน Live เดิม `3b7da9d3` / `dep-dbll1tafngtc738bacog` ด้วย
  [`dep-dbm6eedg1s2s73c8q6vg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbm6eedg1s2s73c8q6vg)
  ซึ่ง Render ยืนยัน commit `c5a418ae` ตรงกับ CI
- เริ่ม deploy **18:23:37 เวลาไทย / 11:23:37 UTC** และ Live
  **18:25:05 เวลาไทย / 11:25:05 UTC** วันที่ 5 พ.ย. 2026 ใช้ประมาณ 88 วินาที
  ไม่มี schema/migration/dependency/environment/feature flag ใหม่
  Startup ตรวจ 30 migrations และรายงาน `No pending migrations to apply`,
  ฟัง port 10000; application error logs ช่วง 11:23:37–11:26:10 UTC ว่าง
  (`hasMore: false`)
- หลัง Live: `GET /health` 200, `/ready` 200 พร้อม database/queue `ok`
  และ `Cache-Control: no-store`; unauthenticated `GET /posts` 401
- เก็บ baseline ของ fixture ที่มีอยู่
  [`/p/cartoon-test-0311`](https://postdee-api-staging.onrender.com/p/cartoon-test-0311)
  ก่อน deploy แล้วตรวจ hosted HTTP **12/12 ผ่าน**: regional/base q-priority
  ทั้งสองภาษา, q-value, tie/header order, ไม่ส่งภาษา, ภาษาที่ไม่รองรับ,
  wildcard ที่ตัดภาษา q=0 และ `/p/-invalid` 404 ไทย/อังกฤษ
  ตรวจ `html lang`, footer, `Vary: Accept-Language`, `no-store` และ CSP/nonce
  พร้อมเทียบ hash ชื่อร้าน ข้อความลิงก์ URL หมวดหมู่ ธีม และรูปกับก่อน deploy
  ซึ่งยังเหมือนเดิมทั้งหมด ไม่สร้างหรือแก้ข้อมูลร้านค้า
- Description ของ fixture เดิมตรงกับ default ไทย จึงแยกจาก HTML ไม่ได้ว่า
  เว้นว่างหรือเจ้าของเขียนข้อความเดียวกันเอง การตรวจยอมรับเฉพาะข้อความเดิม
  หรือ default ที่แปลตรงภาษา ไม่อ้างว่าได้แปลข้อความเจ้าของ
  รอบนี้ตรวจ hosted response ผ่าน HTTP; เครื่องมือ browser ใช้งานไม่ได้
  จึงไม่ได้ยืนยันภาพหน้าจอ hosted เพิ่มเติม
- Production `postdee-api` ไม่ถูก trigger/resume/เปลี่ยนค่า;
  หลัง merge และหลัง Staging Live ยังเป็น `dep-d9g4dl58nd3s73enhf60` /
  `a43ce6aa` และคง user-suspended ตามเดิม
  ไม่ได้ติดตั้ง APK เพิ่ม เปลี่ยนบัญชีหรือ entitlement ซื้อสินค้า หรือโพสต์โซเชียล
- Native language/persistence และ Test Store prices ผ่านบน emulator ก่อนหน้า
  ด้วย source tree เดียวกัน และคืน APK เดิมพร้อมข้อมูลแล้ว การ deploy API
  ครั้งนี้ไม่อัปเดต native APK อัตโนมัติ มือถือจริง/iOS, ราคาประเทศจริงและ
  แพ็กเสริมยังต้องเตรียมบัญชีร้านค้า credentials และบัญชี QA ที่มีสิทธิ์
- หลักฐาน local: `D:\codex\2026-11-05\task\pr64-device-test\`
  (`merge-preflight.json`, `hosted-storefront-before.json`,
  `hosted-storefront-after.json`, `hosted-health-after.json`)

## Package Test Store activation (2026-11-04)

- เจ้าของอนุมัติสร้างสินค้า RevenueCat Test Store เปิด Staging overrides ด้านล่าง
  และซื้อแบบ sandbox ด้วยบัญชีเดิม งานเอกสารเริ่มจาก `origin/main` `16fe7742`;
  runtime ในรอบเปิดใช้งานเวลา 02:37 น. เป็น `2893dabd` ไม่มี API/Mobile code,
  schema, migration หรือ dependency เปลี่ยนในรอบนั้น คง legacy receipts, เครดิต,
  entitlement, ธีมและ publishing เดิม เอกสารชุดนี้ย้ายขึ้นฐาน `origin/main`
  `927a3020` ภายหลัง โดยคงระบบภาษาแคปชันและคำแนะนำความยาวคลิปจาก main ไว้ครบ
- RevenueCat project `4685f495` / Test Store app `appb671aadef7` สร้างครบ:

  | Product ID | RevenueCat ID | ประเภท / entitlement |
  | --- | --- | --- |
  | `postdee_business_monthly` | `prod94babf1663` | Monthly / `business` (`entl159a0a6c94`) |
  | `postdee_post40_caption25` | `prod859b0b523a` | Consumable / ไม่ผูก entitlement |
  | `postdee_post90_caption50` | `prodfecf128e43` | Consumable / ไม่ผูก entitlement |
  | `postdee_post190_caption100` | `prod5717063537` | Consumable / ไม่ผูก entitlement |

  ทุกตัวใช้ราคา Test Store **USD 0.99** สำหรับจำลองรายการ ไม่เปลี่ยนราคาไทยอ้างอิง
  Business 399 บาท/เดือน และแพ็กเติม 49/99/199 บาท ไม่สร้างสินค้าใน Play/App Store
  และไม่เปลี่ยน SKU เก่า `postdee_post100_caption50` หรือสิทธิ์ 100/50 ของรายการเดิม
- บันทึกเฉพาะ Staging: `BILLING_BUSINESS_ENABLED=true`,
  `BILLING_ADDONS_ENABLED=true`, `BILLING_ADDON_TIERS_ENABLED=true` และ
  `REVENUECAT_ADDON_ENVIRONMENT=SANDBOX` ค่าเริ่มต้น sales flags ใน code ยังปิด และไม่เปลี่ยน
  Production; อ่านกลับจาก Render UI หลัง Live ตรงทั้ง 4 ค่า ไม่บันทึก secret
- Redeploy source เดิม `2893dabd` บน `postdee-api-staging`
  (`srv-d9bb72ojs32c739osa5g`) ผ่าน
  [deploy `dep-dbl3ess9v7es73fotpj0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbl3ess9v7es73fotpj0):
  เริ่ม **02:35:15 น. ไทย วันที่ 4 พ.ย.** และ Live **02:37:17.874 น. ไทย**
  (19:35:15 / 19:37:17.874 UTC วันที่ 3 พ.ย.) Startup 19:36:55 UTC พบ 30 migrations
  และ “No pending migrations to apply”; 19:37:06 UTC activation guard ผ่านและ
  backlog ว่าง ตรวจสด `/health` 200, `/ready` 200 พร้อม database/queue `ok`
  และ `Cache-Control: no-store`, `/posts` ไม่ส่ง token ตอบ 401 ไม่พบ app error/warn
  ตั้งแต่ startup ถึง 19:40 UTC
- Regression ใหม่ใช้ billing source ที่ตรง `origin/main`: API 5 ไฟล์ **109 ผ่าน**
  ด้วย Node 22.23.3; Mobile 6 ไฟล์ **224 ผ่าน / 2 optional screenshot fixtures ข้าม**
  ด้วย workspace Flutter 3.44.1 / Dart 3.12.1, `--no-pub --concurrency=1` ไม่มี
  source/config/helper เปลี่ยน ชุดนี้ไม่ใช่ full-suite รอบใหม่
- Native ก่อนซื้อพบ system ANR เวลา 19:37:24 UTC แล้วแอปกลับ Home; cold boot AVD
  เดิมด้วย `-no-snapshot-load -no-snapshot-save` โดยไม่ wipe ข้อมูล Basic และร่างเดิม
  ยังอยู่ ระหว่างงานอีก chat ติดตั้ง APK **12101** จาก
  `322c02c0f9d132f8a876a915b4d541ba49a1dcfc`; billing/config/core models ตรงกับ
  baseline `16fe7742` งานนี้ไม่ติดตั้งหรือย้อนรุ่น APK SHA-256:
  `4a1fae810ef52093c35fdf6def32c4017c93dedbabaa3e6128b95b21bce8c517`
- Business แสดง Test Store SKU `postdee_business_monthly`, USD 0.99 / `P1M`;
  cancel ครั้งแรกตอบ “Purchase was cancelled” โดยไม่เปิดสิทธิ์ แล้ว retry สำเร็จ
  แสดง “สมัคร Business สำเร็จ” และ Business เป็นแพ็กเกจปัจจุบัน เส้นทางสำเร็จรอ
  `GET /billing/subscription` ยืนยัน purchased plan/owner จึงเป็น server-confirmed
  membership; ตัวเลข 400/220/50 บนการ์ดเป็นข้อความแพ็กเกจ ไม่พิสูจน์ quota enforcement
- แพ็กเติมทั้งสามและการซื้อซ้ำผ่าน native Test Store พร้อม “เติมเครดิตสำเร็จ”:

  | รายการ | เครดิตที่ได้ โพสต์/AI | ยอดคงเหลือจาก catalog โพสต์/AI |
  | --- | ---: | ---: |
  | Small | 40/25 | 40/25 |
  | Medium | 90/50 | 130/75 |
  | Large | 190/100 | 320/175 |
  | Small ซ้ำ | 40/25 | 360/200 |

  ก่อนแสดงสำเร็จ `POST /billing/addons/confirm` ต้องยืนยัน SKU, transaction ID/
  namespace, จำนวนเครดิตและ non-expiring policy; ยอดคงเหลืออ่านกลับจาก
  `GET /billing/addons` ไม่ได้บวกยอดใน UI แบบ optimistic ไม่มีการชำระเงินจริง
- ภาพหลักฐานอยู่ใน
  `C:/Users/stopp/.codex/visualizations/2026/11/03/01a1a2dc-afa6-7932-93e0-81f561903109/package-staging/`:
  `native-business-success-12101.png`, `native-addon-offers-12101.png`,
  `native-small-success-12101.png`, `native-medium-success-12101.png`,
  `native-large-success-12101.png` และ `native-repeat-small-success-12101.png`
- ตรวจซ้ำวันที่ **4 พ.ย. 21:24–21:26 น. ไทย (14:24–14:26 UTC)** บน Native APK
  **12103** หลังเว้นจากรอบซื้อประมาณ 18 ชั่วโมง เปิด paywall ใหม่จากปุ่ม AI caption
  ใน uploader โดยร่างยังอยู่ พบ Business USD 0.99 และแพ็กเติมครบ 3 ตัว ปุ่มซื้อ
  แพ็กเติมถูกปิดสำหรับ Basic ตาม policy ยอดอ่านกลับจาก catalog เป็น **550 โพสต์ /
  300 AI** จึงยืนยันการเปิด paywall ใหม่และเครดิตคงเหลือหลังสมาชิกหมดอายุได้แล้ว
  APK 12103 มาจาก source **`249c9fbccd8240534284d9f3c1753d877335a00c`** บนฐาน
  `927a3020` มีงาน UI เพิ่มเฉพาะเครื่องบน branch
  `codex/remove-uploader-connect-button` ซึ่งยังไม่ push/merge/deploy จึงไม่ใช่ APK
  จาก pure main; billing/config/network ไม่เปลี่ยนจากฐาน และ core-model diff
  แก้เฉพาะข้อความ catalog UI
- Build/install receipts อยู่ที่ `D:/PostDeeCaptionScratch/20261104-premium-label/`:
  `verification-receipt.json`, `postinstall-verification.json` และ
  `postdee-staging-12103-249c9fbc.metadata.json` ยืนยัน package
  `com.postdee.postdee_mobile.staging`, versionCode 12103, SHA-256 ของ APK และ
  APK ที่ติดตั้งตรงกัน:
  `8ab827cede710c4aa353c841822ebbfc9e93ba8918b74865ce9dc8ca43b031c3`
  ติดตั้งไว้โดยงานอื่น **4 พ.ย. 14:07:59 UTC** และตรวจ **14:13:53 UTC**
  private-file differences เป็น 0; receipt ยืนยัน Staging API, Firebase auth
  ผ่าน helper validation และ RevenueCat Test Store รอบตรวจแพ็กเกจนี้ไม่ได้ build,
  ติดตั้งแอป หรือ deploy ใหม่ Receipt ระบุ ANR **14:09:12 UTC** แล้วกลับมาทำงานได้
  จึงยังไม่ยืนยัน performance acceptance
- ยอด 550/300 ต่างจากตารางรอบแรก 360/200 เพราะบัญชีทดสอบเดิมมีการซื้อ Large
  `postdee_post190_caption100` เพิ่มอีกหนึ่งรายการ หลักฐาน provider แยกรายการเวลา
  **3 พ.ย. 19:50:12.269 และ 19:53:49.336 UTC** ด้วย transaction คนละตัว
  ส่วนต่างจึงตรงกับ **190/100** ของการซื้อใหม่ ไม่ใช่การให้ซ้ำจากรายการเดิม
  ไม่มีการย้อนหรือแก้ยอดเพิ่มเติม และไม่บันทึก user/transaction identifiers
- ตรวจเส้นทางต่ออายุจากหลักฐาน RevenueCat webhook: `RENEWAL` รอบแรกมี
  purchase time **3 พ.ย. 19:51:39.181 UTC**, expiry **19:56:39.181 UTC**;
  event สร้าง **19:53:18.701 UTC** แล้ว API ตอบ 200, `ignored=false`,
  `plan=BUSINESS`, `status=ACTIVE`, `updatedAt=19:53:19.952 UTC` และ
  `currentPeriodEnd=19:56:39.181 UTC` จึงยืนยันว่าต่อสิทธิ์สำเร็จหลังล่าช้าประมาณ
  **100 วินาที** การเห็น Basic หลังช่วงแรก 5 นาทีสอดคล้องกับช่วงรอ renewal นี้
  ไม่ใช่หลักฐานว่า mapping Business เสีย และไม่ได้เพิ่ม grace policy
- `EXPIRATION` สุดท้ายสร้าง **3 พ.ย. 20:14:57.506 UTC** โดย last-period purchase
  **20:06:39.181 UTC** และ expiry **20:11:39.181 UTC** หรือประมาณ 25 นาทีจาก
  การสมัครรอบแรก ดังนั้น Basic ในการตรวจซ้ำหลังประมาณ 18 ชั่วโมงตรงกับสิทธิ์ที่
  หมดอายุแล้ว เครดิตแพ็กเติมยังอยู่และไม่มีวันหมดอายุ; รอบนี้ไม่ได้รัน full-suite ใหม่
- Staging ที่ตรวจซ้ำใช้ API **`927a3020`** ซึ่งอีกงาน deploy ไว้ก่อนกลับมาตรวจ ผ่าน
  [deploy `dep-dblj1f3bc2fs73edlkb0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dblj1f3bc2fs73edlkb0)
  และ Live **4 พ.ย. 20:20:20.965 น. ไทย (13:20:20.964819 UTC)** ไม่ใช่การ
  redeploy ในรอบตรวจแพ็กเกจนี้ โค้ด billing/subscription ตรงกับฐาน `16fe7742`;
  ไฟล์ใหม่ `caption_language.dart` ใน Mobile core models อยู่นอก billing ไม่มี
  schema/migration เปลี่ยน
- ตรวจ HTTP สด **4 พ.ย. 14:28 UTC**: `/health` และ `/ready` ตอบ 200,
  database/queue `ok`, `Cache-Control: no-store`;
  [CI ของ `927a3020`](https://github.com/NOI56/PostDeeMobile/actions/runs/41834793227)
  และ [iOS CI](https://github.com/NOI56/PostDeeMobile/actions/runs/41834793562)
  success แต่ไม่ได้ติดตั้งหรือทดสอบ iOS บนอุปกรณ์ในรอบนี้
- ภาพตรวจซ้ำในโฟลเดอร์หลักฐานเดิม: `native-business-offer-12103.png` และ
  `native-retained-credits-12103.png`
- ยังไม่ยืนยัน raw database/ledger inspection, quota enforcement, refunds,
  interrupted recovery, Play/App Store checkout หรือ proration; ความล่าช้าของ
  sandbox renewal ยังเป็นข้อจำกัดที่พบจริง และ guard เดิมยังปฏิเสธ Starter/Pro-to-Business
  upgrades ของ Test Store ไม่มี Production activation และ ANR ก่อนทดสอบยังไม่ถือว่า
  ผ่าน performance acceptance

## แก้แคปชั่นโพสต์ที่ตั้งเวลาและชื่อ YouTube — 4 พฤศจิกายน 2026

- เจ้าของสั่ง merge PR #58, deploy Staging และติดตั้งแอป พร้อมยืนยันใช้
  My Workspace; รวม main ล่าสุด `f4715b75` เข้างานเป็น `32b38cb3`
  แล้ว merge เป็น `2893dabd62731b69418ae70265fd2c24e0f7e58e`
  พร้อม `[skip render]` โดย tree ตรงกับชุดที่ทดสอบทุกไฟล์
  คง catalog 5 จำนวน 160 ธีม รวมพรีเมียม 20 แบบ, membership, TikTok consent,
  Facebook Page Reels และขอบเขต retired เดิม ไม่มี schema/migration,
  dependency, environment หรือค่าเริ่มต้น feature flag เปลี่ยน
- [CI 41692387613 ของ merge 2893dabd](https://github.com/NOI56/PostDeeMobile/actions/runs/41692387613)
  ผ่านก่อน deploy: API **3,757 ผ่าน / 80 opt-in ข้าม**, Mobile
  **5,208 ผ่าน / 10 optional ข้าม**, analyze ไม่มีปัญหา (23.3 วินาที),
  typecheck/build/Prisma/artwork guards ผ่าน ใช้ Node 22.23.4 / Flutter 3.47.9;
  [CI ของ combined head](https://github.com/NOI56/PostDeeMobile/actions/runs/41690204459)
  ผ่านจำนวนเดียวกัน [iOS อัตโนมัติ](https://github.com/NOI56/PostDeeMobile/actions/runs/41692387689)
  workflow ล้มจาก macOS runner capacity: job ถูก cancelled ก่อนเริ่ม ไม่มี
  compile/test step ทำงาน จึงยังไม่ยืนยัน iOS และไม่ได้แจกหรือติดตั้ง iOS
- Local Node 22.23.3: full API ผ่าน 3,757 / 80 ข้าม ด้วย default timeout เดิม
  และหนึ่ง worker หลัง adminRefresh เคย timeout; isolated ผ่าน 33/33
  Mobile local ผ่าน 2,652 / 6 ข้ามก่อนหยุดเพราะ paging-file/OOM จึงอ้าง full CI
  ของ source เดียวกันตาม brief ไม่ถือว่ารอบ local นี้ผ่านครบ
  Typecheck, build, Prisma validate/helpers, catalog และ artwork 152 checks ผ่าน
- PostgreSQL fixture แยก `127.0.0.1:55441/postdee_addon_test` มี 30 migrations:
  post claim/caption และ theme membership ผ่าน 2 suites / 8 tests
  รอบแรกมี 1 timeout ที่ 5 วินาที; warm retry ผ่านแล้วตรวจซ้ำด้วย default timeout
  เดิมผ่าน 8/8 ใน 2.77 วินาที ไม่แก้ source หรือ migration และหยุด fixture แล้ว
  ไม่แตะฐาน 5432 หรือใช้ Render database สำหรับทดสอบชุดนี้
- ตรวจ workspace/service ใหม่ก่อน trigger: My Workspace
  `tea-d45nsamuk2gs73cmhol0` / `postdee-api-staging`
  `srv-d9bb72ojs32c739osa5g` ซึ่งเป็น manual/off แทน Live `6d10c718` /
  `dep-dbl1sjm7bikc7385rgm0` ด้วย
  [`dep-dbl2grtbedkc73etcei0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbl2grtbedkc73etcei0)
  เริ่ม **01:31:12 น. ไทย วันที่ 4 พ.ย. (18:31:12 UTC วันที่ 3 พ.ย.)** และ
  **Live 01:32:40 น. ไทย (18:32:40 UTC)** ที่ SHA `2893dabd` ตรงกับ CI
- Startup 18:32:21 UTC พบ 30 migrations และ "No pending migrations to apply";
  18:32:33 UTC ฟัง port 10000 ด้วย Node 22.23.3 ตรวจ app error logs ตั้งแต่
  18:31:12–18:33:08 UTC ไม่พบ error (`hasMore: false`)
- ตรวจสดหลัง Live เสร็จ **01:33:45 น. ไทย (18:33:45 UTC)**:
  `/health` 200, `/ready` 200 พร้อม database/queue `ok`
  และ `Cache-Control: no-store`; unauthenticated `GET /posts` และ
  `PATCH /posts/codex-unauth-smoke-2893/caption` ตอบ 401 ไม่มีการเขียนข้อมูลลูกค้า
  ผล health/auth guard ยังไม่ใช่หลักฐานการเผยแพร่จริง
- สร้าง APK Staging **12100** จาก clean merge SHA `2893dabd` ด้วย
  `postdee-staging.ps1 -Command build-apk --no-pub --build-number=12100`;
  ใช้ workspace Flutter 3.44.1 / Dart 3.12.1, package
  `com.postdee.postdee_mobile.staging`, version `0.1.0-staging`, minSdk 24 /
  targetSdk 36 ตัวช่วยตรวจ Staging API, Firebase Auth, local mock ปิด และ
  RevenueCat Test Store ก่อนสร้าง โดยไม่พิมพ์หรือคัดลอก config/key
  รอบแรกแพ็ก Java resources ไม่ผ่านหลัง process-only memory cap ตกหล่น
  locale en/US เดิม; คืน flags นี้แล้ว build ผ่านโดยไม่แก้ source/helper/global cache
- APK 331,011,590 bytes; signature verify ผ่านและ certificate ตรงกับแอปเดิม
  certificate SHA-256
  `014e1d98cb4c6161015f33be988d9a9bc43575c3adcf9226f9f8ee6948380cdb`;
  APK SHA-256
  `a1edb562095e6360bc1c96f05d23210af32dd531aca9dc45f8873caa61df887d`
- Guarded updater รอบแรกตอบ error โดยไม่มีรายละเอียดจาก adb จึงหยุดทันที
  ภายหลัง host shutdown/reboot และ emulator ปิด; ยังไม่ยืนยันสาเหตุของ error แรก
  เปิด AVD Pixel_8 เดิมด้วย `-no-snapshot-load` แล้วตรวจพบ 12099, UID 10197,
  internal storage และข้อมูล 78/78 ไฟล์ hash ตรงก่อนติดตั้งทุกไฟล์
  ไม่มีการ uninstall, clear data, wipe/recreate หรือเปลี่ยน storage volume
- รัน guarded updater ซ้ำหลังตรวจเงื่อนไขเดิมครบ สำเร็จ **02:02:00 น. ไทย**:
  **12099 → 12100**, UID 10197 และ internal volume เดิม ตรวจ **02:02:15 น. ไทย
  (19:02:15 UTC วันที่ 3 พ.ย.)** ก่อนเปิดแอป: installed APK SHA-256 ตรงตัวสร้าง
  และข้อมูล 78/78 ไฟล์มี hash ตรงทุกไฟล์ (`HashDiffLines: 0`)
  หลักฐาน `recovery-guard-result.json`, `recovery-device-verification.json`
  และรายการ hash อยู่ใน
  `D:\PostDeeCaptionScratch\20261103-edit-scheduled-caption\delivery-12100`
- Native แสดง STAGING พร้อมบัญชี Basic เดิมและร่าง `1000000795.mp4`;
  รายการโพสต์เดิม 7 รายการยังแสดง เปิดรายละเอียด YouTube ที่เผยแพร่แล้วได้
  และไม่มีปุ่มแก้แคปชั่นตามกฎ ตัวกรองรอส่งว่าง จึงไม่ได้ทดสอบ editor กับ QUEUED
  จริง ปฏิทินเปิดและ refresh ได้ ตรวจ log ของ PID แอป 2,110 บรรทัดไม่พบ
  fatal/Flutter exception/overflow และยืนยัน package/hash เดิมอีกครั้ง
  **02:05:39 น. ไทย**; ไม่สร้าง/บันทึก/เผยแพร่โพสต์หรือซื้อ
- ตอนเปิด native ครั้งแรกมี Android **system ANR** เลือก Wait หนึ่งครั้งแล้วหาย
  ไม่พบซ้ำระหว่างตรวจ จึงไม่อ้างว่าไม่มี ANR เลยหรือผ่าน performance acceptance
  หลักฐานอยู่ในโฟลเดอร์ข้างต้น: `native-verification-receipt.json`,
  `native-home-ready-12100.png`, `native-published-detail-12100.png`,
  `native-queued-filter-12100.png` และ `native-calendar-refreshed-12100.png`
  emulator เดิมยังเปิดแบบ headless และแอปอยู่หน้าปฏิทิน
- ข้อควรระวัง rollback: เมื่อแก้ชื่อโพสต์ YouTube แบบ legacy แล้ว อาจมี settings
  `{visibility: 'private', title: ...}` โดยไม่มี consent fields ใหม่ ต้องคง reader
  ที่รองรับรูปแบบนี้ เพราะ API ก่อนฟีเจอร์อาจอ่านโพสต์นั้นไม่ได้ รวมถึงคง
  catalog-5 reader และ worker ที่อ่านแคปชั่นล่าสุดหลัง claim สำหรับคิวที่แก้แล้ว
  ห้ามล้างโพสต์หรือดีไซน์เพื่อย้อนรุ่น แม้ไม่มี migration ใหม่
- Production ตรวจแบบอ่านอย่างเดียวแล้วยัง suspended; Live เดิม
  `dep-d9g4dl58nd3s73enhf60` / `a43ce6aa` ไม่ได้ deploy/resume หรือแก้ environment
  ยังไม่ทดสอบโพสต์จริงบน Staging ด้วยแคปชั่นและชื่อ YouTube ที่แก้แล้ว
  ต้องเลือกบัญชี/ช่องทาง/โหมดที่เจ้าของอนุมัติก่อน ส่วนชื่อที่ตั้งเองแต่ตรงกับชื่อ
  อัตโนมัติพอดียังมีข้อจำกัดถูกมองเป็นอัตโนมัติตามที่ตกลงไว้

## ธีมร้านหรูหรา / พรีเมียม 20 แบบ — 4 พฤศจิกายน 2026

- เจ้าของสั่ง merge PR #59, deploy Staging และติดตั้งแอป จึงรวม `46f981a5`
  จากฐาน `9c05fa8e` เป็น `6d10c7181214172d8ac46ddcd2b3d44c56408287`
  แล้ว push main; tree ตรงกับ PR head ทุก byte และคง `[skip render]`
  เพิ่ม catalog 5 โดยเก็บ 140 ธีมเดิม, membership, 3D/การ์ตูน, Facebook Reels
  และขอบเขต retired เดิม ไม่มี schema, migration, environment หรือ secret เปลี่ยน
- [CI 41683155488](https://github.com/NOI56/PostDeeMobile/actions/runs/41683155488)
  ของ merge SHA นี้ผ่านก่อน deploy: API **3,699 ผ่าน / 77 opt-in ข้าม**,
  Mobile **5,119 ผ่าน / 10 optional ข้าม** พร้อม typecheck, analyze, build,
  Prisma และ artwork guards;
  [iOS 41683155448](https://github.com/NOI56/PostDeeMobile/actions/runs/41683155448)
  ผ่านแบบ no codesign ไม่ได้แจก iOS
- ตรวจเลือก My Workspace (`tea-d45nsamuk2gs73cmhol0`) และ Staging service
  `srv-d9bb72ojs32c739osa5g` ใหม่ก่อน deploy
  [`dep-dbl1sjm7bikc7385rgm0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbl1sjm7bikc7385rgm0)
  เริ่ม **00:47:58 น. ไทย วันที่ 4 พ.ย. (17:47:58 UTC วันที่ 3 พ.ย.)** และ
  **Live 00:49:27 น. ไทย (17:49:27 UTC)** ที่ SHA `6d10c718` ตรงกับ CI
  แทน `5b425501` / `dep-dbkvm267bikc7380mu9g`; หากมีการบันทึกธีมใหม่แล้ว
  rollback ต้องคง catalog-5 reader ห้ามล้างดีไซน์ที่บันทึกไว้
- Startup instance `zlc8r` พบ 30 migrations และ "No pending migrations to apply";
  publishing activation/backlog guard ผ่าน, ฟัง port 10000 และใช้ memory scheduler
  การอ่าน app logs ครั้งแรกตอบ 503 ชั่วคราว แต่ตรวจซ้ำสำเร็จและไม่พบ error/warn
  ในช่วง 17:47:58–17:51:15 UTC (`hasMore: false`)
- ตรวจ public GET สด **00:49:35–38 น. ไทย (17:49:35–38 UTC)** ผ่าน **53/53**:
  `/health`, `/ready` พร้อม database/queue `ok` และ `no-store`, auth guards
  3 routes × catalog headers 1–6 ตอบ 401, slug ที่ไม่มีตอบ 404 พร้อม `no-store`,
  premium PNG 20/20 ตรง source SHA-256 พร้อม MIME/cache/nosniff และชื่อภาพ
  นอก allowlist 11 แบบตอบ 404 ทั้งหมดเป็นการอ่าน ไม่เขียนข้อมูลลูกค้า
- สร้าง APK Staging **12099** จาก merge SHA `6d10c718` ด้วย
  `postdee-staging.ps1 -Command build-apk --no-pub --build-number=12099`;
  package `com.postdee.postdee_mobile.staging`, ลายเซ็นและภาพ premium 20/20
  ตรง source; SHA-256
  `5ba00b5d49d839e5d039bda3ee8b0c20219c75fa5c3f4aa425d4c71fdf596c90`
- ใช้ guarded updater บน `emulator-5554`: **12098 → 12099** โดย UID 10197 และ
  internal storage เดิม;
  installed SHA-256 ตรง APK และไฟล์ข้อมูลเดิม 68/68 ยังอยู่ก่อนเปิดแอป
  native เปิดพร้อม STAGING และบัญชี Basic ที่ล็อกอินเดิม ร่างโพสต์
  `1000000795.mp4` ยังอยู่ ร้าน `Cartoon Test Shop` ใช้ slug
  `/p/cartoon-test-0311` เดิมและลิงก์เดิมเปิด 1/2 รายการ
- ตรวจหน้าตกแต่ง native: หมวดพรีเมียมแสดงจำนวน 20 แบบและภาพชุดใหม่;
  เปิดตัวอย่าง "ลายเส้นกิโยเช" 1 แบบพร้อมชื่อร้าน/ลิงก์จริง พบคำอธิบายสิทธิ์
  Starter/Pro/Business และปุ่มใช้ธีมถูกปิดสำหรับบัญชี Basic จากนั้นปิดตัวอย่าง
  กลับเข้าใหม่ ธีม 3D `dimensional-clay-mint` เดิมยังถูกเลือกและแสดงข้อความ
  "เก็บธีม ดินปั้นมิ้นต์ ไว้แล้ว · ขณะนี้ใช้ธีมเรียบง่ายชั่วคราว"; ไม่กดใช้/บันทึก/
  เผยแพร่/ซื้อ ไม่พบ FATAL, Flutter/Unhandled exception หรือ overflow จาก
  logcat ล่าสุด 1,500 บรรทัดที่กรองตรวจ ไม่ถือว่าได้ทดสอบ native ครบทั้ง 20 แบบ
- หลักฐานอยู่ใน `artifacts/premium-redesign/` รวมภาพ `device-home-12099.png`,
  `device-store-12099.png`, `device-premium-category-12099.png`,
  `device-premium-preview-12099.png`, `device-premium-cancelled-12099.png` และ
  `device-retained-style-12099.png`; ยังไม่ยืนยัน owner review, การใช้/บันทึก/
  เผยแพร่ธีมใหม่ด้วยบัญชีสมาชิก, หมดอายุ/ต่ออายุบน Staging หรืออุปกรณ์จริง
  Production ตรวจล่าสุดยัง suspended ไม่ได้ deploy/resume

## ธีมร้านพรีเมียมสำหรับสมาชิก — 3 พฤศจิกายน 2026

- เจ้าของสั่ง merge PR #57 และ deploy จึงรวมเป็น `5b425501` จากฐาน
  `181f3126` แล้ว push main; tree ของ merge commit ตรงกับ PR head `0b2c9b3b`
  ทุก byte ไม่มี Prisma migration, environment, secret หรือ Store products เปลี่ยน
- [CI 41659976929](https://github.com/NOI56/PostDeeMobile/actions/runs/41659976929)
  ของ `5b425501c5d99b549b5540192771a302d3f12cb2` ผ่านทั้ง Backend API และ
  Flutter Mobile ก่อน deploy;
  [iOS 41659977282](https://github.com/NOI56/PostDeeMobile/actions/runs/41659977282)
  ผ่านแบบ no codesign ไม่ได้แจก iOS
- Deploy [`dep-dbkvm267bikc7380mu9g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbkvm267bikc7380mu9g)
  เริ่ม **22:17:28 น. ไทย (15:17:28 UTC)** และ **Live 22:19:00 น. ไทย
  (15:19:00 UTC)** ที่ SHA `5b425501` ตรงกับ CI แทน `bd096ea3` /
  `dep-dbkmdnmk1f9s73dd9jq0` ซึ่งเก็บเป็นจุดอ้างอิงย้อนกลับ
- Startup instance `nfvk7` พบ 30 migrations และ "No pending migrations to apply";
  Publishing activation guard ผ่านและ backlog ว่าง ไม่พบ app logs ระดับ error/warn
  ตั้งแต่ 15:17 ถึง 15:19:32 UTC
- ตรวจ public GET สด 22:19 น. ไทย: `/health` 200, `/ready` 200 พร้อม
  database/queue `ok` และ `no-store`, `/posts`, `/link-in-bio` และ
  `/billing/subscription` ตอบ 401 เมื่อไม่มี token, slug ที่ไม่มีตอบ 404 พร้อม `no-store`
- หน้าทดสอบ `/p/cartoon-test-0311`: ก่อน deploy แสดงแม่แบบ 3D
  `dimensional-clay-mint`; หลัง deploy ตอบ 200 พร้อม `no-store` และ CSP ไม่มี script
  แต่แสดงแบบเรียบง่ายชั่วคราว (`data-theme="minimal"` ไม่มี `data-template`)
  โดยชื่อร้าน `Cartoon Test Shop` และลิงก์ยังอยู่ แสดงว่าเจ้าของหน้านี้ไม่มีแพ็กเกจที่ซื้อจริง
  บน Staging; ดีไซน์ที่บันทึกไว้ไม่ถูกเขียนทับ แต่ยังไม่ได้พิสูจน์การกลับมาหลังต่ออายุบน Staging
- เจ้าของสั่งติดตั้งแอปใหม่ จึงสร้าง APK Staging **12097** จาก main `91942657`
  ด้วย `postdee-staging.ps1 -Command build-apk --build-number=12097` (Gradle 217.6
  วินาที) เพราะ launcher จะเลือก worktree `main` ของ Codex ที่ค้างอยู่ `cd2d1698`;
  package `com.postdee.postdee_mobile.staging` มี x86_64/arm64/armv7, RevenueCat
  Test Store ผ่าน helper, SHA-256
  `93f5a6ed91acc8e973684c0f8228ccecaa95af16321efaaaccaa84bdc841b28d`
- ใช้ guarded updater บน Pixel_8 / `emulator-5554`: 12096 (`37f5c7f6…`) → 12097 โดย
  UID 10197 และ internal storage เดิม ไม่ uninstall/clear data; installed SHA-256 ตรง
  APK และไฟล์ข้อมูลแอป 78/78 ยังอยู่ แอปเปิด native พร้อม STAGING ล็อกอินอยู่ ร่างโพสต์
  เดิมยังอยู่ หน้าตกแต่งแสดงกุญแจที่หมวด 3D/การ์ตูน และข้อความ "เก็บธีม ดินปั้นมิ้นต์
  ไว้แล้ว · ขณะนี้ใช้ธีมเรียบง่ายชั่วคราว"; ไม่พบ fatal/Flutter error ใน logcat และไม่ได้
  กดบันทึกหรือเผยแพร่ หลักฐานอยู่ใน `artifacts/staging-theme-membership-20261103/`
- ไม่ได้ทำ: ไม่ทดสอบหมดอายุ/ต่ออายุกับบัญชีทดสอบ, ไม่ทดลองเลือกธีมพรีเมียมแล้วบันทึก,
  ไม่ซื้อจริง และ Production ยังคง suspended ไม่ deploy/resume

## UX การโพสต์และแพ็กเกจ Business — 3 พฤศจิกายน 2026

- เจ้าของสั่ง `main/push/deploy` จึงรวม PR #56 เป็น `4e98d2f7` และ PR #50
  เป็น `5f3fc159` จากฐาน GitHub `6c7ff068` แล้ว push main; ทั้งสอง PR เป็น merged
  รักษาหมวดแพ็กเกจ/เครดิตเติม, 3D, การ์ตูน 20 แบบ, การคืนเครดิต/receipt เก่า,
  owner/session guards, Facebook Reels และขอบเขต retired เดิมไว้ครบ
- ระหว่างตรวจมีเอกสารส่งมอบธีมร้าน `bd096ea3` เพิ่มบน main จึงรับเข้ามาแบบ
  fast-forward; `apps`, `scripts`, `shared` และ `.github` ตรงกับชุดรวมที่ทดสอบทุก byte
- Local ใช้ Node 22.23.3: API **3,569 ผ่าน / 75 opt-in ข้าม** พร้อม typecheck,
  build, Prisma generate/validate/helpers; ฐาน PostgreSQL 18.1 จำลองแยกผ่าน
  **22/22 tests** ใน 6 suites หลัง apply 30 migrations ไม่แตะฐานข้อมูลใช้งานเดิม
  และหยุด fixture แล้ว; catalog check, generator 28, artwork 61 และ CI guards 21 ผ่าน
- Mobile ใช้ SDK workspace Flutter 3.44.1 / Dart 3.12.1: analyze ไม่มีปัญหา,
  targeted 113 ผ่าน และ full suite **5,010 ผ่าน / 9 optional ข้าม** (สอง workers)
- [CI 41579002434](https://github.com/NOI56/PostDeeMobile/actions/runs/41579002434)
  ของ `bd096ea37e860f9725d62808982b2413fc104348` ผ่านทั้ง API และ Mobile ก่อน deploy;
  [iOS 41578939413](https://github.com/NOI56/PostDeeMobile/actions/runs/41578939413)
  ของ source runtime เดียวกัน `5f3fc159` ผ่านแบบ no codesign ไม่ได้แจก iOS
- Deploy [`dep-dbkmdnmk1f9s73dd9jq0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbkmdnmk1f9s73dd9jq0)
  เริ่ม **11:45:18 น. ไทย (04:45:18 UTC)** และ **Live 11:47:04 น. ไทย
  (04:47:04 UTC)** ที่ SHA `bd096ea3` ตรงกับ CI แทน `6c7ff068` /
  `dep-dbkm7d3ncjis73enomc0`
- Startup instance `vn7g6` พบ 30 migrations และ apply
  `20261102020000_business_subscription_plan` สำเร็จ; grant-snapshot migration
  ใช้ใน deploy ก่อนหน้าแล้ว Publishing activation guard ผ่านและ backlog ว่าง
  เมื่อมี Business rows แล้ว rollback ต้องคง Business-aware readers/enum ห้ามลบข้อมูล
- ตรวจ public GET สดจบ **11:47:25 น. ไทย**: 10 route checks ผ่าน (`/health`,
  `/ready` พร้อม database/queue `ok` และ `no-store`, auth guards และ catalog 1–4),
  PNG ใหม่ 30/30 ไฟล์ตรง SHA-256/ขนาด/MIME/signature และชื่อที่ไม่มีได้ 404
  ไม่พบ app logs ระดับ error/warn ในช่วง deploy ถึง 04:47:24 UTC
- สร้าง APK Staging **12096**, package `com.postdee.postdee_mobile.staging`,
  API `https://postdee-api-staging.onrender.com`, Firebase project
  `project-798caf7e-85b8-45e3-af7`, Firebase Auth เปิด / local mock ปิด และ
  RevenueCat Test Store ผ่าน helper; ลายเซ็นผ่านและ PNG การ์ตูน 20/20 ตรง source
  APK/installed SHA-256 ตรงกัน:
  `37f5c7f6ffed849c0eaecd22e9e3ca4226a08dd041eda19d21a3fad4050dd17a`
- ใช้ guarded updater บน Pixel_8 / `emulator-5554`: 12095 → 12096 โดย UID 10197
  และ internal volume เดิม ไม่ uninstall/clear data; native เปิดถึงหน้าข้อมูลร้าน
  พร้อม STAGING หลังราวสองนาที ขณะ guest load สูงสุดที่วัดได้ 27.98 และลดลงภายหลัง
  ไม่พบ fatal Flutter error ที่กรองตรวจ แต่ยังไม่สรุปสาเหตุเปิดช้าและยังไม่ผ่าน native
  changed-flow acceptance ครบ; ไม่ทดลองบันทึก/เผยแพร่ร้าน โพสต์โซเชียล หรือซื้อจริง
- ไม่เปลี่ยน environment, secret, Store products หรือเปิดขาย; code defaults ของ
  `BILLING_BUSINESS_ENABLED` / `BILLING_ADDON_TIERS_ENABLED` ยังคง false แต่ยังอ่าน
  ค่า Dashboard จริงไม่ได้ (UI guard ระบุ URL ไม่ได้, CLI ไม่มี auth) ฐานข้อมูลปิด
  external connections จึงตรวจ migration ผ่าน startup logs โดยไม่แก้ IP allowlist
  Production ยังคง suspended และไม่ deploy/resume งานทดลอง Gemini Files ไม่รวม
  เพราะต้อง port cancellation/cleanup/grounding tests เข้ากระบวนการแคปชั่นปัจจุบันก่อน
- หลักฐานอยู่ใน `artifacts/staging-integration-20261103/`: API/DB/Mobile logs,
  `android-build-12096-receipt.json`, `device-update-receipt.json`, public smoke
  receipt และ native screenshots; APK Business เดิม `be95927e…` สำรองไว้ครบ
  การแก้บันทึกส่งมอบภายหลังเปลี่ยนเฉพาะเอกสาร ไม่ต้อง deploy API ซ้ำ

## ธีม 3D ชุดที่สอง หมวดการ์ตูน 20 แบบ และแพ็กเกจเติมเครดิต — 3 พฤศจิกายน 2026

- เจ้าของสั่งรวม PR #51 (3D ชุดที่สอง, แคตตาล็อก 3) เป็น `e43833cf` แล้ว PR #54
  (หมวดการ์ตูน 20 แบบ, แคตตาล็อก 4) เป็น
  `6c7ff068eeabc8e21a7e159a89c71a30a20c9fca` แบบ merge commit ทั้งคู่ และสั่ง
  ขึ้น Staging; ทุก commit ใช้ `[skip render]` และ Production ยัง user-suspended
  ไม่ได้ deploy/resume
- SHA นี้รวมงานแพ็กเกจและเติมเครดิตจาก `5fa89650` ที่อยู่บน main แล้วด้วย
  (`BILLING_ADDON_TIERS_ENABLED` ค่าเริ่มต้นปิด ไม่ได้ตั้งค่า env ใหม่ จึงยังไม่เปิดขาย
  สินค้าใหม่)
- [CI 41577296678](https://github.com/NOI56/PostDeeMobile/actions/runs/41577296678)
  ของ SHA นี้ผ่านก่อน deploy เวลา **11:31:09 น. ไทย (04:31:09 UTC)**:
  API 3,523 ผ่าน / 72 ข้าม, Mobile 4,842 ผ่าน / 8 ข้าม, analyze ไม่มีปัญหา;
  [Build iOS IPA 41577296646](https://github.com/NOI56/PostDeeMobile/actions/runs/41577296646)
  ผ่านแบบ no codesign เวลา 11:30:29 น. ไทย (04:30:29 UTC) ไม่ได้แจกหรือติดตั้ง
- Deploy
  [`dep-dbkm7d3ncjis73enomc0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbkm7d3ncjis73enomc0)
  เริ่ม **11:31:48 น. ไทย (04:31:48 UTC)** และ **Live 11:33:20 น. ไทย
  (04:33:20 UTC)** ที่ SHA `6c7ff068` ตรงกับที่ CI ผ่าน แทน `604ecad7` /
  `dep-dbjmsh3bc2fs73d9vkog` ซึ่งเก็บเป็นจุดอ้างอิงย้อนกลับ
- Startup พบ 29 migrations และ apply `20261102010000_addon_grant_snapshots`
  (เพิ่มคอลัมน์จำนวนเครดิตที่ซื้อพร้อมค่าเริ่มต้น 100/50 และ trigger ห้ามแก้ย้อนหลัง)
  สำเร็จ ไม่พบ app logs ระดับ error/warn หลังเริ่มทำงาน ไม่เปลี่ยน env หรือ secret
- ตรวจสด: `/health` 200, `/ready` 200 พร้อม database/queue `ok` และ
  `Cache-Control: no-store`, `/posts` ไม่ส่ง token ได้ 401, `GET /link-in-bio`
  พร้อม `X-PostDee-Profile-Catalog: 4` ไม่ส่ง token ได้ 401 พร้อม `no-store` และ
  `Vary`; ภาพตกแต่งใหม่ 30 ไฟล์ (3D ชุดที่สอง 10 + การ์ตูน 20) ตรงกับไฟล์ต้นฉบับ
  ทุก byte พร้อม `image/png`, cache 1 วัน และ `nosniff`; ชื่อไฟล์ที่ไม่มีในแคตตาล็อกได้ 404
- APK Staging 12095 (SHA-256 `44087b63…`, มีหมวดการ์ตูน) ติดตั้งบน emulator-5554
  ไว้แล้วก่อน deploy โดย UID 10197 และข้อมูลเดิมคงอยู่; รอบล่าสุดแอปเปิดที่หน้าล็อกอิน
  จึงยังไม่ได้ทดลองบันทึกหรือเผยแพร่หน้าร้าน 3D/การ์ตูนจริงบน Staging และยังไม่ได้
  ตั้งค่าสินค้าเติมเครดิตใหม่ใน store/RevenueCat หรือทดลองซื้อ
- ทดลองเผยแพร่จริงหลังเจ้าของล็อกอิน เวลา **11:53 น. ไทย (04:53 UTC)**: ตอนนั้น
  Staging รัน `bd096ea3` (`dep-dbkmdnmk1f9s73dd9jq0` ของงาน UX/Business ด้านบน
  ซึ่งมีการ์ตูนครบ) และเครื่องเป็น APK 12096 (`37f5c7f6…`) ที่อีกงานติดตั้งไว้;
  ใช้ข้อมูลทดสอบที่เจ้าของอนุมัติ ชื่อร้าน `Cartoon Test Shop`, URL
  `cartoon-test-0311`, ลิงก์ `https://example.com` แล้วเลือก "หน้าร้านริมทาง"
  และเผยแพร่สำเร็จ หน้า `/p/cartoon-test-0311` ตอบ 200 พร้อม
  `data-template="cartoon-street-front"`, `data-template-category="cartoon"`,
  ภาพ `cartoon-street-front.png`, ป้ายร้าน, `no-store` และ CSP ไม่มี script
  ไม่มี horizontal overflow ที่ 360px; แอป (catalog 4) อ่านกลับได้ "กำลังใช้
  หน้าร้านริมทาง" ในหมวดการ์ตูน หน้าทดสอบนี้ยังเผยแพร่อยู่บน Staging
- รายละเอียดอยู่ใน [แผนหมวดการ์ตูน](superpowers/plans/2026-11-02-cartoon-storefront-templates.md),
  [แผน 3D ชุดที่สอง](superpowers/plans/2026-11-02-3d-storefront-second-set.md) และ
  [แผนเติมเครดิตหลาย SKU](superpowers/plans/2026-11-02-multi-sku-topups.md)

## ระบบคิดแคปชั่น: หลักฐานและการคืนเครดิต — 1 พฤศจิกายน 2026

- เจ้าของสั่ง merge/push/deploy หลังรับทราบผลตรวจและข้อจำกัด Gemini จึงรวมแบบ
  fast-forward จาก `353cb011` เป็น `604ecad78916881421fe07f6b4eb4a4f30951b5c`
  แล้ว push `main` โดยรักษางานที่ยังไม่ commit ใน checkout เดิมไว้ครบ
  คง `[skip render]`; Production ยัง user-suspended และไม่ได้ deploy/resume
- แพตช์แยกอ่านหลักฐาน เขียน และตรวจทานแคปชั่น พร้อมกำหนดเวลารอ/คืนเครดิตและ
  ตรวจข้อความตามกฎโพสต์ มือถือเลือกแคปชั่นรวมได้สูงสุด 3 แบบพร้อมคืนข้อความเดิม
  และเตรียมวิดีโอย่อสำหรับคลิปใหญ่ที่ไม่มีเสียง โดยคงเครดิตรายช่อง สิทธิ์แพ็กเกจ
  draft/owner guards, Facebook Reels และขอบเขตฟีเจอร์ retired เดิม
- [CI 41327579474](https://github.com/NOI56/PostDeeMobile/actions/runs/41327579474)
  ของ SHA นี้ผ่านก่อน deploy เวลา **23:52:04 น. ไทย (16:52:04 UTC)**:
  API 3,259 ผ่าน / 67 opt-in ข้าม, Mobile 4,571 ผ่าน / 7 optional ข้าม,
  typecheck/build/Prisma/audit และ Mobile analyze/config guards ผ่าน
  caption PostgreSQL 7 ข้อที่ข้ามใน CI ผ่านแล้วบนฐานจำลองแยกในเครื่อง
  [iOS 41327579445](https://github.com/NOI56/PostDeeMobile/actions/runs/41327579445)
  ผ่านแบบ no codesign เวลา 23:47:09 น. ไทย (16:47:09 UTC); ไม่ได้แจกหรือติดตั้ง
- Deploy
  [`dep-dbjmsh3bc2fs73d9vkog`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbjmsh3bc2fs73d9vkog)
  เริ่ม **23:52:20 น. ไทย (16:52:20 UTC)** และ **Live 23:53:52 น. ไทย
  (16:53:52 UTC)** ที่ SHA `604ecad7` ตรงกับที่ CI ผ่าน แทน `449b4657` /
  `dep-dbjksp2jnfac738a57h0` ซึ่งเก็บเป็นจุดอ้างอิงย้อนกลับ
- Startup ยืนยัน `postdee_staging`, 28 migrations และ `No pending migrations
  to apply.`; publishing activation guard ผ่านและ backlog ว่าง ไม่เพิ่ม migration
  หรือเปลี่ยน env, secret, feature flag, dependency หรือสิทธิ์แพ็กเกจ
  `npm prune` ยังรายงาน moderate vulnerabilities 4 รายการ; CI เกณฑ์ high ผ่าน
- ตรวจสดจบ **23:54:46 น. ไทย (16:54:46 UTC)**: `/health` 200, `/ready` 200
  พร้อม database/queue `ok` และ `Cache-Control: no-store`; `/posts`,
  `/captions/quota` และ `POST /captions/generate-from-clip` ไม่ส่ง token ได้ 401
  ไม่เรียก Gemini หรือเขียนเนื้อหาลูกค้า ไม่พบ app logs ระดับ error/warn ตั้งแต่
  เริ่ม deploy ถึง 16:55:12 UTC และ Production ยังคงสถานะ/เวลาอัปเดตเดิม
- APK Staging 12090 ของแพตช์นี้ติดตั้งบน emulator-5554 แล้วในรอบก่อนหน้า
  โดย UID 10197/พื้นที่เก็บข้อมูลเดิมคงอยู่ ไม่ติดตั้งซ้ำหรือแจก APK ในรอบ deploy นี้
  เจ้าของเลือกใช้ Gemini key เดิมและรอโควตารายวันรีเซ็ต จึงยังไม่ยืนยันภาษาอังกฤษ
  รอบสุดท้าย คลิปเงียบที่มีภาพ การเตรียม proxy บน Android จริง และ R2/hosted E2E
  การผ่าน health/CI และ deploy ไม่ทำให้การตรวจเหล่านี้ถือว่าผ่าน
- [บันทึกการแก้ไขและผลทดสอบ](superpowers/plans/2026-11-01-caption-quality-reliability.md)
  และ `.tmp/caption-quality/staging-health-receipt.json` เก็บหลักฐานไว้
  commit บันทึกผลภายหลังเปลี่ยนเฉพาะเอกสาร; runtime Staging คง SHA `604ecad7`

## รวมงานค้าง 4 กลุ่มขึ้น Staging — 1 พฤศจิกายน 2026

- หลังรับทราบผล native QA ที่เกิด ANR ซ้ำ เจ้าของสั่ง `main/push/deploy`
  จึงรวมแบบ fast-forward จาก `2f6d0feb` เป็น
  `449b465704e5a649f92ec3f9315b6e35ce7730ca` และ push main โดยคงงานเดิมใน
  checkout ที่มีการแก้ไขไว้ครบ รวม PR #49 เป็น merged ที่ `ac62a01a`
  ทุก commit ใช้ `[skip render]`; Production ยัง user-suspended และไม่ได้ deploy/resume
- งานที่รวมคือการอ่านชื่อร้าน/เบอร์โทรและช่องลิงก์บนเว็บ, สีข้อผิดพลาด Mobile,
  หมวดข้อผิดพลาด push แบบไม่ส่งข้อมูลส่วนตัวและเวลา permission แยกจาก initialization,
  รวมถึงเปิดลิงก์เชื่อมต่อในแอปที่รองรับก่อนใช้ browser โดยคง owner/nonce guards
  ธีม 3D ทั้ง 10 แบบ สิทธิ์แพ็กเกจ และ API contracts เดิมยังครบ
- [CI 41316009628](https://github.com/NOI56/PostDeeMobile/actions/runs/41316009628)
  ของ SHA นี้ผ่านก่อน deploy เวลา 21:35:33 น. ไทย (14:35:33 UTC): API 3,210 ผ่าน /
  67 PostgreSQL opt-in ข้าม, Mobile 4,558 ผ่าน / 7 optional previews ข้าม,
  analyze ไม่มีปัญหา และ Staging config guards 21 ผ่าน
  [Build iOS IPA 41316009633](https://github.com/NOI56/PostDeeMobile/actions/runs/41316009633)
  ผ่าน 21:36:31 น. ไทย (14:36:31 UTC), no codesign และไม่ได้แจกหรือติดตั้ง
- Deploy [`dep-dbjksp2jnfac738a57h0`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbjksp2jnfac738a57h0)
  เริ่ม 21:36:20 น. ไทย (14:36:20 UTC), **Live 21:37:44 น. ไทย (14:37:44 UTC)**
  ที่ SHA `449b4657` ตรงกับ main ที่ CI ผ่าน แทน `859d2a86` /
  `dep-dbjimstg1s2s73fs0q2g` ซึ่งเป็นจุดอ้างอิงย้อนกลับ
- Startup พบ 28 migrations และ `No pending migrations to apply.`
  Publishing activation guard ผ่านและ backlog ว่าง ไม่เพิ่ม migration หรือเปลี่ยน env
  `npm prune` รายงาน moderate vulnerabilities 4 รายการ; CI audit เกณฑ์ high ผ่าน
  ไม่มีการเปลี่ยน dependencies ในงานนี้
- ตรวจสดจบ 21:38:13 น. ไทย (14:38:13 UTC) ด้วย PowerShell HTTP: `/health` 200,
  `/ready` 200 พร้อม database/queue `ok` และ `Cache-Control: no-store`, `/posts` 401
  `/link-in-bio` ทั้งมี/ไม่มี catalog header ได้ 401 พร้อม `no-store` และ `Vary`
  ภาพ 3D 10 แบบได้ 200 เป็น PNG / `nosniff` / public cache ถูกต้อง และ SHA-256
  ตรงกับ source ทุกไฟล์ ชื่อภาพนอก allowlist ได้ 404 ทุกคำขอเป็น GET ไม่มีการเขียนข้อมูล
  ไม่พบ app logs ระดับ error/warn ตั้งแต่เริ่ม deploy ถึง 14:38:21 UTC
  ตัวตรวจ Node ในเครื่องหมดเวลาก่อนหน้านี้ แต่ PowerShell ตรวจ endpoint เดียวกันได้
- Mobile source อยู่บน main แต่ **APK 12092 ยังไม่ได้ติดตั้งหรือแจก**;
  เครื่องเจ้าของยังใช้ 12090 Native ANR ยังไม่ทราบสาเหตุแน่ชัด และ native OAuth
  acceptance ยังไม่ผ่าน ไม่ได้ทดสอบ failure push ใหม่, real provider authorization,
  iOS device, เผยแพร่หน้าเว็บจริง หรือ social publishing ในรอบนี้
  การ deploy API สำเร็จไม่เปลี่ยนสถานะการตรวจเหล่านี้
- หลักฐาน: `artifacts/pending-main-ci-receipt.json`,
  `artifacts/pending-staging-live-receipt.json` และ
  [บันทึก integration](superpowers/plans/2026-11-01-pending-work-integration.md)
  commit บันทึกผลภายหลังเปลี่ยนเฉพาะเอกสาร; runtime Staging คง SHA `449b4657`

## ธีมหน้าเว็บ 3D 10 แบบ — 1 พฤศจิกายน 2026

- เจ้าของอนุมัตินำ `859d2a86beb4adbfa6f89ef1338d1cc399359378` เข้า `main`, push
  และ deploy เฉพาะ Staging รวมแบบ fast-forward จาก `3eee7a71` โดยรักษางานที่ยังไม่ commit
  ใน checkout เดิมไว้ และคง `[skip render]` เพื่อไม่กระตุ้น Production
- [CI 41304004522](https://github.com/NOI56/PostDeeMobile/actions/runs/41304004522)
  ของ SHA นี้ผ่านก่อน deploy: Backend API 3,063 ผ่าน / 67 PostgreSQL opt-in ข้าม,
  Flutter 4,480 ผ่าน / 7 visual preview ข้าม, analyze ไม่มีปัญหา และ Staging config
  guards 21 ผ่าน; [Build iOS IPA 41304004516](https://github.com/NOI56/PostDeeMobile/actions/runs/41304004516)
  ผ่านด้วย (no codesign, ไม่ได้แจกหรือติดตั้ง)
- Deploy [`dep-dbjimstg1s2s73fs0q2g`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbjimstg1s2s73fs0q2g)
  แทน `e7fd926e` / `dep-dbjepsutlv9c73d139q0`, เริ่ม 19:07:15 น. ไทย
  (12:07:15 UTC), **Live 19:08:36 น. ไทย (12:08:36 UTC)** ที่ SHA ตรงกับที่อนุมัติ
  Startup พบ 28 migrations และ `No pending migrations to apply.`
  Publishing activation guard ผ่านโดย backlog ว่าง; ไม่เปลี่ยน env หรือสิทธิ์แพ็กเกจ
- ตรวจสด 19:08:50 น. ไทย (12:08:50 UTC): `/health` 200, `/ready` 200 พร้อม
  database/queue `ok` และ `Cache-Control: no-store`, `/posts` ไม่ส่ง token ได้ 401
  รวมถึง `/link-in-bio` ทั้งมี/ไม่มี catalog header ได้ 401 พร้อม `no-store` และ `Vary`
- ดาวน์โหลด `/profile-decorations/dimensional-*.png` ใหม่ทั้ง 10 แบบโดยไม่เข้าสู่ระบบ
  ได้ 200, PNG / `nosniff` / public cache ถูกต้อง และ SHA-256 ตรงกับ source ทุกไฟล์
  ชื่อภาพนอก allowlist ได้ 404; ไม่พบ app log ระดับ error/warn ในช่วง
  12:07:15–12:08:53 UTC คำขอตรวจทั้งหมดเป็น GET ไม่มีการแก้โปรไฟล์หรือเผยแพร่เว็บจริง
- API รองรับหมวด 3D ใหม่และ compatibility สำหรับแอปเก่าแล้ว โดยยังคงธีมเดิม
  และโควตาแพ็กเกจเดิม ไม่เพิ่ม schema/migration/dependency หรือแก้ค่าบริการ
- APK Staging 12091 ที่เตรียมไว้ยัง **ไม่ได้ติดตั้ง** แอปที่ติดตั้งเดิมจึงยังไม่เห็นหมวด 3D
  ยังไม่ได้ยืนยันการบันทึก/เผยแพร่ธีม 3D ด้วยบัญชีจริงบน Staging, device smoke,
  iOS device หรือ social publishing; Production `postdee-api` ไม่ถูก deploy/resume/แก้ค่า
  หลักฐานและขอบเขตอยู่ใน [บันทึกธีม 3D](superpowers/plans/2026-11-01-3d-storefront-templates.md)

## Deploy API `e7fd926` ขึ้น Staging — 1 พฤศจิกายน 2026

- Deploy `dep-dbjepsutlv9c73d139q0`
  ([dashboard](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbjepsutlv9c73d139q0))
  จาก `main` `e7fd926e` แทน `2a3a560` / `dep-dbjcpds9v7es739o1l1g` สั่งผ่าน API
  CI และ Build iOS IPA ของ SHA นี้ผ่านก่อน deploy
- เริ่ม 14:40:35 น. ไทย (07:40:35 UTC) Live 14:42:00 น. ไทย (07:42:00 UTC)
  `prisma migrate deploy` พบ 28 migrations และ No pending migrations
  startup log `mode=enabled; publisher=postpeer; emptyBacklogGuard=enforced` และ backlog guard ผ่าน
- ตรวจ 14:58 น. ไทย: `/health` 200, `/ready` 200 database/queue `ok` พร้อม
  `Cache-Control: no-store`, `/posts` ไม่ส่ง token ได้ 401 ไม่มี log ระดับ error/warn ตั้งแต่ Live
- การรายงาน FCM failure เข้า Sentry (`notifications.delivery`) จากหัวข้อด้านล่างจึงอยู่บน Staging แล้ว
  แต่ยังไม่ได้ทำให้ push ล้มเหลวจริงเพื่อยืนยันว่าเหตุการณ์ถึง Sentry
- ไม่ได้แก้ env ไม่ได้แจก APK ใหม่ Production `postdee-api` ยัง suspended และไม่ได้แตะ

## แจ้งปัญหาระบบและทดสอบ push จริง — 1 พฤศจิกายน 2026

- API ที่ Live ยังเป็น `2a3a560` / `dep-dbjcpds9v7es739o1l1g` ไม่ได้ deploy ใหม่
  ตรวจ `/health` และ `/ready` ได้ 200, database/queue `ok`; `/posts` ไม่ส่ง token ได้ 401
- ตั้ง Sentry owner error alert `6272986` และ Staging `/ready` monitor `10821156`
  พร้อม outage/recovery alert `6272990`; ตรวจทุกนาที พลาดสามครั้งจึงแจ้ง กลับมาสำเร็จ
  หนึ่งครั้งจึงปิดเหตุ อีเมลทดสอบถึงกล่องเจ้าของ 13:27:38 น. ไทย และกราฟมี check สำเร็จจริง
- ทดสอบส่งหนึ่ง token ของ emulator พบ `messaging/mismatched-credential` เพราะบัญชีบริการ
  เดิมไม่มี `cloudmessaging.messages.create` เจ้าของอนุมัติเพิ่มเฉพาะ
  `roles/firebasecloudmessaging.admin` ให้ `postdee-admin-verifier` ใน PostDee Staging
  บันทึกประมาณ 13:52:57 น. ไทย คง Authentication Viewer เดิม ไม่สร้าง key และไม่แก้ Render env
- หลังสิทธิ์มีผล ส่งทดสอบ foreground/background อย่างละหนึ่งครั้งสำเร็จ 1/1 และเห็นข้อความ
  บนเครื่องจริง ทั้งรายการกระดิ่งและแถบแจ้งเตือน Android ไม่ส่งโพสต์หรือแชตลูกค้า
- APK Staging 12090 บน Pixel_8 (`emulator-5554`) คงงานลิงก์ร้านและโหมดมืดเดิม
  UID 10197 / storage เดิม บัญชีและร่างยังอยู่ hash ตรงกับ APK ที่ build:
  `6f4693425adcf90c919cb89b27c0b74dcb7c70b2a7809463b611e168d026f65d`
- จำลอง Wi-Fi/mobile data ขาด แล้วกดกระดิ่ง พบข้อความให้ลองใหม่ตามจริงในวิดีโอ
  คืนการเชื่อมต่อเดิมแล้ว ไม่ล้างข้อมูลแอปหรือเปลี่ยนบัญชี
- ชุด source ปัจจุบันผ่าน Mobile 4,475 / ข้าม preview 7, analyze, APK; API ด้วย Node
  22.23.3 ผ่าน 3,104 / ข้าม PostgreSQL opt-in 67, typecheck, build และ Prisma validate
  ไม่มี schema/migration ใหม่ การเพิ่มรายงาน FCM failure เข้า Sentry ยังเป็นแพตช์ local
  ที่ต้องรวมและ deploy API ก่อนมีผล ไม่อ้างว่าโค้ดใหม่นี้อยู่บน Staging แล้ว
- ยังไม่ทำ outage/recovery drill, native crash/ANR drill, iOS หรือ real social publishing;
  อาการ emulator ไม่ตอบสนองที่งานโหมดมืดเคยพบยังไม่ได้สรุปต้นเหตุจากงานนี้
  รายละเอียดและขอบเขตอยู่ใน [บันทึก Sentry](superpowers/plans/2026-10-22-sentry-monitoring.md#system-failure-recovery-follow-up--2026-11-01)

## ทดสอบลบบัญชีกับบริการจริง — 26 ตุลาคม 2026

ผู้ใช้อนุมัติให้รวม PR #36 เข้า `main` หลัง CI ผ่าน แล้ว deploy Staging และอนุมัติการทดสอบ
ด้วยบัญชีทดสอบใช้แล้วทิ้ง ผ่าน Staging ทั้ง 2 ทาง Production ยัง user-suspended ไม่ถูกแตะ

- รวม PR #36 เป็น `35890b1` (CI Backend API และ Flutter Mobile ผ่าน) แล้ว deploy
  `dep-dbfepmnavr4c73dsis80` เป็น Live 06:03:28 UTC; startup ใช้ migration
  `20261026010000_admin_account_deletions` สำเร็จ รวม 25 migrations
- กุญแจ service account ใหม่สร้างไม่ได้เพราะ organization policy ห้ามสร้างกุญแจ จึงให้เจ้าของ
  เพิ่มบทบาท **Firebase Authentication Admin** ให้บัญชีบริการเดิม `postdee-admin-verifier`
  ที่ Render Staging ใช้อยู่แล้ว ไม่สร้างหรืออัปโหลดกุญแจใหม่และไม่แก้ secret ใน Render
- ตั้ง `FIREBASE_AUTH_DELETE_ENABLED=true` และ `UPLOAD_PROTOCOL_MODE=multipart` ชั่วคราว
  (merge เฉพาะ 2 ค่า) deploy `dep-dbff3f8m7kps738rtp30` Live 06:24:21 UTC ที่ `296bee1`
  ซึ่งต่างจาก `35890b1` เฉพาะ Mobile/เอกสาร; startup ผ่าน ยืนยันว่ากุญแจ Firebase ใช้ได้
- **ทาง 1 ลบในแอป (`DELETE /account`)** 07:15 UTC: สคริปต์บนเครื่องเจ้าของสร้างบัญชี
  `@example.com` ใหม่ → เทมเพลต 201 → readiness 200 → ลบ 200 ภายในราว 2 วินาที →
  token เดิมได้ 401 → เข้าสู่ระบบด้วยรหัสเดิมได้ `INVALID_LOGIN_CREDENTIALS`
  (Firebase เปิด email enumeration protection) และ Firebase Console ค้นหาไม่พบบัญชี
- **ทาง 2 ลบจากหน้าแอดมิน** 07:35:25 UTC: เจ้าของลบบัญชี `@example.com` ที่ 2 จาก
  `/admin` ได้ข้อความ "ลบบัญชีแล้ว" ประวัติการลบบัญชีแสดง "ลบเรียบร้อย" พร้อมเหตุผล
  ไม่มีอีเมลในบันทึก และ Firebase Console ค้นหาไม่พบบัญชี
- log ของ Render ไม่มี error/warning ระหว่างทดสอบ (บริการนี้ไม่มี request log ให้ตรวจ)
- คืนค่า `FIREBASE_AUTH_DELETE_ENABLED=false` และ `UPLOAD_PROTOCOL_MODE=dual` แล้ว
  deploy `dep-dbfg74o473hc73d2mjsg` Live 07:40:27 UTC ที่ `d113879` (API ไม่เปลี่ยน)
  เจ้าของถอดบทบาท Firebase Authentication Admin ออกจาก `postdee-admin-verifier` แล้ว
  ภาพหน้า IAM ยืนยันว่าเหลือเฉพาะ Firebase Authentication Viewer

ยังไม่ครอบคลุม: บัญชีทดสอบไม่มีการเชื่อมโซเชียลหรือไฟล์อัปโหลด จึงยังไม่ได้ยืนยันการลบ
integration/โปรไฟล์ที่ PostPeer จริง และการลบ object จริงใน R2 (เรียก owner-prefix cleanup
กับ prefix ว่างเท่านั้น) ทาง 1 เรียก API โดยตรง ไม่ได้กดผ่าน UI ในแอปบนมือถือ รายละเอียดอยู่ใน
[บันทึกแผน](superpowers/plans/2026-10-25-account-deletion-postpeer-profile.md#staging-real-service-acceptance-2026-10-26)

## Facebook Page Reels — 24 ตุลาคม 2026

[Deploy `dep-dbdqk7sipgvc739q4r50`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbdqk7sipgvc739q4r50)
เป็น **Live** ที่ source `342470fbc2f656ca4a3d289ddcd500ce58177a6e` จาก `main`
เวลา 01:41:49 น. ไทย (23 ตุลาคม 2026 เวลา 18:41:49 UTC).

- วางแพตช์บนฐาน `a4efd65` และรักษา platform settings, captions, target snapshots,
  TikTok Direct Post และ billing ของ `main` ล่าสุด ไม่คัดลอกสาขาเก่าทับระบบใหม่.
- Facebook ส่ง `contentType: 'reel'` เสมอ รวมโหมด `PAGE_DRAFT`; คง
  `published`, `isAiGenerated` และบัญชีเจ้าของโพสต์ ไม่มี Page feed fallback.
- ซิงก์ `REVENUECAT_SUBSCRIPTION_ENVIRONMENT=SANDBOX` ตาม Staging Blueprint
  ก่อนรุ่นใหม่เริ่มทำงาน; ไม่มี schema/dependency/migration ใหม่จากแพตช์ Reels.
- ตรวจด้วย Node `22.23.3`: API 2,577 tests ผ่าน/25 ข้าม (4 ชุดต้องใช้ฐานข้อมูล
  ทดสอบแยก), typecheck, build, Prisma generate/validate และ built-server
  `/health`/`/ready` ผ่าน. Backend CI ของ source เดียวกันผ่านแล้ว.
- หลัง Live: `/health` และ `/ready` ตอบ HTTP 200, database/queue `ok`,
  `/ready` มี `Cache-Control: no-store`; `/posts` ที่ไม่มี token ตอบ 401.
  ไม่พบ app error logs ในช่วง 18:40:31–18:42:33 UTC ที่ตรวจ.
- Mobile targeted tests 253 ผ่าน/1 ข้ามและ analyze ผ่าน; full suite ในเครื่อง
  หยุดเพราะ PowerShell หน่วยความจำไม่พอหลัง 2,525 ผ่าน/5 ข้าม จึงไม่ถือว่า
  full suite ผ่านจากการรันในเครื่อง. Full Mobile suite และ analyze ของ source
  เดียวกันผ่านครบแล้วบน GitHub พร้อม Backend API ที่
  [CI run 40005219097](https://github.com/NOI56/PostDeeMobile/actions/runs/40005219097).
- รอบนี้ deploy เฉพาะ API Staging ไม่แจก APK และไม่ resume/deploy Production.
  ยังไม่ได้โพสต์ Reel จริง; provider delivery, draft และ custom thumbnail E2E
  ต้องตรวจด้วยเพจทดสอบที่เชื่อมบัญชีแล้ว.

## รวมชุด Staging เข้า main — 20 ตุลาคม 2026

ผู้ใช้อนุมัติ main/push หลังตรวจรายการค้าง จึงรวม runtime `0a43e7b`, เอกสาร
ส่งมอบ `39f96f9` และผลตรวจ DB integration `ad788aa` เข้า `main` แบบ fast-forward
จากฐาน `c2777a8` เอกสารสถานะรอบนี้ไม่เปลี่ยน API runtime, dependencies,
Mobile, CI, schema หรือ migrations จากชุดที่ทดสอบแล้ว

API tree ตรงรุ่นที่ build/ตรวจและ deploy บน Staging ผล DB-enabled suite ผ่าน
138 files/2,323 tests ไม่มี skip และ DB tests 18/18 ผ่านทั้ง UTC/Asia/Bangkok
พร้อมตรวจ cleanup และปิด local fixture แล้ว รายละเอียดด้านล่าง

ก่อน push ตรวจ Render ใน My Workspace พบ Production `postdee-api` ยัง
user-suspended แม้มี auto-deploy `commit`; Staging มี auto-deploy `off`
commit เอกสารการรวมใช้ `[skip render]` เพื่อส่ง source/CI ตามคำขอโดยคงบริการเดิม
ไม่ resume/redeploy หรือแก้ Dashboard/Blueprint/environment/ฐานข้อมูลในรอบนี้
API Staging ที่บันทึกไว้ยังเป็น source `0a43e7b`; การรวมเอกสารไม่ต้อง deploy ซ้ำ
Provider/device และ live admin-to-Mobile acceptance ยังเป็นงานตรวจแยกต่างหาก

## ส่งมอบชุดแก้ Staging — 20 ตุลาคม 2026

[Deploy `dep-dbbmva3bc2fs73bnpemg`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dbbmva3bc2fs73bnpemg)
เป็น **Live** ที่ source `0a43e7b273415578d15ae3f8e970c66b362ac48e` จาก branch
`codex/staging-readiness-20261020` เวลา 20:43:18 น. ไทย (13:43:18 UTC)
วันที่ 20 ตุลาคม 2026 ใช้เวลา 1 นาที 18 วินาที ณ ตอน deploy ยังไม่ merge เข้า
`main`; การรวมภายหลังอยู่ในหัวข้อด้านบน

- Remote shell ของ instance ใหม่ `wf8ss` ยืนยัน SHA ตรง, Node `22.23.3`,
  npm `10.9.9`, Firebase Admin `14.5.0` และ Morgan `1.12.1`; ไม่มี Firestore/
  Google Cloud Storage clients หลัง prune ค่า Node 26.12.0 ด้านล่างเป็นก่อน deploy
- Startup พบ 20 migrations/ไม่มี pending, backlog guard ผ่านด้วยคิวว่าง,
  ใช้ port 10000 และ memory scheduler คง flags Social `postpeer`, guard `true`,
  push `mock`, account deletion `false` และ admin Staging ตามเดิม
- หลัง deploy `/health`/`/ready` HTTP 200 พร้อม database/queue `ok` และ `no-store`;
  `/posts`/publishing readiness ที่ไม่ส่ง token ตอบ 401 ไม่พบ error-level logs
  ในช่วง 13:42:00–13:44:21 UTC ที่ตรวจ
- Remote shell หลัง deploy ตรวจ `SELECT 1` ใน read-only transaction ผ่าน,
  migrations 20 รายการและ publish backlog 0; ทดสอบสร้าง/อ่าน/แก้ไขแถว User
  จำลองใน transaction แล้วบังคับ rollback ผ่าน ตรวจซ้ำว่าไม่มีแถวจำลองค้าง
- ไม่ sync Blueprint หรือแก้ service environment, ไม่ส่งโพสต์/Push จริง และ
  Production API/database ยังคง user-suspended; ณ ตอน deploy remote `main`
  ยังเป็น `c2777a8`

ผลส่งมอบอยู่ใน `D:\PostDeeMobile\artifacts\staging-prep-20261020\deployment.json`
และภาพ `staging-live.png`; `summary.json` เก็บผลขั้นเตรียม source เดิม
การแก้เอกสารหลัง deploy ไม่เปลี่ยน API SHA ที่รันอยู่และไม่ต้อง deploy API ซ้ำ
ผล deploy นี้ยังไม่ยืนยัน provider/device E2E; DB integration tests 18 กรณี
ที่ข้ามในรอบก่อน deploy ผ่านบนฐาน local แยกแล้วตามบันทึก follow-up ด้านล่าง

รอบนี้เตรียม source ใน managed worktree จาก `main`
`c2777a8f93048d88efb596fddbaa7244dc0f3595` ซึ่งตรวจตรงกับ remote แล้ว
ไม่ใช้ checkout เก่า `D:\PostDeeMobile` ที่ยังมีงานค้างเป็นชุด deploy และไม่คัดลอก
เอกสารหรือโค้ดทั้งไฟล์จาก branch เก่าทับระบบปัจจุบัน

- ชุดแก้ที่เลือก: Firebase Admin `14.5.0`, Morgan `1.12.1` และ scoped override
  เฉพาะ `@prisma/config@6.19.3` ให้ใช้ `deepmerge-ts@8.0.2`; คง Prisma 6.19.3
- ปรับ FCM sender ให้ใช้ modular `firebase-admin/app` และ
  `firebase-admin/messaging` พร้อม regression tests 13 กรณี ผลตรวจด้านล่าง
  เป็นของ candidate นี้ ไม่ใช้ผลจาก checkout เก่ามารับรองแทน
- ปรับ Blueprint/tests/docs ให้โครงสร้างตรงกับ Staging ที่อ่านสถานะไว้ก่อนหน้า:
  Web `starter`, branch `main`, หนึ่ง instance, auto-deploy `off` และ PostgreSQL
  `basic-256mb`, 1 GB, major version `18`, ปิดการเชื่อมต่อฐานจากภายนอก
  (`basic_256mb` เป็นชื่อแผนที่ Render API ส่งกลับ ส่วน YAML ใช้ขีดกลาง)
- คง CI, admin/trial access, publishing และ Mobile ปัจจุบันจาก `main`
  รวมถึง ElevenLabs transcription/Gemini planning; ไม่มี schema/migration ใหม่

ผลตรวจ candidate หลังเพิ่ม Node engine pin ในเครื่องด้วย Node 22.23.3/npm 10.9.9:

- API เต็มชุด `--maxWorkers=2` ผ่าน 136 files/2,305 tests
  และข้าม 2 files/18 tests ใน `adminDatabase.test.ts`/`adminUsageDatabase.test.ts`
  เพราะยังไม่ได้ตั้ง `ADMIN_TEST_DATABASE_URL` จึงยังไม่ยืนยัน DB integration สองชุดนี้
- Typecheck, build รวม admin assets, Prisma generate 6.19.3/validate/helper checks,
  shared catalog parity 100 รายการ และ generator tests 22 กรณีผ่าน
- Dependency tree ไม่มีปัญหา; production audit `--omit=dev` ที่รวม optional
  dependencies เหลือ 0 findings ทุกระดับ; clean install 446 packages และ tree check
  ผ่านโดย package/lock hashes ไม่เปลี่ยน ยืนยันซ้ำหลัง Node pin ใน
  `predeploy-clean-install-result.json`
- Blueprint ผ่าน current official JSON schema; ไม่มี Render CLI ในเครื่องจึงยัง
  ไม่ได้ตรวจแบบ platform-aware ไม่มี Mobile changes จึงไม่ได้รัน Flutter ซ้ำ
- รอบ default workers พบ profile 100-image test timeout 15 วินาทีระหว่างงาน
  parallel; ตรวจ targeted ซ้ำผ่าน 2 files/26 tests และเต็มชุด workers 2 ผ่าน
  โดยไม่เปลี่ยน source หรือ timeout เพื่อให้ผ่าน

### ตรวจ DB integration เพิ่มเติม — 20 ตุลาคม 2026

- ใช้ source เดียวกับ API ที่ deploy (`0a43e7b`; HEAD ขณะทดสอบ `39f96f9`
  เพิ่มเฉพาะเอกสาร)
  และ Node 22.23.3/npm 10.9.9 สร้าง PostgreSQL 18.1 cluster ใหม่ในเครื่อง
  ฟังเฉพาะ `127.0.0.1:55439` ฐาน `postdee_admin_fixture` และ apply migrations
  เดิมครบ 20 รายการ ไม่มี migration ใหม่ ไม่เชื่อมฐาน Staging/Production
- `adminDatabase.test.ts` และ `adminUsageDatabase.test.ts` ผ่าน **18/18**
  ทั้ง DB session timezone `UTC` และ `Asia/Bangkok` โดยตรวจค่า timezone
  ผ่าน connection ใหม่ก่อนรันแต่ละรอบ ครอบคลุม trial/audit transaction,
  rollback, คำขอซ้ำ/คำขอพร้อมกัน, การแบ่งหน้า, ช่วงเวลา และ report snapshot
- รัน API เต็มชุดพร้อม `ADMIN_TEST_DATABASE_URL` บน session `Asia/Bangkok`
  ด้วย `--maxWorkers=2` ผ่าน **138 files/2,323 tests ไม่มี skip** ใน 54.35 วินาที
  ไม่พบปัญหาที่ต้องแก้โค้ด ผล 2,305 pass/18 skip ด้านบนเป็นประวัติก่อน deploy
- ข้อมูลจำลอง 1,000 บัญชี/10,000 โพสต์/20,000 ผลส่ง: รายงานพร้อมกัน 15 ครั้ง
  ได้ผลถูกต้องทั้งหมด รายงานแรกที่นับ query ใช้ 1 SELECT; เวลาตอบรายงาน p95
  ในรอบ targeted คือ UTC 225.03 ms และ Bangkok 190.36 ms ตัวเลขนี้เป็นผล local
  ไม่ใช่การยืนยันกำลังรองรับโหลดของ Staging
- หลังทดสอบตรวจตารางแอปทั้ง 18 ตารางว่าง ไม่มี connection/transaction อื่นค้าง
  ปิด cluster ที่สร้างรอบนี้แล้วและพอร์ต 55439 ปิด เก็บ logs/ผลตรวจที่
  `D:\PostDeeMobile\artifacts\db-tests-20261020\summary.json`
  รอบนี้แก้เฉพาะเอกสารผลตรวจ ไม่ deploy ซ้ำ และยังไม่ยืนยัน provider/device E2E

หลักฐาน deploy อยู่ที่ `D:\PostDeeMobile\artifacts\staging-prep-20261020\deployment.json`
ผลข้างต้นไม่ใช่การ deploy หรือ provider/device E2E; ผลอ่าน DB จริงเพิ่มเติมอยู่ด้านล่าง

ผลอ่าน Render ก่อนเตรียมชุดนี้ใน `My Workspace`: Staging API ตอบ `/health`
HTTP 200; deploy `dep-dba83jqjnfac73enqm40` เป็น `live` ที่ commit
`1cf755eba9b156f95bb818eb2d5ee7fb7c0efd86` ตั้งแต่ 18 ตุลาคม 2026 และฐานข้อมูล
Basic 256 MB/1 GB PostgreSQL 18 เป็น `available` ผลนี้ยังไม่ใช่การ deploy หรือ
ทดสอบ candidate ใหม่ ส่วน Production API/database ถูก suspend โดยผู้ใช้และไม่ได้เปลี่ยน

**ยังห้าม sync Blueprint ทั้งไฟล์:** ผล predeploy ด้านล่างยืนยันว่า live
Social เป็น `postpeer` ต่างจาก YAML `disabled` การ sync อาจทับค่าที่ใช้อยู่
รอบนี้จึง deploy เฉพาะ SHA ที่ตรวจแล้วโดยรักษา Dashboard environment แทน และรักษา
credentials/ข้อมูลของ Staging แยกจาก Production ค่า `sync: false` ไม่ได้ยืนยัน
ว่า key ใช้งานกับ provider ได้
Render ไม่อัปเดต keys เหล่านี้ระหว่าง sync Blueprint เดิม; key ใหม่ต้องเพิ่มใน
Dashboard เอง ตาม [Blueprint specification](https://render.com/docs/blueprint-spec).

### บันทึกผลตรวจก่อน deploy

รายการนี้เป็นหลักฐานก่อน deploy; ผลของ instance ใหม่อยู่ที่หัวข้อส่งมอบด้านบน:

- ก่อน deploy process ใช้ Node `26.12.0` และไม่มี `NODE_VERSION` override จึงเพิ่ม exact
  engine pin `22.23.3` ใน package/lock ของ candidate ให้ตรง runtime ที่ใช้ตรวจ
  ผลตรวจ candidate หลังเพิ่ม pin ผ่านตามรายการด้านบน
- Live `SOCIAL_PUBLISHER=postpeer`, backlog guard `true`, `PUSH_SENDER=mock`
  และ account deletion `false` จึงคง Dashboard flags; ไม่ sync Blueprint,
  ไม่ merge เข้า `main` เพื่อหลีกเลี่ยง Production auto-deploy และไม่เปลี่ยนแผน/เครือข่าย
- `DATABASE_URL` ตรง host/database ของ Staging; R2 bucket เป็น `postdee-staging`
  และ Firebase project `project-798caf7e-85b8-45e3-af7` ตรง mobile Debug config
  และต่างจาก Production `postdee-3c163` ตรวจ service-account project ตรงกันและ
  มี private key พร้อม credentials ที่จำเป็น 8 keys โดยไม่แสดงค่าลับ
  ผลนี้ยืนยันการตั้งค่า/การมี key เท่านั้น ไม่ยืนยัน key validity หรือ provider E2E
- Read-only DB transaction `SELECT 1` ผ่าน; applied migration names 20 รายการ
  ตรง source และ Staging `1cf755e` ไม่มี migration ใหม่ และ publish backlog เป็น 0
  ไม่ได้เปิด external DB allowlist หรือเขียนข้อมูลทดสอบ
- Fresh install 446 packages → Prisma generate → prune ผ่าน; local runtime
  หลัง prune โหลด Firebase SDK/serve admin assets และตอบ `/health`/`/ready` 200
  หลักฐานแยกอยู่ใน `pruned-runtime-summary.json` ของโฟลเดอร์ artifacts รอบนี้
- Public checks ก่อน deploy ตอบ `/health`/`/ready` HTTP 200 พร้อม DB/queue `ok`
  และ `no-store`; ไม่ส่ง token แล้ว `/posts`/publishing readiness ตอบ 401
  ผลนี้เป็นของ Staging รุ่นเดิม ไม่ใช่หลักฐานว่า candidate ใหม่ขึ้นแล้ว

ตรวจ SHA/runtime/health/ready/migrations ของ instance ใหม่หลัง manual deploy แล้ว
DB integration ที่ข้ามผ่านบน local fixture แล้ว; ยังต้องทดสอบ provider/device E2E
รอบนี้ไม่มีการส่ง Push หรือสร้างโพสต์ทดสอบจริง

## ส่งมอบลูกเล่นระหว่างส่งโพสต์ แบบ 3 — 18 ตุลาคม 2026

- Runtime/CI source `5c83b3a` บนฐาน `main` ที่ตรวจล่าสุด `1cf755e` ผ่าน
  [CI 39110380204](https://github.com/NOI56/PostDeeMobile/actions/runs/39110380204):
  Flutter 2,437 pass/2 optional skips, analyze, build-guard 17 tests, API 2,291
  pass/18 optional skips, generator 22 tests, TypeScript/build/Prisma/audit
- ใช้ opt-in Test Store และ build number 12026 เพื่อข้ามปัญหา Flutter ในเครื่อง
  โดยคงค่าบัญชี/แพ็กเกจเดิม ตรวจ APK จริงและเซ็นด้วย debug key เดิมในเครื่อง
  ZIP payload ทั้ง 857 รายการตรงกันก่อน/หลังเซ็น ไม่มี private key/config ส่งขึ้น CI
- [API deploy dep-dba83jqjnfac73enqm40](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-dba83jqjnfac73enqm40)
  เป็น Live ที่ `1cf755e` เวลา 15:24:35 GMT+7 ก่อนติดตั้ง APK โค้ด API ตรงกับ
  candidate `5c83b3a` และ main ที่รวมเฉพาะ Mobile/receipt ในภายหลัง จึงไม่ต้อง
  deploy API เดิมซ้ำ รุ่นนี้นำ route fix ชื่อ YouTube จาก main ไปใช้ด้วย ไม่มี migration ใหม่
- Startup ยืนยัน 20 migrations ไม่มี pending; health/ready ตอบ 200 พร้อม DB/queue
  ok และ unauthenticated posts/publishing-readiness ตอบ 401 ไม่พบ app error ใหม่
  ค่า service/flags/secrets/network/auto-deploy และ Production ไม่เปลี่ยน
- อัปเดต emulator `12025` → `12026` ผ่าน volume-aware helper สำเร็จ รักษา UID,
  adopted volume, first-install, บัญชี, ร่าง, ช่องทาง 2/4 และ Pro 244/250 ทั้ง Home
  กับ Account ตรวจ Home/Calendar/filter/รายละเอียดเดิม/Account และกลับ Home ผ่าน
  ไม่พบ fatal/unhandled/E Flutter/crash ใน log 907 บรรทัด
- ครั้งแรกอ่านแพ็กเกจไม่สำเร็จ แต่ read-only refresh หนึ่งครั้งกลับมา Pro ตามเดิม
  สาเหตุยังไม่ยืนยัน ไม่แก้สิทธิ์/บัญชี ไม่มีการส่งคลิป ซื้อ สร้าง AI หรือบันทึกฟอร์ม
  ไม่มีโพสต์กำลังส่งจริง จึงยังไม่ยืนยัน active animation/FPS บน native รอบนี้
  รายละเอียดโพสต์ยังต้องเปิดใหม่หลัง parent refresh เพื่อดูผลที่ใหม่ขึ้น
- [แผนและหลักฐาน](superpowers/plans/2026-10-18-publishing-motion.md) ระบุ source,
  SDK/config/APK/signature hashes และข้อจำกัดครบ เก็บหลักฐานที่
  `artifacts/publishing-motion-20261018` ในเครื่อง ไม่ใส่ artifacts เข้า Git

## ส่งมอบ account deletion authorization — 14 ตุลาคม 2026

- ผู้ใช้อนุญาต main/push/deploy หลังแก้ช่องทาง retry ลบบัญชี Source เริ่มจาก
  main `1bf125c` เป็น `5ebb0ac` และ follow-up `3481f3f` ที่เพิ่ม await การแปลงโลโก้
  เพื่อผ่าน Flutter analyzer รุ่นใหม่ ทั้ง main และ branch งาน push แล้ว
  งานเดิมที่ยังไม่ commit และ QA artifacts ถูกเก็บไว้ ไม่แก้ Production
- CI [`38452410378`](https://github.com/NOI56/PostDeeMobile/actions/runs/38452410378)
  ที่ SHA `3481f3fcff4c78d11b954a45906341a784d7654c` ผ่าน API 1,871 tests,
  Mobile เต็ม 2,189 tests, build/analyze/Prisma และ generator 22 tests
  มีการทดสอบ migration บน PostgreSQL 18.1 จำลองและ Prisma จริง 16 กรณี
  ก่อนส่งมอบ ไม่สร้างหรือติดตั้ง APK ใหม่
- [Render `dep-db785nvavr4c73a1cm80`](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db785nvavr4c73a1cm80)
  เป็น Live ที่ source เดียวกันเวลา 02:15:41 GMT+7 ใช้ 2m06s
  Start command ลง migration ก่อนเปิด API ตรวจภายในฐาน Staging ยืนยัน
  migration `20261014003000_authorize_account_deletion` สำเร็จ รวม 17 รายการ
  คอลัมน์ proof nullable ไม่มี default และไม่มีการเติมสิทธิ์ให้ข้อมูลเดิม
- `/health` และ `/ready` ตอบ 200 พร้อม DB/queue ok; ไม่ส่ง token แล้ว
  account/publishing readiness และ POST purchase-readiness ตอบ 401
  หน้าร้าน noikub เดิมเปิดได้ มี 2 ลิงก์ ตรวจ error log ของ instance ใหม่ไม่พบ
  ไม่ได้ทดสอบลบบัญชีหรือ cleanup ผ่าน Firebase/provider จริง
- คง Firebase project/ฐานข้อมูล Staging เดิม, 1 instance,
  `FIREBASE_AUTH_DELETE_ENABLED=false`, `SOCIAL_PUBLISHER=disabled` และ
  `PUBLISH_QUEUE=memory`; auto-deploy ปิดอยู่ ไม่แก้ secret/plan/network rules
  Production API ยัง user-suspended และไม่มี deployment ใหม่
- เอกสาร receipt เท่านั้นไม่ต้อง deploy ซ้ำ รายละเอียดอยู่ใน
  `superpowers/plans/2026-10-14-account-deletion-authorization.md`
  ข้อจำกัด TypeScript fixtures เดิม 142 จุด และ Redis/หลาย process/
  Firebase/provider/device acceptance ยังไม่ถือว่าปิดงาน

## ส่งมอบ security fixes จาก main ปัจจุบัน — 13 ตุลาคม 2026

- ใช้ baseline remote `main` ล่าสุด `f5dea16` ที่ fetch แล้ว (เริ่มจาก `c4e5220`) แยก branch
  `codex/security-main-delivery` และเก็บงานที่ยังไม่ commit ใน worktree เดิมไว้
  ไม่ใช้ patch จาก branch เก่าทับหน้าลิงก์ร้าน/เผยแพร่เว็บไซต์หรือระบบโพสต์ใหม่
- API เพิ่ม purchase-readiness protocol 1 แบบ additive และคง GET preparation
  สำหรับแอปเก่าไว้ก่อน โดยล็อก owner ใน transaction สุดท้ายของ User/Post/
  Subscription; เปิด owner marker ใน legacy ด้วย ไม่เปลี่ยน schema/provider
  หรือ Production flags คิวข้ามหลาย process และ provider calls ที่เริ่มแล้ว
  ยังมีข้อจำกัด
- แอปรักษา draft/ธีม/รูป/หน้าร้านและ pending purchase เดิม พร้อมเพิ่ม generation
  guards, bound HTTP/native auth และ push recipient UID ต้องส่ง API additive
  ก่อนติดตั้ง APK ใหม่ การเปลี่ยน GET เป็น read-only เป็นขั้นปล่อยแยกภายหลัง
- รวม source และตรวจโค้ดซ้ำแล้ว เพิ่ม test 148 กรณี ผ่าน API 1,816 tests,
  build/schema และ Flutter 2,171 tests/analyze ผู้ใช้อนุญาตให้ใช้ test/build
  ตามปกติของโปรเจกต์สำหรับการส่งมอบนี้ โดยยกเว้น sandbox ของ skill
  Runtime `9244f16` push เข้า main แล้ว และ deploy เป็น Live บน STAGING
  [dep-db71pfbl550s73ag4uo0](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db71pfbl550s73ag4uo0)
  เมื่อ 18:59:41 GMT+7; `/health` และ `/ready` ผ่าน ตรวจพบ migrations เดิม 16
  ชุด ไม่มีค้าง APK8017 ติดตั้งทับด้วยลายเซ็นเดิม ข้อมูลร้าน/session ยังอยู่
  ตรวจ Home/Calendar/Account/ร้าน noikub 2 ลิงก์, ราคา Test Store และเปิด/ปิด
  ฟอร์มยืนยันเบอร์ผ่าน ไม่ส่ง OTP ไม่ซื้อจริง ไม่โพสต์หรือลบบัญชีจริง
  ผล CI/smoke เก่าไม่ใช่ผลชุดใหม่ Production API ยัง user-suspended
  เอกสารส่งมอบอยู่ใน `superpowers/plans/2026-10-13-security-main-delivery.md`

## ส่งมอบ API และตรวจภาพ/วิดีโอ R2 — 8 ตุลาคม 2026

- ผู้ใช้อนุญาต deploy Staging และตรวจสื่อเพิ่มจากงาน source/main เดิม
  [Render dep-db3m2g59fdbs73ecbib0](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db3m2g59fdbs73ecbib0)
  เป็น Live ที่ source `9baa18c3483b2abd9b6f0ac619e74c00e15cbec6`, instance
  `gc9v8`; API/runtime ตรงกับ code `36dbacc` ที่ผ่าน CI เดิม
- Build ผ่านและมี 14 migrations ไม่มี pending; schema/lock/source configuration
  ไม่มีส่วนต่างจากรุ่น API เดิม `ae65b9d` ยืนยัน Staging DB/Firebase project
  เดิม และคง `SOCIAL_PUBLISHER=disabled`, memory scheduler 1 instance
  ไม่เปลี่ยน Production/แพ็กบริการหรือซื้อบริการเพิ่ม
- `/health` และ `/ready` ตอบ 200 พร้อม DB/queue `ok` และ readiness `no-store`;
  ไม่ส่ง token แล้ว posts/publishing readiness ตอบ 401
  SDK token เดิมเรียก `/auth/me` ได้ 200 owner ตรง และ
  `/posts?includeMedia=true&limit=3` ได้ 200, `private, no-store`, posts 0
  ส่วน `limit=0` ได้ 400 `INVALID_POST_LIMIT`; publishing readiness ยังตอบ
  503 `SOCIAL_PUBLISHING_UNAVAILABLE` พร้อม `private, no-store` ตามที่ปิดไว้
  การปลอม owner header ไม่แทน Firebase owner แต่ยังไม่ใช่หลักฐานสองบัญชีจริง
- อ่าน metadata/R2 ของ owner เดิมอย่างเดียว: video keys จาก managed upload
  เก่า 2 รายการตอบ 404 และรูป profile ที่มีอยู่ตอบ Range 206 `image/png`
  64 bytes จึงยังไม่มีโพสต์/คลิปจริงที่ใช้ยืนยัน native Home preview
- ตรวจ R2 แยกด้วยไฟล์สร้างใหม่ 2 keys ภายใต้ synthetic-owner namespace:
  PNG 833 bytes กับ H.264 MP4 1 วินาที 180×320 ขนาด 1,892 bytes
  PUT/GET ได้ 200; bytes/SHA/MIME ตรง, Range 206 ได้ 64 bytes พร้อม
  Content-Range/prefix ตรง และ ffmpeg decode ภาพ/คลิปในเครื่องผ่านทั้งคู่
  ลบเฉพาะ 2 keys ใหม่นี้ใน finally และ GET 404 ยืนยัน cleanup ครบ
  ไม่เขียน DB/post/quota/customer/provider และไม่บันทึก signed URL/token/UID
- หลักฐานที่ redacted เก็บเฉพาะในเครื่องที่ `artifacts/staging-api-20261008`
  ได้แก่ deployment/authenticated-media receipts, R2 results และรูปหน้า Live;
  ไม่ใส่ artifacts เข้า Git เอกสารสรุปอยู่ในแผนรวมงาน
- ยังไม่ยืนยัน Home ที่มี cover/video จริงหรือการแยกสอง authorized owners;
  provider acceptance/crash recovery, Redis worker, multi-instance และ
  Production gates ยังเหมือนเดิม ไม่อ้างว่าพร้อมใช้งาน Production ทั้งระบบ

## รวมงานค้างและเครื่องมือทดสอบ — 8 ตุลาคม 2026

- ชุดลด UI ข้างล่างเข้าและ push `main` แล้วที่ `b1f793c`; source แอป `aafd076`
  ผ่าน CI `37749129032` จึงถือเป็นงานส่งมอบขั้นแรก ไม่ใช่งานค้างใหม่
- ชุดรวมงาน `36dbaccb1d23ee46f9c970f2fdd8fff3d32b01d0` commit/push และเข้า
  remote `main` แล้ว local/origin main ตรงกัน; CI source เดียวกัน
  `37754460435` ผ่าน Backend API และ Flutter Mobile แล้ว ชุดนี้เพิ่ม Home ผ่าน
  `GET /posts?includeMedia=true&limit=3`,
  `/ready`, ปิดระบบแบบรอให้งานเสร็จ, กู้สถานะโพสต์จากผลที่บันทึกครบ และ
  ครอบคลุม owner barrier ของ GET/HEAD ที่อาจเปลี่ยนสถานะ รวม URL ตัวพิมพ์และ
  ท้าย slash ของ social/billing และ `/uploads/:uploadId`; รอคำขอเดิมจบก่อนลบ
  บัญชี ส่วนเตรียม User มีในแต่ละ route ของ main แล้วหลัง validation/quota
  จึงรักษาของเดิมและไม่เพิ่ม upsert ซ้ำ ไม่มี migration/การเปิด provider/
  เปลี่ยน Render หรือ dependency lock; สถานะหลักฐานอยู่ใน
  `superpowers/plans/2026-10-08-integrate-pending-main-work.md`
- Helper `tool/postdee-staging.ps1` เปิด `POSTDEE_STAGING_BUILD=true` ชัดเจน
  แม้ ignored config เดิมไม่มีค่านี้ ป้ายอยู่ในแถบเล็ก 18 dp ไม่ทับปุ่ม;
  production ปิดโดยค่าเริ่มต้นและไม่เปลี่ยนสิทธิ์ล็อกอินหรือแพ็กเกจ
- Launcher Windows `tool/launch-postdee-android.ps1` หา worktree ที่เป็น `main`
  จริง, SDK จาก environment/local.properties/ตำแหน่งผู้ใช้ และ Flutter/ignored
  Test Store overlay จาก common workspace ใช้ helper ตรวจค่าเดิมก่อน build
  โดยไม่ฝังชื่อผู้ใช้หรือคัดลอก key เข้า Git

```powershell
# ตรวจตำแหน่งอย่างเดียว: ไม่เปิดแอป ไม่ build ไม่ install และไม่เรียก adb
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tool\launch-postdee-android.ps1 -ResolveOnly
# Open the existing Pixel_8 app without build/install/force-stop or Flutter
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tool\launch-postdee-android.ps1 -AvdName Pixel_8 -OpenOnly
# Build and update Staging from main for a new delivery
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tool\launch-postdee-android.ps1 -AvdName Pixel_8
```

The launcher defaults to AVD `Pixel_8` and reads each serial's actual name with
`adb emu avd name` during selection and boot polling. It stops if identity cannot
be verified or multiple emulators use that name. After a build it revalidates
the same name and serial immediately before installation, force-stop and app
launch; a reused or changed serial stops the workflow. Only a window clearly
matching the selected serial's port may be focused; an unknown window leaves
other windows untouched. `-OpenOnly` requires an existing Staging package and
stops without installing if it is missing. It opens the installed APK without
certifying that APK's source against latest `main`; use update mode for a new
delivery. Both modes retain the existing AVD, keystore and application data.

The 2026-10-30 follow-up adds `tool/test-android-launcher.ps1`, which exercises
the workflow with fake bridge/process operations only. It covers named-AVD
selection, boot polling, duplicate/missing devices, serial reuse during a build
or before app actions, opening without updating, and forwarding the installed
versionCode through update mode. These tests do not open an emulator or install
an actual application.

Launcher ไม่ fetch/push/deploy และไม่รับรองว่า main ที่ checkout เท่ากับ remote
ล่าสุด ต้องตรวจ SHA ก่อนเริ่ม QA ใช้ `install -r` โดยคง AVD/keystore เดิม;
หาก signature ไม่ตรงจะหยุด ไม่ uninstall/ล้างข้อมูลเพื่อแก้ผ่าน
`-ResolveOnly` กับ parser ผ่านแล้ว; API 1,609 tests/107 files, Flutter 1,588 tests,
final badge/Home 45 tests, analyze และ Staging APK build ผ่านในเครื่อง
ติดตั้งแบบ `install -r` ด้วยลายเซ็นเดิมแล้ว บัญชี/session ลิงก์ร้าน และ Free 0/3
ยังอยู่ Native เห็น Home/ปฏิทิน/ลิงก์ร้าน/บัญชี, ลิงก์ 2 รายการ, YouTube 1/4
และมีเฉพาะ 4 ช่องทาง หน้าสร้างโพสต์ 4 ขั้นพร้อมร่าง (1) เป็น full-screen ไม่มี
dock และปิด X โดยไม่แก้ไขกลับ Home ได้ ป้าย Staging ไม่มีเส้นใต้
ไม่ได้กด save/publish/ซื้อแพ็กเกจ/OTP/แก้การเชื่อมต่อ CI รุ่นนี้ผ่านทั้ง 2 jobs
และตั้งใจข้าม APK build บน main push; ใช้ APK ที่ build/ตรวจจริงในเครื่อง
APK build/install ตรงกัน 281,390,530 bytes, Flutter 3.44.1 / Dart 3.12.1,
SHA256 `e5620b662a051bd9b0f889fae60f867cbbeaa14ae3bea558eba7c8c7b84cedd7`
source/runtime/signature receipt รายละเอียดอยู่ในแผนรวมงาน และไม่ใช่ provider E2E
API ชุดนี้ deploy และตรวจ Staging เพิ่มตามผลวันที่ 8 ตุลาคมข้างต้นแล้ว
แต่ Home ของบัญชีที่ตรวจไม่มีโพสต์ จึงยังไม่ยืนยัน nonempty native preview
รุ่นมือถือใหม่ยังแสดง placeholder ได้เมื่อ API เก่าไม่ส่ง URL

## ส่งมอบชุดลด UI มือถือ — 8 ตุลาคม 2026

- Source `aafd0769bd6ded57339531d7dbc1129de2590c67` บน
  `codex/mobile-ui-cleanup-staging` รวม `main` ล่าสุด `81f0b9f` แล้ว จึงเก็บ
  ลูกเล่นแท็บด้านล่าง หน้าสร้างโพสต์ 4 ขั้น และเทมเพลตเว็บ 100 แบบครบ
- เอาการ์ดยอดวิว/ไลก์เดือนนี้ออกจาก Home, เอารายการ Shopee/Lazada ที่ยังไม่รองรับ
  ออกจากหน้าช่องทาง และเอาเมนูเทมเพลตแคปชัน/ลิงก์หน้าโปรไฟล์ออกจาก Account
  เทมเพลตยังเลือกในหน้าสร้างโพสต์ และลิงก์ร้านยังเปิดจากแท็บด้านล่างได้
- [CI รุ่นรวม 37749129032](https://github.com/NOI56/PostDeeMobile/actions/runs/37749129032)
  ใช้ source/workflow SHA เต็มข้างต้นและผ่านทั้งสอง jobs: Flutter analyze / 1,571 tests,
  Backend 104 files / 1,556 tests, generator 22 tests, build/schema/audit และ APK build
- ดาวน์โหลด CI artifact และตรวจ receipt/source/config/package/signature แล้ว;
  ขนาด 285,747,082 bytes, SHA256
  `444a6385f13f63c2e450e70bfaa0cfd48264c6fe7a2953f750bae978529c6a9d`
  ตรงกับไฟล์จริง ใช้ Flutter 3.47.6 / Dart 3.13.5 และไม่ได้ติดตั้ง APK ของ CI
- APK ในเครื่องสร้างจาก source เดียวกันด้วย Flutter 3.44.1 / Dart 3.12.1
  ใช้ Staging defines ที่ tracked และ RevenueCat Test Store overlay เดิมที่อยู่
  เฉพาะในเครื่อง ไม่คัดลอกหรือส่ง SDK key ขึ้น Git; ขนาด 303,482,075 bytes
  และ SHA256 `a99cc8b2fb3b80802aeda26f3526984cce705494e8a3ee06c9da7ddf81264099`
- Package `com.postdee.postdee_mobile.staging`, version `0.1.0-staging` / code 1,
  min/target SDK 24/36 และลายเซ็น debug เดิม ติดตั้ง `install -r -t` บน
  emulator-5556 สำเร็จ โดย installed APK hash ตรงกับไฟล์ที่สร้าง
- เปิดแอปใหม่แล้วบัญชีเดิมยังอยู่, YouTube เชื่อม 1/4, แพ็กฟรี 0/3;
  Native smoke ยืนยัน Home ไม่มีการ์ดสถิติ, Account ไม่มีสอง shortcut และ
  หน้าช่องทางมีเฉพาะ TikTok/YouTube/Instagram/Facebook โดยไม่กดบันทึกข้อมูล
  โพสต์ ซื้อแพ็กเกจ เชื่อม/ยกเลิกบัญชี หรือขอ OTP
- Source API, workflow และ Staging infrastructure ไม่มีส่วนต่างจาก `main`
  จึงไม่ต้อง deploy Render หรือเพิ่ม migration; `/health` ตอบ HTTP 200
  เวลา 15:16:53 Asia/Bangkok วันที่ 8 ตุลาคม 2026
- APK ของ CI ใช้ config ตัวอย่างที่ปิด RevenueCat และ Runner debug key;
  ใช้ APK ในเครื่องที่มี Test Store overlay และ key เดิมสำหรับเครื่องจำลอง
  หลักฐาน build/config/hash อยู่ใน ignored `apps/mobile/build` ไม่ใส่ APK หรือ
  ข้อมูลบัญชีไว้ใน Git; การส่งขึ้น App Store/Play Store ไม่อยู่ในรอบนี้

## ส่งมอบเทมเพลตโครงหน้าใหม่และแก้กรอบโลโก้ — 7 ตุลาคม 2026

- รุ่นปัจจุบัน `ae65b9d5eacddf6f9cf000bdb4efb44b4e82b3e0` บน
  `codex/profile-compositions-integrated-staging` รวมบัญชีจาก `main` `ebc9c47`,
  หน้าสร้างโพสต์ 4 ขั้น และเทมเพลตโครงใหม่ 5 หมวด × 20 แบบ ใช้ `contain`
  จัดโลโก้ร้านตรงกลางให้เห็นรูปครบ โดยเก็บกรอบ/สีและการครอปภาพปกตามเดิม
- [CI 37633935019](https://github.com/NOI56/PostDeeMobile/actions/runs/37633935019)
  ผ่าน API 104 ไฟล์ / 1,556 tests, Flutter analyze / 1,559 tests,
  build/schema/audit และสร้าง APK Staging ด้วย Flutter 3.47.6 / Dart 3.13.5
- [Render dep-db35c71srm7s73e5sf1g](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db35c71srm7s73e5sf1g)
  เริ่ม 21:24:28 และ Live 21:26:27 Asia/Bangkok ใช้เวลา 1m59s;
  source/instance `mrmmb` ตรง SHA เต็ม มี 14 migrations ไม่มี pending,
  port 10000, publisher disabled และ memory scheduler ตามเดิม
- Runtime แบบอ่านอย่างเดียวผ่าน stable IDs 100, โลโก้ contain/จัดกลาง 100,
  ภาพปกยัง cover 100 และ PNG 8 ไฟล์ ใช้ข้อมูลจำลองในหน่วยความจำ ไม่แก้ฐานข้อมูล
  หรือหน้าเว็บลูกค้า การตรวจเว็บในเครื่องผ่านกรอบ Gallery/Portrait กับรูปกว้าง/สูง
  ที่ 320/393px ทั้ง 8 กรณี ไม่มีล้นหน้าและเห็นขอบรูปครบ
- APK source/config/hash ตรง receipt; config ตัวอย่างที่ tracked ตรงค่าทดสอบ
  ในเครื่องทั้ง 9 ข้อ เซ็นสำเนาด้วย key เดิมแล้วติดตั้ง `install -r` บน emulator-5556
  สำเร็จ Installed SHA256 ตรง `efaccc5c683a7e41cbbe01373859c68c301e0bf3b75fb641d476bee1cb26d228`;
  package `com.postdee.postdee_mobile.staging`, version `0.1.0-staging` / code 1,
  min/target SDK 24/36 บัญชี/ร่าง/preferences ตรงกับก่อนติดตั้ง
- Native A3/D3 แสดงโลโก้เต็มรูปตรงกลางกรอบเดิมและยกเลิกตัวอย่างได้ ลิงก์เดิม
  2 รายการยังอยู่ ไม่มีปุ่ม pause หรือ visual overflow ที่สังเกต หลัง smoke ร่างและ
  Flutter preferences ตรงเดิม บัญชีเดิมยืนยันจาก token-owner identity ที่ตรง
  namespace ของร่าง; Firebase session/token payload เปลี่ยนและยังเป็น opaque
  จึงไม่อ้างว่าทุก preference file ตรงทุก byte หลังเปิดแอป ไม่พบ crash/Flutter/
  RenderFlex markers ใน process ที่ตรวจ เปิด picker หมวดหรูหราไว้ให้ผู้ใช้แล้ว
- ไม่มี migration/secret/แพ็กบริการใหม่ ไม่ merge `main` หรือ deploy Production
  และไม่กด Apply/Save/Update/Publish หรือแก้ข้อมูลหน้าเว็บลูกค้าระหว่าง QA; public browser/รูป R2,
  iOS และเครื่องจริงยังไม่ยืนยัน รายละเอียดและหลักฐานอยู่ใน
  `docs/superpowers/plans/2026-10-07-profile-template-categories.md`

## ประวัติส่งมอบโครงหน้าใหม่ — รุ่นทดลอง `9c7fa74`

- Source `9c7fa74cc6910063fc88a66568860ac64609f02f` บน
  `codex/profile-compositions-integrated-staging` รวมหน้าบัญชีจาก `main` ล่าสุด
  `ebc9c47` หน้าสร้างโพสต์ 4 ขั้นจาก Live `550f73a` และเทมเพลต 100 แบบโครงใหม่
  ผ่านการตรวจ Git blob/delta ว่าแต่ละระบบและเอกสารยังอยู่ครบ
- [CI 37623591224](https://github.com/NOI56/PostDeeMobile/actions/runs/37623591224)
  ผ่าน API 1,555 และ Flutter 1,556 tests พร้อม analyze/build/schema/audit
- [Render dep-db342ek9v7es73astung](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db342ek9v7es73astung)
  Live เวลา 19:57:18 Asia/Bangkok; Source และ instance `bsf55` ตรง SHA เต็ม
  มี 14 migrations ไม่มี pending, port 10000, social publisher disabled
  และ memory scheduler ตาม configuration เดิม ไม่เพิ่ม migration/secret/แพ็กบริการ
- Runtime fixtures แบบอ่านอย่างเดียวผ่าน 100 IDs, 5 หมวด × 20 โครง,
  PNG 8 ไฟล์, ธีมเดิม 7 แบบ และ headers ของ route จำลอง โดยไม่แก้ profile ลูกค้า
- [APK CI 37627939566](https://github.com/NOI56/PostDeeMobile/actions/runs/37627939566)
  ผ่านทั้งสอง jobs และสร้าง APK จาก source `9c7fa74` สำเร็จ ใช้ Flutter 3.47.6 /
  Dart 3.13.5 และ config ตัวอย่างที่ tracked ซึ่งตรงค่าทดสอบในเครื่องทั้ง 9 ข้อ
  ไม่ส่ง private JSON/key ไป GitHub; Flutter-tool บน Windows ค้างตอนเริ่มทำงาน
  จึงใช้ CI สร้างแทน (ไม่อ้างว่า local analyze ผ่าน) เซ็น APK ที่ดาวน์โหลดด้วย
  debug key เดิมในเครื่องแล้ว ลายเซ็นตรงกับแอปเดิม ติดตั้งแบบ `install -r` บน
  emulator-5556 สำเร็จ APK ที่ติดตั้งตรงไฟล์ที่ตรวจ บัญชี/ร่าง/preferences ทุกไฟล์
  ตรงกับก่อนติดตั้ง แอปเปิด Home และแพ็กเกจ Free เดิมได้ ตรวจ native 15 ตัวอย่าง
  บัญชี และสร้างโพสต์แล้ว ข้อมูลบัญชี/ร่าง/Flutter preferences เดิมไม่เปลี่ยน
- ผลตรวจรุ่น `9c7fa74` เป็น provisional: พบกรอบแกลเลอรีตัดขอบโลโก้ร้าน
  ชุดแก้ใช้ `contain` ตรงกลางกรอบทั้งเว็บและมือถือสำหรับโลโก้ที่อัปโหลดใน
  100 เทมเพลต โดยเก็บกรอบ/สี/ตัวอักษรย่อและการครอปภาพปก/พื้นหลังไว้ตามเดิม
  Local API 1,556 tests/build ผ่าน จากนั้นรุ่นแก้ `ae65b9d` ผ่าน CI และส่ง
  API/APK ที่ตรงกันตาม receipt ปัจจุบันด้านบน งานนี้ไม่แก้ข้อมูลหน้าเว็บลูกค้า
- ไม่ merge `main` หรือ deploy Production; ข้อจำกัดตรวจเว็บสาธารณะ/รูป R2 ผ่าน
  browser ยังเหมือนเดิมตามสิทธิ์ที่บล็อกและคำข้ามตรวจเว็บก่อนหน้า รายละเอียดอยู่
  `docs/superpowers/plans/2026-10-07-profile-template-categories.md`

### สร้าง APK Staging ผ่าน GitHub Actions แบบเลือกเปิด

Workflow `ci.yml` มี input `build_staging_apk` ค่าเริ่มต้น `false` และ
`apk_source_ref` สำหรับระบุ source มือถือที่ต้องการตรวจและสร้างโดยตรง การเปิด
build ยังรัน checks เดิมก่อน ใช้ `staging_build_number` ระบุ version code
เพื่ออัปเดตแอปเดิมได้ โดยรับจำนวนเต็ม 1–2100000000 เท่านั้น; ค่าว่างใช้ค่า
จาก pubspec ตามเดิม ค่า input ผ่าน environment และ quoted shell array
โดยไม่แทรกลง shell command โดยตรง ตั้งแต่ 2026-10-24 (security Batch 6)
`apk_source_ref` ต้องเป็น commit ที่อยู่บน branch ของ repository นี้ (workflow
fetch ทุก branch แล้วตรวจด้วย `git for-each-ref --contains HEAD refs/remotes/origin`)
ref ของ pull request จาก fork จะถูกปฏิเสธก่อนรัน checks

ตัวเลือก `staging_test_store_billing` ค่าเริ่มต้น `false` คง APK ที่ปิด billing
ไว้ตามเดิม เปิดได้เฉพาะ manual dispatch ที่เปิด `build_staging_apk` ด้วย
เมื่อเลือก `true` ต้องตั้ง repository secret
`POSTDEE_REVENUECAT_TEST_STORE_ANDROID_API_KEY` เป็น public Android Test Store
SDK key เดิมที่ขึ้นต้น `test_` เท่านั้น ไม่มีการอัปโหลด signing key หรือ private
configuration Helper `scripts/prepare_staging_ci_defines.py` ตรวจ allowlist,
Staging API, Firebase, mock-auth และ base-billing ก่อนสร้าง merged defines
ใน `RUNNER_TEMP` โดยไม่พิมพ์ key/config และไม่แก้ไฟล์ใน checkout
หาก key หายหรือค่าผิดจะหยุดก่อน build; secret อยู่เฉพาะขั้นตอนเตรียม Test Store

Artifact `postdee-staging-debug-<runId>` อายุ 3 วันมีเฉพาะ APK/receipt ไม่มี
merged defines Receipt ระบุ source SHA, mode billing, config/APK hash,
build flags และ package/version code ที่อ่านจาก APK จริง ต้องเทียบ receipt
กับ source/config ที่ตั้งใจใช้ แล้วเซ็นสำเนา APK ด้วย debug key เดิมในเครื่อง
ก่อนอัปเดตแอปแบบเก็บข้อมูล สำหรับ emulator ที่ติดตั้งบน adopted volume
ให้ส่ง APK ที่เซ็นแล้วเข้า `Invoke-PostDeeAndroidApkUpdate` ใน
`apps/mobile/tool/android-install-volume.ps1` เพื่อรักษา UID/volume และตรวจว่า
version code ไม่ลดลง ห้ามติดตั้งทับด้วย raw `adb install` สำหรับเครื่องที่ใช้ Test Store อยู่
ให้เลือกโหมด Test Store เพื่อคง billing เดิม การสร้าง APK สำเร็จยังต้องตามด้วย
การตรวจ signature/package และ smoke-test แอปที่ติดตั้งจริง

## ส่งมอบหน้าสร้างโพสต์ 4 ขั้น — 7 ตุลาคม 2026

- ส่ง candidate `550f73aba0dc90ebd3e0039181b89733d0e104f3` บน branch
  `codex/post-create-wizard-staging` ตามคำอนุญาต push/deploy ของผู้ใช้
  ใช้ baseline `630e20a` ซึ่งรวมระบบโลโก้และเทมเพลต 100 แบบไว้ครบ แยกงาน
  Account ที่กำลังแก้อยู่ออก; `main` ยังเป็น `bcd7153` ไม่มี merge หรือ deploy Production
- [CI run 37612609890](https://github.com/NOI56/PostDeeMobile/actions/runs/37612609890)
  ยืนยัน head SHA ตรง candidate และผ่านทั้ง Flutter Mobile (1475 tests/analyze)
  และ Backend API (1469 tests/build/Prisma/catalog checks/dependency audit)
- [Render deploy dep-db32ki2jnfac738gcicg](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db32ki2jnfac738gcicg)
  เป็น specific-commit deploy ของ `postdee-api-staging`; Source และ checkout log
  ตรง SHA เต็ม แสดง **Deploy succeeded | Live** เวลา 18:19:22 Asia/Bangkok
  ใช้เวลา 1m54s Start log ยืนยัน 14 migrations และไม่มี pending migration,
  publisher `disabled`, listener port 10000 และ scheduler ตาม configuration เดิม
- API tree ตรงรุ่น Live ก่อนหน้า `fc087c4` ไม่มี backend/schema/migration ใหม่
  ไม่เปลี่ยนแผนบริการ secrets หรือ provider gates และ Auto-Deploy ยังคงปิด
  การ Live หลัง internal health check ของ Render ไม่ใช่หลักฐาน HTTP/browser
  E2E ของโดเมนสาธารณะ; รอบนี้เคารพสิทธิ์ที่บล็อกไว้และคำข้ามตรวจเว็บก่อนหน้า
- UI มือถือส่งผ่าน APK ไม่ได้อัปเดตจาก Render โดยอัตโนมัติ สร้าง APK Staging
  จาก clean candidate ผ่านแล้ว SHA-256:
  `0424f85f7f104cb514ca38f4ac375bb536d503481d1881820babfdf224c7be01`
  ตรวจ package/API/Firebase และ runtime assets ที่ไม่ว่างครบทั้งสามไฟล์
  ใช้ base Staging configuration เดิม (Firebase เปิด, mock auth/billing ปิด)
  ไม่ติดตั้งซ้ำขณะเครื่องจำลองกำลังใช้งานร่วมกัน โดย composer runtime ตรงรุ่น
  ที่ผ่าน native smoke ก่อนหน้าครบทั้ง 4 ไฟล์หลัง normalize line endings
- หลักฐาน CI, APK และภาพ `composer-staging-deploy-live.jpg` อยู่ใน task
  visualization folder; รายละเอียดขอบเขตและข้อจำกัดการทดสอบอยู่ใน
  `docs/superpowers/plans/2026-06-06-mobile-ui-refresh.md`

## ส่งมอบโลโก้แพลตฟอร์ม — 6 ตุลาคม 2026

- ผู้ใช้อนุญาต push และ deploy ชุดโลโก้ขึ้น Staging แล้ว ส่ง feature commit
  `fec5763a8bc5b143448e9af864ec08a9174acbf0` บน
  `codex/pinterest-mobile-ui`; `main` ยังคงเป็น `bcd7153` ไม่มีการ merge ในรอบนี้
- [GitHub CI run 37456579263](https://github.com/NOI56/PostDeeMobile/actions/runs/37456579263)
  ตรวจ SHA ข้างต้นและผ่านทั้ง Flutter Mobile กับ Backend API รวม analyze,
  tests, production build, Prisma validate และ production dependency audit
- [Render deploy dep-db2do6ei0phs73eagveg](https://dashboard.render.com/web/srv-d9bb72ojs32c739osa5g/deploys/dep-db2do6ei0phs73eagveg)
  ของ `postdee-api-staging` แสดง **Deploy succeeded | Live** โดย Source เป็น
  `fec5763` Log ยืนยัน checkout SHA เต็ม, build สำเร็จ และ service Live เวลา
  **18:33:27 น. Asia/Bangkok** ใช้เวลา 1m49s
- Start log ระบุฐาน `postdee_staging`, migrations 14 รายการ และ
  `No pending migrations to apply.` ไม่มี schema/migration ใหม่ในงานโลโก้
  ระบบฟัง port 10000, scheduler เริ่ม และ social publisher ยังเป็น `disabled`
- การเลือก specific commit ผ่าน Dashboard ปิด Auto-Deploy ของ Staging
  ตามขั้นตอน Render; Settings แสดง disabled หลัง deploy ต้องรวมรุ่นนี้เข้า
  branch ที่บริการติดตามก่อนเปิด Auto-Deploy อีกครั้งเพื่อไม่ให้รุ่นเก่ามาแทน
  ไม่ได้เปลี่ยนแผนบริการ, env secrets หรือ deploy Production
- เบราว์เซอร์ปฏิเสธการเข้าถึง `postdee-api-staging.onrender.com` เพราะ saved
  permission block จึงไม่ได้ตรวจหน้า Live หรือ PNG ผ่านช่องทางอื่นเพื่อเลี่ยง
  การบล็อก ผล Live ข้างต้นยืนยันจาก Render ไม่ใช่ผล browser E2E/HTTP ของหน้าเว็บ
  All-seven artwork/asset parity/layout checks ผ่านในเครื่องตามแผนโลโก้
- หลักฐานภาพ `platform-logo-staging-deploy-live.png`, DOM snapshot และ
  `platform-logo-github-ci.json` อยู่ในโฟลเดอร์ visualization ของงาน
  รายละเอียด local/native verification และข้อจำกัดอยู่ใน
  `docs/superpowers/plans/2026-10-06-profile-platform-logos.md`

ตรวจสถานะ 5 ตุลาคม 2026: API และฐานข้อมูล Staging กลับเป็น Active แล้ว และ
Link in Bio รุ่นใหม่ขึ้น Staging เวลา **18:26 น. Asia/Bangkok** ส่วน Production
ยัง suspended รอบนี้ไม่มีการ deploy Production จ่ายเงิน เปลี่ยนแผน หรือแก้
configuration ของบริการ

## ผลตรวจ Link in Bio บน Staging — 5 ตุลาคม 2026

- PR [#13](https://github.com/NOI56/PostDeeMobile/pull/13) merge เข้า `main` เป็น
  `97a7b89b0984f7e41b0422a9c542d6cc9f91e0c9`; feature commit `43773ba`
  มี API/mobile tree ตรงกับ merge commit ที่ส่งขึ้น Staging
- Render service `srv-d9bb72ojs32c739osa5g`, deploy
  `dep-db1ohp142hec73dksqqg` แสดง Live เวลา 18:26 น. Log ยืนยันว่า migration
  `20261005180000_add_link_in_bio_profile` ถูกนำไปใช้ และ migrations ทั้ง 13 รายการ
  เสร็จครบแล้ว ไม่ใช่เพียงการ validate schema หรือ generate client ในเครื่อง
- [x] แอป Android Staging ที่ล็อกอิน Firebase เผยแพร่ชื่อ `PostDee Demo`, slug
  `postdee-demo-20261005` สำเร็จบน API จริง
- [x] หน้า `/p/postdee-demo-20261005` ตอบ HTTP `200` โดยไม่ต้องล็อกอิน พร้อม
  `Cache-Control: no-store` และ CSP `script-src 'none'` การตรวจ HTTP นี้ยืนยัน
  response ของหน้าที่เผยแพร่ ไม่ใช่หลักฐานการแสดงผลในเบราว์เซอร์จริง
- [x] URL `https://EXAMPLE.com` ถูกคืนในรูป canonical
  `https://example.com/` และปุ่มคัดลอก URL ที่ยืนยันแล้วแสดง native toast สำเร็จ
- [x] Flutter 1,048 tests, API 1,106 tests, analyze/build, Prisma schema/helper
  checks ผ่าน; GitHub CI ของ PR และ `main` รวม unsigned iOS build ผ่าน
  ผล iOS นี้ยืนยันการ build เท่านั้น ยังไม่ใช่การติดตั้งหรือทดสอบบน iPhone จริง
- [x] หน้าเว็บทดสอบในเครื่องผ่าน browser QA ทั้งขนาดมือถือและ desktop ก่อนทดสอบ
  Staging โดยไม่ถือว่าผล local เป็นการตรวจหน้าเว็บบนโดเมน Live
- [ ] การแสดงผลหน้าเว็บ Staging จริงในเบราว์เซอร์และการเปิดลิงก์จากแอปยังไม่ยืนยัน
  การเข้าถึงโดเมน Live ผ่าน browser ถูก saved user-permission block แม้ผู้ใช้
  อนุญาตรอบนี้แล้ว จึงไม่ได้ใช้ browser อื่นหรือ HTTP เป็นทางเลี่ยงการบล็อก
- [x] ยกเลิกเผยแพร่จากแอปผ่านหน้าที่ยืนยันและ DELETE response สำเร็จ สถานะเปลี่ยน
  เป็นยังไม่ได้เผยแพร่ และนำ URL/ปุ่มคัดลอก/ปุ่มเปิดเว็บออก โดยชื่อหน้าและลิงก์
  canonical เดิมหนึ่งรายการยังอยู่ให้แก้ไขหรือเผยแพร่ใหม่
- [x] หลัง unpublish กดตรวจสถานะเว็บไซต์ผ่าน authenticated owner GET ได้สถานะ
  ยังไม่ได้เผยแพร่และไม่มีปุ่มคัดลอก/เปิดเว็บ จากนั้น force-stop/start โดยไม่ล้าง
  ข้อมูล แอปกลับ Home ด้วยบัญชีเดิม เปิดผ่านการ์ด Home และ reload API ได้สถานะ
  ไม่เผยแพร่ตรงเดิม ชื่อ `PostDee Demo`, slug และลิงก์ `https://example.com/`
  หนึ่งรายการยังอยู่ครบในรอบ restart นี้
- [x] เผยแพร่ตัวอย่างเดิมซ้ำ เปลี่ยนชื่อเป็น `PostDee Demo Updated` แล้วกดอัปเดต
  หน้าเว็บไซต์และ authenticated owner GET สำเร็จ snapshot ที่เผยแพร่อัปเดตแล้ว
  ยังคง URL เดิมพร้อมปุ่มคัดลอก/เปิดเว็บที่ยืนยันจาก API และไม่มีคำเตือนว่ามี
  การแก้ไขที่ยังไม่ได้เผยแพร่หรือสถานะไม่ทราบผล การตรวจนี้ไม่รวมกดเปิดโดเมนจริง
- [x] หลังอัปเดต ยกเลิกเผยแพร่ผ่าน confirmation อีกครั้งและ owner GET คืนสถานะ
  ไม่เผยแพร่ โดยไม่มีปุ่มคัดลอก/เปิดเว็บ ตัวอย่างปัจจุบันชื่อ
  `PostDee Demo Updated`, slug เดิมและลิงก์ canonical หนึ่งรายการ ถูกทิ้งไว้
  **ไม่เผยแพร่** ในหน้าแก้ไขส่วนตัว
- [ ] หน้า Live `404` หลังยกเลิกเผยแพร่ยังไม่ได้เรียกเพราะเคารพ domain block
  ข้างต้น ห้ามนับว่า full publish → live browser → unpublish/anonymous `404`
  E2E ผ่านแล้ว และห้ามอ้างว่าตัวอย่างข้างต้นยังเป็นหน้าสาธารณะที่เปิดอยู่
- [ ] การลบบัญชีจริงแล้วหน้าเว็บหายยังไม่ผ่าน และยังคงปิด Firebase account
  deletion จน durable owner barrier และ release gates ที่ระบุด้านล่างครบ

ผลนี้ยืนยันการเผยแพร่/อัปเดต/ยกเลิกเผยแพร่และโหลดสถานะ Link in Bio ผ่านแอป/API
รวมการอ่านหน้าแบบ anonymous ในรอบเผยแพร่แรกบน Staging แต่ยังไม่ยืนยัน browser
E2E บนโดเมนจริง หรือ provider E2E ของ Gemini, RevenueCat, R2 หรือ PostPeer ใน
release candidate นี้ และไม่อนุญาตให้เปิด Production ก่อนผ่าน gates ที่เหลือ

Dashboard ระบุ Web Service Staging เป็นแผน `Starter` ที่ตั้งไว้อยู่แล้ว
รอบเปลี่ยนเมนูและเพิ่มเว็บหน้าโปรไฟล์นี้ไม่ได้ซื้อหรือเปลี่ยนแผนบริการ
รอบเตรียม source วันที่ 20 ตุลาคมปรับ Blueprint ให้ตรง Starter/Basic ที่อ่านพบ
โดยยังไม่ได้ sync หรือเปลี่ยนบริการ รายการ Free/expiry ในบันทึกเก่าเป็นประวัติ
ไม่ใช่แผนหรือวันหมดอายุปัจจุบัน

บันทึกสถานะ 4 ตุลาคม 2026: Render Dashboard แสดง **Workspace suspended**
เพราะค้างชำระ และไม่แสดงปุ่ม Manual Deploy ของ `postdee-api-staging` ในรอบนั้น
`/health` ตอบ HTTP `503` พร้อม `x-render-routing: suspend` บริการยังติดตาม
`main` แต่ commit ที่ deploy สำเร็จล่าสุดใน Dashboard คือ `208b4e5` การ push/merge
โค้ดใหม่จึงไม่ใช่หลักฐานว่าบริการกลับมาใช้งานได้ ต้องคืนสถานะ workspace แล้ว
deploy และตรวจ candidate SHA, `/health`, migration และ provider gates เดิมอีกครั้ง
ก่อนทดสอบบริการจริง รอบนี้ไม่มีการจ่ายเงินหรือเปลี่ยนแผน Render

ทบทวนเอกสาร ณ 10 สิงหาคม 2026: **Blueprint ใน repository ติดตาม `main` แต่การ
deploy สำเร็จหรือ `/health` ผ่านไม่ได้ยืนยันว่า R2, Gemini/ElevenLabs, Firebase,
RevenueCat หรือ PostPeer ผ่าน E2E ใน release candidate เดียวกัน** ผลที่ระบุว่า
ผ่านด้านล่างเป็นบันทึกการทดสอบเดิมและต้องตรวจซ้ำตามรายการก่อน Production

- Blueprint: `postdee-staging` (`exs-d9bb3it7vvec73ceggl0`)
- API: `postdee-api-staging` (`srv-d9bb72ojs32c739osa5g`)
- URL: `https://postdee-api-staging.onrender.com`
- Database ในบันทึก Free เดิม: `postdee-postgres-staging` (`dpg-d9bb66ojs32c739oqt10-a`)
- Database expiry ในบันทึก Free เดิม: 14 สิงหาคม 2026; ปัจจุบันอ่านพบแผน Basic
- บันทึกเดิม — Firebase: project `project-798caf7e-85b8-45e3-af7`, Email/Google เปิดแล้ว;
  Google Sign-In → Firebase ID token → Render Staging API ผ่านบน Android Emulator
- บันทึกเดิม — RevenueCat: Test Store products/entitlements/current offering และ sandbox-only
  webhook ตั้งแล้ว; purchase และ true Restore/resync E2E ผ่านบน Emulator ด้วย
  Firebase UID หลัง deploy backend และตั้ง server REST key แล้ว
- บันทึกเดิมระบุว่า R2 รับวิดีโอทดสอบจากแอปได้ แต่ยังต้องตรวจยืนยันว่า bucket Production ไม่มี
  object จากรอบทดสอบและลบ object ทดสอบที่อัปโหลดสำเร็จด้วยตนเอง
- บันทึกการทดสอบเดิมระบุว่าเคยตั้ง `ELEVENLABS_API_KEY` ชุด Staging แล้ว และ
  รุ่นปัจจุบันแยกเสียง M4A ขนาดเล็กก่อนส่งถอดเสียง อย่างไรก็ตาม repository
  มองไม่เห็นค่า secret ปัจจุบัน จึงต้องยืนยัน Dashboard และทดสอบคลิป 38 MB ซ้ำ
  บน release candidate เพื่อยืนยัน timing, cleanup และโควตา
  ส่วน Gemini ยังต้องผ่าน functional E2E แยก ขณะที่ Social ถูกคืนเป็น
  `disabled` หลังผ่าน connected-account E2E เฉพาะ YouTube Shorts Private
  แบบโพสต์ทันทีหนึ่งครั้ง; แพลตฟอร์มอื่น การตั้งเวลา และ Production ยังไม่ผ่าน

Staging ใช้ทดสอบโค้ดและผู้ให้บริการจริงก่อนส่งเข้า Production โดยต้องไม่ใช้ฐานข้อมูล
bucket วิดีโอ Firebase project หรือ webhook token ชุดเดียวกับผู้ใช้จริง

## โครงสร้างที่เตรียมไว้

ไฟล์ `render.staging.yaml` ระบุทรัพยากร Staging แยกดังนี้ โดยการปรับ source
รอบนี้ยังไม่ได้นำไป sync กับ Render:

- Web Service: `postdee-api-staging`
- PostgreSQL: `postdee-postgres-staging`
- Database/User: `postdee_staging`
- Region: Singapore
- Branch: `main`
- Auto-deploy: `off`; ใช้ manual deployment หลังตรวจชุด source/config แล้ว
- Build/test keeps platform-native optional tools; after the Prisma migration,
  startup prunes development and optional packages. Firebase Auth remains
  available, while unused Firestore/Google Cloud Storage clients are not kept in
  the running Staging service.
- Web plan: `starter`, หนึ่ง instance
- Database plan: `basic-256mb`, disk 1 GB, PostgreSQL major version `18`
- Database `ipAllowList: []` ปิด external connections; ไม่เปิด allowlist เพื่อข้าม
  ข้อจำกัดการ query ผ่าน MCP
- Production safety guards ยังเปิดผ่าน `NODE_ENV=production`
- Push และ Firebase account deletion ยังปิดไว้ในรอบแรก

Render Dashboard และ Blueprint ตาม `main` เหมือนกัน แต่ก่อน sync ยังต้องตรวจ
live environment diff ตามข้อกำหนดด้านบน การตรงกันเฉพาะ branch/plan ไม่ได้ยืนยัน
provider flags หรือ credentials

## ค่าใช้จ่ายและข้อจำกัด

- Staging ที่อ่านพบใช้ Web Starter และ Database Basic ซึ่งเป็นทรัพยากรแบบเสียเงิน
  การปรับ Blueprint ในเครื่องไม่ได้ซื้อ อัปเกรด หรือลดแผนบริการ
- ตรวจ Billing/Usage และราคาจาก Dashboard ก่อนสร้างหรือเปลี่ยนทรัพยากรทุกครั้ง
  ไม่ใช้ราคาและวันหมดอายุของ Free จากบันทึกเดือนกรกฎาคมแทนสถานะปัจจุบัน
- หากต้องสร้าง Staging ใหม่ ให้ใช้ชื่อ/ฐาน/credentials ชุดทดสอบแยก ห้ามนำไปชี้
  ฐาน Production เพื่อประหยัดค่าใช้จ่าย
- Bandwidth และ build minutes ยังนับตามโควตา workspace

อ้างอิง: [Render Free instances](https://render.com/docs/free) และ
[Render pricing](https://render.com/pricing)

## Secrets ที่ต้องเป็นชุดทดสอบ

กรอกค่า `sync: false` ใน Render Dashboard เท่านั้น ห้ามใส่ค่าจริงใน Git หรือแชต:

- `CLOUDFLARE_R2_*`: ใช้ bucket สำหรับ Staging เท่านั้น
- `FIREBASE_PROJECT_ID`: ใช้ Firebase project สำหรับ Staging เท่านั้น
- `REVENUECAT_WEBHOOK_AUTH_TOKEN`: ใช้ RevenueCat Test Store/webhook ของ Staging
- `REVENUECAT_REST_API_V1_KEY`: server-only key สำหรับอ่าน subscriber ตอนผู้ใช้
  กด Restore และตรวจ TRANSFER; ห้ามใช้ mobile SDK key แทนและห้ามใส่ใน Flutter
- `GEMINI_API_KEY` และ `ELEVENLABS_API_KEY`: ควรใช้ key จำกัดโควตาสำหรับ Staging

### Billing environment isolation (Batch 1 source change)

Before an authorized API rollout, set
`REVENUECAT_SUBSCRIPTION_ENVIRONMENT=SANDBOX` for isolated Staging and
`PRODUCTION` for production. The respective Blueprints now declare these
values; this source change does not modify the live dashboard. The separate
`REVENUECAT_ADDON_ENVIRONMENT` must also match the intended purchases.
Production rejects Test Store and unproven subscription purchase metadata.
TRANSFER requires the server REST v1 key to reconcile existing users from
subscriber readback. Verify source revocation, destination activation and
provider-failure retries in Staging before any production release. No schema
or mobile update is required. See
`docs/superpowers/plans/2026-10-23-billing-security-batch1.md` for owner actions
and historical-grant limits.

## สถานะ AI transcription ที่ถือเป็นข้อมูลจริง

หน้า AI ตัดต่อและ Subtitle Studio ถูกถอดจากเมนูใช้งานปัจจุบันแล้ว โดยใช้
Link in Bio แทนและยังเก็บ AI แคปชัน รายการ AI edit ต่อไปนี้เป็นบันทึกของ
backend/compatibility เดิม ไม่ใช่ความสามารถที่โฆษณาในแอปรุ่นนี้

- `render.yaml` และ `render.staging.yaml` ใน `main` ตั้ง
  `TRANSCRIPTION_PROVIDER=elevenlabs` และ `EDIT_PLAN_PROVIDER=gemini`
- Production (`render.yaml`) และ Staging (`render.staging.yaml`) กำหนดค่า
  `GEMINI_CAPTION_MODEL=gemini-2.5-flash-lite` และ
  `GEMINI_EDIT_PLAN_MODEL=gemini-3.5-flash-lite` ไว้อย่างชัดเจน
- คำขอ transcript และ visual ของ Gemini 3.5 ใช้ structured JSON และไม่ส่ง
  `generationConfig.temperature` ส่วน Gemini 2.5 สำหรับ caption จะลองใหม่เมื่อ
  เกิดข้อผิดพลาดชั่วคราว แล้วใช้ local template เดิมโดยตรงหากยังไม่สำเร็จ โดยไม่
  เรียก Gemini รุ่นที่สอง
- ElevenLabs Scribe v2 เป็นตัวถอดเสียงพร้อมเวลา ส่วน Gemini ใช้วิดีโอพร็อกซี
  และ transcript เพื่อเลือกช่วง; หาก Gemini ใช้งานไม่ได้จะใช้กฎ PostDee
- เว้น `ELEVENLABS_TRANSCRIPTION_KEYTERMS` ว่างไว้จนกว่าจะวัดความคุ้มค่า
- การมี API key หรือค่ารุ่นโมเดลอยู่ใน Dashboard ไม่ได้แปลว่าโมเดลนั้นถูกเรียก
  ต้องตรวจค่า `TRANSCRIPTION_PROVIDER` ของ service ที่ Deploy จริงทุกครั้ง
- ทุก optional toggle ของ AI edit เริ่มปิด หน้า seller-facing ให้ผู้ใช้เปิดได้
  เฉพาะ subtitle, silence, repeated-speech และ `AI ใส่เอฟเฟกต์เสียงให้`;
  target-only ยังคงทำงานได้โดยไม่เปิด toggle ส่วนการ์ด colour/audio ถูกซ่อน
- AI SFX ใช้ `/ai-edits/prepare` และ AI minutes ตาม source duration เมื่อ
  sound-design analysis สำเร็จ. Recipe คืนเพียง allowlisted `soundId` กับ
  `sourceSeconds`; Mobile กำหนดเสียงที่ 25%, map ผ่านช่วงตัดจริง และ render จาก
  procedural WAV ภายในแอป. ไม่มี UI เลือกเสียง/เวลา/ความดังเอง. Provider หรือ
  timing unavailable ต้องได้รายการว่างแบบ fail closed และ unavailable-only
  ต้องไม่ลดนาที
- Staging ยังห้ามอ้าง AI SFX E2E ผ่านจน ElevenLabs quota กลับมา แล้วทดสอบทั้ง
  original/shortened clip, Preview/full export และ A/V sync บน Pixel 8 กับ
  iPhone จริง
- Transcript gaps are silence candidates only. The Android/iOS client confirms
  each candidate against the source waveform before rendering; failed or
  ambiguous verification keeps the original audio. Mobile ใช้ FFmpeg
  `silencedetect` เป็น final authority และส่งเฉพาะช่วงที่ยืนยันแล้วไปทุก render
  path; probe ที่สำเร็จแต่ไม่พบช่วงปลอดภัยแยกจาก probe ที่ล้มเหลว
- `transcript.boundarySegments` เป็นหลักฐานขอบประโยคภายในสำหรับจัด target แม้
  ปิดซับที่มองเห็นอยู่; หากหลักฐานไม่ปลอดภัย Mobile เก็บ planner cut เดิมและ
  แจ้งเตือน โดยไม่ย้อนใช้ raw segment
- การประกอบเวลา fragment ภาษาไทยเพื่อหาคำพูดซ้ำต้องตรงแบบ exact NFC และอยู่ใน
  reliable segment เดียวกันเท่านั้น หากพิสูจน์ไม่ได้ให้ fail closed และ
  repeat-only ที่ unavailable ไม่ลด AI minutes
- Color-only edits at original duration remain an internal/legacy QA route for
  Pro users and do not consume AI editing minutes; sellers cannot select this
  card from the current setup. เส้นทางทดสอบนี้ไม่ extract/upload/prepare;
  colour + shortening หรือความสามารถที่ต้องใช้เสียงยังเรียก prepareหนึ่งครั้ง
  ส่วน unknown enabled capability ต้องหยุดก่อนเกิด side effect

`render.staging.yaml` ประกาศ `FIREBASE_SERVICE_ACCOUNT_JSON` เป็นค่าลับ
(`sync: false`) สำหรับ service account ของ Firebase project ที่ใช้กับ Staging
เท่านั้น (ห้ามใช้ของ production เพราะ token ของ Staging จะตรวจไม่ผ่านและทุกคน
login ไม่ได้) เมื่อใส่แล้ว API จะเช็คทุกคำขอว่าบัญชีถูกปิดหรือ token ถูกเพิกถอน
หรือไม่ ถ้ายังไม่ใส่ API ยังทำงานได้แต่จะเช็คแค่ลายเซ็น token
ยังคงใช้ `PUSH_SENDER=mock` และ `FIREBASE_AUTH_DELETE_ENABLED=false` เพื่อป้องกัน
การลบผู้ใช้หรือยิง Push ผิดระบบ
รวมถึงใช้ `SOCIAL_PUBLISHER=disabled`. ในโค้ดชุดนี้
`GET /publishing/readiness`, `POST /posts`, `PATCH /posts/:id` และ
`POST /posts/:id/publish-now` จะตอบ `503 SOCIAL_PUBLISHING_UNAVAILABLE`;
create/reschedule/publish-now หยุดก่อนตรวจ upload readiness, อ่านโควตา, เขียน post
หรือเปลี่ยนคิว ส่วน `DELETE /posts/:id` ยังใช้ยกเลิกคิวเดิมได้

Mobile เรียก readiness หลังยืนยันและก่อนใส่ลายน้ำหรืออัปโหลด พร้อมแสดงข้อความไทย
เมื่อระบบปิดอยู่ แต่ `acceptingPosts: true` เป็นเพียง config gate ว่า API process
ไม่ได้ใช้ `disabled` เท่านั้น ไม่ได้ตรวจ PostPeer, R2, queue/worker หรือ connection
ของผู้ใช้. เมื่อเปิดรับงาน response ต้องมี `platformSettingsVersion: 1`; ให้ apply
Prisma migration และ deploy/ตรวจ API ก่อนปล่อย Mobile Phase 2; Mobile ปัจจุบัน
ตรวจทั้ง `acceptingPosts` และ integer version อย่างน้อย 1 และหยุดก่อน upload หาก
ไม่มี/ผิดรูปแบบ/เก่ากว่า. Client เก่าหรือการ
เปลี่ยน config หลัง preflight ยังอาจอัปโหลดไฟล์ก่อน
`POST /posts` ตอบ `503`; object แบบนั้นต้องถูกล้างด้วยนโยบายไฟล์ชั่วคราว

readiness ทั้งกรณี `200` และ `503` ส่ง `Cache-Control: private, no-store` เพื่อไม่ให้
เก็บผลเดิมไว้ใช้ซ้ำ. ค่านี้เป็นมาตรการป้องกันเท่านั้น และไม่ใช่หลักฐานว่า cache คือ
สาเหตุของผลทดสอบวันที่ 10 สิงหาคม

ฉบับร่างโพสต์เป็นข้อมูลในเครื่อง แยกด้วย stable authenticated UID ใต้ Application
Support และคัดลอกวิดีโอ/หน้าปกไว้ในพื้นที่ของแอป การกดบันทึกร่างไม่สร้าง API Post,
ไม่อัปโหลด R2, ไม่เรียก provider/queue และไม่ใช้ post quota; backend ไม่มีสถานะ
`DRAFT`. ร่างไม่ซิงก์ข้ามเครื่อง แต่อาจอยู่ใน OS backup ตามการตั้งค่าอุปกรณ์
เมื่อโพสต์ถูกรับเข้าคิวแล้ว Mobile จึงลบร่าง; ถ้าขั้นตอนก่อนรับเข้าคิวล้มเหลวต้อง
เก็บไว้ และถ้าลบหลังเข้าคิวไม่สำเร็จต้องแสดงคำเตือน พฤติกรรมนี้ยังต้องเก็บหลักฐานบน release candidate
จริงก่อนถือว่าผ่าน

`INBOX_DRAFT` ของ TikTok และ `PAGE_DRAFT` ของ Facebook เป็นร่างที่ provider หลัง
กด Post ไม่ใช่ร่างในเครื่อง: ต้องอัปโหลด สร้าง server Post เข้าคิว เรียก provider
และใช้โควตาตามจำนวนปลายทาง

แต่ละร่างเก็บ `clientRequestId` เดิมไว้ตลอดการส่ง รวมถึงหลังแอป restart หรือไม่ได้รับ
response. API สร้าง post แบบ database-first: ครั้งแรกสำเร็จตอบ `201`; การส่ง key เดิม
พร้อม intent เดิมตอบ `200 idempotentReplay: true` และซ่อม queue job ที่หายได้; intent
ที่เปลี่ยนหรือ post เดิมจบ `FAILED` ตอบ `409` โดยไม่อ้างว่าเข้าคิวใหม่ ส่วน client เก่า
ที่ไม่ส่ง key ยังใช้ได้แต่ไม่มีการป้องกันรายการซ้ำ หาก enqueue ครั้งแรกตอบ `503` แถว
`QUEUED` จะยังอยู่เพื่อให้ retry key เดิมซ่อมคิว ไม่ใช่ rollback แถวทิ้ง

การป้องกันนี้ครอบคลุม post/โควตา แต่ยังไม่ครอบคลุมไฟล์ remote: ร่างยังไม่เก็บ key
ของวิดีโอ/หน้าปกที่อัปโหลดสำเร็จ ดังนั้น lost response แล้ว retry อาจอัปโหลด object ใหม่
ก่อน API คืน post เดิม ต้องพิสูจน์การ reuse/cleanup และ R2 lifecycle ก่อน Production
หน้าผลลัพธ์ต้องแสดง `QUEUED`, `PUBLISHING`, `PUBLISHED` และ `PARTIAL_PUBLISHED`
ตาม response จริง; status ที่ไม่รู้จักห้ามแสดงว่าสำเร็จและต้องเก็บร่างไว้

เมื่อจะทดสอบ Social จริง ให้เพิ่ม `POSTPEER_API_KEY` ชุดทดสอบใน Dashboard ขณะที่
publisher ยัง `disabled`, ใช้บัญชี disposable เชื่อม/refresh, ตรวจและยกเลิก post
สถานะ `QUEUED`/ตั้งเวลาเดิมทั้งหมดก่อน แล้วจึงสลับเป็น
`SOCIAL_PUBLISHER=postpeer` เฉพาะช่วงทดสอบแบบควบคุม. Scheduler แบบ in-process
อ่าน post ครบกำหนดจาก Prisma ทุกประมาณ 5 วินาที จึงอาจส่งคิวเก่าทันทีหลังเปิด

Staging Blueprint จึงตั้ง `SOCIAL_PUBLISH_REQUIRE_EMPTY_BACKLOG=true` ไว้ด้วย.
เมื่อสลับเป็น PostPeer ระบบใช้ aggregate count เพียงคำสั่งเดียวแบบ atomic โดยกรองสถานะที่อยู่ใน
`QUEUED` หรือ `PUBLISHING` ของ post ทุกผู้ใช้ (รวมรายการที่ตั้งไว้ในอนาคต) ก่อนเริ่ม
scheduler และก่อนเปิดรับ HTTP traffic. ถ้าจำนวนรวมไม่เป็นศูนย์หรืออ่านฐานข้อมูลไม่ได้
deploy ใหม่จะไม่เริ่ม โดยไม่อ่านหรือแสดง id, ผู้ใช้, caption หรือ media; Production
Blueprint ไม่ถูกแก้

candidate ถัดไปอ่าน config ครั้งเดียวแล้วส่ง object เดียวกันให้ app และขั้นตอนเริ่ม
scheduler. ตอน startup ต้องเห็น log ที่ไม่มี secret ดังนี้:

- `Social publishing startup: mode=<disabled|enabled>; publisher=<disabled|postpeer>; emptyBacklogGuard=<not-enforced|enforced>`
- เมื่อเปิด PostPeer พร้อม guard ต้องเห็น `Social publishing activation guard passed: publish backlog is empty`
  หลัง scheduler start สำเร็จเท่านั้น

ห้ามตีความ deploy Live หรือ log scheduler/listener ทั่วไปเป็น guard pass. ก่อนกดโพสต์
รอบใหม่ต้องเก็บ startup mode, publisher, guard enforcement, guard-pass log และ
authenticated readiness `200` พร้อม header `private, no-store` จาก process เดียวกัน

โค้ด Social ปัจจุบัน ensure ผู้ใช้ก่อนบันทึก profile, ส่งชื่อ profile แบบ
pseudonymous ที่ PostPeer กำหนดให้มี, poll ผล `202 pending/publishing` ประมาณ 2 นาที
โดยไม่สร้าง external id ปลอม และคืน `platformResults` ใน `GET /posts` แล้ว ค่า
Phase 2 ใหม่คือ TikTok `INBOX_DRAFT`; YouTube title + Private/Unlisted/Public +
kids/synthetic/certification; Instagram share-to-feed; Facebook Page Reels แบบ
publish/page-draft. TikTok direct/`SELF_ONLY` เป็น legacy compatibility และยังห้าม
เปิดให้ client ใหม่จน creator-info/consent/audit ครบ.
`FACEBOOK_REELS` คง enum เดิม แต่ส่ง PostPeer `platform: 'facebook'` กับ
`platformSpecificData.contentType: 'reel'` เสมอ ไม่มี Page feed fallback; คง
`PUBLISH|PAGE_DRAFT`, optional `isAiGenerated`, captions และ target snapshots เดิม.
ยังต้องผ่าน Page Reel/draft E2E ด้วยบัญชีจริง หน้าปกที่ส่งเป็น best effort และ
ต้องตรวจการแสดงจริง โดย provider อาจเลือกหน้าปกเอง หลัง deploy publisher ใหม่
งาน queued/scheduled Facebook เดิมจะใช้เส้นทาง Page Reels ด้วย ไม่มี migration
หรือ client field/environment variable ใหม่ และไม่ใช้เพดาน Page Video กับ Reels
Instagram ไม่มี Private รายโพสต์ และ Facebook `PUBLISH` อาจเผยแพร่จริง จึงต้องใช้
เฉพาะบัญชี disposable ที่ไม่มีผู้ติดตามหรือข้อมูลจริง ส่วน `PAGE_DRAFT` ต้องมี
หลักฐาน final draft จาก provider ก่อนถือว่าสำเร็จ
Retry ทำได้เฉพาะ error ที่ยืนยันว่า provider ยังไม่รับงาน; outcome ที่ไม่แน่นอนต้อง
ตรวจปลายทางก่อนกดใหม่

Mobile Review ต้องแสดง display name หรือ external account id ของบัญชี/channel/page
ปลายทางทุกช่อง พร้อม outcome ที่ขอ หากชื่อ/id ว่าง ค่าบังคับไม่ครบ หรือ outcome ยัง
ระบุไม่ได้ ต้องปิดการยืนยันและให้ refresh/reconnect แทนการเดาเป้าหมาย ข้อมูลที่เห็นใน
Review ไม่แทน server control: API ยัง resolve/snapshot/revalidate account จริงเอง

Post ใหม่เก็บ `platformSettings` และ internal `platformTargets` snapshot จาก connection
ปัจจุบัน ตรวจซ้ำก่อน commit และก่อน worker call; connection ที่หายหรือเปลี่ยนต้อง fail
closed. API/queue response ต้องไม่คืน `platformTargets` หรือ `providerPostId`.
`deliveryOutcome` สาธารณะมี `LIVE|PRIVATE|UNLISTED|DRAFT`; `PUBLISHED` หมายถึงส่งตาม
intent สำเร็จ ไม่ได้แปลว่าสาธารณะเสมอ. แถวเก่าอาจเป็น null และ queued legacy row
อาจไม่มี target snapshot จึงต้อง inspect/drain ก่อนเปิด PostPeer.

owner coordinator เป็น memory map ภายใน API process เดียวและ serialize authenticated
route mutations กับ RevenueCat webhook application ใน process นั้น แต่ mutation ที่เริ่ม
ใน API instance อื่นอาจผ่าน durable-marker check ก่อนเริ่มลบแล้ว commit ภายหลังได้
อีกทั้ง worker ไม่ถือ lock
ตลอด provider call ดังนั้น account deletion ยังไม่ production-safe แม้รัน process เดียว
และห้าม scale/แยก real worker จนกว่าจะมี durable repository barrier/lease หรือ
transactional outbox/claim-and-drain ที่หยุดงานใหม่และ drain ทุก user mutation ก่อน cleanup
ทั้ง Production และ Staging ต้องคง `FIREBASE_AUTH_DELETE_ENABLED=false` จนกว่าจะผ่าน
gate นี้และ physical-device/slow-network cleanup tests; การมี service-account secret
อย่างเดียวไม่ถือว่าพร้อมเปิด

คำเตือนแยกจาก Staging: `render.yaml` ใน repository ปัจจุบันเลือก
`SOCIAL_PUBLISHER=postpeer` สำหรับ Production ทั้งที่ broader connected-account E2E
และ Production verification ยังไม่ผ่าน.
Repository ไม่ยืนยันค่าที่ deploy จริง และงาน safety gate นี้ไม่ได้แก้ Production
Blueprint; ต้องตัดสินใจนโยบาย fail-closed และยืนยัน Dashboard ก่อนเปิดให้ผู้ใช้จริง

บันทึกเดิมระบุว่า Render Staging ใช้
`FIREBASE_PROJECT_ID=project-798caf7e-85b8-45e3-af7` ส่วน Android API key จำกัดไว้เฉพาะ package
`com.postdee.postdee_mobile.staging` และ Debug SHA-1 ของเครื่องทดสอบ
ต้องยืนยันชื่อ project ปัจจุบันใน Dashboard ก่อนทดสอบ เพราะ Blueprint เก็บค่านี้
เป็น `sync: false`

## ขั้นตอนสร้างใหม่หรือกู้คืน Staging

1. ตรวจ `My Workspace`, Billing/Usage และทรัพยากรเดิมก่อน ปัจจุบันมี Staging
   service/database อยู่แล้ว ให้เปิดของเดิมแทนสร้างซ้ำ
2. ตรวจ source SHA ที่จะปล่อยจาก `main` และ Blueprint path `render.staging.yaml`
   โดยรักษา manual deployment ไว้
3. ตรวจชื่อ `postdee-api-staging`/`postdee-postgres-staging`, แผน Starter/Basic,
   disk 1 GB, PostgreSQL 18 และ external DB allowlist ที่ปิดอยู่
4. ตรวจ live environment diff โดยไม่เปิดเผยค่า secret และยืนยัน provider flags
   รวมถึง credentials ชุดทดสอบก่อน sync; ห้ามคัดลอกค่าจาก Production
5. ถ้าจำเป็นต้องสร้างใหม่จริงจึงเลือก **New → Blueprint** และ repository
   `NOI56/PostDeeMobile` ตรวจชื่อและยอดเงินก่อนสร้าง พร้อมใส่ `sync: false`
   keys เอง กรณีอัปเดตของเดิมต้องเพิ่ม key ใหม่ใน Dashboard ด้วยตนเอง
6. หลังได้รับอนุญาตให้ deploy ให้ตรวจ candidate SHA, migration, `/health` และ
   `/ready`; ผล health เดิมไม่รับรอง candidate ใหม่
7. สร้าง mobile build ที่ตั้ง `API_BASE_URL=https://<staging-host>` แล้วทดสอบด้วย
   บัญชีและวิดีโอทดสอบเท่านั้น

Android Staging รองรับเฉพาะ Debug ในตอนนี้:

```powershell
cd apps/mobile
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command run
powershell.exe -ExecutionPolicy Bypass -File .\tool\postdee-staging.ps1 -Command build-apk
```

helper จะตรวจ API, Firebase Auth, local mock auth, Google server client id และ
RevenueCat Test Store ก่อนเรียก Flutter โดยเลือก `staging.local.json` ถ้ามี หรือ
ใช้ `staging.local.example.json` ที่ไม่มี secret เป็นค่าเริ่มต้น สำหรับ `run` และ
`build-apk` ต้องมีไฟล์ ignored `revenuecat.local.json` ซึ่งกำหนด
`ENABLE_REVENUECAT_BILLING=true` และ public SDK key ที่ขึ้นต้น `test_` ผ่าน
`REVENUECAT_API_KEY` หรือ `REVENUECAT_ANDROID_API_KEY` เท่านั้น ถ้ารันจาก Git
worktree helper จะค้นใน worktree ก่อน แล้วค้น `apps/mobile/revenuecat.local.json`
จาก ancestor workspace โดยไม่คัดลอกหรือแสดง key หากไม่พบหรือเป็น Production key
คำสั่งจะหยุดทันที แทนการ fallback ไป direct Google Play ที่ใช้ไม่ได้กับ package
`.staging` แบบ sideload; คำสั่ง `test` ไม่บังคับไฟล์นี้

ห้ามใส่ webhook token, RevenueCat subscriber REST key, Google service account
หรือ backend secret อื่นใน mobile config และห้ามใช้คำสั่ง `flutter build apk`
ตรง ๆ สำหรับ APK Staging ที่จะติดตั้ง เพราะหากลืมส่ง Dart defines แอปจะปิด
Firebase Auth/RevenueCat ตามค่าเริ่มต้นที่ปลอดภัย ห้ามใช้ Staging กับ `--profile`
หรือ `--release` เพราะสอง build type นี้ยังใช้ Firebase Production หากเปลี่ยน
เครื่อง/CI ต้องเพิ่ม Debug SHA-1/SHA-256 ของ keystore ใหม่นั้นใน Firebase Staging
ก่อน Google Sign-In จะทำงาน

`/health` ตรวจเพียงว่า process ของ API ตอบได้ ไม่ได้ตรวจ R2, Firebase, Gemini/ElevenLabs
หรือ RevenueCat จึงต้องผ่าน smoke test ด้านล่างก่อนเรียก Staging ว่าใช้งานฟังก์ชันจริงได้

ก่อนทดสอบ Firebase ต้องสร้าง mobile staging Firebase config ที่ตรงกับ
`FIREBASE_PROJECT_ID` ของ Staging ด้วย หากแอปยังใช้ Firebase project เดิม token จะ
อยู่คนละ project และ backend จะตอบ 401 ห้ามแก้ด้วยการชี้ Staging กลับไป project ผู้ใช้จริง

ถ้าหน้าสรุปก่อนสร้างแสดงทรัพยากร Production หรือยอดเงินที่ไม่คาดไว้ ให้ยกเลิกและ
ตรวจ Blueprint path/ชื่อ service ใหม่ก่อนเสมอ

## Smoke test ก่อนอนุญาตให้ deploy Production

Staging ติดตาม `main` และปิด auto-deploy การ merge หรือ CI ผ่านยังไม่ทำให้
candidate ขึ้น Staging ต้อง manual deploy ชุดที่ตรวจแล้วและยืนยัน SHA จริง
รายการด้านล่างเป็น release gate ก่อนนำ release candidate เดียวกันขึ้น Production

- [x] Firebase Google login, ID token และ API user/quota response ด้วยบัญชี Staging
- [ ] ทดสอบ local publish draft บน release candidate จริง: save/restart/restore,
      update/delete, สลับบัญชี, พื้นที่เต็ม และ publish success/failure โดยยืนยันว่า
      การบันทึกร่างไม่เรียก readiness/upload/create-post, ไม่แตะ R2/provider/queue/quota,
      ไม่มี server `DRAFT`, queue success ลบร่างและ pre-queue failure เก็บร่างไว้ รวมถึงตรวจ policy
      Android/iOS backup ให้ตรงกับ Privacy/Data Safety
- [ ] ยืนยันว่า connection ที่โหลดแล้วเริ่มเลือก 0 ช่องทาง ผู้ใช้ต้องเลือกเองหรือกด
      `เลือกทั้งหมด`; เลือกแล้วจึงเห็นปุ่มสรุป/ตั้งค่าของช่องนั้น ไม่วางทุก field บน
      หน้า main. Review ต้องแสดง TikTok inbox draft, YouTube visibility หลังกรอก
      title/kids/synthetic/certification ครบ, Instagram share-to-feed และ Facebook
      Page Reels publish/page-draft พร้อมชื่อ/id ของบัญชี/channel/page ทุกปลายทาง;
      TikTok direct, identity ที่หาย, ค่าที่ไม่ครบ และ outcome ที่ไม่รู้ต้อง block
- [ ] Apply migration `20260811130000_add_platform_publish_configuration`, deploy API
      ก่อน Mobile และตรวจ readiness `platformSettingsVersion: 1`; ตรวจ Prisma JSON
      settings/targets กับ delivery outcome/provider id โดย public API/queue/log ไม่
      เปิดเผย target/provider ids
- [ ] ทดสอบ immediate/scheduled target snapshot: เปลี่ยนหรือตัด connection หลัง Review,
      ก่อน commit และก่อน worker call ต้อง fail closed; inspect/drain queued legacy-null
      backlog ซึ่งไม่มี snapshot ก่อนเปิด PostPeer
- [ ] ทดสอบ provider delivery จริงแยก `LIVE`, `PRIVATE`, `UNLISTED`, `DRAFT`; TikTok
      inbox และ Facebook Page draft ต้องมี final provider evidence, ใช้โควตา และ UI
      ต้องไม่เรียกว่าเผยแพร่สาธารณะ. ทดสอบ YouTube compliance/visibility และคง TikTok
      direct ปิดไว้จน creator-info/consent/audit ผ่าน
- [ ] ทดสอบ stable `clientRequestId` กับ Prisma/queue จริง: first `201`, lost-response
      replay `200 idempotentReplay: true` ได้ post เดิมและซ่อม job, intent mismatch กับ
      terminal failed replay ตอบ `409`, legacy no-key เป็น attempt ใหม่ และโควตาเพิ่ม
      เพียงครั้งเดียว รวม restart แอป/เซิร์ฟเวอร์และ queue-enqueue `503`
- [ ] หลัง idempotency `409` ยืนยันว่า draft เดิมยังอยู่และปุ่ม Post ถูกปิดตาม draft ID,
      กดซ้ำไม่ upload, ยกเลิกคำเตือนไม่สร้างรายการ และ `เริ่มรายการโพสต์ใหม่` จะสร้าง
      draft/request ID ใหม่เฉพาะหลังยืนยัน โดยไม่ลบร่างเดิม
- [ ] ยืนยันผลลัพธ์ Mobile ตาม status จริงทั้ง `QUEUED`, `PUBLISHING`, `PUBLISHED`,
      `PARTIAL_PUBLISHED`, replay label และ unknown-status ที่ไม่ลบร่าง/ไม่แสดงสำเร็จ
- [ ] จำลอง lost response หลังอัปโหลด แล้วตรวจว่า video/cover object ที่ไม่ได้ถูกอ้างถึง
      ถูก reuse หรือลบตามนโยบายจริง ห้ามนับ post-row idempotency ว่าแก้ R2 orphan แล้ว
- [x] Task 9 preflight: API 914/914, build/Prisma/typecheck, Flutter 759/759 และ
      analyze ผ่าน; fresh APK และ fixture SHA-256 ทั้ง 6 ไฟล์บันทึกใน
      `2026-08-08-ai-edit-correctness-pixel8.md` (removed 2026-12-16; in git history) แล้ว
- [ ] Firebase Email/Password login ด้วยบัญชี Staging
- [ ] อัปโหลดไฟล์ไป bucket Staging และยืนยันว่าไม่มี object ใน bucket Production
      (อัปโหลดจาก Android ผ่านแล้ว แต่การยืนยันขอบเขต bucket และ cleanup ยังไม่ครบ)
- [ ] AI caption และ AI edit ใช้โควตา/ข้อมูลของบัญชีทดสอบ หลังยืนยันว่า
      `GEMINI_API_KEY` และ `ELEVENLABS_API_KEY` ใน Dashboard เป็นชุด Staging
      และ release candidate ล่าสุด deploy แล้ว ให้ทดสอบคลิป 38 MB ซ้ำ พร้อม
      ยืนยันว่า ElevenLabs รับเฉพาะ M4A ชั่วคราว,
      Gemini รับเฉพาะ visual proxy, cleanup สำเร็จ, provider failure ตอบ JSON
      502 โดยไม่หักโควตา และแอปแสดงข้อความลองใหม่ภาษาไทย)
      รอบ `6695e5f1d6050e0656c2bfd591fbbad745d80963` ยืนยัน fail-closed/no-charge
      แล้ว. สร้าง key Staging ใหม่อายุ 30 วัน จำกัดเฉพาะ Speech to Text และ
      deploy ตัวแปรแวดล้อมบน SHA เดิมแล้ว; health คืน HTTP 200 แต่การ rerun เวลา
      21:57 ICT ยังได้ upstream HTTP `401`, ไม่มี output และ PostDee quota คงเดิม
      178/178 นาที. ElevenLabs แสดงใช้ 9,994/10,000 workspace credits เหลือ 6,
      จึงมีแนวโน้มสูงว่า provider quota ไม่พอ แต่ยังไม่ยืนยันสาเหตุย่อยเพราะไม่มี
      upstream response detail. ห้ามเปิดเผย secret; รอรอบ reset หรือเติม quota
      ภายใต้การอนุมัติแยก แล้ว rerun `target-30` เพียงหนึ่งครั้ง
- [x] ยืนยัน `Candidate deploy SHA` ตรงกับ `Deployed Staging SHA` และบันทึก
      `API runtime code SHA`, health status/time, APK SHA-256 และ fixture SHA-256
      จริงใน `2026-08-08-ai-edit-correctness-pixel8.md` (removed 2026-12-16; in git history)
- [ ] รัน Pixel 8 isolated matrix โดยเปิดทีละความสามารถตาม
      `AI_EDIT_THAI_CLIPS.md` (removed 2026-12-16; in git history); ต้องรวม target, subtitle, silence,
      repeat-safe, repeat-unsafe, local colour, colour + target และ combined
      ตอนนี้ `color-local` ผ่าน device/render checks พร้อม full export/no-charge
      แต่หลักฐานตรงว่าไม่มี upload/prepare ยังรอ Render log; `target-30` ถูกบล็อก
      ก่อน render/no-charge โดยสอดคล้องอย่างมากกับ provider quota ที่เหลือ 6
      credits; แถวที่พึ่ง API ยังค้างจน quota กลับมาและ rerun สำเร็จ
- [ ] บันทึก output codec, FPS, file size, audio peak และ A/V sync จากไฟล์จริง
      รายการเหล่านี้ยังเป็นงานทดสอบค้างและยังห้ามระบุว่า renderer แก้ครบแล้ว
- [x] RevenueCat Test Store purchase ให้ entitlement Pro กับ Firebase UID ทดสอบ
      บน Android Emulator (ราคาทดสอบ ไม่มีการเรียกเก็บเงินจริง)
- [x] Deploy backend ที่มี `POST /billing/revenuecat/resync`, ตั้ง
      `REVENUECAT_REST_API_V1_KEY` ใน Render Staging และทดสอบ true Restore/resync
      E2E บน Android Emulator แล้ว
- [ ] RevenueCat renew/cancel/refund และ replay อัปเดต entitlement ถูกต้อง
- [x] เตรียม RevenueCat Play Store app, Starter/Pro products, entitlements,
      default offering, production Android public SDK key และ signed AAB แล้ว
- [ ] สร้าง Play Console app/subscriptions, ตั้ง service credentials, เปิด
      internal testing และทดสอบ Google Play purchase/restore จริง ขั้นตอนเหล่านี้
      ยังติดการยืนยันสิทธิ์ Play Console ด้วยมือถือ Android จริง; Emulator ใช้
      ยืนยันไม่ได้ และ Test Store ไม่ถือเป็นหลักฐานของ flow นี้
- [x] Deploy release candidate `fcccb89642478ea70b2c89ccc507351f108dcb9e` แล้ว
      ยืนยันบน Pixel 8 ขณะ `SOCIAL_PUBLISHER=disabled` ว่า Mobile แสดงข้อความไทยจาก
      authenticated readiness ก่อน watermark/upload และ post units คง `249/250`.
      หลักฐานอยู่ที่ `docs/testing/results/2026-08-10-social-publishing-pixel8.md`
- [ ] ทดสอบ deployed write boundary โดยตรงให้ครบว่า authenticated `POST /posts`,
      `PATCH /posts/:id` และ `POST /posts/:id/publish-now` ตอบ
      `503 SOCIAL_PUBLISHING_UNAVAILABLE` โดยไม่มี post/quota/queue ใหม่ และ
      `DELETE /posts/:id` ยังยกเลิกคิวเดิมได้. รอบ Pixel 8 ข้างต้นหยุดที่ readiness
      จึงยังไม่ได้เรียก route เหล่านี้; automated tests ไม่แทน live evidence
- [ ] ตรวจ R2 หลังทดสอบ client เก่าหรือจำลอง race; หากไฟล์ถูกอัปโหลดก่อน
      authoritative `503` ต้องยืนยันว่า cleanup/lifecycle ลบ object ชั่วคราวนั้น
- [x] ทดสอบ activation guard บน Staging SHA
      `208b4e580ddd2291a7a32e718c2519d785730895`: deploy
      `dep-d9so44on74is7393ga30` แสดง runtime `enabled` / `postpeer` / guard
      `enforced`, ตามด้วย empty-backlog guard-pass, listener และ scheduler ก่อนรับโพสต์
- [ ] ก่อนรอบถัดไปให้ยืนยันว่า connection เป็นบัญชี disposable ของ Staging และ refresh
      สำเร็จ; ห้ามใช้บัญชีผู้ใช้หรือ Production. รอบนี้ไม่ได้พิสูจน์ account isolation
- [ ] ทดสอบ connected-account E2E ให้ครบทุกแพลตฟอร์มและเส้นทางที่โฆษณา
      - [x] YouTube Shorts Private แบบโพสต์ทันทีผ่านหนึ่งครั้งบน Pixel 8:
        กดส่งหนึ่งครั้ง ไม่มี retry, post/platform จบ `PUBLISHED`, มี provider
        URL/id จริง (เก็บแบบ private), ปลายทางระบุวิดีโอเป็น Private และโควตาสด
        เปลี่ยน `249/250` เป็น `248/250`
      - [ ] TikTok inbox draft, YouTube Phase 2 compliance/visibility, Instagram
        Reels, Facebook Page Reels publish/page-draft, scheduling,
        ambiguous-outcome/retry และ exact-account/isolation/disposable proof
- [x] คืน Staging เป็น `SOCIAL_PUBLISHER=disabled` หลังทดสอบ โดย deploy
      `dep-d9socgon74is7393uedg` แสดง runtime `disabled` / publisher `disabled` /
      guard `not-enforced`, ไม่มี guard-pass, listener/health ผ่าน และ Environment
      read-back เป็น `disabled`. Rollback deploy แรก `dep-d9so77h42hec73bejge0`
      ยังเริ่มเป็น `enabled` จึงถูกบันทึกเป็น rollback ที่ไม่สำเร็จและแก้ซ้ำทันที
- [ ] เก็บ authenticated readiness หลัง rollback โดยตรงให้ได้ `503
      SOCIAL_PUBLISHING_UNAVAILABLE` พร้อม `Cache-Control: private, no-store`
- [ ] จำลอง async `202`/ผลไม่แน่นอนเพื่อยืนยันว่ารอ poll แบบ bounded, ไม่สร้าง id
      ปลอม และไม่ retry POST ซ้ำก่อนผู้ทดสอบตรวจปลายทาง
- [ ] ทดสอบ create/reschedule ว่ารับเฉพาะเวลาอนาคตไม่เกิน 14 วันสำหรับ Starter
      หรือ 30 วันสำหรับ Pro และคงคิวเดิมหลังลดแพ็กหรือเปลี่ยนกติกา และทดสอบ
      owner-scoped `publish-now` ว่าย้าย schedule ที่ยัง `QUEUED` เป็น ready โดย
      queue failure คงเวลาเดิม; รวม retry และสถานะล้มเหลวไม่ให้ค้างผิดปกติ
- [ ] ก่อนเปิด account deletion หรือใช้หลาย API instance/separate real worker ให้ลง
      durable repository owner barrier/lease หรือ transactional outbox/claim-and-drain
      ครอบทุก authenticated user mutation, RevenueCat webhook และ worker
      provider call; ต้องหยุด mutation ใหม่, drain งานค้างก่อน cleanup และทดสอบทั้ง
      process เดียว/ข้าม process โดย process-local entry check ไม่ถือว่าผ่าน
- [ ] แทน Privacy Policy/Terms ที่แอประบุว่าเป็นเอกสารฉบับร่างด้วยฉบับตรวจทานและ HTTPS
      URL จริง พร้อมให้ Android Data Safety, iOS App Privacy และ backup disclosure ตรงกับ
      การเก็บ video/cover ของร่างใน Application Support
- [ ] เปิดทดสอบลบบัญชีภายหลังเมื่อ full mutation barrier/drain ข้างต้นผ่าน และมี
      Firebase service account ของ Staging เท่านั้น; ห้ามถือว่ามี secret แล้วพร้อมเปิด

## การล้างข้อมูล

- ลบบัญชีทดสอบและ object ใน R2 Staging หลัง smoke test รวมถึง object จากรอบอัปโหลด
  Android วันที่ 22 กรกฎาคม 2026 ซึ่ง upload session เสร็จสมบูรณ์แล้วและ abort ผ่าน API ไม่ได้
- ห้ามนำ dump หรือข้อมูลผู้ใช้ Production มา seed
- ตรวจ retention/backup และค่าใช้จ่ายของฐาน Basic ปัจจุบัน; วันหมดอายุ Free
  ในบันทึกเก่าไม่ใช่เหตุให้สร้างหรือลบฐานปัจจุบัน
- หากยกเลิก Staging ให้ลบ Blueprint, service, database และ revoke keys ชุดทดสอบ
