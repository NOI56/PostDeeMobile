import { randomUUID } from 'node:crypto';

// Saved channel setups ("channel presets") for the create-post flow. A preset
// ticks channels, picks the connected account per platform and fills only the
// reusable per-platform settings below. TikTok's per-clip choices (audience,
// interaction, branded content, AI content, confirmations), which TikTok's
// rules require for every post, and the YouTube title are deliberately not part
// of the shape. The three AI answers (YouTube AI-made media, Instagram and
// Facebook AI labels) may be remembered (2026-11-15) because the member sees
// them in the review and can change them before every post.
export const channelPresetPlatforms = [
  'TIKTOK',
  'YOUTUBE_SHORTS',
  'INSTAGRAM_REELS',
  'FACEBOOK_REELS',
  // Threads (2026-12-01): only the channel and account; the topic is chosen
  // for every post, so its settings are always {}.
  'THREADS',
  // Reminder platforms (2026-12-18, modules/reminders): only the channel and
  // account; the member posts by hand, so their settings are always {}.
  'INSTAGRAM_PERSONAL',
  'FACEBOOK_PROFILE',
  'FACEBOOK_GROUP'
] as const;

export type ChannelPresetPlatform = (typeof channelPresetPlatforms)[number];

export type ChannelPresetChannel =
  | {
      platform: 'TIKTOK';
      connectionId: string | null;
      settings: { mode: 'inboxDraft' | 'directPost' };
    }
  | {
      platform: 'YOUTUBE_SHORTS';
      connectionId: string | null;
      settings: {
        visibility: 'private' | 'unlisted' | 'public';
        madeForKids: boolean | null;
        // Absent on presets saved by older app builds; null means not answered.
        containsSyntheticMedia?: boolean | null;
      };
    }
  | {
      platform: 'INSTAGRAM_REELS';
      connectionId: string | null;
      settings: {
        shareToFeed: boolean;
        // Absent on presets saved by older app builds; null means not chosen.
        isAiGenerated?: boolean | null;
      };
    }
  | {
      platform: 'FACEBOOK_REELS';
      connectionId: string | null;
      settings: {
        mode: 'pageDraft' | 'publish' | null;
        // Absent on presets saved by older app builds; null means not chosen.
        isAiGenerated?: boolean | null;
      };
    }
  | {
      platform: 'THREADS' | 'INSTAGRAM_PERSONAL' | 'FACEBOOK_PROFILE' | 'FACEBOOK_GROUP';
      connectionId: string | null;
      settings: Record<string, never>;
    };

export type ChannelPreset = {
  id: string;
  name: string;
  channels: ChannelPresetChannel[];
  createdAt: string;
  updatedAt: string;
};

export type ChannelPresetInput = {
  name: string;
  channels: ChannelPresetChannel[];
};

// Same limit on every plan (3 since 2026-11-15, was 5). It only stops new
// creates: accounts that already hold more keep, list, update and delete them.
export const maxChannelPresetsPerOwner = 3;
// The list query reads past the limit so rows saved under the earlier limit of
// 5, or left over from a concurrent create race, stay visible (and deletable),
// but stays bounded.
export const channelPresetListQueryCap = 20;
export const channelPresetNameMaxCodePoints = 40;
export const channelPresetConnectionIdMaxLength = 256;
export const channelPresetMaxChannels = channelPresetPlatforms.length;

export type ChannelPresetStore = {
  // Oldest first, at most channelPresetListQueryCap rows.
  list: (filter: { userId: string }) => ChannelPreset[] | Promise<ChannelPreset[]>;
  count: (filter: { userId: string }) => number | Promise<number>;
  create: (input: ChannelPresetInput & { userId: string }) => ChannelPreset | Promise<ChannelPreset>;
  // Replaces name and channels of one preset owned by userId. Returns
  // undefined when it is missing or belongs to someone else.
  update: (
    input: ChannelPresetInput & { userId: string; presetId: string }
  ) => ChannelPreset | undefined | Promise<ChannelPreset | undefined>;
  // Deletes one preset owned by userId. Returns false when it is missing or
  // belongs to someone else.
  remove: (input: { userId: string; presetId: string }) => boolean | Promise<boolean>;
  // Hard-deletes every preset owned by userId. Used by account deletion.
  // Optional because the Prisma store relies on the User cascade instead.
  deleteAllForUser?: (userId: string) => Promise<void>;
};

type StoredChannelPreset = ChannelPreset & { userId: string };

const copyChannels = (channels: ChannelPresetChannel[]): ChannelPresetChannel[] =>
  channels.map((channel) => ({ ...channel, settings: { ...channel.settings } }) as ChannelPresetChannel);

const toResponse = ({ userId: _userId, ...preset }: StoredChannelPreset): ChannelPreset => ({
  ...preset,
  channels: copyChannels(preset.channels)
});

export const createChannelPresetStore = (
  { now = () => new Date() }: { now?: () => Date } = {}
): ChannelPresetStore => {
  // Insertion order is creation order, so the array is already oldest first.
  const presets: StoredChannelPreset[] = [];

  return {
    list: ({ userId }) =>
      presets
        .filter((preset) => preset.userId === userId)
        .slice(0, channelPresetListQueryCap)
        .map(toResponse),
    count: ({ userId }) => presets.filter((preset) => preset.userId === userId).length,
    create: (input) => {
      const timestamp = now().toISOString();
      const preset: StoredChannelPreset = {
        id: randomUUID(),
        userId: input.userId,
        name: input.name,
        channels: copyChannels(input.channels),
        createdAt: timestamp,
        updatedAt: timestamp
      };

      presets.push(preset);
      return toResponse(preset);
    },
    update: ({ userId, presetId, name, channels }) => {
      const preset = presets.find((candidate) => candidate.id === presetId && candidate.userId === userId);

      if (!preset) {
        return undefined;
      }

      preset.name = name;
      preset.channels = copyChannels(channels);
      preset.updatedAt = now().toISOString();
      return toResponse(preset);
    },
    remove: ({ userId, presetId }) => {
      const index = presets.findIndex((preset) => preset.id === presetId && preset.userId === userId);

      if (index === -1) {
        return false;
      }

      presets.splice(index, 1);
      return true;
    },
    deleteAllForUser: async (userId) => {
      for (let index = presets.length - 1; index >= 0; index -= 1) {
        if (presets[index].userId === userId) {
          presets.splice(index, 1);
        }
      }
    }
  };
};
