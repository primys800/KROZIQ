# VPS release safety and rollback

Scope: CloudAxis staging. Managed Supabase and APK endpoint stay unchanged until separately authorized cutover.

## Current release gate
- Workflow: .github/workflows/vps-staging-release.yml. Builds a checksummed release manifest from the exact commit and rehearses migration 031 on a disposable PostgreSQL database with synthetic Auth fixtures.
- The complete 001–031 bundle is for an empty database only. Never replay it against an installed or restored database.
- The rollback rehearsal checks rollback before commit; it is not a tested post-commit downgrade or restoration of a production backup.
- Existing VPS health and admin workflows remain restricted to their installed operations. No arbitrary shell execution or remote SQL command is enabled by this change.

## Before enabling incremental staging deployment
1. Inventory actual target schema, applied migrations, PostgreSQL version and service dependencies. Do not infer migration ledger from filenames alone. Reconcile existing staging dictionary/puzzle content separately.
2. Build the next forward migration and an explicitly reviewed compatible reversal, if reversible. Extend the clean-install manifest and CI tests. Require the exact commit and checksums.
3. Rehearse on a separate database with synthetic fixtures, including failure rollback, authorization checks, and application compatibility.
4. Verify a private backup and a restore rehearsal. A logical PostgreSQL dump alone does not cover Storage files, all cluster roles, service configuration, or external credentials.
5. Install an independently reviewed, staging-only deployment command using the separate administrative identity; no production endpoint, no arbitrary OS commands and no secrets in workflow logs.
6. Apply incremental migration in a transaction when supported, verify the expected version and invariants before commit, and run post-commit health checks. If post-commit rollback would lose writes, stop and reconcile instead of restoring blindly.

No production switch, no Play Console upload, no automatic image updates, and no database modification are authorized by the release gate itself.
