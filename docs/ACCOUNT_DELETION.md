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
