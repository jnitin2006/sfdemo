---
applyTo: "**/aura/**/*"
---
# Aura Legacy Component Rules

- For new UI requirements, prefer **LWC** over Aura unless extending a tightly coupled existing Aura bundle or implementing a capability not supported in LWC.
- In `brownfield` mode, keep edits minimal and avoid breaking existing Aura events, attributes, or Lightning App/Community placements.
- Escape output safely, never build raw HTML strings from user input, and enforce all CRUD/FLS/sharing checks in the Apex controller.
- Never hardcode URLs, tokens, or Record IDs in Aura controllers/helpers.
- When refactoring substantially, consider wrapping a new LWC inside the Aura shell (strangler pattern).
