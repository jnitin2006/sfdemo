---
name: sf-aura-visualforce-legacy
description: Use in brownfield Salesforce orgs when maintaining, fixing, extending, securing, or incrementally migrating legacy Aura components and Visualforce pages/controllers to LWC.
---

# Legacy Aura & Visualforce Maintenance / Migration

In `brownfield` orgs, Aura and Visualforce remain common. Keep changes **minimal, secure, and backward-compatible**.

## 1. Decision Matrix: Patch vs Wrap vs Rewrite
- **Small bugfix / minor field tweak** → Patch existing Aura/VF cleanly.
- **New UI feature inside an existing Aura page/modal** → Build the new UI as an **LWC** and host it inside the Aura wrapper (strangler pattern).
- **Major redesign / performance or security overhaul** → Propose full migration to LWC (only with Developer approval in the plan!).

## 2. Aura Safeguards
- Do not break existing `aura:attribute` names, types, or `aura:registerEvent` signatures used by parent/external components or App Builder pages.
- Avoid `aura:unescapedHtml` with dynamic/user-controlled values (XSS risk).
- Avoid two-way binding side effects; keep helper functions stateless and clear.
- Always check `response.getState() === 'SUCCESS'` and handle `'ERROR'`/`'INCOMPLETE'` cleanly.
- Never put business logic in client-side controllers or skip server-side CRUD/FLS/sharing checks in `@AuraEnabled` Apex.

## 3. Visualforce Safeguards
- **XSS Prevention**: default Visualforce output encoding is active for `<apex:outputText>` — never use `escape="false"` with untrusted data. Use `JSENCODE()`, `HTMLENCODE()`, `JSINHTMLENCODE()`, or `URLENCODE()` appropriately in merge expressions.
- **CSRF Protection**: avoid executing DML inside a page `action="{!doDml}"` attribute or constructor (GET request mutation risk!).
- **View State**: keep controller state minimal; mark read-only or heavy helper fields `transient` to stay well under the 170 KB view state limit.
- **SOQL / Limits**: use `with sharing`, `WITH USER_MODE`, pagination (`StandardSetController`), and avoid unnecessary remoting loops.
- **Lightning Experience Compatibility**: check SLDS styling, `sforce.one` navigation, and iframe/CSP constraints when embedded in Lightning.

## 4. Migration Checklist (When Approved)
- [ ] Document every Aura attribute, event, Apex method, and VF URL parameter
- [ ] Preserve bookmarks/quick action URLs/redirects during cutover
- [ ] Verify feature parity and `System.runAs` permission behavior
- [ ] Deprecate/remove old component only in a subsequent release after validation
