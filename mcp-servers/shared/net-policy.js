/**
 * Outbound network policy for the MCP servers.
 *
 * Credentials (Jira / Git tokens) are only ever sent to hosts on an allow-list.
 * Default list = well-known SaaS endpoints. Self-hosted / enterprise hosts
 * (e.g. jira.company.com, github.company.com) must be added by the DEVELOPER via the
 * SDLC_ALLOWED_HOSTS environment variable or their git-ignored .env file -
 * deliberately NOT via sdlc.config.json, because that file is committed to the repo and a
 * malicious pull request could otherwise redirect tokens to an attacker's host.
 *
 * SDLC_ALLOWED_HOSTS format: comma/space separated hostnames, "*.example.com" wildcards allowed.
 */
'use strict';

const DEFAULT_ALLOWED_HOSTS = Object.freeze([
  'api.github.com',
  'github.com',
  'gitlab.com',
  'api.bitbucket.org',
  'bitbucket.org',
  'dev.azure.com',
  '*.visualstudio.com',
  '*.atlassian.net',
]);

function parseHostList(value) {
  return String(value || '')
    .split(/[\s,;]+/)
    .map((h) => h.trim().toLowerCase())
    .filter(Boolean);
}

function getAllowedHosts(extra = process.env.SDLC_ALLOWED_HOSTS) {
  return [...DEFAULT_ALLOWED_HOSTS, ...parseHostList(extra)];
}

function hostMatches(hostname, pattern) {
  const host = String(hostname || '').toLowerCase();
  const pat = String(pattern || '').toLowerCase();
  if (!host || !pat) return false;
  if (pat.startsWith('*.')) {
    const suffix = pat.slice(1); // ".example.com"
    return host.endsWith(suffix) && host.length > suffix.length;
  }
  return host === pat;
}

function isHostAllowed(hostname, allowedHosts = getAllowedHosts()) {
  return allowedHosts.some((p) => hostMatches(hostname, p));
}

module.exports = { DEFAULT_ALLOWED_HOSTS, parseHostList, getAllowedHosts, hostMatches, isHostAllowed };
