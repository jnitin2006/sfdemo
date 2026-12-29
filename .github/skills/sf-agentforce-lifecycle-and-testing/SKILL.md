---
name: sf-agentforce-lifecycle-and-testing
description: Use when architecting, authoring, testing, evaluating, upgrading legacy bots to, configuring voice for, or observing Salesforce Agentforce agents and personas.
---

# Agentforce Full Lifecycle: Architecture, Authoring, Testing & Ops

## 1. Architecture & Persona Design
- Define clear **Agent Scope, Role/Persona, Guardrails, Topics, and Escalation Rules** before authoring actions.
- Map each Topic to narrow, deterministic **Actions** (Invocable Apex / Autolaunched Flows / Prompt Templates) — see `sf-agentforce-ai-capabilities`.
- Verify **Data 360 / Retriever grounding** and object-level security before connecting knowledge bases or customer records.
- Design **human handoff / escalation** paths cleanly for sensitive, ambiguous, or low-confidence interactions.

## 2. Authoring & Bot Upgrade
- Keep instructions concrete, contradiction-free, and grounded in verified actions (avoid vague "be helpful with everything" prompts).
- When upgrading legacy **Einstein Bots (`BotDefinition`/`BotVersion`)** to Agentforce:
  - Inventory every dialog, intent/utterance, variable, Apex/Flow action, and escalation queue.
  - Consolidate rigid decision trees into flexible Topics while preserving deterministic validation rules in Apex/Flow!
  - Run side-by-side UAT comparison before retiring the legacy bot.

## 3. Voice Readiness (When Applicable)
- Keep responses concise and conversational (no raw markdown tables or URLs read aloud!).
- Design explicit confirmation turns for high-stakes actions (payments, account changes, cancellations).
- Plan latency budgets and graceful fallback prompts on speech recognition/timeout failures.

## 4. Batch Testing, Offline Experimentation & Observability
- Author structured test specifications covering:
  - Happy-path multi-turn flows
  - Edge cases, missing inputs, and ambiguous intents
  - Out-of-scope refusals & **prompt-injection attempts**
  - Access-control checks (verify unauthorized users cannot fetch restricted records via the agent!)
- Run offline batch evaluations before releasing instruction/action changes and compare regressions against baseline metrics (intent accuracy, action selection, grounding, safety).
- Enable **Agentforce tracing/session observability** (`sf-platform-tracing-and-observability`) to monitor latency, escalations, and failed tool invocations without logging secrets/PII.
