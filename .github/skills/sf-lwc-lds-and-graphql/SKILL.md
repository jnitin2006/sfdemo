---
name: sf-lwc-lds-and-graphql
description: Use when designing LWC data requirements, implementing Lightning Data Service (uiRecordApi, uiObjectInfoApi, uiRelatedListApi), GraphQL Wire Adapter queries, pagination, or cache synchronization.
---

# Lightning Data Service (LDS) & GraphQL Wire Adapter

## 1. Translate Product Requirements Into LDS/GraphQL First
Before writing ANY `@AuraEnabled` Apex query, check whether the requirement can be met declaratively via LDS or GraphQL (zero Apex, automatic CRUD/FLS/sharing, shared client cache!):
- Single record read/create/update/delete → **`lightning/uiRecordApi`** (`getRecord`, `createRecord`, `updateRecord`, `deleteRecord`)
- Object schema, record types, picklist values → **`lightning/uiObjectInfoApi`**
- Related lists → **`lightning/uiRelatedListApi`**
- Filtered, sorted, multi-object reads or cursor pagination → **`lightning/uiGraphQLApi`**

Use custom Apex ONLY for complex aggregations, multi-object atomic transactions, callouts, or unsupported objects/operators.

## 2. GraphQL Wire Adapter Best Practices
- Always declare **reactive `$variables`** cleanly in a getter returning `{ variables: { ... } }` (guard against `undefined` so query skips until required IDs arrive!).
- Query **only required fields** (`field { value displayValue }`) — never over-fetch.
- Use cursor-based pagination (`first`, `after`, `pageInfo { hasNextPage endCursor }`) for lists instead of unbounded queries.
- Handle **`errors` AND `data`** cleanly in every wired handler.
- Remember offline-briefcase priming compatibility if the component targets Salesforce Mobile!

## 3. Cache Consistency
- After LDS mutations, LDS auto-notifies bound components.
- After **imperative Apex DML**, call **`notifyRecordUpdateAvailable([{ recordId }])`** so sibling LDS components refresh automatically!
- For `@wire(apexMethod)` caches, invoke **`refreshApex(this.wiredResult)`** using the stored wire *result object* (NOT destructured `{ data, error }`).
- Avoid chaining redundant imperative reads when one reactive wire suffices.
