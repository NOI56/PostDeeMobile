import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

// Decides which CI jobs a pull request needs from its changed paths. The
// Backend API job hosts this decision and always runs itself (it reads Mobile
// assets and generated Dart files). Only one cut exists: when every changed
// file is under apps/api/ or is documentation, and at least one is under
// apps/api/, the Flutter Mobile job can be skipped, because no Mobile test or
// Mobile job step reads anything under apps/api/. Anything unexpected, such
// as no input, a non-canonical path or an error, answers mobile=true.
const RUN_MOBILE = 'mobile=true';
const SKIP_MOBILE = 'mobile=false';

// The documentation that the pull_request path filter in
// .github/workflows/ci.yml ignores, and the two docs that Mobile tests still
// read. A test keeps that filter equal to these lists.
export const IGNORED_DOCUMENTATION_PATTERNS = Object.freeze(['**.md', 'docs/**', '.agents/**', '.claude/skills/**']);
export const STILL_TESTED_FILES = Object.freeze(['apps/mobile/README.md', 'docs/STAGING.md']);

const patternMatcher = (pattern) => {
  if (pattern.startsWith('**') && !pattern.slice(2).includes('*')) {
    const suffix = pattern.slice(2);
    return (path) => path.endsWith(suffix);
  }
  if (pattern.endsWith('/**') && !pattern.slice(0, -3).includes('*')) {
    const prefix = pattern.slice(0, -2);
    return (path) => path.startsWith(prefix);
  }
  throw new Error(`Unsupported documentation pattern: ${pattern}`);
};
const documentationMatchers = IGNORED_DOCUMENTATION_PATTERNS.map(patternMatcher);

// A canonical git path: forward slashes only and no empty, "." or ".."
// segment (so no leading "/" or "./", no "//" and no trailing "/").
const isCanonicalPath = (path) =>
  typeof path === 'string' &&
  !path.includes('\\') &&
  path.split('/').every((segment) => segment !== '' && segment !== '.' && segment !== '..');

export const isApiPath = (path) => isCanonicalPath(path) && path.startsWith('apps/api/');

export const isDocumentationPath = (path) =>
  isCanonicalPath(path) &&
  !STILL_TESTED_FILES.includes(path) &&
  documentationMatchers.some((matches) => matches(path));

export const decideChangedAreas = (text) => {
  if (typeof text !== 'string') return RUN_MOBILE;
  const paths = text.split(/\r?\n/).filter((line) => line.trim() !== '');
  if (!paths.some(isApiPath)) return RUN_MOBILE;
  return paths.every((path) => isApiPath(path) || isDocumentationPath(path)) ? SKIP_MOBILE : RUN_MOBILE;
};

const readStandardInput = async () => {
  const chunks = [];
  for await (const chunk of process.stdin) chunks.push(chunk);
  return Buffer.concat(chunks).toString('utf8');
};

if (process.argv[1] && pathToFileURL(resolve(process.argv[1])).href === import.meta.url) {
  let decision = RUN_MOBILE;
  try {
    if (process.argv.length > 2) {
      process.stderr.write('Usage: git diff --name-only <base> <head> | node scripts/ci-changed-areas.mjs\n');
    } else {
      decision = decideChangedAreas(await readStandardInput());
    }
  } catch (error) {
    process.stderr.write(`${error?.message ?? error}\n`);
    decision = RUN_MOBILE;
  }
  process.stdout.write(`${decision}\n`);
}
