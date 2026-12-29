---
name: sf-secrets-and-env-hygiene
description: Use when configuring developer workstations, MCP servers, CI/CD, Salesforce CLI auth, Git commits, or reviewing diffs for accidentally exposed credentials, tokens, private keys, or environment files.
---

# Secrets & Per-User Environment Hygiene

Every developer in this Agentic SDLC uses **their own individual credentials** for Salesforce, Jira, and Git — never shared team tokens, never committed files.

## 1. Where Credentials Belong
| System | Approved Storage | Forbidden |
|--------|-----------------|-----------|
| **JIRA** (`JIRA_API_TOKEN`, `JIRA_EMAIL`) | VS Code Secret Storage (`${input:...}` in `.vscode/mcp.json`), OS env var, or git-ignored `.env` | Hardcoding in `sdlc.config.json`, `mcp.json`, scripts, docs, or chat commits |
| **GIT** (`GIT_TOKEN`) | VS Code Secret Storage (`${input:...}`), Git Credential Manager (GCM), OS env var, or git-ignored `.env` | Embedding tokens in remote URLs (`https://token@host/...`), committing `.env` |
| **Salesforce CLI** | `sf org login web` (OS-managed encrypted auth storage per user) | Committing `.sfdx/`, `.sf/`, `authurl.txt`, or `sfdx-auth*.json` |
| **Org Integrations** | Named Credentials + External Credentials inside Salesforce | Storing keys in Apex, CMDT, Custom Labels, or unprotected Custom Settings |

## 2. Pre-Commit Secret Hygiene Checks
Before every commit and PR:
- Confirm `.gitignore` excludes `.env`, `*.key`, `*.pem`, `*.pfx`, `.sf/`, `.sfdx/`, `authurl.txt`, `sfdx-auth*.json`.
- Stage **explicit file paths** (never blind `git add -A` or `git add .`).
- Scan staged diff for patterns: `ATATT` (Atlassian token), `ghp_`/`github_pat_`, `glpat-`, `AKIA`, `BEGIN.*PRIVATE KEY`, `Bearer `, `00D`+session IDs, `password=`, `client_secret`.
- Run `python scripts/validate_config.py` (when Python 3 is available) for automated hygiene verification.

## 3. Incident Response (If a Secret Leaks)
1. **Revoke & rotate the credential immediately** in Jira / Git / Salesforce (do NOT merely delete it in a follow-up commit!).
2. Notify security/team lead if pushed to a shared remote.
3. Scrub from git history only with explicit team coordination (`git filter-repo`).
