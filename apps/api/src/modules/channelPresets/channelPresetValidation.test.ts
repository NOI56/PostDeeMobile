import { describe, expect, it } from 'vitest';

import {
  parseChannelPresetInput,
  readStoredChannelPresetChannels
} from './channelPresetValidation.js';

const tiktok = { platform: 'TIKTOK', connectionId: 'conn-tiktok-1', settings: { mode: 'inboxDraft' } };
const youtube = {
  platform: 'YOUTUBE_SHORTS',
  connectionId: null,
  settings: { visibility: 'public', madeForKids: false }
};
const instagram = { platform: 'INSTAGRAM_REELS', connectionId: 'conn-ig-1', settings: { shareToFeed: true } };
const facebook = { platform: 'FACEBOOK_REELS', connectionId: null, settings: { mode: 'pageDraft' } };

const withChannel = (channel: unknown) => ({ name: 'Daily shop', channels: [channel] });
const withSettings = (base: Record<string, unknown>, settings: unknown) =>
  withChannel({ ...base, settings });

const expectInvalid = (body: unknown) => {
  const result = parseChannelPresetInput(body);
  expect(result.ok).toBe(false);
  if (!result.ok) {
    expect(result.message).toEqual(expect.any(String));
    expect(result.message.length).toBeGreaterThan(0);
  }
  return result;
};

const expectValid = (body: unknown) => {
  const result = parseChannelPresetInput(body);
  if (!result.ok) {
    throw new Error(`Expected a valid preset, got: ${result.message}`);
  }
  return result.value;
};

describe('parseChannelPresetInput', () => {
  it('accepts every platform and returns a normalized copy', () => {
    const value = expectValid({
      channels: [facebook, instagram, youtube, tiktok],
      name: '  Daily shop  '
    });

    expect(value).toEqual({
      name: 'Daily shop',
      channels: [facebook, instagram, youtube, tiktok]
    });
    expect(Object.keys(value.channels[0])).toEqual(['platform', 'connectionId', 'settings']);
    expect(Object.keys(value.channels[2].settings)).toEqual(['visibility', 'madeForKids']);
  });

  it('accepts reminder platforms with empty settings beside the automatic Instagram and Facebook (eight channels)', () => {
    const reminders = [
      { platform: 'INSTAGRAM_PERSONAL', connectionId: 'conn-ig-personal', settings: {} },
      { platform: 'FACEBOOK_PROFILE', connectionId: null, settings: {} },
      { platform: 'FACEBOOK_GROUP', connectionId: 'conn-fb-group', settings: {} }
    ];
    const threads = { platform: 'THREADS', connectionId: null, settings: {} };
    const value = expectValid({ name: 'Everything', channels: [tiktok, youtube, instagram, facebook, threads, ...reminders] });
    expect(value.channels.map((channel) => channel.platform)).toEqual([
      'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS',
      'INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'
    ]);
    expect(value.channels.slice(5).map((channel) => channel.settings)).toEqual([{}, {}, {}]);
    expectInvalid(withSettings(reminders[0]!, { shareToFeed: true }));
    expectInvalid(withSettings(reminders[2]!, { mode: 'pageDraft' }));
    expectInvalid({ name: 'Twice', channels: [reminders[1], reminders[1]] });
  });

  it('echoes exactly the YouTube keys that were sent (two for older apps, three with the AI answer)', () => {
    const twoKeys = expectValid(withChannel(youtube)).channels[0].settings;
    expect(twoKeys).toEqual({ visibility: 'public', madeForKids: false });
    expect(Object.keys(twoKeys)).toEqual(['visibility', 'madeForKids']);

    const threeKeys = expectValid(withSettings(youtube, {
      containsSyntheticMedia: null, madeForKids: true, visibility: 'unlisted'
    })).channels[0].settings;
    expect(threeKeys).toEqual({ visibility: 'unlisted', madeForKids: true, containsSyntheticMedia: null });
    expect(Object.keys(threeKeys)).toEqual(['visibility', 'madeForKids', 'containsSyntheticMedia']);
  });

  it('echoes exactly the Instagram and Facebook keys that were sent (one for older apps, two with the AI label)', () => {
    const instagramOneKey = expectValid(withChannel(instagram)).channels[0].settings;
    expect(Object.keys(instagramOneKey)).toEqual(['shareToFeed']);

    const instagramTwoKeys = expectValid(withSettings(instagram, {
      isAiGenerated: true, shareToFeed: false
    })).channels[0].settings;
    expect(instagramTwoKeys).toEqual({ shareToFeed: false, isAiGenerated: true });
    expect(Object.keys(instagramTwoKeys)).toEqual(['shareToFeed', 'isAiGenerated']);

    const facebookOneKey = expectValid(withChannel(facebook)).channels[0].settings;
    expect(Object.keys(facebookOneKey)).toEqual(['mode']);

    const facebookTwoKeys = expectValid(withSettings(facebook, {
      isAiGenerated: null, mode: 'publish'
    })).channels[0].settings;
    expect(facebookTwoKeys).toEqual({ mode: 'publish', isAiGenerated: null });
    expect(Object.keys(facebookTwoKeys)).toEqual(['mode', 'isAiGenerated']);
  });

  it.each([
    ['a missing body', undefined],
    ['a null body', null],
    ['an array body', [tiktok]],
    ['a string body', 'Daily shop'],
    ['an unknown top-level key', { name: 'Daily shop', channels: [tiktok], caption: 'Hello' }],
    ['a prototype key', JSON.parse(
      '{"name":"Daily shop","channels":[{"platform":"TIKTOK","connectionId":null,' +
      '"settings":{"mode":"inboxDraft"}}],"__proto__":{"x":1}}'
    )]
  ])('rejects %s', (_label, body) => {
    expectInvalid(body);
  });

  describe('name', () => {
    it.each([
      ['missing', { channels: [tiktok] }],
      ['not a string', { name: 42, channels: [tiktok] }],
      ['empty', { name: '', channels: [tiktok] }],
      ['whitespace only', { name: '   \t ', channels: [tiktok] }],
      ['41 ASCII characters', { name: 'a'.repeat(41), channels: [tiktok] }],
      ['41 Thai code points', { name: 'ก'.repeat(41), channels: [tiktok] }],
      ['41 emoji', { name: '😀'.repeat(41), channels: [tiktok] }],
      ['an inner line break', { name: 'Daily\nshop', channels: [tiktok] }],
      ['a NUL character', { name: 'Daily\u0000shop', channels: [tiktok] }],
      ['a bell character', { name: 'Daily\u0007shop', channels: [tiktok] }],
      ['a DEL character', { name: 'Daily\u007Fshop', channels: [tiktok] }],
      ['a lone surrogate', { name: 'Daily \uD83D', channels: [tiktok] }]
    ])('rejects a name that is %s', (_label, body) => {
      expectInvalid(body);
    });

    it('counts Unicode code points, not UTF-16 units', () => {
      expect(expectValid({ name: 'ก'.repeat(40), channels: [tiktok] }).name).toBe('ก'.repeat(40));
      // 40 emoji are 80 UTF-16 units but 40 code points.
      expect(expectValid({ name: '😀'.repeat(40), channels: [tiktok] }).name).toBe('😀'.repeat(40));
      expect(expectValid({ name: 'a'.repeat(40), channels: [tiktok] }).name).toBe('a'.repeat(40));
    });

    it('accepts Thai with tone marks and mixed emoji', () => {
      expect(expectValid({ name: 'ร้านค้าประจำวัน 🎬', channels: [tiktok] }).name)
        .toBe('ร้านค้าประจำวัน 🎬');
    });

    it('measures the length after trimming', () => {
      expect(expectValid({ name: `   ${'a'.repeat(40)}   `, channels: [tiktok] }).name)
        .toBe('a'.repeat(40));
    });
  });

  describe('channels', () => {
    it.each([
      ['missing', { name: 'Daily shop' }],
      ['not an array', { name: 'Daily shop', channels: { 0: tiktok } }],
      ['null', { name: 'Daily shop', channels: null }],
      ['empty', { name: 'Daily shop', channels: [] }],
      ['five entries', { name: 'Daily shop', channels: [tiktok, youtube, instagram, facebook, tiktok] }],
      ['a duplicate platform', {
        name: 'Daily shop',
        channels: [tiktok, { ...tiktok, connectionId: 'conn-tiktok-2' }]
      }]
    ])('rejects channels that are %s', (_label, body) => {
      expectInvalid(body);
    });

    it.each([
      ['a string entry', 'TIKTOK'],
      ['a null entry', null],
      ['an array entry', [tiktok]],
      ['an unknown platform', { ...tiktok, platform: 'SHOPEE_VIDEO' }],
      ['a lower-case platform', { ...tiktok, platform: 'tiktok' }],
      ['a missing platform', { connectionId: null, settings: { mode: 'inboxDraft' } }],
      ['a missing connectionId key', { platform: 'TIKTOK', settings: { mode: 'inboxDraft' } }],
      ['a missing settings key', { platform: 'TIKTOK', connectionId: null }],
      ['an unknown entry key', { ...tiktok, caption: 'Per clip caption' }],
      ['an entry-level title', { ...youtube, title: 'My video' }]
    ])('rejects %s', (_label, channel) => {
      expectInvalid(withChannel(channel));
    });

    it.each([
      ['a number', 123],
      ['a boolean', true],
      ['an object', { id: 'conn-1' }],
      ['an empty string', ''],
      ['a whitespace-only string', '   '],
      ['257 characters', 'x'.repeat(257)],
      ['a control character', 'conn\u0000id']
    ])('rejects a connectionId that is %s', (_label, connectionId) => {
      expectInvalid(withChannel({ ...tiktok, connectionId }));
    });

    it('accepts a null connectionId and one of 256 characters', () => {
      expect(expectValid(withChannel({ ...tiktok, connectionId: null })).channels[0].connectionId)
        .toBeNull();
      expect(expectValid(withChannel({ ...tiktok, connectionId: 'x'.repeat(256) })).channels[0].connectionId)
        .toBe('x'.repeat(256));
    });

    it.each([
      ['null', null],
      ['an array', ['inboxDraft']],
      ['a string', 'inboxDraft']
    ])('rejects settings that are %s', (_label, settings) => {
      expectInvalid(withSettings(tiktok, settings));
    });
  });

  // TikTok audience, interaction, branded-content, AI-content and confirmation
  // choices must be made per clip under TikTok's rules, and the YouTube title
  // follows the caption, so a preset may never carry them. The three AI answers
  // (YouTube containsSyntheticMedia, Instagram and Facebook isAiGenerated, all
  // since 2026-11-15) may be stored: the member sees them in the review and can
  // change them before every post.
  describe('per-platform settings allowlist', () => {
    it.each([
      ['TikTok without mode', tiktok, {}],
      ['TikTok with an invalid mode', tiktok, { mode: 'INBOX_DRAFT' }],
      ['TikTok with a null mode', tiktok, { mode: null }],
      ['TikTok with privacyLevel', tiktok, { mode: 'directPost', privacyLevel: 'SELF_ONLY' }],
      ['TikTok with disableComment', tiktok, { mode: 'directPost', disableComment: true }],
      ['TikTok with isAigc', tiktok, { mode: 'inboxDraft', isAigc: false }],
      ['TikTok with musicUsageConfirmed', tiktok, { mode: 'directPost', musicUsageConfirmed: true }],
      ['TikTok with disableDuet', tiktok, { mode: 'directPost', disableDuet: true }],
      ['TikTok with disableStitch', tiktok, { mode: 'directPost', disableStitch: false }],
      ['TikTok with brandContentToggle', tiktok, { mode: 'directPost', brandContentToggle: false }],
      ['TikTok with brandOrganicToggle', tiktok, { mode: 'directPost', brandOrganicToggle: true }],
      ['TikTok with brandedContentPolicyConfirmed', tiktok, {
        mode: 'directPost', brandedContentPolicyConfirmed: true
      }],
      ['TikTok with isAiGenerated', tiktok, { mode: 'inboxDraft', isAiGenerated: false }],
      ['TikTok with a null isAigc', tiktok, { mode: 'inboxDraft', isAigc: null }],
      ['YouTube without madeForKids', youtube, { visibility: 'public' }],
      ['YouTube without visibility', youtube, { madeForKids: false }],
      ['YouTube with an invalid visibility', youtube, { visibility: 'secret', madeForKids: false }],
      ['YouTube with a string madeForKids', youtube, { visibility: 'public', madeForKids: 'no' }],
      ['YouTube with a title', youtube, { visibility: 'public', madeForKids: false, title: 'My video' }],
      ['YouTube with communityGuidelinesCertified', youtube, {
        visibility: 'public', madeForKids: false, communityGuidelinesCertified: true
      }],
      ['YouTube with communityGuidelinesCertified next to the AI answer', youtube, {
        visibility: 'public', madeForKids: false, containsSyntheticMedia: false,
        communityGuidelinesCertified: true
      }],
      ['YouTube with a title next to the AI answer', youtube, {
        visibility: 'public', madeForKids: false, containsSyntheticMedia: false, title: 'My video'
      }],
      ['YouTube with the AI answer but without madeForKids', youtube, {
        visibility: 'public', containsSyntheticMedia: false
      }],
      ['YouTube with a string containsSyntheticMedia', youtube, {
        visibility: 'public', madeForKids: false, containsSyntheticMedia: 'false'
      }],
      ['YouTube with a numeric containsSyntheticMedia', youtube, {
        visibility: 'public', madeForKids: false, containsSyntheticMedia: 0
      }],
      ['YouTube with an object containsSyntheticMedia', youtube, {
        visibility: 'public', madeForKids: false, containsSyntheticMedia: {}
      }],
      ['YouTube with isAiGenerated instead of containsSyntheticMedia', youtube, {
        visibility: 'public', madeForKids: false, isAiGenerated: true
      }],
      ['Instagram without shareToFeed', instagram, {}],
      ['Instagram with a string shareToFeed', instagram, { shareToFeed: 'yes' }],
      ['Instagram with a null shareToFeed', instagram, { shareToFeed: null }],
      ['Instagram with a string isAiGenerated', instagram, { shareToFeed: true, isAiGenerated: 'true' }],
      ['Instagram with a numeric isAiGenerated', instagram, { shareToFeed: true, isAiGenerated: 1 }],
      ['Instagram with an object isAiGenerated', instagram, { shareToFeed: true, isAiGenerated: {} }],
      ['Instagram with isAiGenerated but without shareToFeed', instagram, { isAiGenerated: true }],
      ['Instagram with isAiGenerated and a null shareToFeed', instagram, {
        shareToFeed: null, isAiGenerated: false
      }],
      ['Instagram with an extra key next to isAiGenerated', instagram, {
        shareToFeed: true, isAiGenerated: false, caption: 'Per clip caption'
      }],
      ['Instagram with containsSyntheticMedia instead of isAiGenerated', instagram, {
        shareToFeed: true, containsSyntheticMedia: true
      }],
      ['Instagram with isAigc instead of isAiGenerated', instagram, { shareToFeed: true, isAigc: true }],
      ['Facebook without mode', facebook, {}],
      ['Facebook with an upper-case mode', facebook, { mode: 'PUBLISH' }],
      ['Facebook with publishMode', facebook, { publishMode: 'PUBLISH' }],
      ['Facebook with a string isAiGenerated', facebook, { mode: 'publish', isAiGenerated: 'false' }],
      ['Facebook with a numeric isAiGenerated', facebook, { mode: 'publish', isAiGenerated: 0 }],
      ['Facebook with isAiGenerated but without mode', facebook, { isAiGenerated: true }],
      ['Facebook with isAiGenerated and an invalid mode', facebook, { mode: 'draft', isAiGenerated: true }],
      ['Facebook with an extra key next to isAiGenerated', facebook, {
        mode: 'publish', isAiGenerated: true, publishMode: 'PUBLISH'
      }],
      ['Facebook with containsSyntheticMedia instead of isAiGenerated', facebook, {
        mode: 'publish', containsSyntheticMedia: false
      }],
      ['TikTok settings on YouTube', youtube, { mode: 'inboxDraft' }]
    ])('rejects %s', (_label, base, settings) => {
      expectInvalid(withSettings(base, settings));
    });

    it.each([
      ['TikTok inbox draft', tiktok, { mode: 'inboxDraft' }],
      ['TikTok direct post', tiktok, { mode: 'directPost' }],
      ['YouTube private', youtube, { visibility: 'private', madeForKids: true }],
      ['YouTube unlisted', youtube, { visibility: 'unlisted', madeForKids: false }],
      ['YouTube with no kids choice yet', youtube, { visibility: 'public', madeForKids: null }],
      ['YouTube with AI-made realistic media', youtube, {
        visibility: 'public', madeForKids: false, containsSyntheticMedia: true
      }],
      ['YouTube without AI-made realistic media', youtube, {
        visibility: 'unlisted', madeForKids: true, containsSyntheticMedia: false
      }],
      ['YouTube with no AI answer yet', youtube, {
        visibility: 'private', madeForKids: null, containsSyntheticMedia: null
      }],
      ['Instagram without feed', instagram, { shareToFeed: false }],
      ['Instagram with an AI label', instagram, { shareToFeed: true, isAiGenerated: true }],
      ['Instagram without an AI label', instagram, { shareToFeed: false, isAiGenerated: false }],
      ['Instagram with no AI label answer yet', instagram, { shareToFeed: true, isAiGenerated: null }],
      ['Facebook publish', facebook, { mode: 'publish' }],
      ['Facebook Page draft', facebook, { mode: 'pageDraft' }],
      ['Facebook with no mode choice yet', facebook, { mode: null }],
      ['Facebook with an AI label', facebook, { mode: 'publish', isAiGenerated: true }],
      ['Facebook without an AI label', facebook, { mode: 'pageDraft', isAiGenerated: false }],
      ['Facebook with no mode or AI label answer yet', facebook, { mode: null, isAiGenerated: null }]
    ])('accepts %s', (_label, base, settings) => {
      expect(expectValid(withSettings(base, settings)).channels[0].settings).toEqual(settings);
    });
  });
});

describe('readStoredChannelPresetChannels', () => {
  it('keeps valid stored channels', () => {
    expect(readStoredChannelPresetChannels([tiktok, youtube])).toEqual([tiktok, youtube]);
  });

  it.each([true, false, null])(
    'keeps a stored YouTube AI answer %s and never adds it to rows that lack it',
    (containsSyntheticMedia) => {
      const withAnswer = { ...youtube, settings: { ...youtube.settings, containsSyntheticMedia } };
      const [stored] = readStoredChannelPresetChannels([withAnswer]);
      expect(stored).toEqual(withAnswer);
      expect(Object.keys(stored.settings)).toEqual(['visibility', 'madeForKids', 'containsSyntheticMedia']);

      const [older] = readStoredChannelPresetChannels([youtube]);
      expect(older.settings).not.toHaveProperty('containsSyntheticMedia');
      expect(Object.keys(older.settings)).toEqual(['visibility', 'madeForKids']);
    }
  );

  it.each([true, false, null])(
    'keeps a stored Instagram and Facebook AI label %s and never adds it to rows that lack it',
    (isAiGenerated) => {
      const instagramWithLabel = { ...instagram, settings: { ...instagram.settings, isAiGenerated } };
      const facebookWithLabel = { ...facebook, settings: { ...facebook.settings, isAiGenerated } };
      const [storedInstagram, storedFacebook] = readStoredChannelPresetChannels([
        instagramWithLabel,
        facebookWithLabel
      ]);
      expect(storedInstagram).toEqual(instagramWithLabel);
      expect(Object.keys(storedInstagram.settings)).toEqual(['shareToFeed', 'isAiGenerated']);
      expect(storedFacebook).toEqual(facebookWithLabel);
      expect(Object.keys(storedFacebook.settings)).toEqual(['mode', 'isAiGenerated']);

      const [olderInstagram, olderFacebook] = readStoredChannelPresetChannels([instagram, facebook]);
      expect(olderInstagram.settings).not.toHaveProperty('isAiGenerated');
      expect(Object.keys(olderInstagram.settings)).toEqual(['shareToFeed']);
      expect(olderFacebook.settings).not.toHaveProperty('isAiGenerated');
      expect(Object.keys(olderFacebook.settings)).toEqual(['mode']);
    }
  );

  it('drops stored Instagram and Facebook rows with an invalid AI label or an extra key', () => {
    expect(readStoredChannelPresetChannels([
      { ...instagram, settings: { ...instagram.settings, isAiGenerated: 'yes' } },
      { ...instagram, settings: { ...instagram.settings, isAiGenerated: true, caption: 'Old caption' } },
      { ...facebook, settings: { ...facebook.settings, isAiGenerated: 1 } },
      { ...facebook, settings: { isAiGenerated: false } },
      tiktok
    ])).toEqual([tiktok]);
  });

  it('drops stored TikTok rows that carry any per-clip choice', () => {
    expect(readStoredChannelPresetChannels([
      { ...tiktok, settings: { mode: 'directPost', privacyLevel: 'SELF_ONLY' } },
      { ...tiktok, settings: { mode: 'inboxDraft', isAigc: false } },
      { ...tiktok, settings: { mode: 'inboxDraft', isAiGenerated: false } },
      { ...tiktok, settings: { mode: 'directPost', brandContentToggle: false } },
      instagram
    ])).toEqual([instagram]);
  });

  it('drops stored YouTube rows with an invalid AI answer or a certification', () => {
    expect(readStoredChannelPresetChannels([
      { ...youtube, settings: { ...youtube.settings, containsSyntheticMedia: 'yes' } },
      { ...youtube, settings: { ...youtube.settings, communityGuidelinesCertified: true } },
      {
        ...youtube,
        settings: { ...youtube.settings, containsSyntheticMedia: false, communityGuidelinesCertified: true }
      },
      tiktok
    ])).toEqual([tiktok]);
  });

  it('drops malformed, unknown and duplicate entries instead of throwing', () => {
    expect(readStoredChannelPresetChannels([
      tiktok,
      { platform: 'SHOPEE_VIDEO', connectionId: null, settings: {} },
      { ...youtube, settings: { visibility: 'public', madeForKids: false, title: 'Old title' } },
      { ...tiktok, connectionId: 'conn-tiktok-2' },
      null,
      'INSTAGRAM_REELS',
      instagram
    ])).toEqual([tiktok, instagram]);
  });

  it.each([
    ['null', null],
    ['an object', { TIKTOK: tiktok }],
    ['a string', '[]'],
    ['a number', 7]
  ])('returns no channels when the stored value is %s', (_label, stored) => {
    expect(readStoredChannelPresetChannels(stored)).toEqual([]);
  });
});
