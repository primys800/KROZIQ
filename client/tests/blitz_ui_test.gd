extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func fail(s: String) -> void:
	push_error(s); quit(1)
func run() -> void:
	root.size=Vector2i(540,960)
	var home=load("res://Home.tscn").instantiate()
	root.add_child(home); await process_frame
	home.show_modes(); await process_frame
	var labels: Array=[]
	for label in home.find_children("*","Label",true,false): labels.append(label.text)
	if not labels.has("Швидка гра") or home.find_child("ModesScroll",true,false)==null: fail("fourth mode and scroll"); return
	home.show_blitz_search(); await process_frame
	var rule: String=""
	for label in home.find_children("*","Label",true,false): rule+=label.text+" "
	if not rule.contains("45 секунд") or not rule.contains("Третій пропуск"): fail("blitz instructions"); return
	home.queue_free(); await process_frame
	var net=root.get_node("Network"); net.open_blitz_mode=true; net.open_random_mode=true
	var game=load("res://Main.tscn").instantiate()
	root.add_child(game); await process_frame
	game.timer.stop(); game.connected=true; game.match_id="test"
	var state: Dictionary={"mode":"blitz","status":"playing","you":"me","p1":"me","p2":"other","turn_player":"me","turn_no":1,"deadline":"2026-12-23T12:00:45Z","server_time":"2026-12-23T12:00:00Z","session_deadline":"2026-12-24T12:00:00Z","manual_turn_start":false,"width":1,"height":1,"tiles":["А"],"clues":[],"cells":["0:0"],"board":{},"bonus_cells":[],"score1":0,"score2":0,"missed1":1,"missed2":2,"saved_drafts":[]}
	await game.apply_polled_state(state)
	if not game.is_blitz_playing() or game.can_switch_next() or game.next_match_button.visible or not game.blitz_surrender_button.visible or game.surrender_button.visible: fail("quick match navigation locked and surrender in helper bar"); return
	if game.blitz_surrender_button.get_parent()!=game.helper_bar or game.match_header.clock.duration!=45 or game.match_header.mode_title.text!="ШВИДКА ГРА": fail("blitz clock and layout"); return
	if game.session_line.text!="Пропуски: 1/2 • Суперник: 2/2": fail("authoritative skip counter"); return
	game._go_home()
	if not is_instance_valid(game.surrender_overlay): fail("back opens surrender confirmation"); return
	game.close_surrender()
	if not game.is_blitz_playing(): fail("cancel surrender keeps match"); return
	game.queue_free(); await process_frame
	print("PASS: fourth mode, 45-second clock, skip counters, navigation lock and surrender confirmation")
	quit(0)
