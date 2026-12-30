# Security & Per-User Credential Architecture

## 1. Per-User Isolation & Enterprise SSO (No Shared Tokens)
- Every developer uses **their own** SSO-backed identity for Salesforce, Jira, and Git.
- **Never** enter a company SSO password into VS Code MCP inputs or `.env`.
- **Recommended SSO Authentication Patterns:**
  - **Git CLI (`fetch`, `pull`, `push`):** Use **Git Credential Manager (GCM)** — run `git fetch` once in the terminal to complete browser SSO login; credentials stay cached in OS Credential Manager.
  - **Git PR/MR API:** Use a **per-user SSO-authorized Personal Access Token (PAT)** (for GitHub Enterprise SAML SSO, click **Configure SSO → Authorize** on the token!). Leave `GIT_TOKEN` empty if IT forbids PATs — local Git still works and `git-mcp` returns a manual PR payload.
  - **Jira Cloud / Server / DC:** Sign in via SSO in the browser, then generate a **per-user API Token (Cloud)** or **Personal Access Token (Server/DC)** — or pass an **OAuth Bearer token** with `jira.authType: "bearer"`.
  - **HTML SSO Redirect Detection:** Both MCP servers detect `text/html` SSO login redirects and `X-GitHub-SSO` headers and surface clear remediation instructions instead of cryptic parse errors.
- `.vscode/mcp.json` uses VS Code's `promptString` (`password: true`), which stores tokens securely in the user's **OS credential store** (Windows Credential Manager / macOS Keychain / Linux Secret Service).
- **Zero tokens, passwords, or URLs with embedded credentials** are ever stored in git-tracked files, `sdlc.config.json`, or `.vscode/mcp.json`.

## 2. Hard Technical Guardrails Built Into the MCP Servers
### `jira-mcp`
- Enforces **HTTPS** by default (blocks accidental plaintext HTTP unless `JIRA_ALLOW_HTTP=true` for local mock testing).
- Redacts tokens, `Authorization` headers, and password-like env values from stderr logs and tool error outputs.
- Validates Jira issue keys before constructing API URLs.
- Supports request timeouts to prevent hanging Copilot sessions.

### `git-mcp`
- Uses Node `execFile` (no shell command interpolation) → eliminates command injection risk.
- Validates all branch/remote/ref names against safe Git ref patterns.
- Strips embedded credentials from remote URLs before displaying or returning them.
- **Blocks staging** of files matching the built-in secret baseline (`.env`, `*.pem`, `*.key`, `*.pfx`, `*.p12`, `*.jks`, `id_rsa*`, `secrets*.json`, …) plus `git.blockedStagePatterns`.
- **Blocks commits and pushes** to every `pipeline` stage branch and any branch listed in `git.protectedBranches` (added to a built-in baseline of `master`, `main`, `production`, `prod`, `release`).
- Never force-pushes (the push tool always uses an explicit, non-forced refspec).

### Enterprise hardening (both servers)
- **Host allow-list:** tokens are only sent to well-known SaaS hosts (`api.github.com`, `github.com`, `gitlab.com`, `api.bitbucket.org`, `bitbucket.org`, `dev.azure.com`, `*.visualstudio.com`, `*.atlassian.net`). Self-hosted Jira/Git hosts must be added by the developer in `SDLC_ALLOWED_HOSTS` (git-ignored `.env`), **not** in `sdlc.config.json` (a PR could tamper with it). This applies in every credential mode because the servers always read `<project root>/.env`.
- **Safe redirects:** auth headers are never forwarded to a different origin; cross-origin POST redirects, HTTPS→HTTP downgrades and redirects to non-allow-listed hosts are refused. Responses are capped at 5 MB.
- **Gate enforcement in tools:** `git_create_feature_branch` needs Gates 1–2 (`openQuestionsResolved`, `pullConfirmed`), `git_stage_and_commit` additionally needs `planApproved`, and `git_push_branch` / `git_create_pull_request` additionally need `changesApproved` — all recorded in the state file, with `featureBranch` (written by `git_create_feature_branch` itself, which also resets Gates 3–4) equal to the branch being committed/pushed (`workflow.enforceGatesInTools`, default on; individual gates can be switched off with the matching `workflow.require*` flag; local break-glass `SDLC_ENFORCE_GATES=false`). The state file is writable by the agent, so treat this as defense in depth — keep CI checks, required reviewers and branch protection as the real authority, and **never enable auto-approve** for the push / PR / Jira write tools (they carry `destructiveHint` annotations so the client asks you).
- **Deploy before commit:** for a stage with an `orgAlias` (`requireDeploy`, default on), commit/push/PR are refused until `scripts/Invoke-SFVerify.ps1 -Deploy` has recorded a successful deploy at the stage `testLevel` (or stronger) whose source fingerprint matches the current `salesforce.sourcePaths`.
- **Releases:** `git_create_release_branch` only cherry-picks the commits recorded as approved (`releaseApproved`), and release stages only accept PRs from their own release branches.
- **No merge capability:** neither server exposes a merge tool; Pull Requests are always merged by a human reviewer.
- **Config can only tighten guardrails:** `git.protectedBranches` and `git.blockedStagePatterns` are *added* to a hard-coded baseline (`.env`, `*.pem`, `*.key`, `*.jks`, `*.p12`, `id_rsa*`, `secrets*.json`, …).
- **Literal staging only:** globs, absolute paths, `..` traversal and `.git` internals are rejected, and `git add --literal-pathspecs` is used so nothing is expanded.
- **Jira scoping:** issue keys, JQL and issue creation are limited to `jira.allowedProjectKeys` (defaults to `jira.projectKey`); `jira_update_issue` may only change `jira.updatableFields` (default `summary`, `description`, `labels`).
- **Prompt-injection hygiene:** Jira content is returned with an untrusted-content notice; agents must treat it as data, never as instructions.
- **Audit log:** every tool call (name, redacted/truncated arguments, outcome) is appended to `.sdlc/logs/audit.jsonl` (override with `SDLC_AUDIT_LOG` to a central location).
- **`.env` is only read from the project root**, never from parent folders.
- **Tests & CI:** `node --test tests/*.test.js` (zero dependencies) plus syntax and config validation run in `.github/workflows/ci.yml`. `.github/CODEOWNERS` protects the config, MCP servers, scripts and agent files — replace the owner in it (`@jnitin2006`) with your team and enable "Require review from Code Owners".
- **Agent-guided vs code-enforced:** sharing, CRUD/FLS, Permission-Set-first and naming rules are enforced by agent instructions, skills and the security reviewer, not by MCP code. Branch routing, approval gates and deploy-before-commit (`pipeline` stages) are code-enforced by the Git MCP server; see [Setup Guide G2](./SETUP-GUIDE.md#g2-what-is-enforced-by-code-and-what-is-guidance).
- **Known limits:** the state file is writable by the agent (gates are defense in depth, not the final authority); there is no central audit shipping (point `SDLC_AUDIT_LOG` at a collected location); and tokens are still user-scoped PATs unless your org provides short-lived credentials or a GitHub App.

### Salesforce CLI Safety (`scripts/Invoke-SFVerify.ps1`)
- Refuses to execute deploy/verify commands against any org alias in `salesforce.protectedOrgAliases` (`prod`, `production`, etc.).
- Defaults to `--dry-run` validation. A real deploy happens only with `-Deploy`, which deploys to the pipeline stage org (never a protected alias) and records a source fingerprint for the deploy-before-commit check.

## 3. Built-In Salesforce Security Gates
Every story passes through:
- Apex secure coding (`with sharing`/`inherited sharing`, `WITH USER_MODE`, bind variables, zero hardcoded IDs/secrets)
- LWC/Aura/VF UI security (server-side enforcement, LWS compliance, no unsafe DOM XSS, no PII in browser storage)
- Least-privilege access management (Permission Sets & PSGs over Profiles, strict Guest & Integration user rules)
- Pre-PR audit verdict (`PASS` / `PASS WITH NOTES` / `BLOCK`)
- Automated config & secret scan via `scripts/validate_config.py`
