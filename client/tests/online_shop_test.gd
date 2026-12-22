extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var wallet=get_root().get_node("Wallet")
	var coins: int=wallet.coins
	var stock: Dictionary=wallet.stock.duplicate(true)
	var shop=load("res://OnlineShop.tscn").instantiate()
	shop.auto_load=false
	root.add_child(shop)
	await process_frame
	if shop.balance.text!="— KRO" or not shop.price_buttons.hint.disabled:
		fail("Online shop must not show training money or enable unloaded purchase"); return
	shop.account_data={"coins":347,"stock":{"hint":7},"fields":3,"available_fields":2}
	shop.scope="fixture"
	shop.show_tab(0)
	await process_frame
	if shop.balance.text!="347 KRO" or shop.shop_stock_text("hint")!="×7" or shop.price_buttons.hint.disabled:
		fail("Authenticated online balance/stock rendering"); return
	shop.show_tab(1)
	await process_frame
	if shop.content.get_child_count()==0: fail("Pack cards missing"); return
	shop.show_tab(2)
	await process_frame
	if shop.content.get_child_count()!=4: fail("Online coin tab must not grant a training daily bonus"); return
	shop.show_tab(3)
	await process_frame
	if not shop.fields_label.text.contains("3/5") or shop.field_offer_buttons.field.disabled: fail("Online field cards"); return
	shop.pending={"id":"fixture","item":"hint","qty":1}
	shop.show_tab(0)
	if not shop.price_buttons.hint.disabled: fail("Pending purchase must block new purchases"); return
	if wallet.coins!=coins or wallet.stock!=stock: fail("Online shop changed training wallet"); return
	if shop.get_node_or_null("Lobby")!=null: fail("Online shop contains lobby"); return
	shop.queue_free()
	await process_frame
	print("PASS: dedicated online shop, tabs, online balances, pending guard, separate training wallet")
	quit(0)
func fail(message: String) -> void:
	push_error(message)
	quit(1)
