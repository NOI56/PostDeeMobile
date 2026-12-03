import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';

import { monitoringOperations, sanitizeSentryEvent } from './sentryMonitoring.js';

const sourceRoot = fileURLToPath(new URL('..', import.meta.url));

const sourceFiles = (directory: string): string[] => readdirSync(directory).flatMap((name) => {
  const path = join(directory, name);
  if (statSync(path).isDirectory()) return sourceFiles(path);
  return path.endsWith('.ts') && !path.endsWith('.test.ts') ? [path] : [];
});

// Audit run-4 finding ต9: operations missing from the allow-list lost their
// tag in Sentry, which made those errors hard to sort.
describe('Sentry operation tags', () => {
  it('lists every dotted operation name the API reports', () => {
    const missing: string[] = [];
    for (const file of sourceFiles(sourceRoot)) {
      const text = readFileSync(file, 'utf8');
      for (const match of text.matchAll(/operation: '([a-zA-Z]+(?:\.[a-zA-Z]+)+)'/g)) {
        if (!monitoringOperations.has(match[1]!)) missing.push(`${relative(sourceRoot, file)}: ${match[1]}`);
      }
      // Plan sales callers pass their operation name as an argument.
      for (const match of text.matchAll(/'(billing\.planSales\.[a-zA-Z]+)'/g)) {
        if (!monitoringOperations.has(match[1]!)) missing.push(`${relative(sourceRoot, file)}: ${match[1]}`);
      }
    }
    expect(missing).toEqual([]);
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
