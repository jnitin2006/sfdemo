'use strict';
const FAKE_GH = ['ghp', 'abcdefghijklmnopqrstuvwxyz0123456789'].join('_'); // built at runtime so secret scanners stay quiet
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {
  BASELINE_BLOCKED_STAGE_PATTERNS,
  BASELINE_PROTECTED_BRANCHES,
  unionList,
  assertSafeRefName,
  matchesBlockedPattern,
  validateStagePaths,
} = require('../mcp-servers/git-mcp/safety');
const { loadDotEnv, resolveInsideRoot } = require('../mcp-servers/shared/config-loader');
const { redactSecrets } = require('../mcp-servers/shared/mcp-server');

const ROOT = fs.mkdtempSync(path.join(os.tmpdir(), 'sdlc-safety-'));

test('assertSafeRefName blocks option injection and traversal', () => {
  for (const bad of ['--upload-pack=evil', '-x', 'a..b', 'a b', 'x@{1}', 'a:b', 'a~1', '']) {
    assert.throws(() => assertSafeRefName(bad), undefined, `should reject ${JSON.stringify(bad)}`);
  }
  assert.equal(assertSafeRefName('feature/PROJ-1-add-thing'), 'feature/PROJ-1-add-thing');
});

test('baseline blocked patterns cannot be removed by config, only extended', () => {
  const merged = unionList(BASELINE_BLOCKED_STAGE_PATTERNS, ['*.custom']);
  for (const p of ['.env', '*.pem', '*.jks', '*.p12', '*.crt']) assert.ok(merged.includes(p));
  assert.ok(merged.includes('*.custom'));
  assert.deepEqual(unionList(BASELINE_PROTECTED_BRANCHES, undefined), [...BASELINE_PROTECTED_BRANCHES]);
  assert.ok(unionList(BASELINE_PROTECTED_BRANCHES, ['devorg']).includes('devorg'));
});

test('matchesBlockedPattern catches secrets the old short list missed', () => {
  for (const f of ['.env', '.env.local', 'certs/server.jks', 'a/b/id_rsa', 'secrets.json', 'x/key.p12', 'infra/prod.tfvars']) {
    assert.equal(matchesBlockedPattern(f, BASELINE_BLOCKED_STAGE_PATTERNS), true, f);
  }
  assert.equal(matchesBlockedPattern('force-app/main/default/classes/Foo.cls', BASELINE_BLOCKED_STAGE_PATTERNS), false);
});

test('validateStagePaths rejects globs, traversal, absolute paths, .git and blocked files', () => {
  for (const bad of ['*', '.', 'src/*.cls', ':(top)x', '../outside.txt', '/etc/passwd', 'C:\\x.txt', '.git/config', '.env']) {
    assert.throws(
      () => validateStagePaths([bad], ROOT, BASELINE_BLOCKED_STAGE_PATTERNS),
      undefined,
      `should reject ${bad}`
    );
  }
  assert.throws(() => validateStagePaths([], ROOT, BASELINE_BLOCKED_STAGE_PATTERNS));
  assert.deepEqual(
    validateStagePaths(['force-app/main/default/classes/Foo.cls'], ROOT, BASELINE_BLOCKED_STAGE_PATTERNS),
    ['force-app/main/default/classes/Foo.cls']
  );
});

test('loadDotEnv reads ONLY <projectRoot>/.env, never a parent directory .env', () => {
  const parent = fs.mkdtempSync(path.join(os.tmpdir(), 'sdlc-env-'));
  const child = path.join(parent, 'project');
  fs.mkdirSync(child);
  fs.writeFileSync(path.join(parent, '.env'), 'SDLC_TEST_PARENT_ONLY=leaked\n');
  delete process.env.SDLC_TEST_PARENT_ONLY;
  delete process.env.SDLC_TEST_CHILD;
  assert.equal(loadDotEnv(child), null);
  assert.equal(process.env.SDLC_TEST_PARENT_ONLY, undefined);

  fs.writeFileSync(path.join(child, '.env'), 'SDLC_TEST_CHILD=ok\n');
  assert.ok(loadDotEnv(child));
  assert.equal(process.env.SDLC_TEST_CHILD, 'ok');
  delete process.env.SDLC_TEST_CHILD;
});

test('resolveInsideRoot blocks traversal out of the project', () => {
  assert.throws(() => resolveInsideRoot(ROOT, '../escape.json'));
  assert.throws(() => resolveInsideRoot(ROOT, '/abs/path.json'));
  assert.ok(resolveInsideRoot(ROOT, '.sdlc/state/current-story.json').startsWith(path.resolve(ROOT)));
});

test('redactSecrets hides token-named env values and token shapes, but not PATH', () => {
  process.env.SDLC_TEST_API_TOKEN = 'tok_supersecretvalue123';
  const out = redactSecrets(`value tok_supersecretvalue123 and ${FAKE_GH} end`);
  assert.ok(!out.includes('tok_supersecretvalue123'));
  assert.ok(!out.includes(FAKE_GH));
  delete process.env.SDLC_TEST_API_TOKEN;

  const pathValue = process.env.PATH || process.env.Path || '/usr/bin:/bin';
  assert.ok(redactSecrets(`p=${pathValue}`).includes(pathValue), 'PATH must not be treated as a secret');
  assert.ok(!redactSecrets('Authorization: Bearer abc.def-123').includes('abc.def-123'));
  assert.ok(!redactSecrets('https://user:pass@github.com/x').includes('pass@'));
});
