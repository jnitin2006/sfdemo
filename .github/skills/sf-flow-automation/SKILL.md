---
name: sf-flow-automation
description: Use when building, modifying, reviewing, or debugging Salesforce Flows (Record-Triggered, Screen, Autolaunched, Scheduled, Platform Event) and planning Flow vs Apex or Workflow/Process Builder migration.
---

# Salesforce Flow Automation Standards

## 1. Flow vs Apex Decision Matrix
- **Prefer Flow** for: straightforward same-record field updates (Before-Save), guided UI wizards (Screen Flows), standard notifications/approvals, low-complexity record creation, declarative orchestration calling reusable Invocable Apex.
- **Prefer Apex** for: complex multi-object algorithms, heavy collection transforms, >2,000 element loop risk, strict unit-test-driven core business logic, intricate retry/callout parsing, high-throughput trigger paths where CPU budget is tight.
- **Hybrid (Best Practice)**: Flow handles orchestration & admin configurability; bulkified `@InvocableMethod` Apex handles complex logic.

## 2. Record-Triggered Flow Rules
- Check **all** existing Flows, Triggers, Process Builders, and Workflow Rules on the same object first.
- Use **Before-Save (Fast Field Updates)** whenever only updating fields on the triggering record (no DML cost, ~10x faster!).
- Use **After-Save (Actions & Related Records)** for related records, emails, async paths, and subflows.
- Set tight **Entry Criteria** (`Only when a record is updated to meet the condition requirements` or `ISCHANGED` formulas) to prevent needless executions and recursion.
- Set explicit **Trigger Order** when multiple Record-Triggered Flows intentionally coexist on the same object.
- Include **Custom Permission / CMDT bypass** check when the org supports automation bypasses.

## 3. Bulkification & Error Handling
- **Never** place `Get Records`, `Create Records`, `Update Records`, `Delete Records`, or DML-performing Subflows **inside a Loop**. Collect records into a collection variable inside the loop and execute ONE DML element after the loop.
- Always wire **Fault Paths** on DML, Subflow, and Action elements to a shared error logging Subflow or friendly Screen error.
- Avoid hardcoding Record IDs, Queue IDs, User IDs, email addresses, or URLs — look up via `DeveloperName`, Custom Metadata, or Custom Labels.

## 4. Reuse, Modularity & Naming
- Decompose shared logic into **Autolaunched Subflows** (input/output variables clearly typed & described).
- Follow the team's Flow naming pattern (e.g., `Case_RT_After_SetSLA`) and match existing Flows in brownfield orgs.
- Populate Flow `Description` and element descriptions with the JIRA ID and business intent.

## 5. Security & Execution Context
- Default to **User Context** (`System Mode` only when strictly required for cross-object internal automation and documented in the plan/PR!).
- Never expose sensitive data via Screen Flows running in `System Context Without Sharing` for low-privilege or guest users.

## 6. Verification Checklist
- [ ] Zero DML/SOQL elements inside loops
- [ ] Entry criteria prevents recursion & unnecessary runs
- [ ] Fault paths present on all DML/Actions
- [ ] Checked coexistence with existing Triggers/Flows/Workflows/Process Builders
- [ ] Zero hardcoded IDs or URLs
- [ ] Activated version aligned with git XML metadata & API version
