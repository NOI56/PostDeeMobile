import { describe, expect, it, vi } from 'vitest';

import type { OwnerOperationAdminDelegate } from './ownerOperationReview.js';
import { ownerOperationsUsage, parseOwnerOperationsArguments, runOwnerOperationsCli } from './ownerOperationsCli.js';

const now = new Date('2026-12-03T12:00:00.000Z');
const minutesAgo = (minutes: number) => new Date(now.getTime() - minutes * 60_000);

const createFixture = () => {
  const rows = [
    { id: 'a-old', ownerId: 'owner-a', startedAt: minutesAgo(600) },
    { id: 'a-running', ownerId: 'owner-a', startedAt: minutesAgo(3) },
    { id: 'b-old', ownerId: 'owner-b', startedAt: minutesAgo(150) }
  ];
  const statuses: Record<string, 'ACTIVE' | 'DELETING'> = { 'owner-a': 'DELETING', 'owner-b': 'ACTIVE' };
  const matches = (row: (typeof rows)[number], where: { ownerId?: string; startedAt: { lt: Date } }) =>
    (where.ownerId === undefined || row.ownerId === where.ownerId) && row.startedAt < where.startedAt.lt;
  const delegate: OwnerOperationAdminDelegate = {
    findMany: vi.fn(async ({ where }) => rows.filter((row) => matches(row, where))
      .sort((left, right) => left.startedAt.getTime() - right.startedAt.getTime())
      .map((row) => ({ ownerId: row.ownerId, startedAt: row.startedAt, owner: { status: statuses[row.ownerId] } }))),
    deleteMany: vi.fn(async ({ where }) => {
      const removed = rows.filter((row) => matches(row, where));
      for (const row of removed) rows.splice(rows.indexOf(row), 1);
      return { count: removed.length };
    })
  };
  const close = vi.fn(async () => undefined);
  const openClient = vi.fn(() => ({ delegate, close }));
  const out: string[] = [];
  const err: string[] = [];
  const run = (argv: string[], { withDatabase = true } = {}) =>
    runOwnerOperationsCli({
      argv, databaseUrl: withDatabase ? 'postgresql://operator:secret@db.example.test:5432/postdee' : undefined,
      openClient, now: () => now,
      out: (line) => out.push(line), err: (line) => err.push(line)
    });
  return { rows, delegate, close, openClient, out, err, run };
};

describe('owner-operations arguments', () => {
  it.each([[[]], [['help']], [['--help']], [['-h']]])('shows help for %j', (argv) => {
    expect(parseOwnerOperationsArguments(argv)).toEqual({ ok: true, command: { kind: 'help' } });
  });

  it.each([
    [['list'], { kind: 'list', olderThanMinutes: 120 }],
    [['list', '--older-than-minutes', '180'], { kind: 'list', olderThanMinutes: 180 }],
    [['list', '--older-than-minutes=1440'], { kind: 'list', olderThanMinutes: 1440 }],
    [['release', '--owner', 'firebase-uid-1', '--confirm'], { kind: 'release', ownerId: 'firebase-uid-1', olderThanMinutes: 120 }],
    [['release', '--confirm', '--owner=firebase-uid-1', '--older-than-minutes', '600'],
      { kind: 'release', ownerId: 'firebase-uid-1', olderThanMinutes: 600 }]
  ])('accepts %j', (argv, command) => {
    expect(parseOwnerOperationsArguments(argv)).toEqual({ ok: true, command });
  });

  it.each([
    [['remove'], 'Unknown command'],
    [['list', '--older-than-minutes', '60'], 'at least 120'],
    [['list', '--older-than-minutes', '119'], 'at least 120'],
    [['list', '--older-than-minutes', '150.5'], 'whole number'],
    [['list', '--older-than-minutes', '-200'], 'whole number'],
    [['list', '--older-than-minutes', 'abc'], 'whole number'],
    [['list', '--older-than-minutes'], 'needs a value'],
    [['list', '--older-than-minutes', '200', '--older-than-minutes', '300'], 'more than once'],
    [['list', '--owner', 'owner-a'], 'Unknown option'],
    [['list', '--confirm'], 'Unknown option'],
    [['release', '--confirm'], 'needs --owner'],
    [['release', '--owner', '--confirm'], 'needs a value'],
    [['release', '--owner=', '--confirm'], 'needs a value'],
    [['release', '--owner', 'owner a', '--confirm'], 'not valid'],
    [['release', '--owner', 'x'.repeat(129), '--confirm'], 'not valid'],
    [['release', '--owner', 'owner-a'], 'add --confirm'],
    [['release', '--owner', 'owner-a', '--confirm=yes'], 'Unknown option'],
    [['release', '--owner', 'owner-a', '--older-than-minutes', '30', '--confirm'], 'at least 120']
  ])('refuses %j', (argv, message) => {
    const result = parseOwnerOperationsArguments(argv);
    expect(result.ok).toBe(false);
    expect(result.ok ? '' : result.error).toContain(message);
  });
});

describe('owner-operations command', () => {
  it('prints help without touching the database', async () => {
    const fixture = createFixture();
    await expect(fixture.run(['--help'], { withDatabase: false })).resolves.toBe(0);
    expect(fixture.out).toEqual([ownerOperationsUsage]);
    expect(fixture.openClient).not.toHaveBeenCalled();
  });

  it('lists one line per owner with old rows and shows only the database host', async () => {
    const fixture = createFixture();
    await expect(fixture.run(['list'])).resolves.toBe(0);
    expect(fixture.out).toEqual([
      `owner-a\trows=1\toldest=${minutesAgo(600).toISOString()}\tstate=DELETING`,
      `owner-b\trows=1\toldest=${minutesAgo(150).toISOString()}\tstate=ACTIVE`
    ]);
    expect(fixture.err).toEqual(['Database host: db.example.test']);
    expect(fixture.err.join('\n')).not.toContain('secret');
    expect(fixture.delegate.deleteMany).not.toHaveBeenCalled();
    expect(fixture.close).toHaveBeenCalledOnce();
    expect(fixture.rows).toHaveLength(3);
  });

  it('says so when no owner has old rows', async () => {
    const fixture = createFixture();
    await expect(fixture.run(['list', '--older-than-minutes', '6000'])).resolves.toBe(0);
    expect(fixture.out).toEqual(['No owner holds operation rows older than 6000 minutes.']);
  });

  it('refuses a release without --confirm before opening the database', async () => {
    const fixture = createFixture();
    await expect(fixture.run(['release', '--owner', 'owner-a'])).resolves.toBe(2);
    expect(fixture.err[0]).toContain('Nothing was released');
    expect(fixture.openClient).not.toHaveBeenCalled();
    expect(fixture.rows).toHaveLength(3);
  });

  it('releases only that owner\'s old rows and reports the count', async () => {
    const fixture = createFixture();
    await expect(fixture.run(['release', '--owner', 'owner-a', '--confirm'])).resolves.toBe(0);
    expect(fixture.rows.map(({ id }) => id)).toEqual(['a-running', 'b-old']);
    expect(fixture.out[0]).toBe('Released 1 operation row(s) older than 120 minutes for owner-a.');
    expect(fixture.close).toHaveBeenCalledOnce();
  });

  it('needs DATABASE_URL for a database command', async () => {
    const fixture = createFixture();
    await expect(fixture.run(['list'], { withDatabase: false })).resolves.toBe(2);
    expect(fixture.err[0]).toContain('DATABASE_URL');
    expect(fixture.openClient).not.toHaveBeenCalled();
  });

  it('reports a database failure with exit code 1 and masks URL credentials', async () => {
    const fixture = createFixture();
    vi.mocked(fixture.delegate.findMany).mockRejectedValueOnce(
      new Error('\nInvalid invocation\n\nCannot reach postgresql://operator:secret@db.example.test:5432/postdee\n'));
    await expect(fixture.run(['list'])).resolves.toBe(1);
    expect(fixture.err.at(-1)).toBe('owner-operations list failed: Error: Cannot reach postgresql://***@db.example.test:5432/postdee');
    expect(fixture.close).toHaveBeenCalledOnce();
    const missingTable = Object.assign(new Error('\nInvalid `findMany()` invocation\nThe table does not exist.'), {
      name: 'PrismaClientKnownRequestError', code: 'P2021'
    });
    vi.mocked(fixture.delegate.deleteMany).mockRejectedValueOnce(missingTable);
    await expect(fixture.run(['release', '--owner', 'owner-a', '--confirm'])).resolves.toBe(1);
    expect(fixture.err.at(-1)).toBe('owner-operations release failed: PrismaClientKnownRequestError P2021: The table does not exist.');
    expect(fixture.rows).toHaveLength(3);
  });
});
