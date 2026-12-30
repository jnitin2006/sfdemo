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
1. **Diff Inspection**: `git_diff` vs `pipeline.baseBranch` — confirm zero stray/unrelated files, zero debug logs, zero secrets.
2. **AC Traceability Matrix**: verify EVERY Acceptance Criterion has implementation + test evidence.
3. **Org Fit Check**:
   - Naming conventions & suffixes match `sdlc.config.json`
   - All companion `-meta.xml` files exist and align with `salesforce.apiVersion`
   - No duplicate trigger/service/field/label introduced
   - Automation order-of-execution & bulkification verified
4. **Org Dry-Run & Tests** (against the `pipeline.featureTarget` stage org; reported as SKIPPED when the stage has no org):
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
1. If the `pipeline.featureTarget` stage has an `orgAlias` (and `requireDeploy` is not `false`), deploy first: `pwsh -File scripts/Invoke-SFVerify.ps1 -Deploy`. Commit/push are refused until a successful deploy of the current source is recorded.
2. Ask the Developer to confirm the commit, then stage **explicit** files only (`git_stage_and_commit` — message from `git.commitMessageTemplate`).
3. Push branch (`git_push_branch`).
4. Check for duplicate open PR (`git_list_pull_requests`).
5. Create the PR to `pipeline.featureTarget` (`git_create_pull_request`) using `templates/pull-request.md`. Never merge.
6. Post PR link back to JIRA (`jira_add_comment`, category `prCreated`). Leave Jira status transitions to the Developer.

Release promotion to later stages (e.g. `qa` → `main`) uses the `/sdlc-release` flow, not this step.
