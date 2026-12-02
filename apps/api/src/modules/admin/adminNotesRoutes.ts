// Internal member notes under /admin/api/notes, for owners and viewers. A
// viewer may delete only their own notes; an owner may delete any note.
import type { Response } from 'express';
import type { AdminApiContext, AdminApiExtension } from './adminExtensions.js';
import { adminNoteLimit, adminRoleOf, noteErrors, readNoteAddBody, readNoteDeleteBody, readNotesListBody,
  type AdminNote, type AdminNotesStore } from './adminNotes.js';

const noteJson = (context: AdminApiContext, res: Response, note: AdminNote) => {
  const callerId = context.actor(res).id;
  return { id: note.id, body: note.body, createdAt: note.createdAt,
    author: { id: note.authorId, role: adminRoleOf(context.config, note.authorId), you: note.authorId === callerId },
    canDelete: context.role(res) === 'OWNER' || note.authorId === callerId };
};

export const createAdminNotesExtension = ({ store }: { store: AdminNotesStore }): AdminApiExtension => (api, context) => {
  const assertMember = async (userId: string) => {
    if (!await context.data.member(userId)) throw noteErrors.memberNotFound();
  };
  api.post('/notes/list', async (req, res) => {
    try {
      const { userId } = readNotesListBody(req.body);
      await assertMember(userId);
      const notes = await store.list(userId);
      res.json({ notes: notes.map(note => noteJson(context, res, note)), limit: adminNoteLimit, checkedAt: context.now().toISOString() });
    } catch (error) { context.fail(res, error, 'ADMIN_NOTES_UNAVAILABLE'); }
  });
  api.post('/notes/add', async (req, res) => {
    try {
      const input = readNoteAddBody(req.body);
      await assertMember(input.userId);
      const note = await store.add({ ...input, authorId: context.actor(res).id });
      res.json({ status: 'ok', note: noteJson(context, res, note) });
    } catch (error) { context.fail(res, error, 'ADMIN_NOTES_UNAVAILABLE'); }
  });
  api.post('/notes/delete', async (req, res) => {
    try {
      const input = readNoteDeleteBody(req.body);
      await store.delete({ ...input, actorId: context.actor(res).id, asOwner: context.role(res) === 'OWNER' });
      res.json({ status: 'ok' });
    } catch (error) { context.fail(res, error, 'ADMIN_NOTES_UNAVAILABLE'); }
  });
};
