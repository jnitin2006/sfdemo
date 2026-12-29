---
name: sf-brownfield-implementation
description: Use when working in an existing/brownfield Salesforce org or legacy codebase to safely extend functionality, respect existing automation, prevent regressions, and minimize blast radius.
---

# Brownfield Salesforce Implementation Guide

Apply when `project.mode` is `"brownfield"` in `sdlc.config.json`. Existing orgs contain live business logic, legacy automation, integrations, and historical data — **stability and reuse come before elegance**.

## 1. Before Changing Anything: Org Reality Check
1. **Source-vs-Org Drift**: Check whether local git matches the target sandbox for the impacted metadata before planning edits (especially Flows, Layouts, FlexiPages, Permission Sets, Validation Rules).
2. **Map Active Automation on Impacted Object(s)**:
   - Apex Triggers (watch for **multiple triggers** on the same sObject — order is non-deterministic!)
   - Record-Triggered Flows (Before-Save, After-Save, Trigger Order field)
   - Legacy Workflow Rules & Process Builders (still fire and trigger Apex/Flows!)
   - Validation Rules, Duplicate Rules, Assignment/Escalation/Auto-Response Rules
   - Managed package triggers/automation that consume CPU/SOQL/DML budget
3. **Check Existing Integrations & Consumers**:
   - Do external systems reference field API names, picklist API values, Record Type DeveloperNames, or REST/SOAP endpoints? **Never rename or delete them blindly.**
4. **Assess Security Model As-Is**:
   - Note whether the org relies on legacy Profiles or modern Permission Sets. For NEW functionality, grant access via **new or existing Permission Sets** without bloating legacy Profiles.

## 2. Minimal Blast-Radius Principles
- **Reuse before extending; extend before creating.**
- **Follow the existing framework** (even if imperfect) rather than introducing a competing trigger framework or second logging framework for a single story.
- **Avoid unrelated refactoring**: do not reformat untouched methods, rename legacy variables, or rewrite working classes unless requested.
- **Backward compatibility**: add optional parameters/overloads rather than breaking existing public method signatures or `@AuraEnabled` contracts.
- **Coexistence / Strangler pattern**: when replacing legacy Aura/VF/Workflow/Process Builder logic, isolate new logic behind a Custom Metadata feature toggle when risk is high, enabling instant rollback.

## 3. Data & Migration Safety
- Consider existing records that do NOT satisfy new Validation Rules or required fields.
- Guard new logic against historical nulls, inactive users, and legacy picklist values.
- Assess governor limits cumulatively across ALL existing automation on the object (test with 200-record bulk DML!).

## 4. Regression & Verification Checklist
- [ ] All existing triggers, Flows, Workflows, and Process Builders on impacted objects reviewed
- [ ] No breaking renames/deletions of API names, picklist values, or public signatures
- [ ] Minimal git diff — zero unrelated file churn
- [ ] Existing tests on impacted classes/objects still pass alongside new tests
- [ ] Source-vs-org drift flagged if target sandbox differs from branch
- [ ] Rollback plan documented (re-toggle CMDT flag, revert PR, or data backout)
