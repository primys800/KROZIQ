extends SceneTree
const DIR="res://../visual-previews"
const PRIMARY=["01-home","02-modes","10-game","12-shop","09-settings","19-purchase","20-result","13-packs"]
var samples: Dictionary={}
var failed:=false
func _initialize() -> void:
	run.call_deferred()
	watchdog.call_deferred()
func watchdog() -> void:
	await create_timer(70.0).timeout
	push_error("Visual capture timed out")
	quit(1)
func capture(name: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var frame: Image=get_root().get_texture().get_image()
	if frame==null or frame.is_empty():
		push_error("No rendered image for "+name); failed=true; return
	var path: String=ProjectSettings.globalize_path(DIR).simplify_path()+"/"+name+".png"
	if frame.save_png(path)!=OK:
		push_error("Could not save "+name); failed=true; return
	if name in PRIMARY:
		var preview: Image=frame.duplicate()
		preview.resize(240,480,Image.INTERPOLATE_LANCZOS)
		preview.convert(Image.FORMAT_RGB8)
		samples[name]=preview
func run() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR).simplify_path())!=OK:
		push_error("Could not create preview directory"); quit(1); return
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
	home.show_rewards(0); await capture("22-daily-rewards")
	home.show_rewards(1); await capture("23-achievements")
	home.begin_tutorial(); await capture("24-tutorial")
	home.queue_free(); await process_frame
	var wallet=get_root().get_node("Wallet")
	var previous_stock: Dictionary=wallet.stock.duplicate()
	wallet.stock={"hint":3,"time":5,"replace":2,"super":1}
	var game=load("res://Offline.tscn").instantiate()
	get_root().add_child(game); await capture("10-game")
	game.board_view.set_zoom(2.0); await capture("25-game-zoom")
	game.board_view.reset_view(); await process_frame
	game.open_booster_offer("hint"); await capture("21-match-booster-shop")
	game.close_booster_offer(); await process_frame
	game.confirm_exit(); await capture("11-exit")
	game.exit_overlay.queue_free(); await process_frame
	game.match_saved=true
	game.turn_timer.stop(); game.bot_timer.stop(); game.review_timer.stop()
	game.game.scores[0]=32; game.game.scores[1]=24
	game.match_stats.correct=28; game.match_stats.wrong=2; game.match_stats.words=6
	game.show_result(); await capture("20-result")
	game.queue_free(); await process_frame
	var shop=load("res://Shop.tscn").instantiate()
	get_root().add_child(shop); await capture("12-shop")
	shop.show_tab(1); await capture("13-packs")
	shop.show_tab(2); await capture("14-coins")
	shop.show_tab(3); await capture("26-fields-shop")
	shop.show_tab(2)
	shop.show_shortage(9999); await capture("15-shortage")
	shop.close_notice(); await process_frame
	var old_path: String=wallet.storage_path
	var old_coins: int=wallet.coins
	wallet.storage_path="user://ci_visual_purchase.cfg"; wallet.coins=1000
	shop.show_tab(0); shop.buy("hint",1); await capture("19-purchase")
	wallet.coins=old_coins; wallet.storage_path=old_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ci_visual_purchase.cfg"))
	shop.queue_free(); await process_frame
	wallet.stock=previous_stock
	var profile=load("res://Profile.tscn").instantiate()
	get_root().add_child(profile); await capture("16-profile")
	profile.show_tab(1); await capture("17-history")
	profile.queue_free(); await process_frame
	var room=load("res://Main.tscn").instantiate()
	get_root().add_child(room); await capture("18-room")
	room.queue_free(); await process_frame
	if samples.size()!=PRIMARY.size():
		push_error("Missing primary screenshots")
		quit(1); return
	if samples.size()==PRIMARY.size():
		var sheet:=Image.create(960,960,false,Image.FORMAT_RGB8)
		for i in range(PRIMARY.size()):
			sheet.blit_rect(samples[PRIMARY[i]],Rect2i(0,0,240,480),Vector2i((i%4)*240,(i/4)*480))
		var encoded: String=Marshalls.raw_to_base64(sheet.save_jpg_to_buffer(0.72))
		for offset in range(0,encoded.length(),1800): print("KROZIQ_PREVIEW:"+encoded.substr(offset,1800))
	print("Rendered 26 visual previews")
	quit(1 if failed else 0)
