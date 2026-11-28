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
// The most AI_CAPTION_MAX_CONCURRENT accepts.
export const captionSlotsMax = 16;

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
