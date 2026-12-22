extends RefCounted
# Device registration is not proof of real notification delivery.
static func describe(enabled: bool, available: bool, state: String) -> String:
	if not enabled: return "Push-сповіщення вимкнено."
	if not available: return "Системні push доступні лише в Android-версії з Firebase."
	match state:
		"permission": return "Немає дозволу Android. Увімкніть сповіщення KROZIQ у системних налаштуваннях."
		"account": return "Увійдіть до онлайн-акаунта для підключення push."
		"token": return "Отримуємо токен Firebase…"
		"token_error": return "Не вдалося отримати токен Firebase. Перевірте інтернет та сервіси Google Play."
		"registering": return "Реєстрація телефону на сервері…"
		"registered": return "Телефон зареєстровано для push. Реальну доставку перевірте під час онлайн-матчу."
		"server_error": return "Не вдалося зареєструвати телефон на сервері. Спробуйте ще раз."
	return "Перевіряємо підключення push…"
