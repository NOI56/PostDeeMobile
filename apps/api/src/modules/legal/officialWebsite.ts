import { randomBytes } from 'node:crypto';

import type { Response } from 'express';

export const sendOfficialWebsite = (response: Response) => {
  const nonce = randomBytes(18).toString('base64');
  response.set('Cache-Control', 'public, max-age=300');
  response.set(
    'Content-Security-Policy',
    `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`
  );
  response.type('html').send(`<!doctype html>
<html lang="th">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="description" content="PostDee แอปสำหรับเตรียมคลิปสั้น เขียนแคปชั่น และจัดการโพสต์หลายช่องทาง">
<title>PostDee | จัดการคลิปสั้นและตั้งเวลาโพสต์</title>
<style nonce="${nonce}">
:root { color-scheme: light; --bg: #f6faf7; --ink: #163027; --green: #136344; --line: #d6e6dd; }
* { box-sizing: border-box; }
body { margin: 0; background: var(--bg); color: var(--ink); font: 1rem/1.7 system-ui, "Leelawadee UI", sans-serif; }
a { color: var(--green); text-underline-offset: .2em; }
a:focus-visible { outline: 2px solid currentColor; outline-offset: 4px; }
.wrap { width: min(100% - 2rem, 66rem); margin-inline: auto; }
header { border-bottom: 1px solid var(--line); }
header .wrap { display: flex; flex-wrap: wrap; align-items: center; justify-content: space-between; gap: .4rem 2rem; padding-block: 1rem; }
.brand { color: var(--green); font-size: 1.3rem; }
nav { display: flex; flex-wrap: wrap; gap: .4rem 1.4rem; }
main { padding-block: clamp(2rem, 7vw, 5rem); }
.hero { display: grid; grid-template-columns: 1.4fr 1fr; align-items: center; gap: 2rem; }
h1 { margin: 0; color: var(--green); font-size: clamp(3rem, 11vw, 6rem); line-height: 1; letter-spacing: -.05em; }
h2 { margin-block: 0 .7rem; font-size: clamp(1.3rem, 3vw, 2rem); line-height: 1.4; }
.hero h2 { margin-top: 1.2rem; }
p { margin: 0 0 1rem; }
.workflow { padding: 1.5rem; border-radius: 1rem; background: #103e2e; color: #fff; }
.workflow h2 { font-size: 1.25rem; }
.workflow ol { margin: 0; padding-inline-start: 1.4rem; }
.workflow li + li { margin-top: .65rem; }
.details { margin-top: 2.5rem; padding: 1.5rem; border: 1px solid var(--line); border-radius: 1rem; background: #fff; }
.details p:last-child { margin-bottom: 0; }
footer { border-top: 1px solid var(--line); padding-block: 1.4rem 2rem; overflow-wrap: anywhere; }
footer p { margin-bottom: .4rem; }
@media (max-width: 44rem) { .hero { grid-template-columns: 1fr; gap: 1rem; } }
</style>
</head>
<body>
<header><div class="wrap">
  <strong class="brand">PostDee</strong>
  <nav aria-label="เอกสารและความช่วยเหลือ">
    <a href="/privacy">นโยบายความเป็นส่วนตัว</a>
    <a href="/terms">ข้อกำหนดการใช้บริการ</a>
    <a href="#contact">ติดต่อเรา</a>
  </nav>
</div></header>
<main class="wrap">
  <section class="hero" aria-labelledby="brand-heading">
    <div>
      <h1 id="brand-heading">PostDee</h1>
      <h2>เตรียมคลิปสั้นครั้งเดียว จัดการโพสต์หลายช่องทาง</h2>
      <p>แอปสำหรับครีเอเตอร์ ร้านค้าออนไลน์ และนักรีวิว เลือกคลิป เขียนแคปชั่น เลือกช่องทาง แล้วส่งโพสต์หรือตั้งเวลาได้จากที่เดียว</p>
      <p lang="en">PostDee is a mobile app for creators and online sellers to prepare short videos and schedule posts to their own connected social accounts.</p>
    </div>
    <section class="workflow" aria-labelledby="workflow-heading">
      <h2 id="workflow-heading">วิธีใช้ PostDee</h2>
      <ol>
        <li>เชื่อมบัญชีโซเชียลที่คุณจัดการ</li>
        <li>เลือกคลิป เตรียมแคปชั่น และตรวจตัวอย่าง</li>
        <li>เลือกช่องทางและเวลาที่ต้องการโพสต์ แล้วติดตามผลในแอป</li>
      </ol>
    </section>
  </section>
  <section class="details" aria-labelledby="channels">
    <h2 id="channels">การเชื่อมต่อช่องทาง</h2>
    <p>PostDee ออกแบบสำหรับคลิปสั้นบน TikTok, YouTube Shorts, Instagram Reels และ Facebook Page Reels ผู้ใช้เลือกบัญชีปลายทางและให้สิทธิ์ผ่านหน้าของแต่ละแพลตฟอร์ม</p>
    <p lang="en">To connect TikTok, creators authorize access on TikTok, then choose their video, caption and TikTok account in PostDee before confirming a post.</p>
  </section>
</main>
<footer id="contact"><div class="wrap">
  <p>ติดต่อทีม PostDee ที่ <a href="mailto:postdee.support@gmail.com">postdee.support@gmail.com</a></p>
  <p><a href="/account-deletion">ขอลบบัญชี</a> · <a href="/privacy/en" lang="en">Privacy Policy in English</a> · <a href="/terms/en" lang="en">Terms of Service in English</a></p>
</div></footer>
</body>
</html>
`);
};
