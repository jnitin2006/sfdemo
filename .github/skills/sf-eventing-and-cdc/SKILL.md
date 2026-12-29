---
name: sf-eventing-and-cdc
description: Use when configuring Salesforce Platform Events, Change Data Capture (CDC), event subscriptions, Pub/Sub API, Replay IDs, Event Relays, and dead-letter/retry error handling.
---

# Event-Driven Architecture: Platform Events & CDC

## 1. Platform Events vs Change Data Capture (CDC)
| Feature | Best For |
|---------|----------|
| **Platform Events (`__e`)** | Custom business events, decoupled cross-domain orchestration, async error logging, outbound integration triggers |
| **Change Data Capture (`ChangeEvent`)** | Near-real-time replication of standard/custom record creates, updates, deletes, and undeletes to external systems |

## 2. Publishing Behavior & Reliability
- Choose publish behavior deliberately:
  - **`Publish After Commit`** (default for business events): fires only if DML transaction succeeds (prevents ghost events!).
  - **`Publish Immediately`** (best for **error logging**): fires even if transaction rolls back!
- Check `EventBus.publish()` `SaveResult` list for failures — never ignore failed publishes silently.

## 3. Subscribers, Batching & Replay Safety
- Apex Platform Event triggers process up to **2,000 events per batch** — keep triggers bulkified and set `PlatformEventSubscriberConfig` (`batchSize`, dedicated running `user`!) when hitting governor limits.
- Make subscribers **idempotent**: always assume **at-least-once delivery**! Deduplicate using an event UUID/correlation key.
- Handle transient errors explicitly with **`EventBus.RetryableException`** (bounded retries: check `EventBus.TriggerContext.currentContext().retries`!) and route exhausted events to a dead-letter / error log.
- Watch **event allocation limits** (daily published & delivered counts) before enabling CDC on high-churn objects!

## 4. External Subscriptions & Security
- External subscribers (Pub/Sub API / CometD) must store **Replay IDs** persistently (`-1` latest, `-2` earliest retained within 72h).
- Grant read/publish access via dedicated **Integration Permission Sets** (never over-privileged admin profiles!).
- Always test event triggers inside `Test.startTest(); EventBus.publish(...); Test.stopTest();` (or `Test.getEventBus().deliver()`).
