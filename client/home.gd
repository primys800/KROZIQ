extends Control
const Style=preload("res://ui_style.gd")
const Feed=preload("res://home_match_feed.gd")
const Identity=preload("res://auth_identity.gd")
var home_list: VBoxContainer
var home_scroll: ScrollContainer
var home_new_game: Control
var home_nav: HBoxContainer
var home_feed_notice: Label
var home_feed_rows: Array=[]
var home_feed_busy: bool=false
var home_action_busy: bool=false
var home_feed_scope: String=""
var home_feed_stamp: int=0
var home_feed_ticks: int=0
var home_clocks: Array=[]
var home_pictures: Dictionary={}
var home_photo_cache: Dictionary={}
var home_photo_inflight: Dictionary={}
var home_feed_buttons: Dictionary={}
var search_feedback: Label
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
var home_fields: Button
var home_level: Label
var home_photo: TextureRect
var active_generation: int=0
func _ready() -> void:
	root_stack=Style.layout(self,true); stack=root_stack; show_home()
	if Network.training_rewards_requested:
		Network.training_rewards_requested=false; show_rewards(0)
	elif Network.home_modes_requested:
		Network.home_modes_requested=false; show_modes()
	first_run.call_deferred()
	Network.push_status_changed.connect(refresh_push_status)
	field_timer=Timer.new(); field_timer.wait_time=1.0; field_timer.timeout.connect(refresh_field_label); add_child(field_timer); field_timer.start()
	inbox_timer=Timer.new(); inbox_timer.wait_time=20; inbox_timer.timeout.connect(refresh_home_inbox); add_child(inbox_timer); inbox_timer.start()
	if Network.has_saved_session(): refresh_home_inbox.call_deferred()
func clear() -> void:
	active_generation+=1
	stack=root_stack
	settings_scroll=null; setting_switches.clear(); setting_status=null; field_label=null; bell_button=null
	home_name=null; home_auth=null; home_balance=null; home_level=null; home_photo=null; home_fields=null
	home_list=null; home_scroll=null; home_new_game=null; home_nav=null; home_feed_notice=null; search_feedback=null; home_clocks.clear(); home_pictures.clear(); home_feed_buttons.clear()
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
	stack.add_child(Style.brand(Vector2(310,80)))
	var identity:=card()
	var header:=HBoxContainer.new(); identity.add_child(header)
	header.add_theme_constant_override("separation",10)
	home_photo=Style.art("avatar0",Vector2(76,76)); home_photo.size_flags_vertical=Control.SIZE_SHRINK_CENTER; header.add_child(home_photo)
	var details:=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; details.alignment=BoxContainer.ALIGNMENT_CENTER; header.add_child(details)
	home_name=Style.heading("Увійти до акаунта",25); home_name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; home_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(home_name)
	home_auth=Style.label("",15,Color("#16776b")); home_auth.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; home_auth.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; details.add_child(home_auth)
	home_level=Style.label("",17); home_level.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; details.add_child(home_level)
	var resources:=HBoxContainer.new(); resources.add_theme_constant_override("separation",6); details.add_child(resources)
	var balance_panel:=PanelContainer.new(); balance_panel.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var balance_skin:=Style.panel(Color("#fff2be"),Color("#ffe5a0"),14)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: balance_skin.set_content_margin(side,5)
	balance_panel.add_theme_stylebox_override("panel",balance_skin); resources.add_child(balance_panel)
	var balance:=HBoxContainer.new(); balance_panel.add_child(balance)
	balance.add_child(Style.art("coin",Vector2(27,27))); home_balance=Style.heading("— KRO",19); balance.add_child(home_balance)
	home_fields=Button.new(); home_fields.name="HomeFields"; home_fields.custom_minimum_size.y=42; home_fields.text="—"; home_fields.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	Style.button(home_fields,Color("#e0f5ef"),Style.NAVY,16,8); Style.icon_button(home_fields,"field",25)
	home_fields.tooltip_text="Вільні ігрові поля • магазин"; home_fields.pressed.connect(open_fields_shop); resources.add_child(home_fields)
	var profile_actions:=VBoxContainer.new(); profile_actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER; header.add_child(profile_actions)
	var pencil:=Button.new(); pencil.text="✎"; pencil.custom_minimum_size=Vector2(50,50); Style.button(pencil,Color.WHITE,Style.NAVY,26); pencil.alignment=HORIZONTAL_ALIGNMENT_CENTER; pencil.pressed.connect(open_profile); profile_actions.add_child(pencil)
	bell_button=Button.new(); bell_button.custom_minimum_size=Vector2(50,50); Style.button(bell_button,Color.WHITE,Style.NAVY,15); Style.icon_button(bell_button,"bell",24); bell_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	bell_button.pressed.connect(open_hub.bind(4)); profile_actions.add_child(bell_button)
	update_home_bell()
	apply_online_profile()
	refresh_field_label()
	var line:=HBoxContainer.new(); stack.add_child(line)
	var heading:=Style.heading("Мої матчі",25); heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL; line.add_child(heading)
	var reload:=Button.new(); reload.text="↻"; reload.custom_minimum_size=Vector2(52,45); Style.button(reload,Color.WHITE,Style.NAVY,25); reload.tooltip_text="Оновити матчі"; reload.pressed.connect(refresh_home_matches); line.add_child(reload)
	home_feed_notice=Style.label("Завантаження матчів…" if Network.has_saved_session() else "Увійдіть до акаунта для онлайн-ігор.",16); home_feed_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; stack.add_child(home_feed_notice)
	home_scroll=ScrollContainer.new(); Style.setup_scroll(home_scroll); home_scroll.custom_minimum_size.y=150; stack.add_child(home_scroll)
	home_list=VBoxContainer.new(); home_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL; home_list.add_theme_constant_override("separation",8); home_scroll.add_child(home_list)
	if not home_feed_scope.is_empty() and home_feed_scope==Network.account_scope():
		render_home_matches(home_feed_rows)
	elif not Network.has_saved_session():
		var login:=Button.new(); login.text="Увійти до акаунта"; login.custom_minimum_size.y=54; Style.button(login,Style.TEAL,Color.WHITE,20); login.pressed.connect(open_profile); home_list.add_child(login)
	action("+ Нова гра",Style.ORANGE,show_modes,76,true,"play")
	home_new_game=stack.get_child(stack.get_child_count()-1)
	var nav:=HBoxContainer.new(); nav.add_theme_constant_override("separation",4); stack.add_child(nav); home_nav=nav
	home_small_button(nav,"Магазин","shop",open_shop,true)
	home_small_button(nav,"Статистика","stats",open_profile,true)
	home_small_button(nav,"Друзі","friends",open_hub.bind(1),true)
	home_small_button(nav,"Рейтинг","trophy",open_ranking.bind(0),true)
	home_small_button(nav,"Меню","settings",show_more,true)
	version()
	if Network.has_saved_session() and not inbox_busy: refresh_home_inbox.call_deferred()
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
	var modes_scroll:=ScrollContainer.new(); modes_scroll.name="ModesScroll"; Style.setup_scroll(modes_scroll); stack.add_child(modes_scroll)
	var mode_body:=VBoxContainer.new(); mode_body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; mode_body.add_theme_constant_override("separation",10); modes_scroll.add_child(mode_body); stack=mode_body
	mode_card("Гра з другом","Запроси друга за кодом кімнати","friends_duel",open_online)
	mode_card("Випадкова гра","Знайди суперника серед гравців онлайн","random",show_search)
	mode_card("Швидка гра","45 с на хід • 2 пропуски • рейтинг","time",show_blitz_search)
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
	version()
	Style.touch_scroll_content(mode_body)
	stack=root_stack
func show_difficulty() -> void:
	show_modes()
func choose_level(level: int) -> void:
	selected_level=level
	show_modes()
func show_more() -> void:
	section("Меню")
	mode_card("Завдання та нагороди","Щоденні бонуси та досягнення","gift",open_online_rewards)
	mode_card("Історія матчів","Завершені онлайн-ігри","history",show_active.bind(3))
	mode_card("Правила гри","Матчі, поля, час та бали","info",show_rules.bind(true))
	mode_card("Налаштування","Звук, сповіщення та правила","settings",show_settings)
	space(); version()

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
func show_rules(from_menu: bool=false) -> void:
	clear()
	var back: Callable=show_more if from_menu else show_settings
	action("← Меню" if from_menu else "← Налаштування",Color.WHITE,back,50)
	stack.add_child(Style.heading("Правила гри",30))
	var scroll:=ScrollContainer.new(); scroll.name="RulesScroll"; Style.setup_scroll(scroll); stack.add_child(scroll)
	var body:=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",10); scroll.add_child(body)
	stack=body
	rule_card("1. Ігрові поля",[
		"Стандартний запас — 5 полів.",
		"Кожен активний матч, кімната в очікуванні або пошук випадкового суперника резервує 1 поле.",
		"Після завершення матчу резерв звільняється. Перемога та нічия не списують поле. Поразка або здача матчу списує 1 поле, якщо запас є та не діє безліміт.",
		"Скасування кімнати або пошуку до початку матчу звільняє поле без списання.",
		"Стандартні поля відновлюються по 1 кожні 30 хвилин до 5. Додаткові поля понад 5 автоматично не відновлюються."])
	rule_card("2. Одночасні онлайн-матчі",[
		"Кількість одночасних матчів залежить від загального запасу полів: 5 полів — до 5 матчів, 4 — до 4, 3 — до 3, 2 — до 2, 1 — до 1. Якщо запас 6 полів, можна вести до 6 матчів.",
		"Кожен активний матч або очікування займає один із доступних слотів. За відсутності вільних полів нову гру почати не можна: завершіть матч, скасуйте очікування або поповніть запас.",
		"З активним безлімітом можна вести до 20 одночасних матчів або більше, якщо сумарний запас полів перевищує 20."])
	rule_card("3. Гра з суперниками",[
		"Можна грати з одним суперником або з різними. Окремого ліміту на одного суперника немає.",
		"Наприклад, за запасу 5 полів можна вести 3 матчі з другом та 2 з іншими гравцями або всі 5 з одним другом.",
		"Обидва учасники повинні мати можливість почати ще один матч за своїм запасом або активним безлімітом."])
	rule_card("4. Магазин полів",[
		"Додаткове поле +1 — %d KRO."%Wallet.FIELD_PRICE,
		"Купівля +1 поля спочатку поповнює стандартний запас до 5; при повному запасі додає поле понад 5.",
		"Безлімітні поля на 6 годин — %d KRO."%Wallet.FIELD_UNLIMITED_PRICE,
		"Безліміт діє 6 годин від активації. Поки він активний, поразки не списують поля.",
		"Після завершення безліміту діє звичайний запас. Нові матчі можна починати лише за наявності вільного поля.",
		"Додаткові поля та безліміт купуються в магазині гри. За добровільний перегляд реклами після її активації можна отримувати по 1 бустеру без добового ліміту або до 2 додаткових полів за добу."])
	rule_card("Час онлайн-матчу",[
		"Матч триває до 24 годин від початку гри. Якщо поле заповнено раніше, матч завершується раніше.",
		"На хід — 60 секунд після натискання «Мій хід». Поки не натиснули кнопку, таймер ходу не запускається, але загальні 24 години продовжують спливати.",
		"Після запуску таймер не зупиняється при виході з гри. Бустер часу додає 15 секунд, але не подовжує загальний строк матчу.",
		"Після завершення строку матчу перемагає гравець із більшим рахунком; однаковий рахунок — нічия."])
	rule_card("Швидка гра",[
		"45 секунд на хід, таймер автоматичний. Бустер часу додає 15 секунд.",
		"Два пропущені ходи на кожного гравця за матч. Третій — поразка.",
		"Після початку матчу перемикання заборонене. Здача або вихід — поразка. При втраті зв’язку є 30 секунд на повернення.",
		"Результат впливає на статистику, Elo та запас полів за звичайними рейтинговими правилами."])
	rule_card("Літери, бали та бустери",[
		"Правильна літера — 1 бал. У бонусній клітинці ×2 — 2 бали лише за цю літеру.",
		"За завершене слово додатково нараховується стільки балів, скільки в ньому літер.",
		"За хід можна використати один бустер будь-якого виду. Підтверджені літери залишаються на полі.",
		"Перемога визначається за рахунком або здачею матчу.",
		"Після завершення матчу нараховується 70% від ваших балів у KRO (округлення вниз). Наприклад, 98 балів = 68 KRO. Ігровий рахунок не змінюється. За здачу онлайн-матчу монети не нараховуються.",
		"Стартовий баланс нового гравця — %d KRO. Щоденні завдання та досягнення дають додаткові нагороди."%Wallet.STARTING_COINS])
	rule_card("Рейтинг і тренування",[
		"Elo змінюється за результатами випадкових онлайн-матчів. Матчі з друзями не змінюють Elo.",
		"Тренування з ботом має окремі монети, поля та прогрес. Вихід із незавершеного тренування зараховується як поразка зі списанням поля, якщо не діє безліміт."])
	action("Зрозуміло",Style.ORANGE,back,60)
	Style.touch_scroll_content(body)
	stack=root_stack

func rule_card(title: String,lines: Array) -> void:
	var col:=card()
	var heading:=Style.heading(title,22); heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; col.add_child(heading)
	for line in lines:
		var label:=Style.label("• "+str(line),18); label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(label)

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
	search_feedback=Style.label("",17); search_feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; stack.add_child(search_feedback)
	action("Почати пошук",Style.ORANGE,start_home_search,70,true,"random")
	action("Інші параметри пошуку",Color.WHITE,open_random,54)
	space(); version()

func open_random() -> void:
	Network.open_random_mode=true
	Network.open_blitz_mode=false
	open_online()

func show_blitz_search() -> void:
	clear()
	action("←  Режими гри",Color.WHITE,show_modes,50)
	stack.add_child(Style.heading("Швидка гра",34))
	stack.add_child(Style.art("time",Vector2(136,136)))
	var col:=card()
	note(col,"Випадковий рейтинговий суперник. 45 секунд на хід, таймер запускається автоматично.")
	note(col,"Два пропуски на гравця за матч. Третій пропуск — поразка.")
	note(col,"Після початку не можна перемикатися на інші ігри. Здача або вихід — поразка. При втраті зв’язку є 30 секунд на повернення.")
	action("Знайти суперника",Style.ORANGE,open_blitz,76,true,"random")
	space(); version()

func open_blitz() -> void:
	Network.open_blitz_mode=true
	Network.open_random_mode=true
	Network.open_match_id=""
	Network.open_match_code=""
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
	detail.add_child(Style.label(status_text+(" • Швидка • 45 с/хід" if entry.get("mode")=="blitz" else " • 60 с/хід"),16,Style.TEAL if mine else Style.NAVY))
	if entry.has("own_score"): detail.add_child(Style.label("%d : %d"%[int(entry.own_score),int(entry.rival_score)],19))
	var button:=Button.new(); button.text="Відкрити матч" if state!="finished" else "Переглянути результат"; button.custom_minimum_size.y=52; Style.button(button,Style.ORANGE if mine else Style.TEAL,Color.WHITE,20); col.add_child(button)
	button.pressed.connect(open_list_match.bind(str(entry.get("id","")),str(entry.get("code","")),str(entry.get("mode",""))))

func open_list_match(id: String,code: String,mode: String="") -> void:
	if id.is_empty(): return
	Network.open_match_id=id; Network.open_match_code=code
	Network.open_blitz_mode=mode=="blitz"
	Network.open_random_mode=false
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
	var data: Dictionary=Network.profile_snapshot().get("account",{})
	if is_instance_valid(home_fields):
		home_fields.text=Feed.compact_fields(data)
		home_fields.tooltip_text=Network.profile_field_status(data)+" • магазин"
	if is_instance_valid(field_label): field_label.text=Network.profile_field_status(data)
	if is_instance_valid(empty_fields_label): empty_fields_label.text=Wallet.field_status()
	update_home_clocks()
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
	Style.bell_count(bell_button,count)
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
		if not Network.has_saved_session(): apply_online_profile()
		elif is_instance_valid(home_auth): home_auth.text="Не вдалося перевірити акаунт"
	inbox_busy=false
	update_home_bell()
	if is_instance_valid(home_list): await refresh_home_matches()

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
		refresh_field_label()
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

func home_small_button(parent: HBoxContainer,caption: String,icon_id: String,callback: Callable,compact: bool=false) -> void:
	var b:=Button.new(); b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y=72 if compact else 50
	Style.button(b,Color("#ecf8ff"),Style.NAVY,15 if compact else 18,14)
	b.text=caption; Style.icon_button(b,icon_id,27 if compact else 29)
	if compact:
		b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER; b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
	b.pressed.connect(callback); parent.add_child(b)

func refresh_home_matches() -> void:
	if home_feed_busy or home_action_busy or not is_instance_valid(home_list): return
	if not Network.has_saved_session(): return
	home_feed_busy=true
	var generation: int=active_generation
	var session: Dictionary=await Network.resume_session()
	if not is_inside_tree(): return
	if generation!=active_generation or not is_instance_valid(home_list):
		home_feed_busy=false; return
	var scope: String=Network.account_scope()
	if not session.ok or scope.is_empty():
		home_feed_busy=false; home_feed_notice.text="Не вдалося підключитися. Оновіть список."; return
	if home_feed_scope!=scope:
		home_feed_rows=[]; home_photo_cache.clear(); home_photo_inflight.clear()
		home_feed_scope=scope; render_home_matches([])
	var result: Dictionary=await Network.home_matches()
	if not is_inside_tree(): return
	if generation!=active_generation or scope!=Network.account_scope() or not is_instance_valid(home_list):
		home_feed_busy=false; return
	# Older deployed servers still show active matches, but lack search metadata.
	if not result.ok and int(result.get("status",0))==404:
		var legacy: Dictionary=await Network.match_list()
		if not is_inside_tree(): return
		if generation!=active_generation or scope!=Network.account_scope() or not is_instance_valid(home_list):
			home_feed_busy=false; return
		if legacy.ok:
			result={"ok":true,"data":{"rows":legacy.data,"server_time":Network.profile_snapshot().get("account",{}).get("server_time","")}}
	home_feed_busy=false
	if not result.ok or not result.data is Dictionary:
		home_feed_notice.text="Не вдалося оновити матчі. Натисніть ↻."; return
	var rows: Array=result.data.get("rows",[])
	if get_tree().current_scene==self:
		for entry in rows:
			if entry is Dictionary and entry.get("mode")=="blitz" and entry.get("status")=="playing":
				open_list_match(str(entry.id),str(entry.code),"blitz")
				return
	home_feed_stamp=Feed.timestamp(result.data.get("server_time")); home_feed_ticks=Time.get_ticks_msec()
	var changed: bool=rows!=home_feed_rows or home_list.get_child_count()==0
	home_feed_rows=rows
	if changed: render_home_matches(rows)
	home_feed_notice.text="Оновлюється автоматично"
	update_home_clocks()

func render_home_matches(rows: Array) -> void:
	if not is_instance_valid(home_list): return
	var old_scroll: int=home_scroll.scroll_vertical
	for c in home_list.get_children(): home_list.remove_child(c); c.queue_free()
	home_feed_buttons.clear(); home_clocks.clear(); home_pictures.clear()
	var grouped: Dictionary=Feed.groups(rows)
	for key in ["search","mine","waiting"]:
		var entries: Array=grouped[key]
		if entries.is_empty(): continue
		var title: String={"mine":"ТВІЙ ХІД","search":"ШУКАЄМО СУПЕРНИКА","waiting":"ЧЕКАЄМО НА СУПЕРНИКА"}[key]
		var label:=Style.heading("%s • %d"%[title,entries.size()],18,Style.NAVY); label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; home_list.add_child(label)
		for entry in entries: add_home_match(entry,key)
	if home_feed_buttons.is_empty():
		var empty:=Style.label("Поки немає активних матчів. Почни нову гру!",19); empty.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; home_list.add_child(empty)
	Style.touch_scroll_content(home_list)
	update_home_clocks()
	if old_scroll>0: restore_home_scroll.call_deferred(home_scroll,old_scroll,active_generation)

func restore_home_scroll(target: ScrollContainer,value: int,generation: int) -> void:
	await get_tree().process_frame
	if generation==active_generation and is_instance_valid(target) and target==home_scroll:
		target.scroll_vertical=value

func add_home_match(entry: Dictionary,group: String) -> void:
	var id: String=str(entry.id); var code: String=str(entry.get("code",""))
	var search: bool=group=="search"; var mine: bool=group=="mine"
	var outer:=HBoxContainer.new(); outer.add_theme_constant_override("separation",5); home_list.add_child(outer)
	var b:=Button.new(); b.name="MatchCard"; b.custom_minimum_size.y=82; b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(b,Color("#fff4d5") if mine else Color("#dceafa") if search else Color("#f3faff"),Style.NAVY,18,18)
	b.pressed.connect(open_list_match.bind(id,code,str(entry.get("mode","")))); outer.add_child(b); home_feed_buttons[id]=b
	var margin:=MarginContainer.new(); b.add_child(margin); margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,8)
	var row:=HBoxContainer.new(); row.add_theme_constant_override("separation",9); margin.add_child(row)
	var icon_id: String="random" if search else ("friends" if entry.get("status")=="waiting" else "avatar"+str(clampi(int(entry.get("opponent_avatar",0)),0,3)))
	var picture:=Style.art(icon_id,Vector2(58,58)); picture.size_flags_vertical=Control.SIZE_SHRINK_CENTER; row.add_child(picture)
	var detail:=VBoxContainer.new(); detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL; detail.alignment=BoxContainer.ALIGNMENT_CENTER; row.add_child(detail)
	var title:=Style.heading("Шукаємо суперника…" if search else str(entry.get("opponent","Суперник")),21)
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; detail.add_child(title)
	var subtitle: String="Випадкова гра" if search else ("Кімната "+code if entry.get("status")=="waiting" else "Ти %d : %d суперник"%[int(entry.get("own_score",0)),int(entry.get("rival_score",0))])
	var score:=Style.label(subtitle,16); score.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; score.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; detail.add_child(score)
	if entry.get("status")=="playing":
		var clock_col:=VBoxContainer.new(); clock_col.alignment=BoxContainer.ALIGNMENT_CENTER; row.add_child(clock_col)
		var caption:=Style.label("До кінця",13); clock_col.add_child(caption)
		var clock:=Style.heading("—",18,Style.TEAL if mine else Style.NAVY); clock.custom_minimum_size.x=95; clock_col.add_child(clock)
		home_clocks.append({"label":clock,"deadline":entry.get("session_deadline")})
	ignore_child_input(margin)
	if search:
		var cancel:=Button.new(); cancel.text="✕"; cancel.tooltip_text="Скасувати пошук"; cancel.custom_minimum_size=Vector2(54,66); cancel.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		Style.button(cancel,Color.WHITE,Color("#c94040"),25); cancel.pressed.connect(cancel_home_search.bind(id)); outer.add_child(cancel)
	else:
		var url: String=str(entry.get("opponent_photo",""))
		if Identity.allowed_photo(url):
			home_pictures[id]={"target":picture,"url":url}
			if home_photo_cache.has(url): picture.texture=home_photo_cache[url]
			elif not home_photo_inflight.has(url): load_opponent_photo.call_deferred(url,home_feed_scope)

func update_home_clocks() -> void:
	if home_feed_stamp<=0: return
	var now: int=home_feed_stamp+int(maxi(0,Time.get_ticks_msec()-home_feed_ticks)/1000.0)
	for item in home_clocks:
		if is_instance_valid(item.label): item.label.text=Feed.remaining(item.deadline,now)

func load_opponent_photo(url: String,scope: String) -> void:
	if scope.is_empty() or scope!=Network.account_scope() or not Identity.allowed_photo(url) or home_photo_inflight.has(url): return
	if home_photo_inflight.size()>=8: return
	home_photo_inflight[url]=true
	var req:=HTTPRequest.new(); req.timeout=8; req.max_redirects=0; req.body_size_limit=1048576; add_child(req)
	if req.request(url)!=OK:
		home_photo_inflight.erase(url); req.queue_free(); return
	var r: Array=await req.request_completed
	req.queue_free()
	if not is_inside_tree(): return
	if scope!=home_feed_scope or scope!=Network.account_scope(): return
	home_photo_inflight.erase(url)
	if int(r[0])!=HTTPRequest.RESULT_SUCCESS or int(r[1])!=200: return
	var image:=Image.new(); var bytes: PackedByteArray=r[3]
	var err: Error=image.load_jpg_from_buffer(bytes)
	if err!=OK: err=image.load_png_from_buffer(bytes)
	if err!=OK: err=image.load_webp_from_buffer(bytes)
	if err!=OK or image.is_empty() or image.get_width()>2048 or image.get_height()>2048: return
	var side: int=mini(image.get_width(),image.get_height())
	image=image.get_region(Rect2i(int((image.get_width()-side)*0.5),int((image.get_height()-side)*0.5),side,side))
	image.resize(96,96,Image.INTERPOLATE_LANCZOS); image.convert(Image.FORMAT_RGBA8)
	for y in range(96):
		for x in range(96):
			var dist: float=Vector2(x-47.5,y-47.5).length()
			if dist>46.0:
				var color: Color=image.get_pixel(x,y); color.a*=clampf(48.0-dist,0,1); image.set_pixel(x,y,color)
	var texture:=ImageTexture.create_from_image(image)
	if home_photo_cache.size()>=64: home_photo_cache.clear()
	home_photo_cache[url]=texture
	for id in home_pictures:
		var item: Dictionary=home_pictures[id]
		if item.url==url and is_instance_valid(item.target): item.target.texture=texture

func start_home_search() -> void:
	if home_action_busy: return
	if not Network.has_saved_session(): open_random(); return
	home_action_busy=true
	var generation: int=active_generation
	if is_instance_valid(search_feedback): search_feedback.text="Підключення…"
	var session: Dictionary=await Network.resume_session()
	if not is_inside_tree(): return
	if generation!=active_generation:
		home_action_busy=false; return
	if not session.ok:
		home_action_busy=false
		if is_instance_valid(search_feedback): search_feedback.text="Перевірте інтернет або увійдіть знову."
		return
	var scope: String=Network.account_scope()
	var result: Dictionary=await Network.find_match("quick")
	if not is_inside_tree(): return
	home_action_busy=false
	if generation!=active_generation or scope!=Network.account_scope(): return
	if not result.ok:
		if is_instance_valid(search_feedback): search_feedback.text="Не вдалося почати пошук. Перевірте вільні поля та інтернет."
		return
	show_home()

func cancel_home_search(id: String) -> void:
	if home_action_busy or home_feed_scope.is_empty() or home_feed_scope!=Network.account_scope(): return
	home_action_busy=true
	var generation: int=active_generation
	if is_instance_valid(home_feed_notice): home_feed_notice.text="Скасовуємо пошук…"
	var result: Dictionary=await Network.cancel_search(id)
	if not is_inside_tree(): return
	home_action_busy=false
	if generation!=active_generation or not is_instance_valid(home_list): return
	if not result.ok:
		home_feed_notice.text="Пошук міг уже завершитися. Оновлюємо матчі."
	await refresh_home_matches()
