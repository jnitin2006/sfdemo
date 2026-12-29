---
name: sf-code-analyzer-and-apexguru
description: Use when configuring or running Salesforce Code Analyzer (PMD, ESLint, Regex, Graph Engine, Flow Scanner), authoring custom static-analysis rules, or remediating ApexGuru performance findings.
---

# Salesforce Code Analyzer & ApexGuru Performance Scanning

## 1. Running Code Analyzer (`sf code-analyzer`)
Always scan **changed files first** for fast brownfield feedback, and target the full package directory in CI or greenfield builds:
```powershell
# Run default engines on changed/target directory
sf code-analyzer run --target force-app/main/default --view table

# Export SARIF or JSON report for PR/CI gates
sf code-analyzer run --target force-app/main/default --output-file .sdlc/reports/code-analyzer.json

# Filter by severity (1=Critical, 2=High, 3=Moderate, 4=Low, 5=Info)
sf code-analyzer run --target force-app/main/default --severity-threshold 2

# List available rules and engines
sf code-analyzer rules --view table
```
Check `salesforce.codeAnalyzer.failOnSeverity` in `sdlc.config.json` (default `2`).

## 2. Custom Rules & Config (`code-analyzer.yml`)
- Suppress false positives **narrowly** (inline `@SuppressWarnings` with JIRA/justification comment) — NEVER disable entire security categories globally!
- Add project-specific Regex/PMD rules for:
  - Banned hardcoded Record IDs (`[a-zA-Z0-9]{15,18}` patterns where appropriate)
  - Banned `System.debug` in production classes or `console.log` in LWCs
  - Enforcing `with sharing` / `inherited sharing` and custom logging wrapper usage
  - Enforcing project naming prefixes/suffixes from `sdlc.config.json`

## 3. ApexGuru Anti-Patterns & Performance Triage
When reviewing ApexGuru or high-severity performance findings:
| Finding | Remediation |
|---------|-------------|
| SOQL / DML inside loops | Collect IDs → bulk query into `Map` → single DML outside loop |
| Non-selective SOQL / table scan | Filter on indexed fields, replace leading wildcards/negative checks |
| Unbounded SOQL without `LIMIT` | Add selective `WHERE` + `LIMIT` or switch to Batch/SOQL `for` loop |
| Expensive `Schema.getGlobalDescribe()` in loops | Cache describe results using `Schema.describeSObjects(List<String>)` |
| Redundant identical SOQL in same transaction | Route through Selector with scoped transaction cache |
| Unused / dead code paths | Remove carefully in greenfield; deprecate safely in brownfield |

## 4. Verification Rule
Report exact rule name, severity, file, and line number. Clearly mark Code Analyzer as **SKIPPED (not installed)** if the CLI plugin isn't present — never claim it passed without running it!
