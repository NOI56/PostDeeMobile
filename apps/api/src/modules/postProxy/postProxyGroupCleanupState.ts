import type { PostProxyGroupCleanupReason } from '../socialConnections/socialConnectionStore.js';

// The BackgroundJobCursor row of the group cleanup sweep.
export const postProxyGroupCleanupCursorName = 'postproxy-group-cleanup';

export type PostProxyGroupCleanupEventAction = 'WARNED' | 'REMOVED';

export type PostProxyGroupCleanupEvent = {
  userId: string;
  setNumber: number;
  action: PostProxyGroupCleanupEventAction;
  reason: PostProxyGroupCleanupReason;
  // WARNED: the earliest deletion time announced.
  deleteAfter?: string;
  createdAt: string;
};

/**
 * What the group cleanup keeps outside the group rows: where the sweep
 * resumes after a restart (so a deploy does not start again at the first
 * owner) and one record per warning or removal for the admin console.
 */
export type PostProxyGroupCleanupStateStore = {
  // The last owner id a finished batch checked; undefined = from the start.
  readCursor: () => Promise<string | undefined>;
  writeCursor: (cursor: string | undefined) => Promise<void>;
  recordEvent: (event: PostProxyGroupCleanupEvent) => Promise<void>;
};

export const createInMemoryPostProxyGroupCleanupState = (): PostProxyGroupCleanupStateStore & {
  readonly events: PostProxyGroupCleanupEvent[];
} => {
  let cursor: string | undefined;
  const events: PostProxyGroupCleanupEvent[] = [];
  return {
    events,
    readCursor: async () => cursor,
    writeCursor: async (next) => { cursor = next; },
    recordEvent: async (event) => { events.push({ ...event }); }
  };
};

type PrismaGroupCleanupStateClient = {
  backgroundJobCursor: {
    findUnique: (args: { where: { name: string }; select: { cursor: true } }) => Promise<{ cursor: string | null } | null>;
    upsert: (args: {
      where: { name: string };
      create: { name: string; cursor: string | null };
      update: { cursor: string | null };
    }) => Promise<unknown>;
  };
  socialGroupCleanupEvent: {
    create: (args: { data: {
      userId: string; setNumber: number; action: string; reason: string; deleteAfter: Date | null; createdAt: Date;
    } }) => Promise<unknown>;
  };
};

export const createPrismaPostProxyGroupCleanupState = (
  prisma: PrismaGroupCleanupStateClient
): PostProxyGroupCleanupStateStore => ({
  readCursor: async () => (await prisma.backgroundJobCursor.findUnique({
    where: { name: postProxyGroupCleanupCursorName }, select: { cursor: true }
  }))?.cursor ?? undefined,
  writeCursor: async (cursor) => {
    await prisma.backgroundJobCursor.upsert({
      where: { name: postProxyGroupCleanupCursorName },
      create: { name: postProxyGroupCleanupCursorName, cursor: cursor ?? null },
      update: { cursor: cursor ?? null }
    });
  },
  recordEvent: async ({ userId, setNumber, action, reason, deleteAfter, createdAt }) => {
    await prisma.socialGroupCleanupEvent.create({ data: {
      userId, setNumber, action, reason, deleteAfter: deleteAfter ? new Date(deleteAfter) : null, createdAt: new Date(createdAt)
    } });
  }
});
