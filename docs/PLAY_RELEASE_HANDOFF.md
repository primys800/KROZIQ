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

## Owner instruction — preparation only (2026-12-23)
Do not create or upload an app in Play Console, submit it for review, enable Google Play Billing or publish it until the owner explicitly authorizes this later. The compatibility job stores the unsigned candidate as a temporary GitHub Actions artifact only; it does not contact Play Console. No release key has been created or requested. Use the existing registered upload key if there is one, or select a separate owner-controlled RSA upload key only after confirming registration. For local signing, extract the validated unsigned AAB from the successful Actions artifact and run (replace placeholders):

```sh
python3 scripts/sign_release_aab.py --input KROZIQ-unsigned.aab --output KROZIQ-release.aab --bundletool /path/to/bundletool-all-1.18.3.jar --keystore /private/path/upload.p12 --alias YOUR_UPLOAD_ALIAS --expected-sha256 YOUR_INDEPENDENTLY_VERIFIED_CERT_FINGERPRINT
```

Use JDK 17+ and Python 3.11+. Passwords are prompted without echo (or supplied through local environment variables); never paste them into chat or commit them. The script refuses to sign with a mismatched certificate or overwrite an existing output; it validates the input/output bundles, strictly verifies the JAR signature and confirms the signed certificate fingerprint. It requires an RSA key, matching the planned upload-key configuration. Keep the signed AAB and keystore offline. Static verification of the unsigned build passed on Actions run 51414012130; actual production signing and device testing remain outstanding.

## Draft store graphics (preparation only)
The approved high-resolution icon was recovered from the owner's image library (1254×1254), and separate store PNGs were prepared: 512×512 icon and 1024×500 feature graphic. They are supplied in chat, not published to Google Play. The feature graphic is a new layout using the approved mark and Ukrainian copy; owner approval is pending. The dedicated Google Play draft screenshots workflow renders five actual game screens on Godot 4.8 at 1080×1920 with a fresh local test profile, without server credentials or personal data. It validates dimensions, format and file size and retains a temporary one-day artifact for visual review. Generated captures are drafts until checked for accurate release UI and readability. Final device screenshots may still be required. No store submission or billing activation.
