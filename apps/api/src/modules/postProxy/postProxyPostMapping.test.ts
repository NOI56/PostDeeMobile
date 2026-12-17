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
