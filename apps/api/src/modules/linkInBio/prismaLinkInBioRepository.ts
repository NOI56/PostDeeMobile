import {
  type LinkInBioLink, type LinkInBioProfile, type LinkInBioStore,
  type PublishLinkInBioInput, changedElsewhereError, isAlreadyPublished, slugTakenError, LinkInBioError
} from './linkInBioStore.js';
import { createDefaultLinkInBioAppearance, normalizeStoredLinkInBioAppearance } from './linkInBioAppearance.js';
import {
  isReservedLinkInBioSlug,
  linkInBioSlugReservationMs,
  maxLinkInBioSlugReservationsPerOwner
} from './linkInBioSlugPolicy.js';

type PrismaLinkInBioProfile = {
  userId?: string;
  storeName: string;
  slug: string;
  links: unknown;
  appearance?: unknown;
  isPublished: boolean;
  publishedAt: Date | null;
  updatedAt: Date;
};
type ProfileData = Omit<PublishLinkInBioInput, 'userId'> & {
  isPublished: boolean; publishedAt: Date; updatedAt: Date;
};

type PrismaSlugReservation = {
  slug: string;
  ownerId: string | null;
  releasedAt: Date;
  reservedUntil: Date;
};
type SlugReservationData = Omit<PrismaSlugReservation, 'slug'>;

type PrismaLinkInBioTransaction = {
  linkInBioProfile: {
    findUnique: (args: { where: { userId: string } }) => Promise<PrismaLinkInBioProfile | null>;
    findFirst: {
      (args: { where: { slug: string; isPublished: true } }): Promise<PrismaLinkInBioProfile | null>;
      (args: { where: { slug: string }; select: { userId: true } }): Promise<{ userId: string } | null>;
    };
    create: (args: { data: ProfileData & { userId: string } }) => Promise<PrismaLinkInBioProfile>;
    upsert: (args: {
      where: { userId: string };
      create: ProfileData & { userId: string };
      update: ProfileData;
    }) => Promise<PrismaLinkInBioProfile>;
    updateMany: (args: {
      where: { userId: string };
      data: { isPublished: false; publishedAt: null; updatedAt: Date };
    } | {
      where: { userId: string; updatedAt: Date };
      data: { updatedAt: Date };
    }) => Promise<{ count: number }>;
    deleteMany: (args: { where: { userId: string } }) => Promise<{ count: number }>;
  };
  linkInBioSlugReservation: {
    findUnique: (args: { where: { slug: string } }) => Promise<PrismaSlugReservation | null>;
    findMany: (args: {
      where: { ownerId: string };
      orderBy: { releasedAt: 'desc' };
      skip: number;
      select: { slug: true };
    }) => Promise<Array<{ slug: string }>>;
    upsert: (args: {
      where: { slug: string };
      create: PrismaSlugReservation;
      update: SlugReservationData;
    }) => Promise<unknown>;
    updateMany: (args: {
      where: { ownerId: string };
      data: { ownerId: null };
    }) => Promise<{ count: number }>;
    deleteMany: (args: {
      where:
        | { slug: { in: string[] } }
        | { slug: string; OR: [{ reservedUntil: { lte: Date } }, { ownerId: string }] };
    }) => Promise<{ count: number }>;
  };
};

export type PrismaLinkInBioClient = PrismaLinkInBioTransaction & {
  $transaction: <T>(action: (transaction: PrismaLinkInBioTransaction) => Promise<T>,
    options?: { isolationLevel: 'Serializable' }) => Promise<T>;
};

const assertSlugClaimable = async (
  transaction: PrismaLinkInBioTransaction,
  { userId, slug, now }: { userId: string; slug: string; now: Date }
) => {
  if (isReservedLinkInBioSlug(slug)) throw slugTakenError();
  // Read the holder before the reservation. A rename commits the profile
  // change and the reservation together, so one of these two reads always
  // sees the slug as taken.
  if (await transaction.linkInBioProfile.findFirst({ where: { slug }, select: { userId: true } })) {
    throw slugTakenError();
  }
  const reservation = await transaction.linkInBioSlugReservation.findUnique({ where: { slug } });
  if (!reservation) return;
  if (reservation.ownerId !== userId && reservation.reservedUntil > now) throw slugTakenError();
  // Delete only while the row is still expired or the claimant's own. A rename
  // that re-reserved the slug after the read leaves nothing to delete, and the
  // claim then fails instead of removing that fresh reservation.
  const removed = await transaction.linkInBioSlugReservation.deleteMany({
    where: { slug, OR: [{ reservedUntil: { lte: now } }, { ownerId: userId }] }
  });
  if (removed.count === 0) throw slugTakenError();
};

const reserveReleasedSlug = async (
  transaction: PrismaLinkInBioTransaction,
  { ownerId, slug, now }: { ownerId: string | null; slug: string; now: Date }
) => {
  const data = { ownerId, releasedAt: now, reservedUntil: new Date(now.getTime() + linkInBioSlugReservationMs) };
  await transaction.linkInBioSlugReservation.upsert({ where: { slug }, create: { slug, ...data }, update: data });
  if (!ownerId) return;
  const surplus = await transaction.linkInBioSlugReservation.findMany({
    where: { ownerId }, orderBy: { releasedAt: 'desc' },
    skip: maxLinkInBioSlugReservationsPerOwner, select: { slug: true }
  });
  if (surplus.length > 0) {
    await transaction.linkInBioSlugReservation.deleteMany({
      where: { slug: { in: surplus.map((reservation) => reservation.slug) } }
    });
  }
};

const mapProfile = (profile: PrismaLinkInBioProfile | null): LinkInBioProfile | null => profile ? ({
  storeName: profile.storeName,
  slug: profile.slug,
  links: (profile.links as LinkInBioLink[]).map((link) => ({ ...link })),
  appearance: normalizeStoredLinkInBioAppearance(profile.appearance, profile.links as LinkInBioLink[]),
  isPublished: profile.isPublished,
  publishedAt: profile.publishedAt?.toISOString() ?? null,
  updatedAt: profile.updatedAt.toISOString(),
  publicPath: profile.isPublished ? `/p/${profile.slug}` : null
}) : null;

export const createPrismaLinkInBioRepository = ({
  prisma, now = () => new Date()
}: { prisma: PrismaLinkInBioClient; now?: () => Date }): LinkInBioStore => ({
  getForUser: async (userId) => mapProfile(await prisma.linkInBioProfile.findUnique({ where: { userId } })),
  getPublishedBySlug: async (slug) => mapProfile(await prisma.linkInBioProfile.findFirst({
    where: { slug, isPublished: true }
  })),
  getPublishedWithOwnerBySlug: async (slug) => {
    const row = await prisma.linkInBioProfile.findFirst({ where: { slug, isPublished: true } });
    return row ? { userId: row.userId ?? '', profile: mapProfile(row)! } : null;
  },
  publish: async ({ userId, ...input }, options) => {
    const timestamp = now();
    const data = { ...input, isPublished: true, publishedAt: timestamp, updatedAt: timestamp };
    const newPage = { userId, ...data, appearance: input.appearance ?? createDefaultLinkInBioAppearance() };
    const expected = options?.expectedUpdatedAt;
    const isRepeatOf = (row: PrismaLinkInBioProfile) => isAlreadyPublished(mapProfile(row)!, input);
    try {
      const mutation = async (transaction: PrismaLinkInBioTransaction) => {
        // This conditional write takes the row's lock: of two devices that
        // publish from the same copy, the second waits for the first and then
        // no longer matches. A later refusal rolls the claimed time back.
        const claimed = !expected || (await transaction.linkInBioProfile.updateMany({
          where: { userId, updatedAt: expected }, data: { updatedAt: timestamp }
        })).count > 0;
        const current = await transaction.linkInBioProfile.findUnique({ where: { userId } });
        if (!claimed || (expected === null && current)) {
          if (current && isRepeatOf(current)) return current;
          throw changedElsewhereError();
        }
        options?.validateCurrentAppearance?.(mapProfile(current));
        if (current?.slug !== input.slug) {
          await assertSlugClaimable(transaction, { userId, slug: input.slug, now: timestamp });
        }
        // A device that saw no page only inserts: an upsert would replace the
        // page another device makes at this moment.
        const profile = expected === null
          ? await transaction.linkInBioProfile.create({ data: newPage })
          : await transaction.linkInBioProfile.upsert({ where: { userId }, create: newPage, update: data });
        if (current && current.slug !== input.slug) {
          await reserveReleasedSlug(transaction, { ownerId: userId, slug: current.slug, now: timestamp });
        }
        return profile;
      };
      const profile = options?.validateCurrentAppearance
        ? await prisma.$transaction(mutation, { isolationLevel: 'Serializable' })
        : await prisma.$transaction(mutation);
      return mapProfile(profile)!;
    } catch (error) {
      const code = typeof error === 'object' && error !== null && 'code' in error ? error.code : undefined;
      if (code === 'P2034' && expected !== undefined) throw changedElsewhereError();
      if (code === 'P2034' && options?.validateCurrentAppearance) {
        throw new LinkInBioError(409, 'LINK_IN_BIO_APPEARANCE_CONFLICT', 'รูปแบบหน้าเว็บเปลี่ยนไป กรุณาโหลดข้อมูลล่าสุดก่อนเผยแพร่');
      }
      if (code !== 'P2002' && code !== 'LINK_IN_BIO_SLUG_TAKEN') throw error;
      if (expected === null) {
        // The name, or the owner's one page, was taken while this first page
        // was being made: by the owner's other device, or by another owner.
        const madeMeanwhile = await prisma.linkInBioProfile.findUnique({ where: { userId } });
        if (madeMeanwhile && isRepeatOf(madeMeanwhile)) return mapProfile(madeMeanwhile)!;
        if (madeMeanwhile) throw changedElsewhereError();
      }
      throw slugTakenError();
    }
  },
  unpublish: async (userId) => {
    await prisma.linkInBioProfile.updateMany({
      where: { userId }, data: { isPublished: false, publishedAt: null, updatedAt: now() }
    });
    return mapProfile(await prisma.linkInBioProfile.findUnique({ where: { userId } }));
  },
  deleteAllForUser: async (userId) => {
    await prisma.$transaction(async (transaction) => {
      const profile = await transaction.linkInBioProfile.findUnique({ where: { userId } });
      // Old links stay protected after deletion, but no reservation keeps the
      // deleted owner's id.
      await transaction.linkInBioSlugReservation.updateMany({ where: { ownerId: userId }, data: { ownerId: null } });
      if (profile) {
        await reserveReleasedSlug(transaction, { ownerId: null, slug: profile.slug, now: now() });
      }
      await transaction.linkInBioProfile.deleteMany({ where: { userId } });
    });
  }
});
