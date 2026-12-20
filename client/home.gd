extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
func _ready() -> void:
	stack=Style.layout(self,true); show_home()
func clear() -> void:
	for c in stack.get_children(): stack.remove_child(c); c.queue_free()
func action(value: String,color: Color,callback: Callable,height: int=62,enabled: bool=true,icon: String="") -> void:
	var b:=Button.new()
	b.text=value; b.custom_minimum_size.y=height
	Style.button(b,color,Color.WHITE if color==Style.TEAL or color==Style.BLUE or color==Style.ORANGE else Style.NAVY,24)
	if not icon.is_empty(): Style.icon_button(b,icon,38)
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	stack.add_child(b)
func space() -> void:
	var s:=Control.new(); s.size_flags_vertical=Control.SIZE_EXPAND_FILL; stack.add_child(s)
func version() -> void:
	stack.add_child(Style.label("v"+str(ProjectSettings.get_setting("application/config/version")),16))
func card() -> VBoxContainer:
	var panel:=PanelContainer.new()
	var skin:=Style.panel(Color("#f5fbff"),Color("#ffffff"),22)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,12)
	panel.add_theme_stylebox_override("panel",skin)
	stack.add_child(panel)
	var col:=VBoxContainer.new(); panel.add_child(col)
	return col
func tile(parent: HBoxContainer,value: String,icon: String,callback: Callable,enabled: bool=true) -> void:
	var b:=Button.new()
	b.text=value; b.custom_minimum_size.y=94
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(b,Color("#ecf8ff"),Style.NAVY,20,18)
	Style.icon_button(b,icon,42)
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	parent.add_child(b)
func show_home() -> void:
	clear()
	space()
	stack.add_child(Style.art("brand",Vector2(365,108)))
	var identity:=card()
	var header:=HBoxContainer.new(); identity.add_child(header)
	header.add_child(Style.art("avatar"+str(Profile.avatar),Vector2(94,94)))
	var details:=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; header.add_child(details)
	var nick:=Style.label(Profile.nickname,28); nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; nick.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(nick)
	var local:=Style.label("Локальний профіль",17); local.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(local)
	var balance:=HBoxContainer.new(); details.add_child(balance)
	balance.add_child(Style.art("coin",Vector2(30,30))); balance.add_child(Style.label(str(Wallet.coins)+" KRO",22))
	var pencil:=Button.new(); pencil.text="✎"; pencil.custom_minimum_size=Vector2(50,48); Style.button(pencil); pencil.pressed.connect(open_profile); header.add_child(pencil)
	space()
	action("Грати",Style.ORANGE,show_modes,88,true,"play")
	var row1:=HBoxContainer.new(); stack.add_child(row1)
	tile(row1,"Рейтинг","trophy",Callable(),false)
	tile(row1,"Друзі","friends",Callable(),false)
	var row2:=HBoxContainer.new(); stack.add_child(row2)
	tile(row2,"Статистика","stats",open_profile)
	tile(row2,"Налаштування","settings",show_settings)
	var row3:=HBoxContainer.new(); stack.add_child(row3)
	tile(row3,"Активні ігри","history",open_online)
	tile(row3,"Магазин","shop",open_shop)
	space(); version()
func mode_card(title: String,desc: String,icon: String,callback: Callable,enabled: bool=true) -> void:
	var col:=card()
	var row:=HBoxContainer.new(); col.add_child(row)
	row.add_child(Style.art(icon,Vector2(66,66)))
	var text_col:=VBoxContainer.new(); text_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(text_col)
	var b:=Button.new(); b.text=title; b.custom_minimum_size.y=46
	Style.button(b,Color.WHITE,Style.NAVY,22)
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	text_col.add_child(b)
	var l:=Style.label(desc,16); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; text_col.add_child(l)
func show_modes() -> void:
	clear(); action("←  Головне меню",Color.WHITE,show_home,50); space()
	stack.add_child(Style.label("Вибір режиму",34))
	mode_card("Гра з другом","Приватна кімната · тест сервера","friends",open_online)
	mode_card("Випадкова гра","Онлайн-підбір ще не підключено","random",Callable(),false)
	mode_card("Гра з ботом","Тренуйся та покращуй свої навички","bot",show_difficulty)
	space(); version()
var selected_level: int=1
func show_difficulty() -> void:
	clear(); action("←  Режими гри",Color.WHITE,show_modes,50); space()
	stack.add_child(Style.art("bot",Vector2(128,128)))
	stack.add_child(Style.label("Гра з ботом",36))
	var col:=card()
	col.add_child(Style.label("Рівень складності:",24))
	var row:=HBoxContainer.new(); col.add_child(row)
	for i in range(3):
		var b:=Button.new(); b.text=["Легка","Середня","Складна"][i]
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL; b.custom_minimum_size.y=62
		Style.button(b,Style.ORANGE if i==selected_level else Color("#e0edf8"),Color.WHITE if i==selected_level else Style.NAVY,19)
		b.pressed.connect(choose_level.bind(i)); row.add_child(b)
	action("Почати гру",Style.ORANGE,start_bot.bind(selected_level),82,true,"play")
	space(); version()
func choose_level(level: int) -> void:
	selected_level=level
	show_difficulty()
func show_settings() -> void:
	clear(); action("←  Головне меню",Color.WHITE,show_home,50)
	stack.add_child(Style.art("settings",Vector2(85,85)))
	stack.add_child(Style.label("Налаштування",34))
	var col:=card()
	col.add_child(Style.label("Мова  •  Українська",22))
	col.add_child(Style.label("Профіль  •  Локальний",22))
	col.add_child(Style.label("Версія  •  "+str(ProjectSettings.get_setting("application/config/version")),22))
	col.add_child(Style.label("Звук, музика та сповіщення ще не підключено",16))
	action("Профіль гравця",Color.WHITE,open_profile,58,true,"stats")
	space(); version()
func start_bot(level: int) -> void:
	var scene: PackedScene=load("res://Offline.tscn")
	var instance=scene.instantiate()
	instance.difficulty=level
	get_tree().root.add_child(instance)
	get_tree().current_scene=instance
	queue_free()
func open_online() -> void:
	get_tree().change_scene_to_file("res://Main.tscn")

func open_shop() -> void:
	get_tree().change_scene_to_file("res://Shop.tscn")

func open_profile() -> void:
	get_tree().change_scene_to_file("res://Profile.tscn")
