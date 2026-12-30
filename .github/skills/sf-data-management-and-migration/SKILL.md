---
name: sf-data-management-and-migration
description: Use when importing, exporting, seeding, upserting, deleting, or migrating Salesforce records using sf data CLI, data tree plans, External IDs, or Bulk API 2.0.
---

# Salesforce Data Management & Migration

## 1. Safety First
- Verify the target org alias is **NOT** in `salesforce.protectedOrgAliases` before any insert/update/upsert/delete!
- Always export a backup CSV/JSON before running bulk updates or deletes in shared sandboxes.
- Never commit real customer PII or production CSV extracts to Git (store temp files in `.sdlc/cache/`).

## 2. Tool Selection
| Volume / Scenario | Recommended Tool |
|-------------------|------------------|
| Small relational test dataset (< 200 records) | `sf data export tree` / `sf data import tree` with plan JSON |
| Single-record quick check or tweak | `sf data get/create/update/delete record` |
| Medium/Large migration (1k – millions of rows) | **Bulk API 2.0** (`sf data import bulk`, `sf data upsert bulk`, `sf data export bulk`) |
| Idempotent re-runnable loads | `upsert` using an **External ID** field |

## 3. Common `sf data` Commands
```powershell
# Export relational tree for scratch org / sandbox seeding
sf data export tree --query "SELECT Name, (SELECT FirstName, LastName FROM Contacts) FROM Account LIMIT 50" --plan --output-dir data/seed --target-org <alias>

# Import relational tree plan
sf data import tree --plan data/seed/Account-Contact-plan.json --target-org <alias>

# Bulk API 2.0 upsert (idempotent via External ID)
sf data upsert bulk --sobject Account --file data/accounts.csv --external-id External_Key__c --target-org <alias> --wait 20

# Bulk API 2.0 query export
sf data export bulk --query "SELECT Id, Name, External_Key__c FROM Account" --output-file .sdlc/cache/accounts.csv --result-format csv --target-org <alias> --wait 20
```

## 4. Migration Hygiene
- Disable/bypass non-essential triggers, Flows, and Validation Rules intentionally via **Custom Permission bypasses** during huge historical loads (document exact post-load reconciliation!).
- Preserve parent-before-child load order; avoid assigning millions of child rows to a single owner/parent (ownership/lookup skew).
- Validate row counts, null/encoding issues (UTF-8), date/timezones (ISO-8601 UTC), and picklist API values in a dry/small batch first.
