import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import {
  IGNORED_DOCUMENTATION_PATTERNS,
  STILL_TESTED_FILES,
  decideChangedAreas,
  isApiPath,
  isDocumentationPath,
} from './ci-changed-areas.mjs';

const script = fileURLToPath(new URL('./ci-changed-areas.mjs', import.meta.url));
const runCli = (input) => spawnSync(process.execPath, [script], { input, encoding: 'utf8' });

// Reads the quoted list items under "  pull_request:" / "    paths:".
const readPullRequestPaths = (workflow) => {
  const lines = workflow.split(/\r?\n/);
  const trigger = lines.indexOf('  pull_request:');
  assert.notEqual(trigger, -1, 'ci.yml has a pull_request trigger');
  assert.equal(lines[trigger + 1], '    paths:', 'pull_request starts with its paths list');
  const paths = [];
  for (const line of lines.slice(trigger + 2)) {
    const item = /^ {6}- "([^"]*)"$/.exec(line);
    if (!item) break;
    paths.push(item[1]);
  }
  return paths;
};

test('the ci.yml pull_request path filter matches the documentation the script treats as neutral', async () => {
  const workflow = await readFile(new URL('../.github/workflows/ci.yml', import.meta.url), 'utf8');
  assert.deepEqual(readPullRequestPaths(workflow), [
    '**',
    '.github/**',
    ...IGNORED_DOCUMENTATION_PATTERNS.map((pattern) => `!${pattern}`),
    ...STILL_TESTED_FILES,
  ]);
  assert.deepEqual([...IGNORED_DOCUMENTATION_PATTERNS], ['**.md', 'docs/**', '.agents/**', '.claude/skills/**']);
  assert.deepEqual([...STILL_TESTED_FILES], ['apps/mobile/README.md', 'docs/STAGING.md']);
});

test('a pull request that changes only API files skips Flutter Mobile', () => {
  assert.equal(decideChangedAreas('apps/api/src/app.ts\napps/api/package.json\napps/api/README.md\n'), 'mobile=false');
});

test('API changes plus documentation skip Flutter Mobile', () => {
  for (const doc of [
    'API.md',
    'docs/history/API-history.md',
    'docs/RENDER_ENVIRONMENT_KEYS.txt',
    '.agents/skills/x/SKILL.md',
    '.agents/skills/postdee-dev/references/project-map.md',
    '.claude/skills/x/SKILL.md',
    'apps/api/README.md',
  ]) {
    assert.equal(decideChangedAreas(`apps/api/src/app.ts\n${doc}\n`), 'mobile=false', doc);
  }
});

test('API changes combined with a file Mobile needs run Flutter Mobile', () => {
  for (const other of [
    'apps/mobile/lib/main.dart',
    'apps/mobile/README.md',
    'docs/STAGING.md',
    'shared/profile-templates.json',
    '.github/workflows/ci.yml',
    '.claude/settings.json',
    'scripts/prepare_staging_ci_defines.py',
    'scripts/ci-changed-areas.mjs',
    'API.MD',
  ]) {
    assert.equal(decideChangedAreas(`apps/api/src/app.ts\n${other}\n`), 'mobile=true', other);
  }
});

test('documentation without any API path runs Flutter Mobile', () => {
  for (const input of ['API.md\n', 'docs/history/API-history.md\n.agents/skills/x/SKILL.md\n', 'docs/STAGING.md\n', 'apps/mobile/README.md\n']) {
    assert.equal(decideChangedAreas(input), 'mobile=true', input);
  }
});

test('Mobile-only changes run Flutter Mobile', () => {
  assert.equal(decideChangedAreas('apps/mobile/lib/main.dart\napps/mobile/test/widget_test.dart\n'), 'mobile=true');
});

test('empty or blank input runs Flutter Mobile', () => {
  for (const input of ['', '\n', '\r\n', '   \n\n']) {
    assert.equal(decideChangedAreas(input), 'mobile=true', JSON.stringify(input));
  }
});

test('non-text input runs Flutter Mobile', () => {
  for (const input of [undefined, null, 42, ['apps/api/src/app.ts']]) {
    assert.equal(decideChangedAreas(input), 'mobile=true', String(input));
  }
});

test('Windows line endings are accepted for API-only lists', () => {
  assert.equal(decideChangedAreas('apps/api/src/app.ts\r\nAPI.md\r\n'), 'mobile=false');
});

test('odd or non-canonical API paths are never treated as API', () => {
  for (const path of [
    './apps/api/src/app.ts',
    'apps\\api\\src\\app.ts',
    'apps/api\\src\\app.ts',
    '/apps/api/src/app.ts',
    'apps//api/src/app.ts',
    'apps/api//src/app.ts',
    'apps/api/./src/app.ts',
    'apps/api/../mobile/lib/main.dart',
    'Apps/api/src/app.ts',
    'APPS/API/src/app.ts',
    ' apps/api/src/app.ts',
    '"apps/api/src/\\346\\226\\207.ts"',
    'apps/api/',
    'apps/api',
  ]) {
    assert.equal(isApiPath(path), false, path);
    assert.equal(decideChangedAreas(`apps/api/src/app.ts\n${path}\n`), 'mobile=true', path);
  }
});

test('odd or non-canonical documentation paths are never treated as documentation', () => {
  for (const path of [
    'docs/../apps/mobile/lib/main.dart',
    './API.md',
    '/API.md',
    'docs//x.md',
    'docs\\history\\API-history.md',
    '.agents/skills/../../apps/mobile/lib/main.dart',
    'Docs/x.txt',
    'docs/',
    'API.md/',
  ]) {
    assert.equal(isDocumentationPath(path), false, path);
    assert.equal(decideChangedAreas(`apps/api/src/app.ts\n${path}\n`), 'mobile=true', path);
  }
});

test('the two docs that Mobile tests read are not documentation here', () => {
  for (const path of STILL_TESTED_FILES) assert.equal(isDocumentationPath(path), false, path);
});

test('sibling names that only start with apps/api are not under apps/api/', () => {
  for (const path of ['apps/api-extra/x', 'apps/apiary.ts', 'apps/apis/x.ts']) {
    assert.equal(isApiPath(path), false, path);
    assert.equal(decideChangedAreas(`${path}\n`), 'mobile=true', path);
  }
  assert.equal(isApiPath('apps/api.md'), false);
  assert.equal(decideChangedAreas('apps/api.md\n'), 'mobile=true');
});

test('the CLI prints one decision line for API-only, mixed and empty input', () => {
  for (const [input, expected] of [
    ['apps/api/src/app.ts\napps/api/prisma/schema.prisma\nAPI.md\n', 'mobile=false'],
    ['apps/api/src/app.ts\napps/mobile/lib/main.dart\n', 'mobile=true'],
    ['', 'mobile=true'],
  ]) {
    const result = runCli(input);
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stdout, `${expected}\n`, JSON.stringify(input));
  }
});

test('the CLI answers mobile=true when given unexpected arguments', () => {
  const result = spawnSync(process.execPath, [script, '--unexpected'], { input: 'apps/api/src/app.ts\n', encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(result.stdout, 'mobile=true\n');
});
