/**
 * Dynamic Git branch & promotion branch template resolver.
 * Supports configurable templates and conditional promotion rules so neither
 * feature branch names nor promotion/PR target branches need to be hardcoded.
 */
'use strict';

function slugify(text, maxLength = 48) {
  return String(text || '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, maxLength)
    .replace(/-+$/, '');
}

function sanitizeBranchSegment(value, lowercase = true) {
  let out = String(value || '')
    .trim()
    .replace(/\s+/g, '-')
    .replace(/[~^:?*[\\@{}\x00-\x1f]+/g, '-')
    .replace(/\.{2,}/g, '.')
    .replace(/\/+/g, '/')
    .replace(/-+/g, '-')
    .replace(/^[-./]+|[-./]+$/g, '');
  if (lowercase) out = out.toLowerCase();
  return out;
}

function formatDateTokens(date = new Date()) {
  const y = String(date.getUTCFullYear());
  const m = String(date.getUTCMonth() + 1).padStart(2, '0');
  const d = String(date.getUTCDate()).padStart(2, '0');
  const hh = String(date.getUTCHours()).padStart(2, '0');
  const mm = String(date.getUTCMinutes()).padStart(2, '0');
  return {
    year: y,
    month: m,
    day: d,
    date: `${y}${m}${d}`,
    dateIso: `${y}-${m}-${d}`,
    time: `${hh}${mm}`,
  };
}

function resolveBranchType(issueType, branchTypeMap = {}) {
  const map = branchTypeMap || {};
  const raw = String(issueType || '').trim();
  if (raw) {
    // Case-insensitive lookup in branchTypeMap
    const matchKey = Object.keys(map).find(
      (k) => k.toLowerCase() === raw.toLowerCase()
    );
    if (matchKey) return map[matchKey];
  }
  return map.default || 'feature';
}

function buildVariables(context = {}, gitCfg = {}) {
  const maxSlug = Number(gitCfg.slugMaxLength) || 48;
  const jiraIdRaw = String(context.jiraId || '').trim();
  const idParts = jiraIdRaw.includes('-') ? jiraIdRaw.split('-') : [jiraIdRaw, ''];
  const projectKey =
    String(context.projectKey || '').trim() ||
    (jiraIdRaw.includes('-') ? idParts[0] : '');
  const issueNumber =
    String(context.issueNumber || '').trim() ||
    (jiraIdRaw.includes('-') ? idParts.slice(1).join('-') : '');
  const branchType =
    String(context.branchType || '').trim() ||
    resolveBranchType(context.issueType, gitCfg.branchTypeMap);
  const dates = formatDateTokens(context.now ? new Date(context.now) : new Date());
  const fixVersion = String(context.fixVersion || context.release || '').trim();
  const rawUser = String(context.gitUser || context.user || '').trim();
  const lowercase = gitCfg.lowercaseBranchNames !== false;
  const gitUserSanitized = sanitizeBranchSegment(rawUser, lowercase);

  return {
    branchType: sanitizeBranchSegment(branchType, true),
    jiraId: jiraIdRaw,
    jiraIdLower: jiraIdRaw.toLowerCase(),
    projectKey: projectKey,
    projectKeyLower: projectKey.toLowerCase(),
    issueNumber,
    issueType: sanitizeBranchSegment(context.issueType || 'story', true),
    slug: slugify(context.summary || context.slug || '', maxSlug) || 'change',
    fixVersion: sanitizeBranchSegment(fixVersion, lowercase),
    release: sanitizeBranchSegment(context.release || fixVersion, lowercase),
    env: sanitizeBranchSegment(context.env || '', lowercase),
    user: gitUserSanitized,
    gitUser: gitUserSanitized,
    baseBranch: String(context.baseBranch || '').trim(),
    ...dates,
  };
}

function renderTemplate(template, vars, { lowercase = true, asBranch = true } = {}) {
  if (!template || typeof template !== 'string') return '';

  // Handle conditional missing tokens cleanly (drop empty segments like release// or foo-)
  let rendered = template.replace(/\{([a-zA-Z0-9_]+)\}/g, (_, key) => {
    const val = vars[key];
    if (val === undefined || val === null) return '';
    return String(val);
  });

  if (asBranch) {
    // Collapse empty slash/hyphen segments left by empty optional variables
    rendered = rendered
      .split('/')
      .map((seg) => sanitizeBranchSegment(seg, lowercase))
      .filter(Boolean)
      .join('/');
  } else {
    rendered = rendered.replace(/\s+/g, ' ').trim();
  }
  return rendered;
}

function ruleMatches(rule, context, vars) {
  const when = rule?.when || {};
  const issueTypeLower = String(context.issueType || '').trim().toLowerCase();
  const branchTypeLower = String(vars.branchType || '').trim().toLowerCase();
  const labelsLower = (Array.isArray(context.labels) ? context.labels : []).map((l) =>
    String(l).trim().toLowerCase()
  );

  if (Array.isArray(when.issueTypes) && when.issueTypes.length > 0) {
    const ok = when.issueTypes.some((t) => String(t).toLowerCase() === issueTypeLower);
    if (!ok) return false;
  }
  if (Array.isArray(when.branchTypes) && when.branchTypes.length > 0) {
    const ok = when.branchTypes.some((t) => String(t).toLowerCase() === branchTypeLower);
    if (!ok) return false;
  }
  if (Array.isArray(when.labels) && when.labels.length > 0) {
    const ok = when.labels.some((l) => labelsLower.includes(String(l).toLowerCase()));
    if (!ok) return false;
  }
  if (when.requiresField) {
    const reqVal = vars[when.requiresField];
    if (!reqVal || String(reqVal).trim() === '') return false;
  }
  return true;
}

function templateHasUnresolvedRequiredValue(template, vars) {
  const tokens = Array.from(String(template || '').matchAll(/\{([a-zA-Z0-9_]+)\}/g)).map(
    (m) => m[1]
  );
  // If template relies on dynamic tokens and any is empty, treat as unmatched so fallback kicks in
  const optionalEnvTokens = new Set(['fixVersion', 'release', 'env', 'user', 'gitUser', 'projectKey', 'issueNumber']);
  return tokens.some((t) => optionalEnvTokens.has(t) && (!vars[t] || vars[t] === ''));
}

function resolveBranchNames(gitCfg = {}, context = {}) {
  const lowercase = gitCfg.lowercaseBranchNames !== false;
  const vars = buildVariables(context, gitCfg);

  // 1. Resolve Base Branch
  let baseBranch = String(context.baseBranch || '').trim();
  let baseSource = 'override';
  if (!baseBranch) {
    const baseTpl = gitCfg.baseBranchTemplate || '';
    if (baseTpl && !templateHasUnresolvedRequiredValue(baseTpl, vars)) {
      baseBranch = renderTemplate(baseTpl, vars, { lowercase, asBranch: true });
      baseSource = `baseBranchTemplate (${baseTpl})`;
    }
  }
  if (!baseBranch) {
    baseBranch = gitCfg.baseBranch || 'master';
    baseSource = 'baseBranch (default)';
  }
  vars.baseBranch = baseBranch;

  // 2. Resolve Feature Branch
  let featureBranch = String(context.branchName || '').trim();
  let featureSource = 'override';
  if (!featureBranch) {
    const featureTpl = gitCfg.featureBranchTemplate || '{branchType}/{jiraId}-{slug}';
    featureBranch = renderTemplate(featureTpl, vars, { lowercase, asBranch: true });
    featureSource = `featureBranchTemplate (${featureTpl})`;
  }

  // 3. Resolve Promotion / PR Target Branch
  let promotionBranch = String(context.targetBranch || '').trim();
  let promotionSource = 'override';
  let matchedRule = null;

  if (!promotionBranch && Array.isArray(gitCfg.promotionBranchRules)) {
    for (const rule of gitCfg.promotionBranchRules) {
      if (!rule || !rule.targetTemplate) continue;
      if (!ruleMatches(rule, context, vars)) continue;
      if (templateHasUnresolvedRequiredValue(rule.targetTemplate, vars)) continue;
      promotionBranch = renderTemplate(rule.targetTemplate, vars, {
        lowercase,
        asBranch: true,
      });
      if (promotionBranch) {
        matchedRule = rule.name || rule.targetTemplate;
        promotionSource = `promotionBranchRules (${matchedRule})`;
        break;
      }
    }
  }

  if (!promotionBranch) {
    const promoTpl = gitCfg.promotionBranchTemplate || '';
    if (promoTpl && !templateHasUnresolvedRequiredValue(promoTpl, vars)) {
      promotionBranch = renderTemplate(promoTpl, vars, { lowercase, asBranch: true });
      promotionSource = `promotionBranchTemplate (${promoTpl})`;
    }
  }

  if (!promotionBranch) {
    promotionBranch = gitCfg.targetPrBranch || 'develop';
    promotionSource = 'targetPrBranch (default)';
  }

  return {
    baseBranch,
    baseSource,
    featureBranch,
    featureSource,
    promotionBranch,
    promotionSource,
    matchedRule,
    variables: vars,
  };
}

module.exports = {
  slugify,
  sanitizeBranchSegment,
  resolveBranchType,
  formatDateTokens,
  buildVariables,
  renderTemplate,
  resolveBranchNames,
};
