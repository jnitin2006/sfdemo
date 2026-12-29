---
description: Start the end-to-end Salesforce Agentic SDLC flow from a JIRA ID (following every gate in the workflow diagram).
agent: sf-sdlc-orchestrator
---
Start (or resume) the full Salesforce Agentic SDLC workflow for JIRA ID: `${input:jiraId:Enter JIRA Story/Task ID (e.g., SFDC-123)}`.

1. Read `sdlc.config.json` and check `.sdlc/state/current-story.json` if resuming an existing story.
2. Execute Step 2–3: Call `jira_get_issue` and `jira_get_comments`, analyse requirements & Acceptance Criteria against the repository/org, and produce `templates/doubt-report.md`.
3. Stop at **Decision Gate 1 (Open questions?)** — clearly tell me whether open questions exist or confirm NONE, and wait for my instruction before pulling any branch.
