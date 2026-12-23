# 0.1.81 — online match reliability
- Read the current match first, skip unrelated background RPCs during active turns, avoid reentrant polling, back off on transport failure.
- Keep an unsynced draft in memory on an uncertain HTTP failure. Reconcile against same account, match, turn, hand and server baseline before retrying. A server-confirmed draft or remote change wins. Avoid leaving/switching or using a booster while a draft is unresolved.
- Uncertain submit reuses the original UUID and payload; stale/definitive errors are handled by the server. No automatic retry of non-idempotent room creation. Server still determines deadlines; unsent drafts cannot be guaranteed credit after timeout. Pending local draft is not durable after process termination.
- Added targeted GDScript test. Full device verification remains required. No commerce changes.
