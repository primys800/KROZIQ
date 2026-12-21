extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
var content: VBoxContainer
var scroll: ScrollContainer
var scroll_content: MarginContainer
var input: LineEdit
var avatar_select: OptionButton
var message: Label
var tab:=0
var tab_buttons: Array[Button]=[]
func _ready() -> void:
	stack=Style.layout(self,true)
	var head:=HBoxContainer.new(); stack.add_child(head)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back)
	back.pressed.connect(go_home); head.add_child(back)
	var title:=Style.heading("Профіль",34); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; head.add_child(title)
	var tabs:=HBoxContainer.new(); stack.add_child(tabs)
	for i in range(2):
		var b:=Button.new(); b.text=["Статистика","Історія"][i]; b.custom_minimum_size.y=58
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; Style.button(b,Style.BLUE,Color.WHITE,22)
		b.pressed.connect(show_tab.bind(i)); tabs.add_child(b); tab_buttons.append(b)
	scroll=ScrollContainer.new(); Style.setup_scroll(scroll); stack.add_child(scroll)
	scroll_content=MarginContainer.new(); scroll_content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll_content.add_theme_constant_override("margin_top",6); scroll_content.add_theme_constant_override("margin_right",8); scroll_content.add_theme_constant_override("margin_bottom",22)
	scroll.add_child(scroll_content)
	content=VBoxContainer.new(); content.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation",12); scroll_content.add_child(content)
	stack.add_child(Style.label("Локальна статистика • без рейтингу",17))
	show_tab(0)
func card() -> VBoxContainer:
	var p:=PanelContainer.new(); p.add_theme_stylebox_override("panel",Style.panel(Color("#f8fcff"),Color.WHITE,22))
	content.add_child(p)
	var margin:=MarginContainer.new()
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,12)
	p.add_child(margin)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",8); margin.add_child(col)
	return col
func stat(col: VBoxContainer,label_text: String,value: String) -> void:
	var r:=HBoxContainer.new(); col.add_child(r)
	var icons: Dictionary={"Зіграно":"history","Перемоги":"trophy","Поразки":"history","Нічиї":"friends","Частка перемог":"stats","Найкращий рахунок":"score_star","Серія перемог":"trophy","Правильні літери":"logo","Помилки":"info","Точність":"hint","Завершені слова":"stats","Клітинки ×2":"bonus_star","Використано бустерів":"super","Час у грі":"time"}
	r.add_child(Style.art(str(icons.get(label_text,"stats")),Vector2(25,25)))
	var title:=Style.label(label_text,19); title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; r.add_child(title)
	r.add_child(Style.heading(value,21,Style.NAVY))
	var line:=HSeparator.new(); line.modulate=Color("#b9ddeb"); col.add_child(line)
func show_tab(index: int) -> void:
	tab=index
	scroll.set_deferred("scroll_vertical",0)
	for i in range(tab_buttons.size()):
		Style.button(tab_buttons[i],Style.BLUE if i==tab else Color.WHITE,Color.WHITE if i==tab else Style.NAVY,22)
	for c in content.get_children(): content.remove_child(c); c.queue_free()
	if tab==0:
		var identity:=card()
		var header:=HBoxContainer.new(); identity.add_child(header)
		header.add_child(Style.art("avatar"+str(Profile.avatar),Vector2(96,96)))
		var name_col:=VBoxContainer.new(); name_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; header.add_child(name_col)
		var nick:=Style.heading(Profile.nickname,27); nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; name_col.add_child(nick)
		name_col.add_child(Style.label("Рівень %d • %d XP"%[Profile.level(),Profile.xp()],17))
		name_col.add_child(Style.progress_bar(Profile.xp()%200,200))
		name_col.add_child(Style.label("%d KRO"%Wallet.coins,22))
		identity.add_child(Style.label("Ім’я гравця",19))
		input=LineEdit.new(); input.text=Profile.nickname; input.max_length=24; input.custom_minimum_size.y=48
		Style.input_field(input); identity.add_child(input)
		avatar_select=OptionButton.new(); avatar_select.custom_minimum_size.y=56
		Style.button(avatar_select,Color("#eaf7ff"),Style.NAVY,20,18)
		for i in range(Profile.AVATARS.size()):
			var picture: Image=Style.texture("avatar"+str(i)).get_image()
			picture.resize(42,42,Image.INTERPOLATE_LANCZOS)
			avatar_select.add_icon_item(ImageTexture.create_from_image(picture),("Аватар %d"%(i+1) if i<4 else Profile.AVATARS[i])+(" • закрито" if not Profile.avatar_unlocked(i) else ""))
			avatar_select.set_item_disabled(i,not Profile.avatar_unlocked(i))
		var menu:=avatar_select.get_popup()
		menu.add_theme_stylebox_override("panel",Style.panel(Color("#f5fbff"),Color.WHITE,15))
		menu.add_theme_color_override("font_color",Style.NAVY)
		menu.add_theme_color_override("font_hover_color",Style.NAVY)
		menu.add_theme_font_size_override("font_size",20)
		avatar_select.select(Profile.avatar); identity.add_child(avatar_select)
		var save:=Button.new(); save.text="Зберегти профіль"; save.custom_minimum_size.y=50
		Style.button(save,Style.TEAL,Color.WHITE,20); save.pressed.connect(save_identity); identity.add_child(save)
		message=Style.label("",16); identity.add_child(message)
		var totals: Dictionary=Profile.totals
		var metrics:=HBoxContainer.new(); content.add_child(metrics)
		metric(metrics,"trophy",str(totals.wins),"Перемоги")
		metric(metrics,"stats",str(totals.best),"Рекорд")
		metric(metrics,"history",str(totals.games),"Матчі")
		var summary:=card()
		summary.add_child(Style.heading("Матчі з ботом",25))
		stat(summary,"Зіграно",str(totals.games))
		stat(summary,"Перемоги",str(totals.wins))
		stat(summary,"Поразки",str(totals.losses))
		stat(summary,"Нічиї",str(totals.draws))
		stat(summary,"Частка перемог","%.1f%%"%(100.0*totals.wins/maxi(1,totals.games)))
		stat(summary,"Найкращий рахунок",str(totals.best))
		stat(summary,"Серія перемог","%d / %d"%[totals.streak,totals.best_streak])
		var details:=card()
		details.add_child(Style.heading("Ігрові показники",24))
		stat(details,"Правильні літери",str(totals.correct))
		stat(details,"Помилки",str(totals.wrong))
		stat(details,"Точність","%.1f%%"%(100.0*totals.correct/maxi(1,totals.correct+totals.wrong)))
		stat(details,"Завершені слова",str(totals.words))
		stat(details,"Клітинки ×2",str(totals.doubles))
		stat(details,"Використано бустерів",str(totals.boosters))
		stat(details,"Час у грі","%d хв %02d с"%[int(totals.seconds)/60,int(totals.seconds)%60])
		for i in range(3): stat(details,Profile.LEVELS[i],str(totals.by_level[i]))
	else:
		if Profile.history.is_empty():
			card().add_child(Style.label("Ще немає завершених матчів",22))
		for row in Profile.history:
			var c:=card()
			var won: bool=int(row.score)>int(row.rival)
			var lost: bool=int(row.score)<int(row.rival)
			c.add_child(Style.label("Перемога" if won else ("Поразка" if lost else "Нічия"),25,Style.TEAL if won else Style.NAVY))
			c.add_child(Style.label("%d : %d"%[row.score,row.rival],32))
			c.add_child(Style.label("%s • %s"%[row.date,Profile.LEVELS[int(row.level)]],17))
			stat(c,"Слова / літери","%d / %d"%[row.words,row.correct])
	Style.touch_scroll_content(scroll_content)
func metric(row: HBoxContainer,icon: String,value: String,caption: String) -> void:
	var p:=PanelContainer.new()
	p.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var skin:=Style.panel(Color("#f5fbff"),Color.WHITE,18)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,6)
	p.add_theme_stylebox_override("panel",skin); row.add_child(p)
	var col:=VBoxContainer.new(); p.add_child(col)
	col.add_child(Style.art(icon,Vector2(42,42)))
	col.add_child(Style.heading(value,27))
	col.add_child(Style.label(caption,16))
func save_identity() -> void:
	if Profile.set_identity(input.text,avatar_select.selected):
		show_tab(0); message.text="Профіль збережено"
	else: message.text="Аватар ще закрито або не вдалося зберегти"
func go_home() -> void:
	get_tree().change_scene_to_file("res://Home.tscn")
