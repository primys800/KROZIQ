extends SceneTree
const Feed=preload("res://home_match_feed.gd")
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var rows: Array=[
	 {"id":"a","status":"playing","you":"me","turn_player":"me","opponent":"Друг","own_score":5,"rival_score":7,"session_deadline":"2026-12-23T12:00:00+00:00"},
	 {"id":"b","status":"waiting","random_room":true},
	 {"id":"c","status":"playing","you":"me","turn_player":"other","opponent":"Суперник"},
	 {"id":"d","status":"finished"},
	 {"id":"e","status":"waiting","random_room":false},
	 {"id":"a","status":"playing","you":"me","turn_player":"me"}]
	var groups: Dictionary=Feed.groups(rows)
	if groups.mine.size()!=1 or groups.search.size()!=1 or groups.waiting.size()!=2: fail("Home grouping"); return
	if Feed.timestamp("2026-12-23T14:00:00+02:00")!=Feed.timestamp("2026-12-23T12:00:00Z"): fail("UTC offset"); return
	if Feed.remaining("2026-12-23T12:00:00Z",Feed.timestamp("2026-12-23T11:58:00Z"))!="02:00": fail("Session countdown"); return
	if Feed.compact_fields({})!="—" or Feed.compact_fields({"fields":3,"available_fields":2})!="2/5" or Feed.compact_fields({"fields":5,"extra_fields":3,"available_fields":7})!="7/8": fail("Compact server field count"); return
	if Feed.compact_fields({"available_fields":19,"server_time":"2026-12-22T12:00:00Z","unlimited_until":"2026-12-23T12:00:00Z"})!="∞ · 19": fail("Unlimited field display"); return
	root.size=Vector2i(540,960)
	var home=load("res://Home.tscn").instantiate()
	root.add_child(home); await process_frame
	if home.home_fields==null or home.field_label!=null or home.home_fields.pressed.get_connections().is_empty(): fail("Compact clickable fields header"); return
	for node in home.find_children("*","Button",true,false):
		if node.text in ["Нагороди","Історія"]: fail("Removed home shortcuts"); return
	home.render_home_matches(rows)
	if home.home_list.get_child(0).get_theme_color("font_color")!=preload("res://ui_style.gd").NAVY: fail("Dark readable home headings"); return
	if not home.home_list.get_child(0).text.begins_with("ШУКАЄМО СУПЕРНИКА"): fail("Search group first"); return
	if not home.home_list.get_child(2).text.begins_with("ТВІЙ ХІД"): fail("Own turns second"); return
	if home.home_feed_buttons.size()!=4 or home.home_feed_buttons.has("d"): fail("Home cards exclude finished"); return
	if home.home_feed_buttons.a.pressed.get_connections().is_empty(): fail("Direct navigation"); return
	if home.home_scroll==null or home.home_scroll.scroll_deadzone!=12: fail("Scrollable matches"); return
	var many: Array=rows.duplicate(true)
	for i in range(20):
		many.append({"id":"extra%d"%i,"status":"playing","you":"me","turn_player":"other","opponent":"Гравець %d"%i})
	home.render_home_matches(many)
	for i in range(5): await process_frame
	var scroll: ScrollContainer=home.home_scroll
	var bar: VScrollBar=scroll.get_v_scroll_bar()
	if home.home_feed_buttons.size()!=24 or bar.max_value<=bar.page: fail("24 matches overflow and can scroll"); return
	var header_pos: Vector2=home.home_fields.global_position
	var play_pos: Vector2=home.home_new_game.global_position
	var nav_pos: Vector2=home.home_nav.global_position
	var top: Vector2=home.home_feed_buttons.b.global_position
	scroll.scroll_vertical=200
	for i in range(4): await process_frame
	if scroll.scroll_vertical!=200 or home.home_feed_buttons.b.global_position.y>=top.y: fail("Match cards move on scroll"); return
	if home.home_fields.global_position!=header_pos or home.home_new_game.global_position!=play_pos or home.home_nav.global_position!=nav_pos: fail("Header and bottom remain fixed"); return
	home.render_home_matches(many)
	for i in range(6): await process_frame
	if scroll.scroll_vertical!=200: fail("Refresh preserves scroll position"); return
	scroll.scroll_vertical=int(bar.max_value)
	for i in range(4): await process_frame
	var last: Control=home.home_feed_buttons["extra19"]
	if last.global_position.y+last.size.y>scroll.global_position.y+scroll.size.y+2: fail("Last match reachable"); return
	home.show_more(); await process_frame
	if home.home_fields!=null or home.home_list!=null: fail("Clear home header"); return
	home.show_modes(); await process_frame
	if home.field_label==null: fail("Full fields in mode selection"); return
	if home.home_list!=null: fail("Old home refs"); return
	home.queue_free(); await process_frame
	print("PASS: home feed grouping, timer, navigation and scroll")
	quit(0)
func fail(message: String) -> void:
	push_error(message); quit(1)
