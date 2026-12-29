---
name: sf-apex-testing
description: Use when writing or updating Salesforce Apex unit tests, test data factories, HTTP callout mocks, StubProvider unit mocks, bulk tests, and permission-based System.runAs tests.
---

# Salesforce Apex Testing Standards

## 1. Core Quality Targets
- Minimum coverage target: read `salesforce.minimumCodeCoverage` in `sdlc.config.json` (default **≥ 85%**, well above Salesforce's 75% deploy floor).
- Coverage is a byproduct of behavior testing — **every test must contain meaningful `Assert.*` statements** (prefer `System.Assert` class over legacy `System.assertEquals`).
- **Never** use `@IsTest(SeeAllData=true)` unless testing a platform feature that strictly requires it (document why).
- Use `@TestSetup` to create shared baseline test data once per test class to stay fast and under governor limits.

## 2. Mandatory Test Scenarios Matrix
For each feature/story, include:
1. **Positive path**: expected inputs produce exact expected DB/return state.
2. **Negative / validation path**: invalid inputs, missing required fields, or business rule failures throw/surface expected errors without corrupting data.
3. **Bulk test (200 records)**: proves trigger/service/invocable is bulkified and passes governor limits cleanly.
4. **Edge cases**: nulls, empty lists, boundary values, duplicate records, inactive references.
5. **Security / Persona test (`System.runAs`)**: verify least-privilege user WITH the required Permission Set succeeds AND restricted user WITHOUT permission is denied / stripped cleanly.
6. **Async test**: wrap `Queueable`, `Batch`, `Platform Event` (`Test.getEventBus().deliver()`) inside `Test.startTest()` / `Test.stopTest()` and assert side effects.

## 3. Mocking External Dependencies
- **HTTP Callouts**: implement `HttpCalloutMock` (or `MultiStaticResourceCalloutMock`) covering `200`, `4xx`, `5xx`, and timeout/exception responses.
- **Unit Isolation**: use `System.StubProvider` or dependency-injected interfaces for mocking Selector/Service layers in fast pure unit tests.
- **Email / Messaging**: verify `Limits.getEmailInvocations()` inside `Test.startTest()`/`Test.stopTest()`.

## 4. Test Naming & Hygiene
- Name tests clearly: `<methodOrScenario>_<condition>_<expectedOutcome>` (e.g., `calculateDiscount_vipAccount_appliesTwentyPercent`).
- Reuse the project's existing **Test Data Factory**; never duplicate bulky inline SObject setup across dozens of test classes.
- Reset test state properly; assert both record values AND absence of unintended side effects.
- Every `Test.startTest()` gets its own matching `Test.stopTest()`.
