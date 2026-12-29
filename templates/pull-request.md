## Summary
Implements **{{JIRA_ID}}**: {{SUMMARY}}

- **Mode:** {{brownfield | greenfield}}
- **Source Branch:** `{{FEATURE_BRANCH}}`
- **Target Branch:** `{{TARGET_PR_BRANCH}}`

## Reuse Before New
- **Reused:** ...
- **Extended:** ...
- **Created New (justified):** ...

## Changes Overview
| Action | Type | Path / Component | AC |
|--------|------|------------------|----|
| ... | ... | `...` | AC1 |

## Verification Evidence
- Dry-run deploy: `PASS / SKIPPED (reason)`
- Apex tests & coverage: `...`
- LWC Jest tests: `...`
- Static analysis (`sf code-analyzer`): `...`
- Security & access verdict: `PASS / PASS WITH NOTES`

## Security & Access Impact
- Sharing & CRUD/FLS: ...
- Permission Sets / PSGs: ...
- Named Credentials / Secrets check: Clean (no secrets/hardcoded IDs)

## Post-Deploy / Manual Steps
- [ ] Assign Permission Set(s) if applicable
- [ ] Populate CMDT / Named Credential values in target environment if applicable
- [ ] Review rollback notes if brownfield high-risk automation
