---
name: sf-role-hierarchy-and-sharing-ops
description: Use when configuring or auditing Salesforce Role Hierarchy, Org-Wide Defaults (OWD), Public Groups, Criteria/Owner Sharing Rules, Manual/Apex Sharing, and Permission Set assignment operations.
---

# Role Hierarchy, OWD, Sharing Rules & Assignment Operations

## 1. Org-Wide Defaults (OWD) Design
- Configure **Internal OWD** and **External OWD** independently!
- Default sensitive objects to **`Private`** (or `Public Read Only` when broad read visibility is truly intended).
- External OWD for portals/Experience Cloud must almost always be **`Private`** (never expose internal business records broadly!).
- Enable **Grant Access Using Hierarchies** thoughtfully on custom objects (disable if peers/managers must NOT see sensitive HR/legal/compliance records!).

## 2. Role Hierarchy Best Practices
- Mirror **data visibility reporting lines**, NOT necessarily the full HR org chart (keep hierarchy shallow and clean to limit sharing recalculation overhead!).
- Avoid placing thousands of portal/high-churn users in deep role trees (watch sharing recalculation & ownership skew).

## 3. Sharing Rules & Public Groups
- Prefer **Public Groups** over assigning rules directly to individual roles/users for flexible reuse.
- Use **Owner-based** or **Criteria-based Sharing Rules** only for predictable horizontal sharing needs.
- Remember: criteria-based sharing rules cannot reference formula fields containing cross-object or dynamic values (`TODAY()`, `$User`) — design stored flags carefully.
- For complex dynamic relationships where declarative rules fall short, use **Apex Managed Sharing** (`__Share` objects) with clean recalculation + unit tests (`System.runAs`).

## 4. Permission Set Assignment Operations (`sf` CLI)
```powershell
# Assign a Permission Set to a user in non-prod
sf org assign permset --name Service_Agent_ReadWrite --target-org <alias>

# Assign a Permission Set Group
sf org assign permset --name Finance_Specialist_PSG --target-org <alias>

# Assign to a specific username
sf org assign permset --name Service_Agent_ReadWrite --on-behalf-of user@example.com --target-org <alias>
```
Remember: **Permission Set Assignment metadata is data, not deployable metadata** — document required post-deploy assignments in `templates/pull-request.md`!

## 5. Sharing Recalculation & Security Checklist
- [ ] Internal vs External OWD explicitly checked
- [ ] Defer Sharing Calculations planned for massive bulk updates in production
- [ ] Guest Sharing Rules strictly read-only & narrowly filtered
- [ ] Authorized AND unauthorized personas tested via `System.runAs`
