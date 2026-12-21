extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
var root_stack: VBoxContainer
var settings_scroll: ScrollContainer
var setting_switches: Dictionary={}
var setting_status: Label
func _ready() -> void:
	root_stack=Style.layout(self,true); stack=root_stack; show_home()
func clear() -> void:
	stack=root_stack
	settings_scroll=null; setting_switches.clear(); setting_status=null
	for c in stack.get_children(): stack.remove_child(c); c.queue_free()
func action(value: String,color: Color,callback: Callable,height: int=62,enabled: bool=true,icon: String="") -> void:
	var b: Button
	if color==Style.ORANGE and height>=76 and not icon.is_empty():
		b=Style.primary_button(value,icon,height)
	else:
		b=Button.new()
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
	b.text=value; b.custom_minimum_size.y=112
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(b,Color("#ecf8ff"),Style.NAVY,20,18)
	Style.icon_button(b,icon,52)
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	parent.add_child(b)
func show_home() -> void:
	clear()
	space()
	stack.add_child(Style.brand(Vector2(420,145)))
	var identity:=card()
	var header:=HBoxContainer.new(); identity.add_child(header)
	header.add_child(Style.art("avatar"+str(Profile.avatar),Vector2(120,120)))
	var details:=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; details.alignment=BoxContainer.ALIGNMENT_CENTER; header.add_child(details)
	var nick:=Style.heading(Profile.nickname,28); nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; nick.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(nick)
	var local:=Style.label("Локальний профіль",17); local.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(local)
	var balance_panel:=PanelContainer.new(); balance_panel.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var balance_skin:=Style.panel(Color("#fff2be"),Color("#ffe5a0"),14)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: balance_skin.set_content_margin(side,5)
	balance_panel.add_theme_stylebox_override("panel",balance_skin); details.add_child(balance_panel)
	var balance:=HBoxContainer.new(); balance_panel.add_child(balance)
	balance.add_child(Style.art("coin",Vector2(27,27))); balance.add_child(Style.heading(str(Wallet.coins)+" KRO",22))
	var pencil:=Button.new(); pencil.text="✎"; pencil.custom_minimum_size=Vector2(50,48); pencil.size_flags_vertical=Control.SIZE_SHRINK_BEGIN; Style.button(pencil); pencil.pressed.connect(open_profile); header.add_child(pencil)
	space()
	action("Грати",Style.ORANGE,show_modes,108,true,"play")
	var row1:=HBoxContainer.new(); stack.add_child(row1)
	tile(row1,"Рейтинг","trophy",show_rank)
	tile(row1,"Друзі","friends",show_friends)
	var row2:=HBoxContainer.new(); stack.add_child(row2)
	tile(row2,"Статистика","stats",open_profile)
	tile(row2,"Налаштування","settings",show_settings)
	var row3:=HBoxContainer.new(); stack.add_child(row3)
	tile(row3,"Активні ігри","history",show_active)
	tile(row3,"Магазин","shop",open_shop)
	space(); version()
func mode_card(title: String,desc: String,icon: String,callback: Callable,enabled: bool=true) -> void:
	var b:=Button.new()
	b.custom_minimum_size.y=116
	Style.button(b,Color("#eff9ff"),Style.NAVY,22,22)
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	stack.add_child(b)
	var margin:=MarginContainer.new(); b.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,12)
	var row:=HBoxContainer.new(); row.add_theme_constant_override("separation",12); margin.add_child(row)
	row.add_child(Style.art(icon,Vector2(80,80)))
	var text_col:=VBoxContainer.new(); text_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; text_col.alignment=BoxContainer.ALIGNMENT_CENTER; row.add_child(text_col)
	var heading:=Style.heading(title,24); heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; text_col.add_child(heading)
	var l:=Style.label(desc,17); l.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; text_col.add_child(l)
	row.add_child(Style.label("›",38))
	ignore_child_input(margin)
func ignore_child_input(node: Node) -> void:
	if node is Control: node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): ignore_child_input(child)
var selected_level: int=1
func show_modes() -> void:
	clear()
	action("←  Головне меню",Color.WHITE,show_home,50)
	var gap:=Control.new(); gap.custom_minimum_size.y=22; stack.add_child(gap)
	stack.add_child(Style.heading("Вибір режиму",34))
	mode_card("Гра з другом","Запроси друга за кодом кімнати","friends_duel",open_online)
	mode_card("Випадкова гра","Знайди суперника серед гравців онлайн","random",show_search)
	var panel:=PanelContainer.new()
	var skin:=Style.panel(Color("#fff8e7"),Color("#f8bd38"),22)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,12)
	panel.add_theme_stylebox_override("panel",skin); stack.add_child(panel)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",8); panel.add_child(col)
	var header:=HBoxContainer.new(); col.add_child(header)
	header.add_child(Style.art("bot",Vector2(85,85)))
	var words:=VBoxContainer.new(); words.size_flags_horizontal=Control.SIZE_EXPAND_FILL; words.alignment=BoxContainer.ALIGNMENT_CENTER; header.add_child(words)
	var title:=Style.heading("Гра з ботом",25); title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; words.add_child(title)
	var detail:=Style.label("Тренуйся та покращуй свої навички",17); detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; words.add_child(detail)
	var inner:=PanelContainer.new(); var inner_skin:=Style.panel(Color("#f8fcff"),Color.WHITE,16)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: inner_skin.set_content_margin(side,8)
	inner.add_theme_stylebox_override("panel",inner_skin); col.add_child(inner)
	var level_col:=VBoxContainer.new(); inner.add_child(level_col)
	level_col.add_child(Style.heading("Рівень складності:",20))
	var row:=HBoxContainer.new(); level_col.add_child(row)
	for i in range(3):
		var button:=Button.new(); button.text=["Легка","Середня","Складна"][i]
		button.size_flags_horizontal=Control.SIZE_EXPAND_FILL; button.custom_minimum_size.y=51
		Style.button(button,Style.ORANGE if i==selected_level else Color("#e0edf8"),Color.WHITE if i==selected_level else Style.NAVY,18,20)
		button.pressed.connect(choose_level.bind(i)); row.add_child(button)
	action("Почати гру",Style.ORANGE,start_bot.bind(selected_level),94,true,"play")
	space(); version()
func show_difficulty() -> void:
	show_modes()
func choose_level(level: int) -> void:
	selected_level=level
	show_modes()
func show_settings() -> void:
	section("Налаштування")
	settings_scroll=ScrollContainer.new(); Style.setup_scroll(settings_scroll); stack.add_child(settings_scroll)
	var inset:=MarginContainer.new(); inset.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	inset.add_theme_constant_override("margin_top",6); inset.add_theme_constant_override("margin_right",8); inset.add_theme_constant_override("margin_bottom",22)
	settings_scroll.add_child(inset)
	var body:=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",10); inset.add_child(body); stack=body
	stack.add_child(Style.art("settings",Vector2(80,76)))
	var col:=card()
	for setting in [["Звукові ефекти","sound"],["Музика","music"],["Вібровідгук","vibration"],["Сповіщення в грі","bell"]]:
		var row:=HBoxContainer.new(); row.custom_minimum_size.y=53; col.add_child(row)
		row.add_child(Style.art(setting[1],Vector2(42,42)))
		var title:=Style.heading(setting[0],21); title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(title)
		var id: String={"sound":"sound","music":"music","vibration":"vibration","bell":"notifications"}[setting[1]]
		var toggle:=Style.settings_switch(Preferences.enabled(id))
		toggle.tooltip_text=setting[0]; row.add_child(toggle)
		setting_switches[id]=toggle
		toggle.toggled.connect(change_preference.bind(id,toggle))
		var line:=HSeparator.new(); line.modulate=Color("#b5d6e8"); col.add_child(line)
	setting_status=Style.label("Сповіщення в грі працюють локально. Push-сповіщення — після підключення онлайну.",16); setting_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(setting_status)
	var language:=card()
	var lang:=HBoxContainer.new(); language.add_child(lang)
	lang.add_child(Style.art("globe",Vector2(44,44)))
	var lang_title:=Style.heading("Мова",22); lang_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; lang_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; lang.add_child(lang_title)
	lang.add_child(Style.label("Українська",21))
	action("Обліковий запис  ›",Color.WHITE,show_auth,68,true,"friends")
	action("Профіль гравця  ›",Color.WHITE,open_profile,68,true,"stats")
	action("Правила гри  ›",Color.WHITE,show_rules,68,true,"history")
	var version_card:=card()
	var version_row:=HBoxContainer.new(); version_card.add_child(version_row)
	version_row.add_child(Style.art("info",Vector2(42,42)))
	var label:=Style.heading("Версія застосунку",20); label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; version_row.add_child(label)
	version_row.add_child(Style.label("v"+str(ProjectSettings.get_setting("application/config/version")),18))
	Style.touch_scroll_content(inset)
	stack=root_stack
func change_preference(value: bool,id: String,toggle: CheckButton) -> void:
	if not Preferences.set_enabled(id,value):
		toggle.set_pressed_no_signal(Preferences.enabled(id))
		if is_instance_valid(setting_status): setting_status.text="Не вдалося зберегти налаштування."
		return
	if id=="sound" and value: Preferences.play_effect("tap")
	if id=="vibration" and value: Preferences.pulse()
	if is_instance_valid(setting_status): setting_status.text="Налаштування збережено. Push-сповіщення — після підключення онлайну."
func show_rules() -> void:
	clear()
	action("←  Налаштування",Color.WHITE,show_settings,50)
	stack.add_child(Style.label("Правила гри",34))
	var col:=card()
	col.add_child(Style.art("bonus_star",Vector2(86,86)))
	note(col,"Правильна літера — 1 бал. У бонусній клітинці ×2 — 2 бали лише за цю літеру.")
	note(col,"За завершене слово додатково нараховується стільки балів, скільки в ньому літер.")
	note(col,"За хід можна використати один бустер будь-якого виду.")
	note(col,"Підтверджені літери залишаються на полі. Перемагає гравець із більшим рахунком.")
	action("Зрозуміло",Style.ORANGE,show_settings,64)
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

func section(title: String,icon: String="") -> void:
	clear()
	var top:=HBoxContainer.new(); stack.add_child(top)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(58,54); Style.button(back,Color.WHITE,Style.NAVY,28,24); back.pressed.connect(show_home); top.add_child(back)
	var heading:=Style.heading(title,34); heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL; top.add_child(heading)
	var right:=Control.new(); right.custom_minimum_size.x=58; top.add_child(right)
	if not icon.is_empty():
		var emblem:=Style.art(icon,Vector2(80,76)); stack.add_child(emblem)
func note(parent: VBoxContainer,value: String) -> void:
	var l:=Style.label(value,20)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
func tabs(names: Array,active: int,callback: Callable) -> void:
	var row:=HBoxContainer.new(); stack.add_child(row)
	for i in range(names.size()):
		var b:=Button.new(); b.text=names[i]; b.custom_minimum_size.y=48
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		Style.button(b,Style.TEAL if i==active else Color.WHITE,Color.WHITE if i==active else Style.NAVY,16)
		b.pressed.connect(callback.bind(i)); row.add_child(b)
func show_rank(index: int=0) -> void:
	section("Рейтинг","trophy")
	tabs(["Загальний","Тиждень","Місяць","Друзі"],index,show_rank)
	space()
	var col:=card()
	col.add_child(Style.heading("Рейтинг ще недоступний",26))
	note(col,"Потрібно підключити онлайн-сервер. Тренувальні матчі з ботом не впливають на рейтинг.")
	action("Моя статистика",Style.ORANGE,open_profile,62,true,"stats")
	space(); version()
func show_friends(index: int=0) -> void:
	section("Друзі")
	tabs(["Друзі","Запрошення"],index,show_friends)
	space()
	var col:=card()
	col.add_child(Style.art("friends",Vector2(120,120)))
	col.add_child(Style.label("Список друзів" if index==0 else "Запрошення",26))
	note(col,"Цей розділ стане доступним після підключення онлайн-акаунтів. Поки можна протестувати приватну кімнату за кодом.")
	action("Приватна кімната",Style.ORANGE,open_online,64,true,"friends")
	space(); version()
func show_search() -> void:
	clear()
	action("←  Режими гри",Color.WHITE,show_modes,50)
	stack.add_child(Style.label("Пошук суперника",34))
	space()
	stack.add_child(Style.art("radar",Vector2(240,240)))
	var col:=card()
	col.add_child(Style.label("Підбір суперника недоступний",24))
	note(col,"Для автоматичного пошуку потрібен підключений сервер. Пошук не запущено.")
	action("До режимів гри",Style.ORANGE,show_modes,64)
	space(); version()
func show_auth() -> void:
	section("Увійти в гру")
	space()
	stack.add_child(Style.art("logo",Vector2(220,150)))
	stack.add_child(Style.brand(Vector2(340,100)))
	var col:=card()
	note(col,"Збереження прогресу між пристроями потребує онлайн-акаунта.")
	action("Продовжити з Google",Color.WHITE,Callable(),66,false,"google")
	action("Продовжити з Facebook",Style.BLUE,Callable(),66,false,"facebook")
	action("Увійти за e-mail",Color.WHITE,Callable(),66,false,"mail")
	note(stack,"Авторизація провайдерів ще не підключена")
	action("Грати як гість",Style.ORANGE,show_home,72,true,"play")
	space(); version()
func show_active(index: int=0) -> void:
	section("Активні ігри")
	tabs(["Мої ходи","Очікування","Завершені"],index,show_active)
	var col:=card()
	if index==2:
		col.add_child(Style.art("history",Vector2(100,100)))
		note(col,"Завершених тренувальних матчів: %d"%Profile.totals.games)
		action("Історія матчів",Style.ORANGE,open_profile,62,true,"history")
	else:
		col.add_child(Style.art("friends",Vector2(100,100)))
		note(col,"Список онлайн-матчів ще не підключено. Збережену приватну кімнату можна відкрити в тестовому режимі.")
		action("Відкрити приватну кімнату",Style.ORANGE,open_online,68,true,"friends")
	space(); version()
