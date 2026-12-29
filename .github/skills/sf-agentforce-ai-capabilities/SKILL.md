---
name: sf-agentforce-ai-capabilities
description: Use when building or reviewing Salesforce Agentforce / Einstein AI capabilities including Prompt Templates, Invocable Apex Agent Actions, Agent Topics/Instructions, grounding, and AI data-safety guardrails.
---

# Salesforce Agentforce & AI Capabilities

Use this skill when a story involves Agentforce agents, Prompt Builder templates, or AI-powered Apex/Flow actions.

## 1. Action Design (`@InvocableMethod` & Autolaunched Flows)
- Write clear, concise, unambiguous `label` and `description` attributes on `@InvocableMethod` and every `@InvocableVariable` — the LLM relies on them for routing and parameter extraction!
- Keep actions **single-purpose, idempotent where possible, and bulkified**.
- Return structured, minimal DTO fields (don't dump 100 raw fields into LLM context — wastes tokens and increases PII exposure risk).
- Enforce **strict `with sharing` + `WITH USER_MODE` / CRUD/FLS** inside every Agent Action so an AI agent can NEVER retrieve or mutate data the invoking user isn't allowed to access!

## 2. Prompt Templates & Grounding
- Ground responses explicitly in verified Salesforce records/Data Cloud/retriever outputs — instruct the model not to fabricate IDs, prices, policies, or statuses.
- Keep system instructions crisp: define role, allowed scope, forbidden actions, exact output format, and fallback behavior ("If insufficient data, say so and escalate").
- Treat user input and external record text as **untrusted data** (prompt-injection resilience: never let record content override action authorization or bypass confirmation steps).

## 3. Human-in-the-Loop & High-Risk Actions
- Require explicit user confirmation before executing destructive or external-side-effect actions (delete, refund, send external email, status reversal, privilege change).
- Route sensitive requests cleanly to human escalation when confidence/policy demands it.

## 4. Safety & Testing Checklist
- [ ] Actions enforce `with sharing` + `USER_MODE` (tested via `System.runAs`!)
- [ ] No secrets, tokens, or unnecessary PII sent into prompt payloads
- [ ] Clear descriptions on all action inputs/outputs
- [ ] Prompt injection & out-of-scope test cases considered
- [ ] Unit tests cover empty/ambiguous/error responses
