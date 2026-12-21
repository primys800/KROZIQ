extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var home=load("res://Home.tscn").instantiate()
	get_root().add_child(home)
	await process_frame
	for method in ["show_auth","show_rank","show_friends","show_search","show_active","show_modes","show_difficulty","show_settings","show_rules","show_rewards","begin_tutorial","show_home"]:
		home.call(method)
		await process_frame
		if home.stack.get_child_count()==0:
			push_error("Empty screen: "+method)
			quit(1); return
	home.queue_free()
	await process_frame
	print("Navigation screens render without online data")
	quit(0)
