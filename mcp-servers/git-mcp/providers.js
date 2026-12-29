/**
 * Generic Git remote URL parser & PR/MR provider adapters.
 * Supports: github, gitlab, bitbucket (Cloud), bitbucket-server (Server/DC),
 * azure-devops, and generic (compare URL fallback).
 */
'use strict';

const { requestJson } = require('../shared/http-client');

function stripCredentialsFromUrl(urlStr) {
  return String(urlStr || '').replace(/(https?:\/\/)[^@/\s]+@/gi, '$1');
}

function parseRemoteUrl(remoteUrl) {
  const clean = stripCredentialsFromUrl(String(remoteUrl || '').trim());
  if (!clean) return null;

  // SSH scp-style: git@host:owner/repo.git
  let m = clean.match(/^[^@\s]+@([^:\s/]+):(.+?)(?:\.git)?$/);
  if (m) {
    const host = m[1];
    const repoPath = m[2].replace(/^\/+/, '');
    return { host, origin: `https://${host}`, repoPath, raw: clean };
  }

  // Standard URL: https://host/owner/repo.git or ssh://git@host/owner/repo.git
  try {
    const u = new URL(clean);
    const repoPath = u.pathname
      .replace(/^\/+/, '')
      .replace(/\.git$/i, '')
      .replace(/\/+$/, '');
    const proto = u.protocol === 'http:' ? 'http:' : 'https:';
    return {
      host: u.host,
      origin: `${proto}//${u.host}`,
      repoPath,
      raw: clean,
    };
  } catch {
    return null;
  }
}

function detectProvider(parsed, configuredProvider = 'auto') {
  const pref = String(configuredProvider || 'auto').toLowerCase();
  if (pref && pref !== 'auto') return pref;
  if (!parsed) return 'generic';

  const host = parsed.host.toLowerCase();
  const rp = parsed.repoPath.toLowerCase();
  if (host.includes('github')) return 'github';
  if (host.includes('gitlab')) return 'gitlab';
  if (host === 'bitbucket.org' || host.endsWith('.bitbucket.org')) return 'bitbucket';
  if (host.includes('bitbucket') && (rp.startsWith('scm/') || rp.includes('/projects/'))) {
    return 'bitbucket-server';
  }
  if (host.includes('dev.azure.com') || host.includes('visualstudio.com') || rp.includes('/_git/')) {
    return 'azure-devops';
  }
  return 'generic';
}

function getRepoParts(provider, parsed, env = process.env) {
  if (!parsed) return {};
  const parts = parsed.repoPath.split('/').filter(Boolean);
  if (provider === 'azure-devops') {
    const hostLower = (parsed.host || '').toLowerCase();
    const vsSubdomainOrg = hostLower.endsWith('.visualstudio.com')
      ? hostLower.split('.')[0]
      : '';
    // Format: org/project/_git/repo OR tfs/collection/project/_git/repo OR <org>.visualstudio.com/project/_git/repo
    const gitIdx = parts.indexOf('_git');
    if (gitIdx >= 1) {
      const repo = parts[gitIdx + 1] || '';
      const project = env.AZURE_DEVOPS_PROJECT || parts[gitIdx - 1] || '';
      const org =
        env.AZURE_DEVOPS_ORG ||
        parts.slice(0, gitIdx - 1).join('/') ||
        vsSubdomainOrg ||
        '';
      return { org, project, repo };
    }
    return {
      org: env.AZURE_DEVOPS_ORG || vsSubdomainOrg || parts[0] || '',
      project: env.AZURE_DEVOPS_PROJECT || parts[1] || '',
      repo: parts[parts.length - 1] || '',
    };
  }
  if (provider === 'bitbucket-server') {
    // scm/PROJECT/repo.git
    if (parts[0] === 'scm' && parts.length >= 3) {
      return { projectKey: parts[1].toUpperCase(), repoSlug: parts[2] };
    }
    return { projectKey: (parts[0] || '').toUpperCase(), repoSlug: parts[1] || '' };
  }
  // github, gitlab, bitbucket
  const owner = parts.slice(0, -1).join('/');
  const repo = parts[parts.length - 1] || '';
  return { owner, repo, fullPath: parsed.repoPath };
}

function getApiBase(provider, parsed, overrideApiUrl) {
  if (overrideApiUrl) return overrideApiUrl.replace(/\/+$/, '');
  if (!parsed) return '';
  switch (provider) {
    case 'github':
      return parsed.host.toLowerCase() === 'github.com'
        ? 'https://api.github.com'
        : `${parsed.origin}/api/v3`;
    case 'gitlab':
      return `${parsed.origin}/api/v4`;
    case 'bitbucket':
      return 'https://api.bitbucket.org/2.0';
    case 'bitbucket-server':
      return `${parsed.origin}/rest/api/1.0`;
    case 'azure-devops':
      return parsed.origin;
    default:
      return '';
  }
}

async function createPullRequest({
  provider,
  parsed,
  token,
  username,
  apiUrl,
  envOverrides = process.env,
  timeoutMs = 30000,
  title,
  body,
  sourceBranch,
  targetBranch,
  draft = false,
}) {
  if (provider === 'generic' || !token) {
    return {
      created: false,
      mode: 'manual',
      provider,
      message: !token
        ? 'GIT_TOKEN is not set. Returning PR details so you can open the PR manually or provide your personal GIT_TOKEN.'
        : `Provider "${provider}" uses generic Git CLI mode. Open the PR in your Git host UI using the details below.`,
      pullRequest: {
        title,
        sourceBranch,
        targetBranch,
        body,
        repository: parsed ? parsed.raw : '(unknown)',
      },
    };
  }

  const base = getApiBase(provider, parsed, apiUrl);
  const parts = getRepoParts(provider, parsed, envOverrides);

  if (provider === 'github') {
    const res = await requestJson(`${base}/repos/${parts.owner}/${parts.repo}/pulls`, {
      method: 'POST',
      timeoutMs,
      headers: {
        Authorization: `Bearer ${token}`,
        Accept: 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
      body: { title, body, head: sourceBranch, base: targetBranch, draft: Boolean(draft) },
    });
    return {
      created: true,
      provider,
      number: res.data.number,
      url: res.data.html_url,
      state: res.data.state,
      title: res.data.title,
      sourceBranch,
      targetBranch,
    };
  }

  if (provider === 'gitlab') {
    const encoded = encodeURIComponent(parts.fullPath);
    const res = await requestJson(`${base}/projects/${encoded}/merge_requests`, {
      method: 'POST',
      timeoutMs,
      headers: { 'PRIVATE-TOKEN': token },
      body: {
        source_branch: sourceBranch,
        target_branch: targetBranch,
        title: draft ? `Draft: ${title}` : title,
        description: body,
      },
    });
    return {
      created: true,
      provider,
      number: res.data.iid,
      url: res.data.web_url,
      state: res.data.state,
      title: res.data.title,
      sourceBranch,
      targetBranch,
    };
  }

  if (provider === 'bitbucket') {
    const auth = username
      ? `Basic ${Buffer.from(`${username}:${token}`, 'utf8').toString('base64')}`
      : `Bearer ${token}`;
    const res = await requestJson(`${base}/repositories/${parts.owner}/${parts.repo}/pullrequests`, {
      method: 'POST',
      timeoutMs,
      headers: { Authorization: auth },
      body: {
        title,
        description: body,
        source: { branch: { name: sourceBranch } },
        destination: { branch: { name: targetBranch } },
      },
    });
    return {
      created: true,
      provider,
      number: res.data.id,
      url: res.data.links?.html?.href || '',
      state: res.data.state,
      title: res.data.title,
      sourceBranch,
      targetBranch,
    };
  }

  if (provider === 'bitbucket-server') {
    const res = await requestJson(
      `${base}/projects/${encodeURIComponent(parts.projectKey)}/repos/${encodeURIComponent(parts.repoSlug)}/pull-requests`,
      {
        method: 'POST',
        timeoutMs,
        headers: { Authorization: `Bearer ${token}` },
        body: {
          title,
          description: body,
          fromRef: { id: `refs/heads/${sourceBranch}` },
          toRef: { id: `refs/heads/${targetBranch}` },
        },
      }
    );
    return {
      created: true,
      provider,
      number: res.data.id,
      url: res.data.links?.self?.[0]?.href || '',
      state: res.data.state,
      title: res.data.title,
      sourceBranch,
      targetBranch,
    };
  }

  if (provider === 'azure-devops') {
    const auth = `Basic ${Buffer.from(`${username || ''}:${token}`, 'utf8').toString('base64')}`;
    const url = `${base}/${parts.org}/${encodeURIComponent(parts.project)}/_apis/git/repositories/${encodeURIComponent(parts.repo)}/pullrequests?api-version=7.1`;
    const res = await requestJson(url, {
      method: 'POST',
      timeoutMs,
      headers: { Authorization: auth },
      body: {
        sourceRefName: `refs/heads/${sourceBranch}`,
        targetRefName: `refs/heads/${targetBranch}`,
        title,
        description: body,
        isDraft: Boolean(draft),
      },
    });
    return {
      created: true,
      provider,
      number: res.data.pullRequestId,
      url: `${base}/${parts.org}/${encodeURIComponent(parts.project)}/_git/${encodeURIComponent(parts.repo)}/pullrequest/${res.data.pullRequestId}`,
      state: res.data.status,
      title: res.data.title,
      sourceBranch,
      targetBranch,
    };
  }

  throw new Error(`Unsupported Git provider: ${provider}`);
}

async function listPullRequests({
  provider,
  parsed,
  token,
  username,
  apiUrl,
  envOverrides = process.env,
  timeoutMs = 30000,
  sourceBranch,
  state = 'open',
}) {
  if (provider === 'generic' || !token) {
    return { provider, pullRequests: [], note: 'API listing requires a supported provider and GIT_TOKEN.' };
  }
  const base = getApiBase(provider, parsed, apiUrl);
  const parts = getRepoParts(provider, parsed, envOverrides);

  if (provider === 'github') {
    const qs = new URLSearchParams({ state, per_page: '20' });
    if (sourceBranch) qs.set('head', `${parts.owner}:${sourceBranch}`);
    const res = await requestJson(`${base}/repos/${parts.owner}/${parts.repo}/pulls?${qs}`, {
      timeoutMs,
      headers: { Authorization: `Bearer ${token}`, Accept: 'application/vnd.github+json' },
    });
    return {
      provider,
      pullRequests: (res.data || []).map((p) => ({
        number: p.number,
        title: p.title,
        state: p.state,
        sourceBranch: p.head?.ref,
        targetBranch: p.base?.ref,
        url: p.html_url,
      })),
    };
  }

  if (provider === 'gitlab') {
    const encoded = encodeURIComponent(parts.fullPath);
    const glState = state === 'open' ? 'opened' : state;
    const qs = new URLSearchParams({ state: glState, per_page: '20' });
    if (sourceBranch) qs.set('source_branch', sourceBranch);
    const res = await requestJson(`${base}/projects/${encoded}/merge_requests?${qs}`, {
      timeoutMs,
      headers: { 'PRIVATE-TOKEN': token },
    });
    return {
      provider,
      pullRequests: (res.data || []).map((p) => ({
        number: p.iid,
        title: p.title,
        state: p.state,
        sourceBranch: p.source_branch,
        targetBranch: p.target_branch,
        url: p.web_url,
      })),
    };
  }

  if (provider === 'bitbucket') {
    const auth = username
      ? `Basic ${Buffer.from(`${username}:${token}`, 'utf8').toString('base64')}`
      : `Bearer ${token}`;
    const res = await requestJson(
      `${base}/repositories/${parts.owner}/${parts.repo}/pullrequests?state=${encodeURIComponent(state.toUpperCase())}&pagelen=20`,
      { timeoutMs, headers: { Authorization: auth } }
    );
    return {
      provider,
      pullRequests: (res.data?.values || []).map((p) => ({
        number: p.id,
        title: p.title,
        state: p.state,
        sourceBranch: p.source?.branch?.name,
        targetBranch: p.destination?.branch?.name,
        url: p.links?.html?.href,
      })),
    };
  }

  if (provider === 'bitbucket-server') {
    const res = await requestJson(
      `${base}/projects/${encodeURIComponent(parts.projectKey)}/repos/${encodeURIComponent(parts.repoSlug)}/pull-requests?state=${encodeURIComponent(state.toUpperCase())}&limit=20`,
      { timeoutMs, headers: { Authorization: `Bearer ${token}` } }
    );
    return {
      provider,
      pullRequests: (res.data?.values || []).map((p) => ({
        number: p.id,
        title: p.title,
        state: p.state,
        sourceBranch: p.fromRef?.displayId,
        targetBranch: p.toRef?.displayId,
        url: p.links?.self?.[0]?.href,
      })),
    };
  }

  if (provider === 'azure-devops') {
    const auth = `Basic ${Buffer.from(`${username || ''}:${token}`, 'utf8').toString('base64')}`;
    const azStatus = state === 'open' ? 'active' : state;
    const url = `${base}/${parts.org}/${encodeURIComponent(parts.project)}/_apis/git/repositories/${encodeURIComponent(parts.repo)}/pullrequests?searchCriteria.status=${encodeURIComponent(azStatus)}&api-version=7.1`;
    const res = await requestJson(url, { timeoutMs, headers: { Authorization: auth } });
    return {
      provider,
      pullRequests: (res.data?.value || []).map((p) => ({
        number: p.pullRequestId,
        title: p.title,
        state: p.status,
        sourceBranch: (p.sourceRefName || '').replace(/^refs\/heads\//, ''),
        targetBranch: (p.targetRefName || '').replace(/^refs\/heads\//, ''),
        url: `${base}/${parts.org}/${encodeURIComponent(parts.project)}/_git/${encodeURIComponent(parts.repo)}/pullrequest/${p.pullRequestId}`,
      })),
    };
  }

  return { provider, pullRequests: [] };
}

module.exports = {
  stripCredentialsFromUrl,
  parseRemoteUrl,
  detectProvider,
  getRepoParts,
  getApiBase,
  createPullRequest,
  listPullRequests,
};
