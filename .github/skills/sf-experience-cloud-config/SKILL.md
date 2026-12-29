---
name: sf-experience-cloud-config
description: Use when building, modifying, or securing Salesforce Experience Cloud sites (LWR or Aura), guest user access, sharing sets, guest sharing rules, CMS content, and CSP/Trusted URLs.
---

# Salesforce Experience Cloud Configuration & Security

Experience Cloud sites are **internet-facing** — security errors here carry extreme blast radius.

## 1. Site Architecture
- Prefer **LWR (Lightning Web Runtime)** sites with **LWCs** for new portals (performance, modern dev experience, CSP compliance).
- In `brownfield` Aura sites, keep changes minimal and verify theme/layout compatibility before publishing.
- Reuse CMS content types, design tokens, and shared LWCs across pages.

## 2. Guest User Security (CRITICAL)
- Default **external OWD** for sensitive objects to **Private**.
- **Never** grant Guest User Profiles: `Edit`, `Delete`, `Modify All`, `View All`, or broad read access on PII/internal objects.
- Keep **Guest Sharing Rules** narrowly scoped (criteria-based only, read-only, exact public statuses/flags — never blanket rules!).
- For public form submissions (e.g., Web-to-Case / lead intake), validate inputs strictly (rate limit, reCAPTCHA/bot protection, field allow-list, server-side sanitize) and never return existing record details based on user-supplied emails or IDs (IDOR / enumeration risk!).
- Avoid `without sharing` controllers exposed to Guest Users unless rigorously reviewed and returning only intentionally public, non-PII fields.

## 3. Authenticated External Users
- Use **Sharing Sets** (for Customer/Partner Community licenses) or Apex Managed Sharing carefully scoped to the user's Account/Contact.
- Prevent horizontal privilege escalation (IDOR): ALWAYS verify server-side that a requested `recordId` belongs to the logged-in portal user's scope.

## 4. CSP & Trusted URLs
- Add only exact HTTPS origins needed under **Trusted URLs** (never wildcards `*`).
- Verify CORS allow-lists and cookie/session behavior for external embeds.

## 5. Verification Checklist
- [ ] Tested with actual **Guest User** and **External Community User** personas (not just System Admin!)
- [ ] Zero IDOR / record enumeration via Apex parameters
- [ ] Guest Sharing Rules narrowly filtered
- [ ] No internal-only Custom Labels, field values, or stack traces leaked externally
