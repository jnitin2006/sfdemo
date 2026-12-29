# Salesforce Agentic SDLC — Complete Master Documentation

A **generic, reusable, completely configurable Agentic SDLC toolkit for Salesforce** that runs inside **VS Code with GitHub Copilot**. It works with **both brownfield and greenfield** Salesforce implementations, **any Jira** (Cloud or Server/Data Center), **any Git host** (GitHub, GitLab, Bitbucket, Azure DevOps, or plain Git), **enterprise SSO**, and **per-user credentials** — with **zero Docker** and **zero `npm install`**.

> [!IMPORTANT]
> **Every developer uses their own identity and credentials** for Salesforce, Jira, and Git. No shared tokens, no hardcoded org aliases, no passwords in Git, and **no Docker containers**.

---

## Table of Contents

1. [Core Principles & Design Goals](#1-core-principles--design-goals)
2. [End-to-End SDLC Flow (17 Steps & 4 Mandatory Gates)](#2-end-to-end-sdlc-flow-17-steps--4-mandatory-gates)
3. [Delta-Only Git Push Guarantee](#3-delta-only-git-push-guarantee)
4. [Directory Structure (Before & After)](#4-directory-structure-before--after)
5. [Prerequisites](#5-prerequisites)
6. [Step-by-Step Setup & Developer Onboarding](#6-step-by-step-setup--developer-onboarding)
7. [Authentication & Enterprise SSO Guide](#7-authentication--enterprise-sso-guide)
8. [Single Source of Truth: `sdlc.config.json`](#8-single-source-of-truth-sdlcconfigjson)
9. [Dynamic Feature & Promotion Branch Naming](#9-dynamic-feature--promotion-branch-naming)
10. [MCP Servers Reference (No Docker)](#10-mcp-servers-reference-no-docker)
11. [VS Code & GitHub Copilot Components](#11-vs-code--github-copilot-components)
12. [Complete Salesforce Skills Library (54 Skills)](#12-complete-salesforce-skills-library-54-skills)
13. [Automation & Validation Scripts](#13-automation--validation-scripts)
14. [Security Guardrails & Non-Negotiable Policies](#14-security-guardrails--non-negotiable-policies)
15. [Reusing Across Multiple Projects & Teams](#15-reusing-across-multiple-projects--teams)
16. [Troubleshooting & Common Gotchas](#16-troubleshooting--common-gotchas)
17. [Related Documentation Index](#17-related-documentation-index)

---

## 1. Core Principles & Design Goals

| Principle | How This Toolkit Delivers It |
|-----------|------------------------------|
| **Single Source of Truth** | All non-secret project, Salesforce, Git, Jira, workflow, and security settings live in [`sdlc.config.json`](./sdlc.config.json) (validated by [`sdlc.config.schema.json`](./sdlc.config.schema.json)). |
| **Zero Docker / Zero `npm install`** | Both MCP servers use **pure Node.js built-ins** (`node:readline`, `node:http`, `node:https`, `node:child_process`, `node:fs`, `node:path`, `node:url`). Instant startup, works behind corporate proxies. |
| **Generic & Reusable** | Zero hardcoded org aliases, URLs, project keys, user names, or branch names in runtime code. Drop the kit into any Salesforce repo and customize one JSON file (or run the setup wizard). |
| **Brownfield + Greenfield** | Dedicated presets, instructions, and skills for both existing legacy orgs (reuse-first, drift checks, minimal blast radius) and brand-new orgs (clean layering, naming, Permission Set-first baseline). |
| **Per-User Credentials & SSO-Safe** | Supports VS Code OS Keychain prompts (`${input:...}`), git-ignored `.env`, OS env vars, Git Credential Manager (GCM) browser SSO, SSO-authorized PATs, OAuth Bearer tokens, and automatic SSO redirect detection. Tokens are only ever sent to an **allow-list of hosts** (see [§7](#self-hosted-jira--git-allow-list-your-hosts) / `SDLC_ALLOWED_HOSTS`). |
| **Human-in-the-Loop** | Strictly pauses at **4 mandatory approval gates** before pulling/branching, coding, or creating Pull Requests. Never auto-approves on behalf of the developer. The git MCP tools also **refuse to branch, commit, push or open a PR** until the matching approvals are recorded in the state file for the current branch (see [§14](#14-security-guardrails--non-negotiable-policies)). |
| **Reuse Before New** | Scans repo (and org when connected) to reuse existing Apex, LWCs, Flows, Fields, Custom Metadata, Labels, and Permission Sets before creating anything new. |
| **Security by Default** | Enforces `with sharing`/`inherited sharing`, `WITH USER_MODE`/CRUD/FLS, Permission Set-first access management, zero hardcoded secrets/IDs, protected branch & prod-org blocks, and pre-PR security review. |

---

## 2. End-to-End SDLC Flow (17 Steps & 4 Mandatory Gates)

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
        A12["17. Create PR\n(To promotion branch +\nlink PR on JIRA)"]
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
| **8** | Agent | Previews & creates dynamic feature branch from `baseBranch` (or `baseBranchTemplate`) | `git_resolve_branch_names`, `git_create_feature_branch` | Default: `feature/feature-{projectKey}-{issueNumber}-{gitUser}` |
| **9** | Agent | Scans repo (and read-only org metadata if connected) for reusable assets | `scripts/Scan-SalesforceReuse.ps1`, `sf-org-reuse-discovery` | Checks Apex, Triggers, LWC, Aura, Flows, Objects, CMDT, Labels, PermSets, Named Credentials |
| **10** | Agent | Proposes **Reuse-Before-New** plan (Reuse / Extend / Create New, file list, blast radius, security/access, tests, rollback) | [`templates/implementation-plan.md`](./templates/implementation-plan.md) | Applies `brownfield` or `greenfield` skill |
| **11** | **Developer** | **GATE 3 — Plan OK?** | — | **No** → Developer requests plan changes (loops to **10**). **Yes** → Proceed to coding. |
| **12** | Agent | Develops **only** the approved scope using matching domain & security skills + unit tests | Domain skills (`sf-apex-*`, `sf-lwc-*`, `sf-flow-*`, `sf-secure-coding-*`, etc.) | Zero unrelated refactors |
| **13** | Agent | Logs structured implementation change report directly as a JIRA comment | `jira_add_comment` (`category: "changeLog"`), [`templates/jira-change-log.md`](./templates/jira-change-log.md) | Maps every change back to Story/AC |
| **14** | Agent | Verifies changes against Story, AC, org fit, diff scope, dry-run deploy, Apex tests/coverage, Code Analyzer, secret & security gate | `git_diff`, `scripts/Invoke-SFVerify.ps1`, `sf-security-audit-compliance` | Marks unavailable checks as `SKIPPED (reason)` — never fakes PASS |
| **15** | Agent | Presents developer verification summary + AC traceability matrix + security verdict | [`templates/verification-summary.md`](./templates/verification-summary.md) | — |
| **16** | **Developer** | **GATE 4 — Changes OK?** | — | **No** → Developer gives feedback; agent reworks (loops **12 → 13 → 14 → 15**). **Yes** → Proceed to PR. |
| **17** | Agent | Stages explicit files (blocks secrets), commits, pushes feature branch, resolves promotion branch (auto-creates from `baseBranch` if missing), opens PR, posts PR link to JIRA. *The git tools verify Gates 1–4 are recorded for this branch first.* | `git_stage_and_commit`, `git_push_branch`, `git_list_pull_requests`, `git_create_pull_request`, `jira_add_comment` (`prCreated`), [`templates/pull-request.md`](./templates/pull-request.md) | Optional auto-transition (`jira.autoTransitionOnPr`) |

> [!NOTE]
> **Pause & Resume State Persistence:** Progress is saved locally in `.sdlc/state/current-story.json` (git-ignored, configured by `workflow.stateFilePath`). You can close VS Code at any gate and resume the next day without losing context.
>
> **Gate approvals live in this file.** After you explicitly approve a gate in chat, the orchestrator records it under `approvedGates` (`openQuestionsResolved`, `pullConfirmed`, `planApproved`, `changesApproved`) while `git_create_feature_branch` itself records `featureBranch` (and resets `planApproved` / `changesApproved` so approvals never carry over to a new branch). `git_create_feature_branch` needs Gates 1–2, `git_stage_and_commit` additionally needs Gate 3, and `git_push_branch` / `git_create_pull_request` need all four **and** `featureBranch` must equal the branch being committed/pushed. A rejected plan or rework request must reset the relevant flag to `false`. Schema: [`sf-sdlc-workflow`](./.github/skills/sf-sdlc-workflow/SKILL.md).

> [!IMPORTANT]
> **Skipped Verification Checks Are Explicit:** If no Salesforce sandbox is connected or `sf code-analyzer` isn't installed yet, the agent reports `SKIPPED (reason)` in Step 15 rather than falsely reporting `PASS`.

---

## 3. Delta-Only Git Push Guarantee

Only your story's **delta** (explicit changed/added files and commits) is committed and pushed to your feature branch:

1. **Clean branch base:** `git_create_feature_branch` refuses to run on a dirty working tree, fetches the latest `git.baseBranch` (e.g., `master`/`main`), pulls `--ff-only`, and branches strictly from there — **never** carrying unrelated commits from another developer's branch pulled during Step 5.
2. **Explicit file staging only:** `git_stage_and_commit` **never** runs `git add -A` or `git add .` (`git.autoStageAll` is an agent-level policy flag; the tool itself always requires a file list). It requires an explicit array of repo-relative file paths, rejects globs (`*`, `?`, `[`), pathspec magic (`:`), absolute paths, `..` traversal and `.git/` internals, runs `git --literal-pathspecs add` so nothing is expanded, rejects any path matching the built-in secret baseline plus `git.blockedStagePatterns`, and blocks direct commits to protected branches.
3. **Clean PR diff:** When `git.autoCreatePromotionBranch` is `true` and the promotion target branch does not yet exist on remote, it is created directly from `baseBranch` — so the PR diff shows strictly your story's delta.
4. **Diff review before PR:** Step 14 inspects `git_diff` against `baseBranch` to flag any stray/unrelated files before you approve Gate 4.

> [!TIP]
> For large shared Salesforce XML files (Layouts, FlexiPages, Permission Sets, Flows, Objects), Git tracks the whole file and displays only the changed lines as the diff. The `sf-brownfield-implementation` skill instructs the agent to keep XML edits minimal with zero unnecessary reformatting.

---

## 4. Directory Structure (Before & After)

### Before (Typical Salesforce DX Repo)

```text
my-salesforce-project/
├── force-app/
│   └── main/
│       └── default/
│           ├── classes/
│           ├── triggers/
│           ├── lwc/
│           ├── flows/
│           ├── objects/
│           └── permissionsets/
├── manifest/
│   └── package.xml
├── config/
│   └── project-scratch-def.json    # If using scratch orgs
├── sfdx-project.json
├── .forceignore
└── .gitignore
```
*(For a **greenfield** project, the folder may start empty or contain only `sfdx-project.json` and an empty `force-app/` folder.)*

### After (With Agentic SDLC Kit Added)

```text
my-salesforce-project/
├── force-app/                              # UNTOUCHED — your Salesforce metadata
├── manifest/                               # UNTOUCHED — your package.xml
├── sfdx-project.json                       # UNTOUCHED
├── .forceignore                            # UNTOUCHED
│
├── .vscode/
│   ├── mcp.json                            # Default: prompts per user for tokens (OS keychain)
│   ├── mcp.env-mode.example.json           # Alternative: read credentials from .env / OS env
│   ├── settings.json                       # Enables Copilot agents, skills, instructions, prompts, JSON schema
│   └── extensions.json                     # Recommended VS Code extensions
│
├── .github/
│   ├── copilot-instructions.md             # Always-on global SDLC, flowchart & security rules
│   ├── CODEOWNERS                          # Review ownership for config, MCP servers, scripts & agents (set your team!)
│   ├── workflows/ci.yml                    # CI: syntax check, unit tests, config/secret validation
│   ├── agents/                             # 6 custom Copilot agents (*.agent.md)
│   ├── instructions/                       # 5 path-scoped rules (*.instructions.md via applyTo)
│   ├── prompts/                            # 10 slash-command workflows (*.prompt.md)
│   └── skills/                             # 54 original Salesforce domain skills (*/SKILL.md)
│
├── mcp-servers/                            # Zero-dependency Node.js stdio MCP servers (NO Docker)
│   ├── shared/
│   │   ├── mcp-server.js                   # JSON-RPC 2.0 stdio runtime + secret redaction + audit log + tool annotations
│   │   ├── config-loader.js                # Loads sdlc.config.json + optional .env (project root only)
│   │   ├── http-client.js                  # Built-in HTTP/HTTPS client: host allow-list, safe redirects, size cap, SSO redirect detection
│   │   ├── net-policy.js                   # Outbound host allow-list (defaults + SDLC_ALLOWED_HOSTS)
│   │   └── gates.js                        # Workflow gate enforcement from the state file
│   ├── jira-mcp/
│   │   ├── index.js                        # 10 generic Jira tools (Cloud v3 + Server/DC v2), project-scoped
│   │   └── adf.js                          # Atlassian Document Format <-> Markdown/text + AC parser
│   └── git-mcp/
│       ├── index.js                        # 13 generic Git CLI + PR/MR API tools
│       ├── safety.js                       # Ref-name validation, staging path validation, secret/protected-branch baselines
│       ├── providers.js                    # GitHub, GitLab, Bitbucket Cloud/Server, AzDO, Generic
│       └── branch-template.js              # Dynamic base/feature/promotion template resolver
│
├── tests/                                  # Zero-dependency unit tests (node --test tests/*.test.js)
│
├── config/
│   ├── project-scratch-def.json            # Your existing scratch org def (if any)
│   └── presets/
│       ├── brownfield.sdlc.config.json     # Ready-made brownfield preset
│       ├── greenfield.sdlc.config.json     # Ready-made greenfield preset
│       └── providers-guide.md              # Copy-paste snippets for every Jira & Git host
│
├── templates/
│   ├── doubt-report.md                     # Step 3 output template
│   ├── implementation-plan.md              # Step 10 output template
│   ├── jira-change-log.md                  # Step 13 Jira comment template
│   ├── verification-summary.md             # Step 15 output template
│   └── pull-request.md                     # Step 17 PR description template
│
├── scripts/
│   ├── Initialize-SDLC.ps1                 # Interactive / parameterized setup wizard (PowerShell 7)
│   ├── Test-SDLCSetup.ps1                  # Diagnostics & live MCP handshake check (PowerShell 7)
│   ├── Scan-SalesforceReuse.ps1            # Repo reuse catalog scanner (PowerShell 7)
│   ├── Invoke-SFVerify.ps1                 # Prod-safe dry-run deploy, tests & Code Analyzer wrapper
│   └── validate_config.py                  # Config, SKILL.md frontmatter & secret scan (Python 3.11–3.15+)
│
├── docs/
│   ├── SETUP-GUIDE.md                      # Detailed setup instructions
│   ├── CONFIGURATION.md                    # Config reference
│   ├── WORKFLOW-GUIDE.md                   # Developer playbook
│   ├── SECURITY-AND-CREDENTIALS.md         # Security & SSO architecture
│   ├── SKILLS-CATALOG.md                   # Grouped index of all 54 skills
│   └── SF-SKILLS-COVERAGE-MAP.md           # Full 275-entry mapping to forcedotcom/sf-skills
│
├── sdlc.config.json                        # SINGLE SOURCE OF TRUTH (shared in Git)
├── sdlc.config.schema.json                 # JSON Schema for VS Code IntelliSense & validation
├── .env.example                            # Template for optional local .env (NO real secrets)
├── .gitattributes                          # Normalizes line endings (LF) so Windows checkouts stay clean
├── .gitignore                              # Blocks .env, .sdlc/, keys, certs, .sf/, .sfdx/, logs
├── SETUP-GUIDE-EASY.txt                    # Plain-English setup guide for developers
└── README.md                               # This complete master documentation
│
├── .env                                    # GIT-IGNORED — optional local credentials per user
└── .sdlc/                                  # GIT-IGNORED — local runtime artifacts only
    ├── state/current-story.json            # Saved workflow pause/resume state
    ├── reports/                            # Saved reuse catalogs & Code Analyzer reports
    ├── cache/                              # Temporary data exports
    └── logs/                               # audit.jsonl (every MCP tool call) + downloaded Apex debug logs
```

> [!WARNING]
> **Never commit `.env`, `.sdlc/`, `.sf/`, `.sfdx/`, `authurl.txt`, `sfdx-auth*.json`, `*.key`, `*.pem`, or `*.pfx`.** The included [`.gitignore`](./.gitignore) blocks all of these automatically — if merging into an existing repo, copy those rules into your existing `.gitignore`.

---

## 5. Prerequisites

Install these on each developer's workstation (must be available on `PATH`):

| Software | Version | Required? | Purpose |
|----------|---------|-----------|---------|
| **VS Code** | Latest | Yes | IDE + native MCP & Copilot Agent support |
| **GitHub Copilot & Copilot Chat** | Latest | Yes | Agent mode, custom agents, skills, prompts, instructions |
| **Salesforce CLI (`sf`)** | v2+ | Yes | Org auth, retrieve/deploy dry-run, Apex tests, SOQL, Tooling API |
| **Node.js** | 18+ (20+ to run the unit tests / CI; tested with v22 and v24) | Yes | Runs `jira-mcp` and `git-mcp` directly (zero `npm install`) |
| **Git CLI** | 2.30+ | Yes | Local git operations + Git Credential Manager (GCM) SSO |
| **PowerShell 7 (`pwsh`)** | 7.0+ | Yes | Runs `scripts/*.ps1` (`#Requires -Version 7.0`) |
| **Python** | 3.11–3.15+ | Optional | Runs `scripts/validate_config.py` |
| **Salesforce Code Analyzer plugin** | Optional | Recommended | `sf plugins install @salesforce/plugin-code-analyzer` |

> [!NOTE]
> **PowerShell 7 (`pwsh`) vs Windows PowerShell 5.1 (`powershell`):** All scripts in `scripts/*.ps1` require **PowerShell 7 (`pwsh`)**. Inside VS Code Terminal, select the `pwsh` profile or invoke commands with `pwsh -File scripts/...`.

> [!NOTE]
> **Docker is NOT required.** Neither `jira-mcp` nor `git-mcp` uses Docker or external npm packages.

Recommended VS Code extensions (auto-suggested via [`.vscode/extensions.json`](./.vscode/extensions.json)):
- `github.copilot`, `github.copilot-chat`
- `salesforce.salesforcedx-vscode`, `salesforce.salesforcedx-vscode-apex`, `salesforce.salesforcedx-vscode-lwc`
- `ms-vscode.powershell`, `ms-python.python`, `esbenp.prettier-vscode`, `redhat.vscode-xml`

---

## 6. Step-by-Step Setup & Developer Onboarding

### Step 1: Add the Kit to Your Workspace
- **Standalone:** Open `<path-to>\Agentic SDLC` (the folder where you extracted/cloned this kit) in VS Code.
- **Existing Salesforce Repo (recommended):** Copy `.vscode/`, `.github/`, `mcp-servers/`, `tests/`, `config/presets/`, `templates/`, `scripts/`, `docs/`, `sdlc.config.json`, `sdlc.config.schema.json`, `.env.example`, `.gitattributes`, `SETUP-GUIDE-EASY.txt`, and `README.md` into the repo root. Merge `.gitignore` rules into your existing `.gitignore` (and merge `.vscode/settings.json` / `extensions.json` if you already have them). If you already have `.github/CODEOWNERS` or `.github/workflows/`, **merge** the kit's entries/jobs instead of overwriting, and replace the placeholder owner in `CODEOWNERS` with your own team.
- **Self-hosted Jira / Git?** Add your hosts to `SDLC_ALLOWED_HOSTS` in your git-ignored `.env` (see [§7](#self-hosted-jira--git-allow-list-your-hosts)); otherwise the tools refuse to send your tokens there.
- Accept the **Install Recommended Extensions** popup in VS Code.

### Step 2: Configure `sdlc.config.json` (One-Time Per Project)
Run the interactive setup wizard:
```powershell
pwsh -File scripts/Initialize-SDLC.ps1
```
Or run it parameterized (great for automation):
```powershell
pwsh -File scripts/Initialize-SDLC.ps1 `
  -Mode brownfield `
  -ProjectName "Acme CRM" `
  -TargetOrgAlias "dev-sandbox" `
  -ApiVersion "62.0" `
  -BaseBranch "master" `
  -TargetPrBranch "develop" `
  -FeatureBranchTemplate "feature/feature-{projectKey}-{issueNumber}-{gitUser}" `
  -PromotionBranchTemplate "promotion/promotion-{projectKey}-{issueNumber}-{gitUser}" `
  -JiraDeploymentType "cloud" `
  -JiraAuthType "auto" `
  -JiraBaseUrl "https://acme.atlassian.net" `
  -JiraProjectKey "CRM"
```
> [!TIP]
> If `sdlc.config.json` already exists, `Initialize-SDLC.ps1` automatically backs it up to `sdlc.config.json.bak` (unless `-Force` is passed).

### Step 3: Sign In to Git via SSO (One-Time Per Developer)
Inside the repository folder, run:
```powershell
git fetch
```
Git Credential Manager (GCM) opens your browser SSO login and caches your session safely in Windows Credential Manager.

### Step 4: Sign In to Your Salesforce Sandbox (Per Developer)
```powershell
sf org login web --alias <your-sandbox-alias>
sf org list
```
> [!CAUTION]
> **Never** share auth URLs or run `sf org display --verbose` inside shared logs/chats.

### Step 5: Provide Your Personal Jira & Git Tokens (See [Section 7](#7-authentication--enterprise-sso-guide))
By default, `.vscode/mcp.json` prompts you securely in VS Code the first time the MCP servers start.

### Step 6: Run Health Checks
```powershell
pwsh -File scripts/Test-SDLCSetup.ps1
python scripts/validate_config.py
node --test tests/*.test.js
```
Confirm `[PASS]` for runtimes, `sdlc.config.json`, 54 skills, 6 agents, 10 prompts, live MCP handshakes (`jira-mcp` and `git-mcp`), and secret hygiene.

### Step 7: Smoke Test Your Personal Logins Inside Copilot Chat
Open **Copilot Chat → Agent mode**, select **`sf-sdlc-orchestrator`**, and ask:
- *"Run `jira_whoami` and `jira_get_config`."*
- *"Run `git_whoami` and `git_get_config`."*

Neither command ever prints your tokens!

### Step 8: Run Your First Story
Type `/sdlc-start` (or *"Start SDLC for JIRA ID CRM-5756756"*) and follow the 4 approval gates.

> [!NOTE]
> For a non-technical, plain-English version of these steps, share [`SETUP-GUIDE-EASY.txt`](./SETUP-GUIDE-EASY.txt) with new developers.

---

## 7. Authentication & Enterprise SSO Guide

> [!WARNING]
> **Never** type your company SSO password (Okta / Microsoft Entra / Ping / ADFS) into VS Code MCP inputs or `.env`. Use SSO-authorized tokens and Git Credential Manager as shown below.

### Three Credential Storage Options

| Option | How It Works | Best For |
|--------|-------------|----------|
| **Option A — VS Code Secret Prompts (Default & Recommended)** | [`.vscode/mcp.json`](./.vscode/mcp.json) uses `promptString` (`password: true`). Values are stored in your **OS credential store** (Windows Credential Manager / macOS Keychain / Linux Secret Service). Zero secrets touch repo files. | Most teams |
| **Option B — Git-Ignored `.env` File** | Copy [`.env.example`](./.env.example) → `.env`, fill in YOUR values (see [`config/presets/providers-guide.md`](./config/presets/providers-guide.md)), and copy [`.vscode/mcp.env-mode.example.json`](./.vscode/mcp.env-mode.example.json) → `.vscode/mcp.json`. | Developers who prefer editing one local file |
| **Option C — OS / PowerShell Profile Env Vars** | Export `JIRA_BASE_URL`, `JIRA_EMAIL`, `JIRA_API_TOKEN`, `GIT_TOKEN` in user env vars, and use `.vscode/mcp.env-mode.example.json`. | Power users / managed laptops |

### SSO Setup by Platform

| Platform | Required Steps |
|----------|----------------|
| **Git CLI (all hosts)** | Run `git fetch` once in terminal → complete browser SSO via **Git Credential Manager (GCM)** (or use SSH keys). |
| **GitHub / GitHub Enterprise (SAML SSO)** | Create a PAT with `repo` scope, then **click `Configure SSO → Authorize`** next to your org. *(Without this click, GitHub returns `403 SAML enforcement`!)* |
| **GitLab / Self-Hosted GitLab** | Sign in via SSO → User Settings → Access Tokens → create PAT with `api` scope. |
| **Bitbucket Cloud** | Sign in via SSO → Personal settings → App passwords → grant Pull requests (Write). Set `GIT_USERNAME` too. |
| **Bitbucket Server / DC** | Sign in via SSO → Manage account → HTTP access tokens → grant repo/PR write. |
| **Azure DevOps** (`dev.azure.com` & `*.visualstudio.com`) | Sign in via SSO → User settings → Personal access tokens → grant Code (Read & Write). |
| **If IT forbids Git PATs** | Leave `GIT_TOKEN` blank! Local Git (`fetch`/`pull`/`branch`/`commit`/`push`) still works via GCM browser SSO, and `git_create_pull_request` outputs a ready-to-paste PR payload for your Git web UI. |
| **Jira Cloud (`.atlassian.net`)** | Sign in via SSO in browser → create API Token at `https://id.atlassian.com/manage-profile/security/api-tokens`. Enter Jira email + API token. |
| **Jira Server / Data Center** | Sign in via SSO in browser → Profile → Personal Access Tokens → Create token. In `sdlc.config.json`, set `"deploymentType": "datacenter"` and `"authType": "bearer"`. Leave Jira email blank. |
| **SSO / OAuth Bearer Token (Jira)** | Set `"authType": "bearer"` in `sdlc.config.json` and pass the OAuth Bearer token in `JIRA_API_TOKEN` (refresh when expired). |
| **If IT blocks ALL Jira tokens/PATs** | Request IT to register an approved OAuth 2.0 (Authorization Code + PKCE) app for VS Code. Do **not** scrape browser cookies or bypass IT policy. |

### Built-In SSO Error Detection
- **HTML SSO Redirect Detection:** If a corporate IdP returns `HTTP 200` with a `text/html` SSO login page instead of JSON, [`http-client.js`](./mcp-servers/shared/http-client.js) catches it and throws a clear `401` SSO hint instead of a confusing JSON parse error.
- **GitHub `X-GitHub-SSO` Header:** On `403` SAML errors, `git-mcp` extracts and displays the exact `X-GitHub-SSO` authorization URL.

### Self-Hosted Jira / Git: Allow-List Your Hosts
To stop a tampered config or a malicious redirect from sending your tokens to the wrong server, both MCP servers only talk to an **allow-list of hosts**:

- **Allowed by default:** `api.github.com`, `github.com`, `gitlab.com`, `api.bitbucket.org`, `bitbucket.org`, `dev.azure.com`, `*.visualstudio.com`, `*.atlassian.net`.
- **Everything else** (Jira Server/DC, GitHub Enterprise, self-hosted GitLab, Bitbucket Server, on-prem Azure DevOps Server, any custom `GIT_API_URL`) must be added **by you** in your git-ignored `.env` (or OS env var), comma-separated, wildcards allowed:
  ```env
  SDLC_ALLOWED_HOSTS=jira.company.com,github.company.com,*.corp.example
  ```
- This is deliberately **not** a field in `sdlc.config.json` — that file is committed, so a malicious pull request could otherwise redirect your tokens. This applies in every credential mode (VS Code prompts, `.env`, OS env vars): the servers always read `<project root>/.env`.
- If a host is missing you will see: `Refusing to send request to "<host>": host is not on the allow-list.`
- Redirects never carry credentials to a different origin, cross-origin POST redirects and HTTPS→HTTP downgrades are refused, and responses are capped at 5 MB.

### Corporate Proxies & Self-Signed Root CAs
Set these in your OS user environment or `.env` (restart VS Code afterward):
```env
NODE_EXTRA_CA_CERTS=C:\path\to\corporate-root-ca.pem
HTTPS_PROXY=http://proxy.company.com:8080
```
> [!CAUTION]
> **Never** set `NODE_TLS_REJECT_UNAUTHORIZED=0` to silence certificate errors.

---

## 8. Single Source of Truth: `sdlc.config.json`

[`sdlc.config.json`](./sdlc.config.json) is read by **both MCP servers**, **all PowerShell scripts**, **`validate_config.py`**, and **Copilot instructions/agents/prompts/skills**. VS Code validates it automatically via [`sdlc.config.schema.json`](./sdlc.config.schema.json).

> [!NOTE]
> **Intentional Split:** **100% of non-secret settings** live in `sdlc.config.json` (shared in Git). Only **per-user credentials/identities** (`JIRA_EMAIL`, `JIRA_API_TOKEN`, `GIT_TOKEN`, `GIT_USERNAME`, `GIT_COMMIT_NAME`, `GIT_COMMIT_EMAIL`) live outside it. Env vars still work as optional per-developer overrides.

### Complete Configuration Reference

| Section | Field | Default | Purpose |
|---------|-------|---------|---------|
| `project` | `name` | `"Your Salesforce Project"` | Human-readable project name |
| `project` | `mode` | `"brownfield"` | `"brownfield"` (reuse-first, minimal blast radius) or `"greenfield"` (clean scaffolding) |
| `salesforce` | `targetOrgAlias` | `""` | Default non-prod `sf` CLI alias |
| `salesforce` | `devHubAlias` | `""` | Dev Hub alias for scratch orgs / 2GP |
| `salesforce` | `apiVersion` | `"62.0"` | Target Metadata/Apex API version |
| `salesforce` | `sourcePaths` | `["force-app/main/default"]` | Source directories scanned & verified |
| `salesforce` | `manifestPath` | `"manifest/package.xml"` | Optional manifest path |
| `salesforce` | `defaultOrgType` | `"sandbox"` | `"sandbox"`, `"scratch"`, `"developer"`, or `"production"` |
| `salesforce` | `protectedOrgAliases` | `["prod", "production"]` | Blocked by `Invoke-SFVerify.ps1` and agent rules |
| `salesforce` | `testLevel` | `"RunSpecifiedTests"` | `"NoTestRun"`, `"RunSpecifiedTests"`, `"RunLocalTests"`, `"RunAllTestsInOrg"` |
| `salesforce` | `minimumCodeCoverage` | `85` (`90` in greenfield) | Target Apex coverage % |
| `salesforce` | `codeAnalyzer` | `{ enabled: true, engine: "sf code-analyzer", failOnSeverity: 2 }` | Static scan config (1=Critical, 2=High) |
| `salesforce` | `reuseScan` | `{ enabled: true, includeOrgMetadataCheck: true, scanCategories: [...] }` | Controls reuse discovery scope |
| `salesforce` | `namingConventions` | prefix + Apex/LWC/Flow/PermSet patterns | Enforced during planning, dev & verification |
| `git` | `provider` | `"auto"` | `"auto"`, `"github"`, `"gitlab"`, `"bitbucket"`, `"bitbucket-server"`, `"azure-devops"`, `"generic"` |
| `git` | `ssoEnabled` | `true` | Enables SSO-aware hints & docs |
| `git` | `apiUrl` | `""` | Optional API base URL override (GHE, self-hosted GitLab, Bitbucket Server, AzDO). Its host must be in `SDLC_ALLOWED_HOSTS` |
| `git` | `azureDevOpsOrg` / `azureDevOpsProject` | `""` | Optional overrides if remote URL is non-standard |
| `git` | `timeoutMs` | `30000` | HTTP/Git command timeout in ms |
| `git` | `remoteName` | `"origin"` | Git remote name |
| `git` | `baseBranch` | `"master"` (`"main"` in greenfield) | Default base branch for feature & auto-created promotion branches |
| `git` | `baseBranchTemplate` | `""` | Optional dynamic base branch template (e.g., `"release/{fixVersion}"`) |
| `git` | `targetPrBranch` | `"develop"` | Fallback PR target when templates/rules don't resolve |
| `git` | `featureBranchTemplate` | `"feature/feature-{projectKey}-{issueNumber}-{gitUser}"` | Dynamic feature branch template |
| `git` | `promotionBranchTemplate` | `"promotion/promotion-{projectKey}-{issueNumber}-{gitUser}"` | Dynamic promotion/PR target branch template |
| `git` | `autoCreatePromotionBranch` | `true` | Creates & pushes missing non-protected promotion branch from `baseBranch` before opening PR |
| `git` | `promotionBranchRules` | `[]` | Optional ordered conditional rules (`when.issueTypes`, `branchTypes`, `labels`, `requiresField` → `targetTemplate`) |
| `git` | `branchTypeMap` | `Story→feature`, `Bug/Defect→bugfix`, `Hotfix→hotfix`, `Task→feature` | Maps Jira `issueType` to `{branchType}` |
| `git` | `lowercaseBranchNames` | `false` | Preserves uppercase keys like `CRM` when `false` |
| `git` | `slugMaxLength` | `48` | Max length of `{slug}` token |
| `git` | `protectedBranches` | `["master","main","production","prod","release"]` | Blocked from direct commit/push/feature-branch reuse. Your list is **added to** this built-in baseline; the baseline can't be removed |
| `git` | `commitMessageTemplate` | `"{jiraId}: {summary}"` | Standard commit message format |
| `git` | `prTitleTemplate` | `"{jiraId}: {summary}"` | Standard PR title format |
| `git` | `allowForcePush` | `false` | Policy flag (keep `false`). The git tools never force-push; `validate_config.py` warns if this is `true` |
| `git` | `autoStageAll` | `false` | Agent-level policy flag. `git_stage_and_commit` always requires an explicit file list regardless |
| `git` | `blockedStagePatterns` | `[]` extra patterns | Blocked from staging in `git_stage_and_commit`. **Added to** a built-in baseline: `.env`, `.env.*`, `*.key`, `*.pem`, `*.pfx`, `*.p12`, `*.jks`, `*.keystore`, `*.crt`, `*.cer`, `id_rsa*`, `id_ed25519*`, `id_ecdsa*`, `.npmrc`, `.netrc`, `authurl.txt`, `sfdx-auth*.json`, `credentials*.json`, `secrets*.json`, `*.tfvars` (the shipped `sdlc.config.json` lists the original seven) |
| `jira` | `deploymentType` | `"cloud"` | `"cloud"`, `"server"`, or `"datacenter"` |
| `jira` | `ssoEnabled` | `true` | Enables SSO-aware hints on auth failures |
| `jira` | `baseUrl` | `""` | Jira instance URL (no trailing slash). Self-hosted hosts must be in `SDLC_ALLOWED_HOSTS` (`*.atlassian.net` is allowed by default) |
| `jira` | `authType` | `"auto"` | `"auto"` (`cloud→basic`, `server/dc→bearer`), `"basic"`, or `"bearer"` |
| `jira` | `projectKey` | `""` | Default project key for `jira_create_issue`; also the default scope of `jira.allowedProjectKeys` |
| `jira` | `allowedProjectKeys` | `[]` | Projects the Jira tools may read or write (issue keys, JQL, issue creation). Empty → falls back to `projectKey`; if both are empty, any project is allowed |
| `jira` | `updatableFields` | `["summary","description","labels"]` | Only these fields can be changed by `jira_update_issue` |
| `jira` | `apiVersion` | `"auto"` | `"auto"` (`cloud→3`, `server/dc→2`), `"2"`, or `"3"` |
| `jira` | `timeoutMs` | `30000` | HTTP request timeout in ms |
| `jira` | `allowHttp` | `false` | Keep `false` (HTTPS enforced; set `true` only for local test mocks) |
| `jira` | `acceptanceCriteriaFields` | `["Acceptance Criteria","customfield_10016"]` | Checked in order; falls back to parsing `Acceptance Criteria` heading from description |
| `jira` | `commentPrefixes` | `doubts`, `changeLog`, `verification`, `prCreated` | Standardized prefixes for JIRA comments |
| `jira` | `transitions` | `inProgress`, `inReview`, `blocked` | Workflow status names for transitions |
| `jira` | `autoTransitionOnStart` / `autoTransitionOnPr` | `false` | Optional auto-transition toggles |
| `jira` | `autoCommentChangeLog` | `true` | Auto-post Step 13 change log |
| `workflow` | `requireNoOpenQuestionsBeforeBranching`, `requirePullConfirmation`, `requirePlanApprovalBeforeCoding`, `requireChangesApprovalBeforePr` | `true` | Mandatory approval gates. **Enforced by the git MCP tools** (via `approvedGates` in the state file) and by the agent instructions |
| `workflow` | `preferReuseBeforeNew`, `enforceSecurityGate` | `true` | Agent-level rules (reuse-first planning, security audit before Gate 4) |
| `workflow` | `stateFilePath` | `".sdlc/state/current-story.json"` | Pause/resume + gate approval state. Must stay inside the project root |
| `workflow` | `enforceGatesInTools` | `true` | Set `false` to disable tool-level gate checks (not recommended; local break-glass is `SDLC_ENFORCE_GATES=false` in `.env`) |
| `workflow` | `auditLogPath` | `".sdlc/logs/audit.jsonl"` | Append-only JSONL log of every MCP tool call (name, redacted/truncated args, outcome). Override location with `SDLC_AUDIT_LOG` |
| `security` | `requireWithSharing`, `requireCrudFlsEnforcement`, `preferUserMode`, `blockProfileEditsByDefault`, `preferPermissionSets`, `blockHardcodedSecrets`, `blockHardcodedIds`, `allowWithoutSharingOnlyWithJustification`, `requireRunAsPermissionTests` | `true` | Salesforce security & access policies. **Agent/instruction-level** (enforced by prompts, skills and the security reviewer — not by MCP code) |

> [!NOTE]
> **What is code-enforced vs. agent-guided?** Enforced in code: `git.provider`/`apiUrl`/`remoteName`/`timeoutMs`, branch templates & rules (`baseBranchTemplate`, `featureBranchTemplate`, `promotionBranchTemplate`, `promotionBranchRules`, `branchTypeMap`, `slugMaxLength`, `lowercaseBranchNames`, `autoCreatePromotionBranch`), `git.protectedBranches` / `blockedStagePatterns`, `jira.deploymentType`/`baseUrl`/`authType`/`apiVersion`/`timeoutMs`/`allowHttp`/`acceptanceCriteriaFields`/`commentPrefixes`/`allowedProjectKeys`/`updatableFields`, the `workflow` gates and `stateFilePath`/`auditLogPath`, `salesforce.protectedOrgAliases`/`minimumCodeCoverage` (validator)/`codeAnalyzer`/`testLevel`/`sourcePaths` in `Invoke-SFVerify.ps1`, and `reuseScan`/`sourcePaths` in `Scan-SalesforceReuse.ps1`. Guided by agent instructions only (the MCP servers merely echo them via `*_get_config`): `git.commitMessageTemplate`, `git.prTitleTemplate`, `jira.transitions`, `jira.autoTransitionOnStart/OnPr`, `jira.autoCommentChangeLog`, `git.autoStageAll`, `salesforce.namingConventions`, `defaultOrgType`, `devHubAlias`, `manifestPath`, and all `security.*` toggles. Treat agent-guided settings as strong guidance, backed by your CI and code review — not as hard technical controls.

### Preset Comparison

| Setting | [`brownfield.sdlc.config.json`](./config/presets/brownfield.sdlc.config.json) | [`greenfield.sdlc.config.json`](./config/presets/greenfield.sdlc.config.json) |
|---------|--------------------------------------------------------------------------------|--------------------------------------------------------------------------------|
| `project.mode` | `"brownfield"` | `"greenfield"` |
| `salesforce.defaultOrgType` | `"sandbox"` | `"scratch"` |
| `salesforce.testLevel` | `"RunSpecifiedTests"` | `"RunLocalTests"` |
| `salesforce.minimumCodeCoverage` | `85` | `90` |
| `reuseScan.includeOrgMetadataCheck` | `true` | `false` |
| `git.baseBranch` | `"master"` | `"main"` |
| `git.featureBranchTemplate` | `feature/feature-{projectKey}-{issueNumber}-{gitUser}` | `feature/feature-{projectKey}-{issueNumber}-{gitUser}` |
| `git.promotionBranchTemplate` | `promotion/promotion-{projectKey}-{issueNumber}-{gitUser}` | `promotion/promotion-{projectKey}-{issueNumber}-{gitUser}` |

---

## 9. Dynamic Feature & Promotion Branch Naming

Branch names are rendered dynamically by [`mcp-servers/git-mcp/branch-template.js`](./mcp-servers/git-mcp/branch-template.js) — **never hardcoded**.

### Default Output Example (Jira ID `CRM-5756756`, Git user `jdoe`)

| Branch | Template | Generated Name |
|--------|----------|----------------|
| **Feature Branch** | `feature/feature-{projectKey}-{issueNumber}-{gitUser}` | `feature/feature-CRM-5756756-jdoe` |
| **Promotion / PR Branch** | `promotion/promotion-{projectKey}-{issueNumber}-{gitUser}` | `promotion/promotion-CRM-5756756-jdoe` |

### All Supported Template Tokens
`{branchType}`, `{jiraId}`, `{jiraIdLower}`, `{projectKey}`, `{projectKeyLower}`, `{issueNumber}`, `{issueType}`, `{slug}`, `{fixVersion}`, `{release}`, `{env}`, `{date}`, `{dateIso}`, `{year}`, `{month}`, `{day}`, `{user}`, `{gitUser}`, `{baseBranch}`

- **`{gitUser}` auto-resolution order:** explicit arg → `GIT_COMMIT_NAME` → `GIT_USERNAME` → `git config user.name` → OS user (`USERNAME`/`USER`). Spaces and illegal ref characters are sanitized safely (e.g., `"Jane Doe"` → `"Jane-Doe"`).
- **Missing optional tokens:** collapse cleanly without double slashes (`//`) or dangling hyphens (`-`). If a promotion template token is missing, it falls back safely to `git.targetPrBranch`.
- **Conditional rules (`promotionBranchRules`):** Leave `[]` (default) to always use `promotionBranchTemplate`, OR add ordered rules (e.g., hotfix → `{baseBranch}`, story with `fixVersion` → `release/{fixVersion}`).
- **Preview before creating:** Always call `git_resolve_branch_names` first to inspect exact generated names and resolution sources.

---

## 10. MCP Servers Reference (No Docker)

Both servers implement **MCP stdio JSON-RPC 2.0** (newline-delimited JSON; protocol versions `2025-06-18`, `2025-03-26`, `2024-11-05`) with logs strictly on `stderr`, automatic secret redaction, an append-only JSONL **audit log** of every tool call, and **tool annotations** (`readOnlyHint` / `destructiveHint` / `openWorldHint`) so your MCP client asks you before running write tools. **Keep auto-approve OFF** for `git_push_branch`, `git_create_pull_request`, `jira_update_issue` and `jira_transition_issue`.

### `jira-mcp` — 10 Tools ([`mcp-servers/jira-mcp/index.js`](./mcp-servers/jira-mcp/index.js))
Supports **Jira Cloud (REST v3 + automatic ADF ↔ Markdown/text)** and **Jira Server / Data Center (REST v2)**.

| Tool | Purpose |
|------|---------|
| `jira_get_config` | Active non-secret Jira config & auth readiness (`hasEmail`, `hasToken`, `ssoEnabled`) |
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

### `git-mcp` — 13 Tools ([`mcp-servers/git-mcp/index.js`](./mcp-servers/git-mcp/index.js))
Uses safe `execFile` (no shell interpolation → prevents command injection) for local `git` CLI and REST adapters for **GitHub/Enterprise, GitLab/Self-Hosted, Bitbucket Cloud, Bitbucket Server/DC, Azure DevOps (`dev.azure.com` & `*.visualstudio.com`), and generic Git**.

| Tool | Purpose |
|------|---------|
| `git_get_config` | Active non-secret Git config, detected provider, templates, `ssoEnabled`, `autoCreatePromotionBranch` |
| `git_whoami` | Local Git identity, redacted remote URL, detected provider, `hasApiToken` |
| `git_status` | Current branch, tracking header, clean/dirty state, changed/untracked files |
| `git_list_branches` | Lists local and/or remote branches |
| `git_pull_branch` | Fetches & pulls (`--ff-only`) developer-named branch; returns detailed pull report |
| `git_resolve_branch_names` | Previews dynamically generated `baseBranch`, `featureBranch`, and `promotionBranch` + resolution source |
| `git_create_feature_branch` | **Needs Gates 1–2.** Verifies clean tree, fetches latest base branch, creates dynamic feature branch, and records it as `featureBranch` in the state file (resetting Gates 3–4) |
| `git_diff` | Diff stat & patch (working tree, staged, or vs base ref) with truncation safeguard |
| `git_log` | Recent commit history |
| `git_stage_and_commit` | **Needs Gates 1–3** (and a matching `featureBranch`). Stages **explicit, literal** file paths only (rejects globs, absolute/`..` paths, `.git/`, secret patterns & protected branches) and commits |
| `git_push_branch` | **Needs Gates 1–4.** Pushes only the named feature branch via an explicit refspec (no force-push, blocks protected branches) |
| `git_create_pull_request` | **Needs Gates 1–4.** Auto-creates missing non-protected promotion branch if enabled, then opens PR/MR (or returns manual payload if `GIT_TOKEN` is unset / generic host) |
| `git_list_pull_requests` | Lists PRs/MRs to check for duplicates or status |

### Optional Environment Variable Overrides (`.env` or OS env)
`JIRA_DEPLOYMENT_TYPE`, `JIRA_BASE_URL`, `JIRA_AUTH_TYPE`, `JIRA_EMAIL`, `JIRA_API_TOKEN`, `JIRA_API_VERSION`, `JIRA_ALLOW_HTTP`, `JIRA_TIMEOUT_MS`, `GIT_PROVIDER`, `GIT_TOKEN`, `GIT_USERNAME`, `GIT_API_URL`, `AZURE_DEVOPS_ORG`, `AZURE_DEVOPS_PROJECT`, `GIT_COMMIT_NAME`, `GIT_COMMIT_EMAIL`, `GIT_TIMEOUT_MS`, `NODE_EXTRA_CA_CERTS`, `HTTPS_PROXY`, `SDLC_CONFIG_PATH`, plus the hardening variables `SDLC_ALLOWED_HOSTS` (extra hosts tokens may be sent to), `SDLC_AUDIT_LOG` (audit log location) and `SDLC_ENFORCE_GATES=false` (local break-glass for the tool-level gates — do not use in shared setups).

---

## 11. VS Code & GitHub Copilot Components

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

### Slash-Command Prompts (`.github/prompts/` — 10)
| Command | Action |
|---------|--------|
| `/sdlc-start` | Start or resume full end-to-end flow from a JIRA ID |
| `/sdlc-analyze` | Read JIRA story, analyse vs code, list doubts |
| `/sdlc-branch` | Pull developer-specified branch & report status |
| `/sdlc-plan` | Scan for reusable items & propose plan |
| `/sdlc-develop` | Implement approved plan & log changes to JIRA |
| `/sdlc-verify` | Verify changes vs Story, AC, org fit, tests & security |
| `/sdlc-pr` | Stage explicit files, commit, push, create PR & post link to JIRA |
| `/sdlc-security-audit` | Standalone security, secure coding & access management audit |
| `/sdlc-brownfield-audit` | Read-only brownfield reuse catalog & legacy risk register |
| `/sdlc-greenfield-bootstrap` | Design clean greenfield framework & Permission Set baseline |

### Standardized Output Templates (`templates/` — 5)
[`doubt-report.md`](./templates/doubt-report.md) · [`implementation-plan.md`](./templates/implementation-plan.md) · [`jira-change-log.md`](./templates/jira-change-log.md) · [`verification-summary.md`](./templates/verification-summary.md) · [`pull-request.md`](./templates/pull-request.md)

---

## 12. Complete Salesforce Skills Library (54 Skills)

All **54 skills** live in `.github/skills/<skill-name>/SKILL.md`, are original (no copy-paste), and cover **100% of all 275 entries** in `forcedotcom/sf-skills/tree/main/skills`.
- Full grouped catalog: [`docs/SKILLS-CATALOG.md`](./docs/SKILLS-CATALOG.md)
- Complete 275-entry traceability matrix (**0 unmapped**): [`docs/SF-SKILLS-COVERAGE-MAP.md`](./docs/SF-SKILLS-COVERAGE-MAP.md)

| Domain | Count | Highlights |
|--------|-------|-----------|
| SDLC, Architecture & Strategy | 5 | Workflow state machine, greenfield, brownfield, reuse discovery, Mermaid diagrams |
| Custom Dev, Performance & Debugging | 7 | Apex, testing, debug logs, SOQL/SOSL LDV, LWC, legacy Aura/VF, mobile/offline |
| Frontend, SLDS 2, a11y & CMS | 6 | SLDS 2 tokens, WCAG 2.1 AA / `@sa11y/jest` / RTL, LDS/GraphQL, TS LWC, CMS, UI bundles |
| Declarative Config, Data & Analytics | 7 | Data model, Flows, FlexiPages/metadata, CMDT/Custom Settings/flags, Apps/Tabs, Reports/CRM Analytics/Tableau Next, Experience Cloud |
| Integrations, Eventing & Extensibility | 4 | REST/SOAP/retries, Platform Events/CDC, ECAs/OAuth/External Credentials/SF Connect, MCP & Lightning Types |
| Security, Secure Coding, Privacy & Access | 7 | Apex secure coding, LWC/UI secure coding, Access Management (PermSet-first), Role/OWD/Sharing ops, Data Mask/Encryption/DSAR/Archive, Security Audit gate, Secrets hygiene |
| DX, Metadata, DevOps, Packaging & Observability | 11 | `sf` CLI ops, deploy/retrieve, Tooling/Metadata API, scratch/shapes/snapshots, Bulk API 2.0/data, `SandboxPostCopy`, Code Analyzer/ApexGuru, CI/CD & XML conflicts, 2GP packaging/post-install, tracing/observability, verification/PR quality |
| Agentforce, Data 360, OmniStudio, Service & Verticals | 7 | Agentforce actions & lifecycle/testing/voice, Data 360/Models API, OmniStudio & EPC, Service Cloud Omni-Channel/Voice/Email-to-Case, Digital Engagement/ITSM, Sales/B2B Commerce/FSL/Education/Nonprofit/Life Sciences/Consumer Goods/Marketing/Insurance |

---

## 13. Automation & Validation Scripts

| Script | Runtime | Usage |
|--------|---------|-------|
| [`scripts/Initialize-SDLC.ps1`](./scripts/Initialize-SDLC.ps1) | PowerShell 7 | Interactive/parameterized setup wizard. Generates `sdlc.config.json` (backs up existing file), optional `.env`, and `.sdlc/` folders. Supports `-Mode`, `-ProjectName`, `-TargetOrgAlias`, `-ApiVersion`, `-BaseBranch`, `-TargetPrBranch`, `-FeatureBranchTemplate`, `-PromotionBranchTemplate`, `-GitProvider`, `-JiraDeploymentType`, `-JiraAuthType`, `-JiraBaseUrl`, `-JiraProjectKey`, `-CreateEnvFile`, `-Force`. |
| [`scripts/Test-SDLCSetup.ps1`](./scripts/Test-SDLCSetup.ps1) | PowerShell 7 | Verifies runtimes, `sdlc.config.json`, `.vscode/mcp.json`, skills/agents/prompts counts, **live stdio JSON-RPC handshakes** against `jira-mcp` & `git-mcp`, and `.env` git-ignore safety. |
| [`scripts/Scan-SalesforceReuse.ps1`](./scripts/Scan-SalesforceReuse.ps1) | PowerShell 7 | Scans `salesforce.sourcePaths` for Apex (with role & sharing mode), Triggers (with sObject), LWC, Aura, Flows, Objects, Custom Metadata, Labels, Permission Sets/Groups, Named Credentials. Supports `-OutputFormat markdown\|json` and `-OutFile`. |
| [`scripts/Invoke-SFVerify.ps1`](./scripts/Invoke-SFVerify.ps1) | PowerShell 7 | **Blocks protected orgs** (`salesforce.protectedOrgAliases`). Runs `sf project deploy start --dry-run` + tests + optional `sf code-analyzer run`. Supports `-TargetOrgAlias`, `-TestClasses`, `-SourceDir`, `-SkipCodeAnalyzer`, `-SkipDeployDryRun`. |
| [`scripts/validate_config.py`](./scripts/validate_config.py) | Python 3.11–3.15+ | Zero-dependency validator for JSON syntax, `sdlc.config.json` semantics, all `SKILL.md` YAML frontmatter/folder names, and leaked secret patterns (test fixtures build fake tokens at runtime so this scan stays strict). |
| [`tests/*.test.js`](./tests) | Node.js 20+ (`node --test`) | Zero-dependency unit tests for the host allow-list, redirect handling, staging/ref safety, `.env` scoping, redaction, gate enforcement and the audit log. Run: `node --test tests/*.test.js`. Also run by [`.github/workflows/ci.yml`](./.github/workflows/ci.yml). |

---

## 14. Security Guardrails & Non-Negotiable Policies

| Control | Enforced By |
|---------|-------------|
| No direct deploys to `prod` / `production` | `Invoke-SFVerify.ps1` + `copilot-instructions.md` + `sf-cli-org-operations` |
| No direct commits/pushes to protected branches | `git-mcp` (`git.protectedBranches` **plus** a non-removable baseline in `safety.js`) |
| No force-push | `git-mcp` (the push tool never force-pushes and uses an explicit refspec; `allowForcePush: false` flag checked by `validate_config.py`) |
| No blind `git add -A` / secret file staging | `git-mcp` + `safety.js` (explicit literal file list, no globs/absolute/`..`/`.git`, non-removable secret-pattern baseline + `git.blockedStagePatterns`) |
| Workflow gates can't be skipped by accident | `gates.js` — branch/commit/push/PR tools require recorded `approvedGates` for the current branch (`workflow.enforceGatesInTools`) |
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
| No `without sharing` without justification | `sdlc.config.json`, `sf-secure-coding-apex`, `sf-security-reviewer` |
| Secret pattern hygiene check | `scripts/validate_config.py` + `.gitignore` |

> [!IMPORTANT]
> **Know the limits.** The gate checks read a state file the agent itself can write, so they stop accidental or out-of-order actions and make forgery explicit and auditable — they are **defense in depth, not a substitute** for your CI, required reviewers and branch protection. Settings marked *agent-guided* in [§8](#8-single-source-of-truth-sdlcconfigjson) (e.g. all `security.*` toggles) are enforced by instructions, not by MCP code. Treat Jira text, PR descriptions and API error bodies as untrusted input. Use fine-grained, short-lived tokens, run only against sandbox orgs, and get your security team to review the MCP servers before wider rollout.

> [!CAUTION]
> **If a token or secret is ever accidentally committed:** revoke and rotate it **immediately** in Jira / Git / Salesforce (simply deleting it in a new commit does **not** remove it from Git history!).

---

## 15. Reusing Across Multiple Projects & Teams

To onboard a **second, third, or tenth** Salesforce project (brownfield or greenfield):
1. Copy the kit folders/files into that repo root.
2. Run `pwsh -File scripts/Initialize-SDLC.ps1` with that project's mode, org alias, base/promotion templates, Jira URL, and project key.
3. Each developer signs into their own Salesforce sandbox, runs `git fetch` for GCM SSO, and enters their own Jira/Git tokens when VS Code prompts.
4. Commit everything **except** `.env` and `.sdlc/` — the whole team shares the exact same rules, agents, skills, templates, and MCP servers!

---

## 16. Troubleshooting & Common Gotchas

| Issue | Fix |
|-------|-----|
| `node is not recognized` / MCP won't start | Install Node.js 18+ on `PATH`, then restart VS Code completely (not just reload tab). |
| `pwsh is not recognized` | Install PowerShell 7 (`winget install Microsoft.PowerShell`). Windows PowerShell 5.1 does not satisfy `#Requires -Version 7.0`. |
| Jira `401` / `403` / HTML SSO login error | Don't use your SSO password. Cloud = email + Atlassian API Token (`id.atlassian.com`). Server/DC = PAT + `"deploymentType": "datacenter"`, `"authType": "bearer"` in `sdlc.config.json` (leave email blank). |
| GitHub `403 SAML enforcement` on PR | Open GitHub PAT settings → click **`Configure SSO → Authorize`** for your organization. Check the `X-GitHub-SSO` link shown in the error! |
| `git fetch`/`pull`/`push` auth failure | Run `git fetch` once in VS Code Terminal so Git Credential Manager completes browser SSO login. |
| Corporate proxy / self-signed SSL error | Set `NODE_EXTRA_CA_CERTS=C:\path\to\ca.pem` in user env vars (or `.env`) and restart VS Code. |
| Wrong/old token cached by VS Code | Press `Ctrl+Shift+P` → **`MCP: List Servers`** → restart server or clear stored input values. |
| `Working tree has uncommitted changes` | Commit, stash, or revert unrelated edits before pulling or creating a feature branch. |
| `gitUser` resolves unexpectedly | Set `GIT_COMMIT_NAME` in `.env`/OS env or run `git config --global user.name "YourName"`. |
| Promotion branch doesn't exist yet on PR | Handled automatically when `git.autoCreatePromotionBranch: true` (creates from `baseBranch` and pushes). Set `false` if your org requires manual creation. |
| `sf code-analyzer` missing or warns | Optional plugin — install via `sf plugins install @salesforce/plugin-code-analyzer`. |
| `Refusing to send request to "<host>": host is not on the allow-list` | Your Jira/Git host is self-hosted. Add it to `SDLC_ALLOWED_HOSTS` in your git-ignored `.env` (comma-separated, e.g. `jira.company.com,github.company.com`) and restart the MCP servers. See [§7](#self-hosted-jira--git-allow-list-your-hosts). |
| `GATE BLOCK (...)`: approval missing / state file not found / branch mismatch | A git write tool ran before the developer approvals were recorded. Run `/sdlc-start` so the orchestrator creates `.sdlc/state/current-story.json`, approve the gate in chat, and check that you are on the branch `git_create_feature_branch` created for this story (it records it as `featureBranch`). Don't bypass with `SDLC_ENFORCE_GATES=false` in shared setups. |
| `Jira project "X" is not allowed` / `Field(s) not allowed to be updated` | The story's project isn't in `jira.allowedProjectKeys` (default: `jira.projectKey`), or you asked `jira_update_issue` to change a field outside `jira.updatableFields`. Update the config deliberately (it is CODEOWNERS-protected). |
| `Refusing glob/pathspec pattern` / `Refusing to stage blocked secret/sensitive file` | `git_stage_and_commit` only accepts explicit repo-relative file paths and never stages secret-looking files. List the exact files; if a file is a false positive, rename it or add a reviewed exception in your own fork of `safety.js`. |
| `git status` / `git commit` shows every file modified on Windows | Line-ending noise. `.gitattributes` (`* text=auto eol=lf`) fixes it for new checkouts; for an existing clone run `git add --renormalize .` once. |
| Jira Acceptance Criteria field not found | Add your org's exact custom field ID (e.g., `"customfield_12345"`) to `jira.acceptanceCriteriaFields` in `sdlc.config.json`. |
| Brownfield sandbox differs from Git | Run `sf project retrieve preview --target-org <alias>` before planning edits (especially Flows, Layouts, FlexiPages, Permission Sets). |
| Local verification note on first rollout | After cloning/setup on a developer machine, run `pwsh -File scripts/Test-SDLCSetup.ps1`, `python scripts/validate_config.py`, `jira_whoami`, `git_whoami`, and pilot one non-production story end-to-end. |

---

## Inactive-user deactivation

[`InactiveUserDeactivationBatch`](./force-app/main/default/classes/InactiveUserDeactivationBatch.cls)
checks active internal users whose last login was more than 90 days ago. For users who have
never logged in, it uses account creation instead. It skips the runner, privileged profiles,
owners of open Cases or any Opportunities (including closed ones), and users with any
Enterprise Territory Management assignment, including planning assignments, when enabled.

1. Before running, assign **Inactive User Deactivation Exemption** directly to all
   administrators, integration and service accounts, and emergency access users. The set
   grants no access; it marks protected accounts, including users whose admin privileges are
   granted outside their profile.
2. In a sandbox, as an administrator with **Modify All Data** on their profile, run
   `Database.executeBatch(new InactiveUserDeactivationBatch());` using Execute Anonymous.
   Confirm that Apex Jobs reports no errors. In **Files > Owned by Me**, look for
   **Inactive user deactivation preview - \<job ID\>**. Each scope with eligible users writes
   a separate private CSV to the runner's personal Files; no file is created for an empty
   scope. Keep the reports private and delete them when no longer required.
   If Territory Management is enabled, verify that a user assigned only to a planning territory
   is absent from the preview.
3. Only after reviewing the candidates, explicitly opt in to updates with
   `Database.executeBatch(new InactiveUserDeactivationBatch(true));`. The job reevaluates
   eligibility. An update failure rolls back that scope and is reported in Apex Jobs.
   Nothing is scheduled automatically.

---

## 17. Related Documentation Index

- [`SETUP-GUIDE-EASY.txt`](./SETUP-GUIDE-EASY.txt) — Plain-English onboarding guide (Before/After tree, SSO steps, ASCII flowchart, troubleshooting)
- [`docs/SETUP-GUIDE.md`](./docs/SETUP-GUIDE.md) — Detailed technical setup & credential options
- [`docs/CONFIGURATION.md`](./docs/CONFIGURATION.md) — `sdlc.config.json` & dynamic branch template reference
- [`docs/WORKFLOW-GUIDE.md`](./docs/WORKFLOW-GUIDE.md) — Step-by-step developer playbook
- [`docs/SECURITY-AND-CREDENTIALS.md`](./docs/SECURITY-AND-CREDENTIALS.md) — SSO, secret hygiene & security guardrails
- [`docs/SKILLS-CATALOG.md`](./docs/SKILLS-CATALOG.md) — Grouped catalog of all 54 original Salesforce skills
- [`docs/SF-SKILLS-COVERAGE-MAP.md`](./docs/SF-SKILLS-COVERAGE-MAP.md) — Full 275-entry mapping against `forcedotcom/sf-skills`
- [`config/presets/providers-guide.md`](./config/presets/providers-guide.md) — Copy-paste `.env` snippets for every Jira & Git host

> [!NOTE]
> All MCP servers, agents, instructions, prompts, scripts, templates, and all 54 skills in this repository are original and designed specifically for generic VS Code + GitHub Copilot Salesforce Agentic SDLC workflows.


# Salesforce DX Project: Next Steps

Now that you’ve created a Salesforce DX project, what’s next? Here are some documentation resources to get you started.

## How Do You Plan to Deploy Your Changes?

Do you want to deploy a set of changes, or create a self-contained application? Choose a [development model](https://developer.salesforce.com/tools/vscode/en/user-guide/development-models).

## Configure Your Salesforce DX Project

The `sfdx-project.json` file contains useful configuration information for your project. See [Salesforce DX Project Configuration](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_ws_config.htm) in the _Salesforce DX Developer Guide_ for details about this file.

## Read All About It

- [Salesforce Extensions Documentation](https://developer.salesforce.com/tools/vscode/)
- [Salesforce CLI Setup Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_intro.htm)
- [Salesforce DX Developer Guide](https://developer.salesforce.com/docs/atlas.en-us.sfdx_dev.meta/sfdx_dev/sfdx_dev_intro.htm)
- [Salesforce CLI Command Reference](https://developer.salesforce.com/docs/atlas.en-us.sfdx_cli_reference.meta/sfdx_cli_reference/cli_reference.htm)
