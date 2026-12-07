import { totalmem } from 'node:os';

/**
 * How many AI caption requests may hold clip media at once on this instance.
 * Unless AI_CAPTION_MAX_CONCURRENT is set, it follows the instance's memory
 * limit, so a bigger Render instance takes more captions after its restart
 * without a setting change (owner, 2026-11-28).
 */

// Measured 2026-11-28 (PR #352): a request with a 15 MB clip and ten frames
// holds about 80 MB while the primary and backup models both send it.
export const captionRequestMemoryBytes = 80 * 1024 * 1024;
// Left for the rest of the API: about 120 MB idle on Render plus room for
// other requests, posting and caches.
export const captionReservedMemoryBytes = 250 * 1024 * 1024;
// The former fixed default, kept when the memory limit cannot be read.
export const captionSlotsFallback = 3;
// The most slots one instance takes, sized or set (AI_CAPTION_MAX_CONCURRENT).
// Raised from 16 on 2026-12-07 (owner) so a bigger instance gets what its
// memory allows (2 GB 22, 4 GB 48) with no code change. 64 stays inside the
// Gemini Tier 1 quota of the Production project (4,000 requests and 4 M
// input tokens per minute per model; peak about 5,000-8,500 tokens per
// request): even if every caption were a 10 s Standard one, 64 slots send
// about 64 x 6 = 384 requests a minute, about 80% of what 4 M tokens carry.
export const captionSlotsMax = 64;

export type CaptionCapacity =
  | { slots: number; source: 'setting' }
  | { slots: number; source: 'memory'; memoryLimitMb: number }
  | { slots: number; source: 'fallback' };

export const readCaptionSlots = ({ configured, memoryLimitBytes }: {
  configured?: number;
  memoryLimitBytes?: number;
}): CaptionCapacity => {
  if (configured !== undefined) return { slots: configured, source: 'setting' };
  if (memoryLimitBytes === undefined) return { slots: captionSlotsFallback, source: 'fallback' };
  const fit = Math.floor((memoryLimitBytes - captionReservedMemoryBytes) / captionRequestMemoryBytes);
  return {
    slots: Math.min(captionSlotsMax, Math.max(1, fit)),
    source: 'memory',
    memoryLimitMb: Math.round(memoryLimitBytes / (1024 * 1024))
  };
};

/**
 * The memory limit the container gives this process (Render sets one per
 * instance type), or undefined when there is none or it cannot be read: Node
 * reports 0 without a limit, and an unlimited cgroup can report more than
 * the machine has.
 */
export const readContainerMemoryLimit = (deps: {
  constrainedMemory?: () => number | undefined;
  totalMemory?: () => number;
} = {}): number | undefined => {
  // A test may pass `constrainedMemory: undefined` for a Node without the call.
  const constrainedMemory = 'constrainedMemory' in deps
    ? deps.constrainedMemory
    : (process as { constrainedMemory?: () => number | undefined }).constrainedMemory?.bind(process);
  const totalMemory = deps.totalMemory ?? totalmem;
  try {
    const limit = constrainedMemory?.();
    if (typeof limit !== 'number' || !Number.isFinite(limit) || limit <= 0 || limit > totalMemory()) return undefined;
    return limit;
  } catch {
    return undefined;
  }
};
