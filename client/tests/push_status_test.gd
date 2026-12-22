extends SceneTree
const PushStatus=preload("res://push_status.gd")
const PushRoute=preload("res://push_route.gd")
func _initialize() -> void:
	if not PushStatus.describe(false,true,"registered").contains("вимкнено"):
		push_error("Disabled preference must override registration"); quit(1); return
	if not PushStatus.describe(true,false,"registered").contains("Android"):
		push_error("Non-Android must not claim registration"); quit(1); return
	for state in ["permission","account","token","token_error","registering","server_error","idle"]:
		if PushStatus.describe(true,true,state).contains("Телефон зареєстровано"):
			push_error("False registration for "+state); quit(1); return
	if not PushStatus.describe(true,true,"registered").contains("Реальну доставку перевірте"):
		push_error("Registered is not delivery confirmation"); quit(1); return
	var id: String="12345678-1234-1234-1234-123456789abc"
	for kind in ["turn","result"]:
		var d: Dictionary=PushRoute.destination({"kind":kind,"payload":{"match_id":id,"code":"ABC"}})
		if d.get("screen")!="match" or d.get("id")!=id: push_error("Wrong match route"); quit(1); return
	if PushRoute.destination({"kind":"invite"}).get("tab")!=2 or PushRoute.destination({"kind":"friend"}).get("tab")!=1 or PushRoute.destination({"kind":"fields"}).get("screen")!="home":
		push_error("Wrong non-match route"); quit(1); return
	if not PushRoute.destination({"kind":"unknown"}).is_empty() or PushRoute.destination({"kind":"turn","payload":{"match_id":"bad"}}).get("tab")!=4:
		push_error("Invalid push route"); quit(1); return
	print("PASS: truthful push registration states and notification routes")
	quit(0)
