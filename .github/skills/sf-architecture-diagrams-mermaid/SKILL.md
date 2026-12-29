---
name: sf-architecture-diagrams-mermaid
description: Use when generating Mermaid diagrams to visualize Salesforce architecture, ERDs (data models), integration sequence flows, automation order-of-execution, or CI/CD deployment workflows in plans, docs, or PRs.
---

# Salesforce Architecture Diagrams (Mermaid)

Use Mermaid fenced code blocks (` ```mermaid `) inside implementation plans, documentation, and PR descriptions whenever visual clarity beats walls of text.

## 1. Supported Diagram Types & Best Uses
- **`erDiagram`**: Custom Objects, Lookup vs Master-Detail cardinality, External IDs, key fields.
- **`sequenceDiagram`**: LWC → Apex Controller → Service → External API (Named Credential) → Platform Event → UI updates.
- **`flowchart TD` / `flowchart LR`**: Record-Triggered Flow logic, Trigger Handler routing, order-of-execution, SDLC/CI-CD pipelines, brownfield coexistence maps.
- **`stateDiagram-v2`**: Record lifecycle / status transitions (Case, Order, Opportunity, custom approval states).
- **`classDiagram`**: Selector / Domain / Service / Interface layering & `StubProvider` seams.

## 2. Syntax Safety Rules
- Always quote labels containing parentheses, brackets, colons, or slashes: `A["AccountService (with sharing)"]`.
- Avoid raw HTML tags inside Mermaid node labels.
- Keep diagrams focused (≤ 15–20 nodes) — split huge org maps into domain-specific diagrams!
- Never include real secrets, tokens, internal IPs, or customer PII in diagram labels.

## 3. Example — Salesforce Layered Request Flow
```mermaid
sequenceDiagram
    participant U as User (LWC)
    participant C as AccountController
    participant S as AccountService
    participant Q as AccountSelector
    participant E as External API (Named Credential)
    U->>C: saveAccount(dto)
    C->>S: updateWithSync(dto)
    S->>Q: selectByIds(ids) [WITH USER_MODE]
    S->>E: POST callout:ERP_API/accounts
    E-->>S: 200 OK
    S-->>C: DTO result
    C-->>U: Toast success
```
