#!/usr/bin/env node
/**
 * Deterministic fingerprint of the deployable Salesforce source (salesforce.sourcePaths).
 * Hashes every tracked + untracked (non-ignored) file under the source paths via `git hash-object`,
 * so the same working-tree content gives the same fingerprint whether or not it is committed yet.
 *
 * Used to prove "what was deployed to the stage org" == "what is being committed/pushed".
 * CLI: node mcp-servers/shared/source-fingerprint.js   -> prints {"fingerprint","fileCount","sourcePaths"}
 */
'use strict';

const { execFileSync } = require('node:child_process');
const crypto = require('node:crypto');
const fs = require('node:fs');
const path = require('node:path');

function git(args, cwd, input) {
  return execFileSync('git', args, {
    cwd,
    input,
    encoding: 'utf8',
    maxBuffer: 64 * 1024 * 1024,
    env: { ...process.env, GIT_TERMINAL_PROMPT: '0' },
  });
}

function computeSourceFingerprint(projectRoot, sourcePaths) {
  const paths = (Array.isArray(sourcePaths) && sourcePaths.length ? sourcePaths : ['force-app']).map(String);
  const listed = git(['ls-files', '-z', '-c', '-o', '--exclude-standard', '--', ...paths], projectRoot)
    .split('\0')
    .filter(Boolean);
  const files = Array.from(new Set(listed))
    .filter((f) => fs.existsSync(path.join(projectRoot, f)))
    .sort();
  let blobs = [];
  if (files.length) {
    blobs = git(['hash-object', '--stdin-paths'], projectRoot, `${files.join('\n')}\n`).trim().split(/\r?\n/);
  }
  const hash = crypto.createHash('sha256');
  files.forEach((f, i) => hash.update(`${f}\0${blobs[i]}\n`));
  return { fingerprint: hash.digest('hex'), fileCount: files.length, sourcePaths: paths };
}

module.exports = { computeSourceFingerprint };

if (require.main === module) {
  const { loadSdlcConfig } = require('./config-loader');
  const { config, projectRoot } = loadSdlcConfig();
  process.stdout.write(`${JSON.stringify(computeSourceFingerprint(projectRoot, config?.salesforce?.sourcePaths))}\n`);
}
