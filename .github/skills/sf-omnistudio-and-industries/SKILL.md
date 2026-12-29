---
name: sf-omnistudio-and-industries
description: Use when building or deploying OmniStudio components (OmniScripts, FlexCards, Data Mappers, Integration Procedures, Callable Apex, DataPacks) or Industries EPC product catalogs.
---

# OmniStudio & Salesforce Industries

## 1. Component Responsibility Matrix
| Component | Role |
|-----------|------|
| **OmniScript** | Guided multi-step user workflow / wizard |
| **FlexCard** | Compact contextual record card displaying data & quick actions |
| **Data Mapper (Turbo/Extract/Transform/Load)** | Declarative JSON ↔ Salesforce SObject extraction, mapping, and DML |
| **Integration Procedure (IP)** | Server-side orchestrator combining Data Mappers, HTTP actions, caching, and Apex |
| **Callable Apex** | Custom logic implementing `System.Callable` invoked from IP/OmniScript (bulkified + `with sharing`!) |

## 2. Best Practices
- **Analyze dependencies first** before changing an IP, Data Mapper, or FlexCard (one shared IP often powers multiple OmniScripts & portals!).
- **Reuse** shared Integration Procedures and Data Mappers rather than duplicating queries.
- Prefer **Turbo Data Mappers** for simple single-object reads (faster, lighter).
- Configure caching carefully on Integration Procedures (Org/Session Cache — never cache user-private PII in Org Cache!).
- Enforce **CRUD/FLS and sharing** in Data Mappers AND `Callable` Apex classes (guard Guest/Community users strictly!).
- Avoid large monolithic OmniScripts — split reusable steps into embedded sub-OmniScripts.

## 3. DataPacks & Deployment Hygiene
- Export/deploy OmniStudio assets via **DataPacks / Vlocity Build Tool / `sf` OmniStudio tooling** cleanly with explicit dependency tracking.
- Watch activation versions carefully — ensure active version matches git source.
- For **EPC (Enterprise Product Catalog)** (`Product2`, attributes, offer bundles, pricing rules): verify downstream CPQ/Order Management impact, run catalog maintenance jobs when required, and avoid mutating live published offer codes in `brownfield` orgs.
