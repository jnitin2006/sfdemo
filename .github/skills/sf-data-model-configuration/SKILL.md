---
name: sf-data-model-configuration
description: Use when designing or modifying Salesforce Custom Objects, Fields, Relationships (Lookup vs Master-Detail), Record Types, Picklists, Global Value Sets, Validation Rules, and Formula Fields.
---

# Salesforce Data Model Configuration

## 1. Reuse & Check Existing Schema First
Before creating any object, field, or picklist:
- Search existing objects, fields, and **Global Value Sets** in the repo/org for semantic duplicates.
- Check naming consistency, data type, length, decimal precision, and existing help text/descriptions.

## 2. Object & Relationship Design
- **Lookup vs Master-Detail**:
  - Use **Master-Detail** only when child has no independent lifecycle, must inherit parent sharing, needs Roll-Up Summary fields, and never needs reparenting restrictions violated (respect max 2 M-D per child).
  - Use **Lookup** when independent sharing, optional relationship, or high parent skew risk exists.
- Always configure meaningful **Description** (for admins/devs) and **Inline Help Text** (for end users).
- Set appropriate **Data Classification / Compliance** tags (PII/Sensitivity) on fields storing personal, financial, or health data.
- Enable **External ID** / **Unique** where integrations require idempotent upsert or LDV query selectivity.
- Consider **Field History Tracking** carefully (20 fields default limit per object) and audit requirements.

## 3. Picklists, Record Types & Global Value Sets
- Use **Global Value Sets** when picklist values are shared across 2+ objects or fields.
- Use **Restricted Picklists** to prevent dirty API/integration values (note migration impact in brownfield orgs!).
- In `brownfield` orgs, **never change an existing picklist value's API Name** if integrations/Flows/Apex reference it — deactivate and add new if needed.

## 4. Validation Rules & Formula Fields
- Include a **bypass mechanism** in Validation Rules when appropriate (e.g., `NOT($Permission.Bypass_Validation_Rules)` — never hardcode Profile names or Usernames!).
- Check `ISNEW()` / `ISCHANGED()` guards so historical unrelated record updates don't unexpectedly fail.
- Write clear, actionable error messages telling the user *what* failed and *how* to fix it; attach to the specific field when possible.
- In Formulas, prefer `BLANKVALUE()` / `ISBLANK()` over deprecated `ISNULL()`, check null-safety on divisions, and watch compile-size limits (5,000 bytes / 15,000 compiled characters).

## 5. Companion Security & UI Reminder
Whenever you add a new Object or Field:
- [ ] Add FLS / Object permissions to the appropriate **Permission Set(s)** (never leave new fields invisible or over-expose via Profiles!)
- [ ] Update Lightning Record Page / Page Layout only if required by AC
- [ ] Consider existing records & migration/defaulting strategy in `brownfield` orgs
