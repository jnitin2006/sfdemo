---
name: sf-apex-debugging-and-logs
description: Use when capturing and analyzing Salesforce Apex debug logs, trace flags, governor-limit violations, CPU/heap bottlenecks, exceptions, and runtime troubleshooting.
---

# Apex Debugging, Trace Flags & Log Analysis

## 1. Capturing Logs Safely (`sf` CLI)
```powershell
# Tail live debug logs for troubleshooting in non-prod
sf apex tail log --target-org <alias> --color

# List recent debug logs
sf apex list log --target-org <alias>

# Fetch a specific log body
sf apex get log --log-id <07L...> --target-org <alias> --output-dir .sdlc/logs

# Execute quick read-only diagnostic anonymous Apex (NEVER DML on prod!)
sf apex run --file scripts/apex/diagnose.apex --target-org <alias>
```
Store downloaded logs under `.sdlc/logs/` (git-ignored!) so debug dumps containing record IDs or payloads are never committed.

## 2. Targeted Log Analysis Workflow
1. Search for **`FATAL_ERROR`**, **`EXCEPTION_THROWN`**, **`VALIDATION_FAIL`**, or **`FLOW_ELEMENT_ERROR`**.
2. Inspect **`LIMIT_USAGE_FOR_NS`** at the bottom of each execution block (watch SOQL ≥ 60/100, DML ≥ 90/150, CPU ≥ 6000/10000 ms, Heap ≥ 4/6 MB).
3. Identify **`SOQL_EXECUTE_BEGIN`** counts — repeated identical queries signal a loop query or missing Selector cache!
4. Inspect **`CODE_UNIT_STARTED`** / **`FLOW_START_INTERVIEW`** sequences to pinpoint unintended trigger/Flow recursion or Workflow re-entry.
5. Check **`CALLOUT_REQUEST`** / **`CALLOUT_RESPONSE`** durations for timeout risk (never log auth headers or tokens).

## 3. Root-Cause Remediation Patterns
- Repeated SOQL in loop → bulkify with `Set<Id>` + `Map<Id, SObject>` outside loop.
- CPU timeout → reduce nested loops (`O(n^2)` → `Map` lookup `O(n)`), filter tighter in SOQL, eliminate unnecessary regex/JSON serialization inside loops.
- Heap exceeded → use SOQL `for` loops, query minimal fields, clear large collections once processed, or move to Batch Apex.
- Lock contention (`UNABLE_TO_LOCK_ROW`) → sort parent IDs consistently, reduce transaction duration, move non-critical updates async (`Queueable`/Platform Event), avoid parent-skew hotspot owners.

## 4. Cleanup
Delete temporary developer `TraceFlag` records in shared sandboxes once debugging finishes to avoid log storage noise and overhead.
