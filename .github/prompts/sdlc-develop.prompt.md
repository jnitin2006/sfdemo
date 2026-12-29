---
description: Implement an approved Salesforce plan (reuse-first, org-aware, secure) and log changes to JIRA.
agent: sf-developer
---
Execute Steps 12–13 of the SDLC flow for JIRA ID `${input:jiraId:Enter JIRA ID}`:
1. Verify we are on a feature branch (not a protected branch) and an approved plan exists.
2. Implement only the approved changes using the relevant domain and secure coding skills.
3. Add comprehensive unit tests (Apex `@TestSetup` + `System.runAs` + bulk + mocks; Jest for LWC).
4. After coding, use `jira_add_comment` (category `changeLog`) with `templates/jira-change-log.md` to log every change vs the JIRA story.
5. Summarize artifacts changed and hand off to verification (`/sdlc-verify`).
