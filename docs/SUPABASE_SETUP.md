# KROZIQ – тестовий сервер 0.1.44

1. Власник створює окремий проєкт у Supabase Free, не підключаючи платні функції.
2. У SQL Editor нового проєкту виконати `server/001_core.sql`, потім `server/002_online_accounts.sql`, кожен один раз. Для імпорту 500 полів запустити `python3 scripts/export_puzzles_sql.py` та застосувати згенерований `server/003_puzzles.generated.sql` через PostgreSQL psql із власним підключенням (або взяти seed-файл з артефакту PostgreSQL workflow). Після seed застосувати `server/003_boosters_matchmaking.sql` `server/004_social.sql` `server/005_ranking.sql` `server/006_notifications.sql` `server/007_match_integrity.sql` та `server/008_monetization.sql`. Не застосовувати повторно міграції до заповненої бази. Не передавати пароль БД чи рядок підключення.
3. У Authentication увімкнути Anonymous Sign-ins (лише на етапі закритого тесту; перед публічним запуском потрібні rate limiting і захист від ботів).
4. У налаштуваннях API скопіювати Project URL та publishable key (або legacy anon key). Не використовувати service_role, sb_secret або пароль БД. Не надсилати їх у чат чи GitHub.
5. На двох Android-пристроях ввести однакові URL та публічний ключ, натиснути «Підключитися як гість». На першому створити кімнату, на другому приєднатися за кодом.

## Перевірка на телефонах
- Різні мережі: Wi-Fi і мобільний інтернет.
- Правильна літера, хибна літера, перехід ходу, бонус ×2, слово.
- Закрити застосунок і знову відкрити: відновлюється та сама гостьова сесія і збережений матч.
- Вимкнути інтернет, відновити його, звірити поле та рахунок.
- Серверний час визначає завершення ходу.

Поточна версія використовує періодичний HTTP-запит, а не Realtime WebSocket. Не проводити масштабне тестування на Free до оптимізації. Локальні токени тестової сесії зберігаються в приватному каталозі застосунку, без Android Keystore; до публічного релізу потрібне захищене сховище, керування виходом та відновлення акаунтів.

Google і Facebook OAuth ще не реалізовано; потрібні окремі налаштування провайдерів, redirect/deep link і перевірка PKCE.

## 0.1.37 — межі тестової версії
- Серверний акаунт починається з 200 KRO і 5 полів; локальний тренувальний баланс окремий і не імпортується. Покупки онлайн через окремий магазин у кімнаті; локальні KRO не використовуються.
- 60 секунд або 24 години на хід; прострочений хід поки пропускається, коли клієнт запитує стан/надсилає порожній хід. Серверного планувальника ще немає.
- Список активних матчів завантажується з акаунта, учасник може перемикатися між кімнатами.
- Сервер перевіряє кожен хід, зберігає невикористані/неправильні літери, нараховує KRO лише після завершення матчу. Базові XP за матч/перемогу; повний облік XP і онлайн-досягнення ще не підключено.
- Важливо: поточний онлайн seed збігається з офлайн банком, що міститься в APK. Перед змагальним запуском потрібен окремий приватний серверний банк, щоб ускладнити підгляд відповідей.
- Чотири серверні бустери та підбір за режимом додані; рейтинговий підбір використовує фіксоване вікно ±200 Elo. OAuth, push, Realtime, відмова від матчу та захист від зловживань ще не завершені. Не публікувати як готову мережеву гру.

## Email і друзі
- Увімкнути Email provider та Confirm email у Supabase Auth. Налаштувати доставку пошти/SMTP та Site URL. Після реєстрації користувач підтверджує пошту й повертається для входу з паролем. Не вимикати підтвердження задля production.
- Пароль не зберігається. Refresh token поки в приватному конфігураційному файлі. Google/Facebook, відновлення пароля і перенесення гостьового прогресу ще не реалізовані.
- Нікнейм, пошук, запити дружби, запрошення 60 с/24 год і прийняття матчу — через сервер. Потрібна перевірка на двох реальних акаунтах.

## Рейтинги (0.1.40)
- Elo стартує з 1000, K=32. Лише випадкові матчі; приватні ігри не змінюють Elo. До міграції завершені матчі не перераховуються.
- Ліги: бронза <1100, срібло 1100, золото 1300, платина 1500, діамант 1800. Межі тестові.
- Випадковий підбір за режимом та рейтингом (±200), пріоритет найближчого рейтингу. Якщо кандидата немає, кімната очікує. Розширення діапазону, автоматичне перепарування двох наявних черг та захист від домовлених матчів ще не реалізовані.
- Топ-100, власне місце, тиждень і місяць за приростом Elo (UTC), друзі. Без тесту на живому Supabase не вважати production-ready.

## Сповіщення (0.1.42)
- Приватна серверна скринька: хід, запрошення, запит дружби, результат і відновлення полів. Тригери дедуплікують події, читання дозволено тільки власнику. Відновлення полів обчислюється при зверненні акаунта, а не окремим фоновим планувальником.
- Дзвіночок на головному екрані, у матчі та онлайн-акаунті. Періодичне оновлення під час відкритої гри; звуки/вібрація за налаштуваннями. Увімкнення/вимкнення звукового сигналу не видаляє серверні записи.
- FCM і Android push при закритій грі НЕ підключені. Потрібен Firebase Android SDK/plugin, конфігурація застосунку com.kroziq.game, реєстрація токенів по акаунту, серверний захищений dispatch, дозвіл Android 13+ та перевірка на реальних пристроях. Не зберігати приватні ключі у GitHub або APK.

## Захист матчів (0.1.42)
- Кімната в очікуванні або активна гра резервує одне поле; списання лише при поразці. Закриття порожньої кімнати звільняє резерв. Безкінечний режим має тестову стелю 20 одночасних кімнат (або більший наявний запас).
- Явна здача дає поразку незалежно від рахунку, без KRO за власні бали; рейтинг та запас оновлюються один раз. Вихід до меню не є здачею, щоб дозволити паралельні матчі.
- Два послідовні пропуски власних дедлайнів дають технічну поразку; своєчасний хід обнуляє лічильник. Серверний час є джерелом істини. Для фонової обробки потрібен окремий довірений worker: викликати kroziq_private.expire_one() у кожній окремій транзакції, повторювати до false. Не відкривати функцію клієнту. Worker не розгорнутий.
- Окремий приватний банк кросвордів, rate limits, антиколюзія, Android Keystore, захист локального тренувального режиму та live-тестування залишаються перед production.

## Монетизація (0.1.43) — не активована
- Товари consumable: kro_100, kro_300, kro_650, kro_1400. Орієнтовні ціни 39/99/199/399 грн. Реальна локалізована ціна має надходити від Google Play, не з SQL.
- Рекламна винагорода: +1 вибраний бустер, тільки добровільний rewarded ad; тестовий ліміт 5 підтверджених винагород за добу UTC. Не додавати автоматичні міжсторінкові оголошення. Немає винагороди за відкриття nonce, натискання або закриття реклами.
- Обидва прапорці вимкнені за замовчуванням. Приватні grant-функції НЕ перевіряють Google/AdMob самі: викликати лише з довіреного серверного верифікатора. Не надавати клієнтам EXECUTE або прямий доступ до таблиць.
- Перед активацією: створити товари в Play Console, підключити Android Billing plugin та тестові ліцензії; перевіряти покупку на сервері за пакетом, SKU, станом, кількістю й прив'язкою до акаунта; обробити pending, consume/acknowledgement, відновлення після збою та повернення коштів. Після підтвердженого зарахування завершувати покупку. Зберігати секрети лише на сервері.
- AdMob: тестові ad unit ID, rewarded SDK, consent/UMP за необхідності, серверна перевірка SSV підпису, ad unit, transaction ID, винагороди та nonce. Узгодити термін nonce із фактичним часом доставки callback. Лише перевірений callback викликає grant_verified_ad.
- SDK, зовнішній верифікатор, обробка refund, consent та реальні покупки НЕ реалізовані. SQL-тести використовують імітацію довіреного верифікатора; не є тестом платіжної системи.

## Пакет встановлення (0.1.44)
- Для НОВОГО Supabase проєкту: артефакт `KROZIQ-clean-server-install` із PostgreSQL workflow або `python3 scripts/build_server_bundle.py`. Отриманий SQL містить усі 9 міграцій і 500 полів в одній транзакції. Не застосовувати до існуючої бази. CI перевіряє окрему чисту базу.
- Після виходу з акаунта застосунок не створює нового гостя автоматично. Виберіть email-вхід або гостьовий вхід явно. HTTP redirect вимкнено, паралельні refresh-запити об'єднуються.
- Перший запуск лише для закритого тестування: увімкнути auth, виконати SQL, ввести публічний URL та ключ на двох пристроях. Не вмикати commerce flags.
- Фоновий worker, окремий приватний банк, FCM, Google/Facebook, Billing/AdMob, захищене сховище токенів та production rate limits залишаються обов'язковими до публікації.

## Фоновий планувальник — міграція 009
Для існуючого тестового сервера після 008 виконати `server/009_scheduler.sql`. Новий clean-install bundle вже включає 009. Увімкнути Cron у Supabase Integrations (https://supabase.com/docs/guides/cron/install), тоді виконати `deploy/enable_cron.sql` як власник БД. Не запускати процедури всередині BEGIN/COMMIT.
- Перевірка прострочених ходів кожні 10 секунд, не більше 50 матчів за запуск; відновлення полів кожну хвилину, до 50 акаунтів за запуск. Один запис на транзакцію. За високої черги можливе відставання.
- Порожні кімнати автоматично закриваються через 15 хвилин (quick) або 24 години (daily), без списання поля. До 25 за хвилину. Межі тестові.
- У Cron > Jobs перевірити активність обох jobs та їх історію виконання. SQL CI перевіряє логіку й CALL, а не фактичний запуск pg_cron на Supabase. Для зупинки тільки цих завдань використати cron.unschedule за назвою, не видаляти розширення.
- Не запускати публічний реліз: банк відповідей досі спільний з APK, зовнішні сервіси не інтегровані. Планувальник не доставляє Android push; лише створює серверні події.

## Встановлення з телефона через GitHub Actions
Якщо 2,4 МБ SQL не відкривається на телефоні, використовуйте ручний workflow `Install KROZIQ on Supabase (manual)`. Він не запускається автоматично на push.
1. Supabase > Connect > Session pooler: скопіювати точний Host і project reference (з username postgres.<project-ref>). Порт 5432. Не надсилати connection string з паролем у чат.
2. У приватному репозиторії GitHub Settings > Secrets and variables > Actions > New repository secret створити `KROZIQ_DB_PASSWORD` зі збереженим паролем БД. Не вставляти пароль у workflow, input, код, issue або чат. Використовувати лише довірений приватний репозиторій і workflow.
3. Actions > Install KROZIQ on Supabase (manual) > Run workflow, main, заповнити project_ref, pooler_host, confirmation=INSTALL. Запуск — явна згода власника. Workflow перевіряє TLS, відмовляється встановлювати поверх наявної таблиці, застосовує SQL однією транзакцією. Після завершення видалити тимчасовий repository secret; за потреби змінити пароль БД. 
4. Окремо налаштувати Anonymous Sign-ins і Cron, перевірити API. Перший реальний запуск workflow потребує перевірки; без секрету та дозволу власника немає доступу до Supabase.

## 0.1.46 — Google OAuth Android (closed test)
- Supabase Authentication > URL Configuration > Redirect URLs: add exactly `com.kroziq.game://auth/callback`. Keep the existing Google Cloud HTTPS callback unchanged. Google provider must be enabled and Google test user allowed.
- Browser PKCE S256; native callback receives authorization code; pending verifier expires after 10 minutes. No client secret in APK. Sign out of existing online account before Google sign-in. Guest progress is not transferred.
- Verify return to app, code exchange, session persistence, cancellation and cold start on Android. Use verified Android App Links and Android Keystore before public release. Facebook remains pending.

## 0.1.48 — persistent closed-test Android signing
- The owner must store the fixed test key bundle (password:base64 PKCS12) as repository Actions secret KROZIQ_ANDROID_TEST_SIGNING, with a secure offline backup. Never commit it or use it for production. The APK workflow now fails if missing or if its public certificate differs from the pinned SHA-256 1ac219e564fc5bfe62b7d3ae0d4dd16ffb737129264a8eb5332628e1139f6036. It verifies the final APK certificate again and removes the temporary key. No new random key fallback.
- Older debug builds had ephemeral certificates; a different signing certificate cannot update them in place. Do not uninstall an old guest account or local game with important progress until the user understands the loss risk. The old private signing key would be required for in-place compatibility. Future APKs signed with this fixed test key and increasing version codes should update normally. A separate production signing strategy is required before publishing.

## 0.1.55 — Facebook OAuth Android (closed test)
- Create a Meta developer app with Facebook Login / Authentication and account creation use case. Enable public_profile and email. Add the exact Supabase HTTPS callback: https://qxrwtbrtfrbytgznfxgk.supabase.co/auth/v1/callback in Valid OAuth Redirect URIs.
- In Supabase Authentication > Sign In / Providers > Facebook, enable it and enter Meta App ID and App Secret. Secret stays in Supabase only. Keep Google provider and existing com.kroziq.game://auth/callback redirect.
- Test with an authorized Meta app role. Public release may require Meta review and privacy/data deletion configuration. The same verified email can automatically link identities in Supabase; different emails may create different accounts. Manual linking is not implemented. Never sign out of an anonymous account unless its progress loss is acceptable.
- Uses existing PKCE callback and persistent session. Direct approved HTTPS Facebook CDN avatars only; other avatar URLs use default image. Verify login, callback, name, photo, persistence, and same-email account preservation on device.

## 0.1.56 — Facebook HTTPS return bridge
- Add exactly https://primys800.github.io/KROZIQ/auth-callback.html to Supabase Authentication > URL Configuration > Redirect URLs. Keep com.kroziq.game://auth/callback for Google and keep Meta's Supabase callback unchanged.
- Facebook uses default provider scopes, PKCE S256 and the HTTPS bridge. The bridge clears the callback URL from browser history and offers a user-initiated Android intent and scheme fallback. It never exchanges codes or handles access/refresh tokens; the verifier remains on the device. The hosting provider may process callback query strings in its infrastructure logs. This is for closed testing; prefer a verified Android App Link with controlled hosting for production.
- Test on Android: Facebook consent -> bridge -> Open KROZIQ -> confirmed profile and persistent session, cancellation, Google regression, update over existing APK. Remove the diagnostic facebook-test.html URL from the allowlist when no longer needed.

## Push delivery — stage 1
`server/014_push_queue.sql` is an additive migration for existing databases. Apply only after CI passes; no reinstall. It adds installation-bound private FCM registration and a service-role-only leased delivery queue. Existing inbox events are not backfilled. Android must generate and retain an installation UUID and random 32-byte proof, register its FCM token while signed in, refresh on token changes, unregister before logout, and never log tokens/proofs. A future trusted dispatcher must use generic notification text, FCM HTTP v1, retry transient failures, and avoid sending private payloads to potentially stale installations. Actual FCM delivery is not enabled by this migration. Do not put FCM service-account credentials in GitHub, the APK or chat.

## Android FCM closed-test build 0.1.58
Set GitHub Actions repository secret `KROZIQ_FIREBASE_CONFIG` to the complete Firebase Android `google-services.json` (client configuration, not a service account key). The build validates project/package and generates Android resource values. FCM is opt-in through Settings > Notifications; Android 13+ requires OS permission. The authenticated app registers the installation and token, stores the server-generated opaque binding, and clears it on logout. The dispatcher must send data-only messages with `binding`, `kind`, `notification_id`, not notification payloads that bypass the local account check. The native notification opens the game; precise match navigation and real delivery are not yet tested. Do not send service credentials in chat.

## Online 0.1.59 manual turn start
Apply `server/015_manual_turn_start.sql` only after migration 014 and passing CI. Existing playing matches retain board, scores, saved drafts and session lifetime, but their current turn waits for manual start. `kroziq_start_turn` is authenticated and idempotent for the current player; all mutations require a started turn. The 24-hour session limit and scheduler remain active. Upgrade both players to 0.1.59 when applying migration 015; earlier APKs cannot explicitly start new turns. Result photos use approved HTTPS provider hosts only, with initials/custom avatar fallback. End-to-end photo availability depends on the provider and network.

## 019 — економіка KROZIQ 0.1.72

- Для наявної бази після 018 застосувати лише `server/019_economy_balance.sql` після успішних CI-тестів, не перевстановлювати базу. Синхронно оновити APK: старі клієнти можуть показувати попередні ціни. Сервер завжди визначає фактичну вартість.
- Нові гравці: 50 KRO. Наявні баланси та історичні нарахування/чеки не перераховуються. Матчі, завершені після міграції: floor(бали × 0,7); здача власного матчу — 0. Рахунок і щоденні нагороди без змін.
- Бустери 180/220/260/400; набори 1000/2850/4500/8500; поле 450; безліміт 1800 KRO.
- Майбутні добровільні rewarded ads: 1 бустер або +1 поле за підтверджену винагороду, спільний наявний серверний ліміт 5 на добу UTC, nonce та ідемпотентний grant. Безліміт не входить. SDK та довірений зовнішній верифікатор не підключені; не вмикати ads_enabled. Ціни реальних покупок і рекламний ліміт можна переглянути перед запуском монетизації.

## 021 — session isolation and private RLS (0.1.74)
Apply after 020. Private tables deny direct access and now all have RLS enabled; authenticated owner-executed public RPCs retain their existing permissions. Session-generation guards discard stale client HTTP responses after a new sign-in, endpoint switch or sign-out; logout revokes the current session and clears saved refresh data. Test Google, Facebook, email, guest, offline/reconnect and account switching on devices. The Android refresh token still resides in the app-private config; encrypted Keystore storage is a separate improvement. The bundled training puzzle answers and public repository mean online answer lookup is possible; do not claim full anti-cheat. Keep server-authoritative rewards and separate training wallet; design a distinct private online puzzle bank before public competitive launch. Scheduler procedures intentionally cannot have a SET clause because they commit internally.
