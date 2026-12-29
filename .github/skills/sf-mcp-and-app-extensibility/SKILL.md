---
name: sf-mcp-and-app-extensibility
description: Use when building or integrating Salesforce-connected MCP servers/tools, custom Lightning Types, AI agent widgets, or external app-to-Salesforce tool delivery workflows.
---

# MCP Tools, Custom Lightning Types & App Extensibility

## 1. Safe MCP Tool Design
- Expose **narrow, least-privilege tools** with strict JSON Schema input validation (enums, regex patterns, bounded limits).
- Never accept raw SOQL/DML/shell strings directly from an LLM without strict allow-list validation and read-only guardrails where appropriate!
- Require **explicit human confirmation** before destructive, bulk-mutation, external-send, or production-impacting tool actions.
- Keep credentials per-user (OS keychain / env vars / OAuth) — never bake tokens into tool definitions or MCP configs.
- Redact secrets, tokens, and unnecessary PII from tool responses and stderr logs.

## 2. Custom Lightning Types & UI Widgets
- Design concise, strongly typed schemas (`LightningTypeBundle`) for structured inputs/outputs rendered inside Agentforce/chat or custom widgets.
- Build paired LWC/widget renderers following **SLDS 2**, **accessibility (WCAG 2.1 AA)**, and **LWC secure coding** rules (safe DOM, zero XSS, minimal `@api` surface).
- Handle loading, partial, empty, and error states gracefully inside compact widget containers.

## 3. Delivery & Verification
- Version schemas cleanly for backward compatibility when upgrading tools/widgets.
- Test tool error paths (401/403/404/429/timeout/malformed input) and verify unauthorized users are denied server-side.
