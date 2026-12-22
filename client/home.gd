extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
var root_stack: VBoxContainer
var settings_scroll: ScrollContainer
var setting_switches: Dictionary={}
var setting_status: Label
var reward_tab: int=0
var reward_message: String=""
var tutorial_step: int=0
var field_label: Label
var empty_fields_label: Label
var field_timer: Timer
var fields_overlay: Control
var bell_button: Button
var inbox_timer: Timer
var inbox_busy: bool=false
var home_name: Label
var home_auth: Label
var home_balance: Label
var home_level: Label
var home_photo: TextureRect
var active_generation: int=0
func _ready() -> void:
	root_stack=Style.layout(self,true); stack=root_stack; show_home()
	if Network.training_rewards_requested:
		Network.training_rewards_requested=false; show_rewards(0)
	first_run.call_deferred()
	Network.push_status_changed.connect(refresh_push_status)
	field_timer=Timer.new(); field_timer.wait_time=1.0; field_timer.timeout.connect(refresh_field_label); add_child(field_timer); field_timer.start()
	inbox_timer=Timer.new(); inbox_timer.wait_time=20; inbox_timer.timeout.connect(refresh_home_inbox); add_child(inbox_timer); inbox_timer.start()
	if Network.has_saved_session(): refresh_home_inbox.call_deferred()
func clear() -> void:
	active_generation+=1
	stack=root_stack
	settings_scroll=null; setting_switches.clear(); setting_status=null; field_label=null; bell_button=null
	home_name=null; home_auth=null; home_balance=null; home_level=null; home_photo=null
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
	b.tooltip_text=value; b.custom_minimum_size.y=102
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(b,Color("#ecf8ff"),Style.NAVY,20,18)
	var center:=CenterContainer.new(); b.add_child(center); center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var col:=VBoxContainer.new(); col.alignment=BoxContainer.ALIGNMENT_CENTER; col.add_theme_constant_override("separation",4); center.add_child(col)
	col.add_child(Style.art(icon,Vector2(48,48)))
	col.add_child(Style.heading(value,20))
	ignore_child_input(center)
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	parent.add_child(b)
func show_home() -> void:
	clear()
	space()
	stack.add_child(Style.brand(Vector2(420,125)))
	var identity:=card()
	var header:=HBoxContainer.new(); identity.add_child(header)
	header.add_theme_constant_override("separation",10)
	home_photo=Style.art("avatar0",Vector2(104,104)); home_photo.size_flags_vertical=Control.SIZE_SHRINK_CENTER; header.add_child(home_photo)
	var details:=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; details.alignment=BoxContainer.ALIGNMENT_CENTER; header.add_child(details)
	home_name=Style.heading("Увійти до акаунта",25); home_name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; home_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(home_name)
	home_auth=Style.label("",15,Color("#16776b")); home_auth.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; home_auth.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; details.add_child(home_auth)
	home_level=Style.label("",17); home_level.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(home_level)
	var balance_panel:=PanelContainer.new(); balance_panel.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var balance_skin:=Style.panel(Color("#fff2be"),Color("#ffe5a0"),14)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: balance_skin.set_content_margin(side,5)
	balance_panel.add_theme_stylebox_override("panel",balance_skin); details.add_child(balance_panel)
	var balance:=HBoxContainer.new(); balance_panel.add_child(balance)
	balance.add_child(Style.art("coin",Vector2(27,27))); home_balance=Style.heading("— KRO",22); balance.add_child(home_balance)
	var profile_actions:=VBoxContainer.new(); profile_actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER; header.add_child(profile_actions)
	var pencil:=Button.new(); pencil.text="✎"; pencil.custom_minimum_size=Vector2(50,50); Style.button(pencil,Color.WHITE,Style.NAVY,26); pencil.alignment=HORIZONTAL_ALIGNMENT_CENTER; pencil.pressed.connect(open_profile); profile_actions.add_child(pencil)
	bell_button=Button.new(); bell_button.custom_minimum_size=Vector2(50,50); Style.button(bell_button,Color.WHITE,Style.NAVY,15); Style.icon_button(bell_button,"bell",24); bell_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	bell_button.pressed.connect(open_hub.bind(4)); profile_actions.add_child(bell_button)
	update_home_bell()
	add_field_status()
	apply_online_profile()
	if Network.has_saved_session(): refresh_home_inbox.call_deferred()
	space()
	action("Грати",Style.ORANGE,show_modes,94,true,"play")
	var row1:=HBoxContainer.new(); stack.add_child(row1)
	tile(row1,"Рейтинг","trophy",open_ranking.bind(0))
	tile(row1,"Друзі","friends",open_hub.bind(1))
	var row2:=HBoxContainer.new(); stack.add_child(row2)
	tile(row2,"Статистика","stats",open_profile)
	tile(row2,"Налаштування","settings",show_settings)
	var row3:=HBoxContainer.new(); stack.add_child(row3)
	tile(row3,"Активні ігри","history",show_active)
	tile(row3,"Магазин","shop",open_shop)
	action("Завдання та нагороди",Style.TEAL,open_online_rewards,58,true,"gift")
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
	add_field_status()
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
	var detail:=Style.label("Тренування • окремий локальний прогрес",17); detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; words.add_child(detail)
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
	for setting in [["Звукові ефекти","sound"],["Музика","music"],["Вібровідгук","vibration"],["Сповіщення","bell"]]:
		var row:=HBoxContainer.new(); row.custom_minimum_size.y=53; col.add_child(row)
		row.add_child(Style.art(setting[1],Vector2(42,42)))
		var title:=Style.heading(setting[0],21); title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(title)
		var id: String={"sound":"sound","music":"music","vibration":"vibration","bell":"notifications"}[setting[1]]
		var toggle:=Style.settings_switch(Preferences.enabled(id))
		toggle.tooltip_text=setting[0]; row.add_child(toggle)
		setting_switches[id]=toggle
		toggle.toggled.connect(change_preference.bind(id,toggle))
		var line:=HSeparator.new(); line.modulate=Color("#b5d6e8"); col.add_child(line)
	setting_status=Style.label(Network.push_status_text(),16); setting_status.name="PushStatus"; setting_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(setting_status)
	var check_push:=Button.new(); check_push.text="Перевірити підключення"; check_push.custom_minimum_size.y=48
	Style.button(check_push,Style.TEAL,Color.WHITE,18); col.add_child(check_push)
	check_push.pressed.connect(check_push_connection)
	Network.sync_push.call_deferred()
	var language:=card()
	var lang:=HBoxContainer.new(); language.add_child(lang)
	lang.add_child(Style.art("globe",Vector2(44,44)))
	var lang_title:=Style.heading("Мова",22); lang_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; lang_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; lang.add_child(lang_title)
	lang.add_child(Style.label("Українська",21))
	action("Мій онлайн-акаунт  ›",Color.WHITE,open_profile,68,true,"friends")
	action("Правила гри  ›",Color.WHITE,show_rules,68,true,"history")
	action("Навчання  ›",Color.WHITE,begin_tutorial,68,true,"info")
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
	refresh_push_status()

func refresh_push_status() -> void:
	if is_instance_valid(setting_status): setting_status.text=Network.push_status_text()

func check_push_connection() -> void:
	if not Preferences.enabled("notifications"):
		refresh_push_status(); return
	await Network.sync_push()
	refresh_push_status()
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
	if not Wallet.can_start_field(): show_empty_fields(); return
	var scene: PackedScene=load("res://Offline.tscn")
	var instance=scene.instantiate()
	instance.difficulty=level
	get_tree().root.add_child(instance)
	get_tree().current_scene=instance
	queue_free()
func open_online() -> void:
	get_tree().change_scene_to_file("res://Main.tscn")

func open_shop(index: int=0) -> void:
	Network.online_shop_tab=index
	Network.online_shop_return="res://Home.tscn"
	get_tree().change_scene_to_file("res://OnlineShop.tscn")

func open_profile() -> void:
	open_hub(0)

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
	col.add_child(Style.heading("Рейтинг та ліги",26))
	note(col,"Загальний рейтинг, тиждень, місяць і друзі. Рейтингові бали нараховуються за випадкові онлайн-матчі.")
	action("Відкрити рейтинг",Style.ORANGE,open_ranking.bind(index),62,true,"trophy")
	action("Моя статистика",Color.WHITE,open_profile,54,true,"stats")
	space(); version()
func show_friends(index: int=0) -> void:
	section("Друзі")
	tabs(["Друзі","Запрошення"],index,show_friends)
	space()
	var col:=card()
	col.add_child(Style.art("friends",Vector2(120,120)))
	col.add_child(Style.label("Список друзів" if index==0 else "Запрошення",26))
	note(col,"Знайди друзів за нікнеймом, приймай запити та запрошуй у матчі.")
	action("Відкрити онлайн-друзів",Style.ORANGE,open_hub.bind(1 if index==0 else 2),64,true,"friends")
	space(); version()
func show_search() -> void:
	clear()
	action("←  Режими гри",Color.WHITE,show_modes,50)
	stack.add_child(Style.label("Пошук суперника",34))
	space()
	stack.add_child(Style.art("radar",Vector2(240,240)))
	var col:=card()
	note(col,"Знайди реального суперника в тому самому режимі. Якщо нікого немає, кімната чекатиме на гравця.")
	action("До онлайн-пошуку",Style.ORANGE,open_random,70,true,"random")
	space(); version()

func open_random() -> void:
	Network.open_random_mode=true
	open_online()

func show_auth() -> void:
	section("Увійти в гру")
	space()
	stack.add_child(Style.art("logo",Vector2(220,150)))
	stack.add_child(Style.brand(Vector2(340,100)))
	var col:=card()
	note(col,"Збереження прогресу між пристроями потребує онлайн-акаунта.")
	action("Продовжити з Google",Color.WHITE,open_google,66,Network.google_available(),"google")
	action("Продовжити з Facebook",Style.BLUE,open_facebook,66,Network.google_available(),"facebook")
	action("Увійти за e-mail",Color.WHITE,open_hub.bind(0),66,true,"mail")
	note(stack,"Google та Facebook використовують один онлайн-сервіс авторизації.")
	action("Грати як гість",Style.ORANGE,show_home,72,true,"play")
	space(); version()
func show_active(index: int=0) -> void:
	section("Активні ігри")
	tabs(["Усі","Мої ходи","Очікування","Завершені"],index,show_active)
	var scroll:=ScrollContainer.new(); Style.setup_scroll(scroll); stack.add_child(scroll)
	var list:=VBoxContainer.new(); list.size_flags_horizontal=Control.SIZE_EXPAND_FILL; list.add_theme_constant_override("separation",10); scroll.add_child(list)
	var loading:=Style.label("Завантаження матчів…",20); list.add_child(loading)
	action("Оновити список",Color.WHITE,show_active.bind(index),52)
	action("Новий матч",Style.ORANGE,show_modes,62,true,"play")
	version()
	load_active_matches.call_deferred(index,list,active_generation)

func load_active_matches(index: int,list: VBoxContainer,generation: int) -> void:
	var session: Dictionary=await Network.resume_session()
	if not is_instance_valid(list) or generation!=active_generation: return
	if not session.ok:
		list.get_child(0).text="Увійдіть до онлайн-акаунта, щоб переглянути свої матчі."
		var login:=Button.new(); login.text="Увійти"; login.custom_minimum_size.y=55; Style.button(login,Style.TEAL,Color.WHITE,22); list.add_child(login); login.pressed.connect(open_profile)
		return
	var r: Dictionary=await Network.match_list()
	if not is_instance_valid(list) or generation!=active_generation: return
	for c in list.get_children(): list.remove_child(c); c.queue_free()
	if not r.ok:
		list.add_child(Style.label("Не вдалося завантажити матчі. Оновіть список.",18))
		return
	var rows: Array=filter_active_matches(r.data,index)
	for entry in rows: add_match_card(list,entry)
	if rows.is_empty():
		var empty:=Style.label("Поки немає матчів у цьому розділі.",20); empty.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; list.add_child(empty)
	if bool(r.get("history_unavailable",false)):
		var hint:=Style.label("Історія завершених матчів потребує оновлення сервера.",16); hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; list.add_child(hint)

func filter_active_matches(entries: Array,index: int) -> Array:
	var rows: Array=[]
	for entry in entries:
		if not entry is Dictionary: continue
		var state: String=str(entry.get("status",""))
		var mine: bool=state=="playing" and entry.get("turn_player")==entry.get("you")
		if index==0 or (index==1 and mine) or (index==2 and (state=="waiting" or (state=="playing" and not mine))) or (index==3 and state=="finished"): rows.append(entry)
	return rows

func add_match_card(list: VBoxContainer,entry: Dictionary) -> void:
	var state: String=str(entry.get("status",""))
	var mine: bool=state=="playing" and entry.get("turn_player")==entry.get("you")
	var panel:=PanelContainer.new()
	var skin:=Style.panel(Color("#f5fbff"),Style.TEAL if mine else Color("#b9d9ed"),18)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,10)
	panel.add_theme_stylebox_override("panel",skin); list.add_child(panel)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",5); panel.add_child(col)
	var row:=HBoxContainer.new(); col.add_child(row)
	row.add_child(Style.art("history" if state=="finished" else "friends",Vector2(48,48)))
	var detail:=VBoxContainer.new(); detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(detail)
	var label:=Style.heading(str(entry.get("opponent","Матч"))+" • "+str(entry.get("code","")),20); label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; detail.add_child(label)
	var status_text: String="Ваш хід" if mine else ("Хід суперника" if state=="playing" else ("Очікуємо суперника" if state=="waiting" else str({"win":"Перемога","loss":"Поразка","draw":"Нічия"}.get(entry.get("outcome"),"Завершено"))))
	detail.add_child(Style.label(status_text+" • 60 с/хід",16,Style.TEAL if mine else Style.NAVY))
	if entry.has("own_score"): detail.add_child(Style.label("%d : %d"%[int(entry.own_score),int(entry.rival_score)],19))
	var button:=Button.new(); button.text="Відкрити матч" if state!="finished" else "Переглянути результат"; button.custom_minimum_size.y=52; Style.button(button,Style.ORANGE if mine else Style.TEAL,Color.WHITE,20); col.add_child(button)
	button.pressed.connect(open_list_match.bind(str(entry.get("id","")),str(entry.get("code",""))))

func open_list_match(id: String,code: String) -> void:
	if id.is_empty(): return
	Network.open_match_id=id; Network.open_match_code=code
	open_online()

func first_run() -> void:
	if get_tree().current_scene==self and not Profile.tutorial_done: begin_tutorial()
func open_online_rewards() -> void:
	get_tree().change_scene_to_file("res://OnlineRewards.tscn")
func show_rewards(index: int=0) -> void:
	reward_tab=index
	section("Нагороди тренування")
	tabs(["Щоденні","Досягнення"],index,show_rewards)
	var scroll:=ScrollContainer.new(); Style.setup_scroll(scroll); stack.add_child(scroll)
	var inset:=MarginContainer.new(); inset.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(inset)
	inset.add_theme_constant_override("margin_bottom",20); inset.add_theme_constant_override("margin_right",8)
	var body:=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",10); inset.add_child(body); stack=body
	var xp_card:=card()
	xp_card.add_child(Style.heading("Рівень %d"%Profile.level(),29))
	xp_card.add_child(Style.label("%d XP • до рівня %d XP"%[Profile.xp(),200-Profile.xp()%200],18))
	xp_card.add_child(Style.progress_bar(Profile.xp()%200,200))
	xp_card.add_child(Style.heading("%d KRO"%Wallet.coins,22))
	if not reward_message.is_empty(): note(xp_card,reward_message)
	var day: String=Time.get_date_string_from_system()
	if index==0:
		var daily:=card()
		daily.add_child(Style.art("gift",Vector2(76,76)))
		daily.add_child(Style.heading("Щоденний вхід",24))
		daily.add_child(Style.label("Серія: %d днів • максимум +50 KRO/день"%Wallet.daily_streak,16))
		var claimed: bool=Wallet.last_day>=day
		var receive:=Button.new(); receive.text="Отримано сьогодні" if claimed else "Отримати +%d KRO"%Wallet.daily_reward(day)
		receive.custom_minimum_size.y=54; Style.button(receive,Style.TEAL,Color.WHITE,20)
		receive.disabled=claimed; receive.pressed.connect(claim_login); daily.add_child(receive)
	var tasks: Array=Profile.daily_tasks(day) if index==0 else Profile.achievements()
	for item in tasks:
		var col:=card()
		var row:=HBoxContainer.new(); col.add_child(row)
		row.add_child(Style.art(item.icon,Vector2(62,62)))
		var text_col:=VBoxContainer.new(); text_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(text_col)
		text_col.add_child(Style.heading(item.title,22)); note(text_col,item.description)
		col.add_child(Style.progress_bar(int(item.value),int(item.target)))
		col.add_child(Style.label("%d / %d"%[mini(int(item.value),int(item.target)),int(item.target)],17))
		var received: bool=Wallet.reward_claims.has(item.id)
		var claim:=Button.new(); claim.text="Отримано" if received else "+%d KRO"%item.reward
		claim.custom_minimum_size.y=52; Style.button(claim,Style.ORANGE,Color.WHITE,21)
		claim.disabled=received or int(item.value)<int(item.target)
		claim.pressed.connect(claim_reward.bind(str(item.id))); col.add_child(claim)
	Style.touch_scroll_content(inset)
	stack=root_stack
func claim_login() -> void:
	var day: String=Time.get_date_string_from_system()
	var amount: int=Wallet.daily_reward(day)
	reward_message="Отримано +%d KRO!"%amount if Wallet.claim_daily(day) else "Бонус недоступний"
	show_rewards(0)
func claim_reward(key: String) -> void:
	reward_message="Нагорода отримана!" if Profile.claim_task(key,Time.get_date_string_from_system(),Wallet) else "Нагорода ще недоступна"
	show_rewards(reward_tab)
func begin_tutorial() -> void:
	tutorial_step=0; show_tutorial()
func tutorial_advance(step: int) -> void:
	tutorial_step=step; show_tutorial()
func finish_tutorial() -> void:
	Profile.finish_tutorial(); show_home()
func show_tutorial() -> void:
	clear()
	stack.add_child(Style.heading("Навчання • %d/4"%mini(tutorial_step+1,4),32))
	stack.add_child(Style.progress_bar(tutorial_step+1,4))
	space()
	var col:=card()
	col.add_child(Style.art("bot",Vector2(100,90)))
	var prompts: Array=["Виберіть літеру К з нижнього ряду.","Тепер натисніть порожню клітинку: домашня тварина, що муркоче.","Натисніть «Хід», щоб перевірити літеру.","Правильно! Ви завершили слово КІТ."]
	note(col,prompts[tutorial_step])
	var row:=HBoxContainer.new(); row.alignment=BoxContainer.ALIGNMENT_CENTER; col.add_child(row)
	var question:=Style.heading("МУРКОТУН →",16); question.custom_minimum_size.x=125; row.add_child(question)
	var target:=Button.new(); target.text="К" if tutorial_step>=2 else "?"
	target.custom_minimum_size=Vector2(64,64); Style.button(target,Color("#c4f2db") if tutorial_step>=2 else Style.GOLD,Style.NAVY,30)
	target.disabled=tutorial_step!=1; target.pressed.connect(tutorial_advance.bind(2)); row.add_child(target)
	for letter in ["І","Т"]:
		var tile_label:=Style.heading(letter,30); tile_label.custom_minimum_size=Vector2(48,64); row.add_child(tile_label)
	var rack:=HBoxContainer.new(); rack.alignment=BoxContainer.ALIGNMENT_CENTER; col.add_child(rack)
	for letter in ["К","А","М","С","Р"]:
		var tile_button:=Button.new(); tile_button.text=letter; tile_button.custom_minimum_size=Vector2(60,58)
		Style.button(tile_button,Style.GOLD if letter=="К" and tutorial_step==1 else Color.WHITE,Style.NAVY,28)
		tile_button.disabled=tutorial_step!=0 or letter!="К"; tile_button.pressed.connect(tutorial_advance.bind(1)); rack.add_child(tile_button)
	if tutorial_step==2: action("✓ Хід",Style.ORANGE,tutorial_advance.bind(3),68)
	if tutorial_step==3:
		note(col,"+1 за літеру та +3 за завершене слово = 4 бали. ×2 подвоює лише бал за літеру.")
		note(col,"Відповіді перетинаються горизонтально й вертикально. У вас 5 літер і 60 секунд на хід; один бустер за хід.")
		action("Почати грати",Style.ORANGE,finish_tutorial,68)
	space()
	action("Пропустити навчання",Color.WHITE,finish_tutorial,54)

func add_field_status() -> void:
	var row:=HBoxContainer.new(); stack.add_child(row)
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var skin:=Style.panel(Color("#f5fbff"),Color.WHITE,15)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,5)
	panel.add_theme_stylebox_override("panel",skin); row.add_child(panel)
	var line:=HBoxContainer.new(); panel.add_child(line)
	line.add_child(Style.art("field",Vector2(32,32)))
	field_label=Style.heading(Network.profile_field_status(Network.profile_snapshot().get("account",{})),16)
	field_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	field_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; line.add_child(field_label)
	var b:=Button.new(); b.text="+"; b.custom_minimum_size=Vector2(50,48); b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	Style.button(b,Style.TEAL,Color.WHITE,24); b.pressed.connect(open_fields_shop); row.add_child(b)
func refresh_field_label() -> void:
	if is_instance_valid(field_label): field_label.text=Network.profile_field_status(Network.profile_snapshot().get("account",{}))
	if is_instance_valid(empty_fields_label): empty_fields_label.text=Wallet.field_status()
func open_fields_shop() -> void:
	open_shop(3)
func show_empty_fields() -> void:
	if is_instance_valid(fields_overlay): return
	var dialog: Dictionary=Style.popup(self,410)
	fields_overlay=dialog.overlay
	var col: VBoxContainer=dialog.content
	col.add_child(Style.art("field",Vector2(90,90)))
	col.add_child(Style.heading("Поля закінчилися",27))
	empty_fields_label=Style.label(Wallet.field_status(),19)
	empty_fields_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(empty_fields_label)
	note(col,"Дочекайтеся відновлення або поповніть запас у магазині.")
	var shop:=Button.new(); shop.text="До магазину"; shop.custom_minimum_size.y=58
	Style.button(shop,Style.ORANGE,Color.WHITE,22); shop.pressed.connect(open_training_shop); col.add_child(shop)
	var back:=Button.new(); back.text="Закрити"; back.custom_minimum_size.y=48; Style.button(back)
	back.pressed.connect(func(): fields_overlay.hide(); fields_overlay.queue_free(); fields_overlay=null); col.add_child(back)

func open_hub(index: int=0) -> void:
	Network.hub_tab=index
	get_tree().change_scene_to_file("res://OnlineHub.tscn")

func open_ranking(index: int=0) -> void:
	Network.ranking_period=index
	open_hub(3)

func update_home_bell() -> void:
	if not is_instance_valid(bell_button): return
	var count: int=Network.unread_count()
	bell_button.text=("%d"%mini(count,99)+("+" if count>99 else "")) if count>0 else ""
	bell_button.tooltip_text="Сповіщення • %d непрочитаних"%count
func refresh_home_inbox() -> void:
	if inbox_busy or not Network.has_saved_session() or not is_instance_valid(bell_button): return
	inbox_busy=true
	var result: Dictionary=await Network.refresh_profile()
	if not is_inside_tree(): return
	if result.ok:
		apply_online_profile()
		await Network.notifications()
	else:
		if is_instance_valid(home_auth): home_auth.text="Не вдалося перевірити акаунт"
	inbox_busy=false
	update_home_bell()

func open_google() -> void:
	Network.google_requested=true
	open_hub(0)

func open_facebook() -> void:
	Network.facebook_requested=true
	open_hub(0)

func open_training_shop() -> void:
	Wallet.shop_initial_tab=3
	get_tree().change_scene_to_file("res://Shop.tscn")

func apply_online_profile() -> void:
	if not is_instance_valid(home_name): return
	var snapshot: Dictionary=Network.profile_snapshot()
	var data: Dictionary=snapshot.get("account",{})
	var auth: Dictionary=snapshot.get("identity",{})
	if data.is_empty():
		home_name.text="Перевірка акаунта…" if Network.has_saved_session() else "Увійти до акаунта"
		home_auth.text="Онлайн-профіль"
		home_level.text=""
		home_balance.text="— KRO"
		home_photo.texture=Style.texture("avatar0")
		return
	home_name.text=Network.profile_title(data,auth)
	home_auth.text=Network.profile_status(auth)
	home_level.text="Рівень %d • %d Elo"%[int(data.get("level",1)),int(data.get("rating",1000))]
	home_balance.text="%d KRO"%int(data.get("coins",0))
	home_photo.texture=Style.texture("avatar"+str(clampi(int(data.get("avatar",0)),0,3)))
	var url: String=str(auth.get("photo",""))
	if not url.is_empty(): apply_home_photo.call_deferred(url,home_photo,Network.account_scope())
	refresh_field_label()

func apply_home_photo(url: String,target: TextureRect,scope: String) -> void:
	var photo: Texture2D=await Network.get_profile_photo(url)
	if photo!=null and is_instance_valid(target) and target==home_photo and scope==Network.account_scope(): target.texture=photo
