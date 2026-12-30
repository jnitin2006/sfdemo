/**
 * Workflow gate enforcement inside the MCP tools (defense in depth).
 *
 * The orchestrator agent records developer approvals in the state file
 * (workflow.stateFilePath, default .sdlc/state/current-story.json -> approvedGates.*).
 * Write tools (create branch / commit / push / open PR) refuse to run unless the matching
 * gates are approved AND the approvals belong to the branch currently checked out.
 *
 * Release branches (pipeline stages with promoteVia.type = "release") use one separate gate,
 * approvedGates.releaseApproved, tied to the exact cherry-pick list in state.release; it is
 * consumed when the release PR opens. When the destination stage has an orgAlias with
 * requireDeploy, assertDeployment() also demands a recorded successful deploy (state.deployment,
 * written by scripts/Invoke-SFVerify.ps1 -Deploy) whose source fingerprint matches the working tree
 * and whose Apex test level is at least the stage testLevel.
 *
 * Honest limit: an agent that can edit files could still edit the state file. These checks stop
 * accidental / out-of-order actions and make forgery an explicit, auditable act; the real
 * authority must remain your CI + branch protection + MCP client tool-confirmation prompts.
 *
 * Break-glass: set SDLC_ENFORCE_GATES=false in your local environment/.env (NOT in the repo config).
 */
'use strict';

const fs = require('node:fs');
const { resolveInsideRoot } = require('./config-loader');

// stage -> [ [approvedGates key, workflow config flag] ... ]
const STAGE_REQUIREMENTS = Object.freeze({
  branch: [
    ['openQuestionsResolved', 'requireNoOpenQuestionsBeforeBranching'],
    ['pullConfirmed', 'requirePullConfirmation'],
  ],
  commit: [
    ['openQuestionsResolved', 'requireNoOpenQuestionsBeforeBranching'],
    ['pullConfirmed', 'requirePullConfirmation'],
    ['planApproved', 'requirePlanApprovalBeforeCoding'],
  ],
  pr: [
    ['openQuestionsResolved', 'requireNoOpenQuestionsBeforeBranching'],
    ['pullConfirmed', 'requirePullConfirmation'],
    ['planApproved', 'requirePlanApprovalBeforeCoding'],
    ['changesApproved', 'requireChangesApprovalBeforePr'],
  ],
  // Release branches are not tied to a story: one explicit approval of the exact commit list.
  release: [['releaseApproved', null]],
});

// Salesforce deploy test levels, weakest to strongest.
const TEST_LEVELS = Object.freeze(['NoTestRun', 'RunSpecifiedTests', 'RunLocalTests', 'RunAllTestsInOrg']);

function testLevelSatisfies(actual, required) {
  const a = TEST_LEVELS.indexOf(actual);
  return a !== -1 && a >= TEST_LEVELS.indexOf(required);
}

function gatesEnforced(config) {
  if (String(process.env.SDLC_ENFORCE_GATES || '').toLowerCase() === 'false') return false;
  return config?.workflow?.enforceGatesInTools !== false;
}

function readState(config, projectRoot) {
  const rel = config?.workflow?.stateFilePath || '.sdlc/state/current-story.json';
  const file = resolveInsideRoot(projectRoot, rel);
  if (!fs.existsSync(file)) {
    return { file, rel, state: null };
  }
  try {
    return { file, rel, state: JSON.parse(fs.readFileSync(file, 'utf8')) };
  } catch (err) {
    throw new Error(`Workflow state file ${rel} is not valid JSON: ${err.message}`);
  }
}

/**
 * Throws if the stage is not permitted. `currentBranch` (optional) must equal state.featureBranch
 * for commit/pr stages so stale approvals from another story can't be reused.
 */
function assertGates(config, projectRoot, stage, { currentBranch = '' } = {}) {
  if (!gatesEnforced(config)) return { enforced: false };
  if (!STAGE_REQUIREMENTS[stage]) throw new Error(`Unknown gate stage: ${stage}`);

  const { rel, state } = readState(config, projectRoot);
  if (!state) {
    throw new Error(
      `GATE BLOCK (${stage}): workflow state file ${rel} not found. Run the orchestrator (/sdlc-start) so developer approvals are recorded before this action.`
    );
  }
  const releaseBranch = state.release?.branch || '';
  const onRelease = Boolean(currentBranch && releaseBranch && currentBranch === releaseBranch);
  if (onRelease && stage === 'commit') {
    throw new Error(
      `GATE BLOCK (commit): release branch "${currentBranch}" only receives the approved cherry-picks made by git_create_release_branch.`
    );
  }
  const effective = onRelease && stage === 'pr' ? 'release' : stage;
  const approved = state.approvedGates || {};
  const missing = STAGE_REQUIREMENTS[effective]
    .filter(([, flag]) => flag === null || config?.workflow?.[flag] !== false)
    .map(([gate]) => gate)
    .filter((gate) => approved[gate] !== true);
  if (missing.length > 0) {
    throw new Error(
      `GATE BLOCK (${effective}): developer approval missing for: ${missing.join(', ')}. Ask the developer and record the approval in ${rel} before retrying.`
    );
  }
  if ((effective === 'commit' || effective === 'pr') && currentBranch) {
    if (!state.featureBranch || state.featureBranch !== currentBranch) {
      throw new Error(
        `GATE BLOCK (${stage}): state file feature branch "${state.featureBranch || '(none)'}" does not match current branch "${currentBranch}". Approvals apply only to the recorded story branch.`
      );
    }
  }
  return { enforced: true, storyId: state.jiraId || '', release: onRelease, state };
}

/**
 * Stages with requireDeploy: the exact source content (fingerprint) must have been deployed
 * successfully to the stage org from this branch (recorded by scripts/Invoke-SFVerify.ps1 -Deploy).
 */
function assertDeployment(config, projectRoot, { stage, branch, fingerprint }) {
  if (!gatesEnforced(config) || !stage?.requireDeploy) return { enforced: false };
  const { rel, state } = readState(config, projectRoot);
  const d = state?.deployment;
  const hint = `Deploy first: pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch ${stage.branch} -Deploy`;
  if (!d) {
    throw new Error(
      `DEPLOY BLOCK: stage "${stage.name}" requires a successful deployment to org "${stage.orgAlias}" before commit/push (none recorded in ${rel}). ${hint}`
    );
  }
  const problems = [];
  if (d.status !== 'Succeeded') problems.push(`last deployment status is "${d.status}"`);
  if (d.stage !== stage.name || d.orgAlias !== stage.orgAlias) {
    problems.push(`last deployment was to stage "${d.stage}" / org "${d.orgAlias}"`);
  }
  if (d.sourceBranch !== branch) problems.push(`last deployment was from branch "${d.sourceBranch}"`);
  if (d.fingerprint !== fingerprint) problems.push('source files changed since the last deployment');
  if (stage.testLevel && !testLevelSatisfies(d.testLevel, stage.testLevel)) {
    problems.push(`last deployment ran Apex tests at "${d.testLevel || '(unknown)'}" but stage "${stage.name}" requires "${stage.testLevel}" or stronger`);
  }
  if (problems.length) {
    throw new Error(`DEPLOY BLOCK (stage "${stage.name}"): ${problems.join('; ')}. ${hint}`);
  }
  return { enforced: true, deployedAt: d.deployedAt };
}

function writeState(file, state) {
  state.updatedAt = new Date().toISOString();
  fs.writeFileSync(file, `${JSON.stringify(state, null, 2)}\n`, 'utf8');
}

/** Records the release branch created by git_create_release_branch. */
function recordRelease(config, projectRoot, release) {
  const { file, state } = readState(config, projectRoot);
  if (!state) return false;
  state.release = { ...(state.release || {}), ...release, createdAt: new Date().toISOString() };
  writeState(file, state);
  return true;
}

/** After the release PR is opened the approval is consumed so it cannot be reused. */
function completeRelease(config, projectRoot) {
  const { file, state } = readState(config, projectRoot);
  if (!state) return false;
  state.approvedGates = { ...(state.approvedGates || {}), releaseApproved: false };
  state.release = { ...(state.release || {}), prOpenedAt: new Date().toISOString() };
  writeState(file, state);
  return true;
}

/**
 * Called by git_create_feature_branch after the branch exists. Binds the story's approvals to the
 * exact branch name the tool created (so the agent can't mistype it) and resets the later gates,
 * because plan/changes approvals from a previous branch must never carry over to a new one.
 * Returns true if a state file existed and was updated.
 */
function recordFeatureBranch(config, projectRoot, branch) {
  const { file, state } = readState(config, projectRoot);
  if (!state) return false;
  state.featureBranch = branch;
  state.approvedGates = { ...(state.approvedGates || {}), planApproved: false, changesApproved: false };
  writeState(file, state);
  return true;
}

module.exports = {
  assertGates,
  assertDeployment,
  readState,
  gatesEnforced,
  recordFeatureBranch,
  recordRelease,
  completeRelease,
  STAGE_REQUIREMENTS,
  TEST_LEVELS,
  testLevelSatisfies,
};
