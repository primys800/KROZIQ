extends SceneTree
var failed:=false
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func _initialize() -> void:
	run.call_deferred()
	watchdog.call_deferred()
func watchdog() -> void:
	await create_timer(40.0).timeout
	push_error("UI regression did not finish")
	quit(1)
func run() -> void:
	var wallet=get_root().get_node("Wallet")
	var old_path: String=wallet.storage_path
	var old_coins: int=wallet.coins
	var old_stock: Dictionary=wallet.stock.duplicate()
	var old_claims: Dictionary=wallet.reward_claims.duplicate()
	wallet.storage_path="user://ci_ui_regression.cfg"
	wallet.coins=1000
	wallet.stock={"hint":2,"time":2,"replace":2,"super":2}
	var game=load("res://Offline.tscn").instantiate()
	get_root().add_child(game)
	await process_frame
	game.use_booster("time")
	check(game.seconds==75 and wallet.stock.time==1 and game.booster_used,"first booster works")
	var total_before: Dictionary=wallet.stock.duplicate()
	game.use_booster("super")
	check(wallet.stock==total_before and game.drafts.is_empty(),"second kind blocked")
	game.clear_drafts()
	game.use_booster("time")
	check(game.seconds==75 and wallet.stock.time==1,"clear does not reset limit")
	for b in game.booster_row.get_children(): check(b.disabled,"all boosters disabled")
	game.restart()
	check(not game.booster_used,"new game resets limit")
	game.use_booster("time")
	check(wallet.stock.time==0,"new turn can use booster")
	game.open_booster_offer("time")
	check(is_instance_valid(game.booster_overlay) and game.turn_timer.paused,"in-match booster shop pauses bot-match timer")
	check(game.booster_ad_button.disabled,"future ad reward unavailable")
	check(game.booster_buy_button.text=="+2 за 440 KRO","match price shown")
	var old_seconds: int=game.seconds
	game.tick()
	check(game.seconds==old_seconds,"timer unchanged during purchase")
	game.buy_match_boosters()
	check(wallet.coins==560 and wallet.stock.time==2 and game.coin_balance.text=="560","two boosters credited and coin balance updated")
	check(game.booster_notice.text.contains("Покупка вдала!"),"match purchase confirmation")
	game.buy_match_boosters()
	game.buy_match_boosters()
	check(wallet.coins==120 and wallet.stock.time==4 and game.booster_buy_button.disabled,"insufficient funds do not charge")
	game.close_booster_offer()
	check(not game.turn_timer.paused and game.booster_used,"purchase preserves turn limit")
	game.use_booster("time")
	check(wallet.stock.time==4 and game.seconds==old_seconds,"cannot use second booster")
	game.restart()
	wallet.coins=1000; wallet.stock.hint=0
	game.render()
	game.booster_plus.hint.pressed.emit()
	check(is_instance_valid(game.booster_overlay) and game.booster_use_button.disabled,"empty hint opens offer")
	game.booster_buy_button.pressed.emit()
	check(wallet.coins==640 and wallet.stock.hint==2 and not game.booster_use_button.disabled,"purchased hint usable immediately")
	check(game.selected==-1,"no preselected tile needed")
	game.booster_use_button.pressed.emit()
	check(not is_instance_valid(game.booster_overlay) and game.hint_pending and not game.booster_used and wallet.stock.hint==2,"hint awaits target before spending")
	var hint_cell: String=""
	for k in game.game.solution:
		if game.game.solution[k]==game.game.hand[0]: hint_cell=k; break
	var original_hand: Array=game.game.hand.duplicate()
	var original_score: int=game.game.scores[0]
	game.cell_clicked(hint_cell)
	check(game.revealed_hints.get(hint_cell,"")==game.game.solution[hint_cell] and wallet.stock.hint==1 and game.booster_used,"reveal requested cell")
	check(game.drafts.is_empty() and game.game.board.is_empty() and game.game.hand==original_hand and game.game.scores[0]==original_score,"hint is not a placement or a draw")
	check(game.cell_nodes[hint_cell].get_theme_color("font_color")==Color("#778b99"),"hint letter is grey")
	game.cell_clicked(hint_cell)
	check(game.drafts.is_empty(),"tapping revealed cell alone never places a tile")
	game.place(hint_cell,0)
	check(game.drafts.get(0,"")==hint_cell,"manual placement accepted")
	var reward_before: int=wallet.coins
	game.submit_turn()
	check(game.review_cells[hint_cell].correct and wallet.coins==reward_before,"hint correct and no coins mid-match")
	game.restart()
	var missing_cell: String=""
	for k in game.game.solution:
		if not game.game.hand.has(game.game.solution[k]): missing_cell=k; break
	check(not missing_cell.is_empty(),"fixture for unavailable letter")
	var saved_hand: Array=game.game.hand.duplicate()
	game.use_booster("hint")
	game.cell_clicked(missing_cell)
	check(game.revealed_hints.get(missing_cell,"")==game.game.solution[missing_cell] and game.feedback.text.contains("немає серед літер"),"hint works without matching rack letter")
	check(game.game.hand==saved_hand and game.drafts.is_empty() and wallet.stock.hint==0,"no automatic tile or extra draw")
	game.clear_drafts()
	check(game.revealed_hints.has(missing_cell),"undo keeps paid reveal")
	game.submit_turn()
	check(game.revealed_hints.has(missing_cell),"pass keeps reveal for future turns")
	game.restart()
	wallet.coins=1000; wallet.stock.time=0
	game.render()
	game.booster_plus.time.pressed.emit()
	game.booster_buy_button.pressed.emit()
	game.close_booster_offer()
	game.booster_buttons.time.pressed.emit()
	check(game.seconds==75 and wallet.stock.time==1,"purchased booster works after return to game")
	game.restart()
	var initial: Array=game.game.hand.duplicate()
	game.submit_button.pressed.emit()
	game.review_timer.stop(); game.finish_review()
	game.bot_timer.stop(); game.bot_turn()
	game.review_timer.stop(); game.finish_review()
	check_ui_refill(game,initial)
	initial=game.game.hand.duplicate()
	var wrong_cell: String=""
	for k in game.game.solution:
		if not game.game.board.has(k) and game.game.solution[k]!=initial[0]:
			wrong_cell=k; break
	game.place(wrong_cell,0)
	game.submit_button.pressed.emit()
	check(game.reviewing and game.review_cells.has(wrong_cell) and not game.review_cells[wrong_cell].correct,"wrong letter is marked red")
	game.review_timer.stop(); game.finish_review()
	game.bot_timer.stop(); game.bot_turn()
	game.review_timer.stop(); game.finish_review()
	check_ui_refill(game,initial)
	check(game.match_stats.wrong==1 and game.match_stats.correct==0 and game.game.scores[0]==0,"wrong tile earns no points")
	wallet.coins=1000; wallet.stock.time=0; wallet.stock.hint=2
	game.queue_free()
	await process_frame
	var shop=load("res://Shop.tscn").instantiate()
	get_root().add_child(shop)
	for frame in range(4): await process_frame
	check(shop.scroll.scroll_deadzone==12 and shop.price_buttons.hint.mouse_filter==Control.MOUSE_FILTER_PASS,"touch scroll configuration")
	check(shop.price_buttons.hint.action_mode==BaseButton.ACTION_MODE_BUTTON_RELEASE,"purchase on release")
	check(shop.scroll.get_v_scroll_bar().max_value>shop.scroll.get_v_scroll_bar().page,"scroll content exceeds viewport")
	shop.scroll.scroll_vertical=120
	shop.set_quantity("hint",5)
	check(shop.quantity_labels.hint.text=="5" and shop.price_buttons.hint.text=="810 KRO","quantity and price display")
	shop.set_quantity("hint",1)
	shop.buy_selected("hint")
	check(wallet.coins==820 and shop.notice_title.text=="Покупка вдала!","purchase popup")
	check(shop.notice_detail.text.contains("Залишок: 820 KRO") and shop.notice_detail.text.contains("У запасі: ×3"),"purchase receipt")
	shop.buy("hint",1)
	check(wallet.coins==820,"modal blocks duplicate purchase")
	shop.close_notice()
	for frame in range(5): await process_frame
	check(shop.scroll.scroll_vertical==120,"purchase keeps scroll position")
	shop.buy_pack(1)
	check(wallet.coins==820 and shop.notice_title.text=="Недостатньо монет","shortage popup")
	check(shop.notice_detail.text.contains("180 KRO"),"exact missing amount")
	shop.close_notice(true)
	check(shop.tab==2,"go to coins")
	shop.show_tab(1)
	for frame in range(4): await process_frame
	for i in range(4):
		var title=shop.find_child("PackTitle"+str(i),true,false)
		check(is_instance_valid(title) and title.size.y>=42,"complete pack title background")
	shop.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wallet.storage_path))
	wallet.storage_path=old_path; wallet.coins=old_coins; wallet.stock=old_stock; wallet.reward_claims=old_claims
	var prefs=get_root().get_node("Preferences")
	var pref_path: String=prefs.storage_path
	var old_values: Dictionary=prefs.values.duplicate()
	prefs.storage_path="user://ci_preferences.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs.storage_path))
	prefs.load_preferences()
	var home=load("res://Home.tscn").instantiate(); get_root().add_child(home)
	home.show_settings()
	for frame in range(4): await process_frame
	check(home.setting_switches.size()==4,"four functional settings")
	check(home.settings_scroll.scroll_deadzone==12,"settings scroll configuration")
	for id in prefs.KEYS:
		home.setting_switches[id].button_pressed=true
		check(prefs.enabled(id),"toggle updates setting "+id)
	prefs.load_preferences()
	for id in prefs.KEYS: check(prefs.enabled(id),"persist setting "+id)
	home.setting_switches.music.button_pressed=false
	check(not prefs.enabled("music") and not prefs.music.playing,"music stops")
	home.show_rules(true)
	for frame in range(5): await process_frame
	var rules: ScrollContainer=home.find_child("RulesScroll",true,false)
	check(is_instance_valid(rules) and rules.get_v_scroll_bar().max_value>rules.get_v_scroll_bar().page,"Rules page scrolls")
	var all_rules: String=""
	for label in rules.find_children("*","Label",true,false): all_rules+=label.text+" "
	for required in ["5 полів","одним суперником","30 хвилин","20 одночасних","6 годин","24 годин","60 секунд","Поразка","70%","450 KRO","1800 KRO"]:
		check(all_rules.contains(required),"Rules cover "+required)
	var style=preload("res://ui_style.gd")
	var bell:=Button.new(); bell.custom_minimum_size=Vector2(54,48); home.add_child(bell); bell.size=Vector2(54,48)
	style.icon_button(bell,"bell",28)
	for count in [1,4,12,100,0]:
		style.bell_count(bell,count)
		await process_frame
		var n: Label=bell.get_node("BellCount")
		check(bell.text.is_empty() and n.visible==(count>0) and absf(n.get_rect().get_center().x-bell.size.x/2.0)<1.0,"Centered notification count")
	# Load after the SceneTree autoloads have initialized; preloading the
	# scene script at compile time cannot resolve Network in --script mode.
	var hub=load("res://online_hub.gd")
	if hub==null or not hub.can_instantiate():
		push_error("Online hub script failed to load at runtime")
		quit(1); return
	var notices: Array=[{"id":1,"read_at":"old"},{"id":2,"read_at":null},{"id":3,"read_at":null}]
	check(hub.unread_rows(notices).size()==2,"Read notices hidden")
	var network=get_root().get_node("Network")
	var remaining: Dictionary=network.inbox_after_read({"rows":notices,"unread":2,"latest":3},2,0,1)
	check(remaining.unread==1 and remaining.rows.size()==1 and remaining.rows[0].id==3,"Read one removes only selected notice")
	remaining=network.inbox_after_read(remaining,0,3,1)
	check(remaining.unread==0 and remaining.rows.is_empty(),"Read all clears visible notices")
	home.queue_free(); await process_frame
	var profile=load("res://Profile.tscn").instantiate(); get_root().add_child(profile)
	for frame in range(5): await process_frame
	check(profile.scroll.scroll_deadzone==12 and profile.avatar_select.mouse_filter==Control.MOUSE_FILTER_PASS,"profile touch scroll")
	check(profile.scroll.get_v_scroll_bar().max_value>profile.scroll.get_v_scroll_bar().page,"profile scrollable")
	profile.scroll.scroll_vertical=150
	check(profile.scroll.scroll_vertical==150,"profile scroll position")
	profile.show_tab(1)
	for frame in range(3): await process_frame
	check(profile.scroll.scroll_vertical==0,"profile tab resets position")
	profile.queue_free(); await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs.storage_path))
	prefs.storage_path=pref_path; prefs.values=old_values; prefs.apply_music()
	print("UI regression: purchase, settings persistence, profile scrolling and booster limit")
	quit(1 if failed else 0)

func check_ui_refill(game,previous: Array) -> void:
	var pool: Array=game.game.remaining_letters()
	var retained: Array=[]
	for letter in previous:
		if pool.has(letter): pool.erase(letter); retained.append(letter)
	check(game.game.hand.slice(0,retained.size())==retained and game.tray.get_child_count()==game.game.hand.size(),"rack keeps all still usable tiles after opponent move")
