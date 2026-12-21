extends SceneTree
var failed:=false
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var wallet=get_root().get_node("Wallet")
	var old_path: String=wallet.storage_path
	var old_coins: int=wallet.coins
	var old_stock: Dictionary=wallet.stock.duplicate()
	var old_claims: Dictionary=wallet.reward_claims.duplicate()
	wallet.storage_path="user://ci_ui_regression.cfg"
	wallet.coins=200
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
	check(game.booster_buy_button.text=="+2 за 80 KRO","match price shown")
	var old_seconds: int=game.seconds
	game.tick()
	check(game.seconds==old_seconds,"timer unchanged during purchase")
	game.buy_match_boosters()
	check(wallet.coins==120 and wallet.stock.time==2 and game.coin_balance.text=="120","two boosters credited and coin balance updated")
	check(game.booster_notice.text.contains("Покупка вдала!"),"match purchase confirmation")
	game.buy_match_boosters()
	game.buy_match_boosters()
	check(wallet.coins==40 and wallet.stock.time==4 and game.booster_buy_button.disabled,"insufficient funds do not charge")
	game.close_booster_offer()
	check(not game.turn_timer.paused and game.booster_used,"purchase preserves turn limit")
	game.use_booster("time")
	check(wallet.stock.time==4 and game.seconds==old_seconds,"cannot use second booster")
	game.restart()
	wallet.coins=200; wallet.stock.hint=0
	game.render()
	game.booster_plus.hint.pressed.emit()
	check(is_instance_valid(game.booster_overlay) and game.booster_use_button.disabled,"empty hint opens offer")
	game.booster_buy_button.pressed.emit()
	check(wallet.coins==140 and wallet.stock.hint==2 and not game.booster_use_button.disabled,"purchased hint usable immediately")
	check(game.selected==-1,"no preselected tile needed")
	game.booster_use_button.pressed.emit()
	check(not is_instance_valid(game.booster_overlay) and game.booster_used and wallet.stock.hint==1,"use purchased hint directly")
	check(game.selected>=0 and not game.hinted_cell.is_empty() and game.game.solution[game.hinted_cell]==game.game.hand[game.selected],"hint selects matching tile and cell")
	var hint_cell: String=game.hinted_cell
	var hint_index: int=game.hinted_tile
	var other_index: int=-1
	for i in range(game.game.hand.size()):
		if game.game.hand[i]!=game.game.hand[hint_index]: other_index=i; break
	if other_index>=0:
		game.select_tile(other_index)
		game.place(hint_cell,other_index)
		check(game.drafts.is_empty() and game.hint_valid(),"wrong drag into highlighted cell rejected")
		game.select_tile(other_index)
	game.cell_clicked(hint_cell)
	check(game.drafts.get(hint_index,"")==hint_cell and game.game.hand[hint_index]==game.game.solution[hint_cell],"hint tap uses matching tile")
	var reward_before: int=wallet.coins
	game.submit_turn()
	check(game.review_cells[hint_cell].correct and wallet.coins==reward_before,"hint correct and no coins mid-match")
	game.restart()
	wallet.coins=200; wallet.stock.time=0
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
	check(game.game.hand==initial and game.tray.get_child_count()==5,"empty turn preserves rack in actual UI")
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
	check(game.game.hand==initial and game.tray.get_child_count()==5,"incorrect tile returns to rack")
	check(game.match_stats.wrong==1 and game.match_stats.correct==0 and game.game.scores[0]==0,"wrong tile earns no points")
	wallet.coins=200; wallet.stock.time=0; wallet.stock.hint=2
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
	check(shop.quantity_labels.hint.text=="5" and shop.price_buttons.hint.text=="135 KRO","quantity and price display")
	shop.set_quantity("hint",1)
	shop.buy_selected("hint")
	check(wallet.coins==170 and shop.notice_title.text=="Покупка вдала!","purchase popup")
	check(shop.notice_detail.text.contains("Залишок: 170 KRO") and shop.notice_detail.text.contains("У запасі: ×3"),"purchase receipt")
	shop.buy("hint",1)
	check(wallet.coins==170,"modal blocks duplicate purchase")
	shop.close_notice()
	for frame in range(5): await process_frame
	check(shop.scroll.scroll_vertical==120,"purchase keeps scroll position")
	shop.buy_pack(1)
	check(wallet.coins==170 and shop.notice_title.text=="Недостатньо монет","shortage popup")
	check(shop.notice_detail.text.contains("10 KRO"),"exact missing amount")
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
