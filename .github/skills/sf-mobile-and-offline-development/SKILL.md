---
name: sf-mobile-and-offline-development
description: Use when building mobile-first Salesforce apps/LWCs, integrating native device capabilities (barcode, geolocation, contacts, biometrics, calendar), or validating offline-first briefcase and GraphQL priming.
---

# Mobile & Offline-First Salesforce Development

## 1. Native Device Capabilities (`lightning/mobileCapabilities`)
- Always check **`service.isAvailable()`** before invoking BarcodeScanner, LocationService, ContactsService, BiometricsService, DocumentScanner, or CalendarService!
- Provide a graceful web/desktop fallback UI when native capability is unavailable.
- Request minimum OS permissions just-in-time with clear rationale copy, and **never persist sensitive scanned data/location history** insecurely in browser storage.

## 2. Offline-First & Briefcase Priming
- Prefer **LDS (`uiRecordApi`)** and **GraphQL Wire Adapter** — Salesforce Mobile offline caching automatically primes supported LDS/GraphQL queries!
- Avoid relying on `@AuraEnabled` imperative Apex calls in offline workflows (they fail when disconnected!).
- Test **offline validation** against Briefcase Builder rules:
  - Are all referenced objects, fields, and lookup relationships included in the Mobile Briefcase / offline priming config?
  - Are formulas, quick actions, and picklists supported offline?
  - Does the component handle **pending offline drafts**, sync conflict resolution, and reconnect retry banners cleanly?

## 3. Mobile UX Hygiene
- Keep touch targets ≥ **44×44 px**, limit dense multi-column tables (use stacked cards/compact lists on narrow viewports).
- Test across small screens, slow 3G latency, and airplane mode (disconnected states).
