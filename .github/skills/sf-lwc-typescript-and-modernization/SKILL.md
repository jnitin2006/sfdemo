---
name: sf-lwc-typescript-and-modernization
description: Use when migrating LWC components to TypeScript, converting legacy Aura/Visualforce/widgets into modern LWCs, assessing widget complexity, or adding LWC runtime observability.
---

# LWC TypeScript, Modernization & Runtime Observability

## 1. TypeScript in LWC
- Introduce TypeScript incrementally in `greenfield` projects or well-scoped `brownfield` refactors when the repo configures `tsconfig.json` and `@salesforce/eslint-config-lwc` TS support.
- Strongly type `@api` inputs, wire payload interfaces, Apex DTO shapes, and `CustomEvent<MyDetail>` payloads — avoid `any`!
- Keep pure transformation/validation helpers in typed utility modules for clean Jest unit testing.

## 2. Legacy Component / Widget Modernization Assessment
Before migrating any legacy Aura component, VF widget, or third-party embed to LWC, score:
1. **Dependencies**: Apex controllers, Aura events, LDS usage, static resources, DOM/jQuery libraries.
2. **Placement Surface**: Lightning Record/App/Home Page, Quick Action, Experience Cloud, Utility Bar, Mobile.
3. **Security & Performance Gains**: XSS/DOM risks eliminated, LDS/GraphQL adoption, bundle size reduction.
4. **Effort & Risk**: *Low* (self-contained display) | *Medium* (forms/events/Apex) | *High* (complex cross-component Aura/VF state).

## 3. Incremental Migration Strategy
- Migrate **leaf components first**, wrapping new LWCs inside legacy Aura shells if full page cutover is too risky.
- Maintain identical public attribute/event contracts until every consumer switches over.
- Add characterization Jest tests (and Apex tests) capturing existing behavior **before** refactoring.

## 4. LWC Runtime Observability
- Guard error boundaries cleanly in `errorCallback(error, stack)` on container components.
- Forward sanitized client errors (component name, action, error code — **zero PII/secrets!**) to an Apex/Platform Event logging endpoint only when configured, with client-side rate limiting/throttling to avoid spamming the server.
- Never rely on `console.log` in production components.
