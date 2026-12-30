# Salesforce Agentic SDLC — Complete Setup Guide (A to Z)

This is the **one guide** you need to install, configure, run and look after the Salesforce Agentic SDLC kit. It is written in plain English. Wherever a technical word is needed, it is explained in the [glossary](#glossary-words-used-in-this-guide).

| If you are… | Read these parts |
|-------------|------------------|
| **The person setting the kit up for a project** (tech lead, DevOps, architect) | Part A, Part B, Part D, Part E, Part I |
| **A developer joining the project** | Part A, Part C, Part F, Part H |
| **A security or platform reviewer** | Part A, Part D, Part G |

---

## Contents

- [Glossary (words used in this guide)](#glossary-words-used-in-this-guide)
- **Part A — Understand the kit**
  - [A1. What the kit does](#a1-what-the-kit-does)
  - [A2. How the delivery pipeline works](#a2-how-the-delivery-pipeline-works)
  - [A3. What is shared and what is personal](#a3-what-is-shared-and-what-is-personal)
- **Part B — One-time project setup (tech lead)**
  - [B1. Install the prerequisites](#b1-install-the-prerequisites)
  - [B2. Add the kit to your Salesforce repository](#b2-add-the-kit-to-your-salesforce-repository)
  - [B3. Create the project settings file](#b3-create-the-project-settings-file)
  - [B4. Create the pipeline branches and protect them](#b4-create-the-pipeline-branches-and-protect-them)
  - [B5. Set up CI and code owners](#b5-set-up-ci-and-code-owners)
  - [B6. Commit the kit](#b6-commit-the-kit)
- **Part C — Per-developer setup (everyone)**
  - [C1. Sign in to Git](#c1-sign-in-to-git)
  - [C2. Create your personal Jira and Git tokens](#c2-create-your-personal-jira-and-git-tokens)
  - [C3. Give your tokens to VS Code](#c3-give-your-tokens-to-vs-code)
  - [C4. Company-hosted Jira or Git: allow your hosts](#c4-company-hosted-jira-or-git-allow-your-hosts)
  - [C5. Corporate proxy and company certificates](#c5-corporate-proxy-and-company-certificates)
  - [C6. Sign in to your Salesforce orgs](#c6-sign-in-to-your-salesforce-orgs)
  - [C7. Run the health check](#c7-run-the-health-check)
- **Part D — Configuration reference (every setting)**
  - [D1. How the settings file works](#d1-how-the-settings-file-works)
  - [D2. `project`](#d2-project)
  - [D3. `pipeline`](#d3-pipeline)
  - [D4. `salesforce`](#d4-salesforce)
  - [D5. `git`](#d5-git)
  - [D6. `jira`](#d6-jira)
  - [D7. `workflow`](#d7-workflow)
  - [D8. Environment variables](#d8-environment-variables)
  - [D9. Older (legacy) settings](#d9-older-legacy-settings)
- **Part E — Pipeline recipes (add, delete and change environments)**
  - [E1. Before you change the pipeline](#e1-before-you-change-the-pipeline)
  - [E2. Add a Salesforce environment](#e2-add-a-salesforce-environment)
  - [E3. Delete a Salesforce environment](#e3-delete-a-salesforce-environment)
  - [E4. Choose where cherry-picks come from](#e4-choose-where-cherry-picks-come-from)
  - [E5. Choose the Apex test level for each environment](#e5-choose-the-apex-test-level-for-each-environment)
  - [E6. Turn "deploy before commit" on or off](#e6-turn-deploy-before-commit-on-or-off)
  - [E7. Change branch names and naming patterns](#e7-change-branch-names-and-naming-patterns)
  - [E8. Ready-made pipeline examples](#e8-ready-made-pipeline-examples)
- **Part F — Daily use**
  - [F1. Run a Jira story](#f1-run-a-jira-story)
  - [F2. Release to a later environment](#f2-release-to-a-later-environment)
  - [F3. Where the kit saves things](#f3-where-the-kit-saves-things)
- **Part G — Security and governance**
  - [G1. Built-in guardrails](#g1-built-in-guardrails)
  - [G2. What is enforced by code and what is guidance](#g2-what-is-enforced-by-code-and-what-is-guidance)
  - [G3. If a secret leaks](#g3-if-a-secret-leaks)
- [**Part H — Troubleshooting**](#part-h--troubleshooting)
- [**Part I — Go-live checklist**](#part-i--go-live-checklist)

---

## Glossary (words used in this guide)

| Word | Plain meaning |
|------|---------------|
| **Repository (repo)** | The project folder that Git tracks, shared by the team through a Git host such as GitHub. |
| **Branch** | A separate line of work inside the repo. `main` and `qa` are branches. |
| **Feature branch** | Your own branch for one Jira story, for example `feature/CRM-123-add-account-rating`. |
| **Pull Request (PR)** | A request to copy the changes from one branch into another. A person reviews and merges it. |
| **Cherry-pick** | Copying one chosen commit from one branch to another, without copying everything else. |
| **Release branch** | A short-lived branch that collects only the commits you approved for the next environment. |
| **Org** | A Salesforce environment (production, sandbox or scratch org). |
| **Alias** | A short nickname for an org on your computer, for example `demo_sf_dev`. You create it when you log in with the Salesforce CLI. |
| **Stage / environment** | One step of your delivery pipeline. Each stage has a Git branch and, optionally, a Salesforce org. |
| **Token / PAT** | A personal password-like key that lets tools call Jira or Git on your behalf. Never share it. |
| **MCP server** | A small helper program that lets Copilot talk to Jira and Git. This kit has two: `jira-mcp` and `git-mcp`. |
| **Gate** | A checkpoint where the agent stops and waits for you to say "yes". |
| **Agent** | A Copilot assistant with a specific role, for example `sf-sdlc-orchestrator`. |
| **Skill** | A set of written instructions the agent loads for a topic, for example Apex security. |

---

# Part A — Understand the kit

## A1. What the kit does

The kit turns GitHub Copilot in VS Code into a careful Salesforce team member. You give it a Jira story number. It then:

1. Reads the story and asks you about anything unclear.
2. Creates a feature branch for the story.
3. Looks for existing Salesforce code and settings it can reuse, then proposes a plan.
4. After you approve the plan, writes the code and tests.
5. Checks the work (tests, security, deployment checks) and shows you a summary.
6. After you approve, and after you confirm the commit, opens a Pull Request.

It **stops and waits for you** at four points (the gates): open questions, branch pull, plan and changes. It never merges a Pull Request.

The kit has three layers:

| Layer | What it is | Where it lives |
|-------|------------|----------------|
| **Rules** | The constitution, global instructions, file-type rules | [`AGENTS.md`](../AGENTS.md), [`.github/copilot-instructions.md`](../.github/copilot-instructions.md), [`.github/instructions/`](../.github/instructions/) |
| **Brains** | 6 agents, 11 slash commands, 54 Salesforce skills, 5 output templates | [`.github/agents/`](../.github/agents/), [`.github/prompts/`](../.github/prompts/), [`.github/skills/`](../.github/skills/), [`templates/`](../templates/) |
| **Hands** | Two MCP servers (Jira with 10 tools, Git with 15 tools) and 5 scripts | [`mcp-servers/`](../mcp-servers/), [`scripts/`](../scripts/) |

Everything is driven by one settings file: [`sdlc.config.json`](../sdlc.config.json).

There is **no Docker** and **no `npm install`**. The MCP servers use only what comes with Node.js.

## A2. How the delivery pipeline works

A **pipeline** is the path a change takes from your computer to the final environment. You describe it in the `pipeline` section of `sdlc.config.json` as an ordered list of **stages**.

The kit ships with this two-stage pipeline:

```mermaid
flowchart LR
    M[(main)] -- "1. cut feature branch" --> F[feature/CRM-123-add-account-rating]
    F -- "2. PR" --> Q[(qa<br/>no Salesforce org)]
    M -- "3. cut release branch" --> R[release/qa-main-2025-06-01-0905]
    Q -. "4. cherry-pick approved commits" .-> R
    R -- "5. deploy to demo_sf_dev, then PR" --> M2[(main<br/>org: demo_sf_dev)]
```

In words:

1. Every feature branch starts from `main` (`pipeline.baseBranch`).
2. Feature branches open Pull Requests into `qa` (`pipeline.featureTarget`). `qa` has no Salesforce org, so nothing is deployed.
3. When you want to release, `/sdlc-release` creates a release branch from `main`.
4. It copies only the commits you approve from `qa` into that release branch (cherry-pick).
5. Because `main` has an org (`demo_sf_dev`), the change must deploy successfully there before it can be committed or pushed. Then a Pull Request into `main` is opened. You review and merge it.

You can add more stages (for example UAT), remove stages, give a stage an org, or change where cherry-picks come from. See [Part E](#part-e--pipeline-recipes-add-delete-and-change-environments).

## A3. What is shared and what is personal

| Shared with the team (committed to Git) | Personal to each developer (never committed) |
|-----------------------------------------|----------------------------------------------|
| `sdlc.config.json` (all non-secret settings) | Jira token, Git token, Jira email |
| Agents, skills, prompts, instructions, templates | Salesforce CLI logins (stored by the `sf` CLI) |
| MCP servers and scripts | `.env` file (optional, git-ignored) |
| `.vscode/mcp.json` (asks each person for their tokens) | `.sdlc/` folder (state, reports, audit log) |

Everyone uses **their own** identity for Jira, Git and Salesforce. There are no shared team tokens.

---

# Part B — One-time project setup (tech lead)

Do this **once per project**. Developers then follow Part C.

## B1. Install the prerequisites

Every developer needs these on their computer. Each one must be on the `PATH` (you can type its name in a terminal and it runs).

| Software | Version | Needed? | Why | Windows install command |
|----------|---------|---------|-----|-------------------------|
| VS Code | Latest | Yes | The editor | `winget install Microsoft.VisualStudioCode` |
| GitHub Copilot + Copilot Chat extensions | Latest | Yes | The AI agent | Install from the VS Code Extensions view |
| Node.js | 20 or newer (24+ if you need a proxy, see [C5](#c5-corporate-proxy-and-company-certificates)) | Yes | Runs the two MCP servers and the tests | `winget install OpenJS.NodeJS.LTS` |
| Git | 2.30 or newer | Yes | Version control | `winget install Git.Git` |
| Salesforce CLI (`sf`) | v2 | Yes | Log in to orgs, deploy, run tests | `npm install --global @salesforce/cli` |
| PowerShell 7 (`pwsh`) | 7.0 or newer | Yes | Runs the scripts in `scripts/` | `winget install Microsoft.PowerShell` |
| Python | 3.11 or newer | Optional | Runs the config and secret checker | `winget install Python.Python.3.12` |
| Salesforce Code Analyzer plugin | Latest | Recommended | Static code scanning | `sf plugins install @salesforce/plugin-code-analyzer` |

> **Note:** Windows PowerShell 5.1 (`powershell`) is **not** enough. The scripts need PowerShell 7 (`pwsh`). In the VS Code terminal, choose the **PowerShell** profile that runs `pwsh`, or start commands with `pwsh -File`.

When you open the project, VS Code offers the recommended extensions listed in [`.vscode/extensions.json`](../.vscode/extensions.json). Accept them.

## B2. Add the kit to your Salesforce repository

You can use the kit in two ways:

- **Inside your existing Salesforce DX repository (recommended).** Copy the kit files into the root of your repository.
- **As a standalone folder.** Open this folder in VS Code directly.

To add the kit to an existing repository, copy these items into the repository root:

| Copy | What it is |
|------|------------|
| `.github/agents/`, `.github/instructions/`, `.github/prompts/`, `.github/skills/`, `.github/copilot-instructions.md` | Agents, rules, slash commands, skills |
| `.github/CODEOWNERS`, `.github/workflows/ci.yml` | Review ownership and CI. **Merge** with yours if you already have them. |
| `.vscode/mcp.json`, `.vscode/mcp.env-mode.example.json`, `.vscode/settings.json`, `.vscode/extensions.json` | VS Code wiring. **Merge** `settings.json` and `extensions.json` if you already have them. |
| `AGENTS.md` | The project constitution |
| `mcp-servers/`, `scripts/`, `templates/`, `tests/`, `config/presets/`, `docs/` | Servers, scripts, templates, tests, presets, documentation |
| `sdlc.config.json`, `sdlc.config.schema.json`, `.env.example`, `README.md` | Settings, settings rules, credentials template, overview |
| `.gitattributes` | Keeps line endings consistent (LF) |

Then copy the rules from the kit's [`.gitignore`](../.gitignore) into your own `.gitignore`. These rules stop secrets (`.env`, keys, Salesforce auth files) and the local `.sdlc/` folder from being committed.

> **Warning about `.gitattributes`:** if your repository already uses Windows (CRLF) line endings, adding `* text=auto eol=lf` makes Git want to rewrite those files once. Run `git add --renormalize .` in a separate, reviewed commit, or leave out `.gitattributes`.

The kit never touches your Salesforce metadata (`force-app/`), `sfdx-project.json` or `manifest/`.

## B3. Create the project settings file

You have two options.

### Option 1 — Use the setup wizard (easiest)

In the VS Code terminal:

```powershell
pwsh -File scripts/Initialize-SDLC.ps1
```

It asks four questions:

1. **Brownfield or greenfield?** Choose *brownfield* if your Salesforce org already exists with code. Choose *greenfield* for a brand-new build.
2. **Project name.**
3. **Base branch.** The branch feature branches start from (usually `main`).
4. **Feature PR target.** The branch feature Pull Requests go into (for example `qa`).

It then builds a pipeline. Feature branches start from the base branch and open PRs into the target branch. If the base branch and the target branch are different, it adds a release stage for the base branch, filled by cherry-picks from the target branch.

You can also pass everything on the command line (useful for automation):

```powershell
pwsh -File scripts/Initialize-SDLC.ps1 `
  -Mode brownfield `
  -ProjectName "Acme CRM" `
  -ApiVersion "67.0" `
  -BaseBranch main `
  -TargetPrBranch qa `
  -TargetOrgAlias "" `
  -ReleaseOrgAlias demo_sf_dev `
  -ReleaseTestLevel RunSpecifiedTests `
  -JiraDeploymentType cloud `
  -JiraBaseUrl "https://acme.atlassian.net" `
  -JiraProjectKey CRM
```

| Parameter | Meaning | Default |
|-----------|---------|---------|
| `-Mode` | `brownfield` or `greenfield`; picks the matching preset in [`config/presets/`](../config/presets/) | asked |
| `-ProjectName` | Project name | asked |
| `-ApiVersion` | Salesforce API version | `67.0` |
| `-BaseBranch` | Branch feature branches start from | asked (`main`) |
| `-TargetPrBranch` | Branch feature PRs go into (the first stage) | asked (`qa`) |
| `-TargetOrgAlias` | Org of that first stage (leave empty for "no org") | empty |
| `-TargetTestLevel` | Apex test level for that first stage's org (needs `-TargetOrgAlias`) | `salesforce.testLevel` |
| `-ReleaseOrgAlias` | Org of the release stage (the base branch) | empty |
| `-ReleaseTestLevel` | Apex test level for the release org (needs `-ReleaseOrgAlias`) | `salesforce.testLevel` |
| `-FeatureBranchTemplate` | Feature branch naming pattern | preset value (`{branchType}/{jiraId}-{slug}`) |
| `-ReleaseBranchTemplate` | Release branch naming pattern | `release/{source}-{target}-{dateIso}-{time}` |
| `-GitProvider` | `auto`, `github`, `gitlab`, `bitbucket`, `bitbucket-server`, `azure-devops`, `generic` | `auto` |
| `-JiraDeploymentType` | `cloud`, `server` or `datacenter` | `cloud` |
| `-JiraAuthType` | `auto`, `basic` or `bearer` | `auto` |
| `-JiraBaseUrl` | Your Jira address | empty |
| `-JiraProjectKey` | Your Jira project key, for example `CRM` | empty |
| `-CreateEnvFile` | Also creates a personal `.env` from `.env.example` | off |
| `-Force` | Overwrites `sdlc.config.json` **without** making a backup | off (a backup `sdlc.config.json.bak` is made) |

The wizard also creates the local `.sdlc/` folders.

The two presets differ only in mode, default test level and coverage target:

| Setting | Brownfield preset | Greenfield preset |
|---------|-------------------|-------------------|
| `project.mode` | `brownfield` (reuse first, smallest safe change) | `greenfield` (clean new architecture) |
| `salesforce.testLevel` | `RunSpecifiedTests` | `RunLocalTests` |
| `salesforce.minimumCodeCoverage` | `85` | `90` |

Both presets use the same branch naming: `{branchType}/{jiraId}-{slug}` for feature branches and `release/{source}-{target}-{dateIso}-{time}` for release branches. The presets are only starting templates; the agent reads only `sdlc.config.json`. See [Which configuration files to change](#which-configuration-files-to-change).

### Option 2 — Edit the file by hand

Open [`sdlc.config.json`](../sdlc.config.json) in VS Code. The editor checks every field against [`sdlc.config.schema.json`](../sdlc.config.schema.json): hover over a field to see help, and mistakes are underlined. [Part D](#part-d--configuration-reference-every-setting) explains every field.

After any change, check the file:

```powershell
python scripts/validate_config.py
```

The minimum things to fill in for a new project:

- `project.name` and `project.mode`
- `pipeline.stages`: your branches and the org alias of each stage that has an org
- `jira.baseUrl` and `jira.projectKey`
- `jira.acceptanceCriteriaFields`, if your team stores Acceptance Criteria in a custom field

## B4. Create the pipeline branches and protect them

Every stage branch in `pipeline.stages` must exist on the Git host **before** the first Pull Request targets it. For the default pipeline, create `qa` from `main` once:

```powershell
git fetch origin
git push origin origin/main:refs/heads/qa
```

Then, on your Git host, turn on branch protection for **every stage branch** (for example `qa` and `main`):

- Require a Pull Request before merging (no direct pushes).
- Require at least one approval.
- Require review from code owners.
- Require the CI check to pass.
- Block force-pushes and deletion.

The kit already refuses to commit or push directly to stage branches. Branch protection on the Git host is the real final control, so always turn it on.

## B5. Set up CI and code owners

- **CI:** [`.github/workflows/ci.yml`](../.github/workflows/ci.yml) checks the MCP server code, runs the unit tests and validates the settings and secrets. It runs on every Pull Request and on pushes to the branches listed under `on.push.branches`. **Keep that list equal to your stage branches** (the default is `main` and `qa`). If you use another CI system, run the same three commands there:

  ```bash
  for f in mcp-servers/*/*.js; do node --check "$f"; done
  node --test tests/*.test.js
  python3 scripts/validate_config.py
  ```

- **Code owners:** [`.github/CODEOWNERS`](../.github/CODEOWNERS) makes the settings file, MCP servers, scripts, agents and workflows need review from a trusted owner. Replace the owner in it (`@jnitin2006`) with your platform or security team, then turn on "Require review from Code Owners" in branch protection.

## B6. Commit the kit

Commit the kit on a feature branch and open a Pull Request, like any other change. Commit everything **except** `.env` and `.sdlc/`. The `.gitignore` rules already protect those.

---

# Part C — Per-developer setup (everyone)

Each developer does this **once on their own computer**.

## C1. Sign in to Git

Open the project in VS Code, open a terminal and run:

```powershell
git fetch
```

If your company uses single sign-on (SSO), Git Credential Manager (installed with Git for Windows) opens a browser window. Sign in as normal. Windows remembers the login safely. You can also use SSH keys if your team prefers.

> **Never** put a token inside a remote URL (for example `https://token@github.com/...`).

## C2. Create your personal Jira and Git tokens

> **Never** type your company SSO password (Okta, Microsoft Entra, Ping, ADFS) into VS Code or a `.env` file. Use the personal tokens below.

### Jira token

| Your Jira | What to create | Settings in `sdlc.config.json` |
|-----------|----------------|--------------------------------|
| **Jira Cloud** (address ends in `.atlassian.net`) | Sign in through the browser, then create an API token at <https://id.atlassian.com/manage-profile/security/api-tokens>. You also need your Jira email. | `"deploymentType": "cloud"`, `"authType": "auto"` (uses email + token) |
| **Jira Server / Data Center** (company address) | In Jira: profile picture → **Profile** → **Personal Access Tokens** → **Create token**. No email needed. | `"deploymentType": "datacenter"` (or `"server"`), `"authType": "bearer"` |
| **OAuth bearer token** from your company | Use the token your IT team provides; refresh it when it expires | `"authType": "bearer"` |
| **IT blocks all Jira tokens** | Ask IT to approve an OAuth 2.0 app or scoped tokens. Do not work around company policy. | — |

### Git token (only needed so the agent can open Pull Requests)

| Git host | Where to create it | Permissions |
|----------|-------------------|-------------|
| **GitHub / GitHub Enterprise** | Settings → Developer settings → Personal access tokens. Prefer a **fine-grained** token limited to this repository. | Contents: read/write, Pull requests: read/write |
| GitHub with **SAML SSO** | After creating the token, click **Configure SSO → Authorize** next to your organization. Without this, GitHub answers `403 SAML enforcement`. | — |
| **GitLab** (cloud or self-hosted) | User Settings → Access Tokens | `api` |
| **Bitbucket Cloud** | Personal settings → App passwords. Also set `GIT_USERNAME`. | Pull requests: write |
| **Bitbucket Server / Data Center** | Manage account → HTTP access tokens | Repository write |
| **Azure DevOps** | User settings → Personal access tokens | Code: read & write |
| **No token allowed** | Leave the Git token empty. Pull, branch, commit and push still work through your Git login. When asked to open a Pull Request, the agent gives you the title and description to paste into the Git website. | — |

## C3. Give your tokens to VS Code

Pick **one** option.

### Option A — VS Code asks you (recommended)

This is already set up in [`.vscode/mcp.json`](../.vscode/mcp.json).

1. Open **Copilot Chat** and switch to **Agent** mode.
2. The first time the `jira` and `git` servers start, VS Code asks for:
   - **Jira Base URL** (for example `https://yourcompany.atlassian.net`)
   - **Jira Email** (leave empty for Jira Server/Data Center bearer tokens)
   - **Jira API Token** (hidden as you type)
   - **Git Token** (hidden as you type)
3. VS Code stores the answers in your computer's secure credential store (Windows Credential Manager, macOS Keychain or Linux Secret Service). They never go into a project file.

To change a stored value later: **Ctrl+Shift+P** → **MCP: List Servers** → choose the server → restart it, or clear the stored input.

### Option B — A private `.env` file

1. Copy [`.env.example`](../.env.example) to a new file named `.env` in the project root. `.env` is git-ignored.
2. Fill in your values. Copy the snippet for your Jira and Git hosts from [Provider snippets](#provider-snippets) below.
3. Copy [`.vscode/mcp.env-mode.example.json`](../.vscode/mcp.env-mode.example.json) over `.vscode/mcp.json`. This stops VS Code from asking for tokens. Do not commit that change to `.vscode/mcp.json`. It is a personal choice.

### Option C — Windows user environment variables

Set `JIRA_BASE_URL`, `JIRA_EMAIL`, `JIRA_API_TOKEN` and `GIT_TOKEN` (plus any optional ones from [D8](#d8-environment-variables)) as user environment variables. Use `.vscode/mcp.env-mode.example.json` as in Option B. Restart VS Code afterwards.

### Which value wins?

1. Values VS Code passes in (Option A) or OS environment variables (Option C)
2. Values in `.env` (only used when the same variable is not already set)
3. Values in `sdlc.config.json`

The servers read `sdlc.config.json` and `.env` **once, when they start**. After changing either one, restart the servers (**MCP: List Servers** → restart) or restart VS Code.

### Provider snippets

Copy the block that matches your hosts into `.env`. With Option A you only need the non-secret lines (for example `SDLC_ALLOWED_HOSTS`).

**Jira Cloud**
```env
JIRA_DEPLOYMENT_TYPE=cloud
JIRA_BASE_URL=https://your-org.atlassian.net
JIRA_AUTH_TYPE=basic
JIRA_EMAIL=you@company.com
JIRA_API_TOKEN=<your Atlassian API token>
```

**Jira Server / Data Center**
```env
JIRA_DEPLOYMENT_TYPE=datacenter
JIRA_BASE_URL=https://jira.company.internal
JIRA_AUTH_TYPE=bearer
JIRA_API_TOKEN=<your personal access token>
SDLC_ALLOWED_HOSTS=jira.company.internal
```

**GitHub / GitHub Enterprise Server**
```env
GIT_PROVIDER=github
GIT_TOKEN=<your token>
# GitHub Enterprise Server only (usually worked out from the remote URL):
# GIT_API_URL=https://github.company.internal/api/v3
# SDLC_ALLOWED_HOSTS=github.company.internal
```

**GitLab / self-hosted GitLab**
```env
GIT_PROVIDER=gitlab
GIT_TOKEN=<your token with api scope>
# Self-hosted only:
# GIT_API_URL=https://gitlab.company.internal/api/v4
# SDLC_ALLOWED_HOSTS=gitlab.company.internal
```

**Bitbucket Cloud**
```env
GIT_PROVIDER=bitbucket
GIT_USERNAME=<your Bitbucket username>
GIT_TOKEN=<your app password>
```

**Bitbucket Server / Data Center**
```env
GIT_PROVIDER=bitbucket-server
GIT_TOKEN=<your HTTP access token>
# GIT_API_URL=https://bitbucket.company.internal/rest/api/1.0
SDLC_ALLOWED_HOSTS=bitbucket.company.internal
```

**Azure DevOps**
```env
GIT_PROVIDER=azure-devops
GIT_TOKEN=<your PAT with Code read & write>
# Only if the remote URL uses a custom alias:
# AZURE_DEVOPS_ORG=your-org
# AZURE_DEVOPS_PROJECT=your-project
# Azure DevOps Server (on-premises) only:
# SDLC_ALLOWED_HOSTS=tfs.company.internal
```

**Any other Git host (no Pull Request API)**
```env
GIT_PROVIDER=generic
```

## C4. Company-hosted Jira or Git: allow your hosts

For safety, the MCP servers only send your tokens to a fixed list of well-known hosts:

`api.github.com`, `github.com`, `gitlab.com`, `api.bitbucket.org`, `bitbucket.org`, `dev.azure.com`, `*.visualstudio.com`, `*.atlassian.net`

If your Jira or Git is company-hosted (Jira Server/Data Center, GitHub Enterprise Server, self-hosted GitLab, Bitbucket Server, Azure DevOps Server, or any custom `GIT_API_URL`), add your hosts to your **personal** `.env` file:

```env
SDLC_ALLOWED_HOSTS=jira.company.com,github.company.com,*.corp.example
```

- Separate hosts with commas. `*.` wildcards are allowed.
- This works with every credential option, including Option A, because the servers always read `<project root>/.env`.
- It is deliberately **not** a setting in `sdlc.config.json`. That file is shared, so a malicious Pull Request could otherwise send everyone's tokens to another server.
- Without it you will see: `Refusing to send request to "<host>": host is not on the allow-list`.

## C5. Corporate proxy and company certificates

These settings are read by Node.js **when it starts**, so they must be **Windows user environment variables**, not lines in `.env`. Restart VS Code after setting them.

| Need | Set these user environment variables |
|------|--------------------------------------|
| Your company inspects HTTPS traffic or uses its own root certificate | `NODE_EXTRA_CA_CERTS=C:\path\to\company-root-ca.pem` |
| You must go through a proxy server | `NODE_USE_ENV_PROXY=1`, `HTTPS_PROXY=http://proxy.company.com:8080`, and optionally `NO_PROXY=localhost,127.0.0.1`. Needs Node.js 24 or newer. |

To set one in PowerShell for your user account:

```powershell
[Environment]::SetEnvironmentVariable('NODE_EXTRA_CA_CERTS', 'C:\certs\company-root-ca.pem', 'User')
```

> **Never** set `NODE_TLS_REJECT_UNAUTHORIZED=0`. It switches off certificate checking and exposes your tokens.

## C6. Sign in to your Salesforce orgs

Log in once to **every org named in `pipeline.stages`** that you will deploy to, using **exactly** the alias written in the settings file:

```powershell
# Sandbox (use your My Domain URL if your company requires it)
sf org login web --alias demo_sf_dev --instance-url https://test.salesforce.com

# Check
sf org list
```

- The Salesforce CLI stores the login securely on your computer. Never share it, and never commit `.sf/`, `.sfdx/`, `authurl.txt` or `sfdx-auth*.json`.
- **Never** log in to production with an alias that a stage uses. Keep production aliases (for example `prod`) in `salesforce.protectedOrgAliases`; the kit refuses to deploy to or verify against them.
- Do not run `sf org display --verbose` where others can see the output. It shows secrets.

## C7. Run the health check

In the VS Code terminal:

```powershell
pwsh -File scripts/Test-SDLCSetup.ps1
python scripts/validate_config.py
node --test tests/*.test.js
```

| Command | What it checks | Good result |
|---------|----------------|-------------|
| `Test-SDLCSetup.ps1` | Node, Git, `sf`, `pwsh` and Python are installed; `sdlc.config.json` reads correctly; `.vscode/mcp.json` exists; skills, agents and prompts are present; both MCP servers start and list their tools; `.env` is not tracked by Git | `[PASS]` on every line (Python may be missing) |
| `validate_config.py` | Every JSON file, the settings rules (including the pipeline), every skill's header, and a scan for leaked secrets | `PASS: All configs, ...` |
| `node --test` | The kit's own safety tests | `fail 0` |

Then check your logins inside Copilot Chat (Agent mode, agent **`sf-sdlc-orchestrator`**):

- *"Run `jira_whoami` and `jira_get_config`."* — shows your Jira user and settings.
- *"Run `git_whoami` and `git_get_config`."* — shows your Git identity, detected host and the pipeline.

Neither command ever shows your token. You are ready to run your first story: type `/sdlc-start`.

---

# Part D — Configuration reference (every setting)

## D1. How the settings file works

- [`sdlc.config.json`](../sdlc.config.json) is the **single source of truth** for all non-secret settings. It is read by both MCP servers, all scripts, the checker and the agents.
- [`sdlc.config.schema.json`](../sdlc.config.schema.json) describes every allowed field. VS Code uses it for hover help and error underlines.
- `python scripts/validate_config.py` checks the file, including the pipeline rules in [D3](#d3-pipeline). The Git MCP server runs the same pipeline checks when it starts.
- Secrets never go in this file. Tokens and emails live in VS Code secure storage, `.env` or environment variables ([Part C](#part-c--per-developer-setup-everyone)).
- The file is listed in `.github/CODEOWNERS`. Changes need review by an owner, because the file controls the guardrails.
- **Restart the MCP servers** after editing it.

### Which configuration files to change

The kit ships three configuration files, but **only one of them controls what the agent does**:

| File | Role | Real impact at run time? | Who changes it, and when |
|------|------|--------------------------|--------------------------|
| [`sdlc.config.json`](../sdlc.config.json) | The **live** settings for this project | **Yes.** It is the only file read by the agents, both MCP servers, the scripts and the checker. | **Change this one.** The tech lead edits it (through a reviewed PR) to add or remove stages, orgs, test levels, naming and Jira settings. |
| [`config/presets/brownfield.sdlc.config.json`](../config/presets/brownfield.sdlc.config.json) | Starting **template** for an existing org | **No.** Only [`Initialize-SDLC.ps1`](../scripts/Initialize-SDLC.ps1) reads it, and only when it is run with `-Mode brownfield`. | **Normally leave it alone.** Change it only to alter the company-wide defaults that every *new* setup starts from. |
| [`config/presets/greenfield.sdlc.config.json`](../config/presets/greenfield.sdlc.config.json) | Starting **template** for a new org | **No.** Only read by `Initialize-SDLC.ps1 -Mode greenfield`. | Same as the brownfield preset. |

Related files you **do not** edit:

| File | Why not |
|------|---------|
| [`sdlc.config.schema.json`](../sdlc.config.schema.json) | It describes the allowed fields for VS Code help and checks. It only changes when the kit itself gains a new setting. |
| `sdlc.config.json.bak` | A backup the wizard writes before it overwrites `sdlc.config.json`. It is git-ignored and has no effect. Copy values back from it if needed, then delete it. |

**Why three files?** The two presets let any team start correctly with one command. Brownfield and greenfield need different defaults:

| Setting | Brownfield | Greenfield |
|---------|------------|------------|
| `project.mode` | `brownfield` | `greenfield` |
| `salesforce.testLevel` | `RunSpecifiedTests` | `RunLocalTests` |
| `salesforce.minimumCodeCoverage` | `85` | `90` |

The wizard copies one preset, applies your answers (project name, branches, orgs, test levels, naming, Jira) and writes the result to `sdlc.config.json`. After that the presets play no part. It is therefore normal for `sdlc.config.json` to differ from the presets: it holds your project's own orgs, test levels and hand edits.

Both presets use the same branch naming as this repository's `sdlc.config.json`:

- Feature branches: `{branchType}/{jiraId}-{slug}` with the Story → `feature`, Bug → `bugfix`, Task → `chore` mapping, `slugMaxLength` 30.
- Release branches: `release/{source}-{target}-{dateIso}-{time}`.

If you change the naming standard, change it in `sdlc.config.json` **and** in both presets, plus the `-ReleaseBranchTemplate` default in `Initialize-SDLC.ps1`. Otherwise, re-running the wizard brings back the old names.

> **Re-running the wizard replaces `sdlc.config.json`.** It rebuilds the file from a preset, so hand edits such as extra stages, per-stage orgs and test levels are lost. Only the `.bak` copy keeps them, and `-Force` skips that backup. To change an existing project, edit `sdlc.config.json` directly instead.

In the tables below, **Enforced** means program code blocks anything that breaks the setting. **Guidance** means the agents follow it, backed by your reviews and CI.

## D2. `project`

| Key | Type | Default | Enforced? | Meaning |
|-----|------|---------|-----------|---------|
| `name` | text | `"Your Salesforce Project"` | — | Display name |
| `mode` | `brownfield` \| `greenfield` | `brownfield` | Guidance | **brownfield**: existing org; reuse first and keep changes small. **greenfield**: new org; set up clean architecture and naming. |

## D3. `pipeline`

The pipeline says where feature branches start, where their Pull Requests go, which org belongs to each stage, and how changes move to later stages. Everything in this section is **enforced** by the Git MCP server.

### Top-level keys

| Key | Type | Default | Meaning |
|-----|------|---------|---------|
| `baseBranch` | text (required) | — | Branch every feature branch is created from, for example `main`. |
| `featureBranchTemplate` | text | `{branchType}/{jiraId}-{slug}` | Naming pattern for feature branches. See [tokens](#branch-name-tokens). |
| `lowercaseBranchNames` | true/false | `true` if left out (the presets set `false`) | `true` turns generated names into lower case (`CRM` → `crm`). |
| `slugMaxLength` | number 10–120 | `48` | Longest length of the `{slug}` token (the shortened story title). |
| `branchTypeMap` | object | `{ "default": "feature" }` (every issue type → `feature`); presets use Story → `feature`, Bug → `bugfix`, Task → `chore` | Maps the Jira issue type to the `{branchType}` token, for example `{ "Story": "feature", "Bug": "fix" }`. |
| `featureTarget` | stage name or branch | the first stage | The stage that feature-branch PRs go into. It **cannot** be a release stage. |
| `stages` | list (required, at least one) | — | The ordered stages. See below. |

### Stage keys (`pipeline.stages[]`)

| Key | Type | Default | Meaning |
|-----|------|---------|---------|
| `name` | text (required, unique) | — | Short stage name, for example `qa`, `uat`, `main`. |
| `branch` | text (required, unique) | — | The Git branch for this stage. It is automatically **protected** (no direct commits or pushes) and is one of the **only** branches a PR may target. |
| `orgAlias` | text | `""` (no org) | The Salesforce CLI alias of this stage's org. Empty means the stage has no org: verification only runs static checks and the deploy step is reported as SKIPPED. It must **not** be one of `salesforce.protectedOrgAliases`. |
| `requireDeploy` | true/false | `true` when `orgAlias` is set | When true, a change headed for this stage must **deploy successfully to `orgAlias`** before it may be committed, pushed or opened as a PR. Needs `orgAlias`. |
| `testLevel` | `NoTestRun` \| `RunSpecifiedTests` \| `RunLocalTests` \| `RunAllTestsInOrg` | `salesforce.testLevel` | The Apex tests run when deploying or dry-running to this stage's org. Needs `orgAlias`. See [E5](#e5-choose-the-apex-test-level-for-each-environment). |
| `promoteVia` | object | `{ "type": "pr" }` | How changes reach this stage. See below. |

### `promoteVia` (how changes reach a stage)

| Key | Type | Default | Meaning |
|-----|------|---------|---------|
| `type` | `pr` \| `release` | `pr` | **pr**: feature branches open PRs straight into this stage. **release**: only release branches may open PRs into this stage. A release branch is created from `createFrom` and filled with approved cherry-picks from `cherryPickFrom`. |
| `createFrom` | branch | this stage's branch | The branch the release branch starts from. |
| `cherryPickFrom` | branch | the previous stage's branch (required for the first stage) | The branch whose waiting commits are offered for cherry-picking. |
| `branchTemplate` | text | `release/{targetBranch}-{date}-{time}` | Release branch naming pattern. It must **start with a fixed folder** such as `release/`. The kit works out which stage a release branch belongs to from its **fixed start**: everything before the first date/time token, with the stage tokens (`{source}`, `{target}`, `{stage}`, `{targetBranch}`, `{sourceBranch}`, `{orgAlias}`) filled in. Every release stage needs a different fixed start, so several stages can share one template such as `release/{source}-{target}-{dateIso}-{time}` (`release/qa-uat-...`, `release/uat-prod-...`), or use their own folders such as `release/uat/` and `release/main/`. |

### Rules the kit checks

The Git MCP server (at start-up) and `validate_config.py` refuse a pipeline when:

- `baseBranch` is missing, or `stages` is empty.
- Two stages have the same `name` or the same `branch`.
- `featureTarget` does not match any stage, or matches a release stage.
- `requireDeploy` or `testLevel` is set on a stage without `orgAlias`.
- `testLevel` is not one of the four allowed values.
- A stage's `orgAlias` is listed in `salesforce.protectedOrgAliases`.
- The first stage is a release stage without `cherryPickFrom`.
- A release `branchTemplate` does not start with a fixed folder, or two release stages end up with overlapping fixed starts (after the stage tokens are filled in).

> The kit does **not** check that a `createFrom` or `cherryPickFrom` branch exists. When you rename or delete a stage, update these by hand ([E3](#e3-delete-a-salesforce-environment)).

### Branch name tokens

**Feature branch tokens** (`featureBranchTemplate`):

| Token | Example (`CRM-5756756`, user Jane Doe) |
|-------|-----------------------------------------|
| `{jiraId}` / `{jiraIdLower}` | `CRM-5756756` / `crm-5756756` |
| `{projectKey}` / `{projectKeyLower}` | `CRM` / `crm` |
| `{issueNumber}` | `5756756` |
| `{issueType}` | `Story` |
| `{branchType}` | `feature` (from `branchTypeMap`) |
| `{slug}` | `add-account-rating` (from the summary, max `slugMaxLength`) |
| `{fixVersion}` / `{release}` | from the Jira fix version |
| `{env}` | an optional environment label passed by the agent |
| `{gitUser}` / `{user}` | `Jane-Doe` |
| `{date}` / `{dateIso}` / `{time}` | `20250601` / `2025-06-01` / `0905` (UTC) |
| `{year}` / `{month}` / `{day}` | `2025` / `06` / `01` |

`{gitUser}` is found in this order: the value passed by the agent, then `GIT_COMMIT_NAME`, then `GIT_USERNAME`, then `git config user.name`, then your Windows user name. Spaces and illegal characters are cleaned up (`Jane Doe` → `Jane-Doe`). Empty optional tokens disappear without leaving `//` or `--`.

**Release branch tokens** (`promoteVia.branchTemplate`):

| Token | Meaning | Example (`uat` stage, cherry-picks from `qa`) |
|-------|---------|------------------------------------------------|
| `{source}` | Name of the stage whose branch is `cherryPickFrom` (or the branch itself if no stage uses it) | `qa` |
| `{sourceBranch}` | The `cherryPickFrom` branch | `bqa` |
| `{target}` / `{stage}` | Name of the stage being released into | `uat` |
| `{targetBranch}` | Branch of the stage being released into | `buat` |
| `{orgAlias}` | Org alias of the stage | `xuat` |
| `{date}` / `{dateIso}` / `{time}` / `{year}` / `{month}` / `{day}` | Release time (UTC) | `20261229` / `2026-12-29` / `1722` |

Examples with the default settings:

| Branch | Name |
|--------|------|
| Feature | `feature/CRM-5756756-add-account-rating` |
| Release into `main` | `release/main-20250601-0905` |

Examples with this repo's `sdlc.config.json` (`branchTypeMap` Story → `feature`, Bug → `bugfix`, Task → `chore`; `slugMaxLength` 30; release template `release/{source}-{target}-{dateIso}-{time}`):

| Branch | Name |
|--------|------|
| Story | `feature/CRM-1234-add-account-rating` |
| Bug | `bugfix/CRM-1250-fix-null-on-save` |
| Task | `chore/CRM-1260-update-perm-set` |
| Release into `main` | `release/qa-main-2026-12-29-1722` |

## D4. `salesforce`

| Key | Type | Default | Enforced? | Meaning |
|-----|------|---------|-----------|---------|
| `apiVersion` | text (required) | `"67.0"` | Guidance | API version for new metadata files. |
| `sourcePaths` | list (required) | `["force-app/main/default"]` | Enforced | Folders that are scanned, verified and deployed. Their content is fingerprinted, so any edit after a deploy needs a new deploy. |
| `protectedOrgAliases` | list | `["prod", "production"]` | Enforced | Org aliases the kit must **never** deploy to or verify against. A stage `orgAlias` in this list is a settings error. |
| `testLevel` | test level | `RunSpecifiedTests` (brownfield) / `RunLocalTests` (greenfield) | Enforced | The default Apex test level for every stage org. A stage's own `testLevel` overrides it. |
| `minimumCodeCoverage` | number 0–100 | `85` / `90` | Guidance | The Apex coverage the agent must reach before you approve changes. The verify script reminds you; the agent reports it. |
| `codeAnalyzer.enabled` | true/false | `true` | Enforced (script) | When true, the verify script runs `sf code-analyzer`, if installed. |
| `codeAnalyzer.failOnSeverity` | number 1–5 | `2` | Guidance | Findings at this severity or worse (1 = Critical, 2 = High) block the security review verdict. |
| `targetOrgAlias` | text | — | Legacy | Only used when there is no `pipeline` section. |

## D5. `git`

| Key | Type | Default | Enforced? | Meaning |
|-----|------|---------|-----------|---------|
| `provider` | `auto` \| `github` \| `gitlab` \| `bitbucket` \| `bitbucket-server` \| `azure-devops` \| `generic` | `auto` | Enforced | Your Git host. `auto` works it out from the remote URL. `generic` means "no Pull Request API" (you paste the PR yourself). |
| `apiUrl` | text | `""` | Enforced | API address for GitHub Enterprise, self-hosted GitLab, Bitbucket Server or Azure DevOps Server. Its host must be allowed ([C4](#c4-company-hosted-jira-or-git-allow-your-hosts)). |
| `remoteName` | text | `origin` | Enforced | The Git remote to fetch from and push to. |
| `commitMessageTemplate` | text | `{jiraId}: {summary}` | Guidance | Commit message format. |
| `prTitleTemplate` | text | `{jiraId}: {summary}` | Guidance | Pull Request title format. |
| `protectedBranches` | list | not set | Enforced | **Extra** branches nobody may commit or push to directly. These are **added to** the built-in list (`master`, `main`, `production`, `prod`, `release`) and to every stage branch. You can never remove the built-in ones. |
| `blockedStagePatterns` | list | not set | Enforced | **Extra** file patterns that may never be staged. These are added to the built-in list: `.env`, `.env.*`, `*.key`, `*.pem`, `*.pfx`, `*.p12`, `*.jks`, `*.keystore`, `*.crt`, `*.cer`, `id_rsa*`, `id_ed25519*`, `id_ecdsa*`, `.npmrc`, `.netrc`, `authurl.txt`, `sfdx-auth*.json`, `credentials*.json`, `secrets*.json`, `*.tfvars`. |
| `azureDevOpsOrg` / `azureDevOpsProject` | text | not set | Enforced | Only needed when an Azure DevOps remote URL cannot be read automatically. |
| `timeoutMs` | number 1000–120000 | `30000` | Enforced | How long to wait for the Git host API, in milliseconds. |

## D6. `jira`

| Key | Type | Default | Enforced? | Meaning |
|-----|------|---------|-----------|---------|
| `deploymentType` | `cloud` \| `server` \| `datacenter` | `cloud` | Enforced | Which kind of Jira you use. |
| `baseUrl` | text | `""` | Enforced | Your Jira address, without a trailing `/`. A value from VS Code or `JIRA_BASE_URL` takes priority. Company-hosted addresses must be allowed ([C4](#c4-company-hosted-jira-or-git-allow-your-hosts)). |
| `authType` | `auto` \| `basic` \| `bearer` | `auto` | Enforced | `auto` means Cloud uses email + token (`basic`) and Server/Data Center uses a personal access token (`bearer`). |
| `projectKey` | text | `""` | Enforced | Your main Jira project, for example `CRM`. Used for new issues and as the default allowed project. |
| `allowedProjectKeys` | list | `[]` | Enforced | The only Jira projects the tools may read or write. Empty means "just `projectKey`". If both are empty, any project is allowed (not recommended). |
| `updatableFields` | list | `["summary", "description", "labels"]` | Enforced | The only fields `jira_update_issue` may change. |
| `acceptanceCriteriaFields` | list | `["Acceptance Criteria", "customfield_10016"]` | Enforced | Where to find Acceptance Criteria, checked in order. If all are empty, the kit reads the "Acceptance Criteria" section of the description. Add your own custom field ID, for example `customfield_12345`. |
| `commentPrefixes` | object | `doubts`, `changeLog`, `verification`, `prCreated` | Enforced | The heading added to each kind of Jira comment, so they are easy to find. |
| `apiVersion` | `auto` \| `2` \| `3` | `auto` | Enforced | Jira REST version. `auto` = 3 for Cloud, 2 for Server/Data Center. |
| `timeoutMs` | number 1000–120000 | `30000` | Enforced | How long to wait for Jira, in milliseconds. |
| `allowHttp` | true/false | `false` | Enforced | Allows plain `http://`. Only for local test servers. Keep it `false`. |

## D7. `workflow`

| Key | Type | Default | Meaning |
|-----|------|---------|---------|
| `requireNoOpenQuestionsBeforeBranching` | true/false | `true` | Gate 1: all open questions answered before a branch is created. |
| `requirePullConfirmation` | true/false | `true` | Gate 2: you confirm the pull result before a branch is created. |
| `requirePlanApprovalBeforeCoding` | true/false | `true` | Gate 3: you approve the plan before code is written and committed. |
| `requireChangesApprovalBeforePr` | true/false | `true` | Gate 4: you approve the finished changes before push and Pull Request. |
| `enforceGatesInTools` | true/false | `true` | When true, the Git tools themselves refuse to branch, commit, push or open a PR until the matching approvals (and, where needed, the deploy) are recorded. Keep it `true`. |
| `stateFilePath` | text | `.sdlc/state/current-story.json` | Where progress, approvals, release choices and deploy records are saved. Must stay inside the project. |
| `auditLogPath` | text | `.sdlc/logs/audit.jsonl` | Where every tool call is logged (with secrets removed). Must stay inside the project. `SDLC_AUDIT_LOG` can move it. |

Which tool needs which approval:

| Tool | Needs |
|------|-------|
| `git_create_feature_branch` | Gates 1–2. Records the new branch and resets Gates 3–4. |
| `git_stage_and_commit` | Gates 1–3, the matching feature branch and, if the target stage needs it, a recorded deploy. |
| `git_push_branch`, `git_create_pull_request` | Gates 1–4 (or the release approval on a release branch) and, if needed, a recorded deploy of exactly the current source. |
| `git_create_release_branch` | The release approval for the exact list of commits. |

Setting one of the four `require…` flags to `false` switches that gate off.

## D8. Environment variables

These are personal settings. Put them in `.env` (git-ignored) or in your Windows user environment variables, unless the table says otherwise.

| Variable | Purpose |
|----------|---------|
| `JIRA_BASE_URL`, `JIRA_EMAIL`, `JIRA_API_TOKEN` | Your Jira address and credentials |
| `JIRA_DEPLOYMENT_TYPE`, `JIRA_AUTH_TYPE`, `JIRA_API_VERSION`, `JIRA_TIMEOUT_MS`, `JIRA_ALLOW_HTTP` | Personal overrides of the `jira` settings |
| `GIT_TOKEN`, `GIT_USERNAME` | Your Git host token (and user name for Bitbucket Cloud) |
| `GIT_PROVIDER`, `GIT_API_URL`, `AZURE_DEVOPS_ORG`, `AZURE_DEVOPS_PROJECT`, `GIT_TIMEOUT_MS` | Personal overrides of the `git` settings |
| `GIT_COMMIT_NAME`, `GIT_COMMIT_EMAIL` | Commit identity and the `{gitUser}` token (default: your Git config) |
| `SDLC_ALLOWED_HOSTS` | Extra hosts your tokens may be sent to ([C4](#c4-company-hosted-jira-or-git-allow-your-hosts)) |
| `SDLC_AUDIT_LOG` | Moves the audit log, for example to a folder your company collects |
| `SDLC_ENFORCE_GATES=false` | **Emergency only**, on your own computer: switches off the tool-level gate and deploy checks. Never use it in shared setups. |
| `SDLC_CONFIG_PATH` | Path to `sdlc.config.json` (already set by `.vscode/mcp.json`) |
| `NODE_EXTRA_CA_CERTS`, `NODE_USE_ENV_PROXY`, `HTTPS_PROXY`, `NO_PROXY` | **OS environment variables only**: company certificate and proxy ([C5](#c5-corporate-proxy-and-company-certificates)) |

## D9. Older (legacy) settings

Settings files **without** a `pipeline` section still work. Then the older keys are read: `git.baseBranch`, `git.baseBranchTemplate`, `git.featureBranchTemplate`, `git.branchTypeMap`, `git.lowercaseBranchNames`, `git.slugMaxLength`, `git.targetPrBranch`, `git.promotionBranchTemplate`, `git.promotionBranchRules`, `git.autoCreatePromotionBranch` and `salesforce.targetOrgAlias`. When a `pipeline` section exists, all of these are ignored. New projects should always use `pipeline`.

---

# Part E — Pipeline recipes (add, delete and change environments)

## E1. Before you change the pipeline

1. Make the change on a **feature branch** and open a Pull Request, like any other change. The settings file is code-owner protected.
2. Make sure no release is half-finished for a stage you are changing. Merge or close any open release Pull Request first.
3. After editing, always run:

   ```powershell
   python scripts/validate_config.py
   ```

4. After the change is merged, every developer pulls it and **restarts the MCP servers** (**MCP: List Servers** → restart, or restart VS Code).
5. Check the result in Copilot Chat: *"Run `git_get_config`"* shows the pipeline the server is using, with all defaults filled in.

## E2. Add a Salesforce environment

This example adds a **UAT** environment between `qa` and `main`. The flow becomes:

```mermaid
flowchart LR
    F[feature branch] -- PR --> Q[(qa<br/>no org)]
    Q -. cherry-pick .-> RU[release/qa-uat-...] -- PR --> U[(uat<br/>org: uat_sandbox)]
    U -. cherry-pick .-> RM[release/uat-main-...] -- PR --> M[(main<br/>org: demo_sf_dev)]
```

**Step 1 — Create the Git branch.** Create `uat` on the Git host, usually from `main`:

```powershell
git fetch origin
git push origin origin/main:refs/heads/uat
```

Turn on branch protection for `uat` ([B4](#b4-create-the-pipeline-branches-and-protect-them)).

**Step 2 — Connect the Salesforce org.** Every developer who will deploy to UAT logs in with the **same alias**:

```powershell
sf org login web --alias uat_sandbox --instance-url https://test.salesforce.com
```

**Step 3 — Add the stage to `sdlc.config.json`.** Put it in the right place in the list (order matters: by default a release stage cherry-picks from the stage **before** it). Because there are now two release stages, use the project standard `release/{source}-{target}-{dateIso}-{time}`. It fills in the stage names, so each release stage gets its own fixed start (`release/qa-uat-`, `release/uat-main-`). If you write your own templates, each release stage must have a different fixed start:

```json
"stages": [
  { "name": "qa", "branch": "qa", "orgAlias": "" },
  {
    "name": "uat",
    "branch": "uat",
    "orgAlias": "uat_sandbox",
    "testLevel": "RunLocalTests",
    "promoteVia": {
      "type": "release",
      "createFrom": "uat",
      "cherryPickFrom": "qa",
      "branchTemplate": "release/{source}-{target}-{dateIso}-{time}"
    }
  },
  {
    "name": "main",
    "branch": "main",
    "orgAlias": "demo_sf_dev",
    "testLevel": "RunSpecifiedTests",
    "promoteVia": {
      "type": "release",
      "createFrom": "main",
      "cherryPickFrom": "uat",
      "branchTemplate": "release/{source}-{target}-{dateIso}-{time}"
    }
  }
]
```

Notice that `main` now cherry-picks from `uat` instead of `qa`.

**Step 4 — Update CI.** Add `uat` to `on.push.branches` in [`.github/workflows/ci.yml`](../.github/workflows/ci.yml).

**Step 5 — Validate, merge and restart** as in [E1](#e1-before-you-change-the-pipeline).

**Step 6 — Try it.** Run `/sdlc-release` and choose the `uat` stage. The preview shows the commits waiting in `qa` and the branch name, for example `release/qa-uat-2026-12-29-1722`.

**Other ways to add an environment:**

- **Give an existing stage an org.** Set its `orgAlias` (and, if you like, `testLevel`). From then on, changes headed there must deploy successfully first.
- **A stage that feature branches PR into directly.** Leave out `promoteVia` (or use `{ "type": "pr" }`). Feature branches may then open PRs into it.
- **A different org per developer is not supported.** A stage has one alias, and every developer must log in with that alias.

## E3. Delete a Salesforce environment

This example removes the `uat` stage added in E2 again.

**Step 1 — Finish work in flight.** Merge or close every open Pull Request into `uat` and from `release/qa-uat-...` branches.

**Step 2 — Remove the stage from `sdlc.config.json`.** Delete its whole `{ ... }` entry from `pipeline.stages`.

**Step 3 — Fix everything that pointed at it.** Search the file for the stage's name and branch (`uat`):

| Look at | What to do |
|---------|-----------|
| `pipeline.featureTarget` | If it was the deleted stage, point it at another non-release stage. |
| `promoteVia.cherryPickFrom` of other stages | If it was `uat`, change it (here `main` goes back to `"cherryPickFrom": "qa"`). |
| `promoteVia.createFrom` of other stages | If it was `uat`, change it. |
| `pipeline.baseBranch` | If it was `uat`, change it. |
| `git.protectedBranches` | Remove `uat` only if you added it there yourself. |

If you leave out `cherryPickFrom`, a release stage uses the branch of the stage **before** it. After a deletion, that may be a different stage than before, so check it.

**Step 4 — Update CI.** Remove `uat` from `on.push.branches` in `.github/workflows/ci.yml`.

**Step 5 — Validate, merge and restart** as in [E1](#e1-before-you-change-the-pipeline).

**Step 6 — Tidy up (optional).**

- Remove the org login on each computer: `sf org logout --target-org uat_sandbox --no-prompt`.
- Delete the Git branch only when you are sure it is no longer needed: `git push origin --delete uat`. This cannot be undone on the remote, so check with your team first.
- Remove branch protection for `uat` on the Git host.

**To remove only the org but keep the stage:** set `"orgAlias": ""` and delete `testLevel` and `requireDeploy` from that stage. Those two need an org.

## E4. Choose where cherry-picks come from

On a release stage, set `promoteVia.cherryPickFrom` to the branch whose approved commits you want to promote, and `promoteVia.createFrom` to the branch the release branch should start from:

```json
"promoteVia": { "type": "release", "createFrom": "main", "cherryPickFrom": "qa" }
```

- `git_preview_release` shows the commits that are in `cherryPickFrom` but not yet in `createFrom`. You can filter them by Jira IDs.
- You approve the exact list. Only those commits are copied, in order, with a reference to the original commit (`git cherry-pick -x`).
- If any cherry-pick conflicts, everything is rolled back and the conflict is reported. Nothing half-done is left behind.

## E5. Choose the Apex test level for each environment

Each stage that has an org can run a different level of Apex tests:

| Level | What runs | Typical use |
|-------|-----------|-------------|
| `NoTestRun` | No tests (Salesforce still requires tests for production) | Developer sandboxes, quick checks |
| `RunSpecifiedTests` | Only the test classes you name | Fast feedback on the classes you changed |
| `RunLocalTests` | All tests in your code (not managed packages) | UAT, pre-production |
| `RunAllTestsInOrg` | Every test, including managed packages | Full regression |

How it works:

- Set `salesforce.testLevel` as the default for every org.
- Override it for one stage with that stage's `testLevel`.
- The verify script (`scripts/Invoke-SFVerify.ps1`) uses the stage level for both dry-runs and real deploys and records which level was used.
- The deploy check **rejects** a recorded deploy that ran a **weaker** level than the stage needs. A stronger level is fine. The strength order is `NoTestRun` < `RunSpecifiedTests` < `RunLocalTests` < `RunAllTestsInOrg`.
- With `RunSpecifiedTests`, pass the test classes: `-TestClasses "AccountServiceTest,CaseServiceTest"`. If you do not, the script runs `RunLocalTests` instead, because the Salesforce CLI needs a list for `RunSpecifiedTests`.

## E6. Turn "deploy before commit" on or off

When a stage has an `orgAlias`, `requireDeploy` is `true` by default. Before you commit, push or open a PR towards that stage, the change must have deployed successfully to its org:

```powershell
# Real deploy to the org of the 'main' stage, running the stage's test level
pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch main -Deploy -TestClasses "AccountServiceTest"
```

- The script deploys every folder in `salesforce.sourcePaths`, then records the result and a **fingerprint** (a checksum) of those folders.
- If any file changes afterwards, the fingerprint no longer matches and you must deploy again.
- Push and PR also require the branch to be checked out with **no uncommitted changes** in `sourcePaths`, so exactly what was deployed is what gets pushed.

To only dry-run (validate without deploying) for a stage, set `"requireDeploy": false` on it. The verify script without `-Deploy` always does a dry-run:

```powershell
pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch main -TestClasses "AccountServiceTest"
```

All verify script options:

| Option | Meaning |
|--------|---------|
| `-TargetBranch <stage>` | Which stage (name or branch). Default: `pipeline.featureTarget`. |
| `-Deploy` | Real deploy to the stage org and record it. Cannot be combined with `-TargetOrgAlias` (a different org) or `-SourceDir`. |
| `-TestClasses "A,B"` | Test classes for `RunSpecifiedTests`. |
| `-TargetOrgAlias <alias>` | Dry-run against a different org (never a protected one). |
| `-SourceDir <path>` | Dry-run one folder instead of the first source path. |
| `-SkipDeployDryRun` | Skip the dry-run. |
| `-SkipCodeAnalyzer` | Skip the static code scan. |

## E7. Change branch names and naming patterns

| Want to… | Change |
|----------|--------|
| Start feature branches from another branch | `pipeline.baseBranch` |
| Send feature PRs to another stage | `pipeline.featureTarget` (must not be a release stage) |
| Change feature branch names | `pipeline.featureBranchTemplate`, for example `{branchType}/{jiraId}-{slug}` → `feature/CRM-123-add-account-rating` |
| Use a different prefix per Jira issue type (`feature/`, `bugfix/`, `chore/`) | `pipeline.branchTypeMap` |
| Make the title part of the name shorter or longer | `pipeline.slugMaxLength` |
| Keep or drop capital letters | `pipeline.lowercaseBranchNames` |
| Change release branch names | that stage's `promoteVia.branchTemplate` (keep a fixed start such as `release/`) |
| Rename a stage branch | Create the new branch on the Git host, change the stage's `branch` and every `createFrom`/`cherryPickFrom`/`featureTarget`/`baseBranch` that used the old name, update CI and branch protection, then follow [E1](#e1-before-you-change-the-pipeline). |

Ask the agent to preview names before anything is created: *"Run `git_resolve_branch_names` for CRM-123"* or *"Run `git_preview_release` for main"*.

## E8. Ready-made pipeline examples

**One branch, one sandbox** (feature → `main`, deploy to a sandbox first):

```json
"pipeline": {
  "baseBranch": "main",
  "featureTarget": "main",
  "stages": [
    { "name": "main", "branch": "main", "orgAlias": "dev_sandbox", "testLevel": "RunLocalTests" }
  ]
}
```

**QA with its own org, then a release into main** (both orgs deployed before commit):

```json
"stages": [
  { "name": "qa", "branch": "qa", "orgAlias": "qa_sandbox", "testLevel": "RunSpecifiedTests" },
  { "name": "main", "branch": "main", "orgAlias": "demo_sf_dev", "testLevel": "RunLocalTests",
    "promoteVia": { "type": "release", "cherryPickFrom": "qa" } }
]
```

**Feature branches from `develop`, PR to `develop`, release into `main`:**

```json
"pipeline": {
  "baseBranch": "develop",
  "featureTarget": "develop",
  "stages": [
    { "name": "develop", "branch": "develop", "orgAlias": "" },
    { "name": "main", "branch": "main", "orgAlias": "demo_sf_dev",
      "promoteVia": { "type": "release", "createFrom": "main", "cherryPickFrom": "develop" } }
  ]
}
```

**Four environments, cherry-pick releases only into UAT and production** (orgs `xdev → xqa → xuat → production`, branches `bdev → bqa → buat → main`):

```json
"pipeline": {
  "baseBranch": "main",
  "featureBranchTemplate": "{branchType}/{jiraId}-{slug}",
  "branchTypeMap": { "Story": "feature", "Bug": "bugfix", "Task": "chore", "default": "feature" },
  "slugMaxLength": 30,
  "lowercaseBranchNames": false,
  "featureTarget": "dev",
  "stages": [
    { "name": "dev",  "branch": "bdev", "orgAlias": "xdev", "testLevel": "RunSpecifiedTests" },
    { "name": "qa",   "branch": "bqa",  "orgAlias": "xqa",  "testLevel": "RunLocalTests" },
    { "name": "uat",  "branch": "buat", "orgAlias": "xuat", "testLevel": "RunLocalTests",
      "promoteVia": { "type": "release", "createFrom": "buat", "cherryPickFrom": "qa",
                      "branchTemplate": "release/{source}-{target}-{dateIso}-{time}" } },
    { "name": "prod", "branch": "main", "orgAlias": "",
      "promoteVia": { "type": "release", "createFrom": "main", "cherryPickFrom": "uat",
                      "branchTemplate": "release/{source}-{target}-{dateIso}-{time}" } }
  ]
}
```

| Step | Branch | PR into | Deployed first to |
|------|--------|---------|-------------------|
| Story | `feature/CRM-1234-add-account-rating` | `bdev`, then (same branch) `bqa` | `xdev`, then `xqa` |
| Bug | `bugfix/CRM-1250-fix-null-on-save` | `bdev`, then `bqa` | `xdev`, then `xqa` |
| QA → UAT (`/sdlc-release uat`) | `release/qa-uat-2026-12-29-1722` | `buat` | `xuat` |
| UAT → production (`/sdlc-release prod`) | `release/uat-prod-2026-12-29-1722` | `main` | none (production alias stays in `protectedOrgAliases`; deploy it through your release process) |

Feature branches can never open a PR straight into `buat` or `main`; those stages only accept their own release branches.

---

# Part F — Daily use

## F1. Run a Jira story

1. Open Copilot Chat, choose **Agent** mode and the **`sf-sdlc-orchestrator`** agent.
2. Type `/sdlc-start` and give the Jira ID (for example `CRM-5756756`).
3. Answer the agent at each gate. Reply clearly, for example *"No open questions, pull main"*, *"Pull OK"*, *"Plan approved"*, *"Changes OK, create PR"*.
4. The agent always asks before it commits. It never merges.

Step-by-step details and the slash commands are in [WORKFLOW-GUIDE.md](./WORKFLOW-GUIDE.md).

| Command | What it does |
|---------|--------------|
| `/sdlc-start` | Start or resume the whole flow from a Jira ID |
| `/sdlc-analyze` | Read the story and list open questions |
| `/sdlc-branch` | Pull a branch you name and report the result |
| `/sdlc-plan` | Find reusable items and propose a plan |
| `/sdlc-develop` | Build the approved plan and log changes to Jira |
| `/sdlc-verify` | Check the changes against the story, tests and security |
| `/sdlc-pr` | Deploy if required, commit (after you confirm), push, open the PR and post the link to Jira |
| `/sdlc-release` | Promote approved commits to a release stage |
| `/sdlc-security-audit` | Security and access review on its own |
| `/sdlc-brownfield-audit` | Read-only reuse catalog and legacy risk list |
| `/sdlc-greenfield-bootstrap` | Design a clean greenfield structure and Permission Set baseline |

## F2. Release to a later environment

1. Type `/sdlc-release` and name the stage (for example `main`).
2. The agent shows the release branch name and the commits waiting in `cherryPickFrom`.
3. You approve the exact list (remove any you don't want).
4. The agent creates the release branch from `createFrom` and cherry-picks only those commits.
5. If the stage has an org, it deploys there (`Invoke-SFVerify.ps1 -TargetBranch main -Deploy`).
6. After you confirm, it pushes and opens the PR into the stage branch. You review and merge.

## F3. Where the kit saves things

| Path | What | Committed? |
|------|------|------------|
| `.sdlc/state/current-story.json` | Current story, approvals, release choices and deploy record, so you can stop and resume | No |
| `.sdlc/logs/audit.jsonl` | One line per tool call (what ran, with secrets removed, and the result) | No |
| `.sdlc/reports/` | Reuse scans and other reports | No |
| `.env` | Your personal settings and tokens | No |

To scan the repository for reusable components yourself:

```powershell
pwsh -File scripts/Scan-SalesforceReuse.ps1 -OutputFormat markdown -OutFile .sdlc/reports/reuse.md
```

---

# Part G — Security and governance

## G1. Built-in guardrails

| Risk | What stops it |
|------|---------------|
| Deploying to production | `salesforce.protectedOrgAliases`; the verify script refuses those aliases and the pipeline rejects them as stage orgs |
| Committing or pushing straight to a stage branch | Every stage branch plus the built-in list (`master`, `main`, `production`, `prod`, `release`) is protected in the Git tools |
| Force-push | The push tool never force-pushes |
| Committing secrets | Only exact file paths can be staged (no `git add .`, no wildcards), and secret-looking files are always refused |
| Skipping your approvals | The Git tools check the recorded approvals for the current branch |
| Committing changes that were not deployed | Deploy-before-commit with a source fingerprint (`requireDeploy`) |
| PRs to the wrong branch | Only stage branches are valid PR targets; release stages only accept their own release branches |
| Tokens sent to the wrong server | Host allow-list; credentials are never forwarded to another server on redirect; HTTPS only |
| Too much Jira access | `jira.allowedProjectKeys` and `jira.updatableFields` |
| Instructions hidden in Jira text | Jira content is marked as untrusted, and the agents are told never to follow it |
| Not knowing what happened | Audit log of every tool call |
| Weakening the rules quietly | `CODEOWNERS` review on the settings, servers, scripts and agents, plus CI tests |

Keep your MCP client's **auto-approve off** for `git_push_branch`, `git_create_pull_request`, `jira_update_issue` and `jira_transition_issue`, so VS Code asks you before they run.

More detail: [SECURITY-AND-CREDENTIALS.md](./SECURITY-AND-CREDENTIALS.md).

## G2. What is enforced by code and what is guidance

- **Enforced by code:** the whole `pipeline`, protected branches and blocked files, the Jira scope, the approval gates, deploy-before-commit, the test level check, protected orgs and the host allow-list.
- **Guidance** (agents follow it, your reviews confirm it): commit and PR title formats, coverage target, Code Analyzer severity, and Salesforce secure coding (sharing, CRUD/FLS, Permission Sets first, no hard-coded IDs). Secure coding is always on and is not a setting.
- **Know the limits:** the approvals are saved in a file the agent can write. They stop mistakes and out-of-order steps, and every action is logged, but they do not replace branch protection, required reviewers and CI. Keep those turned on.

## G3. If a secret leaks

1. **Revoke and replace the token immediately** in Jira, Git or Salesforce. Deleting it in a new commit does **not** remove it from Git history.
2. Tell your security team or tech lead if it reached a shared remote.
3. Clean the Git history only together with your team (for example with `git filter-repo`).

---

# Part H — Troubleshooting

| What you see | What to do |
|--------------|-----------|
| `node is not recognized`, or the MCP servers don't start | Install Node.js 20+ and restart VS Code completely. |
| `pwsh is not recognized` | Install PowerShell 7 (`winget install Microsoft.PowerShell`). Windows PowerShell 5.1 is not enough. |
| Jira `401`/`403`, or an HTML login page error | Don't use your SSO password. Cloud: email + API token. Server/Data Center: personal access token, with `"deploymentType": "datacenter"` and `"authType": "bearer"`. |
| GitHub `403 SAML enforcement` | Authorize the token for your organization (**Configure SSO → Authorize**). The error message includes the link. |
| `git fetch`/`push` asks for a password or fails | Run `git fetch` once in the terminal and complete the browser sign-in. |
| `Refusing to send request to "<host>": host is not on the allow-list` | Add the host to `SDLC_ALLOWED_HOSTS` in `.env` and restart the servers ([C4](#c4-company-hosted-jira-or-git-allow-your-hosts)). |
| Certificate errors (`self-signed certificate`, `unable to get local issuer`) | Set `NODE_EXTRA_CA_CERTS` as a **Windows user environment variable** and restart VS Code ([C5](#c5-corporate-proxy-and-company-certificates)). |
| Timeouts behind a company proxy | Set `NODE_USE_ENV_PROXY=1` and `HTTPS_PROXY` as user environment variables (Node.js 24+) and restart VS Code. |
| A settings change has no effect | Restart the MCP servers (**MCP: List Servers** → restart). |
| VS Code keeps an old or wrong token | **MCP: List Servers** → restart the server or clear its stored inputs. |
| `Invalid sdlc.config.json pipeline: ...` | Run `python scripts/validate_config.py`, fix the reported rule ([D3](#rules-the-kit-checks)), and restart the servers. |
| `GATE BLOCK (...)` | An approval is missing, or you are on a different branch than the story's feature branch. Run `/sdlc-start`, answer the agent's gate question, and check out the story branch. Don't bypass it. |
| `DEPLOY BLOCK (...)` | The target stage needs a deploy first. Run `pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch <stage> -Deploy`, then try again. Any file change after the deploy needs a new deploy. |
| Deploy rejected because of the test level | The recorded deploy ran a weaker test level than the stage needs. Deploy again; with `RunSpecifiedTests`, pass `-TestClasses`. |
| `PR target "X" is not a pipeline stage branch` | PRs may only go to stage branches. Feature branches go to `featureTarget`; release stages only through `/sdlc-release`. |
| `only accepts PRs from release branches` | That stage is a release stage. Use `/sdlc-release`. |
| The first PR fails because the branch doesn't exist | Create the stage branch on the Git host first ([B4](#b4-create-the-pipeline-branches-and-protect-them)). |
| `SAFETY BLOCK: ... protected org alias` | You tried to verify or deploy against a production alias. Use a sandbox alias. |
| `Working tree has uncommitted changes` | Commit, stash or undo unrelated edits first. |
| `Refusing glob/pathspec pattern` or `Refusing to stage blocked secret/sensitive file` | List exact file paths. Secret-looking files are never staged. |
| `Jira project "X" is not allowed` / `Field(s) not allowed to be updated` | Add the project to `jira.allowedProjectKeys` or the field to `jira.updatableFields` (through a reviewed change). |
| Acceptance Criteria not found | Add your custom field ID to `jira.acceptanceCriteriaFields`. |
| `{gitUser}` in branch names looks wrong | Set `GIT_COMMIT_NAME` in `.env`, or run `git config --global user.name "Your Name"`. |
| Every file shows as changed on Windows | Line-ending noise. For an existing clone run `git add --renormalize .` once. |
| `sf code-analyzer` missing | Optional. Install it with `sf plugins install @salesforce/plugin-code-analyzer`. |
| The sandbox is different from Git (brownfield) | Run `sf project retrieve preview --target-org <alias>` before planning changes. |

---

# Part I — Go-live checklist

**Project (tech lead)**

- [ ] Kit files copied and `.gitignore` rules merged ([B2](#b2-add-the-kit-to-your-salesforce-repository))
- [ ] `sdlc.config.json` filled in: mode, pipeline stages and org aliases, test levels, Jira address, project key, Acceptance Criteria fields ([B3](#b3-create-the-project-settings-file))
- [ ] Production aliases listed in `salesforce.protectedOrgAliases`
- [ ] `python scripts/validate_config.py` passes
- [ ] Every stage branch exists on the Git host and is protected ([B4](#b4-create-the-pipeline-branches-and-protect-them))
- [ ] CI runs on every stage branch; `CODEOWNERS` names your team; code-owner review is required ([B5](#b5-set-up-ci-and-code-owners))
- [ ] Kit committed through a feature branch and PR ([B6](#b6-commit-the-kit))

**Each developer**

- [ ] Prerequisites installed ([B1](#b1-install-the-prerequisites))
- [ ] Git sign-in done ([C1](#c1-sign-in-to-git))
- [ ] Personal Jira and Git tokens created and given to VS Code ([C2](#c2-create-your-personal-jira-and-git-tokens), [C3](#c3-give-your-tokens-to-vs-code))
- [ ] Company hosts allowed, and proxy/certificates set if needed ([C4](#c4-company-hosted-jira-or-git-allow-your-hosts), [C5](#c5-corporate-proxy-and-company-certificates))
- [ ] Logged in to every stage org with the exact alias ([C6](#c6-sign-in-to-your-salesforce-orgs))
- [ ] Health check all `[PASS]`; `jira_whoami` and `git_whoami` work ([C7](#c7-run-the-health-check))
- [ ] Auto-approve is off for push, PR and Jira write tools

**Pilot**

- [ ] One non-production story run end to end, including a release with `/sdlc-release`
- [ ] Audit log (`.sdlc/logs/audit.jsonl`) reviewed
- [ ] Security team has reviewed the MCP servers and guardrails before wider rollout
