---
name: sf-apex-development
description: Use when writing, refactoring, or extending Salesforce Apex classes, triggers, trigger handlers, batch/queueable/schedulable async jobs, platform events, or invocable actions.
---

# Salesforce Apex Development Standards

## 1. Architecture & Layering
- **Trigger**: One per sObject. Zero business logic, zero SOQL/DML. Delegate immediately to the trigger handler framework.
- **Trigger Handler**: Handles context routing (`before/after insert/update/delete/undelete`), recursion control, and bypass checks (Custom Permission / CMDT).
- **Selector Layer**: Centralizes SOQL queries, enforces `WITH USER_MODE` (or explicitly documented `SYSTEM_MODE` for trusted system automation), returns typed lists/maps.
- **Domain Layer**: Record-level validation, defaulting, state transitions, and calculations operating on `List<SObject>`.
- **Service Layer**: Multi-object orchestration, transactions, savepoints, outbound callouts, and public entry points for controllers/Flows/integrations.
- **Controller Layer (`@AuraEnabled` / `@RestResource` / `@InvocableMethod`)**: Thin boundary validating inputs, calling Service layer, mapping safe DTOs, and throwing `AuraHandledException` (with user-safe messages).

## 2. Bulkification & Governor Limits
- Assume every trigger, Flow invocable, and service receives **200+ records**.
- Collect IDs into `Set<Id>` first, run **one** SOQL query into `Map<Id, SObject>`, process in memory, perform **one** DML operation per SObject type outside loops.
- Use `Database.insert/update(..., false, AccessLevel.USER_MODE)` when partial success is required; inspect every `Database.SaveResult` for errors.
- Guard expensive loops with `Limits.getQueries()`, `Limits.getCpuTime()`, and `Limits.getHeapSize()` when handling large datasets.
- Use `Static` caching cautiously (avoid stale state across bulk batches or tests).

## 3. Asynchronous Apex Decision Matrix
| Pattern | Best For |
|---------|----------|
| `Queueable` | Chained jobs, complex non-primitive state, callouts (`Database.AllowsCallouts`), modern default over `@future` |
| `Batch Apex` | Processing thousands to millions of records in chunks (`Database.Stateful` only when necessary) |
| `Schedulable` | Recurring cron-triggered work (delegate heavy logic to Batch/Queueable) |
| `Platform Events` | Decoupled event-driven processing, cross-boundary async logging, fire-and-forget integrations |
| `@future` | Legacy/simple primitives only — prefer `Queueable` for new work |

Note: Always attach a `System.Finalizer` to Queueables where failure observability/retry matters.

## 4. Error Handling & Null Safety
- Use safe navigation (`acc?.Parent?.Name`), null checks, and `isEmpty()` before indexing lists.
- Never write empty `catch (Exception e) {}` blocks. Log with context (class, method, record IDs, error message) or rethrow a typed domain exception.
- Use `Database.setSavepoint()` / `Database.rollback(sp)` for multi-DML atomic operations (note: never hold a savepoint across callouts).
- Keep `@InvocableMethod` inputs/outputs bulkified (`List<Request>` → `List<Response>` preserving exact index order!).

## 5. Companion Metadata & Hygiene
- Always create/update matching `.cls-meta.xml` / `.trigger-meta.xml` with `apiVersion` from `sdlc.config.json`.
- Add concise ApexDoc comments (`/** ... */`) on public classes and methods.
- Avoid hardcoded Record IDs, URLs, emails, and magic strings — use constants, CMDT, Labels, or `Schema.Describe`.
