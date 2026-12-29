---
name: sf-digital-engagement-and-itsm
description: Use when configuring Digital Engagement messaging channels (Web/In-App, WhatsApp, headless messaging, channel routing/activation) or Salesforce ITSM (incident management, SLAs, CMDB, swarming, Slack/Teams).
---

# Digital Engagement Channels & ITSM Architecture

## 1. Digital Engagement Channels
- Plan channel setup in clean order: **Channel Creation → Settings & Consent/Opt-in → Routing Flow/Queue → Deployment & Site Integration → Activation**.
- For **Messaging for In-App and Web / Headless / WhatsApp (WABA)**:
  - Verify **Trusted URLs / CSP / CORS** allow only exact domains.
  - Design **Pre-Chat / Context Mapping** safely (never trust unverified client-supplied Contact/Account IDs to expose private Case history — verify authentication tokens!).
  - Configure clear **business hours, opt-out handling (STOP/compliance), and human-escalation fallbacks** when bots/Agentforce cannot resolve.
  - Test both **Agentforce-first** and **direct-to-agent** routing paths in sandbox before activating in prod.

## 2. ITSM & Employee Service Patterns
- **Incident & Problem Management**: standardize priority matrix (Impact × Urgency), lifecycle states, and **SLA / Entitlement / Milestone** tracking via metadata/CMDT rather than hardcoded timers.
- **CMDB & Discovery**: keep CI relationships clean, avoid duplicating asset records, isolate CMDB write permissions to discovery/ops Permission Sets.
- **Agentic / Runtime Access**: separate **Employee Agent**, **Fulfiller Agent**, and **Admin/CMDB** Permission Sets cleanly (least privilege!).
- **Collaboration (Slack / Microsoft Teams Swarming)**: configure secure OAuth/workspace integration with explicit channel scoping, incident creation/update audit trails, and zero sensitive PII broadcast to broad channels.
- In `brownfield` ITSM migrations, validate coexistence rules with existing ticketing tools before cutover.
