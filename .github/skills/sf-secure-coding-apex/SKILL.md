---
name: sf-secure-coding-apex
description: Use when writing, reviewing, or hardening Apex code for OWASP and Salesforce Security Review compliance including SOQL/SOSL injection, CRUD/FLS, sharing, XSS, CSRF, open redirects, crypto, and secrets.
---

# Secure Coding Standards — Apex

## 1. Sharing Enforcement
- Always declare `with sharing` (default for user-facing classes/controllers) or `inherited sharing` (default for reusable services/selectors/utilities).
- **Never** leave sharing unspecified (omitting the keyword defaults to `without sharing` when invoked as top-level!).
- Use `without sharing` ONLY for narrow, explicitly justified system operations (document WHY in header comment + approved plan; isolate in a small helper class rather than widening an entire controller!).

## 2. CRUD & FLS Enforcement
- **SOQL**: Use `WITH USER_MODE` (modern preferred approach) on user-facing queries.
- **DML**: Use `Database.insert(list, false, AccessLevel.USER_MODE)` / `insert as user` / `update as user` / `delete as user`.
- **Fallback / Partial Sanitization**: `SObjectAccessDecision dec = Security.stripInaccessible(AccessType.READABLE, records);` (or `CREATABLE`/`UPDATABLE`).
- **Pre-checks**: Verify `Schema.sObjectType.<Obj>.isAccessible()` / `isCreateable()` / `isUpdateable()` / `isDeletable()` when building custom flows/DTOs.

## 3. Injection Prevention
- **SOQL Injection**: Always use bind variables (`:var`). For dynamic queries:
  - Prefer `Database.queryWithBinds(soql, bindMap, AccessLevel.USER_MODE)`.
  - Escape literal string inputs with `String.escapeSingleQuotes(input)`.
  - Validate dynamic object/field names/sort directions (`ASC`/`DESC`) strictly against `Schema` describe maps or explicit allow-lists!
- **SOSL Injection**: Escape special SOSL characters (`\ ? & | ! { } [ ] ( ) ^ ~ * : " ' + -`) and quotes before constructing dynamic `FIND`.
- **IDOR (Insecure Direct Object Reference)**: Never trust client-passed `recordId` values blindly — re-query in `with sharing` + `USER_MODE` to verify ownership/access before mutating.

## 4. Cryptography, Redirects & Error Exposure
- Use `Crypto.generateAesKey(256)` and `Crypto.encryptWithManagedIV` / `decryptWithManagedIV` — never weak hashes (`MD5`/`SHA1`) for secrets or custom XOR/Base64 "encryption".
- Use `Crypto.getRandomInteger()` / `getRandomLong()` for tokens/codes (never `Math.random()`).
- Validate redirect URLs (`PageReference`) to allow only relative paths or explicitly allow-listed hosts (prevent Open Redirect).
- Never return raw exception stack traces, SOQL queries, or internal config/secrets in `@AuraEnabled` or `@RestResource` error responses.

## 5. Secrets & Hardcoded Identifiers
- Zero API keys, passwords, bearer tokens, private keys, or webhook secrets in Apex, Custom Labels, or non-protected Custom Settings. Use **Named Credentials + External Credentials**.
- Zero hardcoded Salesforce Record IDs (15/18-char strings) — query by `DeveloperName` / `External ID` / Custom Metadata.
