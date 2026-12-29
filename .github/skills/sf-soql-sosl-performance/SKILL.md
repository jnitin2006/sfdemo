---
name: sf-soql-sosl-performance
description: Use when authoring, optimizing, or reviewing SOQL/SOSL queries, handling Large Data Volumes (LDV), query selectivity, governor limits, heap/CPU usage, and query injection safety.
---

# SOQL, SOSL & Performance Optimization

## 1. Selectivity & Large Data Volumes (LDV)
For objects that may exceed 200k+ records (Account, Contact, Case, Opportunity, Tasks, custom logs):
- Filter on **indexed fields** first (`Id`, `Name`, `OwnerId`, `CreatedDate`, `SystemModstamp`, `RecordTypeId`, Lookup/Master-Detail IDs, `External ID`, `Unique`, or custom indexed fields).
- Avoid non-selective operators: leading wildcards (`LIKE '%foo'`), negative filters (`!=`, `NOT IN`, `NOT LIKE`), unindexed formula fields, and filtering on `NULL` across huge tables.
- Validate selectivity using Developer Console Query Plan or `sf data query --use-tooling-api` / Query Plan REST endpoint (`leadingOperationType`: aim for `Index`, avoid `TableScan`!).

## 2. Query Efficiency & Governor Safety
- Query **only the fields you actually need** (avoid bloated `SELECT *`-style field lists that waste heap and trigger unnecessary FLS errors).
- Use **`LIMIT`** on defensive queries and **`SOQL for loops`** (`for (List<Account> batch : [SELECT ...])`) when iterating > 50k or heavy records to keep heap low.
- Use **parent-to-child subqueries** and **child-to-parent dot notation** instead of chained nested loops.
- Use **Aggregate SOQL** (`COUNT()`, `SUM()`, `GROUP BY`) instead of loading thousands of rows into Apex to count/sum them.
- For full-text search across multiple objects/fields, use **SOSL** (`FIND ... IN ALL FIELDS RETURNING ...`) rather than chained `LIKE` clauses.
- Move query calls into the project's **Selector** class — avoid repeating identical queries across methods in the same transaction.

## 3. Security & Mode
- Default to **`WITH USER_MODE`** on user-facing queries (enforces CRUD, FLS, and sharing cleanly in a single clause!).
- When using `WITH SYSTEM_MODE` for trusted background automation, document the reason explicitly in a code comment and ensure caller authorization is verified.
- Always use **bind variables** (`WHERE Status__c = :status`). For dynamic `Database.query` with variable field/object names: validate identifiers against `Schema.getGlobalDescribe()` / allow-lists, and escape string literals with `String.escapeSingleQuotes(...)`. Note `Database.queryWithBinds(..., AccessLevel.USER_MODE)` for safe dynamic queries!

## 4. Checklist
- [ ] Zero queries inside loops
- [ ] Indexed selective `WHERE` filters for LDV objects
- [ ] Minimal field selection + explicit `LIMIT` where bounded
- [ ] `WITH USER_MODE` (or justified `SYSTEM_MODE`) applied
- [ ] Zero unescaped dynamic string concatenation
