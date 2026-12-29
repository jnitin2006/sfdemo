---
name: sf-custom-settings-and-cmdt
description: Use when designing or implementing Salesforce Custom Metadata Types (__mdt), Custom Settings (Hierarchy/List), Custom Permissions, feature flags, and configuration-driven automation.
---

# Custom Metadata Types, Custom Settings & Feature Flags

## 1. Selection Guide
| Feature | Type | Deployable Records? | SOQL Limit Cost? | Best Use Case |
|---------|------|---------------------|------------------|---------------|
| **Custom Metadata Type (`__mdt`)** | App Config | **YES** (metadata) | Free via `getAll()` / `getInstance()` | Feature flags, routing maps, SLA thresholds, error codes, non-secret integration config |
| **Hierarchy Custom Setting** | Override Config | Structure only | Free via `getInstance()` | User/Profile runtime overrides (e.g., temporary automation bypass) |
| **List Custom Setting** | Legacy Cache | Structure only | Free via `getAll()` | Legacy orgs only — **prefer CMDT for new work** |
| **Custom Permission** | Access Gate | **YES** | Free via `FeatureManagement.checkPermission()` | Permission Set-controlled feature toggles, approval gates, trigger/VR bypasses |

## 2. Best Practices
- **Read CMDT without consuming SOQL**: use `My_Config__mdt.getInstance('Default')` or `My_Config__mdt.getAll().values()`!
  - Caveat: `getInstance()` / `getAll()` truncate **Long Text Area** fields at 255 chars — query Long Text Area fields via SOQL when needed.
- **Zero secrets**: never store API keys, tokens, or passwords in CMDT or unprotected Custom Settings (use **Named Credentials + External Credentials**).
- **Testability**: wrap CMDT lookups behind a small injectable config provider (or `@TestVisible` override map) so unit tests can exercise both ON and OFF flag paths cleanly without relying on org records!
- **Field Visibility**: set `fieldManageability` thoughtfully (`DeveloperControlled` vs `SubscriberControlled`) if building managed/2GP packages.

## 3. Feature Flag / Bypass Pattern
- Name clearly: `Bypass_Automation__mdt` or `Feature_Flag__mdt` (`Is_Active__c`, `Description__c`, `JIRA_Ref__c`).
- Document every temporary flag with a removal/cleanup JIRA ticket so flags don't rot forever.
- Grant CMDT read access via **Permission Sets** when accessed from LWC/Flow/user-mode Apex (`WITH USER_MODE`).
