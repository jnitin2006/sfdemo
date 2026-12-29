---
name: sf-cloud-verticals-reference
description: Use when working on domain-specific Salesforce Clouds and Industry solutions including Sales Cloud, B2B Commerce/Storefronts, Field Service (FSL), Education Cloud, Nonprofit Cloud, Life Sciences, Consumer Goods, Marketing, and Insurance.
---

# Salesforce Cloud & Industry Verticals Reference

Always check installed managed packages, org licenses, and domain data models **before** customizing any vertical cloud (never reinvent standard Industry objects!).

## 1. Sales Cloud
- Reuse standard Lead → Account/Contact/Opportunity lifecycle, Path, Opportunity Teams, Forecasting, and Partner Enablement objects.
- Keep call-scoring/enablement metrics mapped cleanly to Activity/Event/Task schemas with proper visibility.

## 2. B2B Commerce & Storefronts
- Prefer **Open Code Components** / LWR storefront extension points over cloning entire standard storefront templates.
- Verify Buyer Group, Entitlement Policy, Price Book, and Guest/Buyer security rigorously (never expose another account's cart, pricing, or orders — IDOR risk!).
- Test React/custom storefronts with strict CORS, CSP, and server-side checkout validation.

## 3. Field Service (FSL)
- Treat **Scheduling Policies, Work Rules, and Service Objectives** carefully — benchmark optimizer performance in sandbox before prod changes!
- For **Field Service Mobile & Data Capture Forms**: validate offline priming (`sf-mobile-and-offline-development`), branding tokens, and form versioning/migration.
- Never modify FSL managed package fields/triggers directly; extend via approved flows/hooks.

## 4. Education Cloud & Nonprofit Cloud
- Reuse standard **Education Cloud** models (Academic Calendar, Courses, Multi-Campus hierarchies) and **Nonprofit Cloud** models (Fundraising, Gift Commitments, Volunteer Management) rather than building parallel custom objects.
- Protect student/donor PII with strict OWD `Private`, Permission Sets, and Data Classification tags.

## 5. Life Sciences, Consumer Goods & Insurance
- **Life Sciences**: validate org prerequisites, territory alignment, Order Management rules, and strict regulatory audit trails (21 CFR Part 11 / pharma compliance!).
- **Consumer Goods / Trade Promotion**: align Data Kits, sync management, custom KPI dashboards, and BO API deployments carefully across mobile/offline field reps.
- **Insurance Brokerage**: safeguard agency billing calculations with decimal precision, idempotency, and auditable transaction logs.

## 6. Marketing Cloud / Messaging Testing
- Always verify **consent/subscription preferences, suppression lists, seed-list testing, and personalization fallback tokens** before sending any test or production message!
- Restrict send permissions strictly to approved sandbox/test lists during development.
