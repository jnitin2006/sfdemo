---
applyTo: "**/*.cls,**/*.trigger"
---
# Apex Coding & Security Rules

- Always declare explicit sharing (`with sharing` or `inherited sharing`). Use `without sharing` ONLY with written justification in a class header comment and approved plan.
- Keep triggers logic-free: one trigger per sObject delegating to an existing or project-standard trigger handler framework.
- Bulkify everything: zero SOQL, SOSL, DML, or callouts inside loops.
- Enforce CRUD/FLS on user-facing operations using `WITH USER_MODE`, `AccessLevel.USER_MODE`, or `Security.stripInaccessible(...)`.
- Never concatenate untrusted input into dynamic SOQL/SOSL; use bind variables (`:var`), allow-lists for dynamic field/object names, and `String.escapeSingleQuotes(...)`.
- Never hardcode Salesforce Record IDs, URLs, credentials, or secrets. Use Custom Metadata Types, Named Credentials, and `Schema.Describe` / `DeveloperName`.
- Use explicit exception handling with meaningful context (never swallow exceptions with empty `catch {}` blocks).
- Pair every production class/trigger change with comprehensive unit tests (`@TestSetup`, `System.Assert.*`, positive/negative/bulk/`System.runAs` permission tests, mocks for callouts).
- Respect naming conventions and API version from `sdlc.config.json`.
- In `brownfield` mode, reuse existing selector/service/domain/utility classes before creating new ones; avoid unrelated refactors.
