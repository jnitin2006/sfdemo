---
name: sf-data360-and-models-api
description: Use when integrating Salesforce Data Cloud / Data 360 (Data Kits, Data Space access, context packs, code extensions, ACE agents/telemetry) or configuring Einstein Models API.
---

# Data 360 (Data Cloud) & Models API Integration

## 1. Data Spaces & Least-Privilege Access
- Treat **Data Spaces** as hard security boundaries separating regions, brands, or regulated business units.
- Grant Data Space and DMO/DLO access strictly through **Permission Sets** matching exact persona needs.
- Check PII/consent flags and data residency requirements before unifying or activating profiles across Data Spaces.

## 2. Data Kits, Context Packs & Code Extensions
- Package Data 360 configurations (DLOs, DMOs, mappings, calculated insights) cleanly inside **Data Kits** for repeatable sandbox → production promotion.
- Design **Context Packs** minimally — include only grounded, relevant attributes to avoid bloated token usage and unintended PII leakage.
- Keep **Code Extensions** deterministic, well-tested, idempotent, and free of hardcoded environment IDs or secrets.
- Monitor **ACE agent / ingestion telemetry** for sync lag, mapping errors, and credit consumption.

## 3. Einstein Models API Configuration
- Configure model endpoints via official **Models API / Einstein Trust Layer** rather than calling raw third-party LLM keys directly from Apex (unless explicitly approved with Named Credentials + data governance review!).
- Set bounded `max_tokens`, timeouts, retry/backoff for `429`/`5xx`, and explicit fallback handling when AI services are throttled or unavailable.
- Validate/sanitize structured LLM output against strict schemas before writing ANY field back to Salesforce records!
