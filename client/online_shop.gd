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
const AD_PENDING_PATH="user://online_ad_pending.cfg"
var ad_pending: Dictionary={}
var ad_buttons: Dictionary={}
var play_prices: Dictionary={}
var play_catalog_note: String="Google Play • перевірка товарів"
const AD_BLUE=Color("#1759C7")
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
	ad_buttons.clear()
	super.show_tab(index,preserve_scroll)
	if index==0 or index==3: add_ad_status_card()
	if index==2: add_play_catalog_card()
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
	load_ad_pending()
	if not ad_pending.is_empty() or bool(catalog.get("ads_enabled",false)): await refresh_ad_status()
	if not is_inside_tree(): return
	busy=false
	if not ad_pending.is_empty(): status_text="Очікуємо підтвердження реклами від сервера."
	else: status_text="Онлайн-магазин • баланс синхронізовано" if pending.is_empty() else "Є незавершений запит. Повторіть ту саму покупку."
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

# Read-only billing integration. No purchase flow is enabled.
func billing_bridge():
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"): return null
	return Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.KroziqBilling")

func shop_coin_price(offer: Dictionary) -> String:
	return str(play_prices.get(str(offer.sku),"~%d грн • попередня ціна"%int(offer.proposed_uah)))

func add_play_catalog_card() -> void:
	if billing_bridge()==null: return
	var col:=product_card()
	content.move_child(col.get_parent(),0)
	var label:=Style.label(play_catalog_note,16); label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(label)
	var b:=Button.new(); b.text="Перевірити товари Google Play"; b.custom_minimum_size.y=52
	Style.button(b,AD_BLUE,Color.WHITE,18); col.add_child(b); b.pressed.connect(query_play_catalog)

func query_play_catalog() -> void:
	if busy: return
	var bridge=billing_bridge()
	if bridge==null: return
	busy=true; info.text="Підключення до Google Play…"
	var activity=Engine.get_singleton("AndroidRuntime").getActivity()
	if not bool(bridge.query(activity)):
		busy=false; play_catalog_note="Google Play недоступний."; show_tab(tab,true); return
	for attempt in range(60):
		if str(bridge.status())!="loading": break
		await get_tree().create_timer(0.5).timeout
		if not is_inside_tree(): return
	var state: String=str(bridge.status())
	if state=="ready":
		var parsed: Variant=JSON.parse_string(str(bridge.details()))
		play_prices=parsed if parsed is Dictionary else {}
		play_catalog_note="Google Play: знайдено %d із 4 товарів. Оплати вимкнено."%play_prices.size()
	else:
		play_catalog_note="Google Play: "+(str(bridge.error()).substr(0,160) if state=="error" else "час очікування вичерпано")
	bridge.close(activity)
	busy=false; show_tab(tab,true)

# A local SDK completion never credits inventory. The server confirms a specific nonce.
func test_ad_bridge():
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"): return null
	return Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.KroziqAds")

func add_ad_offer(col: VBoxContainer,id: String) -> void:
	if test_ad_bridge()==null: return
	var live: bool=bool(catalog.get("ads_enabled",false))
	var b:=Button.new(); b.name="RewardAd_"+id
	b.text="▶ Реклама • +1" if live else "▶ Тест реклами • без нагороди"
	b.custom_minimum_size.y=50
	Style.button(b,AD_BLUE,Color.WHITE,18); col.add_child(b)
	b.disabled=not shop_can_buy() or not ad_pending.is_empty()
	b.pressed.connect(show_reward_ad.bind(id)); ad_buttons[id]=b

func add_ad_status_card() -> void:
	if test_ad_bridge()==null: return
	var col:=product_card()
	content.move_child(col.get_parent(),0)
	var label:=Style.label("Реклама за бустери — без добового ліміту. Поля — до 2 на добу." if bool(catalog.get("ads_enabled",false)) else "Тестовий режим AdMob • винагороди вимкнено.",16)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(label)
	if not ad_pending.is_empty():
		var check:=Button.new(); check.text="Перевірити винагороду"; check.custom_minimum_size.y=50
		Style.button(check,Style.TEAL,Color.WHITE,18); col.add_child(check); check.pressed.connect(check_ad_reward)
	var demo:=Button.new(); demo.name="AdDiagnostics"; demo.text="Перевірити тестову рекламу (без нагороди)"; demo.custom_minimum_size.y=52
	Style.button(demo,AD_BLUE,Color.WHITE,16); col.add_child(demo); demo.pressed.connect(run_demo_ad)
	var privacy:=Button.new(); privacy.text="Налаштування приватності"; privacy.custom_minimum_size.y=46
	Style.button(privacy,Color.WHITE,Style.NAVY,16); col.add_child(privacy); privacy.pressed.connect(ad_privacy)

# Google sample unit is always safe to request and never creates a reward session.
func run_demo_ad() -> void:
	if busy or is_instance_valid(notice): return
	var bridge=test_ad_bridge()
	if bridge==null: return
	busy=true; info.text="Завантаження тестової реклами…"
	if not bool(bridge.showTest(Engine.get_singleton("AndroidRuntime").getActivity())):
		busy=false; status_text="Тестова реклама недоступна."; show_tab(tab,true); return
	while is_inside_tree() and str(bridge.status()) in ["consent","loading","showing"]:
		await get_tree().create_timer(0.5).timeout
	if not is_inside_tree(): return
	var state: String=str(bridge.status())
	var detail: String=str(bridge.detail())
	busy=false
	status_text="Тестову рекламу показано. Без нагороди." if state=="test_completed" else ad_error_title(state)
	show_tab(tab,true)
	if state!="test_completed" and state!="cancelled": show_notice(status_text,detail if not detail.is_empty() else state,false)

func ad_error_title(state: String) -> String:
	match state:
		"not_test_device": return "SDK не розпізнав тестовий пристрій."
		"load_error": return "Рекламу не завантажено."
		"show_error": return "Помилка показу реклами."
		"consent_error": return "Не отримано рекламну згоду."
		"cancelled": return "Рекламу закрито до завершення."
		_: return "Помилка рекламного SDK."

func ad_privacy() -> void:
	var bridge=test_ad_bridge()
	if bridge!=null and not busy: bridge.privacy(Engine.get_singleton("AndroidRuntime").getActivity())

func load_ad_pending() -> void:
	ad_pending={}
	var cfg:=ConfigFile.new()
	if cfg.load(AD_PENDING_PATH)!=OK: return
	var saved: Variant=cfg.get_value(scope,"session",{})
	if saved is Dictionary and saved.has("session_id"): ad_pending=saved

func save_ad_pending(value: Dictionary) -> bool:
	var cfg:=ConfigFile.new()
	cfg.load(AD_PENDING_PATH)
	if value.is_empty():
		if cfg.has_section(scope): cfg.erase_section(scope)
	else: cfg.set_value(scope,"session",value)
	if cfg.save(AD_PENDING_PATH)!=OK: return false
	ad_pending=value
	return true

func refresh_ad_status() -> String:
	if scope.is_empty() or scope!=Network.account_scope(): return "unknown"
	var sid: Variant=ad_pending.get("session_id",null)
	var r: Dictionary=await Network.social_rpc("ad_status",{"session_id":sid})
	if not is_inside_tree() or scope!=Network.account_scope(): return "unknown"
	if not r.ok or not r.data is Dictionary: return "unknown"
	var state: String=str(r.data.get("state","unknown"))
	if state=="pending":
		save_ad_pending(r.data)
	elif state in ["credited","cancelled","expired","none"]:
		if state=="credited":
			var current: Dictionary=await Network.account()
			if not is_inside_tree() or scope!=Network.account_scope(): return "unknown"
			if not current.ok: return "unknown"
			account_data=current.data
			Network.remember_online_account(account_data)
		if not save_ad_pending({}): return "unknown"
	return state

func check_ad_reward() -> void:
	if busy or scope!=Network.account_scope(): return
	busy=true; info.text="Перевіряємо винагороду…"
	var state: String=await refresh_ad_status()
	if not is_inside_tree(): return
	busy=false
	status_text="Винагороду зараховано." if state=="credited" else ("Очікуємо підтвердження від Google." if state in ["pending","unknown"] else "Немає незавершеної винагороди.")
	show_tab(tab,true)

func cancel_unshown_ad() -> void:
	if ad_pending.is_empty() or scope!=Network.account_scope(): return
	var r: Dictionary=await Network.social_rpc("cancel_ad",{"session_id":ad_pending.session_id})
	if not is_inside_tree() or scope!=Network.account_scope(): return
	if r.ok: await refresh_ad_status()

func show_reward_ad(id: String) -> void:
	if not shop_can_buy() or not ad_pending.is_empty() or is_instance_valid(notice) or scope!=Network.account_scope(): return
	var bridge=test_ad_bridge()
	if bridge==null: return
	busy=true; info.text="Завантаження реклами…"
	var live: bool=bool(catalog.get("ads_enabled",false))
	var started: bool=false
	if live:
		var r: Dictionary=await Network.social_rpc("ad_session",{"item":id})
		if not is_inside_tree(): return
		if scope!=Network.account_scope(): busy=false; return
		if not r.ok or not r.data is Dictionary:
			await refresh_ad_status()
			if not is_inside_tree(): return
			busy=false; status_text="Ліміт полів на добу вичерпано." if str(r.get("error",""))=="AD_FIELD_LIMIT" else "Реклама недоступна. Перевірте стан винагороди."
			show_tab(tab,true); return
		if not save_ad_pending(r.data):
			# A nonce is never shown if its receipt could not be persisted.
			await Network.social_rpc("cancel_ad",{"session_id":r.data.session_id})
			if not is_inside_tree(): return
			busy=false; status_text="Не вдалося зберегти запит реклами."; show_tab(tab,true); return
		started=bool(bridge.showRewarded(Engine.get_singleton("AndroidRuntime").getActivity(),str(ad_pending.session_id)))
	else:
		started=bool(bridge.showTest(Engine.get_singleton("AndroidRuntime").getActivity()))
	if not started:
		if live: await cancel_unshown_ad()
		if not is_inside_tree(): return
		busy=false; status_text="Реклама недоступна."; show_tab(tab,true); return
	while is_inside_tree() and str(bridge.status()) in ["consent","loading","showing"]:
		await get_tree().create_timer(0.5).timeout
	if not is_inside_tree(): return
	var native_state: String=str(bridge.status())
	var native_detail: String=str(bridge.detail())
	if scope!=Network.account_scope(): busy=false; return
	if not live:
		status_text="Тестовий перегляд завершено. Нагороду не нараховано." if native_state=="test_completed" else ad_error_title(native_state)
	elif native_state=="awaiting_server":
		info.text="Google підтверджує винагороду…"
		var state: String="pending"
		for attempt in range(6):
			state=await refresh_ad_status()
			if not is_inside_tree(): return
			if state not in ["pending","unknown"]: break
			await get_tree().create_timer(2.0).timeout
			if not is_inside_tree(): return
		status_text="Винагороду зараховано!" if state=="credited" else "Винагорода очікує підтвердження. Перевірте пізніше."
	else:
		await cancel_unshown_ad()
		if not is_inside_tree(): return
		status_text=ad_error_title(native_state)
	busy=false; show_tab(tab,true)
	if native_state in ["not_test_device","load_error","show_error","consent_error","error"]:
		var explanation: String=native_detail if not native_detail.is_empty() else native_state
		if native_state=="not_test_device": explanation+="\nЛокальна реєстрація не підтверджена SDK. Потрібен тестовий ID із Logcat. Реальний показ заблоковано."
		show_notice(status_text,explanation.substr(0,400),false)

func go_home() -> void:
	if busy: return
	get_tree().change_scene_to_file(back_scene)
