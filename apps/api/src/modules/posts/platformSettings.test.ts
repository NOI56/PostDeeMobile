import { describe, expect, it } from 'vitest';

import {
  arePlatformSettingsEqual,
  automaticFirstCommentMaxLengths,
  createDefaultPlatformSettings,
  normalizePersistedPlatformSettings,
  readPlatformSettings,
  firstCommentMaxLength,
  readReminderPostTexts,
  reminderNoteMaxLength
} from './platformSettings.js';

describe('platform publishing settings', () => {
  it('retains an edited legacy YouTube title without creating uploader certifications', () => {
    const settings = { YOUTUBE_SHORTS: { visibility: 'private' as const, title: 'Edited title' } };
    expect(normalizePersistedPlatformSettings(settings, ['YOUTUBE_SHORTS'])).toEqual(settings);
    // A new publishing request still needs every explicit uploader choice.
    expect(readPlatformSettings(settings, ['YOUTUBE_SHORTS'])).toEqual({ ok: false });
    expect(arePlatformSettingsEqual(settings, { YOUTUBE_SHORTS: { visibility: 'private' } }, ['YOUTUBE_SHORTS'])).toBe(false);
  });

  for (const platform of ['INSTAGRAM_REELS', 'FACEBOOK_REELS'] as const) {
    const original = platform === 'INSTAGRAM_REELS'
      ? { shareToFeed: false }
      : { publishMode: 'PAGE_DRAFT' as const };

    it.each([true, false])(`preserves an explicit ${platform} AI declaration %s`, (isAiGenerated) => {
      const settings = { [platform]: { ...original, isAiGenerated } };
      expect(readPlatformSettings(settings, [platform])).toEqual({ ok: true, value: settings });
      expect(normalizePersistedPlatformSettings(settings, [platform])).toEqual(settings);
      expect(arePlatformSettingsEqual(settings, settings, [platform])).toBe(true);
      expect(arePlatformSettingsEqual(settings, { [platform]: { ...original, isAiGenerated: !isAiGenerated } }, [platform])).toBe(false);
      expect(arePlatformSettingsEqual({ [platform]: original }, settings, [platform])).toBe(false);
    });

    it(`keeps historical ${platform} snapshots byte-for-byte stable`, () => {
      const settings = { [platform]: original };
      const parsed = readPlatformSettings(settings, [platform]);
      expect(parsed).toEqual({ ok: true, value: settings });
      expect(JSON.stringify(normalizePersistedPlatformSettings(settings, [platform]))).toBe(JSON.stringify(settings));
    });

    it.each([null, undefined, 'true', 'false', 0, 1, {}, []])(`rejects a non-boolean ${platform} AI declaration %o`, (isAiGenerated) => {
      expect(readPlatformSettings({ [platform]: { ...original, isAiGenerated } }, [platform])).toEqual({ ok: false });
    });

    it(`rejects unknown ${platform} fields even with a valid AI declaration`, () => {
      expect(readPlatformSettings({ [platform]: { ...original, isAiGenerated: true, unknown: false } }, [platform])).toEqual({ ok: false });
      expect(readPlatformSettings({ [platform]: { isAiGenerated: true } }, [platform])).toEqual({ ok: false });
    });
  }

  it('accepts a complete explicit TikTok Direct Post choice without legacy defaults', () => {
    const TIKTOK = {
      publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE',
      disableComment: false, disableDuet: true, disableStitch: false,
      brandContentToggle: false, brandOrganicToggle: false, isAigc: false,
      videoDurationSeconds: 10, musicUsageConfirmed: true,
      brandedContentPolicyConfirmed: false, creatorInfoRevision: 'a'.repeat(64)
    };
    expect(readPlatformSettings({ TIKTOK }, ['TIKTOK'])).toEqual({ ok: true, value: { TIKTOK } });
  });
  it('preserves the controlled legacy defaults when the field is omitted', () => {
    expect(
      readPlatformSettings(undefined, [
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'INSTAGRAM_REELS',
        'FACEBOOK_REELS'
      ])
    ).toEqual({
      ok: true,
      value: {
        TIKTOK: {
          publishMode: 'DIRECT_POST',
          privacyLevel: 'SELF_ONLY'
        },
        YOUTUBE_SHORTS: { visibility: 'private' },
        INSTAGRAM_REELS: { shareToFeed: true },
        FACEBOOK_REELS: { publishMode: 'PUBLISH' }
      }
    });
  });

  it('accepts an explicit complete snapshot for every selected platform', () => {
    const explicitSettings = {
      TIKTOK: { publishMode: 'INBOX_DRAFT' },
      YOUTUBE_SHORTS: {
        title: 'Launch walkthrough',
        visibility: 'unlisted',
        madeForKids: false,
        containsSyntheticMedia: true
      },
      INSTAGRAM_REELS: { shareToFeed: false },
      FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT' }
    };

    expect(
      readPlatformSettings(explicitSettings, [
        'TIKTOK',
        'YOUTUBE_SHORTS',
        'INSTAGRAM_REELS',
        'FACEBOOK_REELS'
      ])
    ).toEqual({ ok: true, value: explicitSettings });
  });

  describe('YouTube community-guidelines certification (removed 2026-11-15)', () => {
    const youtubeAnswers = {
      title: 'Launch walkthrough',
      visibility: 'public' as const,
      madeForKids: false,
      containsSyntheticMedia: true
    };
    const olderAppAnswers = { ...youtubeAnswers, communityGuidelinesCertified: true as const };

    it('accepts the four-key body from new apps without inventing a certification', () => {
      const parsed = readPlatformSettings({ YOUTUBE_SHORTS: youtubeAnswers }, ['YOUTUBE_SHORTS']);
      expect(parsed).toEqual({ ok: true, value: { YOUTUBE_SHORTS: youtubeAnswers } });
      expect(parsed.ok && parsed.value.YOUTUBE_SHORTS).not.toHaveProperty('communityGuidelinesCertified');
    });

    it('still accepts the five-key body that installed older apps send, and drops the key', () => {
      const parsed = readPlatformSettings({ YOUTUBE_SHORTS: olderAppAnswers }, ['YOUTUBE_SHORTS']);
      expect(parsed).toEqual({ ok: true, value: { YOUTUBE_SHORTS: youtubeAnswers } });
      expect(parsed.ok && parsed.value.YOUTUBE_SHORTS).not.toHaveProperty('communityGuidelinesCertified');
    });

    it('keeps an older app body with a YouTube description override', () => {
      const parsed = readPlatformSettings(
        { YOUTUBE_SHORTS: { ...olderAppAnswers, caption: '  Full description  ' } },
        ['YOUTUBE_SHORTS']
      );
      expect(parsed).toEqual({
        ok: true,
        value: { YOUTUBE_SHORTS: { ...youtubeAnswers, caption: 'Full description' } }
      });
    });

    it.each([false, null, 'true', 1, {}])(
      'rejects an older app body whose certification is %o instead of exactly true',
      (communityGuidelinesCertified) => {
        expect(readPlatformSettings(
          { YOUTUBE_SHORTS: { ...youtubeAnswers, communityGuidelinesCertified } },
          ['YOUTUBE_SHORTS']
        )).toEqual({ ok: false });
      }
    );

    it.each(['title', 'visibility', 'madeForKids', 'containsSyntheticMedia'] as const)(
      'still requires %s in the explicit shape, with or without the old key',
      (missingKey) => {
        for (const answers of [youtubeAnswers, olderAppAnswers]) {
          const { [missingKey]: _omitted, ...incomplete } = answers;
          expect(readPlatformSettings({ YOUTUBE_SHORTS: incomplete }, ['YOUTUBE_SHORTS']))
            .toEqual({ ok: false });
        }
      }
    );

    it('rejects the old key on the legacy private shape', () => {
      expect(readPlatformSettings(
        { YOUTUBE_SHORTS: { visibility: 'private', communityGuidelinesCertified: true } },
        ['YOUTUBE_SHORTS']
      )).toEqual({ ok: false });
      expect(() => normalizePersistedPlatformSettings(
        { YOUTUBE_SHORTS: { visibility: 'private', title: 'Old', communityGuidelinesCertified: true } },
        ['YOUTUBE_SHORTS']
      )).toThrow('Persisted platform settings are invalid');
    });

    it('reads a stored five-key post and drops the key from the normalized copy', () => {
      expect(normalizePersistedPlatformSettings({ YOUTUBE_SHORTS: olderAppAnswers }, ['YOUTUBE_SHORTS']))
        .toEqual({ YOUTUBE_SHORTS: youtubeAnswers });
    });

    it('treats a stored five-key post and a new four-key request with the same answers as equal', () => {
      const stored = { YOUTUBE_SHORTS: olderAppAnswers };
      const retried = { YOUTUBE_SHORTS: youtubeAnswers };
      expect(arePlatformSettingsEqual(stored, retried, ['YOUTUBE_SHORTS'])).toBe(true);
      expect(arePlatformSettingsEqual(retried, stored, ['YOUTUBE_SHORTS'])).toBe(true);
      expect(arePlatformSettingsEqual(stored, stored, ['YOUTUBE_SHORTS'])).toBe(true);
      expect(arePlatformSettingsEqual(retried, retried, ['YOUTUBE_SHORTS'])).toBe(true);
    });

    it.each([
      ['title', { title: 'Another title' }],
      ['visibility', { visibility: 'unlisted' as const }],
      ['madeForKids', { madeForKids: true }],
      ['containsSyntheticMedia', { containsSyntheticMedia: false }]
    ])('still sees a different %s as a different intent across old and new bodies', (_label, change) => {
      const stored = { YOUTUBE_SHORTS: olderAppAnswers };
      const changed = { YOUTUBE_SHORTS: { ...youtubeAnswers, ...change } };
      expect(arePlatformSettingsEqual(stored, changed, ['YOUTUBE_SHORTS'])).toBe(false);
      expect(arePlatformSettingsEqual(changed, stored, ['YOUTUBE_SHORTS'])).toBe(false);
    });

    it('never matches an explicit answer set against the legacy private shape', () => {
      const legacy = { YOUTUBE_SHORTS: { visibility: 'private' as const, title: 'Launch walkthrough' } };
      for (const explicit of [
        { YOUTUBE_SHORTS: { ...youtubeAnswers, visibility: 'private' as const } },
        { YOUTUBE_SHORTS: { ...olderAppAnswers, visibility: 'private' as const } }
      ]) {
        expect(arePlatformSettingsEqual(legacy, explicit, ['YOUTUBE_SHORTS'])).toBe(false);
        expect(arePlatformSettingsEqual(explicit, legacy, ['YOUTUBE_SHORTS'])).toBe(false);
      }
    });
  });

  it.each([
    {
      name: 'a missing selected platform',
      value: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] as const
    },
    {
      name: 'an unselected platform',
      value: {
        TIKTOK: { publishMode: 'INBOX_DRAFT' },
        YOUTUBE_SHORTS: {
          title: 'Unselected destination',
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false
        }
      },
      platforms: ['TIKTOK'] as const
    },
    {
      name: 'an unknown setting field',
      value: {
        YOUTUBE_SHORTS: {
          title: 'Safe title',
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false,
          categoryId: '22'
        }
      },
      platforms: ['YOUTUBE_SHORTS'] as const
    },
    {
      name: 'an unknown setting field next to the older certification',
      value: {
        YOUTUBE_SHORTS: {
          title: 'Safe title',
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false,
          communityGuidelinesCertified: true,
          categoryId: '22'
        }
      },
      platforms: ['YOUTUBE_SHORTS'] as const
    },
    {
      name: 'an explicit direct TikTok post before compliance controls exist',
      value: {
        TIKTOK: {
          publishMode: 'DIRECT_POST',
          privacyLevel: 'SELF_ONLY'
        }
      },
      platforms: ['TIKTOK'] as const
    },
    {
      name: 'an unsafe direct TikTok privacy level',
      value: {
        TIKTOK: {
          publishMode: 'DIRECT_POST',
          privacyLevel: 'PUBLIC_TO_EVERYONE'
        }
      },
      platforms: ['TIKTOK'] as const
    },
    {
      name: 'a privacy level on a TikTok inbox draft',
      value: {
        TIKTOK: {
          publishMode: 'INBOX_DRAFT',
          privacyLevel: 'SELF_ONLY'
        }
      },
      platforms: ['TIKTOK'] as const
    },
    {
      name: 'a false YouTube community-guidelines certification from an older app',
      value: {
        YOUTUBE_SHORTS: {
          title: 'Safe title',
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false,
          communityGuidelinesCertified: false
        }
      },
      platforms: ['YOUTUBE_SHORTS'] as const
    },
    {
      name: 'an invalid YouTube title',
      value: {
        YOUTUBE_SHORTS: {
          title: '<unsafe title>',
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false
        }
      },
      platforms: ['YOUTUBE_SHORTS'] as const
    },
    {
      name: 'a YouTube title longer than 100 Unicode characters',
      value: {
        YOUTUBE_SHORTS: {
          title: 'ก'.repeat(101),
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false
        }
      },
      platforms: ['YOUTUBE_SHORTS'] as const
    }
  ])('rejects $name instead of silently changing publishing intent', ({ value, platforms }) => {
    expect(readPlatformSettings(value, [...platforms])).toMatchObject({ ok: false });
  });

  it('builds defaults only for selected platforms', () => {
    expect(createDefaultPlatformSettings(['YOUTUBE_SHORTS', 'FACEBOOK_REELS'])).toEqual({
      YOUTUBE_SHORTS: { visibility: 'private' },
      FACEBOOK_REELS: { publishMode: 'PUBLISH' }
    });
  });

  it('keeps direct/self-only readable only as a legacy persisted snapshot', () => {
    expect(
      normalizePersistedPlatformSettings(
        {
          TIKTOK: {
            publishMode: 'DIRECT_POST',
            privacyLevel: 'SELF_ONLY'
          }
        },
        ['TIKTOK']
      )
    ).toEqual({
      TIKTOK: {
        publishMode: 'DIRECT_POST',
        privacyLevel: 'SELF_ONLY'
      }
    });

    expect(
      readPlatformSettings(
        {
          TIKTOK: {
            publishMode: 'DIRECT_POST',
            privacyLevel: 'SELF_ONLY'
          }
        },
        ['TIKTOK']
      )
    ).toEqual({ ok: false });
  });
});

// First comment and note to self (2026-12-17): one optional text of each per
// reminder post, counted in UTF-16 units like captions. Never sent anywhere.
describe('reminder platform first comment and note', () => {
  const platforms = ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'] as const;

  it('exports the limits in UTF-16 units', () => {
    // PostProxy's Instagram first comment limit (2026-12-17), the same on
    // every platform that takes a first comment.
    expect([firstCommentMaxLength, reminderNoteMaxLength]).toEqual([2196, 1000]);
  });

  it.each(platforms)('accepts, trims and stores both texts beside the caption on %s', (platform) => {
    const parsed = readPlatformSettings({
      [platform]: { caption: ' Words ', firstComment: '  Price 99, DM us  ', note: '\nUse the trending song\t' }
    }, [platform]);
    expect(parsed).toEqual({ ok: true, value: {
      [platform]: { caption: 'Words', firstComment: 'Price 99, DM us', note: 'Use the trending song' }
    } });
    expect(readPlatformSettings({ [platform]: { note: 'Only a note' } }, [platform]))
      .toEqual({ ok: true, value: { [platform]: { note: 'Only a note' } } });
  });

  it('accepts an empty text after trimming but does not store it', () => {
    expect(readPlatformSettings({ FACEBOOK_GROUP: { firstComment: '   ', note: '' } }, ['FACEBOOK_GROUP']))
      .toEqual({ ok: true, value: { FACEBOOK_GROUP: {} } });
    expect(JSON.stringify(normalizePersistedPlatformSettings({ FACEBOOK_GROUP: { firstComment: ' ' } }, ['FACEBOOK_GROUP'])))
      .toBe('{"FACEBOOK_GROUP":{}}');
  });

  it('counts UTF-16 units after trimming, so long Thai text is refused at the server limit', () => {
    const atLimit = { firstComment: ` ${'x'.repeat(2196)} `, note: ` ${'y'.repeat(1000)} ` };
    expect(readPlatformSettings({ INSTAGRAM_PERSONAL: atLimit }, ['INSTAGRAM_PERSONAL']))
      .toEqual({ ok: true, value: { INSTAGRAM_PERSONAL: { firstComment: 'x'.repeat(2196), note: 'y'.repeat(1000) } } });
    expect(readPlatformSettings({ INSTAGRAM_PERSONAL: { firstComment: 'x'.repeat(2197) } }, ['INSTAGRAM_PERSONAL']))
      .toEqual({ ok: false });
    expect(readPlatformSettings({ INSTAGRAM_PERSONAL: { note: 'y'.repeat(1001) } }, ['INSTAGRAM_PERSONAL']))
      .toEqual({ ok: false });
    // 'น้ำ' is one character on screen but three UTF-16 units: 334 of them
    // look like 334 characters and are 1002 units.
    const thai = 'น้ำ'.repeat(334);
    expect(thai.length).toBe(1002);
    expect(readPlatformSettings({ FACEBOOK_PROFILE: { note: thai } }, ['FACEBOOK_PROFILE'])).toEqual({ ok: false });
  });

  it.each([null, 1, true, {}, [], ['text']])('refuses a non-string value %o', (value) => {
    expect(readPlatformSettings({ FACEBOOK_PROFILE: { firstComment: value } }, ['FACEBOOK_PROFILE'])).toEqual({ ok: false });
    expect(readPlatformSettings({ FACEBOOK_PROFILE: { note: value } }, ['FACEBOOK_PROFILE'])).toEqual({ ok: false });
    expect(() => normalizePersistedPlatformSettings({ FACEBOOK_PROFILE: { note: value } }, ['FACEBOOK_PROFILE'])).toThrow();
  });

  it('still refuses unknown keys, and the note on automatic platforms', () => {
    for (const refused of [
      { firstComment: 'a', unknown: 'b' }, { first_comment: 'a' }, { notes: 'a' }, { shareToFeed: true, note: 'a' }
    ]) {
      expect(readPlatformSettings({ INSTAGRAM_PERSONAL: refused }, ['INSTAGRAM_PERSONAL'])).toEqual({ ok: false });
    }
    expect(readPlatformSettings({ INSTAGRAM_REELS: { shareToFeed: true, note: 'a' } }, ['INSTAGRAM_REELS']))
      .toEqual({ ok: false });
    expect(readPlatformSettings({ THREADS: { note: 'a' } }, ['THREADS'])).toEqual({ ok: false });
    expect(readPlatformSettings({ TIKTOK: { publishMode: 'INBOX_DRAFT', firstComment: 'a' } }, ['TIKTOK']))
      .toEqual({ ok: false });
  });

  it('keeps the {} and {caption} shapes of installed apps byte-for-byte stable', () => {
    for (const settings of [{ FACEBOOK_GROUP: {} }, { FACEBOOK_GROUP: { caption: 'Mine' } }]) {
      expect(readPlatformSettings(settings, ['FACEBOOK_GROUP'])).toEqual({ ok: true, value: settings });
      expect(JSON.stringify(normalizePersistedPlatformSettings(settings, ['FACEBOOK_GROUP']))).toBe(JSON.stringify(settings));
    }
  });

  it('reads a stored snapshot back with both texts, whatever their stored length', () => {
    const stored = {
      INSTAGRAM_PERSONAL: { caption: 'Mine', firstComment: 'Price 99', note: 'Song A' },
      FACEBOOK_GROUP: { firstComment: 'x'.repeat(2300), note: 'y'.repeat(1100) }
    };
    expect(normalizePersistedPlatformSettings(stored, ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'])).toEqual(stored);
  });

  it('compares both texts of reminder platforms for replays and recovery', () => {
    const left = { INSTAGRAM_PERSONAL: { firstComment: 'Price 99', note: 'Song A' } };
    expect(arePlatformSettingsEqual(left, { INSTAGRAM_PERSONAL: { firstComment: ' Price 99 ', note: 'Song A' } }, ['INSTAGRAM_PERSONAL']))
      .toBe(true);
    for (const right of [
      { INSTAGRAM_PERSONAL: { firstComment: 'Price 98', note: 'Song A' } },
      { INSTAGRAM_PERSONAL: { firstComment: 'Price 99', note: 'Song B' } },
      { INSTAGRAM_PERSONAL: { firstComment: 'Price 99' } },
      { INSTAGRAM_PERSONAL: { note: 'Song A' } },
      { INSTAGRAM_PERSONAL: {} }
    ]) {
      expect(arePlatformSettingsEqual(left, right, ['INSTAGRAM_PERSONAL'])).toBe(false);
      expect(arePlatformSettingsEqual(right, left, ['INSTAGRAM_PERSONAL'])).toBe(false);
    }
    // An empty text is the same as none, and legacy defaults still match.
    expect(arePlatformSettingsEqual({ FACEBOOK_GROUP: { note: ' ' } }, undefined, ['FACEBOOK_GROUP'])).toBe(true);
  });

  it('reads the texts of one reminder platform for the reminder screen', () => {
    const settings = {
      INSTAGRAM_PERSONAL: { firstComment: 'Price 99', note: 'Song A' },
      FACEBOOK_GROUP: { caption: 'Group words' }
    };
    expect(readReminderPostTexts('INSTAGRAM_PERSONAL', settings)).toEqual({ firstComment: 'Price 99', note: 'Song A' });
    expect(readReminderPostTexts('FACEBOOK_GROUP', settings)).toEqual({});
    expect(readReminderPostTexts('FACEBOOK_PROFILE', undefined)).toEqual({});
    expect(readReminderPostTexts('INSTAGRAM_REELS', { INSTAGRAM_REELS: { shareToFeed: true } })).toEqual({});
  });
});

// Automatic first comment (2026-12-17): Instagram professional and Facebook
// Page Reels take the same one-per-post first comment, which PostProxy posts
// under the Reel right after publishing. TikTok, YouTube and Threads: below.
describe('automatic first comment on Instagram and Facebook Reels', () => {
  const cases = [
    ['INSTAGRAM_REELS', { shareToFeed: false, isAiGenerated: true }],
    ['FACEBOOK_REELS', { publishMode: 'PUBLISH' as const, isAiGenerated: false }]
  ] as const;

  it.each(cases)('accepts, trims and stores it beside the other %s choices and the caption', (platform, choices) => {
    const parsed = readPlatformSettings({
      [platform]: { ...choices, caption: ' Words ', firstComment: '  Price 99, DM us  ' }
    }, [platform]);
    expect(parsed).toEqual({ ok: true, value: {
      [platform]: { ...choices, firstComment: 'Price 99, DM us', caption: 'Words' }
    } });
    expect(normalizePersistedPlatformSettings(parsed.ok ? parsed.value : undefined, [platform]))
      .toEqual(parsed.ok ? parsed.value : undefined);
  });

  it.each(cases)('does not store an empty %s first comment', (platform, choices) => {
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: '  \n ' } }, [platform]))
      .toEqual({ ok: true, value: { [platform]: choices } });
    expect(JSON.stringify(normalizePersistedPlatformSettings({ [platform]: { ...choices, firstComment: '' } }, [platform])))
      .toBe(JSON.stringify({ [platform]: choices }));
  });

  it.each(cases)('holds a new %s request to 2196 UTF-16 units and reads a stored one at any length', (platform, choices) => {
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: ` ${'x'.repeat(2196)} ` } }, [platform]))
      .toEqual({ ok: true, value: { [platform]: { ...choices, firstComment: 'x'.repeat(2196) } } });
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: 'x'.repeat(2197) } }, [platform]))
      .toEqual({ ok: false });
    // 'น้ำ' is three UTF-16 units: 733 of them are 2199 units.
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: 'น้ำ'.repeat(733) } }, [platform]))
      .toEqual({ ok: false });
    const stored = { [platform]: { ...choices, firstComment: 'x'.repeat(3000) } };
    expect(normalizePersistedPlatformSettings(stored, [platform])).toEqual(stored);
  });

  it.each(cases)('refuses a non-string %s first comment and the note to self', (platform, choices) => {
    for (const value of [null, 1, true, {}, [], ['text']]) {
      expect(readPlatformSettings({ [platform]: { ...choices, firstComment: value } }, [platform])).toEqual({ ok: false });
      expect(() => normalizePersistedPlatformSettings({ [platform]: { ...choices, firstComment: value } }, [platform]))
        .toThrow();
    }
    expect(readPlatformSettings({ [platform]: { ...choices, note: 'Song A' } }, [platform])).toEqual({ ok: false });
    expect(readPlatformSettings({ [platform]: { ...choices, first_comment: 'a' } }, [platform])).toEqual({ ok: false });
    // The other choices are still required beside it.
    expect(readPlatformSettings({ [platform]: { firstComment: 'a' } }, [platform])).toEqual({ ok: false });
  });

  it.each(cases)('compares the %s first comment for replays and recovery', (platform, choices) => {
    const left = { [platform]: { ...choices, firstComment: 'Price 99' } };
    expect(arePlatformSettingsEqual(left, { [platform]: { ...choices, firstComment: ' Price 99 ' } }, [platform])).toBe(true);
    for (const right of [{ [platform]: { ...choices, firstComment: 'Price 98' } }, { [platform]: choices }]) {
      expect(arePlatformSettingsEqual(left, right, [platform])).toBe(false);
      expect(arePlatformSettingsEqual(right, left, [platform])).toBe(false);
    }
    expect(arePlatformSettingsEqual({ [platform]: { ...choices, firstComment: ' ' } }, { [platform]: choices }, [platform]))
      .toBe(true);
  });

  it('is not a reminder text: the reminder screen reads nothing for an automatic platform', () => {
    expect(readReminderPostTexts('INSTAGRAM_REELS', { INSTAGRAM_REELS: { shareToFeed: true, firstComment: 'Price 99' } }))
      .toEqual({});
  });
});

// Automatic first comment, round 3 (2026-12-17): TikTok, YouTube Shorts and
// Threads take the same first comment through PostProxy, held to each
// platform's limit (TikTok 150, Threads 500, YouTube PostDee's 2,196) and to
// the choices under which the platform posts it.
describe('automatic first comment on TikTok, YouTube Shorts and Threads', () => {
  const tikTokDirectPost = {
    publishMode: 'DIRECT_POST' as const, privacyLevel: 'PUBLIC_TO_EVERYONE' as const,
    disableComment: false, disableDuet: true, disableStitch: false,
    brandContentToggle: false, brandOrganicToggle: false, isAigc: false,
    videoDurationSeconds: 10, musicUsageConfirmed: true as const,
    brandedContentPolicyConfirmed: false, creatorInfoRevision: 'a'.repeat(64)
  };
  const youtube = { title: 'Title', visibility: 'public' as const, madeForKids: false, containsSyntheticMedia: false };
  const cases = [
    ['TIKTOK', tikTokDirectPost, 150],
    ['YOUTUBE_SHORTS', youtube, 2196],
    ['THREADS', { topicTag: 'deals' }, 500]
  ] as const;

  it.each(cases)('accepts, trims and stores it beside the other %s choices and the caption', (platform, choices) => {
    const parsed = readPlatformSettings({
      [platform]: { ...choices, caption: ' Words ', firstComment: '  Price 99, DM us  ' }
    }, [platform]);
    expect(parsed).toEqual({ ok: true, value: {
      [platform]: { ...choices, firstComment: 'Price 99, DM us', caption: 'Words' }
    } });
    expect(normalizePersistedPlatformSettings(parsed.ok ? parsed.value : undefined, [platform]))
      .toEqual(parsed.ok ? parsed.value : undefined);
    expect(readPlatformSettings({ THREADS: { firstComment: 'Only a comment' } }, ['THREADS']))
      .toEqual({ ok: true, value: { THREADS: { firstComment: 'Only a comment' } } });
  });

  it.each(cases)('does not store an empty %s first comment', (platform, choices) => {
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: '  \n ' } }, [platform]))
      .toEqual({ ok: true, value: { [platform]: choices } });
    expect(JSON.stringify(normalizePersistedPlatformSettings({ [platform]: { ...choices, firstComment: '' } }, [platform])))
      .toBe(JSON.stringify({ [platform]: choices }));
  });

  it.each(cases)('holds a new %s request to its own limit and reads a stored one at any length', (platform, choices, limit) => {
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: ` ${'x'.repeat(limit)} ` } }, [platform]))
      .toEqual({ ok: true, value: { [platform]: { ...choices, firstComment: 'x'.repeat(limit) } } });
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: 'x'.repeat(limit + 1) } }, [platform]))
      .toEqual({ ok: false });
    // 'น้ำ' is three UTF-16 units: fewer characters on screen than the limit
    // can still be over it (51 of them are 153 units on TikTok).
    expect(readPlatformSettings({ [platform]: { ...choices, firstComment: 'น้ำ'.repeat(Math.ceil((limit + 1) / 3)) } }, [platform]))
      .toEqual({ ok: false });
    const stored = { [platform]: { ...choices, firstComment: 'x'.repeat(3000) } };
    expect(normalizePersistedPlatformSettings(stored, [platform])).toEqual(stored);
  });

  it('exports each automatic platform\'s limit in UTF-16 units', () => {
    expect(automaticFirstCommentMaxLengths).toEqual({
      TIKTOK: 150, YOUTUBE_SHORTS: 2196, INSTAGRAM_REELS: 2196, FACEBOOK_REELS: 2196, THREADS: 500
    });
  });

  it('refuses a new TikTok first comment on an inbox draft, with comments off or on a post that is not public', () => {
    for (const settings of [
      { publishMode: 'INBOX_DRAFT', firstComment: 'a' },
      { ...tikTokDirectPost, disableComment: true, firstComment: 'a' },
      { ...tikTokDirectPost, privacyLevel: 'SELF_ONLY', firstComment: 'a' },
      { ...tikTokDirectPost, privacyLevel: 'FOLLOWER_OF_CREATOR', firstComment: 'a' }
    ]) {
      expect(readPlatformSettings({ TIKTOK: settings }, ['TIKTOK'])).toEqual({ ok: false });
      // A stored snapshot is still read back as it is.
      expect(normalizePersistedPlatformSettings({ TIKTOK: settings }, ['TIKTOK'])).toEqual({ TIKTOK: settings });
    }
    // An empty one is not stored, so it is never refused.
    expect(readPlatformSettings({ TIKTOK: { publishMode: 'INBOX_DRAFT', firstComment: ' ' } }, ['TIKTOK']))
      .toEqual({ ok: true, value: { TIKTOK: { publishMode: 'INBOX_DRAFT' } } });
    expect(readPlatformSettings({ TIKTOK: { ...tikTokDirectPost, disableComment: true, firstComment: '' } }, ['TIKTOK']))
      .toEqual({ ok: true, value: { TIKTOK: { ...tikTokDirectPost, disableComment: true } } });
  });

  it('refuses a new YouTube first comment on a video made for kids', () => {
    const madeForKids = { ...youtube, madeForKids: true, firstComment: 'a' };
    expect(readPlatformSettings({ YOUTUBE_SHORTS: madeForKids }, ['YOUTUBE_SHORTS'])).toEqual({ ok: false });
    expect(normalizePersistedPlatformSettings({ YOUTUBE_SHORTS: madeForKids }, ['YOUTUBE_SHORTS']))
      .toEqual({ YOUTUBE_SHORTS: madeForKids });
    expect(readPlatformSettings({ YOUTUBE_SHORTS: { ...madeForKids, firstComment: '' } }, ['YOUTUBE_SHORTS']))
      .toEqual({ ok: true, value: { YOUTUBE_SHORTS: { ...youtube, madeForKids: true } } });
  });

  it.each(cases)('refuses a non-string %s first comment and the note to self', (platform, choices) => {
    for (const value of [null, 1, true, {}, [], ['text']]) {
      expect(readPlatformSettings({ [platform]: { ...choices, firstComment: value } }, [platform])).toEqual({ ok: false });
      expect(() => normalizePersistedPlatformSettings({ [platform]: { ...choices, firstComment: value } }, [platform]))
        .toThrow();
    }
    expect(readPlatformSettings({ [platform]: { ...choices, note: 'Song A' } }, [platform])).toEqual({ ok: false });
    expect(readPlatformSettings({ [platform]: { ...choices, first_comment: 'a' } }, [platform])).toEqual({ ok: false });
  });

  it.each(cases)('compares the %s first comment for replays and recovery', (platform, choices) => {
    const left = { [platform]: { ...choices, firstComment: 'Price 99' } };
    expect(arePlatformSettingsEqual(left, { [platform]: { ...choices, firstComment: ' Price 99 ' } }, [platform])).toBe(true);
    for (const right of [{ [platform]: { ...choices, firstComment: 'Price 98' } }, { [platform]: choices }]) {
      expect(arePlatformSettingsEqual(left, right, [platform])).toBe(false);
      expect(arePlatformSettingsEqual(right, left, [platform])).toBe(false);
    }
    expect(arePlatformSettingsEqual({ [platform]: { ...choices, firstComment: ' ' } }, { [platform]: choices }, [platform]))
      .toBe(true);
  });

  it('keeps the shapes of installed apps byte-for-byte stable', () => {
    for (const settings of [
      { TIKTOK: tikTokDirectPost }, { TIKTOK: { publishMode: 'INBOX_DRAFT' } }, { YOUTUBE_SHORTS: youtube },
      { THREADS: {} }, { THREADS: { topicTag: 'deals', caption: 'Mine' } }
    ]) {
      const platforms = Object.keys(settings) as Array<'TIKTOK' | 'YOUTUBE_SHORTS' | 'THREADS'>;
      expect(readPlatformSettings(settings, platforms)).toEqual({ ok: true, value: settings });
      expect(JSON.stringify(normalizePersistedPlatformSettings(settings, platforms))).toBe(JSON.stringify(settings));
    }
  });
});
