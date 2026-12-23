extends Control
const Style=preload("res://ui_style.gd")
const Commerce=preload("res://commerce_catalog.gd")
var stack: VBoxContainer
var content: VBoxContainer
var scroll: ScrollContainer
var scroll_revision: int=0
var scroll_content: MarginContainer
var balance: Label
var fields_label: Label
var field_offer_buttons: Dictionary={}
var field_timer: Timer
var info: Label
var tab:=0
var quantities: Dictionary={}
var price_buttons: Dictionary={}
var quantity_labels: Dictionary={}
var tab_buttons: Array[Button]=[]
var notice: ColorRect
var notice_title: Label
var notice_detail: Label
var notice_action: Button
func _ready() -> void:
	stack=Style.layout(self,true)
	stack.add_child(Style.brand(Vector2(210,52)))
	var head:=HBoxContainer.new(); stack.add_child(head)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back)
	back.pressed.connect(go_home); head.add_child(back)
	var title:=Style.heading("Магазин",34); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; head.add_child(title)
	var wallet_panel:=PanelContainer.new()
	var wallet_skin:=Style.panel(Color("#f5fbff"),Color.WHITE,24)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: wallet_skin.set_content_margin(side,5)
	wallet_panel.add_theme_stylebox_override("panel",wallet_skin); head.add_child(wallet_panel)
	var wallet_row:=HBoxContainer.new(); wallet_panel.add_child(wallet_row)
	wallet_row.add_child(Style.art("coin",Vector2(38,38)))
	balance=Style.heading("",21); wallet_row.add_child(balance)
	var tabs:=HBoxContainer.new(); stack.add_child(tabs)
	for i in range(4):
		var b:=Button.new()
		b.text=["Бустери","Набори","Монети","Поля"][i]; b.custom_minimum_size.y=54
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; Style.button(b,Color.WHITE,Style.NAVY,16)
		Style.icon_button(b,["super","gift","coin","field"][i],22)
		b.pressed.connect(show_tab.bind(i)); tabs.add_child(b); tab_buttons.append(b)
	scroll=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone=12
	scroll.follow_focus=false
	stack.add_child(scroll)
	scroll_content=MarginContainer.new(); scroll_content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll_content.add_theme_constant_override("margin_top",6)
	scroll_content.add_theme_constant_override("margin_bottom",20)
	scroll_content.add_theme_constant_override("margin_right",7)
	scroll.add_child(scroll_content)
	content=VBoxContainer.new(); content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",11); scroll_content.add_child(content)
	var bar:=scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x=7
	bar.add_theme_stylebox_override("scroll",Style.panel(Color("#d4edf7"),Color("#d4edf7"),4))
	bar.add_theme_stylebox_override("grabber",Style.panel(Color("#6eb6cf"),Color("#6eb6cf"),4))
	info=Style.label(shop_note(),17)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size.y=30; stack.add_child(info)
	var initial: int=take_initial_tab()
	show_tab(initial)
	field_timer=Timer.new(); field_timer.wait_time=1.0; field_timer.timeout.connect(update_fields_label); add_child(field_timer); field_timer.start()
func show_tab(index: int,preserve_scroll: bool=false) -> void:
	var old_position: int=scroll.scroll_vertical if preserve_scroll and index==tab else 0
	scroll_revision+=1
	tab=index
	for i in range(tab_buttons.size()):
		Style.button(tab_buttons[i],Style.TEAL if i==tab else Color.WHITE,Color.WHITE if i==tab else Style.NAVY,16)
	balance.text=shop_balance_text()
	price_buttons.clear(); quantity_labels.clear(); field_offer_buttons.clear(); fields_label=null
	for c in content.get_children(): content.remove_child(c); c.queue_free()
	if tab==0:
		var descriptions=["Відкриває сіру літеру у вибраній клітинці. Не ставить її автоматично.","Додає 15 секунд до ходу.","Замінює невикористані літери.","Ставить одну правильну літеру на поле."]
		for i in range(4):
			var id: String=Wallet.IDS[i]
			var col: VBoxContainer=product_card()
			var header:=HBoxContainer.new(); header.add_theme_constant_override("separation",8); col.add_child(header)
			var art_col:=VBoxContainer.new(); art_col.add_theme_constant_override("separation",0); header.add_child(art_col)
			var icon_panel:=PanelContainer.new(); icon_panel.add_theme_stylebox_override("panel",Style.panel(Color("#d9f9f7"),Color.WHITE,18)); art_col.add_child(icon_panel)
			icon_panel.add_child(Style.art(id,Vector2(76,70)))
			var stock:=Style.label(shop_stock_text(id),17,Color.WHITE)
			var badge:=PanelContainer.new(); badge.add_theme_stylebox_override("panel",Style.panel(Style.TEAL,Color.WHITE,12)); badge.add_child(stock); art_col.add_child(badge)
			var labels:=VBoxContainer.new(); labels.size_flags_horizontal=Control.SIZE_EXPAND_FILL; labels.alignment=BoxContainer.ALIGNMENT_CENTER; header.add_child(labels)
			var name_label:=Style.heading(Wallet.NAMES[id],20); name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; labels.add_child(name_label)
			var desc:=Style.label(descriptions[i],15); desc.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; labels.add_child(desc)
			var controls:=VBoxContainer.new(); controls.custom_minimum_size.x=144; controls.alignment=BoxContainer.ALIGNMENT_CENTER; header.add_child(controls)
			var quantity_panel:=PanelContainer.new()
			var quantity_skin:=Style.panel(Color("#e5f5fc"),Color.WHITE,22)
			for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: quantity_skin.set_content_margin(side,2)
			quantity_panel.add_theme_stylebox_override("panel",quantity_skin); controls.add_child(quantity_panel)
			var row:=HBoxContainer.new(); row.add_theme_constant_override("separation",3); quantity_panel.add_child(row)
			var qty: int=int(quantities.get(id,1))
			var minus:=Button.new(); minus.text="−"; minus.custom_minimum_size=Vector2(44,44); Style.button(minus,Color("#e0eef8"),Style.NAVY,22); minus.pressed.connect(set_quantity.bind(id,1)); row.add_child(minus)
			var amount:=Style.label(str(qty),23); amount.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(amount); quantity_labels[id]=amount
			var plus:=Button.new(); plus.text="+"; plus.custom_minimum_size=Vector2(44,44); Style.button(plus,Style.TEAL,Color.WHITE,22); plus.pressed.connect(set_quantity.bind(id,5)); row.add_child(plus)
			var purchase:=Button.new(); purchase.custom_minimum_size.y=50
			Style.button(purchase,Style.ORANGE,Color.WHITE,20,18); Style.icon_button(purchase,"coin",26); purchase.pressed.connect(buy_selected.bind(id)); controls.add_child(purchase); price_buttons[id]=purchase
			purchase.disabled=not shop_can_buy()
			set_quantity(id,qty)
			add_ad_offer(col,id)

		add_pack_heading()
		add_pack_cards()
		var coins_button:=Button.new(); coins_button.text="Купити монети  ›"; coins_button.custom_minimum_size.y=64; Style.button(coins_button,Style.TEAL,Color.WHITE,24); Style.icon_button(coins_button,"coin",42); coins_button.pressed.connect(show_tab.bind(2)); content.add_child(coins_button)
	elif tab==1:
		add_pack_heading()
		add_pack_cards()
	elif tab==2:
		if not is_online_shop():
			var daily:=Button.new(); daily.text="Щоденний бонус +%d KRO"%Wallet.daily_reward(Time.get_date_string_from_system()); daily.custom_minimum_size.y=68
			Style.button(daily,Style.TEAL,Color.WHITE,22); Style.icon_button(daily,"gift",42); daily.pressed.connect(claim_daily); content.add_child(daily)
		for offer in shop_products():
			var col: VBoxContainer=product_card()
			var row:=HBoxContainer.new(); col.add_child(row)
			row.add_child(Style.art("coin",Vector2(70,70)))
			var detail:=VBoxContainer.new(); detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(detail)
			detail.add_child(Style.label("%d KRO"%int(offer.coins),27))
			detail.add_child(Style.label(shop_coin_price(offer),18))
			col.add_child(Style.label("Оплати ще вимкнено" if is_online_shop() else "Лише для майбутнього онлайн-магазину",16))
	else:
		add_field_offers()
	enable_touch_scroll(scroll_content)
	restore_scroll.call_deferred(old_position,scroll_revision)
func enable_touch_scroll(node: Node) -> void:
	if node is BaseButton:
		node.mouse_filter=Control.MOUSE_FILTER_PASS
		node.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
		node.focus_mode=Control.FOCUS_NONE
	elif node is Control:
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): enable_touch_scroll(child)
func restore_scroll(position: int,revision: int) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if revision==scroll_revision: scroll.scroll_vertical=position
func product_card(parent: Container=null,tint: Color=Color("#f8fcff")) -> VBoxContainer:
	var card:=PanelContainer.new()
	var skin:=Style.panel(tint,Color.WHITE,22)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,9)
	card.add_theme_stylebox_override("panel",skin); card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	(content if parent==null else parent).add_child(card)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",7); card.add_child(col)
	return col
func set_quantity(id: String,n: int) -> void:
	quantities[id]=n
	if quantity_labels.has(id): quantity_labels[id].text=str(n)
	if price_buttons.has(id): price_buttons[id].text="%d KRO"%Wallet.price(id,n)
func buy_selected(id: String) -> void:
	buy(id,int(quantities.get(id,1)))
func add_pack_heading() -> void:
	var header:=HBoxContainer.new(); header.alignment=BoxContainer.ALIGNMENT_CENTER; content.add_child(header)
	var left:=HSeparator.new(); left.size_flags_horizontal=Control.SIZE_EXPAND_FILL; left.modulate=Color("#8ebed6"); header.add_child(left)
	header.add_child(Style.art("gift",Vector2(34,34)))
	header.add_child(Style.heading("Вигідні набори",26))
	var right:=HSeparator.new(); right.size_flags_horizontal=Control.SIZE_EXPAND_FILL; right.modulate=Color("#8ebed6"); header.add_child(right)
func add_pack_cards() -> void:
	var names=["Стартовий","Любитель","Професіонал","Експерт"]
	var counts=[1,3,5,10]
	var tints=[Color("#cbf7f4"),Color("#fff2ba"),Color("#ffdfb4"),Color("#e9dcff")]
	var grid:=GridContainer.new(); grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8); content.add_child(grid)
	for i in range(counts.size()):
		var n: int=counts[i]
		var col: VBoxContainer=product_card(grid,tints[i])
		col.add_child(Style.art("gift"+str(i),Vector2(104,85)))
		var name_plate:=PanelContainer.new()
		name_plate.name="PackTitle"+str(i)
		name_plate.custom_minimum_size.y=42
		var name_skin:=Style.panel(tints[i].lightened(0.38),Color.WHITE,15)
		for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: name_skin.set_content_margin(side,7)
		name_skin.shadow_size=2; name_skin.shadow_offset=Vector2(0,2)
		name_plate.add_theme_stylebox_override("panel",name_skin); col.add_child(name_plate)
		var pack_name:=Style.heading(names[i],20)
		pack_name.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		name_plate.add_child(pack_name)
		var body:=PanelContainer.new()
		var body_skin:=Style.panel(Color("#f8fcff"),Color.WHITE,15)
		for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: body_skin.set_content_margin(side,6)
		body.add_theme_stylebox_override("panel",body_skin); col.add_child(body)
		var details:=VBoxContainer.new(); body.add_child(details)
		details.add_child(Style.label("По %d кожного"%n,16))
		for id in Wallet.IDS:
			var row:=HBoxContainer.new(); details.add_child(row)
			row.add_child(Style.art(id,Vector2(26,26)))
			var text_label:=Style.label(Wallet.NAMES[id],14)
			text_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
			text_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(text_label)
			row.add_child(Style.heading("×%d"%n,16))
		var purchase:=Button.new(); purchase.text="%d KRO"%Wallet.PACKS[n]; purchase.custom_minimum_size.y=49
		Style.button(purchase,Style.ORANGE,Color.WHITE,20,18); Style.icon_button(purchase,"coin",26)
		purchase.pressed.connect(buy_pack.bind(n)); details.add_child(purchase); purchase.disabled=not shop_can_buy()

func buy(id: String,n: int) -> void:
	if is_instance_valid(notice): return
	var cost: int=Wallet.price(id,n)
	if Wallet.coins<cost:
		show_shortage(cost); return
	if Wallet.buy(id,n):
		Preferences.play_effect("correct"); Preferences.pulse(40)
		show_tab(tab,true)
		show_notice("Покупка вдала!","%s × %d\nСписано: %d KRO\nЗалишок: %d KRO\nУ запасі: ×%d"%[Wallet.NAMES[id],n,cost,Wallet.coins,Wallet.stock[id]],true,false,id)
	else:
		show_notice("Покупка не збережена","Монети не списано. Спробуйте ще раз.",false)
func buy_pack(n: int) -> void:
	if is_instance_valid(notice): return
	var cost: int=Wallet.PACKS[n]
	if Wallet.coins<cost:
		show_shortage(cost); return
	if Wallet.buy_pack(n):
		Preferences.play_effect("correct"); Preferences.pulse(40)
		show_tab(tab,true)
		show_notice("Покупка вдала!","Набір: по %d кожного бустера\nСписано: %d KRO\nЗалишок: %d KRO"%[n,cost,Wallet.coins],true,false,"gift")
	else:
		show_notice("Покупка не збережена","Монети не списано. Спробуйте ще раз.",false)
func claim_daily() -> void:
	if is_instance_valid(notice): return
	var day: String=Time.get_date_string_from_system()
	var amount: int=Wallet.daily_reward(day)
	if Wallet.claim_daily(day):
		show_tab(tab,true)
		show_notice("Бонус отримано!","+%d KRO • серія %d днів"%[amount,Wallet.daily_streak],true)
	else:
		show_notice("Бонус недоступний","Ви вже отримали бонус сьогодні або виникла помилка збереження.",false)
func show_shortage(cost: int) -> void:
	show_notice("Недостатньо монет","Не вистачає %d KRO\nВаш баланс: %d KRO"%[cost-Wallet.coins,Wallet.coins],false,true)
func show_notice(headline: String,detail: String,success: bool,offer_coins: bool=false,item_icon: String="") -> void:
	if is_instance_valid(notice): return
	notice=ColorRect.new()
	notice.color=Color(0.07,0.18,0.29,0.62)
	notice.mouse_filter=Control.MOUSE_FILTER_STOP
	notice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	notice.z_index=40
	add_child(notice)
	var center:=CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notice.add_child(center)
	var card:=PanelContainer.new()
	card.custom_minimum_size.x=398
	var accent: Color=Color("#17834f") if success else Color("#c47715")
	var box_style: StyleBoxFlat=Style.panel(Color("#f8fcff"),Color.WHITE,27)
	box_style.content_margin_left=22; box_style.content_margin_right=22
	box_style.content_margin_top=20; box_style.content_margin_bottom=20
	card.add_theme_stylebox_override("panel",box_style)
	center.add_child(card)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",12); card.add_child(col)
	var emblem:=HBoxContainer.new(); emblem.alignment=BoxContainer.ALIGNMENT_CENTER; col.add_child(emblem)
	emblem.add_child(Style.art("success" if success else "coin",Vector2(92,92)))
	if not item_icon.is_empty(): emblem.add_child(Style.art(item_icon,Vector2(80,80)))
	notice_title=Style.heading(headline,29,accent); notice_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(notice_title)
	notice_detail=Style.label(detail,21)
	notice_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	var receipt:=PanelContainer.new(); var receipt_skin:=Style.panel(Color("#e8f7f8") if success else Color("#fff3d9"),Color.WHITE,17)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: receipt_skin.set_content_margin(side,12)
	receipt.add_theme_stylebox_override("panel",receipt_skin); col.add_child(receipt); receipt.add_child(notice_detail)
	notice_action=Button.new(); notice_action.text="До монет" if offer_coins else ("Продовжити покупки" if success else "Добре")
	notice_action.custom_minimum_size.y=58
	Style.button(notice_action,Style.TEAL if success else Style.GOLD,Color.WHITE if success else Style.NAVY,22)
	notice_action.pressed.connect(close_notice.bind(offer_coins)); col.add_child(notice_action)
	if offer_coins:
		var cancel:=Button.new(); cancel.text="Закрити"; cancel.custom_minimum_size.y=48
		Style.button(cancel,Color.WHITE,Style.NAVY,20)
		cancel.pressed.connect(close_notice.bind(false)); col.add_child(cancel)
	notice.modulate.a=0.0
	var fade:=create_tween()
	fade.tween_property(notice,"modulate:a",1.0,0.20)
	animate_notice.call_deferred(card)
func animate_notice(card: PanelContainer) -> void:
	await get_tree().process_frame
	if not is_instance_valid(card): return
	card.pivot_offset=card.size*0.5
	card.scale=Vector2(0.86,0.86)
	var bounce:=create_tween()
	bounce.tween_property(card,"scale",Vector2.ONE,0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
func close_notice(open_coins: bool=false) -> void:
	if not is_instance_valid(notice): return
	notice.hide()
	notice.queue_free()
	notice=null
	if open_coins: show_tab(2)
func go_home() -> void:
	get_tree().change_scene_to_file("res://Home.tscn")

func add_field_offers() -> void:
	var status:=product_card()
	status.add_child(Style.art("field",Vector2(90,90)))
	status.add_child(Style.heading("Запас полів",26))
	fields_label=Style.heading(shop_field_status(),19)
	fields_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	status.add_child(fields_label)
	var explanation:=Style.label("5 стандартних полів. Поразка −1. Відновлення +1 кожні 30 хвилин до 5. Перемога й нічия без витрат." + (" Активні матчі та кімнати резервують поля. Безліміт на 6 год: до 20 одночасних матчів або більше за наявності більшого запасу; поразки без списання." if is_online_shop() else ""),17)
	explanation.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; status.add_child(explanation)
	var future_ad:=Style.label("Добровільна реклама: до 2 додаткових полів за добу." if is_online_shop() else "Рекламні винагороди доступні лише в онлайн-магазині.",16)
	future_ad.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; status.add_child(future_ad)
	for id in ["field","unlimited_fields"]:
		var col:=product_card()
		var row:=HBoxContainer.new(); col.add_child(row)
		row.add_child(Style.art(id,Vector2(80,80)))
		var words:=VBoxContainer.new(); words.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(words)
		words.add_child(Style.heading("+1 поле" if id=="field" else "Безкінечні поля • 6 год",23))
		var desc:=Style.label("Поповнює запас. Понад 5 — додатковий запас." if id=="field" else "Активується одразу. Поразки не витрачають поля протягом 6 годин.",16)
		desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; words.add_child(desc)
		var b:=Button.new()
		b.text="%d KRO"%(Wallet.FIELD_PRICE if id=="field" else Wallet.FIELD_UNLIMITED_PRICE)
		b.custom_minimum_size.y=58; Style.button(b,Style.ORANGE,Color.WHITE,23)
		Style.icon_button(b,"coin",30); b.pressed.connect(buy_fields.bind(id)); col.add_child(b); field_offer_buttons[id]=b; b.disabled=not shop_can_buy()
		if id=="field": add_ad_offer(col,id)
func update_fields_label() -> void:
	if is_instance_valid(fields_label): fields_label.text=shop_field_status()
func buy_fields(id: String) -> void:
	if is_instance_valid(notice): return
	var cost: int=Wallet.FIELD_PRICE if id=="field" else Wallet.FIELD_UNLIMITED_PRICE
	if Wallet.coins<cost: show_shortage(cost); return
	if Wallet.buy_field_offer(id):
		show_tab(3,true)
		Preferences.play_effect("correct"); Preferences.pulse(40)
		show_notice("Покупка вдала!",("+1 поле" if id=="field" else "Безкінечні поля активовано на 6 годин")+"\n"+Wallet.field_status()+"\nЗалишок: %d KRO"%Wallet.coins,true,false,id)
	else: show_notice("Покупка не збережена","Монети не списано.",false)

# Presentation hooks: the standalone online store uses this same layout but
# never reads or writes the training wallet's account balances or inventory.
func is_online_shop() -> bool:
	return false
func take_initial_tab() -> int:
	var initial: int=Wallet.shop_initial_tab
	Wallet.shop_initial_tab=0
	return initial
func shop_note() -> String:
	return "Тренувальна економіка • без реальних платежів"
func shop_balance_text() -> String:
	return "%d KRO"%Wallet.coins
func shop_stock_text(id: String) -> String:
	return "×%d"%Wallet.stock[id]
func shop_field_status() -> String:
	return Wallet.field_status()
func shop_products() -> Array:
	return Commerce.PRODUCTS
func shop_coin_price(offer: Dictionary) -> String:
	return "~%d грн • попередня ціна"%int(offer.proposed_uah)
func add_ad_offer(_col: VBoxContainer,_id: String) -> void:
	pass
func shop_can_buy() -> bool:
	return true
