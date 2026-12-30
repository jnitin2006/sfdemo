---
name: sf-org-reuse-discovery
description: Use before proposing any implementation plan to scan the Salesforce repository and connected org for reusable Apex classes, LWCs, Flows, Objects, Fields, Custom Metadata, Custom Labels, and Permission Sets.
---

# Salesforce Org & Repo Reuse Discovery

Core SDLC rule: **Reuse before new.** Never propose creating a new Apex utility, field, label, Flow, LWC, or Permission Set until you prove no suitable asset already exists.

## 1. Run Automated Repo Scan First
Execute the reusable inventory script (PowerShell 7):
```powershell
pwsh -File scripts/Scan-SalesforceReuse.ps1 -OutputFormat json
```
If PowerShell is unavailable, search `salesforce.sourcePaths` across every metadata category (Apex, triggers, LWC, Aura, Flows, objects/fields, CMDT, labels, Permission Sets).

## 2. What to Inventory (Checklist)
| Category | Look For | Typical Reuse Opportunity |
|----------|----------|---------------------------|
| Apex Classes | `*Service`, `*Selector`, `*Domain`, `*Helper`, `*Util`, `*Handler`, `*Logger`, `*TestDataFactory` | Reuse method, add overload, or extend service layer |
| Apex Triggers | Triggers on impacted sObject(s) | Add handler method — **never add a second trigger** |
| LWCs / Aura | Shared modals, lookups, tables, spinners, toast/error utilities, LMS channels | Compose/extend existing component |
| Flows | Subflows, Autolaunched Flows, Invocable Apex actions, Record-Triggered Flows | Call existing Subflow or add decision branch |
| Data Model | Custom Objects, Fields, Global Value Sets, Record Types | Reuse existing fields/picklists before adding duplicates |
| Config / CMDT | Custom Metadata Types, Custom Settings, Custom Labels, Email Templates | Add CMDT record or reuse label instead of hardcoding |
| Security | Permission Sets, Permission Set Groups, Custom Permissions, Sharing Rules | Add permissions to matching feature Permission Set |
| Integration | Named Credentials, External Credentials, HTTP callout utilities | Reuse auth credential and retry/callout wrapper |

## 3. Optional Read-Only Org Check (When Connected)
When the `featureTarget` stage (or the stage being promoted to) has an `orgAlias` that is authenticated (read-only queries only):
- Query Tooling API or `sf org list metadata` for metadata that may exist in the org but not yet in local source.
- Check `FlowDefinitionView` (active Flows), `ApexTrigger` (active triggers), and `EntityDefinition` / `FieldDefinition` on impacted objects.

## 4. Reuse Matrix Output Format
Include this table in every implementation plan:

| Requirement / Need | Existing Asset Found | Decision (`Reuse` / `Extend` / `New`) | Justification |
|--------------------|----------------------|----------------------------------------|---------------|
| Example: Send error alert | `ErrorLoggerService.log()` | Reuse | Already logs asynchronously via Platform Event |
| Example: Status check | None matching exact SLA | New | No existing SLA helper found in repo or org |

## 5. Red Flags Requiring Escalation
- Duplicate trigger on the same object
- Two services doing similar queries/DML on the same object
- Creating a field whose meaning duplicates an existing field
- Hardcoding a string when a matching Custom Label exists
