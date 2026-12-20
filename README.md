# KROZIQ — Crossword Battle

Android / Godot 4 / GDScript / Supabase Free / PostgreSQL.

## Правила розробки
- ТЗ v2.1, погоджені ескізи всіх екранів, магазину та іконки є основою дизайну; не змінювати без погодження.
- Гра з другом, випадковим суперником та ботом. Українські сканворди, перетягування, до п'яти допустимих літер, максимум три клітинки ×2.
- Правильна літера: 1 бал (2 на ×2); завершене слово додатково дає стільки балів, скільки містить літер.
- Google, Facebook, email, гостьовий вхід; бустери, магазин, профіль і статистика.
- Сервер перевіряє ходи; мережевий модуль незалежний від провайдера. Платні послуги лише після погодження.
- Не додавати секретні ключі, паролі та ключі підпису в Git.
- Вести код, SQL-міграції, тести, версії та документацію в GitHub. APK збирати через GitHub Actions після налаштування Android export.

## Стан — 0.1.2

- 0.1.1: Python rules tests (6/6), PostgreSQL integration with mock auth, Godot headless compilation and launch passed.
- 0.1.2: guest-session refresh, saved room recovery, public key validation; Godot headless validation passed. Actual session recovery requires a deployed Supabase project.
- Android debug export configured. Build status and artifacts are in GitHub Actions. Debug signing may differ between runners; reinstalling an APK can require uninstalling the previous test build.
- Supabase is not yet deployed. See [server setup](docs/SUPABASE_SETUP.md).
- Production OAuth, WebSocket Realtime, bot, boosters, store and approved visual assets are still pending. This is a functional technical slice, not the final interface.
