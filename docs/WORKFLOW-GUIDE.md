# Workflow Guide — Step-by-Step Developer Playbook

Select **`@sf-sdlc-orchestrator`** in VS Code Copilot Chat (or use the `/sdlc-*` slash commands below). Every decision gate pauses and waits for **you**.

| Step | Actor | Prompt / Command Example | What Happens |
|------|-------|--------------------------|--------------|
| 1 | Developer | `/sdlc-start` (enter `SFDC-123`) | Starts or resumes story in `.sdlc/state/current-story.json` |
| 2–3 | Agent | *(automatic)* | Calls `jira_get_issue` & `jira_get_comments`, scans impacted Salesforce metadata, outputs `doubt-report.md` |
| 4 | **Developer Gate** | **Open questions?** | If **Yes**: ask agent to post doubts to Jira (or post manually), answer on Jira, re-prompt *"Answers updated on Jira, re-check SFDC-123"*. If **No**: reply with branch name to pull! |
| 5–6 | Agent | *"No open questions. Pull branch `develop`."* (or `/sdlc-branch`) | Calls `git_pull_branch`, reports HEAD delta, commits pulled, conflicts, and clean/dirty status |
| 7 | **Developer Gate** | **Pull OK?** | If **No**: fix locally (stash/resolve), re-prompt to pull again. If **Yes**: confirm *"Pull OK, proceed."* |
| 8–10 | Agent | *(automatic or `/sdlc-plan`)* | Creates feature branch from `git.baseBranch`, runs `Scan-SalesforceReuse.ps1`, proposes reuse-before-new plan (`implementation-plan.md`) |
| 11 | **Developer Gate** | **Plan OK?** | If **No**: reply with adjustments (*"Reuse existing helper X instead of creating Y"*). If **Yes**: confirm *"Plan approved, develop story."* |
| 12 | Agent | *(automatic or `/sdlc-develop`)* | Implements approved scope using matching domain & security skills, adds unit tests |
| 13 | Agent | *(automatic)* | Posts structured implementation change log to Jira (`jira_add_comment`, category `changeLog`) |
| 14–15 | Agent | *(automatic or `/sdlc-verify`)* | Diffs vs base branch, maps AC traceability, runs dry-run/tests/Code Analyzer if connected, runs security gate, outputs `verification-summary.md` |
| 16 | **Developer Gate** | **Changes OK?** | If **No**: share feedback (*"Add negative test for missing field X"*). Agent loops back to **Develop → Log to Jira → Verify → Summary**. If **Yes**: confirm *"Changes OK, create PR."* |
| 17 | Agent | *(automatic or `/sdlc-pr`)* | Stages explicit files (blocks secrets!), commits, pushes feature branch, opens PR targeting the resolved promotion branch (`git.promotionBranchRules` / `git.promotionBranchTemplate`, falling back to `git.targetPrBranch`), posts PR URL to Jira |

## How Approvals Are Recorded and Enforced
At each **Developer Gate** your explicit "OK" in chat is what lets the agent record the approval in `.sdlc/state/current-story.json` (`approvedGates.openQuestionsResolved`, `pullConfirmed`, `planApproved`, `changesApproved`; `git_create_feature_branch` records `featureBranch` itself and resets the plan/changes approvals). The git tools then enforce the order: creating the feature branch needs Gates 1–2, committing additionally needs Gate 3, and pushing / opening the PR needs all four **and** a matching `featureBranch`. If you reject a plan or ask for rework, the relevant flag goes back to `false`. If a tool answers `GATE BLOCK (...)`, ask the agent which approval is missing — never edit the flags yourself to get past a gate you haven't actually approved.

## Standalone Utility Prompts
- `/sdlc-security-audit` — Run an on-demand secure coding & access management review
- `/sdlc-brownfield-audit` — Generate a reuse catalog & legacy automation risk register
- `/sdlc-greenfield-bootstrap` — Scaffold clean greenfield frameworks & Permission Set baseline
