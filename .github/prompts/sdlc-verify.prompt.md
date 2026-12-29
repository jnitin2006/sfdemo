---
description: Verify changes against JIRA story, Acceptance Criteria, org fit, tests, and security gate, then show developer summary.
agent: sf-qa-verifier
---
Execute Steps 14–15 of the SDLC flow for JIRA ID `${input:jiraId:Enter JIRA ID}`:
1. Inspect `git_diff` vs `git.baseBranch`.
2. Build the AC Traceability Matrix against the JIRA story.
3. Run verification checks (`scripts/Invoke-SFVerify.ps1` if connected to a non-protected org, plus static/security review).
4. Present `templates/verification-summary.md` and **STOP at Decision Gate (Changes OK?)**.
