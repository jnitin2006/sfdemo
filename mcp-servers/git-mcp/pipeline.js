/**
 * Configurable delivery pipeline (sdlc.config.json -> pipeline).
 *
 *   pipeline.baseBranch            branch every feature branch is cut from
 *   pipeline.featureTarget         stage name that feature-branch PRs target
 *   pipeline.stages[]              ordered { name, branch, orgAlias, requireDeploy, testLevel, promoteVia }
 *     promoteVia.type = "pr"       feature branches open PRs straight into the stage (default)
 *     promoteVia.type = "release"  a release branch is cut from createFrom, selected commits are
 *                                  cherry-picked from cherryPickFrom, and only that release branch
 *                                  may open a PR into the stage
 *
 * When `pipeline` is absent the legacy git.* keys (baseBranch, targetPrBranch, promotion*) still work.
 * Pure functions only (unit-testable).
 */
'use strict';

const { renderTemplate, formatDateTokens, sanitizeBranchSegment } = require('./branch-template');
const { TEST_LEVELS } = require('../shared/gates');

const DEFAULT_RELEASE_TEMPLATE = 'release/{targetBranch}-{date}-{time}';
const DATE_TOKENS = ['date', 'dateIso', 'time', 'year', 'month', 'day'];

function nonEmpty(v) {
  return typeof v === 'string' && v.trim() !== '';
}

/** Same rule as the Git MCP server: branch names are lower-cased unless lowercaseBranchNames is false. */
function lowercaseFor(config = {}) {
  const p = config.pipeline || {};
  const v = p.lowercaseBranchNames !== undefined ? p.lowercaseBranchNames : config.git?.lowercaseBranchNames;
  return v !== false;
}

/**
 * Release-template tokens that are fixed for a stage (they never change between releases), so they
 * form part of the release-branch prefix: {target}/{stage}, {targetBranch}, {orgAlias},
 * {source} (stage name of cherryPickFrom, or the branch) and {sourceBranch}.
 */
function releaseStageTokens(rawStages, i) {
  const s = rawStages[i];
  const sourceBranch = String(s.promoteVia?.cherryPickFrom || rawStages[i - 1]?.branch || '').trim();
  const sourceStage = rawStages.find((o) => o && String(o.branch || '').trim() === sourceBranch);
  const name = String(s.name || '').trim();
  return {
    target: name,
    stage: name,
    targetBranch: String(s.branch || '').trim(),
    orgAlias: String(s.orgAlias || '').trim(),
    source: sourceStage ? String(sourceStage.name).trim() : sourceBranch,
    sourceBranch,
  };
}

/**
 * Fixed start of every branch a release template produces: the stage tokens are filled in and the
 * text is cut at the first remaining (date/time) token, then cleaned like a rendered branch name.
 */
function computeReleasePrefix(template, tokens, lowercase) {
  const filled = String(template).replace(/\{([a-zA-Z0-9_]+)\}/g, (m, key) =>
    Object.prototype.hasOwnProperty.call(tokens, key) ? String(tokens[key] ?? '') : m
  );
  const idx = filled.indexOf('{');
  const raw = idx === -1 ? filled : filled.slice(0, idx);
  let prefix = raw
    .split('/')
    .map((seg) => sanitizeBranchSegment(seg, lowercase))
    .filter(Boolean)
    .join('/');
  if (!prefix) return prefix;
  if (raw.endsWith('/')) return `${prefix}/`;
  // A separator before a date/time token (never empty) survives in every rendered branch name.
  const nextToken = idx === -1 ? '' : (filled.slice(idx).match(/^\{([a-zA-Z0-9_]+)\}/) || [])[1];
  const trailing = (raw.match(/[-.]+$/) || [''])[0].replace(/\.{2,}/g, '.').replace(/-+/g, '-');
  if (trailing && DATE_TOKENS.includes(nextToken)) prefix += trailing;
  return prefix;
}

/** Returns a list of human-readable problems with config.pipeline (empty = valid or absent). */
function validatePipeline(config = {}) {
  const p = config.pipeline;
  if (p === undefined) return [];
  const errors = [];
  if (!p || typeof p !== 'object') return ['pipeline must be an object'];
  if (!nonEmpty(p.baseBranch)) errors.push('pipeline.baseBranch is required');
  if (!Array.isArray(p.stages) || p.stages.length === 0) {
    errors.push('pipeline.stages must be a non-empty array');
    return errors;
  }
  const names = new Set();
  const branches = new Set();
  const protectedOrgs = (config.salesforce?.protectedOrgAliases || []).map((a) => String(a).toLowerCase());
  p.stages.forEach((s, i) => {
    const label = `pipeline.stages[${i}]`;
    if (!s || !nonEmpty(s.name)) errors.push(`${label}.name is required`);
    if (!s || !nonEmpty(s.branch)) errors.push(`${label}.branch is required`);
    if (!s) return;
    if (names.has(s.name)) errors.push(`duplicate stage name "${s.name}"`);
    if (branches.has(s.branch)) errors.push(`duplicate stage branch "${s.branch}"`);
    names.add(s.name);
    branches.add(s.branch);
    if (s.orgAlias !== undefined && typeof s.orgAlias !== 'string') errors.push(`${label}.orgAlias must be a string`);
    if (nonEmpty(s.orgAlias) && protectedOrgs.includes(s.orgAlias.toLowerCase())) {
      errors.push(`${label}.orgAlias "${s.orgAlias}" is listed in salesforce.protectedOrgAliases`);
    }
    if (s.requireDeploy === true && !nonEmpty(s.orgAlias)) {
      errors.push(`${label}.requireDeploy is true but no orgAlias is set`);
    }
    if (s.testLevel !== undefined) {
      if (!TEST_LEVELS.includes(s.testLevel)) errors.push(`${label}.testLevel must be one of ${TEST_LEVELS.join(', ')}`);
      else if (!nonEmpty(s.orgAlias)) errors.push(`${label}.testLevel is set but no orgAlias is set (tests need an org)`);
    }
    const via = s.promoteVia;
    if (via !== undefined) {
      const type = via?.type || 'pr';
      if (!['pr', 'release'].includes(type)) errors.push(`${label}.promoteVia.type must be "pr" or "release"`);
      if (type === 'release' && !nonEmpty(via.cherryPickFrom) && i === 0) {
        errors.push(`${label}.promoteVia.cherryPickFrom is required for the first stage`);
      }
      if (type === 'release' && via.branchTemplate !== undefined && !/^[^{]+\//.test(String(via.branchTemplate))) {
        errors.push(`${label}.promoteVia.branchTemplate must start with a fixed prefix folder, e.g. "release/"`);
      }
    }
  });
  // Release branches are matched to their stage by the fixed prefix (stage tokens filled in), so
  // prefixes must not overlap.
  const prefixes = [];
  const lowercase = lowercaseFor(config);
  p.stages.forEach((s, i) => {
    if (!s || s.promoteVia?.type !== 'release') return;
    const tpl = String(s.promoteVia.branchTemplate || DEFAULT_RELEASE_TEMPLATE);
    const prefix = computeReleasePrefix(tpl, releaseStageTokens(p.stages, i), lowercase);
    const clash = prefixes.find((o) => o.prefix.startsWith(prefix) || prefix.startsWith(o.prefix));
    if (clash) {
      errors.push(
        `pipeline.stages[${i}].promoteVia.branchTemplate prefix "${prefix}" overlaps stage "${clash.name}" ("${clash.prefix}"); give each release stage its own prefix, e.g. "release/${s.branch}/"`
      );
    }
    prefixes.push({ name: s.name, prefix });
  });
  const ft = p.featureTarget;
  if (ft !== undefined) {
    const stage = p.stages.find((s) => s && (s.name === ft || s.branch === ft));
    if (!stage) errors.push(`pipeline.featureTarget "${ft}" does not match any stage`);
    else if ((stage.promoteVia?.type || 'pr') === 'release') {
      errors.push(`pipeline.featureTarget "${ft}" is a release stage; feature branches cannot PR into it`);
    }
  }
  return errors;
}

/** Normalised pipeline (defaults applied) or null when the config uses the legacy git.* keys. */
function normalizePipeline(config = {}) {
  if (config.pipeline === undefined) return null;
  const errors = validatePipeline(config);
  if (errors.length) throw new Error(`Invalid sdlc.config.json pipeline: ${errors.join('; ')}`);
  const p = config.pipeline;
  const stages = p.stages.map((s, i) => {
    const orgAlias = String(s.orgAlias || '').trim();
    const type = s.promoteVia?.type || 'pr';
    const stage = {
      name: s.name.trim(),
      branch: s.branch.trim(),
      orgAlias,
      requireDeploy: s.requireDeploy !== undefined ? Boolean(s.requireDeploy) : Boolean(orgAlias),
      // Apex test level for this stage org; falls back to salesforce.testLevel.
      testLevel: orgAlias ? s.testLevel || config.salesforce?.testLevel || '' : '',
      promoteVia: { type },
    };
    if (type === 'release') {
      const tokens = releaseStageTokens(p.stages, i);
      const branchTemplate = s.promoteVia.branchTemplate || DEFAULT_RELEASE_TEMPLATE;
      stage.promoteVia = {
        type,
        branchTemplate,
        createFrom: s.promoteVia.createFrom || stage.branch,
        cherryPickFrom: s.promoteVia.cherryPickFrom || p.stages[i - 1].branch,
        source: tokens.source,
        prefix: computeReleasePrefix(branchTemplate, tokens, lowercaseFor(config)),
      };
    }
    return stage;
  });
  const ft = p.featureTarget;
  const featureTarget = ft ? stages.find((s) => s.name === ft || s.branch === ft) : stages[0];
  return {
    baseBranch: p.baseBranch.trim(),
    featureBranchTemplate: p.featureBranchTemplate || '',
    lowercaseBranchNames: p.lowercaseBranchNames,
    slugMaxLength: p.slugMaxLength,
    branchTypeMap: p.branchTypeMap,
    featureTarget,
    stages,
  };
}

/**
 * Git config view consumed by resolveBranchNames(). With a pipeline, base/feature/target come from
 * it and legacy promotion keys are ignored; without one, git.* is returned untouched.
 */
function toBranchConfig(config = {}) {
  const git = config.git || {};
  const p = normalizePipeline(config);
  if (!p) return git;
  const pick = (a, b) => (a !== undefined ? a : b);
  return {
    ...git,
    baseBranch: p.baseBranch,
    baseBranchTemplate: '',
    featureBranchTemplate: p.featureBranchTemplate || git.featureBranchTemplate,
    lowercaseBranchNames: pick(p.lowercaseBranchNames, git.lowercaseBranchNames),
    slugMaxLength: pick(p.slugMaxLength, git.slugMaxLength),
    branchTypeMap: pick(p.branchTypeMap, git.branchTypeMap),
    targetPrBranch: p.featureTarget.branch,
    promotionBranchTemplate: '',
    promotionBranchRules: [],
    autoCreatePromotionBranch: false,
  };
}

function findStage(pipeline, nameOrBranch) {
  if (!pipeline || !nameOrBranch) return null;
  const key = String(nameOrBranch).trim();
  return pipeline.stages.find((s) => s.name === key || s.branch === key) || null;
}

/** Fixed start of the stage's release branches, e.g. "release/qa-main-" (set by normalizePipeline). */
function releasePrefix(stage) {
  return stage?.promoteVia?.prefix || '';
}

/** Release stage whose release-branch prefix matches `branch`, or null. */
function releaseStageForBranch(pipeline, branch) {
  if (!pipeline || !branch) return null;
  return (
    pipeline.stages.find(
      (s) => s.promoteVia.type === 'release' && releasePrefix(s) && String(branch).startsWith(releasePrefix(s))
    ) || null
  );
}

function renderReleaseBranch(stage, { now, lowercase = false } = {}) {
  if (stage?.promoteVia?.type !== 'release') throw new Error(`Stage "${stage?.name}" is not a release stage.`);
  const vars = {
    ...formatDateTokens(now ? new Date(now) : new Date()),
    targetBranch: stage.branch,
    stage: stage.name,
    target: stage.name,
    orgAlias: stage.orgAlias,
    source: stage.promoteVia.source,
    sourceBranch: stage.promoteVia.cherryPickFrom,
  };
  return renderTemplate(stage.promoteVia.branchTemplate, vars, { lowercase, asBranch: true });
}

/**
 * Validates (source -> target) against the pipeline and returns the target stage.
 * Feature branches may only target the featureTarget stage or other "pr" stages; release stages
 * only accept their own release branches.
 */
function assertPipelinePr(pipeline, source, target) {
  const stage = findStage(pipeline, target);
  if (!stage || stage.branch !== target) {
    const allowed = pipeline.stages.map((s) => s.branch).join(', ');
    throw new Error(`PR target "${target}" is not a pipeline stage branch (allowed: ${allowed}).`);
  }
  if (stage.promoteVia.type === 'release') {
    if (!String(source).startsWith(releasePrefix(stage))) {
      throw new Error(
        `Stage "${stage.name}" only accepts PRs from release branches (${releasePrefix(stage)}...). Use git_preview_release / git_create_release_branch.`
      );
    }
  } else if (releaseStageForBranch(pipeline, source)) {
    throw new Error(`Release branch "${source}" can only open a PR into its release stage.`);
  }
  return stage;
}

module.exports = {
  DEFAULT_RELEASE_TEMPLATE,
  validatePipeline,
  normalizePipeline,
  toBranchConfig,
  findStage,
  releasePrefix,
  releaseStageForBranch,
  renderReleaseBranch,
  assertPipelinePr,
};
