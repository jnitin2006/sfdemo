---
name: sf-org-and-scratch-management
description: Use when configuring Dev Hub, managing Salesforce scratch orgs, project-scratch-def.json, Org Shapes, Org Snapshots, switching default orgs, and tracking org expiration/limits.
---

# Org, Dev Hub & Scratch Org Lifecycle Management

## 1. Org Selection & Switching
```powershell
# List all authenticated orgs and check expirations
sf org list --all

# Set default target org for local workspace (does NOT affect other developers)
sf config set target-org=<alias>

# Inspect org details, edition, API version, instance URL
sf org display --target-org <alias>

# Check org limits (API requests, storage, async Apex, etc.)
sf org list limits --target-org <alias>
```
Always keep each pipeline stage's `orgAlias` in `sdlc.config.json` aligned with its non-production environment, and never override `protectedOrgAliases` checks.

## 2. Scratch Org Definitions (`config/project-scratch-def.json`)
- Mirror production edition, **features** (e.g., `EnableSetPasswordInApi`, `ServiceCloud`, `Communities`, `PersonAccounts`), and **settings** accurately — avoid enabling random features that don't exist in target orgs!
- Prefer **Org Shapes** (`sf org create shape`) when matching a complex production/brownfield org's exact licenses & edition.
- Prefer **Org Snapshots** (`sf org create snapshot`) when scratch org creation involves slow managed-package installs or baseline metadata seeding.
- Keep `hasSampleData: false` for deterministic CI/CD builds; seed test data via `sf data import tree`.

## 3. Common Commands
```powershell
# Create a scratch org from definition
sf org create scratch --definition-file config/project-scratch-def.json --alias dev-scratch --duration-days 7 --set-default

# Create Org Shape from source org (Dev Hub linked)
sf org create shape --target-org <source-alias>

# Delete expired or completed feature scratch org
sf org delete scratch --target-org dev-scratch --no-prompt

# Open org safely in browser
sf org open --target-org <alias>
```

## 4. Hygiene
- Track trial/scratch org expiration dates before starting multi-day stories.
- Store auth only via `sf org login web` — never commit auth URLs or `.sfdx/` / `.sf/`.
- Clean up stale scratch orgs promptly to stay within Dev Hub active-scratch-org limits.
