import { readdir, readFile } from 'node:fs/promises';
import { join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

import { monitoringOperations, sanitizeSentryEvent } from './sentryMonitoring.js';

const sourceRoot = fileURLToPath(new URL('..', import.meta.url));

const sourceFiles = async (): Promise<string[]> =>
  (await readdir(sourceRoot, { recursive: true, withFileTypes: true }))
    .filter((entry) => entry.isFile() && entry.name.endsWith('.ts') && !entry.name.endsWith('.test.ts'))
    .map((entry) => join(entry.parentPath, entry.name));

// Audit run-4 finding ต9: operations missing from the allow-list lost their
// tag in Sentry, which made those errors hard to sort.
describe('Sentry operation tags', () => {
  // Reading the ~300 source files takes well under a second alone, but longer
  // than the default 5 s limit while other test runs and builds keep the disk
  // busy; the files are read in parallel and given their own limit.
  it('lists every dotted operation name the API reports', async () => {
    const missing: string[] = [];
    const files = await sourceFiles();
    expect(files.length).toBeGreaterThan(100);
    const texts = await Promise.all(files.map((file) => readFile(file, 'utf8')));
    for (const [index, file] of files.entries()) {
      const text = texts[index]!;
      for (const match of text.matchAll(/operation: '([a-zA-Z]+(?:\.[a-zA-Z]+)+)'/g)) {
        if (!monitoringOperations.has(match[1]!)) missing.push(`${relative(sourceRoot, file)}: ${match[1]}`);
      }
      // Plan sales callers pass their operation name as an argument.
      for (const match of text.matchAll(/'(billing\.planSales\.[a-zA-Z]+)'/g)) {
        if (!monitoringOperations.has(match[1]!)) missing.push(`${relative(sourceRoot, file)}: ${match[1]}`);
      }
    }
    expect(missing).toEqual([]);
  }, 30_000);

  // The group cleanup builds these names from the client method that failed, so
  // the scan above cannot see them.
  it.each(['listProfiles', 'getProfileGroup', 'deleteProfileGroup'])(
    'lists the group cleanup step %s', (step) => {
      expect(monitoringOperations.has(`postproxy.groupCleanup.${step}`)).toBe(true);
    });

  it('keeps a listed operation and still drops an unknown one', () => {
    const event = (operation: string) => sanitizeSentryEvent({
      type: undefined, tags: { operation }
    } as Parameters<typeof sanitizeSentryEvent>[0]);
    expect(event('postproxy.settle')?.tags).toMatchObject({ operation: 'postproxy.settle' });
    expect(event('account.deletionReview')?.tags).toMatchObject({ operation: 'account.deletionReview' });
    expect(event('owner user@example.com')?.tags?.operation).toBeUndefined();
  });
});
