# Salesforce Agentic SDLC Kit

A **generic, reusable, configurable Agentic SDLC toolkit for Salesforce** that runs inside **VS Code with GitHub Copilot**. It works with **brownfield and greenfield** Salesforce projects, **any Jira** (Cloud or Server/Data Center), **any Git host** (GitHub, GitLab, Bitbucket, Azure DevOps, or plain Git), **enterprise SSO** and **per-user credentials** — with **zero Docker** and **zero `npm install`**.

> [!IMPORTANT]
> **New here? Start with the [Setup Guide](./docs/SETUP-GUIDE.md).** It is the single, complete A–Z guide: installing, connecting Jira/Git/Salesforce, every `sdlc.config.json` setting, and how to add or delete Salesforce environments, branches, cherry-pick sources and test levels.

> [!IMPORTANT]
> **Every developer uses their own identity and credentials** for Salesforce, Jira and Git. No shared tokens, no hardcoded org aliases, no passwords in Git.

All agent work in this repository follows the project constitution in [`AGENTS.md`](./AGENTS.md).

---

## Table of Contents

1. [Core Principles & Design Goals](#1-core-principles--design-goals)
2. [End-to-End SDLC Flow (17 Steps & 4 Mandatory Gates)](#2-end-to-end-sdlc-flow-17-steps--4-mandatory-gates)
3. [Delta-Only Git Push Guarantee](#3-delta-only-git-push-guarantee)
4. [Quick Start](#4-quick-start)
5. [What the Kit Adds to Your Repository](#5-what-the-kit-adds-to-your-repository)
6. [MCP Servers Reference (No Docker)](#6-mcp-servers-reference-no-docker)
7. [VS Code & GitHub Copilot Components](#7-vs-code--github-copilot-components)
8. [Automation & Validation Scripts](#8-automation--validation-scripts)
9. [Security Guardrails](#9-security-guardrails)
10. [Salesforce Skills Library (54 Skills)](#10-salesforce-skills-library-54-skills)
11. [Documentation Index](#11-documentation-index)

---

## 1. Core Principles & Design Goals

| Principle | How This Toolkit Delivers It |
|-----------|------------------------------|
| **Single Source of Truth** | All non-secret project, Salesforce, Git, Jira, workflow, and security settings live in [`sdlc.config.json`](./sdlc.config.json) (validated by [`sdlc.config.schema.json`](./sdlc.config.schema.json)). |
| **Zero Docker / Zero `npm install`** | Both MCP servers use **pure Node.js built-ins** (`node:readline`, `node:http`, `node:https`, `node:child_process`, `node:fs`, `node:path`, `node:url`). Instant startup, works behind corporate proxies. |
| **Generic & Reusable** | Zero hardcoded org aliases, URLs, project keys, user names, or branch names in runtime code. Drop the kit into any Salesforce repo and customize one JSON file (or run the setup wizard). |
| **Brownfield + Greenfield** | Dedicated presets, instructions, and skills for both existing legacy orgs (reuse-first, drift checks, minimal blast radius) and brand-new orgs (clean layering, naming, Permission Set-first baseline). |
| **Per-User Credentials & SSO-Safe** | Supports VS Code OS Keychain prompts (`${input:...}`), git-ignored `.env`, OS env vars, Git Credential Manager (GCM) browser SSO, SSO-authorized PATs, OAuth Bearer tokens, and automatic SSO redirect detection. Tokens are only ever sent to an **allow-list of hosts** (`SDLC_ALLOWED_HOSTS`, see the [Setup Guide C4](./docs/SETUP-GUIDE.md#c4-company-hosted-jira-or-git-allow-your-hosts)). |
| **Human-in-the-Loop** | Strictly pauses at **4 mandatory approval gates** before pulling/branching, coding, or creating Pull Requests. Never auto-approves on behalf of the developer. The git MCP tools also **refuse to branch, commit, push or open a PR** until the matching approvals are recorded in the state file for the current branch (see [§9](#9-security-guardrails)). |
| **Reuse Before New** | Scans repo (and org when connected) to reuse existing Apex, LWCs, Flows, Fields, Custom Metadata, Labels, and Permission Sets before creating anything new. |
| **Security by Default** | Enforces `with sharing`/`inherited sharing`, `WITH USER_MODE`/CRUD/FLS, Permission Set-first access management, zero hardcoded secrets/IDs, protected branch & prod-org blocks, and pre-PR security review. |

---

## 2. End-to-End SDLC Flow (17 Steps & 4 Mandatory Gates)

In this repository, provide requirements and acceptance criteria directly in Copilot Chat
instead of using the Jira-specific `/sdlc-start` prompt. Set an explicit feature branch
name such as `feature/short-summary` and use the summary for the commit and PR titles.
Skip Jira reads and comments, but keep the approval gates below.

The workflow strictly follows the two-swimlane **Developer ↔ Agent** process:

```mermaid
flowchart TD
    subgraph DEV["Developer"]
        D1["1. Prompt Copilot\n(With JIRA ID)"]
        Q1{"4. Open questions?"}
        D2["4a. Answer on JIRA\n(Re-prompt agent)"]
        Q2{"7. Pull OK?"}
        D3["7a. Fix pull issue\n(Re-prompt agent)"]
        Q3{"11. Plan OK?"}
        D4["11a. Adjust plan\n(Re-prompt agent)"]
        Q4{"16. Changes OK?"}
        D5["16a. Give feedback\n(Agent reworks)"]
    end

    subgraph AGT["Agent"]
        A1["2. Read JIRA story\n(Analyse vs org code)"]
        A2["3. List doubts\n(Or confirm NONE)"]
        A3["5. Pull branch\n(Named by Developer)"]
        A4["6. Report pull\n(Prompt Developer)"]
        A5["8. Feature branch\n(Created from base branch)"]
        A6["9. Scan org & repo\n(Find reusable items)"]
        A7["10. Propose plan\n(Reuse before new)"]
        A8["12. Develop story\n(Reuse, org-aware, secure)"]
        A9["13. Log to JIRA\n(Changes vs story)"]
        A10["14. Verify changes\n(Story, AC, org fit, security)"]
        A11["15. Show summary\n(Prompt Developer)"]
        A12["17. Create PR\n(To featureTarget stage +\nlink PR on JIRA)"]
    end

    D1 --> A1 --> A2 --> Q1
    Q1 -- Yes --> D2 --> A1
    Q1 -- No --> A3 --> A4 --> Q2
    Q2 -- No --> D3 --> A3
    Q2 -- Yes --> A5 --> A6 --> A7 --> Q3
    Q3 -- No --> D4 --> A7
    Q3 -- Yes --> A8 --> A9 --> A10 --> A11 --> Q4
    Q4 -- No --> D5 --> A8
    Q4 -- Yes --> A12
```

### Complete Step-by-Step Breakdown

| Step | Actor | Action | Tools / Template Used | Gate / Loopback |
|------|-------|--------|-----------------------|-----------------|
| **1** | Developer | Prompts Copilot with a JIRA ID (e.g., `/sdlc-start` → `CRM-5756756`) | `sf-sdlc-orchestrator` | Starts or resumes story |
| **2** | Agent | Reads JIRA issue, description, AC, comments, links, subtasks & inspects related Salesforce code/metadata | `jira_get_issue`, `jira_get_comments` | — |
| **3** | Agent | Lists numbered doubts (`Q1`, `Q2`, …) or explicitly states `Open questions: NONE` | [`templates/doubt-report.md`](./templates/doubt-report.md) | Optional: posts doubts to JIRA (`category: "doubts"`) |
| **4** | **Developer** | **GATE 1 — Open questions?** | — | **Yes** → Developer answers on JIRA & re-prompts (loops to **2**). **No** → Developer names branch to pull. |
| **5** | Agent | Fetches & pulls the exact branch named by the Developer | `git_pull_branch` | Never guesses branch name |
| **6** | Agent | Reports pull result: HEAD before/after, updated commits, clean/dirty state, or conflicts | Pull report output | — |
| **7** | **Developer** | **GATE 2 — Pull OK?** | — | **No** → Developer fixes pull issue & re-prompts (loops to **5**). **Yes** → Proceed. |
| **8** | Agent | Previews & creates dynamic feature branch from `pipeline.baseBranch` | `git_resolve_branch_names`, `git_create_feature_branch` | For direct prompts, pass an explicit `branchName`. |
| **9** | Agent | Scans repo (and read-only org metadata if connected) for reusable assets | `scripts/Scan-SalesforceReuse.ps1`, `sf-org-reuse-discovery` | Checks Apex, Triggers, LWC, Aura, Flows, Objects, CMDT, Labels, PermSets, Named Credentials |
| **10** | Agent | Proposes **Reuse-Before-New** plan (Reuse / Extend / Create New, file list, blast radius, security/access, tests, rollback) | [`templates/implementation-plan.md`](./templates/implementation-plan.md) | Applies `brownfield` or `greenfield` skill |
| **11** | **Developer** | **GATE 3 — Plan OK?** | — | **No** → Developer requests plan changes (loops to **10**). **Yes** → Proceed to coding. |
| **12** | Agent | Develops **only** the approved scope using matching domain & security skills + unit tests | Domain skills (`sf-apex-*`, `sf-lwc-*`, `sf-flow-*`, `sf-secure-coding-*`, etc.) | Zero unrelated refactors |
| **13** | Agent | Logs structured implementation change report directly as a JIRA comment | `jira_add_comment` (`category: "changeLog"`), [`templates/jira-change-log.md`](./templates/jira-change-log.md) | Maps every change back to Story/AC |
| **14** | Agent | Verifies changes against Story, AC, org fit, diff scope, dry-run deploy, Apex tests/coverage, Code Analyzer, secret & security gate | `git_diff`, `scripts/Invoke-SFVerify.ps1`, `sf-security-audit-compliance` | Marks unavailable checks as `SKIPPED (reason)` — never fakes PASS |
| **15** | Agent | Presents developer verification summary + AC traceability matrix + security verdict | [`templates/verification-summary.md`](./templates/verification-summary.md) | — |
| **16** | **Developer** | **GATE 4 — Changes OK?** | — | **No** → Developer gives feedback; agent reworks (loops **12 → 13 → 14 → 15**). **Yes** → Proceed to PR. |
| **17** | Agent | Deploys to the `featureTarget` stage org first when it requires one (`Invoke-SFVerify.ps1 -Deploy`); after you confirm the commit, stages explicit files (blocks secrets), commits, pushes the feature branch, opens the PR to `pipeline.featureTarget`, posts PR link to JIRA. *The git tools verify Gates 1–4 (and the recorded deploy) for this branch first.* | `git_stage_and_commit`, `git_push_branch`, `git_list_pull_requests`, `git_create_pull_request`, `jira_add_comment` (`prCreated`), [`templates/pull-request.md`](./templates/pull-request.md) | Never merges. Release promotion to later stages: `/sdlc-release` ([Setup Guide F2](./docs/SETUP-GUIDE.md#f2-release-to-a-later-environment)) |

> [!NOTE]
> **Pause & Resume State Persistence:** Progress is saved locally in `.sdlc/state/current-story.json` (git-ignored, configured by `workflow.stateFilePath`). You can close VS Code at any gate and resume the next day without losing context.
>
> **Gate approvals live in this file.** After you explicitly approve a gate in chat, the orchestrator records it under `approvedGates` (`openQuestionsResolved`, `pullConfirmed`, `planApproved`, `changesApproved`) while `git_create_feature_branch` itself records `featureBranch` (and resets `planApproved` / `changesApproved` so approvals never carry over to a new branch). `git_create_feature_branch` needs Gates 1–2, `git_stage_and_commit` additionally needs Gate 3, and `git_push_branch` / `git_create_pull_request` need all four **and** `featureBranch` must equal the branch being committed/pushed. A rejected plan or rework request must reset the relevant flag to `false`. Schema: [`sf-sdlc-workflow`](./.github/skills/sf-sdlc-workflow/SKILL.md).

> [!IMPORTANT]
> **Skipped Verification Checks Are Explicit:** If no Salesforce sandbox is connected or `sf code-analyzer` isn't installed yet, the agent reports `SKIPPED (reason)` in Step 15 rather than falsely reporting `PASS`.

---

## 3. Delta-Only Git Push Guarantee

Only your story's **delta** (explicit changed/added files and commits) is committed and pushed to your feature branch:

1. **Clean branch base:** `git_create_feature_branch` refuses to run on a dirty working tree, fetches the latest `pipeline.baseBranch` (e.g., `main`), pulls `--ff-only`, and branches strictly from there — **never** carrying unrelated commits from another developer's branch pulled during Step 5.
2. **Explicit file staging only:** `git_stage_and_commit` **never** runs `git add -A` or `git add .`. It requires an explicit array of repo-relative file paths, rejects globs (`*`, `?`, `[`), pathspec magic (`:`), absolute paths, `..` traversal and `.git/` internals, runs `git --literal-pathspecs add` so nothing is expanded, rejects any path matching the built-in secret baseline plus `git.blockedStagePatterns`, and blocks direct commits to protected branches.
3. **Clean release diff:** release branches are cut from the stage branch and receive only the cherry-picks you approved — never ad-hoc commits.
4. **Diff review before PR:** Step 14 inspects `git_diff` against `pipeline.baseBranch` to flag any stray/unrelated files before you approve Gate 4.

> [!TIP]
> For large shared Salesforce XML files (Layouts, FlexiPages, Permission Sets, Flows, Objects), Git tracks the whole file and displays only the changed lines as the diff. The `sf-brownfield-implementation` skill instructs the agent to keep XML edits minimal with zero unnecessary reformatting.

---

## 4. Quick Start

Full detail for every step is in the [Setup Guide](./docs/SETUP-GUIDE.md).

1. **Install** VS Code + GitHub Copilot, Salesforce CLI (`sf`), Node.js 20+, Git, PowerShell 7 (Python 3.11+ optional) — [B1](./docs/SETUP-GUIDE.md#b1-install-the-prerequisites).
2. **Add the kit** to your Salesforce repository — [B2](./docs/SETUP-GUIDE.md#b2-add-the-kit-to-your-salesforce-repository).
3. **Create `sdlc.config.json`** with the wizard (`pwsh -File scripts/Initialize-SDLC.ps1`) or by hand — [B3](./docs/SETUP-GUIDE.md#b3-create-the-project-settings-file).
4. **Create and protect the pipeline branches** (for example `qa` and `main`) — [B4](./docs/SETUP-GUIDE.md#b4-create-the-pipeline-branches-and-protect-them).
5. **Connect your accounts:** Git SSO, Jira/Git tokens, Salesforce org logins — [Part C](./docs/SETUP-GUIDE.md#c1-sign-in-to-git).
6. **Run the health check:** `pwsh -File scripts/Test-SDLCSetup.ps1`, `python scripts/validate_config.py`, `node --test tests/` — [C7](./docs/SETUP-GUIDE.md#c7-run-the-health-check).
7. **Run a story:** in Copilot Chat (Agent mode) type `/sdlc-start` and follow the 4 approval gates — [F1](./docs/SETUP-GUIDE.md#f1-run-a-jira-story).

### Default pipeline

| Flow | Branch | Created From | PR Target | Org deploy before commit/push |
|------|--------|--------------|-----------|-------------------------------|
| **Feature** (`/sdlc-start`) | `feature/CRM-123-add-account-rating` (Bug → `bugfix/...`, Task → `chore/...`) | `main` | `qa` | none (`qa` has no org) |
| **Release** (`/sdlc-release`) | `release/qa-main-2025-06-01-0905` | `main` + approved cherry-picks from `qa` | `main` | `demo_sf_dev` (`requireDeploy`) |

Branches, environments, cherry-pick sources and per-environment Apex test levels are all configured in the `pipeline` section of [`sdlc.config.json`](./sdlc.config.json). See [Setup Guide D3](./docs/SETUP-GUIDE.md#d3-pipeline) for every key and [Part E](./docs/SETUP-GUIDE.md#part-e--pipeline-recipes-add-delete-and-change-environments) for add/delete/change recipes.

---

## 5. What the Kit Adds to Your Repository

```text
my-salesforce-project/
├── force-app/, manifest/, sfdx-project.json   # UNTOUCHED — your Salesforce project
│
├── AGENTS.md                      # Project constitution (always followed by agents)
├── sdlc.config.json               # SINGLE SOURCE OF TRUTH (shared in Git)
├── sdlc.config.schema.json        # JSON Schema for VS Code IntelliSense & validation
├── .env.example                   # Template for an optional, git-ignored .env (no real secrets)
├── .gitattributes / .gitignore    # LF line endings; blocks .env, .sdlc/, keys, .sf/, .sfdx/
├── .vscode/                       # mcp.json (prompts for tokens), mcp.env-mode.example.json, settings, extensions
├── .github/
│   ├── copilot-instructions.md    # Always-on SDLC & security rules
│   ├── CODEOWNERS                 # Review ownership for guardrail files (set your team!)
│   ├── workflows/ci.yml           # CI: syntax check, unit tests, config/secret validation
│   ├── agents/                    # 6 custom agents
│   ├── instructions/              # 5 path-scoped rules
│   ├── prompts/                   # 11 slash commands
│   └── skills/                    # 54 Salesforce skills
├── mcp-servers/                   # Zero-dependency Node.js MCP servers (no Docker)
│   ├── shared/                    # stdio runtime, config loader, HTTP client, host allow-list, gates, fingerprint
│   ├── jira-mcp/                  # 10 Jira tools
│   └── git-mcp/                   # 15 Git/PR tools, pipeline, branch templates, safety, providers
├── config/presets/                # brownfield / greenfield starting configs (read only by the setup wizard)
├── templates/                     # 5 output templates (doubts, plan, change log, verification, PR)
├── scripts/                       # Initialize, Test, Scan, Invoke-SFVerify (.ps1) + validate_config.py
├── tests/                         # node --test unit tests
├── docs/                          # Setup, workflow, security, skills catalog
├── README.md
│
├── .env                           # GIT-IGNORED — optional personal credentials
└── .sdlc/                         # GIT-IGNORED — state, reports, logs (audit.jsonl)
```

> [!WARNING]
> **Never commit `.env`, `.sdlc/`, `.sf/`, `.sfdx/`, `authurl.txt`, `sfdx-auth*.json`, `*.key`, `*.pem` or `*.pfx`.** The included [`.gitignore`](./.gitignore) blocks them.

---

## 6. MCP Servers Reference (No Docker)

Both servers implement **MCP stdio JSON-RPC 2.0** (newline-delimited JSON; protocol versions `2025-06-18`, `2025-03-26`, `2024-11-05`) with logs strictly on `stderr`, automatic secret redaction, an append-only JSONL **audit log** of every tool call, and **tool annotations** (`readOnlyHint` / `destructiveHint` / `openWorldHint`) so your MCP client asks you before running write tools. **Keep auto-approve OFF** for `git_push_branch`, `git_create_pull_request`, `jira_update_issue` and `jira_transition_issue`.

### `jira-mcp` — 10 Tools ([`mcp-servers/jira-mcp/index.js`](./mcp-servers/jira-mcp/index.js))
Supports **Jira Cloud (REST v3 + automatic ADF ↔ Markdown/text)** and **Jira Server / Data Center (REST v2)**.

| Tool | Purpose |
|------|---------|
| `jira_get_config` | Active non-secret Jira config & auth readiness (`hasEmail`, `hasToken`) |
| `jira_whoami` | Verifies YOUR credentials against `/myself` (never prints tokens) |
| `jira_get_issue` | Reads summary, description, parsed Acceptance Criteria, comments, links, subtasks, attachments metadata. Result carries an **untrusted-content notice** |
| `jira_search_issues` | Runs JQL search (uses `/search/jql` on Cloud v3 with `/search` fallback). The query is **automatically scoped** to `jira.allowedProjectKeys` (`project in (...) AND (<your JQL>)`, `ORDER BY` preserved) |
| `jira_get_comments` | Fetches all comments (used to read developer answers to open questions). Untrusted-content notice included |
| `jira_add_comment` | Posts formatted comments with configurable prefix (`doubts`, `changeLog`, `verification`, `prCreated`); max 30,000 chars |
| `jira_update_issue` | Updates only the fields in `jira.updatableFields` (default `summary`, `description`, `labels`; auto-converts `description` to ADF on Cloud v3) |
| `jira_get_transitions` | Lists valid workflow transitions for an issue |
| `jira_transition_issue` | Moves issue status by transition ID, transition name, or destination status name |
| `jira_create_issue` | Creates follow-up Story / Task / Bug / Sub-task (project must be in `jira.allowedProjectKeys`) |

All tools that take an issue key (`issueKey`, `parentKey`) reject keys outside `jira.allowedProjectKeys` (default: `jira.projectKey`).

### `git-mcp` — 15 Tools ([`mcp-servers/git-mcp/index.js`](./mcp-servers/git-mcp/index.js))
Uses safe `execFile` (no shell interpolation → prevents command injection) for local `git` CLI and REST adapters for **GitHub/Enterprise, GitLab/Self-Hosted, Bitbucket Cloud, Bitbucket Server/DC, Azure DevOps (`dev.azure.com` & `*.visualstudio.com`), and generic Git**.

| Tool | Purpose |
|------|---------|
| `git_get_config` | Active non-secret Git config, detected provider, templates and the normalized `pipeline` |
| `git_whoami` | Local Git identity, redacted remote URL, detected provider, `hasApiToken` |
| `git_status` | Current branch, tracking header, clean/dirty state, changed/untracked files |
| `git_list_branches` | Lists local and/or remote branches |
| `git_pull_branch` | Fetches & pulls (`--ff-only`) developer-named branch; returns detailed pull report |
| `git_resolve_branch_names` | Previews the base branch, generated `featureBranch`, and its PR target stage + resolution source |
| `git_create_feature_branch` | **Needs Gates 1–2.** Verifies clean tree, fetches latest base branch, creates dynamic feature branch, and records it as `featureBranch` in the state file (resetting Gates 3–4) |
| `git_diff` | Diff stat & patch (working tree, staged, or vs base ref) with truncation safeguard |
| `git_log` | Recent commit history |
| `git_stage_and_commit` | **Needs Gates 1–3** (and a matching `featureBranch`, plus a recorded deploy when the target stage requires one; refused on release branches). Stages **explicit, literal** file paths only (rejects globs, absolute/`..` paths, `.git/`, secret patterns & protected branches) and commits |
| `git_push_branch` | **Needs Gates 1–4** (or the release gate on a release branch) and the recorded deploy when required. Pushes only the named feature branch via an explicit refspec (no force-push, blocks protected branches) |
| `git_create_pull_request` | **Needs Gates 1–4** (or the release gate). Only pipeline stage branches are valid targets (feature → `featureTarget`, release branch → its stage); opens PR/MR (or returns manual payload if `GIT_TOKEN` is unset / generic host). Never merges |
| `git_preview_release` | Read-only: proposed release branch name and candidate commits (in `cherryPickFrom`, not yet in `createFrom`), optionally filtered by Jira IDs |
| `git_create_release_branch` | **Needs the release gate** with the exact approved commit list. Cuts the release branch from `createFrom` and cherry-picks (`-x`) in order; a conflict rolls everything back |
| `git_list_pull_requests` | Lists PRs/MRs to check for duplicates or status |

### Server Modules (for maintainers)
| File | Responsibility |
|------|----------------|
| [`shared/mcp-server.js`](./mcp-servers/shared/mcp-server.js) | stdio JSON-RPC runtime, tool registry, secret redaction, JSONL audit log |
| [`shared/config-loader.js`](./mcp-servers/shared/config-loader.js) | Reads `sdlc.config.json` and the project-root `.env` (never overrides variables already set) |
| [`shared/http-client.js`](./mcp-servers/shared/http-client.js) · [`shared/net-policy.js`](./mcp-servers/shared/net-policy.js) | HTTPS client (timeouts, 5 MB cap, safe redirects) and the host allow-list |
| [`shared/gates.js`](./mcp-servers/shared/gates.js) | Approval-gate, release-gate and deploy-before-commit checks against the state file |
| [`shared/source-fingerprint.js`](./mcp-servers/shared/source-fingerprint.js) | Checksum of `salesforce.sourcePaths` used to prove that what is pushed is what was deployed |
| [`jira-mcp/adf.js`](./mcp-servers/jira-mcp/adf.js) | Jira REST helpers: Cloud v3 (ADF ↔ text) and Server/Data Center v2 |
| [`git-mcp/pipeline.js`](./mcp-servers/git-mcp/pipeline.js) | Validates and normalizes `pipeline`, PR-target rules, release-branch naming and stage lookup |
| [`git-mcp/branch-template.js`](./mcp-servers/git-mcp/branch-template.js) | Feature-branch template rendering (`{branchType}`, `{jiraId}`, `{slug}`, …) and legacy promotion rules |
| [`git-mcp/safety.js`](./mcp-servers/git-mcp/safety.js) | Non-removable protected-branch and blocked-file baselines, ref-name and path checks |
| [`git-mcp/providers.js`](./mcp-servers/git-mcp/providers.js) | Remote-URL parsing and PR/MR adapters (GitHub, GitLab, Bitbucket Cloud/Server, Azure DevOps, generic) |

### Optional Environment Variable Overrides (`.env` or OS env)
Full table: [Setup Guide D8](./docs/SETUP-GUIDE.md#d8-environment-variables). Proxy and company-certificate settings (`NODE_EXTRA_CA_CERTS`, `NODE_USE_ENV_PROXY` + `HTTPS_PROXY`) must be **OS environment variables** — see [Setup Guide C5](./docs/SETUP-GUIDE.md#c5-corporate-proxy-and-company-certificates).

`JIRA_DEPLOYMENT_TYPE`, `JIRA_BASE_URL`, `JIRA_AUTH_TYPE`, `JIRA_EMAIL`, `JIRA_API_TOKEN`, `JIRA_API_VERSION`, `JIRA_ALLOW_HTTP`, `JIRA_TIMEOUT_MS`, `GIT_PROVIDER`, `GIT_TOKEN`, `GIT_USERNAME`, `GIT_API_URL`, `AZURE_DEVOPS_ORG`, `AZURE_DEVOPS_PROJECT`, `GIT_COMMIT_NAME`, `GIT_COMMIT_EMAIL`, `GIT_TIMEOUT_MS`, `SDLC_CONFIG_PATH`, plus the hardening variables `SDLC_ALLOWED_HOSTS` (extra hosts tokens may be sent to), `SDLC_AUDIT_LOG` (audit log location) and `SDLC_ENFORCE_GATES=false` (local break-glass for the tool-level gates — do not use in shared setups).

---

## 7. VS Code & GitHub Copilot Components

### Project Constitution

The root [`AGENTS.md`](./AGENTS.md) defines the rules for all agent work in this repository. Copilot discovers it automatically when you open the repository. The [Copilot instructions](./.github/copilot-instructions.md) point to it and retain the detailed SDLC workflow.

To check discovery in VS Code, run **Chat: Open Customizations** and look for `AGENTS.md` under **Instructions**. Start a fresh chat to verify how the rules are applied. Agent instructions guide behavior; required approvals, CI, and branch protection remain the enforcement mechanisms.

### Custom Agents (`.github/agents/` — 6)
| Agent | Role |
|-------|------|
| [`sf-sdlc-orchestrator`](./.github/agents/sf-sdlc-orchestrator.agent.md) | Main end-to-end agent running all 17 steps & 4 approval gates |
| [`sf-analyst`](./.github/agents/sf-analyst.agent.md) | Steps 2–3: read JIRA story, analyse vs org/code, list doubts |
| [`sf-architect`](./.github/agents/sf-architect.agent.md) | Steps 9–10: reuse discovery + brownfield/greenfield implementation plan |
| [`sf-developer`](./.github/agents/sf-developer.agent.md) | Step 12: reuse-first, org-aware, secure development + unit tests |
| [`sf-security-reviewer`](./.github/agents/sf-security-reviewer.agent.md) | Read-only security, access management, secret hygiene & static analysis auditor |
| [`sf-qa-verifier`](./.github/agents/sf-qa-verifier.agent.md) | Steps 14–15: AC traceability, org fit, tests, security gate & summary |

### Path-Scoped Instructions (`.github/instructions/` — 5, auto-applied via `applyTo`)
- [`apex.instructions.md`](./.github/instructions/apex.instructions.md) (`**/*.cls,**/*.trigger`)
- [`lwc.instructions.md`](./.github/instructions/lwc.instructions.md) (`**/lwc/**/*`)
- [`aura.instructions.md`](./.github/instructions/aura.instructions.md) (`**/aura/**/*`)
- [`flows-and-metadata.instructions.md`](./.github/instructions/flows-and-metadata.instructions.md) (`**/*.flow-meta.xml`, objects, fields, validation rules, layouts, flexipages, CMDT)
- [`security-and-access.instructions.md`](./.github/instructions/security-and-access.instructions.md) (Permission Sets, PSGs, Profiles, Sharing Rules, Connected Apps, External/Named Credentials)

### Slash-Command Prompts (`.github/prompts/` — 11)
| Command | Action |
|---------|--------|
| `/sdlc-start` | Start or resume full end-to-end flow from a JIRA ID |
| `/sdlc-analyze` | Read JIRA story, analyse vs code, list doubts |
| `/sdlc-branch` | Pull developer-specified branch & report status |
| `/sdlc-plan` | Scan for reusable items & propose plan |
| `/sdlc-develop` | Implement approved plan & log changes to JIRA |
| `/sdlc-verify` | Verify changes vs Story, AC, org fit, tests & security |
| `/sdlc-pr` | Deploy if required, stage explicit files, commit, push, create PR & post link to JIRA |
| `/sdlc-release` | Preview, approve & cherry-pick commits into a release branch, deploy if required, open the release PR |
| `/sdlc-security-audit` | Standalone security, secure coding & access management audit |
| `/sdlc-brownfield-audit` | Read-only brownfield reuse catalog & legacy risk register |
| `/sdlc-greenfield-bootstrap` | Design clean greenfield framework & Permission Set baseline |

### Standardized Output Templates (`templates/` — 5)
[`doubt-report.md`](./templates/doubt-report.md) · [`implementation-plan.md`](./templates/implementation-plan.md) · [`jira-change-log.md`](./templates/jira-change-log.md) · [`verification-summary.md`](./templates/verification-summary.md) · [`pull-request.md`](./templates/pull-request.md)

---

## 8. Automation & Validation Scripts

| Script | Runtime | Usage |
|--------|---------|-------|
| [`scripts/Initialize-SDLC.ps1`](./scripts/Initialize-SDLC.ps1) | PowerShell 7 | Interactive/parameterized setup wizard. Generates `sdlc.config.json` from a [`config/presets/`](./config/presets) template (backs up the existing file); the presets are only read here, never by the agent. Also creates an optional `.env` and the `.sdlc/` folders. Builds the `pipeline` from `-BaseBranch`, `-TargetPrBranch` (+ `-TargetOrgAlias`, `-TargetTestLevel`) and a release stage for the base branch (`-ReleaseOrgAlias`, `-ReleaseTestLevel`, `-ReleaseBranchTemplate`). Supports `-Mode`, `-ProjectName`, `-ApiVersion`, `-FeatureBranchTemplate`, `-GitProvider`, `-JiraDeploymentType`, `-JiraAuthType`, `-JiraBaseUrl`, `-JiraProjectKey`, `-CreateEnvFile`, `-Force`. |
| [`scripts/Test-SDLCSetup.ps1`](./scripts/Test-SDLCSetup.ps1) | PowerShell 7 | Verifies runtimes, `sdlc.config.json`, `.vscode/mcp.json`, skills/agents/prompts counts, **live stdio JSON-RPC handshakes** against `jira-mcp` & `git-mcp`, and `.env` git-ignore safety. |
| [`scripts/Scan-SalesforceReuse.ps1`](./scripts/Scan-SalesforceReuse.ps1) | PowerShell 7 | Scans `salesforce.sourcePaths` for Apex (with role & sharing mode), Triggers (with sObject), LWC, Aura, Flows, Objects, Custom Metadata, Labels, Permission Sets/Groups, Named Credentials. Supports `-OutputFormat markdown\|json` and `-OutFile`. |
| [`scripts/Invoke-SFVerify.ps1`](./scripts/Invoke-SFVerify.ps1) | PowerShell 7 | **Blocks protected orgs** (`salesforce.protectedOrgAliases`). Uses the org of the pipeline stage given by `-TargetBranch` (default `featureTarget`; no org = dry-run SKIPPED). Runs `sf project deploy start --dry-run` + tests + optional `sf code-analyzer run`; `-Deploy` performs the real deploy and records it (with a source fingerprint) for the deploy-before-commit check. Supports `-TargetBranch`, `-TargetOrgAlias`, `-TestClasses`, `-SourceDir`, `-Deploy`, `-SkipCodeAnalyzer`, `-SkipDeployDryRun`. |
| [`scripts/validate_config.py`](./scripts/validate_config.py) | Python 3.11–3.15+ | Zero-dependency validator for JSON syntax, `sdlc.config.json` semantics, all `SKILL.md` YAML frontmatter/folder names, and leaked secret patterns (test fixtures build fake tokens at runtime so this scan stays strict). |
| [`tests/*.test.js`](./tests) | Node.js 20+ (`node --test`) | Zero-dependency unit tests for the host allow-list, redirect handling, staging/ref safety, `.env` scoping, redaction, gate enforcement, the pipeline/release/deploy checks and the audit log. Run: `node --test tests/*.test.js`. Also run by [`.github/workflows/ci.yml`](./.github/workflows/ci.yml). |

---

## 9. Security Guardrails

| Control | Enforced By |
|---------|-------------|
| No direct deploys to `prod` / `production` | `Invoke-SFVerify.ps1` + `copilot-instructions.md` + `sf-cli-org-operations` |
| No direct commits/pushes to protected branches | `git-mcp` (pipeline stage branches + `git.protectedBranches` **plus** a non-removable baseline in `safety.js`) |
| No force-push | `git-mcp` (the push tool never force-pushes and uses an explicit refspec) |
| No blind `git add -A` / secret file staging | `git-mcp` + `safety.js` (explicit literal file list, no globs/absolute/`..`/`.git`, non-removable secret-pattern baseline + `git.blockedStagePatterns`) |
| Workflow gates can't be skipped by accident | `gates.js` — branch/commit/push/PR tools require recorded `approvedGates` for the current branch (`workflow.enforceGatesInTools`) |
| PRs follow the pipeline; release branches hold only approved cherry-picks | `pipeline.js` + `git-mcp` (stage branches are the only PR targets; `releaseApproved` gate tied to the approved commit list) |
| Deploy to the stage org before commit/push | `gates.js` `assertDeployment` + `Invoke-SFVerify.ps1 -Deploy` (deploy recorded with a source fingerprint; `requireDeploy`) |
| Tokens only go to known hosts | `net-policy.js` + `http-client.js` (default SaaS allow-list + `SDLC_ALLOWED_HOSTS`) |
| No credential leak via redirects | `http-client.js` (auth headers stripped cross-origin; cross-origin POST, HTTPS→HTTP and non-allow-listed redirects refused; 5 MB response cap) |
| Jira blast radius limited | `jira-mcp` (`jira.allowedProjectKeys`, JQL scoping, `jira.updatableFields`) |
| Prompt-injection hygiene for Jira content | Untrusted-content notice in Jira results + rules in `copilot-instructions.md` and the orchestrator |
| Every tool call is auditable | `mcp-server.js` — JSONL audit log (`workflow.auditLogPath` / `SDLC_AUDIT_LOG`) |
| Human confirms risky tools | Tool annotations (`destructiveHint` etc.) — keep client auto-approve OFF for push / PR / Jira write tools |
| HTTPS enforced for Jira/Git APIs | `http-client.js` (`allowHttp: false`) |
| Automatic secret redaction in logs/errors | `mcp-server.js` (`redactSecrets`: secret-named env values ≥ 8 chars, well-known token shapes, `Bearer`/`Basic`, URL credentials) |
| No shell injection in Git commands | `git-mcp` (`execFile`, safe ref validation) |
| Guardrails can't be silently weakened | `.github/CODEOWNERS` on config, MCP servers, scripts, agents & workflows (enable "Require review from Code Owners") |
| Regressions in the guardrails are caught | `tests/*.test.js` + `.github/workflows/ci.yml` |
| No unescaped SOQL/SOSL or missing CRUD/FLS | `apex.instructions.md`, `sf-secure-coding-apex`, `sf-security-audit-compliance` |
| Permission Set-first (no silent Profile bloat) | `security-and-access.instructions.md`, `sf-access-management` |
| No `without sharing` without justification | `AGENTS.md`, `sf-secure-coding-apex`, `sf-security-reviewer` |
| Secret pattern hygiene check | `scripts/validate_config.py` + `.gitignore` |

> [!IMPORTANT]
> **Know the limits.** The gate checks read a state file the agent itself can write, so they stop accidental or out-of-order actions and make forgery explicit and auditable — they are **defense in depth, not a substitute** for CI, required reviewers and branch protection. `salesforce.minimumCodeCoverage` and `salesforce.codeAnalyzer.failOnSeverity` are **guidance** (reported by the verify script and agents, not blocking). Commit/PR templates and secure-coding policy are enforced by instructions, not code. See [Setup Guide G2](./docs/SETUP-GUIDE.md#g2-what-is-enforced-by-code-and-what-is-guidance).

> [!CAUTION]
> **If a token or secret is ever accidentally committed:** revoke and rotate it **immediately** (deleting it in a new commit does **not** remove it from Git history). See [Setup Guide G3](./docs/SETUP-GUIDE.md#g3-if-a-secret-leaks).

---

## 10. Salesforce Skills Library (54 Skills)

All 54 skills live in `.github/skills/<skill-name>/SKILL.md` and are loaded from this project only. Grouped catalog: [`docs/SKILLS-CATALOG.md`](./docs/SKILLS-CATALOG.md).

| Domain | Count | Highlights |
|--------|-------|-----------|
| SDLC, Architecture & Strategy | 5 | Workflow state machine, greenfield, brownfield, reuse discovery, Mermaid diagrams |
| Custom Dev, Performance & Debugging | 7 | Apex, testing, debug logs, SOQL/SOSL LDV, LWC, legacy Aura/VF, mobile/offline |
| Frontend, SLDS 2, a11y & CMS | 6 | SLDS 2, WCAG 2.1 AA / RTL, LDS/GraphQL, TypeScript LWC, CMS, UI bundles |
| Declarative Config, Data & Analytics | 7 | Data model, Flows, FlexiPages/metadata, CMDT/Custom Settings, Apps/Tabs, Reports/CRM Analytics, Experience Cloud |
| Integrations, Eventing & Extensibility | 4 | REST/SOAP, Platform Events/CDC, Connected Apps/External Credentials, MCP & Lightning Types |
| Security, Secure Coding, Privacy & Access | 7 | Apex & UI secure coding, access management, sharing ops, encryption/privacy, security audit gate, secrets hygiene |
| DX, Metadata, DevOps, Packaging & Observability | 11 | `sf` CLI, deploy/retrieve, Tooling/Metadata API, scratch orgs, data, sandboxes, Code Analyzer, CI/CD, 2GP, observability, verification/PR quality |
| Agentforce, Data 360, OmniStudio, Service & Verticals | 7 | Agentforce, Data 360, OmniStudio, Service Cloud, Digital Engagement/ITSM, industry clouds |

---

## 11. Documentation Index

- [`docs/SETUP-GUIDE.md`](./docs/SETUP-GUIDE.md) — **Complete A–Z setup and configuration guide** (start here)
- [`docs/WORKFLOW-GUIDE.md`](./docs/WORKFLOW-GUIDE.md) — Day-to-day developer playbook
- [`docs/SECURITY-AND-CREDENTIALS.md`](./docs/SECURITY-AND-CREDENTIALS.md) — SSO, secret hygiene and security architecture
- [`docs/SKILLS-CATALOG.md`](./docs/SKILLS-CATALOG.md) — Grouped catalog of all 54 skills
- [`AGENTS.md`](./AGENTS.md) — Project constitution
