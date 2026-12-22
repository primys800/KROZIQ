extends "res://shop.gd"
# An independent full-screen online store. All purchases use the authenticated
# server RPC. A pending request is saved before sending so a retry cannot charge twice.
const PENDING_PATH="user://online_shop_pending.cfg"
var auto_load: bool=true
var account_data: Dictionary={}
var catalog: Dictionary={}
var scope: String=""
var busy: bool=false
var pending: Dictionary={}
var status_text: String="Підключення до онлайн-магазину…"
var back_scene: String="res://Home.tscn"

func _ready() -> void:
	back_scene=Network.online_shop_return
	Network.online_shop_return="res://Home.tscn"
	super._ready()
	if auto_load: load_account.call_deferred()

func is_online_shop() -> bool:
	return true
func take_initial_tab() -> int:
	var index: int=Network.online_shop_tab
	Network.online_shop_tab=0
	return clampi(index,0,3)
func shop_note() -> String:
	return status_text
func shop_balance_text() -> String:
	return "— KRO" if account_data.is_empty() else "%d KRO"%int(account_data.get("coins",0))
func shop_stock_text(id: String) -> String:
	return "—" if account_data.is_empty() else "×%d"%int(account_data.get("stock",{}).get(id,0))
func shop_field_status() -> String:
	return Network.profile_field_status(account_data)
func shop_products() -> Array:
	return catalog.get("products",Commerce.PRODUCTS)
func shop_can_buy() -> bool:
	return not busy and not account_data.is_empty() and not scope.is_empty() and pending.is_empty()

func show_tab(index: int,preserve_scroll: bool=false) -> void:
	if busy: return
	super.show_tab(index,preserve_scroll)
	if index==0 or index==3: add_test_ad_card()
	info.text=status_text
	if account_data.is_empty() or not pending.is_empty():
		var panel:=product_card()
		content.move_child(panel.get_parent(),0)
		var label:=Style.label(status_text,18)
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; panel.add_child(label)
		var button:=Button.new()
		button.text="Повторити покупку" if not pending.is_empty() else ("Оновити баланс" if Network.has_saved_session() else "Увійти до акаунта")
		button.custom_minimum_size.y=54; Style.button(button,Style.TEAL,Color.WHITE,20); panel.add_child(button)
		button.pressed.connect(retry_or_connect)
		enable_touch_scroll(scroll_content)

func retry_or_connect() -> void:
	if busy: return
	if not pending.is_empty():
		await purchase_item(str(pending.item),int(pending.qty)); return
	if Network.has_saved_session():
		await load_account(); return
	Network.hub_tab=0
	get_tree().change_scene_to_file("res://OnlineHub.tscn")

func load_account() -> void:
	if busy: return
	busy=true
	status_text="Завантаження онлайн-балансу…"; info.text=status_text
	var session: Dictionary=await Network.resume_session()
	if not is_inside_tree(): return
	if not session.ok:
		busy=false; status_text="Увійдіть до акаунта або перевірте інтернет."
		account_data={}; show_tab(tab,true); return
	var expected: String=Network.account_scope()
	var r: Dictionary=await Network.account()
	if not is_inside_tree(): return
	if not r.ok or expected.is_empty() or expected!=Network.account_scope():
		busy=false; account_data={}; status_text="Не вдалося завантажити баланс. Спробуйте ще раз."; show_tab(tab,true); return
	scope=expected; account_data=r.data
	var offers: Dictionary=await Network.commerce_catalog()
	if not is_inside_tree(): return
	if scope!=Network.account_scope():
		busy=false; account_data={}; status_text="Акаунт змінився. Оновіть баланс."; show_tab(tab,true); return
	if offers.ok and offers.data is Dictionary: catalog=offers.data
	load_pending()
	busy=false
	status_text="Онлайн-магазин • баланс синхронізовано" if pending.is_empty() else "Є незавершений запит. Повторіть ту саму покупку."
	show_tab(tab,true)

func load_pending() -> void:
	pending={}
	var cfg:=ConfigFile.new()
	if cfg.load(PENDING_PATH)!=OK: return
	var value: Variant=cfg.get_value(scope,"purchase",{})
	if value is Dictionary and value.has("id") and value.has("item") and value.has("qty"): pending=value

func persist_pending(value: Dictionary) -> bool:
	var cfg:=ConfigFile.new()
	cfg.load(PENDING_PATH)
	if value.is_empty():
		if cfg.has_section(scope): cfg.erase_section(scope)
	else: cfg.set_value(scope,"purchase",value)
	if cfg.save(PENDING_PATH)!=OK: return false
	pending=value
	return true

func uuid() -> String:
	var bytes: PackedByteArray=Crypto.new().generate_random_bytes(16)
	bytes[6]=(bytes[6]&15)|64; bytes[8]=(bytes[8]&63)|128
	var h: String=bytes.hex_encode()
	return "%s-%s-%s-%s-%s"%[h.substr(0,8),h.substr(8,4),h.substr(12,4),h.substr(16,4),h.substr(20,12)]

func buy(id: String,n: int) -> void:
	await purchase_item(id,n)
func buy_pack(n: int) -> void:
	await purchase_item("pack",n)
func buy_fields(id: String) -> void:
	await purchase_item(id,1)
func claim_daily() -> void:
	# No local training bonus in the online economy.
	return
func show_shortage(cost: int) -> void:
	show_notice("Недостатньо монет","Не вистачає %d KRO\nВаш онлайн-баланс: %d KRO"%[maxi(0,cost-int(account_data.get("coins",0))),int(account_data.get("coins",0))],false,true)

func item_cost(id: String,n: int) -> int:
	if id in Wallet.IDS: return Wallet.price(id,n)
	if id=="pack": return int(Wallet.PACKS.get(n,-1))
	if n==1 and id=="field": return Wallet.FIELD_PRICE
	if n==1 and id=="unlimited_fields": return Wallet.FIELD_UNLIMITED_PRICE
	return -1

func purchase_item(id: String,n: int) -> void:
	if busy or is_instance_valid(notice) or account_data.is_empty() or scope.is_empty() or scope!=Network.account_scope(): return
	var cost: int=item_cost(id,n)
	if cost<0: return
	if not pending.is_empty():
		if pending.item!=id or int(pending.qty)!=n: return
	else:
		if int(account_data.get("coins",0))<cost: show_shortage(cost); return
		if not persist_pending({"id":uuid(),"item":id,"qty":n}):
			show_notice("Покупка недоступна","Не вдалося зберегти запит. Монети не списано.",false); return
	busy=true; info.text="Обробка покупки…"
	var r: Dictionary=await Network.purchase(str(pending.id),id,n)
	if not is_inside_tree(): return
	if scope!=Network.account_scope():
		busy=false; account_data={}; status_text="Акаунт змінився. Оновіть баланс."; show_tab(tab,true); return
	if not r.ok:
		var err: String=str(r.get("error",""))
		# Only definitive business failures clear the request. An HTTP timeout,
		# expired session or other uncertain result keeps its original UUID.
		if err in ["NOT_ENOUGH_KRO","INVALID_PURCHASE","REQUEST_CONFLICT"]:
			persist_pending({})
		busy=false
		status_text="Онлайн-магазин • покупка не виконана" if pending.is_empty() else "Результат невідомий. Повторіть той самий запит."
		show_tab(tab,true)
		if pending.is_empty() and err=="NOT_ENOUGH_KRO":
			show_notice("Недостатньо монет","Оновіть баланс і перевірте доступні KRO.",false,true)
		return
	if not persist_pending({}):
		busy=false; status_text="Покупка підтверджена. Повторіть запит для збереження результату."; show_tab(tab,true); return
	var receipt: Dictionary=r.data if r.data is Dictionary else {}
	account_data.merge(receipt,true)
	Network.remember_online_account(account_data)
	var current: Dictionary=await Network.account()
	if not is_inside_tree(): return
	if scope!=Network.account_scope():
		busy=false; account_data={}; status_text="Акаунт змінився. Оновіть баланс."; show_tab(tab,true); return
	if current.ok: account_data=current.data
	busy=false; status_text="Онлайн-магазин • покупка підтверджена"
	show_tab(tab,true)
	Preferences.play_effect("correct"); Preferences.pulse(40)
	show_notice("Покупка вдала!","Списано: %d KRO\nОнлайн-баланс: %d KRO"%[int(receipt.get("price",cost)),int(account_data.get("coins",0))],true,false,"gift" if id=="pack" else id)

# Test ads never grant an online booster or mutate the training wallet.
func test_ad_bridge():
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"): return null
	return Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.KroziqAds")

func add_test_ad_card() -> void:
	var bridge=test_ad_bridge()
	if bridge==null: return
	var col:=product_card()
	content.move_child(col.get_parent(),0)
	col.add_child(Style.heading("AdMob • тестування",21))
	var label:=Style.label("Тестова реклама Google. Ігрові винагороди та реальні платежі поки не активовані.",16)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(label)
	var b:=Button.new(); b.name="TestRewardedAd"; b.text="Переглянути тестову рекламу"; b.custom_minimum_size.y=52
	Style.button(b,Style.TEAL,Color.WHITE,18); col.add_child(b); b.pressed.connect(show_test_ad)
	var privacy:=Button.new(); privacy.text="Налаштування приватності"; privacy.custom_minimum_size.y=46
	Style.button(privacy,Color.WHITE,Style.NAVY,16); col.add_child(privacy); privacy.pressed.connect(ad_privacy)

func ad_privacy() -> void:
	var bridge=test_ad_bridge()
	if bridge!=null: bridge.privacy(Engine.get_singleton("AndroidRuntime").getActivity())

func show_test_ad() -> void:
	if busy or is_instance_valid(notice): return
	var bridge=test_ad_bridge()
	if bridge==null: return
	busy=true; info.text="Завантаження тестової реклами…"
	if not bool(bridge.showTest(Engine.get_singleton("AndroidRuntime").getActivity())):
		busy=false; info.text="Реклама недоступна"; return
	# Do not use wall-clock timeout to interrupt a fullscreen ad. The SDK reports its terminal state.
	while is_inside_tree() and str(bridge.status()) in ["consent","loading","showing"]:
		await get_tree().create_timer(0.5).timeout
	if not is_inside_tree(): return
	var state: String=str(bridge.status())
	busy=false
	status_text="Тестовий перегляд завершено. Нагороду не нараховано." if state=="test_completed" else ("Перегляд скасовано." if state=="cancelled" else "Реклама недоступна: "+state)
	show_tab(tab,true)

func go_home() -> void:
	if busy: return
	get_tree().change_scene_to_file(back_scene)
