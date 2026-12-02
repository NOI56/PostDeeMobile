// Storage for internal member notes. Each add or delete writes the note change
// and its action log row together: one transaction in PostgreSQL, one
// synchronous step in memory.
import { Prisma, type PrismaClient } from '@prisma/client';
import { createMemoryAdminActionLog, writeAdminActionRow, type AdminActionEntry, type MemoryAdminActionLog } from './adminActionLog.js';
import { adminNoteLimit, noteErrors, sameNoteIntent, type AdminNote, type AdminNoteAdd, type AdminNoteDelete,
  type AdminNotesStore } from './adminNotes.js';

export type MemoryAdminNotesStore = AdminNotesStore & {
  /** Live number of notes on a member (for the local preview). */
  count: (userId: string) => number;
};

const addEntry = (input: AdminNoteAdd): AdminActionEntry => ({ id: `note-add:${input.id}`, actorId: input.authorId,
  kind: 'MEMBER_NOTE_ADD', targetUserId: input.userId, detail: { noteId: input.id } });
const deleteEntry = (input: AdminNoteDelete, noteAuthorId: string): AdminActionEntry => ({ id: `note-delete:${input.id}`,
  actorId: input.actorId, kind: 'MEMBER_NOTE_DELETE', targetUserId: input.userId, detail: { noteId: input.id, noteAuthorId } });
const assertCanDelete = (note: { authorId: string } | null | undefined, input: AdminNoteDelete) => {
  if (!note) throw noteErrors.notFound();
  if (!input.asOwner && note.authorId !== input.actorId) throw noteErrors.forbidden();
};

export const createMemoryAdminNotesStore = ({ now = () => new Date(), actionLog = createMemoryAdminActionLog({ now }) }:
  { now?: () => Date; actionLog?: MemoryAdminActionLog } = {}): MemoryAdminNotesStore => {
  const notes = new Map<string, AdminNote>();
  const ofMember = (userId: string) => [...notes.values()].filter(note => note.userId === userId);
  return {
    count: userId => ofMember(userId).length,
    list: async userId => structuredClone(ofMember(userId)
      .sort((a, b) => b.createdAt.localeCompare(a.createdAt) || (a.id < b.id ? 1 : a.id > b.id ? -1 : 0))),
    add: async input => {
      const stored = notes.get(input.id);
      if (stored) {
        if (!sameNoteIntent(stored, input)) throw noteErrors.conflict();
        return structuredClone(stored);
      }
      if (ofMember(input.userId).length >= adminNoteLimit) throw noteErrors.limit();
      const note: AdminNote = { ...input, createdAt: now().toISOString() };
      // The log write validates first; when it throws, the note is not stored either.
      actionLog.append(addEntry(input));
      notes.set(note.id, note);
      return structuredClone(note);
    },
    delete: async input => {
      const note = notes.get(input.id);
      assertCanDelete(note?.userId === input.userId ? note : null, input);
      actionLog.append(deleteEntry(input, note!.authorId));
      notes.delete(input.id);
    }
  };
};

const noteJson = (row: { id: string; userId: string; authorId: string; body: string; createdAt: Date }): AdminNote =>
  ({ id: row.id, userId: row.userId, authorId: row.authorId, body: row.body, createdAt: row.createdAt.toISOString() });
const isKnown = (error: unknown, code: string) => error instanceof Prisma.PrismaClientKnownRequestError && error.code === code;
const transactionOptions = { maxWait: 5000, timeout: 10000 };

export const createPrismaAdminNotesStore = (prisma: PrismaClient, now: () => Date = () => new Date()): AdminNotesStore => ({
  list: async userId => (await prisma.adminMemberNote.findMany({ where: { userId }, orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
    take: adminNoteLimit })).map(noteJson),
  add: async input => {
    try {
      return await prisma.$transaction(async tx => {
        // Adds for one member wait for each other here, so the count below
        // sees every committed note and two concurrent adds cannot both pass
        // the 100-note check. The lock is keyed by a 32-bit hash of the member
        // id: a collision only makes two members' adds wait for each other.
        // Residual race: a writer that bypasses this store (no lock) could
        // still push a member past 100; nothing else inserts notes.
        await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtext(${`admin-member-note:${input.userId}`}))`;
        const stored = await tx.adminMemberNote.findUnique({ where: { id: input.id } });
        if (stored) {
          const note = noteJson(stored);
          if (!sameNoteIntent(note, input)) throw noteErrors.conflict();
          return note;
        }
        if (await tx.adminMemberNote.count({ where: { userId: input.userId } }) >= adminNoteLimit) throw noteErrors.limit();
        const createdAt = now();
        const created = await tx.adminMemberNote.create({ data: { ...input, createdAt } });
        await writeAdminActionRow(tx, addEntry(input), createdAt);
        return noteJson(created);
      }, transactionOptions);
    } catch (error) {
      if (isKnown(error, 'P2003')) throw noteErrors.memberNotFound();
      // The same id is being added for another member at this moment.
      if (isKnown(error, 'P2002')) throw noteErrors.conflict();
      throw error;
    }
  },
  delete: input => prisma.$transaction(async tx => {
    const note = await tx.adminMemberNote.findFirst({ where: { id: input.id, userId: input.userId }, select: { authorId: true } });
    assertCanDelete(note, input);
    const { count } = await tx.adminMemberNote.deleteMany({ where: { id: input.id, userId: input.userId } });
    if (count !== 1) throw noteErrors.notFound();
    await writeAdminActionRow(tx, deleteEntry(input, note!.authorId), now());
  }, transactionOptions)
});
