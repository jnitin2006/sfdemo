---
name: sf-lightning-apps-and-tabs
description: Use when creating or updating Salesforce Custom Applications, Custom Tabs, Console/Standard navigation, Utility Bars, App Branding, and App-level Permission Set assignments.
---

# Lightning Apps, Tabs & Navigation Configuration

## 1. Reuse Before Creating New Apps
- Adding a new Custom App (`CustomApplication`) clutters the App Launcher — first check if the new tab/feature fits an existing persona App.
- Create a new App only for a distinct business persona, console workspace, or standalone product module.

## 2. Navigation & UX Design
- **Standard Navigation**: best for CRM/operations roles jumping between lists/dashboards.
- **Console Navigation**: best for Service agents / high-throughput case or order processors needing multi-tab + split view + Omni-Channel utility bar.
- Configure explicit **App Action Overrides**, **Utility Bar** (e.g., History, Notes, Softphone, Omni-Channel), and clean **Branding** (`brand.headerColor` with accessible contrast).
- Limit top navigation tabs to the **7–9 highest-frequency items** per persona.

## 3. Custom Tabs
- Match Tab Style icons carefully for visual distinction.
- Types: **Custom Object Tab**, **Lightning Component Tab** (LWC with `lightning__Tab` target), **Lightning Page Tab** (App FlexiPage), or **Web Tab** (HTTPS only — verify CSP/Trusted URLs!).

## 4. Access & Deployment Hygiene
- Grant App Visibility (`applicationVisibilities`) and Tab Visibility (`tabSettings`) via **Permission Sets**, not Profiles!
- Verify `profileActionOverrides` in retrieved `CustomApplication` XML before deploying in `brownfield` orgs to prevent overwriting unrelated org assignments.
- Remember to test navigation under the **target persona user** (not System Admin).
