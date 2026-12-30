# Verification Summary — {{JIRA_ID}}

- **Feature Branch:** `{{FEATURE_BRANCH}}` → PR Target: `{{TARGET_PR_BRANCH}}`
- **Mode:** {{brownfield | greenfield}}
- **Target Org:** {{ORG_ALIAS | (not connected)}}

## 1. Acceptance Criteria Traceability Matrix
| AC | Requirement | Implementation Artifact(s) | Test Evidence | Status |
|----|-------------|---------------------------|---------------|--------|
| AC1 | ... | `...` | `...` | PASS / FAIL / PENDING |

## 2. Verification Checks
| Check | Status | Details |
|-------|--------|---------|
| Git diff scope (no stray files) | PASS / FAIL | ... |
| Org fit & naming conventions | PASS / FAIL | ... |
| Reuse compliance | PASS / FAIL | ... |
| Companion `-meta.xml` & API version | PASS / FAIL | ... |
| Salesforce dry-run deploy | PASS / FAIL / SKIPPED | ... |
| Deploy to stage org (`requireDeploy`) & test level | PASS / PENDING / N/A | ... |
| Apex tests & coverage (≥ {{MIN_COVERAGE}}%) | PASS / FAIL / SKIPPED | ... |
| LWC Jest tests | PASS / FAIL / SKIPPED / N/A | ... |
| Code Analyzer / Static scan | PASS / FAIL / SKIPPED | ... |
| Security & Access gate | PASS / PASS WITH NOTES / BLOCK | ... |
| Secret & ID hygiene scan | PASS / FAIL | ... |

## 3. Security Review Findings
- Blocker / High / Medium / Low findings (or "None").

## 4. Residual Risks & Post-Deploy Steps
- ...

## 5. Next Decision Needed (GATE 4)
- **Changes OK?**
  - **Yes** → I will deploy to the stage org first if the stage requires it, ask you to confirm the commit, then commit explicit files, push `{{FEATURE_BRANCH}}`, open PR to `{{TARGET_PR_BRANCH}}`, and post the PR link to JIRA.
  - **No** → Share your feedback and I will rework, re-log to JIRA, and re-verify.
