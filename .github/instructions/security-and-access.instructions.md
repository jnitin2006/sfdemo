---
applyTo: "**/*.permissionset-meta.xml,**/*.permissionsetgroup-meta.xml,**/*.profile-meta.xml,**/*.sharingRules-meta.xml,**/*.connectedApp-meta.xml,**/*.externalCredential-meta.xml,**/*.namedCredential-meta.xml"
---
# Security & Access Management Metadata Rules

- Follow **least privilege**: grant only the exact object CRUD, field-level permissions, Apex classes, Flows, tabs, and custom permissions required by the story.
- Prefer **Permission Sets** and **Permission Set Groups** over modifying **Profiles** (flag any Profile edit for explicit developer approval).
- Never grant `Modify All Data`, `View All Data`, `Author Apex`, or broad `viewAllRecords`/`modifyAllRecords` unless explicitly required and security-approved.
- For Experience Cloud guest users, never grant edit/delete/view-all access on sensitive objects; strictly scope Guest Sharing Rules.
- Use **Named Credentials + External Credentials** for outbound integrations — never store passwords, API keys, or OAuth secrets in Custom Settings or Custom Metadata (unless encrypted/protected managed patterns approved by security).
- Keep Connected Apps / External Client Apps scoped to minimum OAuth scopes and explicit pre-authorized Permission Sets.
- Include a brief note in the implementation plan and PR explaining who gets the new/updated access and how it was tested with `System.runAs`.
