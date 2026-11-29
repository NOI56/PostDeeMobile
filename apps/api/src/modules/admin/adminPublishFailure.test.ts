import { expect, it } from 'vitest';
import { adminPublishFailure } from './adminPublishFailure.js';
it('translates only known safe worker messages and never exposes arbitrary provider credentials', () => {
  expect(adminPublishFailure('Publishing result could not be confirmed. Check the platform before trying again.')).toContain('ก่อนส่งซ้ำ');
  expect(adminPublishFailure('PostPeer token=secret https://signed.example/video?key=secret')).not.toContain('secret');
  expect(adminPublishFailure(null)).toContain('ไม่มีสาเหตุที่ยืนยันได้');
});

it('translates every fixed PostProxy publishing message', async () => {
  const {
    postProxyMediaFailedMessage, postProxyPlatformRejectedMessages, postProxyPostLostMessage, postProxyPostRejectedMessage,
    postProxyYouTubeUploadLimitMessage
  } = await import('../postProxy/postProxyPublishing.js');
  const fallback = adminPublishFailure(null);
  for (const message of [
    ...Object.values(postProxyPlatformRejectedMessages), postProxyPostRejectedMessage, postProxyMediaFailedMessage,
    postProxyPostLostMessage, postProxyYouTubeUploadLimitMessage, 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED'
  ]) {
    expect(adminPublishFailure(message)).not.toBe(fallback);
  }
});

it('translates the direct TikTok daily posting limit message', async () => {
  const { tikTokDailyPostLimitMessage } = await import('../tikTok/tikTokPublishing.js');
  expect(adminPublishFailure(tikTokDailyPostLimitMessage)).not.toBe(adminPublishFailure(null));
});
