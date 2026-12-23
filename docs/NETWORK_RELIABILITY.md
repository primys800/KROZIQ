# 0.1.81 — online match reliability
- Read the current match first, skip unrelated background RPCs during active turns, avoid reentrant polling, back off on transport failure.
- Keep an unsynced draft in memory on an uncertain HTTP failure. Reconcile against same account, match, turn, hand and server baseline before retrying. A server-confirmed draft or remote change wins. Avoid leaving/switching or using a booster while a draft is unresolved.
- Uncertain submit reuses the original UUID and payload; stale/definitive errors are handled by the server. No automatic retry of non-idempotent room creation. Server still determines deadlines; unsent drafts cannot be guaranteed credit after timeout. Pending local draft is not durable after process termination.
- Added targeted GDScript test. Full device verification remains required. No commerce changes.

## 0.1.82 — incremental board rendering
Both online and offline game grids reuse unchanged cell controls, including clue faces and blanks, instead of clearing the entire grid on every placement. Changed cells are rebuilt in their original index; match identity and grid size invalidate the cache. The rack and booster controls still follow the existing render path. No rules, economy or visual changes. Targeted cache test added; real-device performance and drag interactions remain to be measured.
