---
name: sf-integration-development
description: Use when designing or implementing Salesforce inbound/outbound integrations including REST/SOAP callouts, Named Credentials, External Credentials, Platform Events, Change Data Capture, retries, and idempotency.
---

# Salesforce Integration Development Standards

## 1. Authentication & Endpoint Configuration (Zero Hardcoding)
- **Outbound**: Always use **Named Credentials + External Credentials** (OAuth 2.0, JWT, API Key in custom header via Principal parameters, mTLS). Never hardcode base URLs, tokens, or client secrets in Apex, Custom Settings, or Flows.
- **Inbound**: Use **External Client Apps** (preferred over legacy Connected Apps) with minimum OAuth scopes, dedicated **Integration User** license/profile, and least-privilege **Permission Sets**.
- Store non-secret environment knobs (timeouts, retry counts, endpoint paths, feature toggles) in **Custom Metadata Types**.

## 2. Pattern Selection
| Scenario | Preferred Pattern |
|----------|-------------------|
| Real-time request/response UI or sync check | Outbound REST via Named Credential (watch 120s cumulative timeout & concurrent long-running callout limit) |
| Fire-and-forget / async sync after DML | **Platform Events** or `Queueable` (`Database.AllowsCallouts`) — never callout synchronously from a trigger |
| Near real-time data replication to middleware | **Change Data Capture (CDC)** |
| High-volume data load / ETL | **Bulk API 2.0** |
| Inbound custom business transaction | `@RestResource` with DTO validation, idempotency key, and structured HTTP status codes |

## 3. Reliability & Resilience
- **Callout Ordering**: Never perform DML before a callout in the same transaction (`CalloutException: uncommitted work pending`). Run callout first, then DML — or push DML first and publish Platform Event / enqueue `Queueable`.
- **Idempotency**: Include correlation/idempotency keys (`External ID` field + `upsert`) so retries never create duplicate records.
- **Retries & Backoff**: Distinguish transient errors (`429`, `502`, `503`, `504`, timeout) from permanent errors (`400`, `401`, `403`, `404`, validation). Retry only transient errors with bounded max attempts and a `System.Finalizer` or scheduled retry queue.
- **Logging**: Log request correlation ID, endpoint alias (never auth headers!), HTTP status, duration, and sanitized error summary. **Never log PII, bearer tokens, passwords, or raw sensitive payloads.**

## 4. Payload & Contract Safety
- Use strongly typed Apex DTO wrapper classes (avoid fragile nested `Map<String, Object>` casts).
- Validate required fields, lengths, numeric ranges, and allowed enum values on inbound payloads before DML.
- Handle unexpected extra fields gracefully during JSON deserialization.
- Enforce `HttpRequest.setTimeout(...)` explicitly (configured via CMDT).

## 5. Testing Checklist
- [ ] `HttpCalloutMock` covers 200 OK, 400/401/403/404, 500/503, malformed JSON, and timeout exception
- [ ] Idempotency tested (duplicate replay produces no duplicates)
- [ ] Error log created without leaking secrets
- [ ] Named Credential referenced via `callout:<NamedCredentialName>/...`
