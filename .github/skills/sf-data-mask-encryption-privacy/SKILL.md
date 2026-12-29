---
name: sf-data-mask-encryption-privacy
description: Use when implementing Salesforce Shield Platform Encryption, Data Mask for sandboxes, DSAR/GDPR/CCPA privacy policies, Trust Archive/data retention, and compliance policy rules.
---

# Data Protection, Encryption, Data Mask & Privacy Compliance

## 1. Field Classification & Sensitivity Inventory
Classify new/changed fields early in the plan:
- **Public / Internal / Confidential / Restricted / PII / Regulated (GDPR/HIPAA/PCI/SOX)**
- Populate Salesforce **Data Classification** metadata (`securityClassification`, `complianceGroup`, `businessStatus`) where supported.

## 2. Shield Platform Encryption Considerations
Before encrypting any field, verify code/config impact:
- **Deterministic Encryption** (case-sensitive/insensitive): supports exact-match `WHERE =` filters (limited operators, no `LIKE`, `<`, `>`, `GROUP BY` on encrypted fields!).
- **Probabilistic Encryption**: strongest security, **cannot** be used in `WHERE` filters, `ORDER BY`, or `GROUP BY`.
- **Formula fields / Flows / Apex**: check whether references break on encrypted fields and test in an encryption-enabled sandbox before production rollout!
- Never export or hardcode tenant secrets / key material.

## 3. Sandbox Data Masking
- Never let developers work in sandboxes containing unmasked real PII unless legally approved with strict controls.
- Use **Salesforce Data Mask** (or approved anonymization configs) defining rules per object/field: **Anonymize** (realistic fake data), **Pseudonymize** (pattern-preserving), or **Delete** (attachments/logs/sensitive child tables).
- Run masking immediately post-refresh before enabling user logins or external integrations!

## 4. DSAR, Retention & Trust Archive Policies
- Design **Data Subject Access Requests (DSAR)** workflows to locate, export, rectify, or delete/anonymize personal records across related objects (Contacts, Leads, Cases, Tasks, EmailMessages, custom logs, external synced copies!).
- Define **Data Archive / Retention policies** (Trust Archive or scheduled archival) balancing regulatory retention laws with LDV performance & storage limits.
- Ensure privacy/policy rules fail safely and produce auditable records of execution without copying sensitive data into plain logs.
