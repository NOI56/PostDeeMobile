import { describe, expect, it, vi } from 'vitest';

import { createPostPeerPublisher } from '../../workers/postPeerPublisher.js';
import { validateRealClipCaptionRequest } from '../captions/captionService.js';
import { postProxyPlatformByPlatform } from '../postProxy/postProxyPostMapping.js';
import { readPlatformCaptionIssue } from '../posts/platformCaptionValidation.js';
import {
  arePlatformSettingsEqual,
  createDefaultPlatformSettings,
  normalizePersistedPlatformSettings,
  readPlatformSettings
} from '../posts/platformSettings.js';
import { isValidPlatform, type Platform } from '../posts/postStore.js';
import { PlatformNotAvailableError } from '../posts/threadsPlatform.js';
import { isSocialConnectionPlatform } from '../socialConnections/socialConnectionStore.js';
import {
  automaticPlatforms,
  isAutomaticPlatform,
  isLegacyReminderPlatform,
  isReminderAccountKindFor,
  isReminderPlatform,
  readBrandPlatform,
  reminderKindByPlatform,
  reminderPlatforms
} from './reminderChannels.js';

// Reminder platforms (2026-12-18): an Instagram personal account, a Facebook
// profile and a Facebook group are their own platforms, beside the automatic
// Instagram and Facebook Page. Nothing sends them to a provider.
describe('reminder platforms', () => {
  it('are three platforms of their own, each with one account kind and a brand', () => {
    expect(reminderPlatforms).toEqual(['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
    expect(automaticPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS']);
    expect(reminderKindByPlatform).toEqual({ INSTAGRAM_PERSONAL: 'PERSONAL', FACEBOOK_PROFILE: 'PROFILE', FACEBOOK_GROUP: 'GROUP' });
    expect(reminderPlatforms.map(readBrandPlatform)).toEqual(['INSTAGRAM_REELS', 'FACEBOOK_REELS', 'FACEBOOK_REELS']);
    expect(automaticPlatforms.map(readBrandPlatform)).toEqual([...automaticPlatforms]);
    for (const platform of reminderPlatforms) {
      expect([isValidPlatform(platform), isSocialConnectionPlatform(platform), isReminderPlatform(platform)])
        .toEqual([true, true, true]);
      expect(isAutomaticPlatform(platform)).toBe(false);
    }
    expect(['INSTAGRAM_REELS', 'FACEBOOK_REELS'].every(isLegacyReminderPlatform)).toBe(true);
    expect(isLegacyReminderPlatform('INSTAGRAM_PERSONAL')).toBe(false);
    expect(isReminderAccountKindFor('FACEBOOK_GROUP', 'GROUP')).toBe(true);
    expect(isReminderAccountKindFor('FACEBOOK_GROUP', 'PROFILE')).toBe(false);
    expect(isReminderAccountKindFor('INSTAGRAM_PERSONAL', 'PERSONAL')).toBe(true);
  });

  it('are never sent through PostPeer or PostProxy', async () => {
    for (const platform of reminderPlatforms) {
      expect(postProxyPlatformByPlatform[platform]).toBeUndefined();
      const fetchImpl = vi.fn();
      const publisher = createPostPeerPublisher({ apiKey: 'key', baseUrl: 'https://api.postpeer.test', fetchImpl });
      const failure = await publisher.publish({
        userId: 'owner', postId: 'post', platform, caption: 'Hi', platformSettings: { [platform]: {} }
      }).catch((error: unknown) => error);
      expect(failure).toBeInstanceOf(PlatformNotAvailableError);
      expect(fetchImpl).not.toHaveBeenCalled();
    }
  });

  it('take a caption (and the first comment and note) but no automatic posting settings', () => {
    const platforms: Platform[] = [...reminderPlatforms];
    expect(createDefaultPlatformSettings(platforms)).toEqual({ INSTAGRAM_PERSONAL: {}, FACEBOOK_PROFILE: {}, FACEBOOK_GROUP: {} });
    expect(readPlatformSettings({ INSTAGRAM_PERSONAL: {}, FACEBOOK_PROFILE: { caption: ' Mine ' }, FACEBOOK_GROUP: {} }, platforms))
      .toEqual({ ok: true, value: { INSTAGRAM_PERSONAL: {}, FACEBOOK_PROFILE: { caption: 'Mine' }, FACEBOOK_GROUP: {} } });
    for (const refused of [{ shareToFeed: true }, { publishMode: 'PUBLISH' }, { caption: 1 }, { isAiGenerated: true }]) {
      expect(readPlatformSettings({ FACEBOOK_GROUP: refused }, ['FACEBOOK_GROUP']).ok).toBe(false);
    }
    expect(normalizePersistedPlatformSettings(null, ['INSTAGRAM_PERSONAL'])).toEqual({ INSTAGRAM_PERSONAL: {} });
    expect(arePlatformSettingsEqual({ FACEBOOK_GROUP: {} }, undefined, ['FACEBOOK_GROUP'])).toBe(true);
    expect(arePlatformSettingsEqual({ FACEBOOK_GROUP: { caption: 'a' } }, { FACEBOOK_GROUP: {} }, ['FACEBOOK_GROUP'])).toBe(false);
  });

  it('keep their brand caption limits', () => {
    expect(readPlatformCaptionIssue('x'.repeat(2201), ['INSTAGRAM_PERSONAL'])).toMatchObject({
      platform: 'INSTAGRAM_PERSONAL', reason: 'INSTAGRAM_CAPTION_TOO_LONG', maxLength: 2200
    });
    expect(readPlatformCaptionIssue('x'.repeat(2201), ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'])).toBeUndefined();
    expect(readPlatformCaptionIssue('x'.repeat(63207), ['FACEBOOK_GROUP'])).toMatchObject({
      platform: 'FACEBOOK_GROUP', reason: 'FACEBOOK_CAPTION_TOO_LONG'
    });
  });

  it('are never AI caption platforms (the app asks per brand)', () => {
    for (const platform of reminderPlatforms) {
      expect(validateRealClipCaptionRequest({ videoS3Key: 'uploads/owner/clip/video.mp4', platforms: [platform] }))
        .toMatchObject({ ok: false });
    }
  });
});
