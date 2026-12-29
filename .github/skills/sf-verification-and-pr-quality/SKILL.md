---
name: sf-verification-and-pr-quality
description: Use in Steps 13-17 of the SDLC flow to log changes to JIRA, verify implemented changes against Story/AC/org fit, assemble the developer summary, and prepare a clean Pull Request.
---

# Verification, JIRA Logging & Pull Request Quality

## 1. Log Changes to JIRA (Step 13)
Use `jira_add_comment` with `category: "changeLog"` formatted from `templates/jira-change-log.md`. Include:
- Branch name & base branch
- Summary of approach (and mode: `brownfield` / `greenfield`)
- **Reused items** (showing reuse-before-new compliance)
- **Created / Modified / Deleted** metadata grouped by type
- Mapping to Acceptance Criteria (`AC1`, `AC2`, ...)
- Access/Security notes (Permission Sets, sharing, Named Credentials)

## 2. Verify Changes (Step 14)
Run all applicable checks — **never fabricate results**:
1. **Diff Inspection**: `git_diff` vs `git.baseBranch` — confirm zero stray/unrelated files, zero debug logs, zero secrets.
2. **AC Traceability Matrix**: verify EVERY Acceptance Criterion has implementation + test evidence.
3. **Org Fit Check**:
   - Naming conventions & suffixes match `sdlc.config.json`
   - All companion `-meta.xml` files exist and align with `salesforce.apiVersion`
   - No duplicate trigger/service/field/label introduced
   - Automation order-of-execution & bulkification verified
4. **Org Dry-Run & Tests** (when sandbox connected):
   ```powershell
   pwsh -File scripts/Invoke-SFVerify.ps1 -TestClasses "ClassOneTest,ClassTwoTest"
   ```
   Verify coverage ≥ `salesforce.minimumCodeCoverage`.
5. **Security Gate**: execute `sf-security-audit-compliance` + `sf-secrets-and-env-hygiene`.

## 3. Show Summary & Approval Gate (Steps 15–16)
Present `templates/verification-summary.md` showing:
- Exact status for every check (`PASS` | `FAIL` | `SKIPPED + reason`)
- AC Traceability Matrix
- Security Verdict (`PASS` / `PASS WITH NOTES` / `BLOCK`)
- Residual risks / manual post-deploy steps (e.g., assign Permission Set, populate CMDT/Named Credential in target env)

STOP and ask: **"Changes OK? (Yes → create PR / No → give feedback to rework)"**.

## 4. Create PR (Step 17 — Only After Approval!)
1. Stage **explicit** files only (`git_stage_and_commit` — message from `git.commitMessageTemplate`).
2. Push branch (`git_push_branch`).
3. Check for duplicate open PR (`git_list_pull_requests`).
4. Create PR targeting `git.targetPrBranch` (`git_create_pull_request`) using `templates/pull-request.md`.
5. Post PR link back to JIRA (`jira_add_comment`, category `prCreated`).
6. Transition JIRA status only if `jira.autoTransitionOnPr` is `true` in `sdlc.config.json`.
