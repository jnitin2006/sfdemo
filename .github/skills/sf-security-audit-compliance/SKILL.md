---
name: sf-security-audit-compliance
description: Use as the mandatory pre-PR security review gate to run static analysis (Salesforce Code Analyzer / PMD), classify vulnerabilities, verify compliance/PII controls, and issue a PASS/BLOCK verdict.
---

# Security Audit & Pre-PR Compliance Gate

Run this gate during Step 14 (**Verify Changes**) or via `/sdlc-security-audit` before opening any Pull Request.

## 1. Automated Static Analysis (If Installed)
```powershell
sf code-analyzer run --target force-app/main/default --view detail
```
(Or scope strictly to changed files for fast feedback in `brownfield` repos!)
Read `salesforce.codeAnalyzer.failOnSeverity` from `sdlc.config.json` (default `2` = High/Critical).

## 2. Manual Risk Review Checklist
| Domain | Check | Blocker? |
|--------|-------|----------|
| Secrets | No tokens, passwords, keys, `.env`, or auth URLs in diff | **YES (Blocker)** |
| Sharing | Explicit `with sharing` / `inherited sharing`; justified `without sharing` | **YES (if missing on controller)** |
| CRUD/FLS | `WITH USER_MODE` / `AccessLevel.USER_MODE` / `stripInaccessible` | **YES (High)** |
| Injection | No unescaped dynamic SOQL/SOSL or unsafe DOM `innerHTML` | **YES (Blocker)** |
| Access | Permission Set-first; no unauthorized Profile bloat or `Modify All Data` | **YES (High)** |
| Guest / External | No IDOR, enumeration, or write access on Guest Profiles | **YES (Blocker)** |
| Integrations | Named/External Credentials used; no hardcoded endpoints/secrets | **YES (High)** |
| PII / Logging | No PII, tokens, or raw sensitive payloads logged in Apex or `console.log` | **YES (High)** |
| Hardcoded IDs | No 15/18-char Salesforce Record IDs in code/Flows/VR | Medium / High |
| Data Classification | New sensitive fields tagged with appropriate Compliance/PII metadata | Medium |

## 3. Finding Classification & Verdict
- **BLOCK**: Any unresolved Blocker or High (severity ≤ `failOnSeverity`) finding. Must return to **Develop Story** to remediate before PR.
- **PASS WITH NOTES**: Only Medium/Low/Info findings with documented risk acceptance or follow-up JIRA ticket.
- **PASS**: Zero Blocker/High findings; static scan clean or explicitly documented as unavailable on workstation.

## 4. Audit Report Format
For each finding include: `Severity | File:Line | Rule/Category | Risk | Exact Fix`.
Never mark a skipped check as "Passed" — explicitly mark it **"SKIPPED (reason)"**.
