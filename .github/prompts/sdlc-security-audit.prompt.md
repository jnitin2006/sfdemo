---
description: Run a standalone Salesforce security, secure coding, secret hygiene, and access management audit.
agent: sf-security-reviewer
---
Run a thorough security & access management review on: `${input:scope:Scope (e.g., changed files, force-app/main/default, or specific feature)}`.

Check sharing, CRUD/FLS (`WITH USER_MODE` / `stripInaccessible`), injection risks, LWC/Aura/VF XSS & LWS compliance, Permission Sets vs Profiles, Guest/Integration user access, Named Credentials, hardcoded secrets/IDs, and run Code Analyzer if available. Report prioritized findings (Blocker/High/Medium/Low) with exact remediation code and a final verdict.
