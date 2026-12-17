import { describe, expect, it } from 'vitest';

import { buildPostProxyPlatformParameters } from './postProxyPostMapping.js';

// Automatic first comment (2026-12-17): PostProxy's optional
// platforms.instagram.first_comment (reel format) and
// platforms.facebook.first_comment (Reel), posted after publishing.
describe('PostProxy first comment parameters', () => {
  it('adds first_comment to Instagram Reel parameters when the settings carry one', () => {
    expect(buildPostProxyPlatformParameters({
      platform: 'INSTAGRAM_REELS', caption: 'Hi', coverFrameTimeMs: 1500,
      settings: { INSTAGRAM_REELS: { shareToFeed: true, isAiGenerated: false, firstComment: 'Price 99, DM us' } }
    })).toEqual({
      format: 'reel', share_to_feed: true, made_with_ai: false, thumb_offset: '1500', first_comment: 'Price 99, DM us'
    });
    expect(buildPostProxyPlatformParameters({
      platform: 'INSTAGRAM_REELS', caption: 'Hi', settings: { INSTAGRAM_REELS: { shareToFeed: false } }
    })).toEqual({ format: 'reel', share_to_feed: false });
  });

  it('adds first_comment to Facebook Page Reel parameters when the settings carry one', () => {
    expect(buildPostProxyPlatformParameters({
      platform: 'FACEBOOK_REELS', caption: 'Hi', facebookPageId: 'page-1',
      settings: { FACEBOOK_REELS: { publishMode: 'PUBLISH', firstComment: 'Link in bio' } }
    })).toEqual({ format: 'reel', page_id: 'page-1', first_comment: 'Link in bio' });
    expect(buildPostProxyPlatformParameters({
      platform: 'FACEBOOK_REELS', caption: 'Hi', facebookPageId: 'page-1',
      settings: { FACEBOOK_REELS: { publishMode: 'PUBLISH', isAiGenerated: true } }
    })).toEqual({ format: 'reel', page_id: 'page-1' });
  });

  it('still refuses a Facebook Page draft, whose first comment PostProxy would skip', () => {
    expect(() => buildPostProxyPlatformParameters({
      platform: 'FACEBOOK_REELS', caption: 'Hi', facebookPageId: 'page-1',
      settings: { FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT', firstComment: 'Link in bio' } }
    })).toThrow('Facebook Page drafts are not available');
  });
});

// Round 3 (2026-12-17): platforms.tiktok.first_comment (Direct Post only),
// platforms.youtube.first_comment and platforms.threads.first_comment.
describe('PostProxy first comment parameters on TikTok, YouTube and Threads', () => {
  const tikTokDirectPost = {
    publishMode: 'DIRECT_POST' as const, privacyLevel: 'PUBLIC_TO_EVERYONE' as const,
    disableComment: false, disableDuet: true, disableStitch: false,
    brandContentToggle: false, brandOrganicToggle: false, isAigc: true,
    videoDurationSeconds: 10, musicUsageConfirmed: true as const,
    brandedContentPolicyConfirmed: false, creatorInfoRevision: 'a'.repeat(64)
  };
  const tikTokParameters = {
    privacy_status: 'PUBLIC_TO_EVERYONE', disable_comment: false, disable_duet: true, disable_stitch: false,
    made_with_ai: true, brand_content_toggle: false, brand_organic_toggle: false
  };

  it('adds first_comment to a TikTok Direct Post', () => {
    expect(buildPostProxyPlatformParameters({
      platform: 'TIKTOK', caption: 'Hi', tikTokDirectPostEnabled: true,
      settings: { TIKTOK: { ...tikTokDirectPost, firstComment: 'Price 99' } }
    })).toEqual({ ...tikTokParameters, first_comment: 'Price 99' });
    expect(buildPostProxyPlatformParameters({
      platform: 'TIKTOK', caption: 'Hi', tikTokDirectPostEnabled: true, settings: { TIKTOK: tikTokDirectPost }
    })).toEqual(tikTokParameters);
  });

  it('never adds it to a TikTok inbox draft, even from a stored one', () => {
    expect(buildPostProxyPlatformParameters({
      platform: 'TIKTOK', caption: 'Hi', settings: { TIKTOK: { publishMode: 'INBOX_DRAFT', firstComment: 'Price 99' } }
    })).toEqual({ upload_as_draft: true });
  });

  it('adds first_comment to a YouTube Short', () => {
    const youtube = { title: 'Title', visibility: 'public' as const, madeForKids: false, containsSyntheticMedia: false };
    expect(buildPostProxyPlatformParameters({
      platform: 'YOUTUBE_SHORTS', caption: 'Hi', settings: { YOUTUBE_SHORTS: { ...youtube, firstComment: 'Link in bio' } }
    })).toEqual({
      title: 'Title', privacy_status: 'public', made_for_kids: false, contains_synthetic_media: false,
      first_comment: 'Link in bio'
    });
    expect(buildPostProxyPlatformParameters({
      platform: 'YOUTUBE_SHORTS', caption: 'Hi', settings: { YOUTUBE_SHORTS: youtube }
    })).not.toHaveProperty('first_comment');
  });

  it('adds first_comment to a Threads post, with or without a topic', () => {
    expect(buildPostProxyPlatformParameters({
      platform: 'THREADS', caption: 'Hi', settings: { THREADS: { topicTag: 'deals', firstComment: 'Shop link' } }
    })).toEqual({ topic_tag: 'deals', first_comment: 'Shop link' });
    expect(buildPostProxyPlatformParameters({
      platform: 'THREADS', caption: 'Hi', settings: { THREADS: { firstComment: 'Shop link' } }
    })).toEqual({ first_comment: 'Shop link' });
    expect(buildPostProxyPlatformParameters({ platform: 'THREADS', caption: 'Hi', settings: { THREADS: {} } }))
      .toEqual({});
  });
});
