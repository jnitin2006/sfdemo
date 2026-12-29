---
name: sf-service-cloud-omnichannel
description: Use when configuring Service Cloud Omni-Channel (queues, skills-based/attribute routing, routing flows, presence statuses, supervisor configs), Email-to-Case, Agentforce contact centers, or Service Cloud Voice.
---

# Service Cloud, Omni-Channel & Contact Center Setup

## 1. Analyze Inventory & Limits First
Before adding queues, channels, or routing rules in a `brownfield` org:
- Inventory existing **Service Channels**, **Queues**, **Routing Configurations**, **Presence Statuses**, **Skills**, **Omni-Channel Flows**, and **Supervisor Configurations**.
- Check org Omni-Channel limits (max pending work items, concurrent logins, skills per agent, active routing flows).

## 2. Routing Design
- **Queue-Based Routing**: best for simple FIFO/priority assignment to homogeneous teams.
- **Skills-Based / Attribute-Based Routing**: best when matching language, tier, region, product, or certification dynamically.
- **Omni-Channel Flows**: preferred modern orchestration combining data lookups, priority scoring, Agentforce handoff, and fallback queue routing (always configure a **fallback queue** so work is never stranded!).
- Never hardcode Queue IDs or Skill IDs inside Flows/Apex — query by `DeveloperName`.

## 3. Presence, Supervisor & Access Setup
- Map **Presence Statuses** (`Available`, `Busy`, `Offline`) and **Agent Work Sharing** cleanly via **Permission Sets** (agent vs supervisor Permission Sets kept separate!).
- Configure **Supervisor Surfaces / Command Center** to match KPIs and team queues without granting unnecessary edit rights.

## 4. Email-to-Case & Voice
- **Email-to-Case**: prefer **On-Demand Email-to-Case**, guard against auto-responder loops, handle large attachments & threading tokens cleanly, avoid exposing internal addresses.
- **Service Cloud Voice / Contact Center**: verify recording/transcription consent compliance, retention policies, human-escalation queues, and agent add/remove lifecycle permissions.
