'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const {
  validatePipeline,
  normalizePipeline,
  toBranchConfig,
  releaseStageForBranch,
  renderReleaseBranch,
  assertPipelinePr,
  findStage,
} = require('../mcp-servers/git-mcp/pipeline');
const { resolveBranchNames } = require('../mcp-servers/git-mcp/branch-template');
const { assertGates, assertDeployment, completeRelease } = require('../mcp-servers/shared/gates');
const { computeSourceFingerprint } = require('../mcp-servers/shared/source-fingerprint');

const CONFIG = {
  salesforce: { protectedOrgAliases: ['prod'] },
  pipeline: {
    baseBranch: 'main',
    featureTarget: 'qa',
    stages: [
      { name: 'qa', branch: 'qa', orgAlias: '' },
      { name: 'main', branch: 'main', orgAlias: 'demo_sf_dev', promoteVia: { type: 'release', cherryPickFrom: 'qa' } },
    ],
  },
  workflow: { stateFilePath: '.sdlc/state/current-story.json' },
};

function withStages(stages, extra = {}) {
  return { ...CONFIG, pipeline: { ...CONFIG.pipeline, ...extra, stages } };
}

test('validatePipeline rejects unsafe or inconsistent pipelines', () => {
  assert.deepEqual(validatePipeline(CONFIG), []);
  assert.deepEqual(validatePipeline({}), [], 'absent pipeline = legacy mode');
  const cases = [
    [withStages([{ name: 'qa', branch: 'qa' }, { name: 'qa', branch: 'qa2' }]), /duplicate stage name/],
    [withStages([{ name: 'p', branch: 'p', orgAlias: 'PROD' }], { featureTarget: 'p' }), /protectedOrgAliases/],
    [withStages([{ name: 'qa', branch: 'qa', requireDeploy: true }]), /no orgAlias/],
    [withStages(CONFIG.pipeline.stages, { featureTarget: 'main' }), /release stage/],
    [withStages(CONFIG.pipeline.stages, { featureTarget: 'uat' }), /does not match/],
    [withStages([{ name: 'qa', branch: 'qa', orgAlias: 'x', testLevel: 'RunSomeTests' }]), /testLevel must be one of/],
    [withStages([{ name: 'qa', branch: 'qa', testLevel: 'RunLocalTests' }]), /tests need an org/],
    [withStages([{ name: 'qa', branch: 'qa' }, { name: 'm', branch: 'm', promoteVia: { type: 'release', branchTemplate: '{date}' } }]), /fixed prefix/],
    [withStages([...CONFIG.pipeline.stages, { name: 'prd', branch: 'prd', promoteVia: { type: 'release', branchTemplate: 'release/{date}' } }]), /overlaps stage "main"/],
    [withStages([
      { name: 'qa', branch: 'qa' },
      { name: 'uat', branch: 'uat', promoteVia: { type: 'release', branchTemplate: 'release/x-{date}' } },
      { name: 'main', branch: 'main', promoteVia: { type: 'release', branchTemplate: 'release/x-{date}' } },
    ]), /overlaps stage "uat"/],
  ];
  for (const [cfg, re] of cases) assert.match(validatePipeline(cfg).join('; '), re);
  const distinct = withStages([
    { name: 'qa', branch: 'qa' },
    { name: 'uat', branch: 'uat', orgAlias: 'uat_sb', promoteVia: { type: 'release', branchTemplate: 'release/uat/{date}-{time}' } },
    { name: 'main', branch: 'main', orgAlias: 'demo_sf_dev', promoteVia: { type: 'release', branchTemplate: 'release/main/{date}-{time}' } },
  ]);
  assert.deepEqual(validatePipeline(distinct), []);
  assert.equal(normalizePipeline(distinct).stages[2].promoteVia.cherryPickFrom, 'uat');
  assert.throws(() => normalizePipeline(withStages([])), /non-empty/);
});

test('pipeline drives base/feature/target branches and requireDeploy defaults', () => {
  const p = normalizePipeline(CONFIG);
  assert.equal(findStage(p, 'qa').requireDeploy, false);
  assert.equal(findStage(p, 'main').requireDeploy, true);
  assert.equal(findStage(p, 'main').promoteVia.createFrom, 'main');

  const legacyGit = { baseBranch: 'master', targetPrBranch: 'develop', promotionBranchTemplate: 'promotion/{jiraId}' };
  const resolved = resolveBranchNames(toBranchConfig({ ...CONFIG, git: legacyGit }), { jiraId: 'ABC-1', summary: 'x' });
  assert.equal(resolved.baseBranch, 'main');
  assert.equal(resolved.promotionBranch, 'qa');

  const legacy = resolveBranchNames(toBranchConfig({ git: legacyGit }), { jiraId: 'ABC-1', summary: 'x' });
  assert.equal(legacy.baseBranch, 'master');
  assert.equal(legacy.promotionBranch, 'promotion/abc-1', 'legacy keys still work without a pipeline');
});

test('release branches: naming, detection and PR routing rules', () => {
  const p = normalizePipeline(CONFIG);
  const name = renderReleaseBranch(findStage(p, 'main'), { now: '2025-06-01T09:05:00Z' });
  assert.equal(name, 'release/main-20250601-0905');
  assert.equal(releaseStageForBranch(p, name).name, 'main');
  assert.equal(releaseStageForBranch(p, 'feature/ABC-1'), null);

  assert.equal(assertPipelinePr(p, 'feature/ABC-1', 'qa').name, 'qa');
  assert.equal(assertPipelinePr(p, name, 'main').name, 'main');
  assert.throws(() => assertPipelinePr(p, 'feature/ABC-1', 'main'), /only accepts PRs from release branches/);
  assert.throws(() => assertPipelinePr(p, name, 'qa'), /only open a PR into its release stage/);
  assert.throws(() => assertPipelinePr(p, 'feature/ABC-1', 'develop'), /not a pipeline stage branch/);
});

test('release template {source}/{target} tokens give each stage its own prefix', () => {
  const tpl = 'release/{source}-{target}-{dateIso}-{time}';
  const cfg = withStages([
    { name: 'dev', branch: 'bdev' },
    { name: 'qa', branch: 'bqa' },
    { name: 'uat', branch: 'buat', promoteVia: { type: 'release', cherryPickFrom: 'bqa', branchTemplate: tpl } },
    { name: 'prod', branch: 'main', promoteVia: { type: 'release', cherryPickFrom: 'buat', branchTemplate: tpl } },
  ], { featureTarget: 'dev', lowercaseBranchNames: false });
  assert.deepEqual(validatePipeline(cfg), [], 'same template, different stage tokens = no overlap');
  const p = normalizePipeline(cfg);
  const now = '2026-12-29T17:22:00Z';
  const uat = renderReleaseBranch(findStage(p, 'uat'), { now });
  const prod = renderReleaseBranch(findStage(p, 'prod'), { now });
  assert.equal(uat, 'release/qa-uat-2026-12-29-1722');
  assert.equal(prod, 'release/uat-prod-2026-12-29-1722');
  assert.equal(releaseStageForBranch(p, uat).name, 'uat');
  assert.equal(releaseStageForBranch(p, prod).name, 'prod');
  assert.throws(() => assertPipelinePr(p, uat, 'main'), /only accepts PRs from release branches \(release\/uat-prod-/);
});

function makeProject(state) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'sdlc-pipe-'));
  fs.mkdirSync(path.join(root, '.sdlc', 'state'), { recursive: true });
  if (state) fs.writeFileSync(path.join(root, '.sdlc', 'state', 'current-story.json'), JSON.stringify(state));
  return root;
}

test('release gate: separate approval, no ad-hoc commits, approval consumed after PR', () => {
  delete process.env.SDLC_ENFORCE_GATES;
  const rel = 'release/main-20250601-0905';
  const root = makeProject({ featureBranch: 'feature/X-1', release: { branch: rel }, approvedGates: { releaseApproved: false } });
  assert.throws(() => assertGates(CONFIG, root, 'release'), /releaseApproved/);
  assert.throws(() => assertGates(CONFIG, root, 'commit', { currentBranch: rel }), /only receives the approved cherry-picks/);

  const ok = makeProject({ release: { branch: rel }, approvedGates: { releaseApproved: true } });
  assert.equal(assertGates(CONFIG, ok, 'pr', { currentBranch: rel }).release, true);
  assert.equal(completeRelease(CONFIG, ok), true);
  assert.throws(() => assertGates(CONFIG, ok, 'pr', { currentBranch: rel }), /releaseApproved/);
});

test('deploy-before-commit: stage org deployment must match branch and source fingerprint', () => {
  delete process.env.SDLC_ENFORCE_GATES;
  const stage = findStage(normalizePipeline(CONFIG), 'main');
  const deployment = { stage: 'main', orgAlias: 'demo_sf_dev', sourceBranch: 'feature/X-1', status: 'Succeeded', fingerprint: 'abc' };
  const args = { stage, branch: 'feature/X-1', fingerprint: 'abc' };

  assert.throws(() => assertDeployment(CONFIG, makeProject({}), args), /none recorded/);
  assert.equal(assertDeployment(CONFIG, makeProject({ deployment }), args).enforced, true);
  assert.throws(() => assertDeployment(CONFIG, makeProject({ deployment }), { ...args, fingerprint: 'changed' }), /changed since/);
  assert.throws(() => assertDeployment(CONFIG, makeProject({ deployment: { ...deployment, status: 'Failed' } }), args), /Failed/);
  assert.throws(() => assertDeployment(CONFIG, makeProject({ deployment }), { ...args, branch: 'feature/OTHER' }), /from branch/);
  const qa = findStage(normalizePipeline(CONFIG), 'qa');
  assert.equal(assertDeployment(CONFIG, makeProject({}), { ...args, stage: qa }).enforced, false, 'no org = no deploy required');
});

test('per-stage Apex test level: inherits salesforce.testLevel and the deploy must meet it', () => {
  delete process.env.SDLC_ENFORCE_GATES;
  const cfg = {
    ...CONFIG,
    salesforce: { ...CONFIG.salesforce, testLevel: 'RunSpecifiedTests' },
    pipeline: {
      ...CONFIG.pipeline,
      stages: [
        { name: 'qa', branch: 'qa', orgAlias: 'demo_qa' },
        { name: 'uat', branch: 'uat', orgAlias: 'demo_uat', testLevel: 'RunLocalTests' },
        { name: 'dev', branch: 'dev', orgAlias: '' },
      ],
    },
  };
  assert.deepEqual(validatePipeline(cfg), []);
  const p = normalizePipeline(cfg);
  assert.equal(findStage(p, 'qa').testLevel, 'RunSpecifiedTests', 'falls back to salesforce.testLevel');
  assert.equal(findStage(p, 'uat').testLevel, 'RunLocalTests');
  assert.equal(findStage(p, 'dev').testLevel, '', 'no org = no test level');

  const stage = findStage(p, 'uat');
  const base = { stage: 'uat', orgAlias: 'demo_uat', sourceBranch: 'feature/X-1', status: 'Succeeded', fingerprint: 'abc' };
  const args = { stage, branch: 'feature/X-1', fingerprint: 'abc' };
  assert.throws(() => assertDeployment(cfg, makeProject({ deployment: { ...base, testLevel: 'RunSpecifiedTests' } }), args), /requires "RunLocalTests"/);
  assert.throws(() => assertDeployment(cfg, makeProject({ deployment: base }), args), /\(unknown\)/);
  assert.equal(assertDeployment(cfg, makeProject({ deployment: { ...base, testLevel: 'RunLocalTests' } }), args).enforced, true);
  assert.equal(assertDeployment(cfg, makeProject({ deployment: { ...base, testLevel: 'RunAllTestsInOrg' } }), args).enforced, true, 'stronger level is accepted');
});

test('source fingerprint tracks working-tree content under sourcePaths only', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'sdlc-fp-'));
  execFileSync('git', ['init', '-q'], { cwd: root });
  const cls = path.join(root, 'force-app', 'classes');
  fs.mkdirSync(cls, { recursive: true });
  fs.writeFileSync(path.join(cls, 'A.cls'), 'public class A {}');
  const first = computeSourceFingerprint(root, ['force-app']);
  assert.equal(first.fileCount, 1);

  fs.writeFileSync(path.join(root, 'README.md'), 'outside source paths');
  assert.equal(computeSourceFingerprint(root, ['force-app']).fingerprint, first.fingerprint);

  fs.writeFileSync(path.join(cls, 'A.cls'), 'public class A { }');
  assert.notEqual(computeSourceFingerprint(root, ['force-app']).fingerprint, first.fingerprint);
});
