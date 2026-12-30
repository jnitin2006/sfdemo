# Workflow Guide — Step-by-Step Developer Playbook

Select **`@sf-sdlc-orchestrator`** in VS Code Copilot Chat (or use the `/sdlc-*` slash commands below). Every decision gate pauses and waits for **you**.

> First-time setup and every configuration option are covered in the [Setup Guide](./SETUP-GUIDE.md).

| Step | Actor | Prompt / Command Example | What Happens |
|------|-------|--------------------------|--------------|
| 1 | Developer | `/sdlc-start` (enter `SFDC-123`) | Starts or resumes story in `.sdlc/state/current-story.json` |
| 2–3 | Agent | *(automatic)* | Calls `jira_get_issue` & `jira_get_comments`, scans impacted Salesforce metadata, outputs `doubt-report.md` |
| 4 | **Developer Gate** | **Open questions?** | If **Yes**: ask agent to post doubts to Jira (or post manually), answer on Jira, re-prompt *"Answers updated on Jira, re-check SFDC-123"*. If **No**: reply with branch name to pull! |
| 5–6 | Agent | *"No open questions. Pull branch `main`."* (or `/sdlc-branch`) | Calls `git_pull_branch`, reports HEAD delta, commits pulled, conflicts, and clean/dirty status |
| 7 | **Developer Gate** | **Pull OK?** | If **No**: fix locally (stash/resolve), re-prompt to pull again. If **Yes**: confirm *"Pull OK, proceed."* |
| 8–10 | Agent | *(automatic or `/sdlc-plan`)* | Creates feature branch from `pipeline.baseBranch` (named from `pipeline.featureBranchTemplate`; the Jira issue type picks the prefix via `branchTypeMap`, e.g. Story → `feature/SFDC-123-add-account-rating`, Bug → `bugfix/…`, Task → `chore/…`), runs `Scan-SalesforceReuse.ps1`, proposes reuse-before-new plan (`implementation-plan.md`) |
| 11 | **Developer Gate** | **Plan OK?** | If **No**: reply with adjustments (*"Reuse existing helper X instead of creating Y"*). If **Yes**: confirm *"Plan approved, develop story."* |
| 12 | Agent | *(automatic or `/sdlc-develop`)* | Implements approved scope using matching domain & security skills, adds unit tests |
| 13 | Agent | *(automatic)* | Posts structured implementation change log to Jira (`jira_add_comment`, category `changeLog`) |
| 14–15 | Agent | *(automatic or `/sdlc-verify`)* | Diffs vs base branch, maps AC traceability, runs dry-run/tests/Code Analyzer if connected, runs security gate, outputs `verification-summary.md` |
| 16 | **Developer Gate** | **Changes OK?** | If **No**: share feedback (*"Add negative test for missing field X"*). Agent loops back to **Develop → Log to Jira → Verify → Summary**. If **Yes**: confirm *"Changes OK, create PR."* |
| 17 | Agent | *(automatic or `/sdlc-pr`)* | If the `featureTarget` stage has an org, deploys there first (`Invoke-SFVerify.ps1 -Deploy`); then, after you confirm the commit, stages explicit files (blocks secrets!), commits, pushes the feature branch, opens the PR to `pipeline.featureTarget`, posts PR URL to Jira. Never merges |

## Release Promotion (`/sdlc-release`)
For stages promoted by release branch (default: `qa` → `main`):

| Step | Actor | What Happens |
|------|-------|--------------|
| R1 | Agent | `git_preview_release` lists commits in `qa` not yet in `main` and the release branch name (e.g. `release/qa-main-2025-06-01-0905`, UTC) |
| R2 | **Developer Gate** | **Release commits OK?** Approve the exact list (drop any you don't want) |
| R3 | Agent | Records the approved SHAs, then `git_create_release_branch` cuts the branch from `main` and cherry-picks them (`-x`); a conflict rolls everything back and is reported |
| R4 | Agent | Deploys to the stage org when required (`Invoke-SFVerify.ps1 -TargetBranch main -Deploy`) |
| R5 | Agent | Pushes the release branch and opens the PR to `main`. You review and merge |

## How Approvals Are Recorded and Enforced
At each **Developer Gate** your explicit "OK" in chat is what lets the agent record the approval in `.sdlc/state/current-story.json` (`approvedGates.openQuestionsResolved`, `pullConfirmed`, `planApproved`, `changesApproved`; `git_create_feature_branch` records `featureBranch` itself and resets the plan/changes approvals). The git tools then enforce the order: creating the feature branch needs Gates 1–2, committing additionally needs Gate 3, and pushing / opening the PR needs all four **and** a matching `featureBranch`. When the destination stage has an org with `requireDeploy`, commit/push/PR also need a recorded successful deploy of the exact current source (written only by `Invoke-SFVerify.ps1 -Deploy`). Release branches use a separate `releaseApproved` gate tied to the approved commit list, consumed when the release PR opens. If you reject a plan or ask for rework, the relevant flag goes back to `false`. If a tool answers `GATE BLOCK (...)`, ask the agent which approval is missing — never edit the flags yourself to get past a gate you haven't actually approved.

## Standalone Utility Prompts
- `/sdlc-release` — Promote approved commits to a release stage via a release branch and PR
- `/sdlc-security-audit` — Run an on-demand secure coding & access management review
- `/sdlc-brownfield-audit` — Generate a reuse catalog & legacy automation risk register
- `/sdlc-greenfield-bootstrap` — Scaffold clean greenfield frameworks & Permission Set baseline
