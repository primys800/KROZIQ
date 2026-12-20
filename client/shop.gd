extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
var content: VBoxContainer
var balance: Label
var info: Label
var tab:=0
var tab_buttons: Array[Button]=[]
var notice: ColorRect
var notice_title: Label
var notice_detail: Label
var notice_action: Button
func _ready() -> void:
	stack=Style.layout(self)
	var head:=HBoxContainer.new(); stack.add_child(head)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back)
	back.pressed.connect(go_home); head.add_child(back)
	var title:=Style.label("МАГАЗИН",30); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; head.add_child(title)
	head.add_child(Style.art("coin",Vector2(42,42)))
	balance=Style.label("",23); head.add_child(balance)
	var tabs:=HBoxContainer.new(); stack.add_child(tabs)
	for i in range(3):
		var b:=Button.new()
		b.text=["Бустери","Набори","Монети"][i]; b.custom_minimum_size.y=54
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; Style.button(b,Color.WHITE,Style.NAVY,19)
		Style.icon_button(b,["super","gift","coin"][i],28)
		b.pressed.connect(show_tab.bind(i)); tabs.add_child(b); tab_buttons.append(b)
	var scroll:=ScrollContainer.new()
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroll)
	content=VBoxContainer.new(); content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12); scroll.add_child(content)
	info=Style.label("Тренувальна економіка • без реальних платежів",17)
	info.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; info.custom_minimum_size.y=48; stack.add_child(info)
	show_tab(0)
func show_tab(index: int) -> void:
	tab=index
	for i in range(tab_buttons.size()):
		Style.button(tab_buttons[i],Style.TEAL if i==tab else Color.WHITE,Color.WHITE if i==tab else Style.NAVY,18)
	balance.text="%d KRO"%Wallet.coins
	for c in content.get_children(): content.remove_child(c); c.queue_free()
	if tab==0:
		var descriptions=["Показує клітинку для вибраної літери.","Додає 15 секунд до ходу.","Замінює невикористані літери.","Ставить одну правильну літеру на поле."]
		var colors=[Color("#a17add"),Color("#68bb70"),Style.BLUE,Style.GOLD]
		for i in range(4):
			var id: String=Wallet.IDS[i]
			var card:=PanelContainer.new()
			card.add_theme_stylebox_override("panel",Style.panel(Color.WHITE,Color("#c1ddec")))
			content.add_child(card)
			var col:=VBoxContainer.new(); card.add_child(col)
			var header:=HBoxContainer.new(); col.add_child(header)
			header.add_child(Style.art(id,Vector2(70,70)))
			var labels:=VBoxContainer.new(); labels.size_flags_horizontal=Control.SIZE_EXPAND_FILL; header.add_child(labels)
			labels.add_child(Style.label(Wallet.NAMES[id],23,Style.NAVY))
			labels.add_child(Style.label("У запасі: ×%d"%Wallet.stock[id],18,colors[i].darkened(0.35)))
			var desc:=Style.label(descriptions[i],17)
			desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(desc)
			var row:=HBoxContainer.new(); col.add_child(row)
			for n in [1,5]:
				var b:=Button.new(); b.text="%d шт. · %d KRO"%[n,Wallet.price(id,n)]
				b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; b.custom_minimum_size.y=50
				Style.button(b,Style.GOLD,Style.NAVY,18); Style.icon_button(b,"coin",26); b.pressed.connect(buy.bind(id,n)); row.add_child(b)
	elif tab==1:
		for n in [1,3,5,10]:
			var b:=Button.new()
			b.text="%s · %d кожного\n%d KRO"%[["Стартовий","Любитель","Професіонал","Експерт"][[1,3,5,10].find(n)],n,Wallet.PACKS[n]]
			b.custom_minimum_size.y=100; Style.button(b,Style.GOLD,Style.NAVY,23)
			Style.icon_button(b,"gift",64)
			b.pressed.connect(buy_pack.bind(n)); content.add_child(b)
	else:
		var daily:=Button.new(); daily.text="Щоденний бонус +20 KRO"; daily.custom_minimum_size.y=68
		Style.button(daily,Style.TEAL,Color.WHITE,22); daily.pressed.connect(claim_daily); content.add_child(daily)
		for offer in [[100,39],[300,99],[650,199],[1400,399]]:
			var b:=Button.new(); b.text="%d KRO · %d грн\nПлатежі ще не підключено"%offer
			b.custom_minimum_size.y=86; Style.button(b,Color.WHITE,Style.NAVY,20); b.disabled=true; content.add_child(b)
func buy(id: String,n: int) -> void:
	if is_instance_valid(notice): return
	var cost: int=Wallet.price(id,n)
	if Wallet.coins<cost:
		show_shortage(cost); return
	if Wallet.buy(id,n):
		show_tab(tab)
		show_notice("Покупка успішна!","%s × %d\nВитрачено %d KRO"%[Wallet.NAMES[id],n,cost],true)
	else:
		show_notice("Покупка не збережена","Монети не списано. Спробуйте ще раз.",false)
func buy_pack(n: int) -> void:
	if is_instance_valid(notice): return
	var cost: int=Wallet.PACKS[n]
	if Wallet.coins<cost:
		show_shortage(cost); return
	if Wallet.buy_pack(n):
		show_tab(tab)
		show_notice("Набір придбано!","По %d кожного бустера\nВитрачено %d KRO"%[n,cost],true)
	else:
		show_notice("Покупка не збережена","Монети не списано. Спробуйте ще раз.",false)
func claim_daily() -> void:
	if is_instance_valid(notice): return
	if Wallet.claim_daily(Time.get_date_string_from_system()):
		show_tab(tab)
		show_notice("Бонус отримано!","+20 KRO на вашому балансі",true)
	else:
		show_notice("Бонус недоступний","Ви вже отримали бонус сьогодні або виникла помилка збереження.",false)
func show_shortage(cost: int) -> void:
	show_notice("Недостатньо монет","Не вистачає %d KRO\nВаш баланс: %d KRO"%[cost-Wallet.coins,Wallet.coins],false,true)
func show_notice(headline: String,detail: String,success: bool,offer_coins: bool=false) -> void:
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
	var box_style: StyleBoxFlat=Style.panel(Color.WHITE,accent,24)
	box_style.content_margin_left=22; box_style.content_margin_right=22
	box_style.content_margin_top=20; box_style.content_margin_bottom=20
	card.add_theme_stylebox_override("panel",box_style)
	center.add_child(card)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",12); card.add_child(col)
	col.add_child(Style.label("✓" if success else "!",52,accent))
	notice_title=Style.label(headline,26,accent); notice_title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(notice_title)
	notice_detail=Style.label(detail,21)
	notice_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(notice_detail)
	notice_action=Button.new(); notice_action.text="До монет" if offer_coins else "Добре"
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
