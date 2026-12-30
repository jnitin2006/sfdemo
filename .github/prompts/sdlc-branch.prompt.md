---
description: Pull a developer-specified Git branch, report pull status for confirmation, and (once confirmed) create a feature branch from base branch.
agent: sf-sdlc-orchestrator
---
Execute Steps 5–6 of the SDLC flow:
1. Call `git_pull_branch` for branch: `${input:branchName:Enter the branch name to pull}`.
2. Report the exact pull result (commits pulled, HEAD before/after, conflicts, working tree status).
3. **STOP at Decision Gate (Pull OK?)** and wait for my explicit confirmation before creating the feature branch from `pipeline.baseBranch` (configured in `sdlc.config.json`).
