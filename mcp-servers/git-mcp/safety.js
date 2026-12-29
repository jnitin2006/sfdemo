/**
 * Pure safety helpers for the Git MCP server (no side effects, unit-testable).
 */
'use strict';

const path = require('node:path');

// Hard-coded floor. Config can ADD to these lists but can never remove entries,
// so a tampered sdlc.config.json cannot weaken the guardrails.
const BASELINE_BLOCKED_STAGE_PATTERNS = Object.freeze([
  '.env',
  '.env.*',
  '*.key',
  '*.pem',
  '*.pfx',
  '*.p12',
  '*.jks',
  '*.keystore',
  '*.crt',
  '*.cer',
  'id_rsa*',
  'id_ed25519*',
  'id_ecdsa*',
  '.npmrc',
  '.netrc',
  'authurl.txt',
  'sfdx-auth*.json',
  'credentials*.json',
  'secrets*.json',
  '*.tfvars',
]);

const BASELINE_PROTECTED_BRANCHES = Object.freeze(['master', 'main', 'production', 'prod', 'release']);

function unionList(base, extra) {
  return Array.from(new Set([...base, ...(Array.isArray(extra) ? extra : [])]));
}

function assertSafeRefName(name, label = 'branch name') {
  const clean = String(name || '').trim();
  if (!clean) throw new Error(`${label} cannot be empty.`);
  if (clean.startsWith('-') || clean.includes('..') || clean.includes('@{') || /[\s~^:?*[\\\x00-\x1f]/.test(clean)) {
    throw new Error(`Invalid or unsafe ${label}: "${clean}".`);
  }
  return clean;
}

function matchesBlockedPattern(filePath, patterns) {
  const base = path.basename(filePath);
  const normalized = filePath.replace(/\\/g, '/');
  return patterns.some((pat) => {
    const regexStr =
      '^' +
      pat
        .replace(/[.+^${}()|[\]\\]/g, '\\$&')
        .replace(/\*/g, '.*') +
      '$';
    const re = new RegExp(regexStr, 'i');
    return re.test(base) || re.test(normalized);
  });
}

/**
 * Validate an explicit list of files to stage. Rejects globs / pathspec magic, absolute paths,
 * traversal outside the repo, .git internals and anything matching the blocked patterns.
 * Callers MUST also pass --literal-pathspecs to git so nothing is expanded.
 */
function validateStagePaths(files, projectRoot, blockedPatterns) {
  if (!Array.isArray(files) || files.length === 0) {
    throw new Error('Explicit list of files is required to stage.');
  }
  const root = path.resolve(projectRoot);
  const cleaned = [];
  for (const f of files) {
    if (typeof f !== 'string' || !f.trim()) throw new Error('Every file path must be a non-empty string.');
    const p = f.trim();
    if (/[*?[\]]/.test(p) || p.startsWith(':')) {
      throw new Error(`Refusing glob/pathspec pattern "${p}". Stage explicit file paths only.`);
    }
    if (path.isAbsolute(p) || /^[A-Za-z]:/.test(p)) {
      throw new Error(`Refusing absolute path "${p}". Use paths relative to the repository root.`);
    }
    const resolved = path.resolve(root, p);
    const rel = path.relative(root, resolved);
    if (!rel || rel.startsWith('..') || path.isAbsolute(rel)) {
      throw new Error(`Refusing path outside the repository: "${p}".`);
    }
    const relPosix = rel.replace(/\\/g, '/');
    if (relPosix === '.git' || relPosix.startsWith('.git/')) {
      throw new Error(`Refusing to stage git internals: "${p}".`);
    }
    if (matchesBlockedPattern(relPosix, blockedPatterns)) {
      throw new Error(`Refusing to stage blocked secret/sensitive file: ${relPosix}`);
    }
    cleaned.push(relPosix);
  }
  return cleaned;
}

module.exports = {
  BASELINE_BLOCKED_STAGE_PATTERNS,
  BASELINE_PROTECTED_BRANCHES,
  unionList,
  assertSafeRefName,
  matchesBlockedPattern,
  validateStagePaths,
};
