# Implementation Plan — {{JIRA_ID}}

- **Story Title:** {{SUMMARY}}
- **Project Mode:** {{brownfield | greenfield}}
- **Feature Branch:** `{{FEATURE_BRANCH}}` (from `{{BASE_BRANCH}}`)
- **Target PR Branch:** `{{TARGET_PR_BRANCH}}`

## 1. Reuse-Before-New Matrix
| Need / Requirement | Existing Asset Found | Decision (`Reuse` / `Extend` / `New`) | Rationale |
|--------------------|----------------------|----------------------------------------|-----------|
| ... | ... | Reuse | ... |

## 2. Declarative vs Programmatic Choice
- Selected approach (Flow / Apex / LWC / Config / Hybrid) and why.

## 3. Proposed File & Metadata Changes
| Action | Type | Path / API Name | Purpose |
|--------|------|-----------------|---------|
| Modify | ApexClass | `...` | ... |
| Create | PermissionSet | `...` | ... |

## 4. Order of Execution, Blast Radius & Legacy Impact
- Existing triggers / Flows / Workflows / Process Builders on impacted objects: ...
- Governor limit / LDV considerations: ...
- Backward compatibility & historical data impact: ...

## 5. Security & Access Design
- **Sharing mode:** `with sharing` / `inherited sharing` / justified `without sharing`
- **CRUD/FLS:** `WITH USER_MODE` / `AccessLevel.USER_MODE` / `Security.stripInaccessible`
- **Access Grants:** Permission Set / PSG changes (NO Profile edits unless approved)
- **Integrations / Secrets:** Named/External Credentials (zero hardcoded secrets/IDs)

## 6. Test Strategy
- Apex unit tests (positive, negative, bulk 200, edge cases, `System.runAs` authorized + unauthorized, mocks)
- Target coverage: ≥ {{MIN_COVERAGE}}%
- LWC Jest tests (if applicable)

## 7. Rollback / Post-Deploy Notes
- Manual steps (if any): ...
- Rollback strategy: ...

## 8. Next Decision Needed (GATE 3)
- **Plan OK?**
  - **Yes** → I will develop the story following this plan.
  - **No** → Share adjustments and I will revise the plan.
