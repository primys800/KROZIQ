# KROZIQ deletion requests — phase 1
Status: authenticated in-app request intake only, not a complete public deletion service. Do not claim the user has been deleted when a request is pending.

Profile > Видалити акаунт > type ВИДАЛИТИ > Подати запит. Server derives the user ID from auth.uid(), accepts one durable request per user, returns an opaque request ID and timestamp, and reports pending on subsequent visits. Private queue has RLS and no client grants. No account, balance, match, receipt or auth credential is destroyed on submission.

## Remaining release blockers
- Implement and test a privileged deletion processor, including all auth identities/sessions, user-owned data, opponent references, pending notifications and push devices. Decide how to preserve fair settlement/other-player history without retaining unnecessary personal data.
- Design retention for fraud-prevention and legally required financial records, including ad receipt replay protection. Paid purchases remain disabled.
- Confirm developer contact, processing deadline and retention policy; provide a functional public web request path and identity verification for users without the app.
- Provide reliable operator review and processing of pending requests, failure recovery, and a privacy notice. Do not publish until these are implemented and verified.
- Test only disposable accounts with synthetic data. Never remove real users as part of a migration or automated test.

Admin inspection: authorized project administrator may query kroziq_private.account_deletion_requests in Supabase SQL editor. Do not expose this table or credentials to clients.

## Phase 2 — administrator processing (029)
After verifying an explicit pending request, a database administrator can call `select kroziq_private.process_account_deletion('<request UUID>');` in a short maintenance transaction. No automatic schedule or client access. Active games must finish; pending ad rewards must settle or expire. Paid receipts and owned Storage objects require separate review. The transaction removes the user, auth identities/sessions by cascade, match details and related notifications. Opponent account balances and cumulative rating counters are preserved, but match-derived history and period statistics lose the removed games. Receipt transaction IDs are retained only as unlinked SHA-256 digests to prevent replay; retention duration requires owner/privacy review. Existing JWTs can remain valid until expiry; FK checks prevent recreating a deleted account and match membership is removed, but some read-only RPCs may still accept a previously issued token. Backups/provider logs are not purged by this SQL procedure. Before publication implement an external verified request path, operator service deadline, policy and outstanding token-access review. Do not execute on real users as a test.

## Phase 3 — external request path (0.1.86)
GitHub Pages branch gh-pages commit 07dc61b34037626cc30ea12f99281289f6bde792 adds a bilingual email/password form at https://primys800.github.io/KROZIQ/data-deletion.html. It uses the public publishable key, Supabase Auth and the existing authenticated status/request RPCs. Passwords and access tokens are not persisted by the page. Google/Facebook/guest/lost-access requests use the existing support email shown on the site, with administrator identity verification; no new OAuth callback or allowlist change. Privacy disclosures updated for FCM, test AdMob/UMP, receipt digests and deletion. The app links to both pages from sign-in and profile. Verify live deployment, browser login and request flow using disposable accounts, and operator support availability/identity verification before public release. Final retention periods, developer identity and response deadline still need owner approval.

## Phase 4 — deleted-user RPC guard (030)
Each authenticated game RPC checks that auth.uid() still exists in auth.users; a previously issued token of a deleted user is rejected with PT401. This does not revoke external provider credentials or guarantee immediate rejection on non-game services. Add the guard to new client RPCs; test coverage checks for omissions.
