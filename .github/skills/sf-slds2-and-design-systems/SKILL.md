---
name: sf-slds2-and-design-systems
description: Use when styling Lightning Web Components or Experience Cloud sites, applying SLDS / SLDS 2 design tokens and styling hooks, migrating from SLDS 1 to SLDS 2, or validating design-system compliance.
---

# SLDS & SLDS 2 Design System Standards

## 1. Styling Hooks & Token First
- Use **SLDS utility classes** and **global/component styling hooks** (`--slds-g-color-*`, `--slds-g-spacing-*`, `--slds-g-radius-*`, `--slds-c-*`) instead of hardcoded hex colors, pixel margins, or brittle font sizes!
- Never target internal shadow-DOM markup of base `lightning-*` components.
- Avoid `!important` and deprecated Aura/SLDS v1 design tokens (`--lwc-*` tokens should migrate to `--slds-g-*` equivalents).

## 2. SLDS 1 → SLDS 2 Migration Checklist
1. Audit custom CSS for hardcoded hex colors, legacy `--lwc-*` variables, and rigid height/width assumptions.
2. Replace deprecated classes/utilities with SLDS 2-compatible equivalents.
3. Verify **dark/cosmos theme contrast**, border radii, density (Compact vs Comfy), and elevation visually.
4. Keep component CSS scoped tightly to the component's own host/elements (remember Shadow DOM encapsulation!).
5. Check third-party CSS or static resources for global selector leaks.

## 3. SLDS Validation Rules
- [ ] Zero hardcoded brand colors where semantic `--slds-g-*` tokens exist
- [ ] Text/background contrast meets WCAG 2.1 AA (≥ 4.5:1 normal text, ≥ 3:1 large text & UI controls)
- [ ] Responsive grid (`lightning-layout` / SLDS grid) works cleanly across Desktop, Tablet, and Mobile
- [ ] No unused CSS selectors or inline `style="..."` hacks
- [ ] Base Lightning components (`lightning-button`, `lightning-card`, `lightning-input`) reused before hand-coding controls
