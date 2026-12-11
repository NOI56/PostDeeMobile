# CLAUDE.md

Claude Code อ่านไฟล์นี้อัตโนมัติทุกครั้งที่เริ่มงาน ใช้เป็น "ความจำหลัก" ของโปรเจค

## คู่มือการทำงาน (สำคัญ)

แนวทางการทำงาน รายละเอียด stack การ verify และกฎการแก้ไฟล์ทั้งหมด อยู่ใน **[AGENTS.md](AGENTS.md)** — อ่านและทำตามไฟล์นั้นเป็นหลัก

@AGENTS.md

## กติกาเริ่มจาก main ล่าสุด (Codex และ Claude Code)

- ทุกงานต้องเริ่มจาก `main` / `origin/main` ที่ตรวจล่าสุดด้วย `git fetch origin main` ตรวจ branch/worktree และเก็บงานค้างไว้ก่อนแก้ หากใช้ branch งานเดิม ต้องนำ main ล่าสุดเข้ามาก่อนทำต่อและก่อน build
- รักษางานที่อีกฝ่ายทำไว้ ห้ามใช้ branch เก่าหรือไฟล์รุ่นเก่าทับระบบที่มีบน main แล้ว รวมเฉพาะการแก้ที่ต้องการและตรวจว่าความสามารถเดิมยังอยู่
- งานที่อยู่คนละ branch/worktree ไม่ถูกรวมอัตโนมัติ ก่อนสร้าง APK ต้องรวมงานที่ต้องส่งมอบให้ครบ และบันทึก source commit กับ APK SHA-256 เพื่อยืนยันโค้ดจริง
- Pixel_8 และอุปกรณ์ร่วมต้องมีผู้ติดตั้ง/ควบคุมครั้งละงานเดียว ตกลงส่งต่อก่อนใช้เครื่อง หากเจ้าของสั่งรอให้รอ ห้ามติดตั้งทับงานอีกฝ่าย และต้องรักษาล็อกอินกับฉบับร่าง

ใช้กฎร่วมฉบับเต็มในหัวข้อ **Shared main-first rule for Codex and Claude Code** ของ [AGENTS.md](AGENTS.md) ทุกครั้ง รวมถึงเมื่ออยู่ใน worktree เก่า

## สิทธิ์ merge / push / deploy Staging ที่เจ้าของให้ไว้ล่วงหน้า

เจ้าของอนุญาตไว้เมื่อ 2026-11-12: เมื่อการตรวจของงานผ่านครบแล้ว push branch งาน, merge PR ของงานเข้า `main` (หลัง CI เขียวทุกตัว และคง `[skip render]`; งานที่แก้แต่เอกสารไม่มี CI รันตั้งแต่ 2026-11-13 ตาม path filter ใน `.github/workflows/ci.yml`; CI ไม่รันซ้ำตอน merge เข้า `main` จึงใช้ผล CI ของ PR เป็นหลักฐาน โดย `main` ต้องไม่มีอะไรที่ PR ยังไม่มีนอกจากเอกสาร และ PR ที่แก้แต่ `apps/api/` กับเอกสารจะข้าม job "Flutter Mobile" โดยตั้งใจ; ตั้งแต่ 2026-11-27 ถ้า PR เคยมี CI เขียวครบแล้วและ `main` ขยับ ให้รวม `main` เข้า branch ทดสอบในเครื่อง merge แล้วรัน `ci.yml` บน `main` หนึ่งรอบ ตามกฎเต็มใน `AGENTS.md`; ตั้งแต่ 2026-11-30 ถ้า GitHub Actions เริ่มงานไม่ได้เลยเพราะนาทีหรือค่าบริการของบัญชีติด (รอบ CI จบ `startup_failure` โดยไม่มี job และ PR ไม่ได้แก้ `.github/`) merge PR ของงานได้เลยจากผลตรวจในเครื่องที่รันครบทุกขั้นของ `ci.yml` บน head commit นั้นและผ่านหมด โพสต์หลักฐานไว้ใน PR แล้วรัน `ci.yml` บน `main` หนึ่งรอบเมื่อ Actions กลับมาทำงาน ตามกฎเต็มใน `AGENTS.md`) และ deploy commit นั้นขึ้น Staging รวมถึงอัปโหลดเว็บ Staging (`staging.postdee.link`) จาก commit นั้นตาม `postdee-web-deploy` (เจ้าของอนุญาตเพิ่มเมื่อ 2026-11-30 เฉพาะการอัปโหลด ไม่รวมการแก้ Firebase, R2, DNS หรือ Cloudflare) ได้เลยโดยไม่ต้องถามก่อน แล้วรายงานผลหลังทำ ส่วน Production, การอัปโหลดขึ้น store, การแก้ environment variable, การโพสต์ด้วยบัญชีจริง และคำสั่งที่ลบหรือเขียนทับประวัติ ยังต้องถามก่อนทุกครั้ง กฎเต็มอยู่ในหัวข้อ **Standing Delivery Authorization** ของ [AGENTS.md](AGENTS.md)

ตรวจโค้ดตัวเองก่อน merge (เจ้าของสั่งเมื่อ 2026-12-11): PR ของ Claude Code ที่แก้มากกว่าเอกสาร ต้องรัน `/code-review medium` กับ branch งานหลังทำเสร็จและก่อน push รอบที่จะใช้ CI ตัดสินการ merge แก้ข้อ Important ให้ครบ (หรือเขียนใน PR ว่าทำไมข้อนั้นผิด) แล้วบันทึกผลไว้ใน PR ห้ามใช้ระดับ `max`/`ultra` หรือบริการ Code Review แบบเสียเงินโดยไม่ถามเจ้าของ ขั้นตอนเต็มอยู่ใน `postdee-pr-delivery`

## เอกสารอ้างอิงหลัก

- [README.md](README.md) — ภาพรวมโปรเจคและวิธีเริ่มต้น
- [ARCHITECTURE.md](ARCHITECTURE.md) — โครงสร้างสถาปัตยกรรม
- [API.md](API.md) — สัญญา API (API contract)
- [ROADMAP.md](ROADMAP.md) — แผนงานและทิศทางผลิตภัณฑ์
- [FIREBASE_SETUP.md](FIREBASE_SETUP.md) — การตั้งค่า Firebase
- [apps/mobile/README.md](apps/mobile/README.md) — บันทึกงานฝั่งแอปมือถือตามวันที่ (ฟีเจอร์ ผลทดสอบ และ APK ที่ build)
- [docs/STAGING.md](docs/STAGING.md) — บันทึกการ deploy API ขึ้น Staging และการติดตั้ง APK Staging ตามวันที่
- [docs/GO_LIVE.md](docs/GO_LIVE.md) — เช็กลิสต์เปิดใช้ provider จริงแต่ละตัวก่อน Production
- [LAUNCH_CHECKLIST.md](LAUNCH_CHECKLIST.md) — เช็กลิสต์ก่อนเปิดใช้งานจริง / ทดสอบกับผู้ใช้จริง
- [docs/RENDER_ENVIRONMENT_KEYS.md](docs/RENDER_ENVIRONMENT_KEYS.md) — รายการ environment variable บน Render ของ Production และ Staging (ห้ามใส่ค่าลับจริง)
- [docs/ADMIN_CONSOLE.md](docs/ADMIN_CONSOLE.md) — หน้าแอดมิน `/admin` วิธีใช้และวิธีเปิดใช้
- [docs/STORE_LINK_BROWSER_CHECKS.md](docs/STORE_LINK_BROWSER_CHECKS.md) — ชุดตรวจหน้า Store link ด้วยเบราว์เซอร์จริง (Playwright + axe-core) วิธีรันและปัญหาที่รู้แล้ว
- [docs/DEVICE_BENCHMARK.md](docs/DEVICE_BENCHMARK.md) — วัดเวลางานวิดีโอบนมือถือจริงหลายรุ่นผ่าน Firebase Test Lab (ไม่ต้องมีเครื่อง) วิธีรันและผลที่วัดได้
- [docs/LEGAL_REVIEW_QUESTIONS.md](docs/LEGAL_REVIEW_QUESTIONS.md) — รายการคำถามสำหรับทนายก่อนเผยแพร่ข้อกำหนดการใช้บริการและนโยบายความเป็นส่วนตัว (เอกสารภายใน ไม่เผยแพร่)
- [docs/history/](docs/history/) — บันทึกการส่งมอบย้อนหลังที่ย้ายออกจาก README, ROADMAP, ARCHITECTURE และ API (`README-history.md`, `ROADMAP-history.md`, `ARCHITECTURE-history.md`, `API-history.md`) เป็นประวัติ ไม่ใช่สถานะปัจจุบัน; บันทึกใหม่ให้เพิ่มที่ไฟล์ประวัติของเอกสารนั้น ส่วนไฟล์หลักให้แก้ส่วนอ้างอิงให้ตรงปัจจุบัน

> เมื่อแก้แผนผลิตภัณฑ์ กฎ package, API contract หรือทิศทางสถาปัตยกรรม ให้ sync เอกสารด้านบนให้ตรงกันด้วย

## ทิศทางผลิตภัณฑ์: ใช้ได้หลายประเทศ

PostDee ตั้งใจให้ใช้ได้หลายประเทศ โดยไทยเป็นตลาดแรก แอปรองรับไทย/อังกฤษ/เวียดนาม/Filipino (Tagalog)/ญี่ปุ่น/สเปน (ละตินอเมริกา, `es`)/โปรตุเกส (บราซิล, `pt`) และจำภาษาที่เลือก (`fil` ใช้ร่วมกับ `tl`) ข้อความใหม่ต้องมีครบทั้งเจ็ดภาษา (เทสต์ `apps/mobile/test/japanese_ui_copy_test.dart` บังคับภาษาญี่ปุ่น และ `apps/mobile/test/spanish_portuguese_ui_copy_test.dart` บังคับภาษาสเปนและโปรตุเกส) ภาษาญี่ปุ่นเลือกได้ทั้งแอป Staging และ Production ตั้งแต่ 3 ธ.ค. 2026 และญี่ปุ่นเป็นประเทศที่เปิดแล้ว (เบอร์ +81 ราคาใน Play และหน้าประกาศผู้ขาย `/tokushoho`) ภาษาสเปนและโปรตุเกสแปลเมื่อ 3 ธ.ค. 2026 (เดิมเลือกได้เฉพาะแอปและเว็บ Staging) และเลือกได้ทุกรุ่นและทุกเว็บตั้งแต่ 9 ธ.ค. 2026 เมื่อเจ้าของเปิด 13 ประเทศละตินอเมริกา (เม็กซิโก โคลอมเบีย ชิลี สาธารณรัฐโดมินิกัน ปานามา กัวเตมาลา ฮอนดูรัส เอลซัลวาดอร์ โบลิเวีย ปารากวัย เอกวาดอร์ นิการากัว บราซิล) รวมยืนยันเบอร์ได้ 36 ประเทศ และตั้งแต่ 10 ธ.ค. 2026 ขายแพ็กเกจใน Play เพิ่มอีก 14 ประเทศเกาะ (ฟิจิ ตองกา ซามัว มัลดีฟส์ ตรินิแดดและโตเบโก เบอร์มิวดา หมู่เกาะเคย์แมน เซนต์คิตส์และเนวิส โดมินิกา หมู่เกาะเติกส์และหมู่เกาะเคคอส แอนติกาและบาร์บูดา เซนต์ลูเซีย หมู่เกาะบริติชเวอร์จิน เกรเนดา) แต่ไม่ส่ง SMS ยืนยันเบอร์และไม่มีเครดิตฟรีที่นั่นเพราะเสี่ยง SMS ปลอม (`phoneSaleOnlyCountryPrefixes`) ประเทศที่ขายได้จึงกว้างกว่าประเทศที่ส่ง SMS ได้ แต่รายชื่อเบอร์ในแอปต้องตรงกับรายชื่อ SMS ใน Firebase เสมอ คำแปลสองภาษานี้ทำด้วย AI ยังไม่มีเจ้าของภาษาตรวจ ราคานอกไทย: แพ็กเกจ = ราคาไทย + 50 บาท ชุดบัญชีเพิ่ม = ราคาไทย + 20 บาท แล้วให้ร้านค้าแปลงเป็นเงินแต่ละประเทศ งานใหม่ต้องไม่ผูกกับไทยอย่างเดียว เช่น ราคาบาทตายตัว เบอร์ `+66` อย่างเดียว เวลา Bangkok หรือข้อความภาษาไทยอย่างเดียว กฎเต็มอยู่ในหัวข้อ "Multi-Country Direction" ของ [AGENTS.md](AGENTS.md)

## Language

- **Chat with the user in Thai** — all conversation, explanations, and summaries should be in Thai.
- **Write code, comments, docs, and commit messages in English.**
- Keep explanations simple and clear — the user may not have a coding background.
- The owner does not read code (2026-11-30): choose technical mechanisms yourself and ask only yes/no questions about outcomes, cost, risk, or timing. Full rule: `AGENTS.md`, "Language and Explanations".

## คำสั่งที่ใช้บ่อย

### Backend (`apps/api`)

```powershell
cd apps/api
npm.cmd run lint     # ESLint (promise and bug rules)
npm.cmd run test     # รันเทสต์
npm.cmd run build    # build TypeScript
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npm.cmd run prisma:validate
```

### Mobile (`apps/mobile`)

```powershell
cd apps/mobile
<root>\.tools\flutter\bin\flutter.bat pub get
<root>\.tools\flutter\bin\flutter.bat analyze
<root>\.tools\flutter\bin\flutter.bat test
```

> หมายเหตุ: ใช้ Flutter SDK ของ workspace ที่ `.tools/flutter/bin/flutter.bat` ใน root checkout (Flutter 3.44.1 / Dart 3.12.1 ตรงกับที่ CI ใช้) แทน `<root>` ด้วย path ของ root checkout — ไฟล์นี้อยู่ใน `.gitignore` จึงไม่มีใน worktree หา root ได้ด้วย `git rev-parse --path-format=absolute --git-common-dir` ส่วน `flutter` ใน PATH อาจเป็นคนละเวอร์ชัน — อย่าอ้างว่า `flutter analyze`/`flutter test` ผ่าน ถ้ายังไม่ได้รันจริง

## สภาพแวดล้อม

- OS: Windows — ใช้ PowerShell เป็น shell หลัก (`npm.cmd`, `npx.cmd`)
- เริ่มต้นค้นหาไฟล์/ข้อความด้วย `rg` (ripgrep) ก่อนเสมอ
