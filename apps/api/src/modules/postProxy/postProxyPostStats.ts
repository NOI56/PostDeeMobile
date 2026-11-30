/**
 * PostProxy post stats (`GET /api/posts/stats?post_ids=`), read for post
 * stats on Home (POST_STATS_SYNC). The answer holds every stats snapshot
 * PostProxy recorded for up to 50 posts:
 *
 *   { "data": { "<post id>": { "platforms": [ { "profile_id", "platform",
 *     "records": [ { "stats": {...}, "raw_stats": {...} | null,
 *     "recorded_at": "ISO" } ] } ] } } }
 *
 * `stats` uses PostProxy's normalized names (`impressions`, `likes`,
 * `comments`, `shares`, `saved`, ...), `raw_stats` the platform's own names
 * (null for snapshots recorded before 2026-07-20). Only whole, non-negative
 * numbers are kept; anything else is dropped, never guessed.
 */

export const maxPostProxyStatsPostIds = 50;

export type PostProxyStatsValues = Record<string, number>;

export type PostProxyStatsRecord = {
  stats: PostProxyStatsValues;
  rawStats: PostProxyStatsValues | null;
  recordedAt: string;
};

export type PostProxyPostStatsPlatform = {
  platform: string;
  profileId?: string;
  // Oldest first (PostProxy orders by recorded_at; sorted again here).
  records: PostProxyStatsRecord[];
};

export type PostProxyPostStats = {
  postId: string;
  platforms: PostProxyPostStatsPlatform[];
};

const readRecord = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;

const readString = (value: unknown): string | undefined =>
  typeof value === 'string' && value.trim() ? value.trim() : undefined;

const readStatsValues = (value: unknown): PostProxyStatsValues | undefined => {
  const record = readRecord(value);
  if (!record) return undefined;
  const values: PostProxyStatsValues = {};
  for (const [name, entry] of Object.entries(record)) {
    // Fractional values (rates, watch times) are not counters.
    if (typeof entry === 'number' && Number.isSafeInteger(entry) && entry >= 0) values[name] = entry;
  }
  return values;
};

/**
 * Parses the stats answer. Returns undefined when its shape is not the
 * documented one (the caller reports `bad_response`). Malformed snapshots
 * inside an otherwise valid answer are skipped.
 */
export const parsePostProxyPostStats = (payload: unknown): PostProxyPostStats[] | undefined => {
  const data = readRecord(readRecord(payload)?.data);
  if (!data) return undefined;
  const posts: PostProxyPostStats[] = [];
  for (const [postId, entry] of Object.entries(data)) {
    const id = readString(postId);
    const item = readRecord(entry);
    if (!id || !item) return undefined;
    if (item.platforms !== undefined && !Array.isArray(item.platforms)) return undefined;
    const platforms: PostProxyPostStatsPlatform[] = [];
    for (const platformEntry of (item.platforms ?? []) as unknown[]) {
      const platformRecord = readRecord(platformEntry);
      const platform = readString(platformRecord?.platform);
      if (!platformRecord || !platform) return undefined;
      if (platformRecord.records !== undefined && !Array.isArray(platformRecord.records)) return undefined;
      const records: PostProxyStatsRecord[] = [];
      for (const recordEntry of (platformRecord.records ?? []) as unknown[]) {
        const record = readRecord(recordEntry);
        const recordedAt = readString(record?.recorded_at);
        const stats = readStatsValues(record?.stats);
        if (!record || !recordedAt || Number.isNaN(Date.parse(recordedAt)) || !stats) continue;
        records.push({
          stats,
          rawStats: readStatsValues(record.raw_stats) ?? null,
          recordedAt: new Date(Date.parse(recordedAt)).toISOString()
        });
      }
      records.sort((left, right) => Date.parse(left.recordedAt) - Date.parse(right.recordedAt));
      const profileId = readString(platformRecord.profile_id);
      platforms.push({ platform, ...(profileId !== undefined ? { profileId } : {}), records });
    }
    posts.push({ postId: id, platforms });
  }
  return posts;
};
