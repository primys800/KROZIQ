extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
var content: VBoxContainer
var balance: Label
var info: Label
var tab:=0
func _ready() -> void:
	stack=Style.layout(self)
	var head:=HBoxContainer.new(); stack.add_child(head)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back)
	back.pressed.connect(go_home); head.add_child(back)
	var title:=Style.label("МАГАЗИН",30); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; head.add_child(title)
	balance=Style.label("",23); head.add_child(balance)
	var tabs:=HBoxContainer.new(); stack.add_child(tabs)
	for i in range(3):
		var b:=Button.new()
		b.text=["Бустери","Набори","Монети"][i]; b.custom_minimum_size.y=54
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; Style.button(b,Color.WHITE,Style.NAVY,19)
		b.pressed.connect(show_tab.bind(i)); tabs.add_child(b)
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
			col.add_child(Style.label("%s   •   Є: %d"%[Wallet.NAMES[id],Wallet.stock[id]],23,colors[i].darkened(0.35)))
			var desc:=Style.label(descriptions[i],17)
			desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(desc)
			var row:=HBoxContainer.new(); col.add_child(row)
			for n in [1,5]:
				var b:=Button.new(); b.text="%d шт. · %d KRO"%[n,Wallet.price(id,n)]
				b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; b.custom_minimum_size.y=50
				Style.button(b,Style.GOLD,Style.NAVY,18); b.pressed.connect(buy.bind(id,n)); row.add_child(b)
	elif tab==1:
		for n in [1,3,5,10]:
			var b:=Button.new()
			b.text="%d кожного бустера\n%d KRO"%[n,Wallet.PACKS[n]]
			b.custom_minimum_size.y=100; Style.button(b,Style.GOLD,Style.NAVY,23)
			b.pressed.connect(buy_pack.bind(n)); content.add_child(b)
	else:
		var daily:=Button.new(); daily.text="Щоденний бонус +20 KRO"; daily.custom_minimum_size.y=68
		Style.button(daily,Style.TEAL,Color.WHITE,22); daily.pressed.connect(claim_daily); content.add_child(daily)
		for offer in [[100,39],[300,99],[650,199],[1400,399]]:
			var b:=Button.new(); b.text="%d KRO · %d грн\nПлатежі ще не підключено"%offer
			b.custom_minimum_size.y=86; Style.button(b,Color.WHITE,Style.NAVY,20); b.disabled=true; content.add_child(b)
func buy(id: String,n: int) -> void:
	info.text="Придбано %d шт."%n if Wallet.buy(id,n) else "Недостатньо монет або помилка збереження."
	show_tab(tab)
func buy_pack(n: int) -> void:
	info.text="Набір придбано" if Wallet.buy_pack(n) else "Недостатньо монет або помилка збереження."
	show_tab(tab)
func claim_daily() -> void:
	info.text="Отримано 20 KRO" if Wallet.claim_daily(Time.get_date_string_from_system()) else "Бонус уже отримано або не збережено."
	show_tab(tab)
func go_home() -> void:
	get_tree().change_scene_to_file("res://Home.tscn")
