# Release readiness — KROZIQ 0.1.84
Status: closed-test APK, not production approved. Google Play Billing explicitly deferred; keep play_enabled=false.

## Release gates
- [x] Rules and PostgreSQL integration tests passed for 0.1.84.
- [x] Signed Android test APK built.
- [ ] Full Godot client validation success on release commit.
- [ ] Physical Android upgrade without uninstall, retained sign-in and inventory, restart, logout and re-login; test Google/Facebook/email as applicable.
- [ ] Two-device online match, temporary disconnection, server timeout, notifications after backgrounding; bot match and drag/drop.
- [ ] Separate production signing and Android App Bundle, current Play target API, ABI and native library compatibility; inspect final merged manifest and verify signing. Do not distribute debug-signed production build.
- [ ] AdMob readiness, privacy consent, remove development-only test-device registration in production build, validate reward settlement and delayed SSV. Test-mode ads are not production approval.
- [ ] Privacy policy (in-app and public link), data inventory and accurate Play Data safety declarations, account deletion request available in-app and via a public web link; implement verified deletion and dependency handling before publishing.
- [ ] Owner confirms developer identity, public support contact, audience, data-retention periods, store listing and Play Console setup. No payment activation.
- [ ] Review full clue bank and load-test server under representative traffic.

## One-time pre-release data reset (2026-12-23)
Three finished test matches and associated rating events, match-dependent rows and turn/result notifications were removed from the live development database. There were no active matches or purchase receipts. All four account rows were verified unchanged by checksum; 746 KRO total, ad receipt count 2, and reward claim count unchanged. Match count verified 0. The 1,404-word online vocabulary was retained. Lifetime counters and balances remain intact; historical and period stats derived from match rows are no longer complete. Do not repeat this destructive operation automatically or on production. New matches continue to persist.

## Official Play references
- https://support.google.com/googleplay/android-developer/answer/11926878
- https://support.google.com/googleplay/android-developer/answer/10144311
- https://support.google.com/googleplay/android-developer/answer/13327111

## 0.1.85 deletion request intake
In-app authenticated deletion-request intake and private queue implemented (migration 028). Actual deletion processor, external web request, verified retention and operator procedure remain release blockers. See ACCOUNT_DELETION.md.

## Deletion processor 029
Administrator-only processing implemented; active games and pending ads defer removal, paid receipts and Storage require review. External request path, privacy/retention review, outstanding JWT read access and real-world operator workflow still gate release.

## 0.1.86 web deletion and privacy
Updated existing GitHub Pages bilingual privacy and deletion pages, added authenticated email/password request form and linked both from app login/profile. Existing support email remains the route for social/guest or lost-access accounts. Final hosted deployment and browser end-to-end verification, support workflow, retention and policy approval remain gates.

## Migration 030 / Android release requirements
Authenticated game RPCs now check that the JWT subject still exists in auth.users. Deleted-user claims receive PT401. This is not a universal guarantee of immediate JWT invalidation on all Supabase services. Google Play's current new-app requirement is target API 36; native libraries must support 16 KB pages. Existing Godot 4.4.1 / Android SDK 34 debug pipeline is not the production AAB pipeline. Upgrade engine/template and SDK, verify native ELF and packaged alignment, then separately sign a release bundle. Keep Billing disabled and production ads off until approval.

## Isolated AAB compatibility pipeline
Added an unsigned release-format AAB check pinned to Godot 4.8 stable and Android API 36. It uses existing public endpoint/Firebase configuration, does not load the test or production signing key, validates manifest, bundle configuration and PT_LOAD alignment, and does not publish artifacts. Existing debug APK pipeline remains pinned to 4.4.1. A passing compatibility check is not a signed release, Google Play acceptance, or physical-device verification. Separate release signing and production ads/consent review remain required.

### AAB compatibility attempt 2
Initial AAB CI failed at Android template installation: Godot 4.8 moves the app manifest and Java source to src/main/AndroidManifest.xml and src/main/java. The installer now explicitly selects the 4.4.1 or 4.8 layout and stamps the matching template version. Godot 4.8 app Gradle declares res/ as a resource source, so existing Firebase resource injection remains there. The existing APK workflow retains its default 4.4.1 layout. This fix does not establish successful AAB export or runtime compatibility.

### AAB compatibility attempt 3
The second CI run passed Android template installation and project import, but Godot 4.8 rejected minSdk 23: its Android library requires 24. The isolated AAB configuration now targets API 36 with minimum API 24 (Android 7.0), and the bundle manifest check enforces both. The debug APK preset remains at API 23 / Godot 4.4.1. Devices on Android 6 will not support the planned 4.8 release. No changes to game rules or database.

### AAB compatibility attempt 4
Attempt 3 reached Godot's Build complete / DONE export messages, but the strict log filter failed on the exact EditorSettings shutdown_adb_on_exit diagnostic emitted during teardown. Allow only that exact line in the export log; all command exit-code, other error, nonempty-file, bundletool and ELF/manifest gates remain required. No verified AAB artifact exists yet. Parallel legacy APK export/signature checks passed but duplicate release upload returned HTTP 403; previous 0.1.86 test release remains available. GitHub Pages deployment for 07dc61b completed successfully; browser end-to-end form verification remains outstanding. Bilingual Play listing draft is in PLAY_LISTING_DRAFT.md.

## Release hold — owner instruction (2026-12-23)
AAB compatibility run 51414012130 succeeded (Godot 4.8, target API 36, min API 24, two ARM64 libraries aligned for 16 KiB). Preparation only: no Play Console upload, publication, review submission or Billing activation until explicitly authorized. Retain future validated unsigned candidate as a temporary GitHub artifact; offline signing utility and handoff documentation prepared. Actual upload key selection and signed bundle verification remain pending owner-controlled credentials. No production signature claimed.
