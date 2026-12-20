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
	game.queue_free()
	await process_frame
	var shop=load("res://Shop.tscn").instantiate()
	get_root().add_child(shop)
	await process_frame
	shop.set_quantity("hint",5)
	check(shop.quantity_labels.hint.text=="5" and shop.price_buttons.hint.text=="135 KRO","quantity and price display")
	shop.set_quantity("hint",1)
	shop.buy_selected("hint")
	check(wallet.coins==170 and shop.notice_title.text=="Покупка успішна!","purchase popup")
	shop.buy("hint",1)
	check(wallet.coins==170,"modal blocks duplicate purchase")
	shop.close_notice()
	await process_frame
	shop.buy_pack(1)
	check(wallet.coins==170 and shop.notice_title.text=="Недостатньо монет","shortage popup")
	check(shop.notice_detail.text.contains("10 KRO"),"exact missing amount")
	shop.close_notice(true)
	check(shop.tab==2,"go to coins")
	shop.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wallet.storage_path))
	wallet.storage_path=old_path; wallet.coins=old_coins; wallet.stock=old_stock
	print("UI regression: one booster total, purchase and shortage dialogs")
	quit(1 if failed else 0)
