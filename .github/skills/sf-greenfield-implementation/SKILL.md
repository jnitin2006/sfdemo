---
name: sf-greenfield-implementation
description: Use when building a new Salesforce org or greenfield project/module, establishing repo architecture, naming conventions, enterprise frameworks, access baselines, and CI/CD readiness.
---

# Greenfield Salesforce Implementation Guide

Apply when `project.mode` is `"greenfield"` in `sdlc.config.json` (or when designing an isolated new package/domain).

## 1. Repository & Package Structure
- Standard SFDX layout (`sfdx-project.json`, `force-app/main/default/`), or domain-grouped package directories for multi-team enterprise orgs.
- Keep `sourceApiVersion` aligned with `salesforce.apiVersion` in `sdlc.config.json`.
- Separate optional sample/test data scripts (`data/`, `scripts/apex/`) from deployable metadata.

## 2. Clean Naming Conventions
Read `salesforce.namingConventions` from `sdlc.config.json`. Default baseline when unconfigured:
- Apex classes: PascalCase with role suffix (`AccountService`, `AccountSelector`, `AccountDomain`, `AccountTriggerHandler`, `AccountServiceTest`).
- Triggers: `<ObjectName>Trigger` (one trigger per sObject).
- LWCs: lowerCamelCase (`accountSummaryCard`), reusable generic utilities prefixed clearly (e.g., `c-ui-modal`).
- Flows: `<ObjectOrDomain>_<TriggerType>_<Action>` (e.g., `Case_RT_After_AssignOwner`).
- Permission Sets: `<PersonaOrFeature>_<AccessLevel>` (e.g., `Service_Agent_ReadWrite`).
- Custom Metadata Types: `<Domain>_Setting__mdt` / `<Domain>_Feature_Flag__mdt`.

## 3. Baseline Core Frameworks (Build Once, Reuse Everywhere)
Keep frameworks lightweight — build only what the org needs:
1. **Trigger Handler & Bypass Framework**: one trigger per object, recursion guard, Custom Metadata/Custom Permission bypass for data loads/migrations.
2. **Separation of Concerns**: Selector (SOQL + `USER_MODE`), Domain (validation/triggers/calculations), Service (orchestration/transactions), Controller (thin `@AuraEnabled` boundary).
3. **Structured Error Logging**: Platform Event or custom log object capturing class, method, record context, correlation ID, and severity (no PII/secrets).
4. **Feature Flags / Configuration**: Custom Metadata Types to toggle integrations/automation without code deployments.
5. **Test Data Factory**: central builder classes producing valid SObjects without relying on `SeeAllData=true`.

## 4. Day-1 Security & Access Baseline
- Start org-wide defaults (OWD) as restrictive as business allows (Private/Public Read Only) — widen deliberately via Role Hierarchy & Sharing Rules.
- Establish Permission Set-first architecture: Persona Permission Sets → Permission Set Groups → Muting Permission Sets. Avoid custom Profiles for feature access.
- Configure Named Credentials + External Credentials for every outbound integration from day one.
- Add `.forceignore`, `.gitignore`, Code Analyzer config, and PR quality gates before feature velocity ramps up.

## 5. Verification Checklist
- [ ] Consistent naming & suffixes across every created artifact
- [ ] Zero business logic inside triggers or controllers
- [ ] Permission Set grants least privilege for new objects/fields/Apex/Flows
- [ ] Reusable base utilities documented in catalog/README
- [ ] Dry-run deploy and Apex unit tests pass with coverage ≥ `minimumCodeCoverage`
