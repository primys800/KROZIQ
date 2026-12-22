extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var screen=load("res://OnlineRewards.tscn").instantiate()
	screen.auto_load=false; root.add_child(screen)
	await process_frame
	if screen.balance.text!="— KRO": fail("No local balance in online rewards"); return
	screen.data={"day":"2026-12-22","coins":347,"xp":250,"level":2,"login_streak":3,"tasks":[
 {"id":"login","period":"2026-12-22","value":1,"target":1,"reward":35,"claimed":false},
 {"id":"letters","period":"2026-12-22","value":10,"target":30,"reward":25,"claimed":false},
 {"id":"first_win","period":"1970-01-01","value":1,"target":1,"reward":30,"claimed":true}]}
	screen.render()
	if screen.balance.text!="347 KRO" or screen.buttons.login.disabled or not screen.buttons.letters.disabled or screen.buttons.has("first_win"):
		fail("Daily rewards rendering"); return
	screen.show_tab(1)
	if not screen.buttons.first_win.disabled or screen.buttons.has("login"): fail("Lifetime tab and claimed guard"); return
	screen.queue_free(); await process_frame
	print("PASS: online rewards UI and separate balance")
	quit(0)
func fail(message: String) -> void:
	push_error(message); quit(1)
