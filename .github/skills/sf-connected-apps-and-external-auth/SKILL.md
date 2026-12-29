---
name: sf-connected-apps-and-external-auth
description: Use when configuring Connected Apps, External Client Apps, OAuth 2.0 flows, External Credentials, Named Credentials, Remote Site Settings, or custom Salesforce Connect adapters.
---

# Connected Apps, External Client Apps & External Auth

## 1. External Client Apps (Preferred) vs Connected Apps
- For new inbound integrations, prefer **External Client Apps (ECAs)** (cleaner packaging, stricter separation of dev/admin config, better security posture).
- In `brownfield` orgs, maintain existing Connected Apps minimally without breaking active OAuth consumers.

## 2. OAuth Flow Selection (Least Privilege)
| Flow | Use Case | Guardrail |
|------|----------|-----------|
| **Client Credentials** | Machine-to-machine trusted integration | Run as dedicated **Integration User** license + narrow Permission Set |
| **JWT Bearer** | Server-to-server automated pipelines / middleware | Pre-authorize via Permission Set (`Admin approved users are pre-authorized`); rotate certs regularly |
| **Authorization Code + PKCE** | Interactive user-facing web/mobile apps | Mandatory PKCE, exact HTTPS callback URLs, zero implicit flow |

- Grant **minimum OAuth scopes** (`api`, `refresh_token` only if needed — avoid `full`!).
- **Never** embed client secrets, private keys, or consumer secrets in Git, Apex, or Custom Settings!
- Configure IP relaxation policies narrowly (`Enforce IP restrictions` wherever static egress IPs exist).

## 3. Outbound Auth: Named Credentials + External Credentials
- Always pair **Named Credential** (endpoint URL, timeout/callout options) with **External Credential** (authentication protocol + Principals).
- Map External Credential Principal access through **Permission Sets** (`externalCredentialPrincipalAccesses`) — never Profiles!
- Prefer Named Credentials over legacy Remote Site Settings whenever calling authenticated APIs.

## 4. Salesforce Connect Custom Adapters (`DataSource.Connection`)
- Implement `query`, `search`, `sync`, and CRUD methods bulk-safely using Named Credentials.
- Validate filter translation strictly (prevent injection into external OData/REST queries!).
- Set explicit timeouts and surface friendly error messages when external endpoints are degraded.
