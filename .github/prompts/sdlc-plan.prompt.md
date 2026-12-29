---
description: Scan org/repo for reusable Salesforce items and propose a reuse-before-new implementation plan.
agent: sf-architect
---
Execute Steps 9–10 of the SDLC flow for JIRA ID `${input:jiraId:Enter JIRA ID}`:
1. Read `sdlc.config.json` (respect `project.mode`: `brownfield` or `greenfield`).
2. Scan the codebase/org for reusable items (`scripts/Scan-SalesforceReuse.ps1` + read-only searches).
3. Propose the complete implementation plan using `templates/implementation-plan.md`, strictly applying **Reuse Before New** and documenting security/access impact and test strategy.
4. **STOP at Decision Gate (Plan OK?)** and wait for my approval.
