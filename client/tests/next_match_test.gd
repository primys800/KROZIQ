extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var game=load("res://Main.tscn").instantiate()
	root.add_child(game); await process_frame
	game.timer.stop()
	if not game.find_children("*","OptionButton",true,false).is_empty(): fail("No obsolete room selectors"); return
	game.match_id="a"
	game.connected=true
	game.snapshot={"status":"playing","you":"me","turn_player":"other"}
	game.update_lobby()
	game.fields.remember("a","AAA")
	game.fields.remember("b","BBB")
	game.fields.remember("c","CCC")
	game.fields.remember("d","DDD")
	game.fields.update_state("a",{"status":"playing","you":"me","turn_player":"me"})
	game.fields.update_state("b",{"status":"playing","you":"me","turn_player":"me","turn_no":1})
	game.fields.update_state("c",{"status":"playing","you":"me","turn_player":"me","turn_no":2})
	game.fields.update_state("d",{"status":"playing","you":"me","turn_player":"other"})
	game.refresh_field_selector()
	if not game.next_match_button.visible or game.next_match_badge.text!="2" or game.next_match_title.text!="Мій хід": fail("Two other own turns visible"); return
	if game.next_match_button.pressed.get_connections().size()!=1: fail("Direct button signal"); return
	if game.can_switch_next(): fail("No authenticated scope, no mutation"); return
	game.fields.update_state("b",{"status":"finished"})
	game.refresh_field_selector()
	if game.next_match_badge.text!="1": fail("Counter decreases"); return
	game.fields.update_state("c",{"status":"playing","you":"me","turn_player":"other"})
	game.refresh_field_selector()
	if not game.next_match_button.visible or game.next_match_parts.badge.visible or not game.next_match_title.text.begins_with("Нова"): fail("Zero pending turns shows new game"); return
	if game.next_match_button.get_parent()!=game.helper_bar or game.booster_row.get_parent()!=game.helper_bar: fail("Shortcut shares compact booster row"); return
	game.connected=false
	game.fields.update_state("c",{"status":"playing","you":"me","turn_player":"me","turn_no":2})
	var target: Dictionary={"status":"playing","you":"me","p1":"me","p2":"other","turn_player":"me","turn_no":2,"deadline":null,"session_deadline":null,"manual_turn_start":true,"width":1,"height":1,"tiles":[],"clues":[],"cells":["0:0"],"board":{},"bonus_cells":[],"score1":0,"score2":0,"saved_drafts":[],"server_time":"2026-12-22T12:00:00Z"}
	await game.activate_next_match("c",target)
	if game.match_id!="c" or game.room_code!="CCC" or not game.awaiting_my_start() or game.can_play_turn() or game.confirm.text!="▶ Мій хід": fail("Switch opens target field without starting clock"); return
	if game.grid.get_child_count()!=1: fail("Target board rendered"); return
	game.queue_free(); await process_frame
	print("PASS: compact row, new/next states, direct switch and manual start preserved")
	quit(0)
func fail(message: String) -> void:
	push_error(message); quit(1)
