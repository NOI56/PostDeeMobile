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

เจ้าของอนุญาตไว้เมื่อ 2026-11-12: เมื่อการตรวจของงานผ่านครบแล้ว push branch งาน, merge PR ของงานเข้า `main` (หลัง CI เขียวทุกตัว และคง `[skip render]`) และ deploy commit นั้นขึ้น Staging ได้เลยโดยไม่ต้องถามก่อน แล้วรายงานผลหลังทำ ส่วน Production, การอัปโหลดขึ้น store, การแก้ environment variable, การโพสต์ด้วยบัญชีจริง และคำสั่งที่ลบหรือเขียนทับประวัติ ยังต้องถามก่อนทุกครั้ง กฎเต็มอยู่ในหัวข้อ **Standing Delivery Authorization** ของ [AGENTS.md](AGENTS.md)

## เอกสารอ้างอิงหลัก

- [README.md](README.md) — ภาพรวมโปรเจคและวิธีเริ่มต้น
- [ARCHITECTURE.md](ARCHITECTURE.md) — โครงสร้างสถาปัตยกรรม
- [API.md](API.md) — สัญญา API (API contract)
- [ROADMAP.md](ROADMAP.md) — แผนงานและทิศทางผลิตภัณฑ์
- [FIREBASE_SETUP.md](FIREBASE_SETUP.md) — การตั้งค่า Firebase
- [docs/history/README-history.md](docs/history/README-history.md) — บันทึกการส่งมอบย้อนหลังที่ย้ายออกจาก README (เป็นประวัติ ไม่ใช่สถานะปัจจุบัน; บันทึกใหม่ให้เพิ่มที่ไฟล์นี้)

> เมื่อแก้แผนผลิตภัณฑ์ กฎ package, API contract หรือทิศทางสถาปัตยกรรม ให้ sync เอกสารด้านบนให้ตรงกันด้วย

## ทิศทางผลิตภัณฑ์: ใช้ได้หลายประเทศ

PostDee ตั้งใจให้ใช้ได้หลายประเทศ โดยไทยเป็นตลาดแรก แอปรองรับไทย/อังกฤษและจำภาษาที่เลือก งานใหม่ต้องไม่ผูกกับไทยอย่างเดียว เช่น ราคาบาทตายตัว เบอร์ `+66` อย่างเดียว เวลา Bangkok หรือข้อความภาษาไทยอย่างเดียว กฎเต็มอยู่ในหัวข้อ "Multi-Country Direction" ของ [AGENTS.md](AGENTS.md)

## Language

- **Chat with the user in Thai** — all conversation, explanations, and summaries should be in Thai.
- **Write code, comments, docs, and commit messages in English.**
- Keep explanations simple and clear — the user may not have a coding background.

## คำสั่งที่ใช้บ่อย

### Backend (`apps/api`)

```powershell
cd apps/api
npm.cmd run test     # รันเทสต์
npm.cmd run build    # build TypeScript
$env:DATABASE_URL='postgresql://postdee:postdee_password@localhost:5432/postdee?schema=public'; npm.cmd run prisma:validate
```

### Mobile (`apps/mobile`)

```powershell
cd apps/mobile
flutter pub get
flutter analyze
flutter test
```

> หมายเหตุ: Flutter อาจยังไม่อยู่ใน PATH — อย่าอ้างว่า `flutter analyze`/`flutter test` ผ่าน ถ้ายังไม่ได้รันจริง

## สภาพแวดล้อม

- OS: Windows — ใช้ PowerShell เป็น shell หลัก (`npm.cmd`, `npx.cmd`)
- เริ่มต้นค้นหาไฟล์/ข้อความด้วย `rg` (ripgrep) ก่อนเสมอ
