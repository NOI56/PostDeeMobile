import {
  listStaleOwnerOperations,
  releaseStaleOwnerOperations,
  staleOwnerOperationMinutes,
  type OwnerOperationAdminDelegate
} from './ownerOperationReview.js';

// Operator tool behind `npm run owner-operations` (scripts/owner-operations.ts).
// A retained owner operation row means a provider outcome was unknown; it
// blocks account deletion until an operator confirms that work is settled.

export const ownerOperationsUsage = [
  'Usage: npm run owner-operations -- <command> [options]',
  '',
  'Commands:',
  '  list [--older-than-minutes N]',
  '      Read only. One line per owner holding owner operation rows older than',
  `      N minutes (default and minimum ${staleOwnerOperationMinutes}): owner id, row count, oldest`,
  '      start time (UTC) and account state (ACTIVE, DELETING or DELETED).',
  '  release --owner <owner id> [--older-than-minutes N] --confirm',
  '      Deletes only that owner\'s rows older than N minutes (default and',
  `      minimum ${staleOwnerOperationMinutes}) and prints how many it removed. First check that`,
  '      none of that owner\'s posts or connections is still being processed.',
  '',
  'Reads DATABASE_URL from the environment; .env files are not read.'
].join('\n');

export type OwnerOperationsCommand =
  | { kind: 'help' }
  | { kind: 'list'; olderThanMinutes: number }
  | { kind: 'release'; ownerId: string; olderThanMinutes: number };

type ParseResult = { ok: true; command: OwnerOperationsCommand } | { ok: false; error: string };

const maxOwnerIdLength = 128;
// eslint-disable-next-line no-control-regex
const ownerIdForbidden = /[\s\u0000-\u001f\u007f]/;

const readOption = (argv: string[], index: number, name: string) => {
  const argument = argv[index];
  if (argument.startsWith(`${name}=`)) return { value: argument.slice(name.length + 1), next: index };
  return { value: argv[index + 1], next: index + 1 };
};

export const parseOwnerOperationsArguments = (argv: string[]): ParseResult => {
  const [command, ...rest] = argv;
  if (command === undefined || command === 'help' || command === '--help' || command === '-h') {
    return { ok: true, command: { kind: 'help' } };
  }
  if (command !== 'list' && command !== 'release') return { ok: false, error: `Unknown command: ${command}` };

  let olderThan: string | undefined;
  let ownerId: string | undefined;
  let confirmed = false;
  for (let index = 0; index < rest.length; index += 1) {
    const argument = rest[index];
    const name = argument.split('=', 1)[0];
    if (name === '--older-than-minutes' || (name === '--owner' && command === 'release')) {
      if ((name === '--owner' ? ownerId : olderThan) !== undefined) return { ok: false, error: `${name} is given more than once.` };
      const { value, next } = readOption(rest, index, name);
      if (value === undefined || value === '' || value.startsWith('--')) return { ok: false, error: `${name} needs a value.` };
      if (name === '--owner') ownerId = value; else olderThan = value;
      index = next;
    } else if (argument === '--confirm' && command === 'release') {
      confirmed = true;
    } else {
      return { ok: false, error: `Unknown option for ${command}: ${argument}` };
    }
  }

  const olderThanMinutes = olderThan === undefined ? staleOwnerOperationMinutes : Number(olderThan);
  if (olderThan !== undefined && !/^\d+$/.test(olderThan)) {
    return { ok: false, error: '--older-than-minutes must be a whole number of minutes.' };
  }
  if (!Number.isSafeInteger(olderThanMinutes) || olderThanMinutes < staleOwnerOperationMinutes) {
    return { ok: false, error: `--older-than-minutes must be at least ${staleOwnerOperationMinutes}: younger rows may still be running.` };
  }
  if (command === 'list') return { ok: true, command: { kind: 'list', olderThanMinutes } };

  if (ownerId === undefined) return { ok: false, error: 'release needs --owner <owner id>.' };
  if (ownerId.length > maxOwnerIdLength || ownerIdForbidden.test(ownerId)) {
    return { ok: false, error: 'The owner id is not valid.' };
  }
  if (!confirmed) {
    return { ok: false, error: 'Nothing was released: add --confirm after checking that this owner has no work still running.' };
  }
  return { ok: true, command: { kind: 'release', ownerId, olderThanMinutes } };
};

export type OwnerOperationsCliDependencies = {
  argv: string[];
  databaseUrl: string | undefined;
  // Opened only for a valid list or release command.
  openClient: (databaseUrl: string) => { delegate: OwnerOperationAdminDelegate; close: () => Promise<void> };
  now?: () => Date;
  out: (line: string) => void;
  err: (line: string) => void;
};

const readDatabaseHost = (databaseUrl: string) => {
  try { return new URL(databaseUrl).hostname || undefined; } catch { return undefined; }
};

// One line for the operator's terminal, with any URL credentials masked.
// Prisma puts the cause (such as a missing table) on the last line.
const describeFailure = (error: unknown) => {
  if (!(error instanceof Error)) return 'Error';
  const code = 'code' in error && typeof error.code === 'string' ? ` ${error.code}` : '';
  const lines = error.message.split('\n').map((line) => line.trim()).filter(Boolean);
  const cause = (lines.at(-1) ?? '').replace(/\/\/[^\s/@]*@/g, '//***@').slice(0, 300);
  return `${error.name}${code}: ${cause}`;
};

/** Runs one command and returns the process exit code: 0 done, 1 failed, 2 usage. */
export const runOwnerOperationsCli = async ({
  argv, databaseUrl, openClient, now = () => new Date(), out, err
}: OwnerOperationsCliDependencies): Promise<number> => {
  const parsed = parseOwnerOperationsArguments(argv);
  if (!parsed.ok) {
    err(parsed.error);
    err(ownerOperationsUsage);
    return 2;
  }
  const { command } = parsed;
  if (command.kind === 'help') {
    out(ownerOperationsUsage);
    return 0;
  }
  if (!databaseUrl) {
    err('Set DATABASE_URL to the database to check (Staging or Production) and run again.');
    return 2;
  }

  // The host only, never credentials, so the operator sees which database this is.
  const host = readDatabaseHost(databaseUrl);
  if (host) err(`Database host: ${host}`);
  let client: ReturnType<OwnerOperationsCliDependencies['openClient']> | undefined;
  try {
    client = openClient(databaseUrl);
    if (command.kind === 'list') {
      const owners = await listStaleOwnerOperations(client.delegate, {
        now: now(), olderThanMinutes: command.olderThanMinutes
      });
      if (owners.length === 0) out(`No owner holds operation rows older than ${command.olderThanMinutes} minutes.`);
      for (const owner of owners) {
        out(`${owner.ownerId}\trows=${owner.count}\toldest=${owner.oldestStartedAt.toISOString()}\tstate=${owner.ownerStatus}`);
      }
      return 0;
    }

    const released = await releaseStaleOwnerOperations(client.delegate, {
      ownerId: command.ownerId, now: now(), olderThanMinutes: command.olderThanMinutes
    });
    out(`Released ${released} operation row(s) older than ${command.olderThanMinutes} minutes for ${command.ownerId}.`);
    if (released > 0) {
      out('If this owner was deleting the account, they can delete it again in the app, or an owner can finish it from the admin console.');
    }
    return 0;
  } catch (error) {
    err(`owner-operations ${command.kind} failed: ${describeFailure(error)}`);
    return 1;
  } finally {
    // A failed disconnect never changes what the command already did.
    await client?.close().catch(() => undefined);
  }
};
