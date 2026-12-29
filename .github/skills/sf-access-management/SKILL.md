---
name: sf-access-management
description: Use when designing, configuring, or auditing Salesforce access management including Permission Sets, Permission Set Groups, Muting Permission Sets, Profiles, OWD, Role Hierarchy, Sharing Rules, Apex Managed Sharing, Custom Permissions, and Integration/Guest users.
---

# Salesforce Access Management Standards

## 1. The Least-Privilege Architecture (Permission Set-First)
Layer access cleanly from narrowest to broadest:
1. **Base Profile**: Minimal login, IP ranges, password policy, app/license defaults — **do NOT put feature permissions on Profiles**.
2. **Functional Permission Sets**: Small, single-responsibility bundles (e.g., `Invoice_Read`, `Invoice_Manage`, `Invoice_Integration_API`) containing exact Object CRUD, FLS, Apex Classes, Flows, Tabs, Custom Permissions, and CMDT access.
3. **Permission Set Groups (PSG)**: Combine functional Permission Sets by job persona (e.g., `Finance_Specialist_PSG`).
4. **Muting Permission Sets**: Subtract rare excess permissions inside a PSG without cloning the underlying Permission Sets!

> In `brownfield` orgs: preserve legacy Profiles as-is unless explicitly refactoring; deliver ALL new story permissions via **Permission Sets / PSGs**.

## 2. Record-Level Access Model
1. **Organization-Wide Defaults (OWD)**: Start most restrictive (`Private` or `Public Read Only`) for sensitive/external data.
2. **Role Hierarchy**: Grant vertical managerial visibility.
3. **Sharing Rules**: Criteria-based or owner-based horizontal sharing to Public Groups/Roles.
4. **Manual / Team / Territory / Sharing Sets**: Dynamic user- or account-scoped access.
5. **Apex Managed Sharing**: Last resort when declarative sharing cannot express complex dynamic rules (always guard share creation/deletion cleanly and test bulk recalculation!).

## 3. Specialized User Archetypes
- **Integration User**: Dedicated Salesforce Integration license + API-only Permission Set + IP restrictions + zero UI clutter + External Client App pre-authorized only to exact Permission Set.
- **Guest User**: Extreme restriction (see `sf-experience-cloud-config`) — External OWD `Private`, read-only narrowly scoped Guest Sharing Rules, zero `Edit`/`Delete`/`View All`/`Modify All`.
- **Admin / Elevated Ops**: Break-glass / temporary elevated access; avoid giving developers or standard users `Modify All Data`, `View All Data`, `Manage Users`, or `Author Apex` unnecessarily.

## 4. Custom Permissions for Gates & Bypasses
Use **Custom Permissions** (assigned via Permission Sets) for:
- Automation bypasses (`Bypass_Account_Trigger`, `Bypass_Validation_Rules`)
- Sensitive UI/Flow actions (e.g., `Approve_High_Value_Discount`)
- Never check `$Profile.Name` or `$User.Username` in Apex, Flows, or Validation Rules!

## 5. Verification Checklist
- [ ] Zero unnecessary Profile modifications
- [ ] Every new Object/Field/Apex Class/Flow/Tab/CMDT covered by a Permission Set
- [ ] No over-broad `View All` / `Modify All` / `Modify All Data` grants
- [ ] Tested with `System.runAs` for BOTH authorized persona AND unauthorized persona
- [ ] Documented which personas/PSGs receive the new Permission Set
