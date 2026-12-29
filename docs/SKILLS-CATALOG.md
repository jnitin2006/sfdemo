# Salesforce Skills Catalog (54 Original Skills)

Located in `.github/skills/<skill-name>/SKILL.md`, loaded progressively by GitHub Copilot. Covers **all 275 upstream entries** in `forcedotcom/sf-skills/tree/main/skills` (see full traceability in [`SF-SKILLS-COVERAGE-MAP.md`](./SF-SKILLS-COVERAGE-MAP.md)) plus core Agentic SDLC, brownfield/greenfield, and secure-coding workflows.

## 1. SDLC, Architecture & Implementation Strategy (5)
- `sf-sdlc-workflow` — End-to-end JIRA-to-PR state machine, approval gates, loopbacks, state schema
- `sf-greenfield-implementation` — Clean architecture, naming, baseline frameworks, day-1 security & CI
- `sf-brownfield-implementation` — Drift checks, legacy automation coexistence, minimal blast radius
- `sf-org-reuse-discovery` — Org/repo reuse scanning & Reuse-Before-New matrix
- `sf-architecture-diagrams-mermaid` — Mermaid ERDs, sequence, order-of-execution, and CI/CD diagrams

## 2. Custom Development, Performance & Debugging (7)
- `sf-apex-development` — Layered, bulkified Apex, triggers, async jobs, invocables
- `sf-apex-testing` — `@TestSetup`, bulk, negative, `System.runAs` permission tests, mocks
- `sf-apex-debugging-and-logs` — Trace flags, debug logs, CPU/heap/lock-contention diagnostics
- `sf-soql-sosl-performance` — Selectivity, LDV indexing, Query Plan, `USER_MODE`, heap/CPU safety
- `sf-lwc-development` — Base components, LDS/Apex, SLDS, LMS, Jest unit tests
- `sf-aura-visualforce-legacy` — Safe brownfield Aura/VF maintenance, XSS/CSRF, strangler migration
- `sf-mobile-and-offline-development` — Native mobile capabilities, offline briefcase & GraphQL priming

## 3. Frontend, Design Systems, Accessibility & CMS (6)
- `sf-slds2-and-design-systems` — SLDS 1 → SLDS 2 migration, styling hooks/tokens, validation
- `sf-lwc-accessibility-and-rtl` — WCAG 2.1 AA, `@sa11y/jest`, keyboard/focus, RTL layout checks
- `sf-lwc-lds-and-graphql` — `uiRecordApi`/`uiObjectInfoApi`/GraphQL wire adapter & cache sync
- `sf-lwc-typescript-and-modernization` — TypeScript LWC, widget modernization, runtime observability
- `sf-cms-and-content-delivery` — CMS content types, brands/themes, safe rendering & search
- `sf-ui-bundles-and-custom-apps` — Experience UI Bundles, file uploads, MFA, localization, 2GP deploy

## 4. Declarative Configuration, Data & Analytics (7)
- `sf-data-model-configuration` — Objects, Lookup vs M-D, Picklists/GVS, Validation Rules, Formulas
- `sf-flow-automation` — Record-Triggered, Screen, Subflows, bulkification, fault paths, Flow vs Apex
- `sf-ui-and-metadata-config` — FlexiPages, Dynamic Forms, Layouts, Labels, List Views, Email Templates
- `sf-custom-settings-and-cmdt` — CMDT (`__mdt`), Custom Settings, Custom Permissions, feature flags
- `sf-lightning-apps-and-tabs` — Custom Applications, Console/Standard nav, Utility Bars, Tabs
- `sf-reports-dashboards-analytics` — CRTs, Reports, Dashboards, CRM Analytics & Tableau Next
- `sf-experience-cloud-config` — LWR/Aura portals, Guest User lockdown, Sharing Sets, Trusted URLs

## 5. Integrations, Eventing & Extensibility (4)
- `sf-integration-development` — REST/SOAP, retries, idempotency, DTOs, callout ordering
- `sf-eventing-and-cdc` — Platform Events, Change Data Capture, Pub/Sub API, Replay IDs, retries
- `sf-connected-apps-and-external-auth` — External Client Apps, OAuth flows, Named/External Credentials, Salesforce Connect
- `sf-mcp-and-app-extensibility` — Safe MCP tool design, custom Lightning Types, AI widgets

## 6. Security, Secure Coding, Privacy & Access Management (7)
- `sf-secure-coding-apex` — Sharing, CRUD/FLS, SOQL/SOSL injection, IDOR, crypto, secrets
- `sf-secure-coding-lwc-ui` — Server trust boundary, DOM XSS, LWS/Locker, CSP, storage hygiene
- `sf-access-management` — Permission Set-first, PSG/Muting, Integration & Guest users
- `sf-role-hierarchy-and-sharing-ops` — OWD, Role Hierarchy, Sharing Rules, Public Groups, `permset` assign ops
- `sf-data-mask-encryption-privacy` — Shield Platform Encryption, Data Mask, DSAR, Trust Archive, policy rules
- `sf-security-audit-compliance` — Pre-PR security review gate, findings taxonomy, PASS/BLOCK verdict
- `sf-secrets-and-env-hygiene` — Per-user credentials, `.gitignore`, pre-commit secret scanning

## 7. DX, Metadata, DevOps, Packaging & Observability (11)
- `sf-cli-org-operations` — Generic `sf` v2 commands with prod-safety guardrails
- `sf-metadata-deploy-retrieve` — Manifests, dry-run/quick deploy, drift, destructive-change safety
- `sf-metadata-and-tooling-api` — Metadata XML schema grounding & Tooling API discovery
- `sf-org-and-scratch-management` — Dev Hub, scratch defs, Org Shapes, Snapshots, expiration tracking
- `sf-data-management-and-migration` — `sf data` tree plans, Bulk API 2.0, External ID upserts
- `sf-sandbox-management-and-post-copy` — Sandbox strategy & `SandboxPostCopy` automation
- `sf-code-analyzer-and-apexguru` — Code Analyzer config, custom rules, ApexGuru performance triage
- `sf-devops-cicd-and-conflicts` — Pipelines, DevOps Center, XML conflict resolution, test suites
- `sf-packaging-2gp-and-post-install` — 1GP→2GP migration, unlocked/managed 2GP, push upgrades, `InstallHandler`
- `sf-platform-tracing-and-observability` — Correlation IDs, structured Platform Event logging, Event Monitoring
- `sf-verification-and-pr-quality` — JIRA change log, AC traceability matrix, developer summary, PR creation

## 8. Agentforce, Data 360, OmniStudio, Service & Industry Clouds (7)
- `sf-agentforce-ai-capabilities` — Prompt Templates, Invocable Apex actions, grounding, prompt-injection safety
- `sf-agentforce-lifecycle-and-testing` — Architecture, Agent Scripts, bot upgrades, voice, batch evals & tracing
- `sf-data360-and-models-api` — Data Cloud/360 Data Kits, Data Spaces, context packs, Models API
- `sf-omnistudio-and-industries` — OmniScripts, FlexCards, Data Mappers, IPs, Callable Apex, DataPacks, EPC
- `sf-service-cloud-omnichannel` — Queues/Skills/Attribute routing, Omni Flows, Presence, Supervisor, Voice, Email-to-Case
- `sf-digital-engagement-and-itsm` — Web/In-App/WhatsApp channels, ITSM incidents/SLAs/CMDB/Slack/Teams
- `sf-cloud-verticals-reference` — Sales, B2B Commerce, Field Service, Education, Nonprofit, Life Sciences, Consumer Goods, Marketing & Insurance
