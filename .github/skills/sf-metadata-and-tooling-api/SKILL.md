---
name: sf-metadata-and-tooling-api
description: Use when inspecting Salesforce Metadata API XML structures, discovering org metadata types, querying Tooling API entities, or grounding design decisions in live org schema before writing code or XML.
---

# Metadata API, Tooling API & Org Discovery

Never guess Metadata API XML tag names, enum values, or org object schemas — **ground against real org/source definitions first**.

## 1. Read-Only Org Discovery Commands
```powershell
# List all metadata types supported in the target org/API version
sf org list metadata-types --target-org <alias> --json

# List instances of a specific metadata type (e.g., Flow, NamedCredential, CustomObject)
sf org list metadata --metadata-type Flow --target-org <alias>
sf org list metadata --metadata-type CustomMetadata --target-org <alias>

# Inspect object fields, picklists, relationships, and record types
sf sobject describe --sobject Account --target-org <alias> --json
sf sobject list --sobject custom --target-org <alias>
```

## 2. High-Value Tooling API Queries (Read-Only)
```powershell
# Active Flows & Process Builders on an object
sf data query --use-tooling-api --target-org <alias> --query "SELECT ApiName, Label, ProcessType, TriggerType, ActiveVersionId FROM FlowDefinitionView WHERE IsActive = true"

# Triggers and execution status
sf data query --use-tooling-api --target-org <alias> --query "SELECT Name, TableEnumOrId, Status, UsageBeforeInsert, UsageAfterInsert, UsageBeforeUpdate, UsageAfterUpdate FROM ApexTrigger"

# Active Validation Rules
sf data query --use-tooling-api --target-org <alias> --query "SELECT EntityDefinition.QualifiedApiName, ValidationName, Active FROM ValidationRule WHERE Active = true"

# Recent Apex test coverage summary
sf data query --use-tooling-api --target-org <alias> --query "SELECT ApexClassOrTrigger.Name, NumLinesCovered, NumLinesUncovered FROM ApexCodeCoverageAggregate ORDER BY NumLinesUncovered DESC LIMIT 20"

# Custom Metadata Types & installed packages
sf data query --use-tooling-api --target-org <alias> --query "SELECT SubscriberPackage.Name, SubscriberPackageVersion.MajorVersion, SubscriberPackageVersion.MinorVersion FROM InstalledSubscriberPackage"
```

## 3. XML Schema Verification Rules
- Always match `<apiVersion>` across all companion `-meta.xml` files with `sdlc.config.json`.
- For unfamiliar Metadata API types, retrieve one existing sample from the sandbox (or check `force-app/` neighbors) before authoring XML from scratch.
- Keep XML well-formed (UTF-8, single root element, valid namespaces `http://soap.sforce.com/2006/04/metadata`).
