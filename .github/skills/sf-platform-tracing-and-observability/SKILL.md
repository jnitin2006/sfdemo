---
name: sf-platform-tracing-and-observability
description: Use when configuring Salesforce observability, structured logging, Event Monitoring, distributed tracing (including Agentforce tracing), correlation IDs, alerting, and runtime telemetry.
---

# Platform Tracing, Logging & Observability

## 1. Correlation IDs & Structured Logging
- Generate or propagate a **Correlation ID** across inbound APIs, triggers, Flows, async Queueables/Platform Events, and outbound callouts.
- Log structured fields via the org's **reusable logging framework** (never raw `System.debug` alone for production support!):
  - Timestamp, severity (`DEBUG`/`INFO`/`WARN`/`ERROR`), component/class/method, correlation ID, record reference (if non-PII), HTTP status/duration, sanitized error summary.
- Publish error logs via **Platform Events** with `Publish After Commit` / `Publish Immediately` intentionally so rollback transactions (`Database.rollback`) **still preserve error logs**!

## 2. PII & Secret Redaction in Logs
- **Never** log bearer tokens, API keys, `Authorization` headers, passwords, SSNs, card numbers, full email bodies, or raw personal payloads.
- Truncate oversized payloads safely to prevent hitting Long Text Area or storage limits.

## 3. Event Monitoring & Distributed Tracing
- Use **Event Monitoring / Transaction Security** where licensed for API anomaly detection, login monitoring, bulk report exports, and Apex execution performance.
- For **Agentforce / AI & multi-step workflows**, enable structured tracing/session logs so prompt/topic/action latencies, error rates, and escalations are observable end-to-end without leaking restricted fields.
- Define actionable **SLOs/alerts** for error-rate spikes, failed async jobs (`AsyncApexJob`), stalled Platform Event triggers, and recurring integration `429`/`5xx` responses.

## 4. Retention & Hygiene
- Establish automated log purging/archival (scheduled Batch Apex or Retention Policy) so custom log objects never quietly exhaust org data storage!
