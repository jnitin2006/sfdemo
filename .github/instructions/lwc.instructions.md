---
applyTo: "**/lwc/**/*"
---
# Lightning Web Components (LWC) Rules

- Reuse existing shared LWCs, utility JS modules, and Custom Labels before creating new ones.
- Prefer Lightning Data Service (`@wire(getRecord)`, `uiRecordApi`, `lightning-record-form`, GraphQL wire adapter) before writing custom Apex controllers.
- Keep components accessible (ARIA labels, keyboard navigation, semantic HTML, SLDS classes, color contrast).
- Handle loading, empty, and error states gracefully with user-friendly messages (never expose raw stack traces or sensitive IDs).
- Comply with Lightning Web Security (LWS): avoid unsafe DOM APIs, avoid `innerHTML` with untrusted content, and never store secrets/PII in `localStorage`/`sessionStorage`/`console.log`.
- Enforce all authorization and validation server-side; client-side validation is UX only.
- Keep `@api` public surface minimal and documented; use `CustomEvent` for child-to-parent and Lightning Message Service (LMS) for cross-DOM communication.
- Include Jest unit tests covering rendering, user interaction, wire/imperative responses, and error paths.
