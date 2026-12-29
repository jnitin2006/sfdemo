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
const { assertGates, recordFeatureBranch } = require('../shared/gates');
const {
  stripCredentialsFromUrl,
  parseRemoteUrl,
  detectProvider,
  createPullRequest,
  listPullRequests,
} = require('./providers');
const { resolveBranchNames } = require('./branch-template');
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
  return {
    rawGitConfig: gitCfg,
    provider: envOr('GIT_PROVIDER', gitCfg.provider || 'auto').toLowerCase(),
    ssoEnabled: gitCfg.ssoEnabled !== false,
    apiUrl: envOr('GIT_API_URL', gitCfg.apiUrl || ''),
    remoteName: gitCfg.remoteName || 'origin',
    baseBranch: gitCfg.baseBranch || 'master',
    baseBranchTemplate: gitCfg.baseBranchTemplate || '',
    targetPrBranch: gitCfg.targetPrBranch || 'develop',
    promotionBranchTemplate: gitCfg.promotionBranchTemplate || '',
    autoCreatePromotionBranch: Boolean(gitCfg.autoCreatePromotionBranch),
    promotionBranchRules: gitCfg.promotionBranchRules || [],
    branchTypeMap: gitCfg.branchTypeMap || { default: 'feature' },
    lowercaseBranchNames: gitCfg.lowercaseBranchNames !== false,
    slugMaxLength: Number(gitCfg.slugMaxLength) || 48,
    // Config can add protected branches but never remove the baseline set.
    protectedBranches: unionList(BASELINE_PROTECTED_BRANCHES, gitCfg.protectedBranches),
    featureBranchTemplate: gitCfg.featureBranchTemplate || '{branchType}/{jiraId}-{slug}',
    commitMessageTemplate: gitCfg.commitMessageTemplate || '{jiraId}: {summary}',
    prTitleTemplate: gitCfg.prTitleTemplate || '{jiraId}: {summary}',
    allowForcePush: Boolean(gitCfg.allowForcePush),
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
    return {
      configPath,
      projectRoot,
      remoteName: s.remoteName,
      remoteUrl: remote.rawRedacted || '(not configured)',
      detectedProvider: provider,
      ssoEnabled: s.ssoEnabled,
      baseBranch: s.baseBranch,
      baseBranchTemplate: s.baseBranchTemplate,
      targetPrBranch: s.targetPrBranch,
      promotionBranchTemplate: s.promotionBranchTemplate,
      autoCreatePromotionBranch: s.autoCreatePromotionBranch,
      promotionBranchRules: s.promotionBranchRules,
      branchTypeMap: s.branchTypeMap,
      lowercaseBranchNames: s.lowercaseBranchNames,
      slugMaxLength: s.slugMaxLength,
      protectedBranches: s.protectedBranches,
      featureBranchTemplate: s.featureBranchTemplate,
      apiUrlOverride: s.apiUrl || '(auto)',
      timeoutMs: s.timeoutMs,
      commitMessageTemplate: s.commitMessageTemplate,
      prTitleTemplate: s.prTitleTemplate,
      hasGitToken: Boolean(s.token),
      allowForcePush: s.allowForcePush,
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
    return resolveBranchNames(s.rawGitConfig, { ...(args || {}), gitUser, user: gitUser });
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
      promotionSource: resolved.promotionSource,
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
    assertGates(config, projectRoot, 'pr', { currentBranch: target });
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
    description: 'Create a Pull Request / Merge Request on GitHub, GitLab, Bitbucket, or Azure DevOps. Target promotion branch is resolved dynamically from promotionBranchRules / promotionBranchTemplate (falling back to targetPrBranch) unless explicitly overridden.',
    inputSchema: {
      type: 'object',
      required: ['title', 'body'],
      properties: {
        title: { type: 'string' },
        body: { type: 'string' },
        sourceBranch: { type: 'string', description: 'Defaults to current branch' },
        targetBranch: { type: 'string', description: 'Optional explicit override (otherwise resolved from promotionBranchRules / promotionBranchTemplate / targetPrBranch)' },
        jiraId: { type: 'string', description: 'Optional Jira ID for dynamic target resolution' },
        summary: { type: 'string', description: 'Optional summary for dynamic target resolution' },
        issueType: { type: 'string', description: 'Optional Jira issue type (e.g., Story, Bug, Hotfix)' },
        branchType: { type: 'string', description: 'Optional explicit {branchType}' },
        fixVersion: { type: 'string', description: 'Optional Jira Fix Version / release' },
        release: { type: 'string', description: 'Optional release identifier' },
        env: { type: 'string', description: 'Optional environment name' },
        user: { type: 'string', description: 'Optional developer handle' },
        labels: { type: 'array', items: { type: 'string' }, description: 'Optional Jira labels for promotionBranchRules' },
        createTargetBranchIfMissing: { type: 'boolean', description: 'Override git.autoCreatePromotionBranch: create & push target branch from baseBranch if absent on remote' },
        draft: { type: 'boolean', default: false },
      },
    },
  },
  async (args) => {
    const { title, body, sourceBranch, targetBranch, draft = false } = args;
    const s = getGitSettings();
    const source = assertSafeRefName(sourceBranch || (await getCurrentBranch()), 'sourceBranch');
    const gitUser = await getEffectiveGitUser(args.gitUser || args.user);
    const resolved = resolveBranchNames(s.rawGitConfig, {
      ...args,
      gitUser,
      user: gitUser,
      targetBranch,
    });
    const target = assertSafeRefName(resolved.promotionBranch, 'targetBranch');
    if (source === target) {
      throw new Error(`sourceBranch and targetBranch cannot both be "${source}".`);
    }
    assertGates(config, projectRoot, 'pr', { currentBranch: source });

    // Ensure dynamic promotion target branch exists on remote before opening PR
    let createdTargetBranch = false;
    const shouldEnsure =
      args.createTargetBranchIfMissing !== undefined
        ? Boolean(args.createTargetBranchIfMissing)
        : s.autoCreatePromotionBranch;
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
    return {
      ...result,
      targetResolution: resolved.promotionSource,
      createdTargetBranch,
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
  git_pull_branch: { readOnlyHint: false, destructiveHint: false, openWorldHint: true },
  git_create_feature_branch: { readOnlyHint: false, destructiveHint: false, openWorldHint: true },
  git_stage_and_commit: { readOnlyHint: false, destructiveHint: false, openWorldHint: false },
  git_push_branch: { readOnlyHint: false, destructiveHint: true, openWorldHint: true },
  git_create_pull_request: { readOnlyHint: false, destructiveHint: true, openWorldHint: true },
});

server.start();
