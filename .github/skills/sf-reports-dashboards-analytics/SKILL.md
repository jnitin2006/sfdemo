---
name: sf-reports-dashboards-analytics
description: Use when creating or configuring Salesforce Custom Report Types, Reports, Dashboards, report folder sharing, CRM Analytics (Wave/Tableau CRM), or Tableau Next assets.
---

# Reports, Dashboards & Analytics Governance

## 1. Custom Report Types (CRT)
- Check existing standard and custom Report Types before creating duplicates.
- Use descriptive names/categories reflecting the exact join (`Accounts with or without Cases`).
- Explicitly curate section layouts — remove obsolete/internal system fields and keep naming business-friendly.
- Remember: in `brownfield` orgs, newly added Custom Fields may not auto-appear in existing CRTs — update the CRT XML when AC requires reporting!

## 2. Reports & Dashboards
- Enforce **Report/Dashboard Folder Sharing** via Roles/Public Groups (avoid placing sensitive reports in Unfiled or broadly shared folders).
- Optimize report performance: filter by indexed date ranges (`CreatedDate`, `CloseDate`), avoid broad cross-filters or `OR` logic on huge LDV objects, limit summary formulas.
- Set Dashboard **Running User** deliberately:
  - *Dynamic Dashboard* ("Run as logged-in user") for strict record-level privacy compliance.
  - *Specified Running User* ONLY for intentionally aggregated executive metrics (never expose drill-down PII!).
- Remember dynamic dashboard org limits (edition-dependent).

## 3. CRM Analytics & Tableau Next
- Reuse existing Datasets/Recipes/Data Sync objects before creating redundant pipelines.
- Enforce **Security Predicates** on datasets matching Salesforce sharing/OWD so analytics never bypass record visibility!
- Schedule Data Sync/Recipes off-peak and monitor row/storage limits.
- Keep asset API names, folder structures, and Wave/Tableau Next JSON definitions clean and version-controlled.

## 4. Verification Checklist
- [ ] Folder sharing enforces least privilege
- [ ] Running user / Security Predicate respects sharing rules
- [ ] Filters are selective enough to avoid report timeouts
- [ ] New story fields added to relevant CRTs when required by AC
