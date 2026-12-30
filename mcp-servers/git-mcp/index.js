#!/usr/bin/env node
/**
 * Generic, zero-dependency, no-Docker GIT MCP Server (stdio JSON-RPC 2.0).
 * Uses safe execFile calls for local git CLI and REST adapters for PR/MR creation
 * across GitHub, GitLab, Bitbucket (Cloud & Server/DC), Azure DevOps, or generic hosts.
 * Uses each developer's OWN credentials from env vars / VS Code secret inputs / .env.
 */
'use strict';

const { execFile } = require('node:child_process');
const { promisify } = require('node:util');
const path = require('node:path');
const { McpServer, redactSecrets } = require('../shared/mcp-server');
const { loadSdlcConfig, envOr, resolveInsideRoot } = require('../shared/config-loader');
const { assertGates, assertDeployment, gatesEnforced, recordFeatureBranch, recordRelease, completeRelease } = require('../shared/gates');
const { computeSourceFingerprint } = require('../shared/source-fingerprint');
const {
  stripCredentialsFromUrl,
  parseRemoteUrl,
  detectProvider,
  createPullRequest,
  listPullRequests,
} = require('./providers');
const { resolveBranchNames } = require('./branch-template');
const {
  normalizePipeline,
  toBranchConfig,
  findStage,
  releasePrefix,
  releaseStageForBranch,
  renderReleaseBranch,
  assertPipelinePr,
} = require('./pipeline');
const {
  BASELINE_BLOCKED_STAGE_PATTERNS,
  BASELINE_PROTECTED_BRANCHES,
  unionList,
  assertSafeRefName,
  validateStagePaths,
} = require('./safety');

const execFileAsync = promisify(execFile);
const { config, configPath, projectRoot } = loadSdlcConfig();

function resolveAuditLogPath() {
  const fromEnv = envOr('SDLC_AUDIT_LOG', '');
  if (fromEnv) return path.resolve(fromEnv);
  try {
    return resolveInsideRoot(projectRoot, config?.workflow?.auditLogPath || '.sdlc/logs/audit.jsonl');
  } catch {
    return resolveInsideRoot(projectRoot, '.sdlc/logs/audit.jsonl');
  }
}

function getGitSettings() {
  const gitCfg = config?.git || {};
  const pipeline = normalizePipeline(config);
  const branchCfg = toBranchConfig(config);
  return {
    rawGitConfig: branchCfg,
    pipeline,
    provider: envOr('GIT_PROVIDER', gitCfg.provider || 'auto').toLowerCase(),
    apiUrl: envOr('GIT_API_URL', gitCfg.apiUrl || ''),
    remoteName: gitCfg.remoteName || 'origin',
    baseBranch: branchCfg.baseBranch || 'master',
    baseBranchTemplate: branchCfg.baseBranchTemplate || '',
    targetPrBranch: branchCfg.targetPrBranch || 'develop',
    promotionBranchTemplate: branchCfg.promotionBranchTemplate || '',
    autoCreatePromotionBranch: Boolean(branchCfg.autoCreatePromotionBranch),
    promotionBranchRules: branchCfg.promotionBranchRules || [],
    branchTypeMap: branchCfg.branchTypeMap || { default: 'feature' },
    lowercaseBranchNames: branchCfg.lowercaseBranchNames !== false,
    slugMaxLength: Number(branchCfg.slugMaxLength) || 48,
    // Config can add protected branches but never remove the baseline set; stage branches are always protected.
    protectedBranches: unionList(BASELINE_PROTECTED_BRANCHES, [
      ...(Array.isArray(gitCfg.protectedBranches) ? gitCfg.protectedBranches : []),
      ...(pipeline ? pipeline.stages.map((st) => st.branch) : []),
    ]),
    featureBranchTemplate: branchCfg.featureBranchTemplate || '{branchType}/{jiraId}-{slug}',
    commitMessageTemplate: gitCfg.commitMessageTemplate || '{jiraId}: {summary}',
    prTitleTemplate: gitCfg.prTitleTemplate || '{jiraId}: {summary}',
    // Config can add blocked patterns but never remove the baseline set.
    blockedStagePatterns: unionList(BASELINE_BLOCKED_STAGE_PATTERNS, gitCfg.blockedStagePatterns),
    token: envOr('GIT_TOKEN', ''),
    username: envOr('GIT_USERNAME', ''),
    azureDevOpsOrg: envOr('AZURE_DEVOPS_ORG', gitCfg.azureDevOpsOrg || ''),
    azureDevOpsProject: envOr('AZURE_DEVOPS_PROJECT', gitCfg.azureDevOpsProject || ''),
    commitName: envOr('GIT_COMMIT_NAME', ''),
    commitEmail: envOr('GIT_COMMIT_EMAIL', ''),
    timeoutMs: Number(envOr('GIT_TIMEOUT_MS', String(gitCfg.timeoutMs || 30000))) || 30000,
  };
}

function describeTarget(s, resolved) {
  if (!s.pipeline || resolved.promotionSource === 'override') return resolved.promotionSource;
  return `pipeline.featureTarget (${s.pipeline.featureTarget.name})`;
}

/** Stage a branch's changes are headed for: its release stage, else the pipeline featureTarget. */
function stageForSource(s, branch) {
  if (!s.pipeline) return null;
  return releaseStageForBranch(s.pipeline, branch) || s.pipeline.featureTarget;
}

/**
 * For push/PR (`requireClean`), what was deployed must equal what is pushed: the branch must be checked
 * out and the source paths must have no uncommitted/untracked changes, so the working-tree fingerprint
 * is the committed content.
 */
async function assertStageDeployment(stage, branch, { requireClean = false } = {}) {
  if (!stage?.requireDeploy || !gatesEnforced(config)) return { enforced: false };
  const sourcePaths = config?.salesforce?.sourcePaths?.length ? config.salesforce.sourcePaths : ['force-app'];
  if (requireClean) {
    const current = await getCurrentBranch();
    if (current !== branch) {
      throw new Error(`DEPLOY BLOCK (stage "${stage.name}"): check out "${branch}" (current: "${current}") so the deployed source can be compared with what is pushed.`);
    }
    const dirty = (await runGit(['status', '--porcelain', '--untracked-files=all', '--', ...sourcePaths])).stdout.trim();
    if (dirty) {
      throw new Error(`DEPLOY BLOCK (stage "${stage.name}"): uncommitted changes under ${sourcePaths.join(', ')}; what is pushed must be exactly what was deployed. Commit or discard them, then redeploy if needed.`);
    }
  }
  const { fingerprint } = computeSourceFingerprint(projectRoot, sourcePaths);
  return assertDeployment(config, projectRoot, { stage, branch, fingerprint });
}

/** A release-prefixed branch may only push/PR as the release recorded by git_create_release_branch. */
function assertReleaseSource(s, branch, gate) {
  if (!s.pipeline || !gate?.enforced || gate.release) return;
  const stage = releaseStageForBranch(s.pipeline, branch);
  if (stage) {
    throw new Error(`GATE BLOCK (release): "${branch}" uses the release prefix of stage "${stage.name}" but is not the release branch recorded by git_create_release_branch.`);
  }
}

const JIRA_ID_RE = /^[A-Za-z][A-Za-z0-9_]*-\d+$/;

/** Commits on cherryPickFrom whose changes are not yet on createFrom (oldest first). */
async function releaseCandidates(s, stage, jiraIds = []) {
  const from = assertSafeRefName(stage.promoteVia.createFrom, 'createFrom');
  const src = assertSafeRefName(stage.promoteVia.cherryPickFrom, 'cherryPickFrom');
  await runGit(['fetch', s.remoteName, from, src]);
  const args = [
    'log', '--reverse', '--no-merges', '--right-only', '--cherry-pick',
    '--pretty=format:%H|%h|%ad|%an|%s', '--date=short',
  ];
  const ids = (Array.isArray(jiraIds) ? jiraIds : []).map((id) => String(id).trim()).filter(Boolean);
  for (const id of ids) {
    if (!JIRA_ID_RE.test(id)) throw new Error(`Invalid Jira ID "${id}".`);
    args.push(`--grep=(^|[^A-Za-z0-9_-])${id}([^0-9]|$)`);
  }
  if (ids.length) args.push('--extended-regexp', '--regexp-ignore-case');
  args.push(`${s.remoteName}/${from}...${s.remoteName}/${src}`);
  const res = await runGit(args);
  return res.stdout
    ? res.stdout.split(/\r?\n/).filter(Boolean).map((line) => {
        const [sha, short, date, author, ...rest] = line.split('|');
        return { sha, short, date, author, subject: rest.join('|') };
      })
    : [];
}

function requireReleaseStage(s, stageName) {
  if (!s.pipeline) throw new Error('No pipeline is configured in sdlc.config.json, so release branches are not available.');
  const stage = findStage(s.pipeline, stageName);
  if (!stage || stage.promoteVia.type !== 'release') {
    const names = s.pipeline.stages.filter((st) => st.promoteVia.type === 'release').map((st) => st.name);
    throw new Error(`"${stageName}" is not a release stage (release stages: ${names.join(', ') || 'none'}).`);
  }
  return stage;
}

async function runGit(args, cwd = projectRoot) {
  const s = getGitSettings();
  const env = { ...process.env };
  // Never prompt interactively inside stdio MCP
  env.GIT_TERMINAL_PROMPT = '0';
  if (s.commitName) {
    env.GIT_AUTHOR_NAME = s.commitName;
    env.GIT_COMMITTER_NAME = s.commitName;
  }
  if (s.commitEmail) {
    env.GIT_AUTHOR_EMAIL = s.commitEmail;
    env.GIT_COMMITTER_EMAIL = s.commitEmail;
  }
  try {
    const { stdout, stderr } = await execFileAsync('git', args, {
      cwd,
      env,
      timeout: s.timeoutMs,
      maxBuffer: 10 * 1024 * 1024,
    });
    return {
      stdout: stdout.trimEnd(),
      stderr: redactSecrets(stderr.trimEnd()),
    };
  } catch (err) {
    const detail = redactSecrets([err.stderr, err.stdout, err.message].filter(Boolean).join('\n'));
    const ssoHint = /(authentication failed|could not read username|terminal prompts disabled|403|401|saml|sso)/i.test(detail)
      ? '\nSSO tip (Git CLI): run "git fetch" once in your VS Code Terminal so Git Credential Manager (GCM) opens your browser SSO login and caches your session securely in Windows Credential Manager (or use SSH keys / an SSO-authorized PAT).'
      : '';
    throw new Error(`git ${args.join(' ')} failed:\n${detail}${ssoHint}`);
  }
}

async function getRemoteInfo(remoteName) {
  try {
    const res = await runGit(['remote', 'get-url', remoteName]);
    const raw = res.stdout.trim();
    const parsed = parseRemoteUrl(raw);
    return { rawRedacted: stripCredentialsFromUrl(raw), parsed };
  } catch {
    return { rawRedacted: '', parsed: null };
  }
}

async function getCurrentBranch() {
  const res = await runGit(['rev-parse', '--abbrev-ref', 'HEAD']);
  return res.stdout.trim();
}

async function getEffectiveGitUser(explicitUser = '') {
  if (explicitUser && String(explicitUser).trim()) return String(explicitUser).trim();
  const s = getGitSettings();
  if (s.commitName) return s.commitName;
  if (s.username) return s.username;
  try {
    const res = await runGit(['config', 'user.name']);
    if (res.stdout.trim()) return res.stdout.trim();
  } catch {}
  return process.env.USERNAME || process.env.USER || '';
}

async function getStatusSummary() {
  const branch = await getCurrentBranch();
  const statusRes = await runGit(['status', '--porcelain=v1', '-b']);
  const lines = statusRes.stdout ? statusRes.stdout.split(/\r?\n/) : [];
  const header = lines[0] || '';
  const files = lines.slice(1).filter(Boolean).map((line) => ({
    code: line.slice(0, 2),
    path: line.slice(3),
  }));
  return {
    branch,
    trackingHeader: header,
    clean: files.length === 0,
    changedCount: files.length,
    files,
  };
}

const server = new McpServer({
  name: 'salesforce-sdlc-git-mcp',
  version: '1.0.0',
  description: 'Generic Git MCP server (Git CLI + GitHub/GitLab/Bitbucket/Azure DevOps PR APIs, no Docker).',
  auditLogPath: resolveAuditLogPath(),
});

server.registerTool(
  {
    name: 'git_get_config',
    description: 'Return active non-secret Git configuration, detected provider, and repository status.',
    inputSchema: { type: 'object', properties: {} },
  },
  async () => {
    const s = getGitSettings();
    const remote = await getRemoteInfo(s.remoteName);
    const provider = detectProvider(remote.parsed, s.provider);
    const branching = s.pipeline
      ? { pipeline: s.pipeline }
      : {
          baseBranch: s.baseBranch,
          baseBranchTemplate: s.baseBranchTemplate,
          targetPrBranch: s.targetPrBranch,
          promotionBranchTemplate: s.promotionBranchTemplate,
          autoCreatePromotionBranch: s.autoCreatePromotionBranch,
          promotionBranchRules: s.promotionBranchRules,
          featureBranchTemplate: s.featureBranchTemplate,
        };
    return {
      configPath,
      projectRoot,
      remoteName: s.remoteName,
      remoteUrl: remote.rawRedacted || '(not configured)',
      detectedProvider: provider,
      ...branching,
      branchTypeMap: s.branchTypeMap,
      lowercaseBranchNames: s.lowercaseBranchNames,
      slugMaxLength: s.slugMaxLength,
      protectedBranches: s.protectedBranches,
      apiUrlOverride: s.apiUrl || '(auto)',
      timeoutMs: s.timeoutMs,
      commitMessageTemplate: s.commitMessageTemplate,
      prTitleTemplate: s.prTitleTemplate,
      hasGitToken: Boolean(s.token),
    };
  }
);

server.registerTool(
  {
    name: 'git_whoami',
    description: 'Return local git user identity, remote URL (redacted), and detected provider.',
    inputSchema: { type: 'object', properties: {} },
  },
  async () => {
    const s = getGitSettings();
    let userName = '';
    let userEmail = '';
    try { userName = (await runGit(['config', 'user.name'])).stdout.trim(); } catch {}
    try { userEmail = (await runGit(['config', 'user.email'])).stdout.trim(); } catch {}
    const remote = await getRemoteInfo(s.remoteName);
    return {
      userName: s.commitName || userName || '(not set)',
      userEmail: s.commitEmail || userEmail || '(not set)',
      remoteUrl: remote.rawRedacted || '(not set)',
      provider: detectProvider(remote.parsed, s.provider),
      hasApiToken: Boolean(s.token),
    };
  }
);

server.registerTool(
  {
    name: 'git_status',
    description: 'Get current branch, tracking status, and changed/untracked files.',
    inputSchema: { type: 'object', properties: {} },
  },
  async () => getStatusSummary()
);

server.registerTool(
  {
    name: 'git_list_branches',
    description: 'List local and remote Git branches.',
    inputSchema: {
      type: 'object',
      properties: {
        includeRemote: { type: 'boolean', default: true },
      },
    },
  },
  async ({ includeRemote = true }) => {
    const localRes = await runGit(['branch', '--format=%(refname:short)']);
    const current = await getCurrentBranch();
    const local = localRes.stdout ? localRes.stdout.split(/\r?\n/).filter(Boolean) : [];
    let remote = [];
    if (includeRemote) {
      const remoteRes = await runGit(['branch', '-r', '--format=%(refname:short)']);
      remote = remoteRes.stdout ? remoteRes.stdout.split(/\r?\n/).filter(Boolean) : [];
    }
    return { current, local, remote };
  }
);

server.registerTool(
  {
    name: 'git_pull_branch',
    description: 'Fetch and pull the developer-specified branch, returning a detailed pull report (conflicts, updated commits, status) for confirmation.',
    inputSchema: {
      type: 'object',
      required: ['branch'],
      properties: {
        branch: { type: 'string', description: 'Branch name specified by developer to pull' },
        remote: { type: 'string', description: 'Remote name (defaults to sdlc.config.json git.remoteName)' },
      },
    },
  },
  async ({ branch, remote }) => {
    const s = getGitSettings();
    const targetBranch = assertSafeRefName(branch, 'branch');
    const remoteName = assertSafeRefName(remote || s.remoteName, 'remote');
    const preStatus = await getStatusSummary();

    if (!preStatus.clean) {
      return {
        pullOk: false,
        reason: 'uncommitted_changes',
        message: 'Working tree has uncommitted changes. Commit, stash, or revert before pulling.',
        branch: preStatus.branch,
        changedFiles: preStatus.files,
      };
    }

    try {
      await runGit(['fetch', remoteName, '--prune']);
      // Checkout existing local branch or track remote branch
      const localCheck = await runGit(['branch', '--list', targetBranch]);
      if (localCheck.stdout.trim()) {
        await runGit(['checkout', targetBranch]);
      } else {
        await runGit(['checkout', '-b', targetBranch, `${remoteName}/${targetBranch}`]);
      }
      const beforeHead = (await runGit(['rev-parse', 'HEAD'])).stdout.trim();
      const pullRes = await runGit(['pull', '--ff-only', remoteName, targetBranch]);
      const afterHead = (await runGit(['rev-parse', 'HEAD'])).stdout.trim();

      let updatedCommits = [];
      if (beforeHead !== afterHead) {
        const logRes = await runGit(['log', '--oneline', `${beforeHead}..${afterHead}`]);
        updatedCommits = logRes.stdout ? logRes.stdout.split(/\r?\n/).filter(Boolean) : [];
      }

      return {
        pullOk: true,
        remote: remoteName,
        branch: targetBranch,
        beforeHead: beforeHead.slice(0, 8),
        afterHead: afterHead.slice(0, 8),
        alreadyUpToDate: beforeHead === afterHead,
        updatedCommitCount: updatedCommits.length,
        updatedCommits,
        output: pullRes.stdout || pullRes.stderr || 'Already up to date.',
      };
    } catch (err) {
      const postStatus = await getStatusSummary().catch(() => null);
      return {
        pullOk: false,
        reason: 'pull_error',
        remote: remoteName,
        branch: targetBranch,
        error: err.message,
        status: postStatus,
      };
    }
  }
);

server.registerTool(
  {
    name: 'git_resolve_branch_names',
    description: 'Preview dynamically generated base, feature, and promotion/PR target branch names from sdlc.config.json templates and promotionBranchRules using Jira metadata.',
    inputSchema: {
      type: 'object',
      properties: {
        jiraId: { type: 'string', description: 'Jira issue key, e.g., SFDC-123' },
        summary: { type: 'string', description: 'Story summary slugified into {slug}' },
        issueType: { type: 'string', description: 'Jira issue type (Story, Bug, Hotfix, Task, etc.)' },
        branchType: { type: 'string', description: 'Optional explicit {branchType} override' },
        fixVersion: { type: 'string', description: 'Jira Fix Version / Release name for {fixVersion}' },
        release: { type: 'string', description: 'Optional release identifier for {release}' },
        env: { type: 'string', description: 'Optional target environment name for {env}' },
        user: { type: 'string', description: 'Optional developer handle for {user}' },
        labels: { type: 'array', items: { type: 'string' }, description: 'Jira issue labels used by promotionBranchRules' },
        baseBranch: { type: 'string', description: 'Optional explicit base branch override' },
        branchName: { type: 'string', description: 'Optional explicit feature branch override' },
        targetBranch: { type: 'string', description: 'Optional explicit promotion/PR branch override' },
      },
    },
  },
  async (args) => {
    const s = getGitSettings();
    const gitUser = await getEffectiveGitUser(args?.gitUser || args?.user);
    const resolved = resolveBranchNames(s.rawGitConfig, { ...(args || {}), gitUser, user: gitUser });
    return { ...resolved, promotionSource: describeTarget(s, resolved) };
  }
);

server.registerTool(
  {
    name: 'git_create_feature_branch',
    description: 'Create and switch to a new feature branch rendered from featureBranchTemplate and baseBranchTemplate (or explicit overrides).',
    inputSchema: {
      type: 'object',
      properties: {
        branchName: { type: 'string', description: 'Explicit feature branch name (overrides template)' },
        jiraId: { type: 'string', description: 'Jira ID used with featureBranchTemplate' },
        summary: { type: 'string', description: 'Short story summary slugified into branch name' },
        issueType: { type: 'string', description: 'Jira issue type (mapped via branchTypeMap to {branchType})' },
        branchType: { type: 'string', description: 'Explicit {branchType} override' },
        fixVersion: { type: 'string', description: 'Optional Jira Fix Version for {fixVersion}' },
        release: { type: 'string', description: 'Optional release identifier for {release}' },
        env: { type: 'string', description: 'Optional environment name for {env}' },
        user: { type: 'string', description: 'Optional developer handle for {user}/{gitUser} (defaults to git config user.name)' },
        gitUser: { type: 'string', description: 'Alias for user ({gitUser})' },
        labels: { type: 'array', items: { type: 'string' } },
        baseBranch: { type: 'string', description: 'Base branch override (defaults to baseBranchTemplate / git.baseBranch)' },
      },
    },
  },
  async (args) => {
    const s = getGitSettings();
    assertGates(config, projectRoot, 'branch');
    if (!args.branchName && !args.jiraId) {
      throw new Error('Provide either branchName or jiraId to build the feature branch name.');
    }
    const gitUser = await getEffectiveGitUser(args.gitUser || args.user);
    const resolved = resolveBranchNames(s.rawGitConfig, { ...args, gitUser, user: gitUser });
    const base = assertSafeRefName(resolved.baseBranch, 'base branch');
    const target = assertSafeRefName(resolved.featureBranch, 'feature branch');

    if (s.protectedBranches.includes(target)) {
      throw new Error(`Refusing to use protected branch "${target}" as a feature branch.`);
    }
    if (releaseStageForBranch(s.pipeline, target)) {
      throw new Error(`Refusing feature branch "${target}": that prefix is reserved for release branches (use git_create_release_branch).`);
    }

    const preStatus = await getStatusSummary();
    if (!preStatus.clean) {
      throw new Error(
        `Working tree has ${preStatus.changedCount} uncommitted file(s). Clean or stash before creating feature branch.`
      );
    }

    await runGit(['fetch', s.remoteName, base]);
    await runGit(['checkout', base]);
    await runGit(['pull', '--ff-only', s.remoteName, base]);
    await runGit(['checkout', '-b', target]);

    // Bind the story's approvals to the exact branch just created (resets plan/changes approvals).
    let stateRecorded = false;
    try {
      stateRecorded = recordFeatureBranch(config, projectRoot, target);
    } catch (stateErr) {
      server.log('warn', `Could not record featureBranch in state file: ${stateErr.message}`);
    }

    return {
      created: true,
      stateFeatureBranchRecorded: stateRecorded,
      featureBranch: target,
      featureSource: resolved.featureSource,
      baseBranch: base,
      baseSource: resolved.baseSource,
      plannedPromotionBranch: resolved.promotionBranch,
      promotionSource: describeTarget(s, resolved),
      baseCommit: (await runGit(['rev-parse', '--short', base])).stdout.trim(),
    };
  }
);

server.registerTool(
  {
    name: 'git_diff',
    description: 'Show git diff stat and patch (working tree, staged, or against a base branch).',
    inputSchema: {
      type: 'object',
      properties: {
        baseRef: { type: 'string', description: 'Optional ref/branch to diff against (e.g., master)' },
        staged: { type: 'boolean', default: false },
        statOnly: { type: 'boolean', default: false },
        maxChars: { type: 'integer', default: 20000 },
      },
    },
  },
  async ({ baseRef, staged = false, statOnly = false, maxChars = 20000 }) => {
    const args = ['diff'];
    if (staged) args.push('--cached');
    if (baseRef) args.push(`${assertSafeRefName(baseRef, 'baseRef')}...HEAD`);

    const stat = (await runGit([...args, '--stat'])).stdout;
    if (statOnly) return { stat };

    const patchRes = await runGit(args);
    const limit = Math.min(Math.max(Number(maxChars) || 20000, 1000), 100000);
    const truncated = patchRes.stdout.length > limit;
    return {
      stat,
      patch: truncated ? patchRes.stdout.slice(0, limit) + '\n... (diff truncated)' : patchRes.stdout,
      truncated,
    };
  }
);

server.registerTool(
  {
    name: 'git_log',
    description: 'Show recent commit history on the current or specified branch.',
    inputSchema: {
      type: 'object',
      properties: {
        count: { type: 'integer', default: 15, maximum: 50 },
        ref: { type: 'string' },
      },
    },
  },
  async ({ count = 15, ref }) => {
    const n = Math.min(Math.max(Number(count) || 15, 1), 50);
    const args = ['log', `-n`, String(n), '--pretty=format:%h|%ad|%an|%s', '--date=short'];
    if (ref) args.push(assertSafeRefName(ref, 'ref'));
    const res = await runGit(args);
    const commits = res.stdout
      ? res.stdout.split(/\r?\n/).map((line) => {
          const [hash, date, author, ...rest] = line.split('|');
          return { hash, date, author, subject: rest.join('|') };
        })
      : [];
    return { count: commits.length, commits };
  }
);

server.registerTool(
  {
    name: 'git_stage_and_commit',
    description: 'Stage explicit file paths (blocking secret files matching blockedStagePatterns) and create a commit.',
    inputSchema: {
      type: 'object',
      required: ['files', 'message'],
      properties: {
        files: {
          type: 'array',
          items: { type: 'string' },
          description: 'Explicit list of relative file paths to stage',
        },
        message: { type: 'string', description: 'Commit message' },
      },
    },
  },
  async ({ files, message }) => {
    const s = getGitSettings();
    const safeFiles = validateStagePaths(files, projectRoot, s.blockedStagePatterns);
    if (typeof message !== 'string' || !message.trim()) {
      throw new Error('A non-empty commit message is required.');
    }
    const branch = await getCurrentBranch();
    if (s.protectedBranches.includes(branch)) {
      throw new Error(`Refusing to commit directly to protected branch "${branch}".`);
    }
    assertGates(config, projectRoot, 'commit', { currentBranch: branch });
    await assertStageDeployment(stageForSource(s, branch), branch);
    // --literal-pathspecs: git must treat every path literally (no glob / pathspec-magic expansion).
    await runGit(['--literal-pathspecs', 'add', '--', ...safeFiles]);
    const commitRes = await runGit(['commit', '-m', message]);
    const sha = (await runGit(['rev-parse', '--short', 'HEAD'])).stdout.trim();
    return { committed: true, branch, sha, files: safeFiles, output: commitRes.stdout };
  }
);

server.registerTool(
  {
    name: 'git_push_branch',
    description: 'Push a feature branch to the configured remote. Protected branches and force-push are blocked by policy.',
    inputSchema: {
      type: 'object',
      properties: {
        branch: { type: 'string', description: 'Defaults to current branch' },
      },
    },
  },
  async ({ branch }) => {
    const s = getGitSettings();
    const target = assertSafeRefName(branch || (await getCurrentBranch()), 'branch');
    if (s.protectedBranches.includes(target)) {
      throw new Error(`Refusing to push directly to protected branch "${target}".`);
    }
    const gate = assertGates(config, projectRoot, 'pr', { currentBranch: target });
    assertReleaseSource(s, target, gate);
    await assertStageDeployment(stageForSource(s, target), target, { requireClean: true });
    // Explicit refspec so only the named local branch is pushed (never "matching" / all refs).
    const res = await runGit(['push', '-u', s.remoteName, `refs/heads/${target}:refs/heads/${target}`]);
    return {
      pushed: true,
      remote: s.remoteName,
      branch: target,
      output: res.stdout || res.stderr || 'Pushed successfully.',
    };
  }
);

server.registerTool(
  {
    name: 'git_create_pull_request',
    description: 'Create a Pull Request / Merge Request on GitHub, GitLab, Bitbucket, or Azure DevOps. Never merges. With a pipeline configured, feature branches target pipeline.featureTarget and release branches target their release stage; any override must be a pipeline stage branch. Without a pipeline, the target is resolved from promotionBranchRules / promotionBranchTemplate / targetPrBranch.',
    inputSchema: {
      type: 'object',
      required: ['title', 'body'],
      properties: {
        title: { type: 'string' },
        body: { type: 'string' },
        sourceBranch: { type: 'string', description: 'Defaults to current branch' },
        targetBranch: { type: 'string', description: 'Optional explicit target (pipeline: must be a stage branch; legacy: overrides promotionBranchRules / promotionBranchTemplate / targetPrBranch)' },
        jiraId: { type: 'string', description: 'Optional Jira ID for dynamic target resolution' },
        summary: { type: 'string', description: 'Optional summary for dynamic target resolution' },
        issueType: { type: 'string', description: 'Optional Jira issue type (e.g., Story, Bug, Hotfix)' },
        branchType: { type: 'string', description: 'Optional explicit {branchType}' },
        fixVersion: { type: 'string', description: 'Optional Jira Fix Version / release' },
        release: { type: 'string', description: 'Optional release identifier' },
        env: { type: 'string', description: 'Optional environment name' },
        user: { type: 'string', description: 'Optional developer handle' },
        labels: { type: 'array', items: { type: 'string' }, description: 'Optional Jira labels for promotionBranchRules' },
        createTargetBranchIfMissing: { type: 'boolean', description: 'Legacy mode only: override git.autoCreatePromotionBranch' },
        draft: { type: 'boolean', default: false },
      },
    },
  },
  async (args) => {
    const { title, body, sourceBranch, targetBranch, draft = false } = args;
    const s = getGitSettings();
    const source = assertSafeRefName(sourceBranch || (await getCurrentBranch()), 'sourceBranch');
    let target;
    let targetResolution;
    let targetStage = null;
    let resolved = null;
    if (s.pipeline) {
      const releaseStage = releaseStageForBranch(s.pipeline, source);
      const defaultStage = releaseStage || s.pipeline.featureTarget;
      target = assertSafeRefName(targetBranch || defaultStage.branch, 'targetBranch');
      targetStage = assertPipelinePr(s.pipeline, source, target);
      targetResolution = targetBranch
        ? `override (pipeline stage ${targetStage.name})`
        : releaseStage
          ? `pipeline release stage (${releaseStage.name})`
          : `pipeline.featureTarget (${defaultStage.name})`;
    } else {
      const gitUser = await getEffectiveGitUser(args.gitUser || args.user);
      resolved = resolveBranchNames(s.rawGitConfig, { ...args, gitUser, user: gitUser, targetBranch });
      target = assertSafeRefName(resolved.promotionBranch, 'targetBranch');
      targetResolution = resolved.promotionSource;
    }
    if (source === target) {
      throw new Error(`sourceBranch and targetBranch cannot both be "${source}".`);
    }
    const gate = assertGates(config, projectRoot, 'pr', { currentBranch: source });
    assertReleaseSource(s, source, gate);
    await assertStageDeployment(targetStage, source, { requireClean: true });

    // Legacy mode only: ensure a dynamic promotion target branch exists on remote before opening PR
    let createdTargetBranch = false;
    const shouldEnsure =
      !s.pipeline &&
      (args.createTargetBranchIfMissing !== undefined
        ? Boolean(args.createTargetBranchIfMissing)
        : s.autoCreatePromotionBranch);
    const isProtectedTarget = s.protectedBranches.includes(target);
    if (shouldEnsure && !isProtectedTarget) {
      try {
        const lsRemote = await runGit(['ls-remote', '--heads', s.remoteName, target]);
        if (!lsRemote.stdout.trim()) {
          const base = assertSafeRefName(resolved.baseBranch, 'baseBranch');
          await runGit(['fetch', s.remoteName, base]);
          await runGit(['push', s.remoteName, `${s.remoteName}/${base}:refs/heads/${target}`]);
          createdTargetBranch = true;
        }
      } catch (ensureErr) {
        throw new Error(
          `Promotion branch "${target}" does not exist on "${s.remoteName}" and could not be created from "${resolved.baseBranch}": ${ensureErr.message}`
        );
      }
    }

    const remote = await getRemoteInfo(s.remoteName);
    const provider = detectProvider(remote.parsed, s.provider);
    const envOverrides = {
      ...process.env,
      AZURE_DEVOPS_ORG: s.azureDevOpsOrg || process.env.AZURE_DEVOPS_ORG || '',
      AZURE_DEVOPS_PROJECT: s.azureDevOpsProject || process.env.AZURE_DEVOPS_PROJECT || '',
    };
    const result = await createPullRequest({
      provider,
      parsed: remote.parsed,
      token: s.token,
      username: s.username,
      apiUrl: s.apiUrl,
      envOverrides,
      timeoutMs: s.timeoutMs,
      title,
      body,
      sourceBranch: source,
      targetBranch: target,
      draft,
    }).catch((err) => {
      if (err.status === 401 || err.status === 403 || err.isSsoIntercept) {
        const ssoUrlNote = err.ssoHeader ? `\nAuthorize SSO using: ${err.ssoHeader}` : '';
        throw new Error(
          `${err.message}${ssoUrlNote}\nSSO tip (Git API): if your organization enforces SAML/SSO, ensure your PAT is SSO-authorized (e.g., on GitHub click "Configure SSO -> Authorize" next to your token). If your company forbids PATs, leave GIT_TOKEN blank to use GCM browser SSO for git push and open the PR manually.`
        );
      }
      throw err;
    });
    let releaseApprovalConsumed = false;
    if (gate.release) {
      try {
        releaseApprovalConsumed = completeRelease(config, projectRoot);
      } catch (stateErr) {
        server.log('warn', `Could not consume releaseApproved in state file: ${stateErr.message}`);
      }
    }
    return {
      ...result,
      targetResolution,
      createdTargetBranch,
      releaseApprovalConsumed,
    };
  }
);

server.registerTool(
  {
    name: 'git_preview_release',
    description: 'Read-only preview for a release stage: proposed release branch name and the commits on the cherry-pick source branch (e.g. qa) whose changes are not yet on the release base (e.g. main). Show this list to the developer for approval before git_create_release_branch.',
    inputSchema: {
      type: 'object',
      required: ['stage'],
      properties: {
        stage: { type: 'string', description: 'Release stage name or branch from pipeline.stages (e.g., main)' },
        jiraIds: { type: 'array', items: { type: 'string' }, description: 'Optional Jira IDs; only commits mentioning them are listed' },
      },
    },
  },
  async ({ stage: stageName, jiraIds = [] }) => {
    const s = getGitSettings();
    const stage = requireReleaseStage(s, stageName);
    const commits = await releaseCandidates(s, stage, jiraIds);
    return {
      stage: stage.name,
      targetBranch: stage.branch,
      orgAlias: stage.orgAlias || '(none)',
      requireDeploy: stage.requireDeploy,
      testLevel: stage.testLevel || '(none)',
      createFrom: stage.promoteVia.createFrom,
      cherryPickFrom: stage.promoteVia.cherryPickFrom,
      proposedBranch: renderReleaseBranch(stage, { lowercase: s.lowercaseBranchNames }),
      commitCount: commits.length,
      commits,
      nextStep:
        'Ask the developer to approve the exact commits. Only after explicit approval record state.release = { stage, approvedCommits: [<full SHAs>] } and approvedGates.releaseApproved = true, then call git_create_release_branch.',
    };
  }
);

server.registerTool(
  {
    name: 'git_create_release_branch',
    description: 'Create a release branch from the release stage createFrom branch and cherry-pick (-x) the developer-approved commits from cherryPickFrom, oldest first. On conflict it aborts, removes the new branch and reports the conflicting commit. Requires approvedGates.releaseApproved and matching state.release.approvedCommits.',
    inputSchema: {
      type: 'object',
      required: ['stage', 'commits'],
      properties: {
        stage: { type: 'string', description: 'Release stage name or branch (e.g., main)' },
        commits: { type: 'array', items: { type: 'string' }, description: 'Commit SHAs from git_preview_release approved by the developer' },
        branchName: { type: 'string', description: 'Optional explicit release branch name (must keep the template prefix)' },
      },
    },
  },
  async ({ stage: stageName, commits, branchName }) => {
    const s = getGitSettings();
    const stage = requireReleaseStage(s, stageName);
    if (!Array.isArray(commits) || commits.length === 0) throw new Error('Provide the approved commit SHAs to cherry-pick.');
    const gate = assertGates(config, projectRoot, 'release');

    const preStatus = await getStatusSummary();
    if (!preStatus.clean) {
      throw new Error(`Working tree has ${preStatus.changedCount} uncommitted file(s). Clean or stash before creating a release branch.`);
    }

    const toFullSha = async (ref) =>
      (await runGit(['rev-parse', '--verify', `${assertSafeRefName(ref, 'commit')}^{commit}`])).stdout.trim();
    const requested = new Set();
    for (const c of commits) requested.add(await toFullSha(c));

    if (gate.enforced) {
      const rel = gate.state.release || {};
      if (rel.stage && rel.stage !== stage.name) {
        throw new Error(`GATE BLOCK (release): approval recorded for stage "${rel.stage}", not "${stage.name}".`);
      }
      const approved = new Set();
      for (const c of Array.isArray(rel.approvedCommits) ? rel.approvedCommits : []) approved.add(await toFullSha(c));
      const same = approved.size === requested.size && [...requested].every((c) => approved.has(c));
      if (!same) {
        throw new Error('GATE BLOCK (release): requested commits do not match state.release.approvedCommits approved by the developer.');
      }
    }

    const candidates = await releaseCandidates(s, stage);
    const pending = new Set(candidates.map((c) => c.sha));
    const notPending = [...requested].filter((c) => !pending.has(c));
    if (notPending.length) {
      throw new Error(
        `Not pending on ${stage.promoteVia.cherryPickFrom} (already in ${stage.promoteVia.createFrom} or unknown): ${notPending.map((c) => c.slice(0, 8)).join(', ')}`
      );
    }
    const ordered = candidates.filter((c) => requested.has(c.sha));

    const branch = assertSafeRefName(branchName || renderReleaseBranch(stage, { lowercase: s.lowercaseBranchNames }), 'release branch');
    if (!branch.startsWith(releasePrefix(stage))) {
      throw new Error(`Release branch must start with "${releasePrefix(stage)}".`);
    }
    if (s.protectedBranches.includes(branch)) throw new Error(`Refusing to use protected branch "${branch}" as a release branch.`);
    const localExists = (await runGit(['branch', '--list', branch])).stdout.trim();
    const remoteExists = (await runGit(['ls-remote', '--heads', s.remoteName, branch])).stdout.trim();
    if (localExists || remoteExists) throw new Error(`Release branch "${branch}" already exists.`);

    const previousBranch = preStatus.branch;
    await runGit(['checkout', '--no-track', '-b', branch, `${s.remoteName}/${stage.promoteVia.createFrom}`]);
    const picked = [];
    for (const c of ordered) {
      try {
        await runGit(['cherry-pick', '-x', c.sha]);
        picked.push(c.short);
      } catch (err) {
        await runGit(['cherry-pick', '--abort']).catch(() => {});
        await runGit(['checkout', previousBranch]).catch(() => {});
        await runGit(['branch', '-D', branch]).catch(() => {});
        return {
          created: false,
          conflict: { commit: c.short, subject: c.subject },
          cherryPickedBeforeConflict: picked,
          message: `Cherry-pick of ${c.short} conflicted; the release branch was removed. Resolve by adjusting the commit selection or fixing on ${stage.promoteVia.cherryPickFrom}.`,
          error: err.message,
        };
      }
    }

    let stateRecorded = false;
    try {
      stateRecorded = recordRelease(config, projectRoot, {
        stage: stage.name,
        branch,
        targetBranch: stage.branch,
        commits: ordered.map((c) => c.sha),
      });
    } catch (stateErr) {
      server.log('warn', `Could not record release in state file: ${stateErr.message}`);
    }

    return {
      created: true,
      stateReleaseRecorded: stateRecorded,
      releaseBranch: branch,
      createdFrom: `${s.remoteName}/${stage.promoteVia.createFrom}`,
      targetBranch: stage.branch,
      cherryPicked: picked,
      requireDeploy: stage.requireDeploy,
      nextStep: stage.requireDeploy
        ? `Deploy to "${stage.orgAlias}" (pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch ${stage.branch} -Deploy), then git_push_branch and git_create_pull_request.`
        : 'git_push_branch, then git_create_pull_request.',
    };
  }
);

server.registerTool(
  {
    name: 'git_list_pull_requests',
    description: 'List pull requests / merge requests to check for duplicates or review status.',
    inputSchema: {
      type: 'object',
      properties: {
        sourceBranch: { type: 'string' },
        state: { type: 'string', enum: ['open', 'closed', 'all'], default: 'open' },
      },
    },
  },
  async ({ sourceBranch, state = 'open' }) => {
    const s = getGitSettings();
    const remote = await getRemoteInfo(s.remoteName);
    const provider = detectProvider(remote.parsed, s.provider);
    const envOverrides = {
      ...process.env,
      AZURE_DEVOPS_ORG: s.azureDevOpsOrg || process.env.AZURE_DEVOPS_ORG || '',
      AZURE_DEVOPS_PROJECT: s.azureDevOpsProject || process.env.AZURE_DEVOPS_PROJECT || '',
    };
    return listPullRequests({
      provider,
      parsed: remote.parsed,
      token: s.token,
      username: s.username,
      apiUrl: s.apiUrl,
      envOverrides,
      timeoutMs: s.timeoutMs,
      sourceBranch,
      state,
    });
  }
);

// Annotations let MCP clients (VS Code Copilot etc.) prompt the human before risky tools run.
// Do NOT enable "auto-approve" for the destructive / open-world tools below.
const READ_ONLY = { readOnlyHint: true, destructiveHint: false, openWorldHint: false };
server.setAnnotations({
  git_get_config: READ_ONLY,
  git_whoami: READ_ONLY,
  git_status: READ_ONLY,
  git_list_branches: READ_ONLY,
  git_resolve_branch_names: READ_ONLY,
  git_diff: READ_ONLY,
  git_log: READ_ONLY,
  git_list_pull_requests: { readOnlyHint: true, destructiveHint: false, openWorldHint: true },
  git_preview_release: { readOnlyHint: true, destructiveHint: false, openWorldHint: true },
  git_create_release_branch: { readOnlyHint: false, destructiveHint: false, openWorldHint: true },
  git_pull_branch: { readOnlyHint: false, destructiveHint: false, openWorldHint: true },
  git_create_feature_branch: { readOnlyHint: false, destructiveHint: false, openWorldHint: true },
  git_stage_and_commit: { readOnlyHint: false, destructiveHint: false, openWorldHint: false },
  git_push_branch: { readOnlyHint: false, destructiveHint: true, openWorldHint: true },
  git_create_pull_request: { readOnlyHint: false, destructiveHint: true, openWorldHint: true },
});

server.start();
