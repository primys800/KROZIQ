extends SceneTree
const DIR="res://../visual-previews"
func _initialize() -> void:
	run.call_deferred()
func capture(name: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var frame: Image=get_root().get_texture().get_image()
	if frame==null or frame.is_empty():
		push_error("No rendered image for "+name); quit(1); return
	frame.save_png(DIR+"/"+name+".png")
func run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	get_root().size=Vector2i(540,1080)
	var home=load("res://Home.tscn").instantiate()
	get_root().add_child(home)
	await capture("01-home")
	home.show_modes(); await capture("02-modes")
	home.show_difficulty(); await capture("03-difficulty")
	home.show_auth(); await capture("04-auth")
	home.show_rank(); await capture("05-ranking")
	home.show_friends(); await capture("06-friends")
	home.show_search(); await capture("07-search")
	home.show_active(); await capture("08-active")
	home.show_settings(); await capture("09-settings")
	home.queue_free(); await process_frame
	var game=load("res://Offline.tscn").instantiate()
	get_root().add_child(game); await capture("10-game")
	game.confirm_exit(); await capture("11-exit")
	game.queue_free(); await process_frame
	var shop=load("res://Shop.tscn").instantiate()
	get_root().add_child(shop); await capture("12-shop")
	shop.show_tab(1); await capture("13-packs")
	shop.show_tab(2); await capture("14-coins")
	shop.show_shortage(9999); await capture("15-shortage")
	shop.queue_free(); await process_frame
	var profile=load("res://Profile.tscn").instantiate()
	get_root().add_child(profile); await capture("16-profile")
	profile.show_tab(1); await capture("17-history")
	profile.queue_free(); await process_frame
	var room=load("res://Main.tscn").instantiate()
	get_root().add_child(room); await capture("18-room")
	room.queue_free(); await process_frame
	print("Rendered 18 visual previews")
	quit(0)
