import {
  readReminderText,
  reminderTextMaxLengths,
  type PlatformSettings,
  type ReminderTextKey
} from '../posts/platformSettings.js';
import type { Platform } from '../posts/postStore.js';
import { isReminderPlatform } from './reminderChannels.js';

/**
 * PATCH /posts/:id/caption edits of a reminder post's first comment and
 * note to self (2026-12-17). Each optional body field is a string or null:
 * it is written to every reminder platform of the post, and null or an empty
 * text after trimming removes it. A value that is not a string or null, is
 * too long, or is sent for a post without a reminder platform is refused
 * with the field's 400 code.
 */
export type ReminderTextEditsResult =
  | {
      ok: true;
      // Whether the body named either field (a settings edit to store).
      hasEdits: boolean;
      // Writes the edits into a normalized copy of the post's settings.
      apply: (platformSettings: PlatformSettings) => void;
    }
  | { ok: false; code: 'INVALID_FIRST_COMMENT' | 'INVALID_REMINDER_NOTE'; message: string };

const editableFields: ReadonlyArray<{
  key: ReminderTextKey;
  code: 'INVALID_FIRST_COMMENT' | 'INVALID_REMINDER_NOTE';
  message: string;
}> = [
  {
    key: 'firstComment',
    code: 'INVALID_FIRST_COMMENT',
    message: `firstComment must be a string of at most ${reminderTextMaxLengths.firstComment} characters or null, on a post to reminder channels`
  },
  {
    key: 'note',
    code: 'INVALID_REMINDER_NOTE',
    message: `note must be a string of at most ${reminderTextMaxLengths.note} characters or null, on a post to reminder channels`
  }
];

export const readReminderTextEdits = (
  body: unknown,
  platforms: readonly Platform[]
): ReminderTextEditsResult => {
  const fields = typeof body === 'object' && body !== null ? body as Record<string, unknown> : {};
  const reminderPlatforms = platforms.filter(isReminderPlatform);
  const edits: Array<{ key: ReminderTextKey; value?: string }> = [];
  for (const { key, code, message } of editableFields) {
    const raw = fields[key];
    if (raw === undefined) continue;
    const text = raw === null ? { ok: true as const } : readReminderText(raw, reminderTextMaxLengths[key]);
    if (!text.ok || reminderPlatforms.length === 0) return { ok: false, code, message };
    edits.push({ key, ...(text.value !== undefined ? { value: text.value } : {}) });
  }
  return {
    ok: true,
    hasEdits: edits.length > 0,
    apply: (platformSettings) => {
      if (edits.length === 0) return;
      for (const platform of reminderPlatforms) {
        const settings = { ...platformSettings[platform] };
        for (const { key, value } of edits) {
          if (value === undefined) delete settings[key];
          else settings[key] = value;
        }
        platformSettings[platform] = settings;
      }
    }
  };
};
