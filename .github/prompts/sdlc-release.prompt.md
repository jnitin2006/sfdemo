---
description: Promote approved commits to a release stage (e.g. qa -> main) via a release branch, deploy when required, and open the release PR.
agent: sf-sdlc-orchestrator
---
Promote to pipeline stage `${input:stage:Enter the release stage name or branch (e.g. main)}`:
1. Read `pipeline` from `sdlc.config.json` and confirm the stage uses `promoteVia.type = "release"`.
2. Call `git_preview_release` (optionally with `jiraIds` to filter). Show the proposed release branch name and every candidate commit (SHA, subject).
3. **STOP at Decision Gate (Release commits OK?)**. Wait for the Developer to approve the exact list (they may remove commits).
4. Only after explicit approval, write to the state file (`workflow.stateFilePath`): `release: { stage, approvedCommits: [<full SHAs>] }` and `approvedGates.releaseApproved: true`.
5. Call `git_create_release_branch` with the approved `commits`. If it reports a cherry-pick conflict, STOP and report it; nothing is left half-applied.
6. If the stage has an `orgAlias` and `requireDeploy` is not `false`, run `pwsh -File scripts/Invoke-SFVerify.ps1 -TargetBranch <stage branch> -Deploy`. STOP if it fails.
7. `git_push_branch`, check `git_list_pull_requests`, then `git_create_pull_request` to the stage branch using `templates/pull-request.md`.
8. Report the PR URL. Never merge or enable auto-merge.
