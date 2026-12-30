---
description: Deploy if required, stage approved files, commit (after developer confirmation), push feature branch, create PR to the pipeline featureTarget stage, and post PR link to JIRA.
agent: sf-sdlc-orchestrator
---
Execute Step 17 of the SDLC flow for JIRA ID `${input:jiraId:Enter JIRA ID}`:
1. Confirm Developer approved **Changes OK?**.
2. Read `pipeline` from `sdlc.config.json`. If the `featureTarget` stage has an `orgAlias` and `requireDeploy` is not `false`, deploy first with `pwsh -File scripts/Invoke-SFVerify.ps1 -Deploy` and STOP if it fails. Commit and push are refused until a successful deploy of the current source is recorded.
3. Inspect `git_status`, show the explicit files to stage (never `.env` or secret files), and **ask the Developer to confirm the commit**.
4. After confirmation, commit using `git.commitMessageTemplate`.
5. Push the feature branch via `git_push_branch`.
6. Check for existing PRs (`git_list_pull_requests`), then open the PR to `pipeline.featureTarget` via `git_create_pull_request` using `templates/pull-request.md`. Never merge.
7. Post the PR URL to JIRA via `jira_add_comment` (category `prCreated`). Leave Jira status transitions to the Developer.
