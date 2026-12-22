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
	var home=load("res://Home.tscn").instantiate()
	root.add_child(home); await process_frame
	home.render_home_matches(rows)
	if home.home_feed_buttons.size()!=4 or home.home_feed_buttons.has("d"): fail("Home cards exclude finished"); return
	if home.home_feed_buttons.a.pressed.get_connections().is_empty(): fail("Direct navigation"); return
	if home.home_scroll==null or home.home_scroll.scroll_deadzone!=12: fail("Scrollable matches"); return
	home.show_modes(); await process_frame
	if home.home_list!=null: fail("Old home refs"); return
	home.queue_free(); await process_frame
	print("PASS: home feed grouping, timer, navigation and scroll")
	quit(0)
func fail(message: String) -> void:
	push_error(message); quit(1)
