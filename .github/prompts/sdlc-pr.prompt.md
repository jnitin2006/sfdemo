---
description: Stage approved files, commit, push feature branch, create PR to next branch, and post PR link to JIRA.
agent: sf-sdlc-orchestrator
---
Execute Step 17 of the SDLC flow for JIRA ID `${input:jiraId:Enter JIRA ID}`:
1. Confirm Developer approved **Changes OK?**.
2. Inspect `git_status` and stage explicit changed files (never `.env` or secret files).
3. Commit using `git.commitMessageTemplate` from `sdlc.config.json`.
4. Push the feature branch via `git_push_branch`.
5. Check for existing PRs (`git_list_pull_requests`), preview the promotion branch with `git_resolve_branch_names` (passing Jira `jiraId`, `summary`, `issueType`, `fixVersion`, `labels`), then open PR via `git_create_pull_request` using `templates/pull-request.md`.
6. Post the PR URL to JIRA via `jira_add_comment` (category `prCreated`).
7. If `jira.autoTransitionOnPr` is true in `sdlc.config.json`, transition to `jira.transitions.inReview`.
