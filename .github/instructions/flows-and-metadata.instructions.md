---
applyTo: "**/*.flow-meta.xml,**/*.object-meta.xml,**/*.field-meta.xml,**/*.validationRule-meta.xml,**/*.layout-meta.xml,**/*.flexipage-meta.xml,**/*.customMetadata/**/*"
---
# Flows & Declarative Metadata Rules

- Always check existing automation (Flows, Triggers, Workflow Rules, Process Builders) on the same object before adding a new Flow or rule.
- Prefer Before-Save Record-Triggered Flows for fast same-record field updates; use After-Save Flows for related records, emails, and async/subflow orchestration.
- Include explicit **Entry Criteria** on every Record-Triggered Flow to prevent unnecessary executions and recursion.
- Bulkify Flows: never put Get Records / Create / Update / Delete elements inside Loops.
- Add Fault Paths on DML and Action elements with structured error logging or user-friendly error messages.
- Reuse existing Subflows, Custom Metadata Types, Global Value Sets, and Custom Labels instead of duplicating logic/values.
- Never hardcode Record IDs, emails, or environment URLs in Flows or Validation Rules — reference Custom Metadata, DeveloperName, or Labels.
- Preserve existing field API names and picklist API values in `brownfield` orgs to prevent breaking integrations, reports, or downstream automation.
