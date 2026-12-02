// Internal notes administrators write about a member, shown in the member
// drawer of the admin console. Never returned to members; removed with the
// account. Adding or deleting a note writes an action log row in the same
// transaction (adminNotesStore.ts).
import type { AdminConsoleConfig } from './adminConfig.js';
import { AdminError } from './trialAccess.js';

export const adminNoteLimit = 100;
export const adminNoteBodyLimit = 1000;
export type AdminNote = { id: string; userId: string; authorId: string; body: string; createdAt: string };
export type AdminNoteAdd = { id: string; userId: string; authorId: string; body: string };
export type AdminNoteDelete = { id: string; userId: string; actorId: string; asOwner: boolean };
export type AdminNotesStore = {
  /** Every note of the member, newest first (createdAt desc, id desc). */
  list: (userId: string) => Promise<AdminNote[]>;
  /**
   * Adds a note and its MEMBER_NOTE_ADD log row together. The same id with the
   * same member, author and body returns the stored note (replay); with
   * anything else ADMIN_REQUEST_CONFLICT. ADMIN_NOTE_LIMIT at 100 notes;
   * ADMIN_MEMBER_NOT_FOUND when the member does not exist.
   */
  add: (input: AdminNoteAdd) => Promise<AdminNote>;
  /** Removes a note for good with its MEMBER_NOTE_DELETE log row. ADMIN_NOTE_NOT_FOUND / ADMIN_NOTE_FORBIDDEN. */
  delete: (input: AdminNoteDelete) => Promise<void>;
};

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
// Every control character except the line break, plus DEL and the C1 range.
// eslint-disable-next-line no-control-regex -- rejects control characters in a note
const noteControlPattern = /[\x00-\x09\x0b-\x1f\x7f-\x9f]/;
export const noteErrors = {
  invalid: () => new AdminError('ADMIN_NOTE_INVALID', 400),
  filter: () => new AdminError('ADMIN_FILTER_INVALID', 400),
  memberNotFound: () => new AdminError('ADMIN_MEMBER_NOT_FOUND', 404),
  notFound: () => new AdminError('ADMIN_NOTE_NOT_FOUND', 404),
  forbidden: () => new AdminError('ADMIN_NOTE_FORBIDDEN', 403),
  limit: () => new AdminError('ADMIN_NOTE_LIMIT', 409),
  conflict: () => new AdminError('ADMIN_REQUEST_CONFLICT', 409)
};

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);
const onlyKeys = (body: Record<string, unknown>, keys: string[]) => Object.keys(body).every(key => keys.includes(key));
const readUserId = (value: unknown, fail: () => AdminError) => {
  if (typeof value !== 'string' || !value || value.length > 128) throw fail();
  return value;
};
const readNoteId = (value: unknown, fail: () => AdminError) => {
  if (typeof value !== 'string' || !uuidPattern.test(value)) throw fail();
  return value.toLowerCase();
};

/** Normalizes CRLF to LF, trims, and accepts 1 to 1,000 characters without control characters other than a line break. */
export const readNoteBody = (value: unknown): string => {
  if (typeof value !== 'string' || value.length > adminNoteBodyLimit * 4) throw noteErrors.invalid();
  const body = value.replace(/\r\n/g, '\n').trim();
  // Counted in code points, like the database's char_length check.
  const length = [...body].length;
  if (length < 1 || length > adminNoteBodyLimit || noteControlPattern.test(body)) throw noteErrors.invalid();
  return body;
};
export const readNotesListBody = (body: unknown) => {
  if (!isPlainBody(body) || !onlyKeys(body, ['userId'])) throw noteErrors.filter();
  return { userId: readUserId(body.userId, noteErrors.filter) };
};
export const readNoteAddBody = (body: unknown) => {
  if (!isPlainBody(body) || !onlyKeys(body, ['id', 'userId', 'body'])) throw noteErrors.invalid();
  return { id: readNoteId(body.id, noteErrors.invalid), userId: readUserId(body.userId, noteErrors.invalid), body: readNoteBody(body.body) };
};
export const readNoteDeleteBody = (body: unknown) => {
  if (!isPlainBody(body) || !onlyKeys(body, ['id', 'userId'])) throw noteErrors.filter();
  return { id: readNoteId(body.id, noteErrors.filter), userId: readUserId(body.userId, noteErrors.filter) };
};

export const sameNoteIntent = (note: AdminNote, input: AdminNoteAdd) =>
  note.userId === input.userId && note.authorId === input.authorId && note.body === input.body;

/** The administrator role of a UID from the configured lists; null when it is no longer an administrator. */
export const adminRoleOf = (config: Pick<AdminConsoleConfig, 'ownerUids' | 'viewerUids'>, uid: string): 'OWNER' | 'VIEWER' | null =>
  config.ownerUids.includes(uid) ? 'OWNER' : config.viewerUids.includes(uid) ? 'VIEWER' : null;
