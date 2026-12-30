---
name: sf-cli-org-operations
description: Use when running Salesforce CLI (sf) commands for org inspection, authentication checks, metadata retrieve/deploy dry-runs, Apex testing, SOQL queries, and code analyzer scans with production safety guardrails.
---

# Salesforce CLI (`sf`) Org Operations

Always read the target stage's `orgAlias` (`pipeline.stages[]`; an empty alias means the stage has no org), `salesforce.protectedOrgAliases`, `salesforce.apiVersion`, and `salesforce.testLevel` from `sdlc.config.json`.

## 1. Non-Negotiable Prod Safety Guardrail
- Before ANY deploy, push, data write, or anonymous Apex execution, verify the target org alias is **NOT** in `salesforce.protectedOrgAliases` (e.g., `prod`, `production`).
- Prefer **dry-run validation** (`--dry-run`) during development & verification. Never execute destructive deletes against shared/prod orgs without explicit developer approval.

## 2. Common Generic `sf` v2 Commands
```powershell
# List authenticated orgs & verify active target
sf org list
sf org display --target-org <alias>

# Check source-vs-org drift (read-only preview)
sf project retrieve preview --target-org <alias>
sf project deploy preview --source-dir force-app/main/default --target-org <alias>

# Retrieve specific metadata (read-only)
sf project retrieve start --metadata ApexClass:MyService --target-org <alias>

# Dry-run validation deploy with specified tests
sf project deploy start --source-dir force-app/main/default --target-org <alias> --dry-run --test-level RunSpecifiedTests --tests MyServiceTest --wait 30

# Run Apex tests with code coverage
sf apex run test --tests MyServiceTest --target-org <alias> --code-coverage --result-format human --wait 15

# Read-only SOQL query (use --use-tooling-api for metadata queries)
sf data query --query "SELECT Id, Name, Status FROM FlowDefinitionView WHERE IsActive = true" --target-org <alias> --use-tooling-api

# Static security & quality scan
sf code-analyzer run --target force-app/main/default --view detail
```

## 3. Troubleshooting Tips
- Never ask for or accept a user's Salesforce password — have the developer authenticate themselves with `sf org login web --alias <alias>`.
- Use `--json` when scripting so outputs are parsed reliably.
- Remember `sf` CLI is preferred over deprecated `sfdx` commands.
- Use `scripts/Invoke-SFVerify.ps1` to run the project's standardized verify sequence.
