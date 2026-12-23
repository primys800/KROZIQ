# Google Play release handoff — owner review
Prepared 2026-12-23. KROZIQ com.kroziq.game. No release uploaded and no production signing credentials created by this document.

## Build and signing
1. Require green Android AAB compatibility workflow for the exact source commit (Godot 4.8, target API >=36, minimum API 24, native 16 KiB alignment, validated bundle). Static alignment is not a substitute for an actual 16 KiB device/emulator test.
2. Confirm whether com.kroziq.game already exists in the owner's Play Console. For a new app use Play App Signing and a separate owner-controlled upload key; if it already exists, use the registered upload key or official reset process. Never overwrite the existing debug signing secret, commit a keystore/password, or create a new key before checking the existing registration.
3. Owner creates or selects the upload key locally in Android Studio or keytool; backs it up securely, registers the public upload certificate as required, and sets protected repository/environment secrets if CI signing is chosen. Restrict release workflow to reviewed commits and manual owner approval. Sign the validated release-format bundle, verify with jarsigner, check fingerprint against the registered upload certificate, then re-run bundletool validation. Do not publish an unsigned AAB or a debug build.
4. Play-signed APKs can have a different certificate from the sideloaded test APK, so updates over that APK may require uninstalling it. Confirm that online accounts can be restored; guest/local progress may be lost. Never tell testers to uninstall until that risk is understood.
5. Confirm OAuth/Firebase/AdMob configuration for the actual Play app-signing certificate; do not change working test credentials prematurely. Keep real-money billing off. Public ad activation is a separate review; current rewarded-ad implementation is test-device-only.

## Console preparation
- Application name and localized description: PLAY_LISTING_DRAFT.md.
- Confirm developer account/identity, support email is monitored, legal entity, audience and content-rating answers.
- Supply genuine screenshots from the tested release, 512x512 app icon and 1024x500 feature graphic after verifying current asset requirements.
- Privacy and account deletion links: https://primys800.github.io/KROZIQ/privacy.html and https://primys800.github.io/KROZIQ/data-deletion.html. GitHub Pages deployment succeeded; verify both in a real browser and test deletion with a disposable account. Email support is the fallback for Google/Facebook/guest accounts. Approve processing deadlines, retention and support procedure.
- Review Data safety draft below using actual release behavior and SDK disclosures, not assumptions. Provide app-access/reviewer instructions if required. No real user credentials in the repository.

## Data safety working inventory (not submitted answers)
| Category to evaluate | Known purpose / source | Release review |
| --- | --- | --- |
| Email, name, profile photo, account ID | Supabase Auth and consented Google/Facebook sign-in | Optional provider fields, guest sign-in, data shown in profile; check collection/sharing categories |
| Nickname, avatar, matches, rating, friends, game inventory | Server game state and multiplayer | User activity/content, public-to-players fields; confirm exact categories |
| Push token, installation/account binding | Firebase Cloud Messaging | Device or other IDs, notifications; review Firebase SDK disclosure |
| Ad interaction, device/ad IDs, IP and diagnostics | AdMob/UMP and verified reward receipts | Check actual test/public SDK mode and consent; declare SDK data collection/sharing correctly |
| Auth/network logs, error codes | Supabase and infrastructure | Verify actual provider logs and retention; no assertion of crash SDK absent inventory |
| Purchase history | Billing integration disabled; game virtual coins/reward receipts | No live purchases; revisit when explicitly enabled |
| Deletion requests and retired receipt digests | Administrator processing, replay prevention | Approve retention, backup and log handling, support deadline |
Data travels over HTTPS for configured online services; Android refresh token encryption applies at rest locally. Do not assert end-to-end encryption or a security certification. Confirm all data handling in the final build. Data safety form is an owner declaration and must not be submitted from this draft alone.

## Testing and release
Use internal testing first. For a personal developer account created after 2023-11-13, Google currently requires at least 12 testers opted in continuously for at least 14 days before applying for production access. Check actual account eligibility in Play Console; this is not a guarantee of approval. Collect real feedback and fix bugs. No purchase activation in this phase.

## Official references
- Target API: https://support.google.com/googleplay/android-developer/answer/11926878
- 16 KiB: https://developer.android.com/guide/practices/page-sizes
- Signing: https://developer.android.com/studio/publish/app-signing
- Testing: https://support.google.com/googleplay/android-developer/answer/14151465
- Data safety: https://support.google.com/googleplay/android-developer/answer/10787469
- Deletion: https://support.google.com/googleplay/android-developer/answer/13327111
