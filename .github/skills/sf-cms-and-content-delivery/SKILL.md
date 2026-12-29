---
name: sf-cms-and-content-delivery
description: Use when working with Salesforce CMS / Digital Experiences, authoring structured content types, creating/applying CMS brands and themes, or rendering/searching CMS content in LWR/Experience Cloud.
---

# Salesforce CMS & Structured Content Delivery

## 1. Reuse Existing Content Types & Channels
- Search existing CMS Content Types, Enhanced CMS workspaces, and public/restricted channels before creating new types.
- Check whether standard types (News, Image, Document) already satisfy the story.

## 2. Custom Content Type Design
- Keep node schemas semantic and minimal (title, body, excerpt, media reference, CTA URL, taxonomy tags).
- Mark fields with accurate node types (`TEXT`, `RTE`, `IMG`, `URL`, `DATE`, `BOOL`), help descriptions, and localization settings.
- Plan **multilingual fallback** behavior early for global portals.

## 3. Rendering & Brand Application
- Apply CMS **Brand** tokens consistently (colors, typography, spacing, logo alt text) mapped to SLDS 2 styling hooks.
- Always render **RTE** content safely through sanitized platform components (never unescaped raw `innerHTML`).
- Validate **CTA URLs** (allow `https:`, `http:`, relative paths — block `javascript:`).
- Provide graceful placeholder/fallback UI when content items are unpublished, archived, or missing optional images.

## 4. Access & Search
- Verify **channel membership & site access**: ensure internal-only CMS workspaces are never exposed to unauthenticated Guest Users!
- Set proper `alt` text on all CMS media items for accessibility and SEO.
