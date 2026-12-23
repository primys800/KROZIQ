extends SceneTree
# Store screenshots are rendered from the actual game scenes, not mockups.
# CI uses a fresh local profile and no server credentials.
const DIR="res://../play-screenshots"
const SIZE=Vector2i(1080,1920)
var failed: bool=false

func _initialize() -> void:
	run.call_deferred()
	watchdog.call_deferred()

func watchdog() -> void:
	await create_timer(55.0).timeout
	push_error("Store screenshot capture timed out")
	quit(1)

func capture(name: String) -> void:
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var frame: Image=root.get_texture().get_image()
	if frame==null or frame.is_empty() or frame.get_size()!=SIZE:
		push_error("Unexpected rendered screenshot dimensions for "+name)
		failed=true
		return
	frame.convert(Image.FORMAT_RGB8)
	var path: String=ProjectSettings.globalize_path(DIR).simplify_path()+"/"+name+".png"
	if frame.save_png(path)!=OK:
		push_error("Could not save "+name)
		failed=true

func run() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR).simplify_path())!=OK:
		push_error("Could not create screenshot directory")
		quit(1)
		return
	root.size=SIZE
	await process_frame
	var home=load("res://Home.tscn").instantiate()
	root.add_child(home)
	await capture("01-home")
	home.show_modes()
	await capture("02-modes")
	home.show_rewards(0)
	await capture("05-daily-rewards")
	home.queue_free()
	await process_frame
	var game=load("res://Offline.tscn").instantiate()
	root.add_child(game)
	await capture("03-crossword")
	game.match_saved=true
	game.turn_timer.stop()
	game.bot_timer.stop()
	game.review_timer.stop()
	game.queue_free()
	await process_frame
	var profile=load("res://Profile.tscn").instantiate()
	root.add_child(profile)
	await capture("04-profile")
	profile.queue_free()
	await process_frame
	print("Store capture finished: five actual rendered game screens")
	quit(1 if failed else 0)
