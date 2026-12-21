extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var network=root.get_node("Network")
	var auth={"provider":"google","name":"Test Google","photo":""}
	var game={"nickname":"Гравець","avatar":0,"coins":350,"level":4,"rating":1100,"fields":3,"available_fields":2}
	if network.profile_title(game,auth)!="Test Google" or network.profile_status(auth)!="Google • онлайн": fail("Unified identity"); return
	if network.profile_field_status(game)!="Поля 3/5 • вільно 2": fail("Server fields"); return
	if network.profile_title(game,{"provider":"guest"})!="Гість онлайн": fail("Guest identity"); return
	network.clear_online_profile()
	var home=load("res://Home.tscn").instantiate()
	root.add_child(home)
	await process_frame
	if home.home_name==null or home.home_name.text=="Гість" or home.home_balance.text=="200 KRO": fail("Home must not show local account"); return
	home.queue_free()
	await process_frame
	print("Unified profile display tests passed")
	quit(0)
func fail(reason: String) -> void:
	push_error(reason)
	quit(1)
