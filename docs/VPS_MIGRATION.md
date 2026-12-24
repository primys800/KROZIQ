# KROZIQ: CloudAxis VPS Pro migration (staging first)
Status: preparation only. Managed project remains authoritative. No VPS access, no deployment, no cutover, no production credential copied. No Play publication; billing remains disabled.

## Target
CloudAxis Pro, Ubuntu 24.04 LTS, 2 vCPU, 4 GB RAM, 80 GB NVMe, 299 UAH/month as shown in owner's order form. 4 GB is a minimum configuration, not demonstrated 100-player capacity. Check public HTTPS ingress on shared IPv4 / provider proxy, persistent Docker volumes, DNS, outbound HTTPS and SSH before installation. Do not expose PostgreSQL, Supavisor or Studio publicly. Separate staging hostname and production hostname; no automatic fallback between writable servers.

On the new VPS console, run `bash scripts/vps_preflight.sh` after obtaining this reviewed repository script locally. It only prints host resource and listening-port information. Do not post passwords, private keys or connection strings. Decide swap/resource profile after inspecting the actual host. Pin the upstream Docker stack to a tested version compatible with the source database and service schemas; do not install a random latest image.

## Read-only inventory, 2026-12-24
Source PostgreSQL 17.12; database 44,881,587 bytes; auth users 4; game accounts 4; total online coins 796; matches 0 (active 0); storage objects 0. These numbers are a snapshot, not the final migration baseline. Recollect immediately before each backup and cutover.
Extensions: pg_cron, pg_net, pg_stat_statements, pgcrypto, plpgsql, supabase_vault, uuid-ossp.
Jobs: kroziq-match-clock (10 seconds), kroziq-field-clock (1 minute), kroziq-push-dispatch (30 seconds).
Game migrations 001–031. Clean install bundle is for empty databases only; never apply it on top of a restored production database.
Repo Edge Functions: kroziq-push and kroziq-admob-ssv. Reconcile deployed versions and auth/SSV verification before staging.

## Source-specific dependencies and blockers
- `client/project.godot` embeds the managed URL. `client/network_manager.gd` pins that exact URL and requires sb_publishable_ key. `client/tests/server_config_test.gd` tests pinning; Android build workflow validates that key prefix. Adapt both build validation and pinning to a reviewed destination HTTPS endpoint and public key type in a separate staging build. Do not relax endpoint validation or allow arbitrary runtime redirection; never embed service-role key. A self-hosted anon JWT may need dedicated public-key handling.
- `client/supabase_adapter.gd` binds saved session and encryption AAD to URL and key. Endpoint changes can require reauthentication. Test all auth providers and preserve UUIDs and balances. Anonymous accounts require a tested secure continuity flow or account-linking before migration; don't assume guest refresh tokens will survive new JWT keys or endpoint binding.
- Google and Meta provider callback URL must be registered for the new host. Facebook currently returns via GitHub Pages HTTPS bridge; relocate this and privacy/deletion pages before making source repository private. Test Android PKCE and callback. Preserve package and fixed test signing identity. Keep production signing independent.
- `deploy/enable_push_dispatch.sql` contains the old managed hostname. Do not run unchanged. Recreate Vault secret and use only the destination callback, ensure internal HTTPS reachability. Keep FCM service account and dispatch secret private. Do not send real test-user notifications from staging.
- AdMob SSV callback must point at the authoritative production endpoint only at cutover; verify raw signed query and nonce, don't send real grants from staging. Keep paid purchase catalog disabled.
- Configure SMTP, OAuth credentials, JWT keys, API keys, Edge secrets and rate limits separately. Do not copy secrets into Git, CI logs or chat.

## Restore rehearsal
Follow official platform-to-self-hosted guide: https://supabase.com/docs/guides/self-hosting/restore-from-platform
Use a fresh isolated Docker instance and version-compatible CLI/pg_dump/psql. Capture roles, schema, and data separately with Supabase CLI dump; restore with ON_ERROR_STOP, reviewed grants and official default-privilege reset. Auth/storage schema custom policies and triggers require separate reviewed extraction. Don't restore the platform-managed auth/storage schema definitions over service-managed ones. Dump contains sensitive password hashes, refresh tokens and potentially MFA data; owner-only encrypted storage, restrictive permissions, never public artifacts. Verify checksums, backup restore, and baseline counts. Storage files (if present at cutover) are separate transfers. Cron and Vault configuration and external provider credentials need separate setup.
First test clean synthetic install with 001–031 and synthetic accounts; then rehearse a controlled real-data copy only on a private isolated target after owner approval. Keep cron and external dispatch inactive on the copy until ready. Compare all per-account IDs, balances, inventory, ratings, friendships and histories privately, including auth identity records, ACL/RLS and anti-replay receipts. Never log PII or tokens. Revoke unintended grants; test anon denial and account isolation.

## Acceptance
- 25/50/100 simultaneous synthetic foreground clients using HTTP API, including 45s blitz heartbeat, ordinary 60s manual start, concurrency/retries, saved drafts, expiry and two skips. Monitor latency (p50/p95), 5xx, memory, swap, CPU, connections, cron backlog and disk. Run sustained tests, not just local SQL benchmark. 100 clients = approximately 40 state requests/sec plus actions and background queries with current 2.5s polling. Test no duplicate settlement or lost progress. No live load test without explicit approval.
- Two Android devices: guest continuity, email, Google, Facebook, private/ranked/blitz/bot, push on/off, rewarded test ads, updates and privacy/deletion links. Check HTTPS certificate, backup restore, ingress and monitoring. No Play upload.
- Define outage and maintenance plan. Pause new matches and drain active matches; coordinate all writes, cron and edge callbacks to prevent split-brain. Take final encrypted consistent backup and verify restoration. Switch to the new endpoint with signed compatible APK only after owner approval. Keep old project isolated/read-only and backed up during validation; old APKs must not continue writing there. Rollback after new writes requires reconciliation, not a blind endpoint switch. Never delete original project without separate approval.

## Next action
Owner activates test VPS, shows panel (redact passwords/tokens); run read-only preflight and verify available hostname/HTTPS. Only then choose compatible Docker profile and perform installation on the test server. Source stays unchanged.
