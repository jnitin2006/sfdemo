---
description: Discover existing brownfield Salesforce org/repo architecture, legacy automation, drift, and reusable assets.
agent: sf-architect
---
Load `.github/skills/sf-brownfield-implementation/SKILL.md` and `.github/skills/sf-org-reuse-discovery/SKILL.md`.

Perform a read-only brownfield assessment of the repository (and connected non-prod org if available):
1. Inventory reusable Apex frameworks, services, selectors, utilities, LWCs, Subflows, Custom Metadata, Custom Labels, and Permission Sets.
2. Flag coexistence risks: multiple triggers per object, active Workflow Rules / Process Builders, legacy Aura/VF, large Profiles, hardcoded IDs, and sharing gaps.
3. Produce a concise Reuse Catalog & Technical Debt/Risk Register (no code changes).
