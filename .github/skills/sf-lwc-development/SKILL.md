---
name: sf-lwc-development
description: Use when building, updating, or testing Lightning Web Components (LWC), HTML/CSS/SLDS templates, Lightning Data Service / GraphQL adapters, LMS communication, and Jest unit tests.
---

# Lightning Web Components (LWC) Development Standards

## 1. Data Access Preference Order
1. **Lightning Base Components** (`lightning-record-form`, `lightning-record-view-form`, `lightning-datatable`)
2. **Lightning Data Service (LDS)** (`@wire(getRecord)`, `createRecord`, `updateRecord`, `deleteRecord`, `getObjectInfo`, `getPicklistValues`)
3. **GraphQL Wire Adapter** (`lightning/uiGraphQLApi`) for flexible multi-object read queries without Apex
4. **Custom Apex** (`@AuraEnabled(cacheable=true)` for reads; imperative for DML/complex actions) — only when LDS/GraphQL cannot fulfill the requirement

Always call `refreshApex` or `notifyRecordUpdateAvailable` appropriately so caches stay consistent after mutations.

## 2. Component Architecture & Communication
- Follow container/presentational split: smart parent handles data/wire calls; small child components render UI and emit events.
- Child → Parent: `this.dispatchEvent(new CustomEvent('recordselected', { detail: { id } }))` (avoid `composed: true` unless intentionally crossing shadow boundaries).
- Unrelated components on same page: **Lightning Message Service (LMS)** with a documented `.messageChannel-meta.xml`.
- Keep `@api` properties minimal, treat them as immutable inside the child, and validate inputs defensively.
- Expose only needed `<targets>` and `<targetConfigs>` in `*.js-meta.xml` with `apiVersion` matching `sdlc.config.json`.

## 3. UX, SLDS & Accessibility (a11y)
- Use **SLDS utility classes & styling hooks** (`--slds-c-*`) — avoid brittle custom overrides of internal base component DOM.
- Always handle all 4 UI states: **loading** (`lightning-spinner`), **empty**, **error** (parsed safely via a shared `reduceErrors` helper), and **populated**.
- Use semantic HTML, explicit `<label>` / `aria-label`, `aria-live` for dynamic updates, keyboard focus handling, and proper color contrast.
- Internationalize user-facing labels via `@salesforce/label/c.<LabelName>` — never hardcode strings that should be configurable.

## 4. Jest Unit Testing
- Place tests under `force-app/main/default/lwc/<component>/__tests__/<component>.test.js`.
- Cover: initial render, wire data emission, wire error handling, imperative Apex success/error, user input & dispatched events, conditional DOM branches, and accessibility attributes.
- Clean up DOM in `afterEach` (`while (document.body.firstChild) document.body.removeChild(...)`).
- Never leave `console.log` statements or dead commented-out markup.
