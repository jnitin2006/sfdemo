/**
 * Loads sdlc.config.json and an optional git-ignored .env file (project root ONLY)
 * without overriding explicit environment variables injected by VS Code or the OS shell.
 */
'use strict';

const fs = require('node:fs');
const path = require('node:path');

function parseDotEnv(content) {
  const vars = {};
  const lines = content.split(/\r?\n/);
  for (const raw of lines) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq === -1) continue;
    const key = line.slice(0, eq).trim();
    let val = line.slice(eq + 1).trim();
    if (
      (val.startsWith('"') && val.endsWith('"')) ||
      (val.startsWith("'") && val.endsWith("'"))
    ) {
      val = val.slice(1, -1);
    }
    if (key) vars[key] = val;
  }
  return vars;
}

function findFileUpwards(startDir, fileName, maxDepth = 6) {
  let dir = path.resolve(startDir);
  for (let i = 0; i <= maxDepth; i++) {
    const candidate = path.join(dir, fileName);
    if (fs.existsSync(candidate)) return candidate;
    const parent = path.dirname(dir);
    if (parent === dir) break;
    dir = parent;
  }
  return null;
}

/**
 * Only reads <baseDir>/.env. It deliberately does NOT walk up parent folders, so an unrelated
 * .env belonging to another project/user directory is never silently picked up.
 */
function loadDotEnv(baseDir) {
  const envPath = path.join(path.resolve(baseDir), '.env');
  if (!fs.existsSync(envPath)) return null;
  try {
    const parsed = parseDotEnv(fs.readFileSync(envPath, 'utf8'));
    for (const [k, v] of Object.entries(parsed)) {
      if (process.env[k] === undefined || process.env[k] === '') {
        process.env[k] = v;
      }
    }
    return envPath;
  } catch {
    return null;
  }
}

function loadSdlcConfig(startDir = process.cwd()) {
  const explicit = process.env.SDLC_CONFIG_PATH;
  let configPath = null;
  if (explicit && fs.existsSync(explicit)) {
    configPath = path.resolve(explicit);
  } else {
    configPath = findFileUpwards(startDir, 'sdlc.config.json');
  }

  const projectRoot = configPath ? path.dirname(configPath) : path.resolve(startDir);
  const envPath = loadDotEnv(projectRoot);

  let config = {};
  if (configPath) {
    const raw = fs.readFileSync(configPath, 'utf8');
    config = JSON.parse(raw);
  }
  return { config, configPath, projectRoot, envPath };
}

function envOr(name, fallback = '') {
  const v = process.env[name];
  return v !== undefined && v !== '' ? v : fallback;
}

/**
 * Resolve a config-supplied relative path and guarantee it stays inside projectRoot
 * (prevents a tampered config from pointing state/log files at arbitrary locations).
 */
function resolveInsideRoot(projectRoot, relPath) {
  const root = path.resolve(projectRoot);
  const resolved = path.resolve(root, String(relPath || ''));
  const rel = path.relative(root, resolved);
  if (!rel || rel.startsWith('..') || path.isAbsolute(rel)) {
    throw new Error(`Path "${relPath}" must stay inside the project root.`);
  }
  return resolved;
}

module.exports = { loadSdlcConfig, loadDotEnv, parseDotEnv, envOr, resolveInsideRoot };
