extends SceneTree
var failed:=false
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var root:=get_root()
	for dimensions in [Vector2i(540,960),Vector2i(540,1080),Vector2i(540,1200)]:
		root.size=dimensions
		var screen=load("res://Offline.tscn").instantiate()
		root.add_child(screen)
		for frame in range(5): await process_frame
		var boundary: Rect2=screen.get_global_rect()
		for item in [screen.grid,screen.tray,screen.submit_button,screen.clear_button,screen.booster_row]:
			var rect: Rect2=item.get_global_rect()
			if not boundary.grow(1).encloses(rect):
				failed=true
				push_error("Layout outside screen: %s %s %s"%[dimensions,item.name,rect])
		screen.queue_free()
		await process_frame
	print("Game layout checked at 16:9, 18:9 and 20:9")
	quit(1 if failed else 0)
