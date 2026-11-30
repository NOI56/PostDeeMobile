// Only translate known, fixed public worker messages. Never return raw provider payloads.
const known: Record<string, string> = {
  'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.': 'TikTok ไม่รับอัตราเฟรมของคลิป ให้ส่งออกไฟล์ใหม่ก่อนลองอีกครั้ง',
  'Publishing result could not be confirmed. Check the platform before trying again.': 'ยังยืนยันผลไม่ได้ ตรวจคลิปบนช่องทางก่อนส่งซ้ำ',
  'TikTok publishing options changed. Review the account and publishing settings before trying again.': 'การตั้งค่า TikTok เปลี่ยน ให้ตรวจบัญชีและการตั้งค่าโพสต์อีกครั้ง',
  'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.': 'ตรวจสิทธิ์ TikTok ไม่สำเร็จ ยังไม่ได้ส่งคลิป ให้ตรวจการเชื่อมต่อและการตั้งค่า',
  'Publishing to this platform failed. Please try again later.': 'ช่องทางส่งไม่สำเร็จ ตรวจสถานะช่องทางและผลเดิมก่อนลองใหม่',
  // PostProxy publishing (SOCIAL_PUBLISHER=postproxy).
  'TikTok did not accept this post. Check the TikTok account and the video before trying again.': 'TikTok ไม่รับโพสต์ ตรวจบัญชี TikTok และคลิปก่อนลองใหม่',
  'YouTube did not accept this post. Check the YouTube channel and the video before trying again.': 'YouTube ไม่รับโพสต์ ตรวจช่อง YouTube และคลิปก่อนลองใหม่',
  'Instagram did not accept this post. Check the Instagram account and the video before trying again.': 'Instagram ไม่รับโพสต์ ตรวจบัญชี Instagram และคลิปก่อนลองใหม่',
  'Facebook did not accept this post. Check the Facebook Page and the video before trying again.': 'Facebook ไม่รับโพสต์ ตรวจเพจ Facebook และคลิปก่อนลองใหม่',
  'Threads did not accept this post. Check the Threads account, the topic and the video before trying again.': 'Threads ไม่รับโพสต์ ตรวจบัญชี Threads หัวข้อ และคลิปก่อนลองใหม่',
  // Threads outside PostProxy publishing.
  'Threads is not available yet': 'Threads ยังใช้ไม่ได้กับระบบส่งโพสต์ตอนนี้ ยังไม่ได้ส่ง',
  'This post could not be prepared for publishing. Check the video and the post settings before trying again.': 'ผู้ให้บริการส่งโพสต์ไม่รับคำขอ ยังไม่ได้ส่ง ตรวจคลิปและการตั้งค่าโพสต์',
  'The video could not be processed for publishing. Export the video again before trying again.': 'เตรียมคลิปสำหรับส่งไม่สำเร็จ ให้ส่งออกไฟล์ใหม่ก่อนลองอีกครั้ง',
  'This post was not sent. Post it again.': 'ผู้ให้บริการส่งโพสต์ไม่มีโพสต์นี้แล้ว ยังไม่ได้ส่ง คืนเครดิตแล้ว',
  'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.': 'YouTube เต็มลิมิตการอัปโหลด ยังไม่ได้โพสต์ ไม่ใช่ปัญหาที่คลิป คืนเครดิตแล้ว ให้ลูกค้าลองใหม่ภายหลัง',
  SOCIAL_ACCOUNT_RECONNECT_REQUIRED: 'บัญชีนี้ต้องเชื่อมต่อใหม่ ยังไม่ได้ส่ง'
};
export const adminPublishFailure = (message: string | null) => message && known[message] || 'ไม่มีสาเหตุที่ยืนยันได้จากข้อมูลที่บันทึก ตรวจผลในแอปและช่องทางก่อนส่งซ้ำ';
