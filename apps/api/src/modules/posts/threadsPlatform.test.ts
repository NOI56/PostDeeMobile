import { describe, expect, it, vi } from 'vitest';

import { readRealClipPlatformCaptions, validateRealClipCaptionRequest } from '../captions/captionService.js';
import { parseChannelPresetInput } from '../channelPresets/channelPresetValidation.js';
import { buildPostProxyPlatformParameters, postProxyPlatformByPlatform } from '../postProxy/postProxyPostMapping.js';
import { createPostPeerPublisher } from '../../workers/postPeerPublisher.js';
import { readPublicPublishFailureMessage } from '../../workers/publishWorker.js';
import { readRequestedDeliveryOutcome } from '../../workers/platformDeliveryOutcome.js';
import { readPlatformCaptionIssue } from './platformCaptionValidation.js';
import { platformDailyPostLimits } from './platformDailyPostLimits.js';
import {
  arePlatformSettingsEqual,
  createDefaultPlatformSettings,
  normalizePersistedPlatformSettings,
  readPlatformSettings
} from './platformSettings.js';
import {
  PlatformNotAvailableError,
  findUnavailablePlatform,
  isValidThreadsTopicTag,
  normalizeThreadsTopicTag,
  threadsCaptionMaxLength,
  threadsMaxVideoDurationSeconds
} from './threadsPlatform.js';

describe('Threads platform rules', () => {
  it('has PostProxy limits: 500 characters, 5 minutes, 15 posts a day', () => {
    expect(threadsCaptionMaxLength).toBe(500);
    expect(threadsMaxVideoDurationSeconds).toBe(300);
    expect(platformDailyPostLimits.THREADS).toBe(15);
    expect(postProxyPlatformByPlatform.THREADS).toBe('threads');
  });

  it('is available only with the PostProxy publisher', () => {
    expect(findUnavailablePlatform(['TIKTOK', 'THREADS'], false)).toBe('THREADS');
    expect(findUnavailablePlatform(['TIKTOK', 'THREADS'], true)).toBeUndefined();
    expect(findUnavailablePlatform(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'], false)).toBeUndefined();
  });

  it.each([
    ['#ThaiFood', 'ThaiFood', true],
    ['  # Thai Food ', 'Thai Food', true],
    // Every leading '#' goes, so '##topic' from any app build is accepted
    // and the app and API agree on what a topic is.
    ['##twice', 'twice', true],
    ['### Triple ', 'Triple', true],
    ['# #spaced', 'spaced', true],
    ['in#side', 'in#side', true],
    ['##', '', false],
    ['x'.repeat(50), 'x'.repeat(50), true],
    ['x'.repeat(51), 'x'.repeat(51), false],
    ['a.b', 'a.b', false],
    ['R&D', 'R&D', false],
    ['#', '', false],
    ['   ', '', false]
  ])('normalizes %j to %j (valid: %s)', (raw, normalized, valid) => {
    expect(normalizeThreadsTopicTag(raw)).toBe(normalized);
    expect(isValidThreadsTopicTag(normalizeThreadsTopicTag(raw))).toBe(valid);
  });

  it('reads Threads settings: an optional topic and caption, nothing else', () => {
    expect(readPlatformSettings({ THREADS: {} }, ['THREADS'])).toEqual({ ok: true, value: { THREADS: {} } });
    expect(readPlatformSettings({ THREADS: { topicTag: ' #Food ', caption: ' Hi ' } }, ['THREADS']))
      .toEqual({ ok: true, value: { THREADS: { topicTag: 'Food', caption: 'Hi' } } });
    expect(readPlatformSettings({ THREADS: { topicTag: null } }, ['THREADS'])).toEqual({ ok: true, value: { THREADS: {} } });
    for (const invalid of [{ topicTag: 1 }, { topicTag: 'a', extra: true }, { caption: ' ' }, null, 'THREADS']) {
      expect(readPlatformSettings({ THREADS: invalid }, ['THREADS'])).toEqual({ ok: false });
    }
    expect(createDefaultPlatformSettings(['THREADS'])).toEqual({ THREADS: {} });
    expect(normalizePersistedPlatformSettings(undefined, ['THREADS'])).toEqual({ THREADS: {} });
    expect(arePlatformSettingsEqual({ THREADS: { topicTag: 'a' } }, { THREADS: { topicTag: 'a' } }, ['THREADS'])).toBe(true);
    expect(arePlatformSettingsEqual({ THREADS: { topicTag: 'a' } }, { THREADS: {} }, ['THREADS'])).toBe(false);
    expect(readRequestedDeliveryOutcome({ platform: 'THREADS', platformSettings: { THREADS: {} } })).toBe('LIVE');
  });

  it('caps Threads captions at 500 UTF-16 units and leaves the other caps alone', () => {
    expect(readPlatformCaptionIssue('a'.repeat(500), ['THREADS'])).toBeUndefined();
    expect(readPlatformCaptionIssue('a'.repeat(501), ['THREADS'])).toMatchObject({
      platform: 'THREADS', reason: 'THREADS_CAPTION_TOO_LONG', maxLength: 500, unit: 'utf16_units'
    });
    expect(readPlatformCaptionIssue('a'.repeat(501), ['INSTAGRAM_REELS', 'FACEBOOK_REELS', 'TIKTOK'])).toBeUndefined();
  });

  it('maps a Threads row to platforms.threads with only the topic', () => {
    expect(buildPostProxyPlatformParameters({ platform: 'THREADS', caption: 'Hi', settings: { THREADS: { topicTag: 'Food' } },
      coverUrl: 'https://r2.example/cover.jpg', coverFrameTimeMs: 1200 })).toEqual({ topic_tag: 'Food' });
    expect(buildPostProxyPlatformParameters({ platform: 'THREADS', caption: 'Hi', settings: { THREADS: {} } })).toEqual({});
    expect(() => buildPostProxyPlatformParameters({ platform: 'THREADS', caption: 'Hi', settings: { THREADS: { topicTag: 'a.b' } } }))
      .toThrow('The Threads topic is invalid');
    expect(() => buildPostProxyPlatformParameters({ platform: 'THREADS', caption: 'Hi', settings: {} }))
      .toThrow('Threads publish settings are required');
  });

  it('never sends a Threads row through PostPeer', async () => {
    const fetchImpl = vi.fn();
    const publisher = createPostPeerPublisher({ apiKey: 'key', baseUrl: 'https://api.postpeer.test',
      accountIds: { THREADS: 'threads-account' }, fetchImpl });
    const failure = await publisher.publish({ userId: 'owner', postId: 'post', platform: 'THREADS', caption: 'Hi',
      platformSettings: { THREADS: {} } }).catch((error: unknown) => error);
    expect(failure).toBeInstanceOf(PlatformNotAvailableError);
    expect(fetchImpl).not.toHaveBeenCalled();
    expect(readPublicPublishFailureMessage(failure, 'THREADS')).toBe('Threads is not available yet');
  });

  it('saves Threads in a channel preset with empty settings only', () => {
    expect(parseChannelPresetInput({ name: 'All five', channels: [
      { platform: 'TIKTOK', connectionId: null, settings: { mode: 'inboxDraft' } },
      { platform: 'YOUTUBE_SHORTS', connectionId: null, settings: { visibility: 'public', madeForKids: false } },
      { platform: 'INSTAGRAM_REELS', connectionId: null, settings: { shareToFeed: true } },
      { platform: 'FACEBOOK_REELS', connectionId: null, settings: { mode: 'publish' } },
      { platform: 'THREADS', connectionId: 'threads-connection', settings: {} }
    ] })).toMatchObject({ ok: true, value: { channels: expect.arrayContaining([
      { platform: 'THREADS', connectionId: 'threads-connection', settings: {} }
    ]) } });
    expect(parseChannelPresetInput({ name: 'Topic', channels: [
      { platform: 'THREADS', connectionId: null, settings: { topicTag: 'Food' } }
    ] })).toMatchObject({ ok: false });
  });

  it('accepts Threads AI captions with at most one hashtag within 500 characters', () => {
    const others = {
      TIKTOK: { caption: 'TikTok text', hashtags: ['#a'] }
    };
    expect(readRealClipPlatformCaptions({ ...others, THREADS: { caption: 'Threads text', hashtags: ['#Food', '#More', '#Tags'] } },
      ['TIKTOK', 'THREADS'])).toEqual({ ...others, THREADS: { caption: 'Threads text', hashtags: ['#Food'] } });
    expect(readRealClipPlatformCaptions({ THREADS: { caption: 'x'.repeat(495), hashtags: ['#Food'] } }, ['THREADS']))
      .toBeUndefined();
    const validated = validateRealClipCaptionRequest({
      videoS3Key: 'uploads/owner/clip/video.mp4',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS']
    });
    expect(validated).toMatchObject({ ok: true });
  });
});
