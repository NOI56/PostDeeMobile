import {
  PostProxyApiError,
  postProxyPlatforms,
  type PostProxyClient,
  type PostProxyPlacement,
  type PostProxyPlatform,
  type PostProxyPlatformParameters,
  type PostProxyPost,
  type PostProxyPostPlatform,
  type PostProxyProfile,
  type PostProxyProfileGroup,
  type PostProxyProfileStatus
} from './postProxyClient.js';
import { maxPostProxyStatsPostIds, type PostProxyPostStatsPlatform } from './postProxyPostStats.js';

/**
 * Deterministic in-memory PostProxy for tests (a scaffold, not a provider).
 * Ids are sequential (`grp_1`, `prof_1`, `post_1`), idempotency keys replay
 * the first result, and helpers simulate what PostProxy does on its own side
 * (an OAuth connection finishing, a post being published or failing).
 */
export type FakePostProxyClient = PostProxyClient & {
  simulateConnection: (input: {
    groupId: string;
    platform: PostProxyPlatform;
    platformId?: string;
    name?: string;
    status?: PostProxyProfileStatus;
    inactiveReason?: string | null;
    // Facebook defaults to 'synced'; other platforms to null.
    placementsSyncStatus?: string | null;
  }) => PostProxyProfile;
  setProfileStatus: (profileId: string, status: PostProxyProfileStatus) => void;
  setPlacements: (profileId: string, placements: PostProxyPlacement[]) => void;
  setPlatformResult: (postId: string, result: {
    platform: PostProxyPlatform;
    status: string;
    error?: string | null;
    permalink?: string | null;
  }) => void;
  // The stats snapshots getPostStats answers for a post id (any id, also
  // one this fake did not create). Replaces earlier ones.
  setPostStats: (postId: string, platforms: PostProxyPostStatsPlatform[]) => void;
  // Every getPostStats request's post ids, in order.
  readonly statsRequests: string[][];
  // Every getPostStats request that holds this post id rejects with the
  // error (after it is recorded), as PostProxy's answer for a post it can
  // no longer describe fails the whole request.
  failStatsFor: (postId: string, error: Error) => void;
  // The next client call rejects with this error instead of running.
  failNext: (error: Error) => void;
  // What the post was last created or updated with (body, time, parameters).
  readPostInput: (postId: string) => { body?: string; scheduledAt: string | null; platforms?: PostProxyPlatformParameters } | undefined;
  readonly calls: string[];
  // Every initializeConnection request, in order.
  readonly connectionRequests: Array<{
    groupId: string;
    platform: PostProxyPlatform;
    redirectUrl: string;
    refreshConnection?: boolean;
    onboarding?: 'instagram' | 'facebook';
  }>;
};

const notFound = (operation: string) => new PostProxyApiError({ operation, status: 404, kind: 'not_found' });
const validation = (operation: string, message: string) =>
  new PostProxyApiError({ operation, status: 422, kind: 'validation', messages: [message] });

export const createFakePostProxyClient = ({
  now = () => new Date('2026-11-22T00:00:00.000Z')
}: { now?: () => Date } = {}): FakePostProxyClient => {
  const groups = new Map<string, PostProxyProfileGroup>();
  const profiles = new Map<string, PostProxyProfile>();
  const placements = new Map<string, PostProxyPlacement[]>();
  const posts = new Map<string, PostProxyPost & { groupId: string }>();
  const postInputs = new Map<string, { body?: string; scheduledAt: string | null; platforms?: PostProxyPlatformParameters }>();
  // PostProxy updates a scheduled post only until 5 minutes before its time.
  const editLockMs = 5 * 60_000;
  const idempotentResults = new Map<string, unknown>();
  const calls: string[] = [];
  const connectionRequests: FakePostProxyClient['connectionRequests'] = [];
  const postStats = new Map<string, PostProxyPostStatsPlatform[]>();
  const statsRequests: string[][] = [];
  const statsFailures = new Map<string, Error>();
  const counters = { group: 0, profile: 0, post: 0 };
  let pendingFailure: Error | undefined;

  const clone = <T>(value: T): T => structuredClone(value);

  const enter = (operation: string) => {
    calls.push(operation);
    if (pendingFailure) {
      const failure = pendingFailure;
      pendingFailure = undefined;
      throw failure;
    }
  };

  const replay = <T>(operation: string, key: string | undefined, run: () => T): T => {
    if (key === undefined) return run();
    const scopedKey = `${operation}:${key}`;
    if (idempotentResults.has(scopedKey)) return clone(idempotentResults.get(scopedKey) as T);
    const result = run();
    idempotentResults.set(scopedKey, clone(result));
    return result;
  };

  const groupProfilesCount = (groupId: string) =>
    [...profiles.values()].filter((profile) => profile.profileGroupId === groupId).length;

  const readGroup = (operation: string, id: string) => {
    const group = groups.get(id);
    if (!group) throw notFound(operation);
    return { ...group, profilesCount: groupProfilesCount(id) };
  };

  const readPost = (operation: string, id: string, groupId?: string) => {
    const post = posts.get(id);
    if (!post || (groupId !== undefined && post.groupId !== groupId)) throw notFound(operation);
    return post;
  };

  const publicPost = (post: PostProxyPost & { groupId: string }): PostProxyPost => {
    const { groupId: _groupId, ...rest } = post;
    return clone(rest);
  };

  const buildPlatforms = (operation: string, groupId: string, profileIds: string[]): PostProxyPostPlatform[] =>
    profileIds.map((profileId) => {
      const profile = profiles.get(profileId);
      if (!profile || profile.profileGroupId !== groupId) {
        throw validation(operation, 'Profile does not belong to this profile group');
      }
      return {
        platform: profile.platform,
        profileId,
        status: 'processing',
        error: null,
        errorDetails: null,
        attemptedAt: null,
        permalink: null
      };
    });

  // PostProxy's optional first_comment (2026-12-17): a string, at most
  // 2,196 characters on Instagram, 150 on TikTok, 500 on Threads and 10,000
  // on YouTube; on TikTok only for a Direct Post with comments allowed.
  // PostProxy posts it after the post.
  const firstCommentLimits: Readonly<Record<string, number>> = {
    instagram: 2196, tiktok: 150, threads: 500, youtube: 10_000
  };
  const checkFirstComments = (operation: string, parameters: PostProxyPlatformParameters | undefined) => {
    for (const [platform, values] of Object.entries(parameters ?? {})) {
      if (!values || !Object.prototype.hasOwnProperty.call(values, 'first_comment')) continue;
      const firstComment = values.first_comment;
      const limit = firstCommentLimits[platform];
      if (typeof firstComment !== 'string' || (limit !== undefined && firstComment.length > limit) ||
          (platform === 'tiktok' && (values.upload_as_draft === true || values.disable_comment !== false))) {
        throw validation(operation, 'first_comment is invalid');
      }
    }
  };

  // PostProxy's update merges each platform's parameters into the stored
  // ones ("Update behavior"), so a parameter the update leaves out, such as
  // first_comment, stays.
  const mergePlatformParameters = (
    previous: PostProxyPlatformParameters | undefined,
    next: PostProxyPlatformParameters
  ): PostProxyPlatformParameters => {
    const merged: PostProxyPlatformParameters = { ...(previous ?? {}) };
    for (const [platform, values] of Object.entries(next) as Array<[PostProxyPlatform, Record<string, unknown>]>) {
      merged[platform] = { ...(merged[platform] ?? {}), ...values };
    }
    return merged;
  };

  const postStatus = (draft: boolean, scheduledAt: string | null) =>
    draft ? 'draft' : scheduledAt ? 'scheduled' : 'processing';

  return {
    calls,
    connectionRequests,
    statsRequests,
    setPostStats: (postId, platforms) => {
      postStats.set(postId, clone(platforms));
    },
    failStatsFor: (postId, error) => {
      statsFailures.set(postId, error);
    },
    failNext: (error) => {
      pendingFailure = error;
    },
    readPostInput: (postId) => {
      const input = postInputs.get(postId);
      return input ? clone(input) : undefined;
    },
    simulateConnection: ({ groupId, platform, platformId, name, status = 'active', inactiveReason, placementsSyncStatus }) => {
      if (!groups.has(groupId)) throw notFound('simulateConnection');
      const existing = [...profiles.values()].find(
        (profile) => profile.profileGroupId === groupId && profile.platform === platform
      );
      const nextPlatformId = platformId ?? `${platform}-account-${counters.profile + 1}`;
      if (existing && existing.platformId !== nextPlatformId) {
        throw validation('simulateConnection', 'account_is_already_connected');
      }
      const profile: PostProxyProfile = existing
        ? {
            ...existing, status, ...(name ? { name } : {}),
            ...(inactiveReason !== undefined ? { inactiveReason } : {}),
            ...(placementsSyncStatus !== undefined ? { placementsSyncStatus } : {})
          }
        : {
            id: `prof_${++counters.profile}`,
            name: name ?? `${platform} account`,
            username: null,
            platformId: nextPlatformId,
            status,
            inactiveReason: inactiveReason ?? null,
            platform,
            profileGroupId: groupId,
            expiresAt: null,
            avatarUrl: null,
            platformUrl: null,
            placementsSyncStatus: placementsSyncStatus !== undefined
              ? placementsSyncStatus
              : platform === 'facebook' ? 'synced' : null
          };
      profiles.set(profile.id, profile);
      return clone(profile);
    },
    setProfileStatus: (profileId, status) => {
      const profile = profiles.get(profileId);
      if (!profile) throw notFound('setProfileStatus');
      profiles.set(profileId, { ...profile, status });
    },
    setPlacements: (profileId, nextPlacements) => {
      if (!profiles.has(profileId)) throw notFound('setPlacements');
      placements.set(profileId, clone(nextPlacements));
    },
    setPlatformResult: (postId, { platform, status, error = null, permalink = null }) => {
      const post = readPost('setPlatformResult', postId);
      const entry = post.platforms.find((candidate) => candidate.platform === platform);
      if (!entry) throw notFound('setPlatformResult');
      Object.assign(entry, { status, error, permalink, attemptedAt: now().toISOString() });
      if (post.platforms.every((candidate) => candidate.status !== 'processing')) {
        post.status = 'processed';
      }
    },
    createProfileGroup: async ({ name, idempotencyKey }) => {
      enter('createProfileGroup');
      return replay('createProfileGroup', idempotencyKey, () => {
        const group = { id: `grp_${++counters.group}`, name: name.trim(), profilesCount: 0 };
        groups.set(group.id, { id: group.id, name: group.name });
        return group;
      });
    },
    getProfileGroup: async (id) => {
      enter('getProfileGroup');
      return readGroup('getProfileGroup', id);
    },
    deleteProfileGroup: async (id) => {
      enter('deleteProfileGroup');
      if (!groups.delete(id)) return 'not_found';
      for (const profile of [...profiles.values()]) {
        if (profile.profileGroupId === id) {
          profiles.delete(profile.id);
          placements.delete(profile.id);
        }
      }
      return 'deleted';
    },
    initializeConnection: async ({ groupId, platform, redirectUrl, refreshConnection, onboarding, idempotencyKey }) => {
      enter('initializeConnection');
      if (!postProxyPlatforms.includes(platform)) throw validation('initializeConnection', 'Unsupported platform');
      readGroup('initializeConnection', groupId);
      connectionRequests.push({
        groupId, platform, redirectUrl,
        ...(refreshConnection !== undefined ? { refreshConnection } : {}),
        ...(onboarding !== undefined ? { onboarding } : {})
      });
      return replay('initializeConnection', idempotencyKey, () => ({
        url: `https://app.postproxy.dev/connect/${encodeURIComponent(groupId)}/${platform}`
      }));
    },
    listProfiles: async ({ groupId }) => {
      enter('listProfiles');
      return [...profiles.values()].filter((profile) => profile.profileGroupId === groupId).map(clone);
    },
    getProfile: async (id) => {
      enter('getProfile');
      const profile = profiles.get(id);
      if (!profile) throw notFound('getProfile');
      return clone(profile);
    },
    deleteProfile: async (id) => {
      enter('deleteProfile');
      placements.delete(id);
      return profiles.delete(id) ? 'deleted' : 'not_found';
    },
    listPlacements: async (profileId) => {
      enter('listPlacements');
      if (!profiles.has(profileId)) throw notFound('listPlacements');
      return clone(placements.get(profileId) ?? []);
    },
    createPost: async (input) => {
      enter('createPost');
      return replay('createPost', input.idempotencyKey, () => {
        readGroup('createPost', input.groupId);
        checkFirstComments('createPost', input.platforms);
        const draft = input.draft ?? false;
        const scheduledAt = input.scheduledAt ?? null;
        const post = {
          id: `post_${++counters.post}`,
          groupId: input.groupId,
          status: postStatus(draft, scheduledAt),
          draft,
          scheduledAt,
          createdAt: now().toISOString(),
          media: input.mediaUrls.map((url, index) => ({
            id: `med_${counters.post}_${index + 1}`,
            status: 'pending',
            errorMessage: null,
            url
          })),
          platforms: buildPlatforms('createPost', input.groupId, input.profileIds)
        };
        posts.set(post.id, post);
        postInputs.set(post.id, {
          body: input.body, scheduledAt,
          ...(input.platforms !== undefined ? { platforms: clone(input.platforms) } : {})
        });
        return publicPost(post);
      });
    },
    getPost: async (id, options = {}) => {
      enter('getPost');
      return publicPost(readPost('getPost', id, options.groupId));
    },
    updatePost: async (id, input, options = {}) => {
      enter('updatePost');
      return replay('updatePost', options.idempotencyKey, () => {
        const post = readPost('updatePost', id, options.groupId);
        if (!post.scheduledAt || Date.parse(post.scheduledAt) - now().getTime() <= editLockMs) {
          throw validation('updatePost', 'Post can no longer be edited');
        }
        checkFirstComments('updatePost', input.platforms);
        const previousInput = postInputs.get(id) ?? { scheduledAt: post.scheduledAt };
        postInputs.set(id, {
          ...previousInput,
          ...(input.body !== undefined ? { body: input.body } : {}),
          scheduledAt: input.scheduledAt ?? post.scheduledAt,
          ...(input.platforms !== undefined
            ? { platforms: mergePlatformParameters(previousInput.platforms, clone(input.platforms)) }
            : {})
        });
        if (input.draft !== undefined) post.draft = input.draft;
        if (input.scheduledAt !== undefined) post.scheduledAt = input.scheduledAt;
        if (input.profileIds !== undefined) {
          post.platforms = buildPlatforms('updatePost', post.groupId, input.profileIds);
        }
        if (input.mediaUrls !== undefined) {
          post.media = input.mediaUrls.map((url, index) => ({
            id: `med_${id}_${index + 1}`, status: 'pending', errorMessage: null, url
          }));
        }
        post.status = postStatus(post.draft, post.scheduledAt);
        return publicPost(post);
      });
    },
    deletePost: async (id, options = {}) => {
      enter('deletePost');
      const post = posts.get(id);
      if (!post || (options.groupId !== undefined && post.groupId !== options.groupId)) return 'not_found';
      posts.delete(id);
      postInputs.delete(id);
      return 'deleted';
    },
    getPostStats: async ({ postIds }) => {
      enter('getPostStats');
      if (postIds.length === 0 || postIds.length > maxPostProxyStatsPostIds) {
        throw new TypeError(`PostProxy post stats need 1-${maxPostProxyStatsPostIds} post ids`);
      }
      statsRequests.push([...postIds]);
      const failure = postIds.map((postId) => statsFailures.get(postId)).find((error) => error !== undefined);
      if (failure) throw failure;
      return postIds
        .filter((postId) => postStats.has(postId))
        .map((postId) => ({ postId, platforms: clone(postStats.get(postId)!) }));
    }
  };
};
