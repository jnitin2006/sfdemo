---
description: Read a JIRA story, analyse it against org/repo code, and list open questions (or confirm none).
agent: sf-analyst
---
Analyse JIRA issue `${input:jiraId:Enter JIRA ID}` against the current Salesforce repository and configuration (`sdlc.config.json`).

- Read latest issue fields and comments via `jira_get_issue` and `jira_get_comments`.
- Inspect all impacted objects, fields, Apex, LWC, Aura, Flows, Validation Rules, and Permission Sets.
- Output open questions using `templates/doubt-report.md` (or confirm zero open questions).
- Ask whether I want the doubts posted directly to JIRA via `jira_add_comment`.
