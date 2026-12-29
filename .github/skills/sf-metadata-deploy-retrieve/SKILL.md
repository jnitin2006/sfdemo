---
name: sf-metadata-deploy-retrieve
description: Use when deploying or retrieving Salesforce metadata, managing manifest package.xml files, running dry-run/quick deploys, handling destructive changes, and preventing source-vs-org drift.
---

# Metadata Deploy & Retrieve Operations

## 1. Safety Routing (Non-Prod vs Protected Orgs)
- Always check `sdlc.config.json` → `salesforce.protectedOrgAliases` before running any deploy.
- **Non-prod (Dev/Sandbox/Scratch)**: default to `--dry-run` first; promote full deploy only with explicit developer confirmation.
- **Protected / Prod / Release orgs**: block direct agent deploys. Generate a validated manifest/PR artifact for CI/CD pipeline execution.

## 2. Manifest (`package.xml`) vs Source-Dir Deploys
- **Source-dir deploy** (`--source-dir`): ideal for feature branches containing only story metadata.
- **Manifest deploy** (`--manifest manifest/package.xml`): ideal for shared orgs, cherry-picked releases, and CI/CD artifacts.
- Keep `package.xml` `<version>` synchronized with `salesforce.apiVersion` in `sdlc.config.json`.
- For partial component updates (e.g., single custom field or validation rule), scope the manifest tightly rather than redeploying an entire object XML in `brownfield` orgs.

## 3. Core `sf` CLI Patterns
```powershell
# Preview drift before editing or deploying (read-only)
sf project retrieve preview --target-org <alias>
sf project deploy preview --source-dir force-app/main/default --target-org <alias>

# Retrieve specific components cleanly
sf project retrieve start --metadata ApexClass:AccountService,Flow:Case_RT_After_SetSLA --target-org <alias>

# Validate only (dry-run) with specified tests
sf project deploy start --manifest manifest/package.xml --target-org <alias> --dry-run --test-level RunSpecifiedTests --tests AccountServiceTest --wait 30

# Quick deploy after successful validate job (zero test re-run)
sf project deploy quick --job-id <0Af...> --target-org <alias>

# Cancel stuck deployment
sf project deploy cancel --job-id <0Af...> --target-org <alias>
```

## 4. Destructive Changes & Rollback Hygiene
- Never include `destructiveChanges.xml` automatically — require explicit developer approval and a verified backup retrieve first.
- Prefer **two-phase deprecation** in `brownfield` orgs (Phase 1: remove code references & deactivate; Phase 2: delete metadata in a subsequent release).
- Use `--ignore-conflicts` **only** when the developer explicitly confirms local source wins.
- Keep `sf project deploy report --job-id <id>` output handy for JIRA logs.
