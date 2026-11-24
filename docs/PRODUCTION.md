# PostDee Production

บันทึกการเปลี่ยนแปลงบน Production (ใหม่สุดอยู่บน) ทุกขั้นต้องได้รับอนุมัติจากเจ้าของก่อน
แผนการตั้งค่าสำหรับการทดสอบแบบปิดบน Google Play อยู่ที่
`docs/superpowers/plans/2026-11-24-production-for-play-closed-test.md`

## เปิดฐานข้อมูล Production และสร้างไฟล์สำรอง — 24 พฤศจิกายน 2026

- **ที่มา:** แผน Phase A ขั้น 1 เจ้าของอนุมัติ ("Yes, resume it") หลังเลือกเก็บข้อมูลเดิมและย้ายโครงสร้างไปข้างหน้า (การตัดสินใจข้อ 3)
- **ทำแล้ว:** กด Resume Database ของ `postdee-postgres` (`dpg-d8uf2hjtqb8s73b6php0-a`, basic_256mb, 15 GB, PostgreSQL 18, Singapore, Blueprint managed) ใน Render Dashboard ขึ้น "postdee-postgres has been resumed" และสถานะเป็น `available` ราว 09:21 น. / 02:21 UTC
- **ไฟล์สำรอง:** สร้าง logical export ในหน้า Recovery สำเร็จ 24 พ.ย. 2026 09:22 น. (`.dir.tar.gz`) Render เก็บไว้อย่างน้อย 7 วัน ไม่ได้ดาวน์โหลดลงเครื่อง (มีข้อมูลผู้ใช้) นอกจากนี้ Point-in-Time Recovery ย้อนได้ 3 วัน
- **การเข้าถึง:** PostgreSQL Inbound IP Rules ว่าง ("All internet traffic is blocked") จึงต่อได้จาก Render ภายในเท่านั้น ไม่ได้แก้
- **ยังไม่ได้ทำ:** เซิร์ฟเวอร์ `postdee-api` ยังถูกหยุดไว้ (Live deploy ล่าสุด `a43ce6aa`, 22 ก.ค. 2026) ยังไม่ได้ใช้ migration ใหม่ ไม่ได้แก้ environment variable ไม่ได้แก้ `render.yaml`
- **ค่าใช้จ่าย:** ฐานข้อมูลกลับมาคิดเงินตามแพ็กเกจ basic_256mb ตั้งแต่เปิด
