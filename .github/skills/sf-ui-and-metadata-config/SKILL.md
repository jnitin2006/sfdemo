---
name: sf-ui-and-metadata-config
description: Use when configuring Lightning Record/App/Home Pages (FlexiPages), Dynamic Forms/Actions, Page Layouts, List Views, Quick Actions, Custom Metadata Types, Custom Settings, Custom Labels, and Email Templates.
---

# Salesforce UI & Declarative Metadata Configuration

## 1. Lightning Pages (FlexiPages) & Dynamic Forms
- Prefer **Dynamic Forms** and **Dynamic Actions** (with visibility filters driven by fields or **Custom Permissions**) over multiplying Record Types and Page Layouts.
- Reuse existing FlexiPages and tabs rather than creating near-duplicate pages; verify activation scope (Org Default vs App vs App+RecordType+Profile).
- Keep Page Layouts minimal/clean for Classic, API/fallback, and mobile compatibility; avoid dropping fields used by integrations or legacy pages in `brownfield` orgs.
- Test UI placement mentally for both **Desktop and Mobile** form factors and check component visibility filters don't accidentally hide critical fields from key personas.

## 2. Custom Metadata Types (CMDT) vs Custom Settings vs Custom Labels
| Mechanism | Best For | Deployable with Data? |
|-----------|----------|-----------------------|
| **Custom Metadata Type (`__mdt`)** | App configuration, feature flags, mapping tables, thresholds, rule matrices | **Yes** (metadata-driven across sandboxes/prod!) |
| **Hierarchy Custom Setting** | Per-user/per-profile runtime overrides (e.g., temporary bypass toggle) | Structure only (records need data load) |
| **Custom Label** | Translatable UI text, error messages, reusable constants | **Yes** |

Prefer **Custom Metadata Types** over Custom Settings for almost all new configurable behavior.

## 3. Quick Actions, List Views & Email Templates
- Prefix or name Quick Actions clearly so users distinguish similar actions on the highlight panel.
- Restrict List View sharing to intended **Public Groups / Roles** (avoid exposing internal queues or ops views to "All Users").
- Use **Lightning Email Templates** with safe merge fields and check Org-Wide Email Addresses before hardcoding sender addresses.

## 4. Metadata Hygiene & Brownfield Safety
- Retrieve/compare existing XML before overwriting FlexiPages or Layouts in `brownfield` orgs — they frequently carry admin edits causing drift!
- Keep XML sorted/minimal so git diffs remain clean and reviewable.
- Match `apiVersion` in all new `-meta.xml` files to `sdlc.config.json`.
- Ensure new Quick Actions, Tabs, Apps, CMDT, and Labels are referenced in the matching **Permission Set** if access-controlled.
