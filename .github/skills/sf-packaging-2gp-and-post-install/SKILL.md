---
name: sf-packaging-2gp-and-post-install
description: Use when building Salesforce Unlocked or Managed Second-Generation Packages (2GP), planning 1GP-to-2GP conversion/migration, configuring push upgrades, or authoring InstallHandler post-install scripts.
---

# Salesforce 2GP Packaging, Migration & Post-Install Scripts

## 1. Package Type Selection
| Type | Best For | Key Consideration |
|------|----------|-------------------|
| **Unlocked Package (2GP)** | Internal enterprise orgs modularizing metadata across domains | Clean upgrades/versioning, no namespace required (optional) |
| **Managed Package (2GP)** | ISV / AppExchange apps or strict IP protection | Namespace required, strict backward-compatibility & security review rules |

## 2. 2GP Architecture Rules
- Keep package boundaries cohesive with **minimal circular dependencies** between packages (`dependencies` list in `sfdx-project.json`).
- Use explicit `ancestorId` / `ancestorVersion` for Managed 2GP patch/minor lineage.
- Remember **backward compatibility** for released global/public interfaces, SObject fields, and picklist API values — never remove/change released signatures in a way that breaks subscribers!
- Keep the Dev Hub alias in each developer's local `sf` config (`sf config set target-dev-hub`), never hardcoded.

## 3. 1GP → 2GP Conversion & Subscriber Migration Planning
1. Audit 1GP dependencies, global components, deprecated metadata, and subscriber customizations.
2. Inventory metadata incompatibility gaps before conversion.
3. Author a phased **Subscriber Migration Plan**: backup, pre-checks, package upgrade window, data/config verification, and rollback/contingency criteria.
4. Validate in a fresh scratch org AND a representative brownfield-style sandbox before production rollout.

## 4. Push Upgrades & `InstallHandler` Post-Install Scripts
- Design `global class PostInstallScript implements InstallHandler` to be:
  - **Idempotent** (safe to run on both fresh install AND upgrade: inspect `context.previousVersion()`!).
  - **Bulk-safe & fault-tolerant** (catch/handle unexpected subscriber data differences gracefully without blocking installs unnecessarily!).
  - **Zero synchronous callouts** inside `onInstall` (enqueue async job if needed, mindful of subscriber limits).
- Always cover fresh install (`null` previousVersion) AND upgrade paths using `Test.testInstall(...)` in unit tests!
- Plan **push upgrades** in waves (pilot/internal orgs → early adopters → general population) with telemetry monitoring between waves.
