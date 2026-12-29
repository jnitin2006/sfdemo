'use strict';
const FAKE_GH = ['ghp', 'abcdefghijklmnopqrstuvwxyz0123456789'].join('_'); // built at runtime so secret scanners stay quiet
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { assertGates } = require('../mcp-servers/shared/gates');
const { McpServer } = require('../mcp-servers/shared/mcp-server');

function makeProject(state) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'sdlc-gates-'));
  if (state) {
    fs.mkdirSync(path.join(root, '.sdlc', 'state'), { recursive: true });
    fs.writeFileSync(path.join(root, '.sdlc', 'state', 'current-story.json'), JSON.stringify(state));
  }
  return root;
}

const CONFIG = {
  workflow: {
    requireNoOpenQuestionsBeforeBranching: true,
    requirePullConfirmation: true,
    requirePlanApprovalBeforeCoding: true,
    requireChangesApprovalBeforePr: true,
    stateFilePath: '.sdlc/state/current-story.json',
  },
};

test.beforeEach(() => {
  delete process.env.SDLC_ENFORCE_GATES;
});

test('missing state file blocks every write stage', () => {
  const root = makeProject(null);
  for (const stage of ['branch', 'commit', 'pr']) {
    assert.throws(() => assertGates(CONFIG, root, stage), /GATE BLOCK/);
  }
});

test('PR is blocked until changesApproved, commit allowed after planApproved', () => {
  const root = makeProject({
    featureBranch: 'feature/X-1',
    approvedGates: { openQuestionsResolved: true, pullConfirmed: true, planApproved: true, changesApproved: false },
  });
  assert.doesNotThrow(() => assertGates(CONFIG, root, 'branch'));
  assert.doesNotThrow(() => assertGates(CONFIG, root, 'commit', { currentBranch: 'feature/X-1' }));
  assert.throws(() => assertGates(CONFIG, root, 'pr', { currentBranch: 'feature/X-1' }), /changesApproved/);
});

test('approvals do not carry over to a different branch', () => {
  const root = makeProject({
    featureBranch: 'feature/X-1',
    approvedGates: { openQuestionsResolved: true, pullConfirmed: true, planApproved: true, changesApproved: true },
  });
  assert.doesNotThrow(() => assertGates(CONFIG, root, 'pr', { currentBranch: 'feature/X-1' }));
  assert.throws(() => assertGates(CONFIG, root, 'pr', { currentBranch: 'feature/OTHER-9' }), /does not match/);
});

test('gates disabled by config flag are skipped; break-glass env disables enforcement', () => {
  const root = makeProject({ featureBranch: 'f', approvedGates: {} });
  const relaxed = { workflow: { ...CONFIG.workflow, requireChangesApprovalBeforePr: false, requirePlanApprovalBeforeCoding: false, requireNoOpenQuestionsBeforeBranching: false, requirePullConfirmation: false } };
  assert.doesNotThrow(() => assertGates(relaxed, root, 'pr', { currentBranch: 'f' }));
  process.env.SDLC_ENFORCE_GATES = 'false';
  assert.deepEqual(assertGates(CONFIG, makeProject(null), 'pr'), { enforced: false });
});

test('recordFeatureBranch binds the branch and resets plan/changes approvals', () => {
  const { recordFeatureBranch } = require('../mcp-servers/shared/gates');
  const root = makeProject({
    jiraId: 'X-1',
    featureBranch: 'feature/old',
    approvedGates: { openQuestionsResolved: true, pullConfirmed: true, planApproved: true, changesApproved: true },
  });
  assert.equal(recordFeatureBranch(CONFIG, root, 'feature/new'), true);
  const saved = JSON.parse(fs.readFileSync(path.join(root, '.sdlc', 'state', 'current-story.json'), 'utf8'));
  assert.equal(saved.featureBranch, 'feature/new');
  assert.equal(saved.approvedGates.openQuestionsResolved, true);
  assert.equal(saved.approvedGates.planApproved, false);
  assert.equal(saved.approvedGates.changesApproved, false);
  assert.equal(saved.jiraId, 'X-1');
  assert.equal(recordFeatureBranch(CONFIG, makeProject(null), 'feature/new'), false);
});

test('state file path cannot escape the project root', () => {
  const root = makeProject(null);
  const evil = { workflow: { ...CONFIG.workflow, stateFilePath: '../../etc/passwd' } };
  assert.throws(() => assertGates(evil, root, 'branch'), /inside the project root/);
});

test('every tools/call is written to the JSONL audit log (secrets redacted)', async () => {
  const root = makeProject(null);
  const logPath = path.join(root, '.sdlc', 'logs', 'audit.jsonl');
  const server = new McpServer({ name: 'test', version: '0', auditLogPath: logPath });
  server.send = () => {};
  server.registerTool({ name: 'ok_tool', inputSchema: { type: 'object' } }, async () => 'fine');
  server.registerTool({ name: 'bad_tool', inputSchema: { type: 'object' } }, async () => {
    throw new Error('boom');
  });
  await server.handleMessage({ jsonrpc: '2.0', id: 1, method: 'tools/call', params: { name: 'ok_tool', arguments: { token: FAKE_GH, n: 1 } } });
  await server.handleMessage({ jsonrpc: '2.0', id: 2, method: 'tools/call', params: { name: 'bad_tool', arguments: {} } });
  const lines = fs.readFileSync(logPath, 'utf8').trim().split('\n').map((l) => JSON.parse(l));
  assert.equal(lines.length, 2);
  assert.equal(lines[0].tool, 'ok_tool');
  assert.equal(lines[0].outcome, 'ok');
  assert.ok(!JSON.stringify(lines[0]).includes(FAKE_GH));
  assert.equal(lines[1].outcome, 'error');
});

test('setAnnotations attaches MCP hints to tool definitions', () => {
  const server = new McpServer({ name: 't', version: '0' });
  server.registerTool({ name: 'a', inputSchema: { type: 'object' } }, async () => '');
  server.setAnnotations({ a: { readOnlyHint: true } });
  assert.equal(server.tools.get('a').definition.annotations.readOnlyHint, true);
  assert.throws(() => server.setAnnotations({ missing: {} }));
});
