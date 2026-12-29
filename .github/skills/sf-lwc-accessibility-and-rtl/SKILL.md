---
name: sf-lwc-accessibility-and-rtl
description: Use when auditing or implementing WCAG 2.1 AA accessibility, ARIA attributes, keyboard navigation, automated Jest accessibility tests (@sa11y/jest), and right-to-left (RTL) localization in LWC/Experience Cloud.
---

# LWC Accessibility (a11y) & RTL Validation

## 1. Core WCAG 2.1 AA Requirements in LWC
- **Semantic HTML**: use `<button>`, `<a>`, `<nav>`, `<main>`, `<table>` with `<thead>`/`<th>` rather than clickable `<div>` or `<span>`.
- **Labels & Names**: every input/control needs a visible `<label>` or meaningful `aria-label` / `aria-labelledby`. Icon-only buttons (`lightning-button-icon`) require descriptive `alternative-text`.
- **Keyboard Navigation**: every interactive element must be reachable via `Tab`, activatable via `Enter`/`Space`, and modals/menus must trap focus and close on `Escape` (returning focus to the trigger!).
- **Dynamic Updates**: announce asynchronous status/validation updates using `aria-live="polite"` (or `role="alert"` for critical errors).
- **Color & Contrast**: never convey status by color alone (pair with icon/text!). Maintain ≥ 4.5:1 contrast.
- **Heading Hierarchy**: logical `<h1>` → `<h2>` → `<h3>` order without skipping levels arbitrarily.

## 2. Automated Jest Accessibility Testing (`@sa11y/jest`)
```javascript
import { createElement } from 'lwc';
import MyComponent from 'c/myComponent';

it('has no accessibility violations', async () => {
    const element = createElement('c-my-component', { is: MyComponent });
    document.body.appendChild(element);
    await Promise.resolve();
    await expect(element).toBeAccessible();
});
```
Always test **populated, loading, empty, and error states** for a11y regressions!

## 3. Right-to-Left (RTL) Layout Validation
For global/multi-language orgs (Arabic, Hebrew, etc.):
- Use **logical CSS properties** (`margin-inline-start`, `padding-inline-end`, `inset-inline-start`, `text-align: start`) instead of physical `left`/`right`.
- Use SLDS directional utilities (`slds-p-around_*`, `slds-m-left_*` awareness — check SLDS mirroring behavior).
- Mirror directional icons (`chevronright`, `back`, `forward`) appropriately when `dir="rtl"`.
- Store all user-facing strings in **Custom Labels** so translations never break layouts or overflow fixed widths!
