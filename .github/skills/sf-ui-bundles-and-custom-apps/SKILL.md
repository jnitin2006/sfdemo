---
name: sf-ui-bundles-and-custom-apps
description: Use when building modern Salesforce Experience UI Bundles (React/SPA custom apps hosted in Salesforce), integrating Salesforce data access, file uploads, MFA, localization, or 2GP UI bundle deployment.
---

# Experience UI Bundles & Custom Frontend Apps

## 1. Architecture & Hosting
- Confirm whether the story is best served by **native LWC/FlexiPage** (preferred for standard CRM UI) vs an **Experience UI Bundle** (custom SPA/app experience when full frontend control is justified).
- Structure cleanly: UI bundle frontend source, typed API/data-access layer, metadata manifest, and unit/build checks.
- Keep Salesforce org URLs, client IDs, and API versions completely configurable — never hardcoded!

## 2. Security, Auth & Data Access
- Enforce **MFA** and session expiry/re-auth flows cleanly for authenticated custom apps.
- Route all Salesforce data operations through authorized server/API boundaries enforcing **CRUD/FLS and sharing** — never bypass access controls in the frontend!
- **File Uploads**: validate MIME type, file extension allow-list, and max byte size **both client-side AND server-side**; store via Salesforce ContentVersion/Files with safe sharing links (never executable/HTML attachments served inline!).
- Configure exact **CORS / Trusted URLs / CSP** allow-lists (zero wildcards).

## 3. Localization & Packaging
- Externalize every UI string into translation bundles / Custom Labels (never hardcode copy).
- Support RTL layouts and locale-aware number/date/currency formatting (`Intl.*`).
- Test bundling, static asset hashing, and **2GP / sandbox deployment** cleanly before PR.
- Keep bundle size lean (code-split routes, lazy-load heavy dependencies).
