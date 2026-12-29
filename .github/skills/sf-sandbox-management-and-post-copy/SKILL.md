---
name: sf-sandbox-management-and-post-copy
description: Use when configuring Salesforce sandboxes, designing SandboxPostCopy Apex scripts, automating post-refresh setup, sanitizing endpoints/emails, and seeding test data.
---

# Sandbox Management & `SandboxPostCopy` Automation

## 1. Sandbox Strategy Overview
- **Developer / Developer Pro**: daily story coding, unit tests, isolated validation.
- **Partial Copy**: integration & QA testing with representative sampled data (Sandbox Template).
- **Full Copy**: UAT, performance/LDV load testing, dress-rehearsal deployment.

## 2. `SandboxPostCopy` Class Design
Implement `global class <Prefix>SandboxPostCopy implements SandboxPostCopy` to automate safe post-refresh setup:
```apex
global with sharing class OrgSandboxPostCopy implements SandboxPostCopy {
    global void runApexClass(SandboxContext context) {
        // Idempotent, fault-tolerant post-refresh tasks:
        // 1. Update non-prod Custom Metadata / Custom Setting endpoints (no secrets!)
        // 2. Schedule standard non-prod batch/cron jobs safely
        // 3. Seed baseline synthetic test records or Public Group assignments
        // 4. Log completion via error/audit framework
    }
}
```
> Keep `runApexClass` **idempotent**, bulk-safe, and **never** make synchronous callouts directly inside it — enqueue a `Queueable` or log manual follow-ups if external systems must be notified.

## 3. Post-Refresh Checklist (Security & Hygiene)
- [ ] Verify Email Deliverability is restricted (`System Email Only` or `No Access`) until addresses are masked!
- [ ] Repoint **Named Credentials / External Credentials** and middleware webhooks away from production endpoints.
- [ ] Run **Salesforce Data Mask** (or approved anonymization) on sandboxes containing PII before opening to dev teams.
- [ ] Update Remote Site Settings / Trusted URLs / Connected App callbacks for the sandbox URL.
- [ ] Activate required **Permission Sets** and freeze/deactivate unneeded users.
- [ ] Test `SandboxPostCopy` using `Test.testSandboxPostCopyScript(...)` inside an `@IsTest` unit test!
