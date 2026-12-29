/**
 * Workflow gate enforcement inside the MCP tools (defense in depth).
 *
 * The orchestrator agent records developer approvals in the state file
 * (workflow.stateFilePath, default .sdlc/state/current-story.json -> approvedGates.*).
 * Write tools (create branch / commit / push / open PR) refuse to run unless the matching
 * gates are approved AND the approvals belong to the branch currently checked out.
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
});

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
  const required = STAGE_REQUIREMENTS[stage];
  if (!required) throw new Error(`Unknown gate stage: ${stage}`);

  const { rel, state } = readState(config, projectRoot);
  if (!state) {
    throw new Error(
      `GATE BLOCK (${stage}): workflow state file ${rel} not found. Run the orchestrator (/sdlc-start) so developer approvals are recorded before this action.`
    );
  }
  const approved = state.approvedGates || {};
  const missing = required
    .filter(([, flag]) => config?.workflow?.[flag] !== false)
    .map(([gate]) => gate)
    .filter((gate) => approved[gate] !== true);
  if (missing.length > 0) {
    throw new Error(
      `GATE BLOCK (${stage}): developer approval missing for: ${missing.join(', ')}. Ask the developer and record the approval in ${rel} before retrying.`
    );
  }
  if ((stage === 'commit' || stage === 'pr') && currentBranch) {
    if (!state.featureBranch || state.featureBranch !== currentBranch) {
      throw new Error(
        `GATE BLOCK (${stage}): state file feature branch "${state.featureBranch || '(none)'}" does not match current branch "${currentBranch}". Approvals apply only to the recorded story branch.`
      );
    }
  }
  return { enforced: true, storyId: state.jiraId || '' };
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
  state.updatedAt = new Date().toISOString();
  fs.writeFileSync(file, `${JSON.stringify(state, null, 2)}\n`, 'utf8');
  return true;
}

module.exports = { assertGates, readState, gatesEnforced, recordFeatureBranch, STAGE_REQUIREMENTS };
