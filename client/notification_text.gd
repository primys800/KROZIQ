extends RefCounted
static func caption(event: Dictionary) -> String:
	match str(event.get("kind","")):
		"turn": return "Ваш хід"
		"invite": return "Запрошення до гри"
		"friend": return "Запит на дружбу"
		"result": return "Матч завершено"
		"fields": return "Поля відновлено"
	return "Сповіщення"
static func detail(event: Dictionary) -> String:
	var p: Dictionary=event.get("payload",{})
	match str(event.get("kind","")):
		"turn": return "Поле %s • хід %d"%[str(p.get("code","")),int(p.get("turn_no",0))]
		"invite": return str(p.get("nickname","Гравець"))+" • "+("24 години на хід" if p.get("mode")=="daily" else "60 секунд на хід")
		"friend": return str(p.get("nickname","Гравець"))+" хоче додати вас у друзі."
		"result":
			var outcome: String={"win":"Перемога","loss":"Поразка","draw":"Нічия"}.get(str(p.get("outcome","")),"Результат")
			return "%s • %d:%d • +%d KRO%s"%[outcome,int(p.get("score",0)),int(p.get("rival",0)),int(p.get("coins",0))," • −1 поле" if int(p.get("field_spent",0))>0 else ""]
		"fields": return "+%d • запас %d/5"%[int(p.get("count",0)),int(p.get("fields",0))]
	return ""
