# Configuration Guide (`sdlc.config.json`)

[`sdlc.config.json`](../sdlc.config.json) makes this Agentic SDLC 100% generic across any Salesforce org, Git host, and Jira instance. Schema validation & autocomplete are provided by [`sdlc.config.schema.json`](../sdlc.config.schema.json).

## Adopting for Any Project

### Brownfield (Existing Org / Legacy Codebase)
```powershell
pwsh -File scripts/Initialize-SDLC.ps1 -Mode brownfield -ProjectName "My Existing Org"
```
Key preset defaults:
- `project.mode`: `"brownfield"`
- Reuse-first scanning enabled including org metadata check
- `git.baseBranch`: `"master"`, `git.targetPrBranch`: `"develop"`
- `salesforce.testLevel`: `"RunSpecifiedTests"`, `minimumCodeCoverage`: `85`
- Strict coexistence awareness (legacy triggers, Flows, Workflows, Process Builders, Aura/VF, Profiles)

### Greenfield (New Org / New Package)
```powershell
pwsh -File scripts/Initialize-SDLC.ps1 -Mode greenfield -ProjectName "New Salesforce Build"
```
Key preset defaults:
- `project.mode`: `"greenfield"`
- `salesforce.defaultOrgType`: `"scratch"`, `git.baseBranch`: `"main"`
- `salesforce.testLevel`: `"RunLocalTests"`, `minimumCodeCoverage`: `90`
- Clean layered architecture, Permission Set-first baseline, Named Credentials day one

---

## Section Reference

| Section | Key Fields | Purpose |
|---------|-----------|---------|
| `project` | `name`, `mode` (`brownfield` \| `greenfield`) | Controls architect/developer/review strategies |
| `salesforce` | `targetOrgAlias`, `devHubAlias`, `apiVersion`, `sourcePaths`, `manifestPath`, `protectedOrgAliases`, `testLevel`, `minimumCodeCoverage`, `codeAnalyzer`, `reuseScan`, `namingConventions` | Org targeting, safety blocks, naming, reuse scan, verification gates |
| `git` | `provider`, `remoteName`, `baseBranch`, `baseBranchTemplate`, `targetPrBranch`, `promotionBranchTemplate`, `promotionBranchRules`, `branchTypeMap`, `lowercaseBranchNames`, `slugMaxLength`, `protectedBranches`, `featureBranchTemplate`, `commitMessageTemplate`, `prTitleTemplate`, `allowForcePush`, `blockedStagePatterns` | Generic Git host, dynamic branch/promotion templates & conditional rules |
| `jira` | `deploymentType` (`cloud` \| `server` \| `datacenter`), `baseUrl`, `projectKey`, `allowedProjectKeys`, `updatableFields`, `apiVersion`, `acceptanceCriteriaFields`, `commentPrefixes`, `transitions`, `autoTransitionOnStart`, `autoTransitionOnPr`, `autoCommentChangeLog` | Generic Jira Cloud/Server mapping, project scoping & workflow automation |
| `workflow` | `requireNoOpenQuestionsBeforeBranching`, `requirePullConfirmation`, `requirePlanApprovalBeforeCoding`, `requireChangesApprovalBeforePr`, `preferReuseBeforeNew`, `stateFilePath`, `enforceSecurityGate`, `enforceGatesInTools`, `auditLogPath` | Mandatory human-in-the-loop gates (enforced by the git MCP tools via the state file), state tracking and the tool-call audit log |
| `security` | `requireWithSharing`, `requireCrudFlsEnforcement`, `preferUserMode`, `blockProfileEditsByDefault`, `preferPermissionSets`, `blockHardcodedSecrets`, `blockHardcodedIds`, `allowWithoutSharingOnlyWithJustification`, `requireRunAsPermissionTests` | Non-negotiable security policy toggles |

## Guardrail Settings You Should Know About

- **`git.protectedBranches` and `git.blockedStagePatterns` are additive.** Your values are merged into a built-in baseline (protected: `master`, `main`, `production`, `prod`, `release`; blocked files: `.env*`, `*.pem`, `*.key`, `*.pfx`, `*.p12`, `*.jks`, `*.keystore`, `*.crt`, `*.cer`, `id_rsa*`, `id_ed25519*`, `id_ecdsa*`, `.npmrc`, `.netrc`, `authurl.txt`, `sfdx-auth*.json`, `credentials*.json`, `secrets*.json`, `*.tfvars`). Config can add to them but never remove entries — add your own integration branches (for example `devorg`, `qaorg`) here.
- **Host allow-list is not in this file.** `git.apiUrl` and `jira.baseUrl` must point at an allowed host. Defaults cover the SaaS endpoints (`api.github.com`, `gitlab.com`, `*.atlassian.net`, `dev.azure.com`, …); add self-hosted hosts via `SDLC_ALLOWED_HOSTS` in your git-ignored `.env`.
- **`jira.allowedProjectKeys`** (default: `[projectKey]`) limits issue keys, JQL and issue creation; **`jira.updatableFields`** limits what `jira_update_issue` can change.
- **`workflow.enforceGatesInTools`** (default `true`) makes the git write tools check `approvedGates` in `workflow.stateFilePath`; **`workflow.auditLogPath`** sets the JSONL audit log (inside the project root; `SDLC_AUDIT_LOG` overrides).
- Some keys are **agent-guided only** (not enforced by MCP code): `git.commitMessageTemplate`, `git.prTitleTemplate`, `git.autoStageAll`, `jira.transitions`, `jira.autoTransitionOnStart/OnPr`, `jira.autoCommentChangeLog`, `salesforce.namingConventions`, `defaultOrgType`, `devHubAlias`, `manifestPath`, and all `security.*` toggles. See the README (§8) for the full list.
- Because `sdlc.config.json` controls these guardrails, it is listed in `.github/CODEOWNERS` — require owner review for any change to it.

## Customizing Acceptance Criteria Field in Jira
Different teams store Acceptance Criteria in different Jira custom fields. Update:
```json
"acceptanceCriteriaFields": ["Acceptance Criteria", "customfield_10016", "customfield_12345"]
```
If none of those fields are populated on an issue, `jira-mcp` automatically extracts the `Acceptance Criteria` section from the issue description!

## Dynamic Feature & Promotion Branch Templates
Instead of hardcoded branch names, `git-mcp` resolves `baseBranch`, `featureBranch`, and `promotionBranch` (PR target) dynamically from Jira metadata via `git_resolve_branch_names`, `git_create_feature_branch`, and `git_create_pull_request`:

- **Available tokens:** `{branchType}`, `{jiraId}`, `{jiraIdLower}`, `{projectKey}`, `{projectKeyLower}`, `{issueNumber}`, `{issueType}`, `{slug}`, `{fixVersion}`, `{release}`, `{env}`, `{date}`, `{dateIso}`, `{year}`, `{month}`, `{day}`, `{user}`, `{gitUser}` (auto-read from `GIT_COMMIT_NAME` / `GIT_USERNAME` / `git config user.name`), `{baseBranch}`.
- **`featureBranchTemplate` (default):** `"feature/feature-{projectKey}-{issueNumber}-{gitUser}"`
- **`promotionBranchTemplate` (default):** `"promotion/promotion-{projectKey}-{issueNumber}-{gitUser}"`
- **`branchTypeMap`:** Maps Jira `issueType` to `{branchType}` (e.g., `Story` → `feature`, `Bug` → `bugfix`, `Hotfix` → `hotfix`).
- **`promotionBranchRules`:** Optional ordered conditional rules evaluated before `promotionBranchTemplate` (empty `[]` by default so every story uses `promotionBranchTemplate`).
- **`targetPrBranch`:** Safe fallback when no rule/template matches or required dynamic tokens are empty.

Example outcome with default config (JIRA ID `CRM-5756756`, Git user `jdoe`):
| Item | Generated Branch Name |
|---|---|
| Feature branch | `feature/feature-CRM-5756756-jdoe` |
| Promotion / PR branch | `promotion/promotion-CRM-5756756-jdoe` |
