extends Control
const Tile = preload("res://tile.gd")
const Cell = preload("res://cell.gd")
const Drafts = preload("res://drafts.gd")
const Rack = preload("res://rack.gd")
const Style = preload("res://ui_style.gd")
const ActiveFields=preload("res://active_fields.gd")
const BoardView=preload("res://board_view.gd")
const BoardRenderCache=preload("res://board_render_cache.gd")
const PollSchedule=preload("res://poll_schedule.gd")
var board_render_cache=BoardRenderCache.new()
const Commerce=preload("res://commerce_catalog.gd")
const ClueText=preload("res://clue_text.gd")
var root: VBoxContainer
var message: Label
var url: LineEdit
var key: LineEdit
var room: LineEdit
var grid: GridContainer
var tray: HBoxContainer
var title_line: Label
var confirm: Button
var next_match_button: Button
var next_match_badge: Label
var next_match_title: Label
var next_match_loading: bool=false
var next_match_parts: Dictionary={}
var helper_bar: HBoxContainer
var match_id := ""
var room_code := ""
var snapshot: Dictionary = {}
var drafts: Dictionary = {} # tile index -> cell id
var chosen: int = -1
var busy := false
var retry_id := ""
var retry_placements: Array = []
var retry_turn := -1
var unsynced_draft: Dictionary={}
var poll_running: bool=false
var poll_failures: int=0
var poll_after_msec: int=0
var timer: Timer
var connection_panel: PanelContainer
var lobby_panel: PanelContainer
var play_panel: VBoxContainer
var result_panel: VBoxContainer
var result_content: VBoxContainer
var result_loaded_id: String=""
var result_status: Label
var rematch_button: Button
var room_label: Label
var opponent_label: Label
var config_button: Button
var fields=ActiveFields.new()
var field_scope: String=""
var background_cursor: int=0
var connected: bool=false
var account_line: Label
var account_snapshot: Dictionary={}
var header_brand: Control
var header_title: Label
var board_view: Control
var clue_line: Label
var last_discovery: int=0
var last_account_refresh: int=0
var last_notification_refresh: int=0
var last_other_field_poll: int=0
var booster_row: HBoxContainer
var booster_buttons: Dictionary={}
var pending_hint: bool=false
var booster_request: Dictionary={}
var shop_overlay: Control
var shop_content: VBoxContainer
var shop_status: Label
var shop_match_only: bool=false
var commerce_catalog: Dictionary={}
var commerce_status: Label
var shop_buttons: Array[Button]=[]
var purchase_request: Dictionary={}
var cancel_search_button: Button
var random_button: Button
var online_shop_button: Button
var random_entry: bool=false
var blitz_entry: bool=false
var blitz_foreground: bool=true
var blitz_surrender_button: Button
var previous_quit_on_back: bool=true
var quick_back_owned: bool=false
var bell_button: Button
var surrender_button: Button
var surrender_overlay: Control
var cancel_room_button: Button
var copy_room_button: Button
var session_line: Label
var lobby_nav: HBoxContainer
var match_header: Control
var match_clock_started: int=0
var match_clock_seconds: int=0
var opponent_names: Dictionary={}
var header_photo_match: String=""

func _ready() -> void:
	random_entry=Network.open_random_mode
	blitz_entry=Network.open_blitz_mode
	Network.open_random_mode=false; Network.open_blitz_mode=false
	if blitz_entry: lock_quick_back()
	root=Style.layout(self,true)
	header_brand=Style.brand(Vector2(280,82)); root.add_child(header_brand)
	var nav:=HBoxContainer.new(); root.add_child(nav); lobby_nav=nav
	var back:=add_button("← Головне меню",_go_home,nav); back.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bell_button=add_button("",open_inbox,nav); bell_button.custom_minimum_size.x=56; Style.icon_button(bell_button,"bell",28); Style.bell_count(bell_button,0); bell_button.disabled=true
	header_title=Style.heading("Швидка гра • 45 с" if blitz_entry else ("Пошук суперника" if random_entry else "Приватна кімната"),28); root.add_child(header_title)
	connection_panel=PanelContainer.new()
	connection_panel.add_theme_stylebox_override("panel",Style.panel(Color.WHITE,Color("#b9d9ed"),18))
	root.add_child(connection_panel)
	var connection:=VBoxContainer.new(); connection_panel.add_child(connection)
	var embedded: bool=not Network.embedded_config().is_empty()
	connection.add_child(Style.label("Онлайн-акаунт" if embedded else "Налаштування тестового сервера",21))
	url=LineEdit.new(); url.placeholder_text="HTTPS URL проєкту Supabase"; url.custom_minimum_size.y=48; Style.input_field(url); connection.add_child(url)
	key=LineEdit.new(); key.placeholder_text="Публічний publishable / anon key"; key.custom_minimum_size.y=48; Style.input_field(key); connection.add_child(key)
	url.visible=not embedded; key.visible=not embedded
	var login:=add_button("Підключитися як гість",_sign_in.bind(true),connection,Style.TEAL)
	add_button("Увійти до акаунта",open_login,connection)
	config_button=add_button("Налаштування сервера",toggle_connection)
	config_button.visible=not embedded
	account_line=Style.label("",16); account_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; root.add_child(account_line); account_line.hide()
	lobby_panel=PanelContainer.new()
	var skin:=Style.panel(Color("#f2faff"),Color.WHITE,22)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,12)
	lobby_panel.add_theme_stylebox_override("panel",skin); root.add_child(lobby_panel)
	var lobby:=VBoxContainer.new(); lobby.add_theme_constant_override("separation",8); lobby_panel.add_child(lobby)
	lobby.add_child(Style.art("time" if blitz_entry else "friends",Vector2(78,78)))
	lobby.add_child(Style.label("45 с • 2 пропуски" if blitz_entry else "Код кімнати",20))
	var code_row:=HBoxContainer.new(); lobby.add_child(code_row)
	room_label=Style.label("— — —",30); room_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; code_row.add_child(room_label)
	copy_room_button=add_button("Копіювати",copy_code,code_row); copy_room_button.custom_minimum_size.x=130; copy_room_button.disabled=true
	code_row.visible=not blitz_entry
	lobby.add_child(Style.label("Рейтингова гра до завершення" if blitz_entry else "Поділися кодом із другом",18))
	var players:=HBoxContainer.new(); lobby.add_child(players)
	var me:=VBoxContainer.new(); me.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(me)
	me.add_child(Style.art("avatar"+str(Profile.avatar),Vector2(65,65)))
	me.add_child(Style.label("Ви",20))
	var other:=VBoxContainer.new(); other.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(other)
	other.add_child(Style.art("friends",Vector2(65,65)))
	opponent_label=Style.label("Очікуємо друга",17); other.add_child(opponent_label)
	var create_button:=add_button("Створити кімнату",_create,lobby,Style.ORANGE)
	create_button.visible=not blitz_entry
	random_button=add_button("Знайти суперника",find_random,lobby,Style.TEAL)
	cancel_search_button=add_button("Скасувати пошук",cancel_random,lobby)
	cancel_search_button.hide()
	cancel_room_button=add_button("Закрити кімнату",cancel_random,lobby)
	cancel_room_button.hide()
	online_shop_button=add_button("Магазин",open_online_shop.bind(false),lobby)
	online_shop_button.disabled=true
	var join_gap:=Control.new(); join_gap.custom_minimum_size.y=10; lobby.add_child(join_gap)
	var join_panel:=PanelContainer.new(); var join_skin:=Style.panel(Color("#ffffff"),Color("#a4d5e4"),16)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: join_skin.set_content_margin(side,9)
	join_panel.add_theme_stylebox_override("panel",join_skin); lobby.add_child(join_panel)
	join_panel.visible=not blitz_entry
	var join_col:=VBoxContainer.new(); join_col.add_theme_constant_override("separation",6); join_panel.add_child(join_col)
	join_col.add_child(Style.heading("Приєднатися за кодом",21))
	room=LineEdit.new(); room.placeholder_text="Введіть код друга"; room.custom_minimum_size.y=50; Style.input_field(room); join_col.add_child(room)
	add_button("Приєднатися",_join,join_col,Style.TEAL)
	message=Style.label("Увійдіть, щоб грати онлайн." if embedded else "Для онлайн потрібен тестовий сервер.",18)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; root.add_child(message)
	play_panel=VBoxContainer.new(); play_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL; root.add_child(play_panel)
	match_header=preload("res://match_header.gd").new(); play_panel.add_child(match_header); match_header.setup(_go_home)
	title_line=match_header.turn_label
	session_line=Style.label("",15); play_panel.add_child(session_line); session_line.hide()
	clue_line=Style.label("Натисніть на запитання",18); clue_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; clue_line.custom_minimum_size.y=36; play_panel.add_child(clue_line)
	board_view=BoardView.new(); board_view.size_flags_vertical=Control.SIZE_EXPAND_FILL; play_panel.add_child(board_view)
	grid=GridContainer.new(); grid.add_theme_constant_override("h_separation",1); grid.add_theme_constant_override("v_separation",1); board_view.attach(grid)
	helper_bar=HBoxContainer.new(); helper_bar.add_theme_constant_override("separation",5); play_panel.add_child(helper_bar)
	booster_row=HBoxContainer.new(); booster_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL; booster_row.add_theme_constant_override("separation",3); helper_bar.add_child(booster_row)
	next_match_parts=Style.game_shortcut()
	next_match_button=next_match_parts.button; next_match_button.name="NextMatch"; helper_bar.add_child(next_match_button)
	next_match_title=next_match_parts.caption; next_match_badge=next_match_parts.number
	next_match_button.pressed.connect(open_next_match)
	next_match_button.hide()
	blitz_surrender_button=add_button("Здатися",confirm_surrender,helper_bar)
	blitz_surrender_button.name="BlitzSurrender"; blitz_surrender_button.custom_minimum_size=Vector2(144,58)
	Style.button(blitz_surrender_button,Color("#ce4646"),Color.WHITE,19,22)
	blitz_surrender_button.hide()
	tray=Rack.new(); tray.custom_minimum_size.y=64; tray.mouse_filter=Control.MOUSE_FILTER_STOP; tray.tile_returned.connect(_return_tile); play_panel.add_child(tray)
	var actions:=HBoxContainer.new(); play_panel.add_child(actions)
	var undo:=add_button("↶",_clear,actions); undo.custom_minimum_size.x=54
	confirm=add_button("✓ Хід",confirm_turn_action,actions,Style.ORANGE); confirm.size_flags_horizontal=Control.SIZE_EXPAND_FILL; confirm.disabled=true
	surrender_button=add_button("⚑",confirm_surrender,actions); surrender_button.custom_minimum_size.x=54; surrender_button.tooltip_text="Здатися"
	play_panel.hide()
	result_panel=VBoxContainer.new(); result_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL; root.add_child(result_panel); result_panel.hide()
	timer=Timer.new(); timer.wait_time=2.5; timer.timeout.connect(_poll); add_child(timer); timer.start()
	var saved: Dictionary=Network.saved_config()
	if not saved.is_empty():
		url.text=saved.url; key.text=saved.key
		if Network.has_saved_session():
			connection_panel.hide()
			_sign_in.call_deferred(false)
func add_button(value: String,callback: Callable,parent: Container=null,color: Color=Color.WHITE) -> Button:
	var b:=Button.new(); b.text=value; b.custom_minimum_size.y=48
	Style.button(b,color,Color.WHITE if color==Style.ORANGE or color==Style.TEAL else Style.NAVY,20)
	(root if parent==null else parent).add_child(b); b.pressed.connect(callback)
	return b
func toggle_connection() -> void:
	if not busy and play_panel.visible==false: connection_panel.visible=not connection_panel.visible
func copy_code() -> void:
	if room_code.is_empty(): return
	DisplayServer.clipboard_set(room_code)
	message.text="Код скопійовано: "+room_code
func update_lobby() -> void:
	room_label.text=room_code if not room_code.is_empty() else "— — —"
	copy_room_button.disabled=room_code.is_empty()
	var status: String=str(snapshot.get("status",""))
	var playing: bool=status=="playing" or status=="finished"
	lobby_panel.visible=not playing
	config_button.visible=not playing and Network.embedded_config().is_empty()
	play_panel.visible=playing and status!="finished"
	result_panel.visible=status=="finished"
	if status!="finished": result_loaded_id=""
	header_brand.visible=not playing; header_title.visible=not playing
	lobby_nav.visible=not playing; account_line.visible=connected and not playing
	message.visible=not playing
	if playing: connection_panel.hide()
	var searching: bool=status=="waiting" and bool(snapshot.get("random_room",false))
	opponent_label.text="Суперник приєднався" if playing else ("Шукаємо суперника ±200 Elo" if searching else "Очікуємо друга")
	cancel_search_button.visible=searching
	cancel_room_button.visible=status=="waiting" and not searching
	surrender_button.visible=status=="playing" and not is_blitz_playing()
	if is_instance_valid(match_header): match_header.set_mode(is_blitz_playing())
	random_button.disabled=searching
	online_shop_button.disabled=not connected or account_snapshot.is_empty()
	refresh_next_match()

func _sign_in(allow_guest: bool=true) -> void:
	if busy: return
	busy=true
	connected=false; account_snapshot={}; commerce_catalog={}; account_line.hide()
	pending_hint=false; booster_request={}; purchase_request={}; online_shop_button.disabled=true
	Network.configure(url.text,key.text)
	var r: Dictionary=await Network.sign_in(allow_guest)
	busy=false
	message.text="Онлайн-сесія активна" if r.ok else r.error
	if not r.ok: connection_panel.show()
	if r.ok:
		connected=true; field_scope=Network.account_scope(); fields.entries.clear()
		connection_panel.hide()
		match_id=""; snapshot={}; drafts={}; retry_id=""; title_line.text=""; _clear_children(grid); _clear_children(tray); confirm.disabled=true
		room_code=""; update_lobby()
		load_fields()
		match_id=""; room_code=""; room.text=""; update_lobby()
		await refresh_online_account()
		await refresh_commerce_catalog()
		await refresh_notifications()
		await discover_fields(false)
		if not Network.open_match_id.is_empty():
			var requested: String=Network.open_match_id
			Network.open_match_id=""
			if not fields.entries.has(requested):
				fields.remember(requested,Network.open_match_code)
			match_id=requested; room_code=str(fields.entries[requested].code); room.text=room_code
			Network.open_match_code=""
		online_shop_button.disabled=account_snapshot.is_empty()
		refresh_field_selector()
		if not match_id.is_empty(): await _poll()
		elif blitz_entry: await find_random()

func _create() -> void:
	if busy or blitz_entry or is_blitz_playing(): return
	if not connected: message.text="Спочатку підключіться до сервера"; return
	busy=true
	var r: Dictionary=await Network.create_room("quick")
	busy=false
	if not r.ok: message.text=integrity_error(r.error); return
	remember_current()
	match_id=str(r.data.id); room_code=str(r.data.code); room.text=room_code
	fields.remember(match_id,room_code)
	snapshot={}; drafts={}; retry_id=""
	message.text="Код кімнати: "+room_code
	update_lobby()
	_save_match()
	await _poll()

func _join() -> void:
	if busy or blitz_entry or is_blitz_playing(): return
	if not connected: message.text="Спочатку підключіться до сервера"; return
	busy=true
	var r: Dictionary=await Network.join_room(room.text)
	busy=false
	if not r.ok: message.text=integrity_error(r.error); return
	remember_current()
	match_id=str(r.data.id); room_code=room.text.strip_edges().to_upper(); snapshot={}; drafts={}; retry_id=""
	fields.remember(match_id,room_code)
	update_lobby()
	_save_match()
	await _poll()

func _save_match() -> void:
	if field_scope.is_empty(): return
	var cfg:=ConfigFile.new()
	cfg.load("user://active_fields.cfg")
	cfg.set_value(field_scope,"rooms",fields.export_rooms())
	cfg.set_value(field_scope,"active",match_id)
	if cfg.save("user://active_fields.cfg")!=OK: push_warning("Could not persist active fields")
	refresh_field_selector()

func load_fields() -> void:
	var cfg:=ConfigFile.new()
	if not field_scope.is_empty() and cfg.load("user://active_fields.cfg")==OK and cfg.has_section(field_scope):
		var rooms: Variant=cfg.get_value(field_scope,"rooms",{})
		if rooms is Dictionary: fields.import_rooms(rooms)
		match_id=str(cfg.get_value(field_scope,"active",""))
		if not fields.entries.has(match_id): match_id=""
	else:
		var legacy:=ConfigFile.new()
		if legacy.load("user://active_match.cfg")==OK and legacy.get_value("match","url","")==url.text.strip_edges().trim_suffix("/") and legacy.get_value("match","key","")==key.text.strip_edges():
			match_id=str(legacy.get_value("match","id",""))
			fields.remember(match_id,str(legacy.get_value("match","code","")))
	if fields.entries.has(match_id):
		room_code=str(fields.entries[match_id].code); room.text=room_code
	_save_match()

func remember_current() -> void:
	if match_id.is_empty(): return
	fields.remember(match_id,room_code)
	if not snapshot.is_empty(): fields.update_state(match_id,snapshot)
	fields.keep_drafts(match_id,drafts)

func refresh_field_selector() -> void:
	refresh_next_match()

func poll_other_field() -> void:
	if busy or not connected: return
	last_other_field_poll=Time.get_ticks_msec()
	var ids: Array=[]
	for id in fields.entries:
		if id!=match_id and fields.entries[id].state.get("status")!="finished" and fields.entries[id].state.get("mode")!="blitz": ids.append(id)
	if ids.is_empty(): return
	background_cursor=background_cursor%ids.size()
	var id: String=ids[background_cursor]
	background_cursor+=1
	var scope: String=field_scope
	busy=true
	var r: Dictionary=await Network.state(id)
	if not is_inside_tree() or scope!=Network.account_scope():
		busy=false
		return
	if r.ok:
		var state: Dictionary=r.data
		if state.get("status")=="playing" and state.get("deadline")!=null and _timestamp(str(state.get("server_time")))>=_timestamp(str(state.get("deadline"))):
			await Network.submit(id,int(state.turn_no),_uuid(),[])
			if not is_inside_tree() or scope!=Network.account_scope():
				busy=false
				return
			r=await Network.state(id)
		if not is_inside_tree() or scope!=Network.account_scope():
			busy=false
			return
		if r.ok: fields.update_state(id,r.data)
	if not r.ok and r.error=="ACCESS_DENIED":
		fields.entries.erase(id); _save_match()
	busy=false
	refresh_field_selector()

func _poll() -> void:
	if (blitz_entry or is_blitz_playing()) and not blitz_foreground: return
	if busy or poll_running or next_match_loading or not connected or Time.get_ticks_msec()<poll_after_msec: return
	poll_running=true
	await poll_current()
	poll_running=false

func poll_current() -> void:
	# Fetch the active match first. Do not hold a live turn behind unrelated RPCs.
	if not match_id.is_empty():
		var id: String=match_id
		var scope: String=field_scope
		busy=true
		var r: Dictionary
		if blitz_entry or snapshot.get("mode")=="blitz":
			r=await Network.blitz_state(id)
		else:
			r=await Network.state(id)
		busy=false
		if not is_inside_tree() or id!=match_id or scope!=Network.account_scope(): return
		if not r.ok:
			if r.error=="ACCESS_DENIED": forget_field(id)
			else:
				poll_failures=mini(poll_failures+1,3)
				poll_after_msec=Time.get_ticks_msec()+mini(5000,1250*poll_failures)
				message.text=integrity_error(r.error)+" • відновлюємо зв'язок…"; message.show()
			return
		poll_failures=0; poll_after_msec=0
		await apply_polled_state(r.data)
		if not is_inside_tree() or id!=match_id or scope!=Network.account_scope(): return
		# A pending local draft gets priority over background account/list requests.
		if not unsynced_draft.is_empty() and can_play_turn() and retry_id.is_empty() and booster_request.is_empty():
			if _timestamp(str(snapshot.server_time))<_timestamp(str(snapshot.deadline)):
				await sync_turn_draft()
				return
		if is_blitz_playing() or can_play_turn() or not retry_id.is_empty() or not booster_request.is_empty(): return
	# Active match and draft synchronization take priority.
	var task: String=PollSchedule.next_task(Time.get_ticks_msec(),last_discovery,last_account_refresh,last_notification_refresh,last_other_field_poll,match_id.is_empty())
	match task:
		"discover": await discover_fields(false)
		"account": await refresh_online_account()
		"notifications": await refresh_notifications()
		"other": await poll_other_field()

func apply_polled_state(s: Dictionary) -> void:
	var changed: bool=s.get("turn_no")!=snapshot.get("turn_no") or s.get("status")!=snapshot.get("status")
	var start_changed: bool=(s.get("deadline")==null)!=(snapshot.get("deadline")==null)
	if changed:
		drafts.clear(); chosen=-1; retry_id=""; pending_hint=false; booster_request={}
	var previous_drafts: Dictionary=drafts.duplicate()
	var draft_state: String=Drafts.reconcile_pending(unsynced_draft,s,match_id,field_scope)
	if draft_state!="retry": unsynced_draft={}
	if s.has("saved_drafts") and s.turn_player==s.you and retry_id.is_empty():
		drafts=unsynced_draft.draft.duplicate() if draft_state=="retry" else decode_saved_drafts(s.saved_drafts)
	var drafts_changed: bool=previous_drafts!=drafts
	if draft_state=="discard" and not changed: clue_line.text="Чернетку оновлено з сервера."
	var booster_changed: bool=s.get("booster_used")!=snapshot.get("booster_used") or s.get("hints")!=snapshot.get("hints") or s.get("tiles")!=snapshot.get("tiles")
	snapshot=s
	if s.get("mode")=="blitz":
		blitz_entry=true
		lock_quick_back()
	fields.remember(match_id,room_code); fields.update_state(match_id,snapshot)
	refresh_field_selector()
	update_lobby()
	if s.status=="finished":
		message.hide()
		if result_loaded_id!=match_id: await load_match_result()
		return
	message.text="Кімната: "+room_code
	message.visible=s.status!="playing"
	if s.status=="finished":
		var forfeited: Variant=s.get("forfeited_by")
		if forfeited!=null and not str(forfeited).is_empty():
			message.text=("Поразка" if forfeited==s.you else "Перемога")+" • "+("пропущені ходи" if s.get("finish_reason")=="timeout" else "здача матчу")
	var mine: bool=s.turn_player==s.you and s.status=="playing"
	title_line.text="Ваш хід" if mine else ("Матч завершено" if s.status=="finished" else "Хід суперника")
	update_match_header()
	if changed or start_changed or booster_changed or drafts_changed or grid.get_child_count()==0: _render()
	if changed and s.status=="finished": await refresh_online_account()
	if s.status=="playing":
		match_clock_seconds=maxi(0,_timestamp(str(s.deadline))-_timestamp(str(s.server_time))) if s.get("deadline")!=null else (45 if is_blitz_playing() else 60)
		match_clock_started=Time.get_ticks_msec()
		update_header_clock()
	session_line.visible=s.status=="playing" and s.get("session_deadline")!=null
	if session_line.visible:
		if is_blitz_playing():
			var own_first: bool=s.get("p1")==s.get("you")
			var used: int=int(s.get("missed1" if own_first else "missed2",0))
			var rival_used: int=int(s.get("missed2" if own_first else "missed1",0))
			session_line.text="Пропуски: %d/2 • Суперник: %d/2"%[mini(2,used),mini(2,rival_used)]
		else:
			var lifetime: int=maxi(0,_timestamp(str(s.session_deadline))-_timestamp(str(s.server_time)))
			session_line.text="До кінця матчу: "+clock_text(lifetime)
	if s.status=="finished" and s.get("finish_reason")=="session_expired": message.text="24 години минули • результат за рахунком"
	# The server scores the draft it received before the deadline.
	if s.status=="playing" and s.get("deadline")!=null and _timestamp(str(s.server_time))>=_timestamp(str(s.deadline)):
		await _submit(true)

func _clear_children(n: Node) -> void:
	for c in n.get_children(): n.remove_child(c); c.queue_free()

func _render() -> void:
	_clear_children(tray)
	if not snapshot.has("width") or not snapshot.has("tiles"):
		board_render_cache.prepare(grid,null,0); return
	grid.columns=int(snapshot.width)
	board_render_cache.prepare(grid,[match_id,int(snapshot.width),int(snapshot.height)],int(snapshot.width)*int(snapshot.height))
	var mine: bool=can_play_turn()
	var waiting: bool=awaiting_my_start()
	tray.accepts_tiles=mine and retry_id.is_empty()
	var clue_map: Dictionary={}
	for clue in snapshot.clues:
		if not clue_map.has(clue.cell): clue_map[clue.cell]=[]
		clue_map[clue.cell].append(clue)
	for y in range(int(snapshot.height)):
		for x in range(int(snapshot.width)):
			var k: String="%d:%d"%[y,x]
			var idx: int=y*int(snapshot.width)+x
			var clues_here: Array=clue_map.get(k,[])
			var draft_id: int=Drafts.index_at(drafts,k)
			var hints: Dictionary=snapshot.get("hints",{})
			var signature: Array
			if not clues_here.is_empty(): signature=["clue",clues_here]
			elif snapshot.board.has(k): signature=["filled",snapshot.board[k].letter]
			elif snapshot.cells.has(k):
				var letter: String=str(snapshot.tiles[draft_id]) if draft_id>=0 else ""
				signature=["cell",mine,retry_id.is_empty(),snapshot.bonus_cells.has(k),draft_id,letter,chosen==draft_id and draft_id>=0,hints.get(k),pending_hint]
			else: signature=["blank"]
			if board_render_cache.reuse(grid,idx,signature)!=null: continue
			var c=Cell.new(); c.cell_id=k; c.custom_minimum_size=Vector2(48,26); c.size_flags_horizontal=Control.SIZE_EXPAND_FILL; c.size_flags_vertical=Control.SIZE_EXPAND_FILL; Style.button(c,Color("#e8f8ff"),Color("#526eb5"),30,7)
			c.add_theme_font_override("font",Style.title_font())
			c.add_theme_stylebox_override("normal",Style.cell_skin(Color("#cbecf5")))
			c.add_theme_stylebox_override("disabled",Style.cell_skin(Color("#cbecf5")))
			c.disabled=not mine or not snapshot.cells.has(k) or snapshot.board.has(k) or not retry_id.is_empty()
			if clue_map.has(k):
				c.disabled=false
				var parts: Array[String]=[]
				for clue in clues_here: parts.append(str(clue.text)+(" ↓" if clue.direction=="down" else " →"))
				c.tooltip_text="\n".join(parts)
				c.clip_contents=true
				add_readable_clues(c,clues_here)
				c.add_theme_stylebox_override("normal",Style.cell_skin(Color("#f5fbff"),true))
			elif snapshot.board.has(k):
				c.text=snapshot.board[k].letter
				c.add_theme_color_override("font_disabled_color",Color("#526eb5"))
				var filled := StyleBoxFlat.new()
				filled.bg_color=Color.WHITE
				filled.set_corner_radius_all(2)
				c.add_theme_stylebox_override("disabled",filled)
			elif snapshot.cells.has(k):
				c.text="×2" if snapshot.bonus_cells.has(k) else ""
				if snapshot.bonus_cells.has(k):
					var bonus := StyleBoxFlat.new()
					bonus.bg_color=Color("ffe197")
					bonus.set_corner_radius_all(6)
					c.add_theme_stylebox_override("normal",bonus)
				if draft_id<0 and hints.has(k):
					c.text=str(hints[k]); c.add_theme_color_override("font_color",Color("#778b99")); c.add_theme_color_override("font_disabled_color",Color("#778b99"))
				elif draft_id<0 and pending_hint:
					c.add_theme_stylebox_override("normal",Style.cell_skin(Color("#d6eef4")))
				if draft_id>=0:
					c.text=snapshot.tiles[draft_id]; c.draft_index=draft_id
					var draft_color: Color=Style.GOLD if chosen==draft_id else Color("#b5eddf")
					c.add_theme_stylebox_override("normal",Style.panel(draft_color,draft_color.darkened(0.15),7))
					c.add_theme_color_override("font_color",Style.NAVY)
			else:
				c.add_theme_stylebox_override("disabled",Style.cell_skin(Color("#819bac")))
			c.tile_dropped.connect(_place)
			if clue_map.has(k): c.pressed.connect(show_online_clue.bind(c.tooltip_text.replace("\n"," • ")))
			else: c.pressed.connect(_click_cell.bind(k))
			c.drag_cancelled.connect(_cancel_drag); board_render_cache.put(grid,idx,signature,c)
	for i in Drafts.available(drafts,snapshot.tiles.size()):
		var b=Tile.new(); b.tile_index=i; b.text=snapshot.tiles[i]; b.custom_minimum_size=Vector2(70,52); Style.button(b,Color.WHITE,Style.NAVY,28,12)
		b.disabled=not mine or not retry_id.is_empty(); b.pressed.connect(_choose.bind(i)); b.drag_cancelled.connect(_cancel_drag); tray.add_child(b)
	confirm.text="▶ Мій хід" if waiting else ("Повторити хід" if not retry_id.is_empty() else "✓ Завершити хід")
	confirm.disabled=(not mine and not waiting) or not booster_request.is_empty()
	if waiting: clue_line.text="Натисніть «Мій хід», щоб почати відлік 60 секунд."
	render_online_boosters(mine)
	board_view.sync_minimum()

func _cancel_drag() -> void:
	chosen=-1
	_render.call_deferred()

func _choose(i: int) -> void:
	if not can_play_turn(): return
	if busy or not retry_id.is_empty() or not booster_request.is_empty(): return
	pending_hint=false
	chosen=-1 if chosen==i else i
	_render()
func _click_cell(k: String) -> void:
	if board_view.blocks_board_action(): return
	if busy or not retry_id.is_empty() or not booster_request.is_empty(): return
	if pending_hint:
		if snapshot.cells.has(k) and not snapshot.board.has(k) and not drafts.values().has(k):
			await use_online_booster("hint",k)
		return
	var occupant: int=Drafts.index_at(drafts,k)
	if chosen>=0:
		if chosen==occupant: chosen=-1; _render()
		else: _place(k,chosen)
	elif occupant>=0: chosen=occupant; _render()
func _return_tile(i: int) -> void:
	if not can_play_turn(): return
	if busy or not retry_id.is_empty() or not booster_request.is_empty(): return
	drafts.erase(i); chosen=-1; _render()
	await sync_turn_draft()
func _place(k: String, i: int) -> void:
	if not can_play_turn() or board_view.blocks_board_action(): return
	if busy or not retry_id.is_empty() or not booster_request.is_empty() or snapshot.get("turn_player")!=snapshot.get("you") or not snapshot.cells.has(k) or snapshot.board.has(k) or i<0 or i>=snapshot.tiles.size(): return
	pending_hint=false
	Drafts.move(drafts,i,k); chosen=-1; _render()
	await sync_turn_draft()
func _clear() -> void:
	if not can_play_turn(): return
	if busy or not retry_id.is_empty() or not booster_request.is_empty(): return
	pending_hint=false
	drafts.clear(); chosen=-1; _render()
	await sync_turn_draft()
func awaiting_my_start() -> bool:
	return snapshot.get("status")=="playing" and snapshot.get("turn_player")==snapshot.get("you") and snapshot.get("deadline")==null and bool(snapshot.get("manual_turn_start",false))

func can_play_turn() -> bool:
	return snapshot.get("status")=="playing" and snapshot.get("turn_player")==snapshot.get("you") and snapshot.get("deadline")!=null

func confirm_turn_action() -> void:
	if awaiting_my_start():
		if busy: return
		busy=true; confirm.disabled=true
		var id: String=match_id
		var r: Dictionary=await Network.start_turn(id,int(snapshot.turn_no))
		busy=false
		if id!=match_id: return
		if not r.ok:
			confirm.disabled=false; clue_line.text=integrity_error(str(r.error)); return
		clue_line.text="Натисніть на запитання"
		await _poll()
	else:
		await _submit()

func _submit(expire: bool=false) -> void:
	if busy or snapshot.is_empty() or snapshot.status!="playing" or snapshot.get("deadline")==null: return
	if not expire and (snapshot.turn_player!=snapshot.you or not booster_request.is_empty()): return
	if retry_id.is_empty():
		retry_id=_uuid(); retry_turn=int(snapshot.turn_no); retry_placements=[]
		if not expire:
			for i in drafts: retry_placements.append({"tile":i,"cell":drafts[i]})
	elif expire and not retry_placements.is_empty():
		# An authoritative snapshot still shows this turn expired. The server
		# serializes requests and rejects stale turns, so abandon the late draft.
		retry_id=_uuid(); retry_turn=int(snapshot.turn_no); retry_placements=[]
	busy=true
	var r: Dictionary=await Network.submit(match_id,retry_turn,retry_id,retry_placements)
	busy=false
	if not r.ok:
		message.text=r.error; message.show()
		if not Drafts.retryable(r): retry_id=""
		_render(); return
	retry_id=""; unsynced_draft={}; drafts.clear(); pending_hint=false; booster_request={}; fields.keep_drafts(match_id,drafts); await _poll()
func _uuid() -> String:
	var bytes: PackedByteArray=Crypto.new().generate_random_bytes(16)
	bytes[6]=(bytes[6]&15)|64; bytes[8]=(bytes[8]&63)|128
	var h: String=bytes.hex_encode()
	return "%s-%s-%s-%s-%s"%[h.substr(0,8),h.substr(8,4),h.substr(12,4),h.substr(16,4),h.substr(20,12)]

func _timestamp(value: String) -> int:
	if value.length()<19: return 0
	return Time.get_unix_time_from_datetime_string(value.substr(0,19))

func is_blitz_playing() -> bool:
	return snapshot.get("mode")=="blitz" and snapshot.get("status")=="playing"

func lock_quick_back() -> void:
	if quick_back_owned or not is_inside_tree(): return
	previous_quit_on_back=get_tree().quit_on_go_back
	get_tree().quit_on_go_back=false
	quick_back_owned=true

func _exit_tree() -> void:
	if quick_back_owned: get_tree().quit_on_go_back=previous_quit_on_back

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_PAUSED: blitz_foreground=false
	elif what==NOTIFICATION_APPLICATION_RESUMED:
		blitz_foreground=true
		if is_inside_tree() and (blitz_entry or is_blitz_playing()): _poll.call_deferred()
	elif what==NOTIFICATION_WM_GO_BACK_REQUEST and quick_back_owned and is_inside_tree():
		_go_home()

func _go_home() -> void:
	if is_blitz_playing():
		confirm_surrender()
		return
	if blitz_entry and not match_id.is_empty() and snapshot.get("status")!="finished":
		if snapshot.get("status")=="waiting" and not busy:
			await cancel_random()
			if match_id.is_empty(): get_tree().change_scene_to_file("res://Home.tscn")
		else:
			message.text="Дочекайтеся оновлення швидкої гри."
		return
	if not busy and not next_match_loading and purchase_request.is_empty() and booster_request.is_empty():
		if not unsynced_draft.is_empty() or not retry_id.is_empty():
			clue_line.text="Спочатку відновіть зв’язок та дочекайтеся збереження ходу."; return
		remember_current(); _save_match(); get_tree().change_scene_to_file("res://Home.tscn")

func show_online_clue(value: String) -> void:
	if not board_view.blocks_board_action(): clue_line.text=value

func refresh_online_account() -> void:
	if busy or not connected: return
	last_account_refresh=Time.get_ticks_msec()
	var scope: String=field_scope
	busy=true
	var r: Dictionary=await Network.account()
	busy=false
	if not is_inside_tree() or scope!=Network.account_scope(): return
	if not r.ok:
		account_line.text="Онлайн-баланс недоступний"; account_line.show(); return
	account_snapshot=r.data
	var amount: String="%d/5"%int(account_snapshot.fields)
	if int(account_snapshot.extra_fields)>0: amount+=" +%d"%int(account_snapshot.extra_fields)
	if str(account_snapshot.get("unlimited_until",""))!="<null>" and account_snapshot.get("unlimited_until")!=null and _timestamp(str(account_snapshot.unlimited_until))>_timestamp(str(account_snapshot.server_time)): amount="∞"
	account_line.text="Онлайн: %d KRO • Поля %s • Вільно %d • Elo %d"%[int(account_snapshot.coins),amount,int(account_snapshot.get("available_fields",0)),int(account_snapshot.get("rating",1000))]
	account_line.visible=not play_panel.visible
	update_match_header()
	online_shop_button.disabled=false
	if play_panel.visible and snapshot.has("tiles"): render_online_boosters(can_play_turn())
	if is_instance_valid(shop_overlay) and is_instance_valid(shop_status): shop_status.text="Онлайн-баланс: %d KRO"%int(account_snapshot.coins)

func discover_fields(select_first: bool=true) -> bool:
	if busy or not connected: return false
	busy=true
	var scope: String=field_scope
	var r: Dictionary=await Network.match_list()
	busy=false
	last_discovery=Time.get_ticks_msec()
	if not r.ok or not r.data is Array or scope.is_empty() or scope!=Network.account_scope(): return false
	for entry in r.data:
		if entry is Dictionary: opponent_names[str(entry.get("id",""))]=str(entry.get("opponent","Суперник"))
	fields.reconcile_list(r.data,match_id)
	if select_first and match_id.is_empty() and not fields.entries.is_empty():
		match_id=str(fields.entries.keys()[0]); room_code=str(fields.entries[match_id].code); room.text=room_code
	_save_match()
	return true

func find_random() -> void:
	if busy or not connected or is_blitz_playing() or not retry_id.is_empty() or not booster_request.is_empty(): return
	busy=true
	var r: Dictionary=await Network.find_match("blitz" if blitz_entry else "quick")
	busy=false
	if not r.ok: message.text=integrity_error(r.error); return
	remember_current()
	match_id=str(r.data.id); room_code=str(r.data.code); room.text=room_code
	fields.remember(match_id,room_code)
	snapshot={}; drafts={}; chosen=-1; pending_hint=false
	update_lobby(); _save_match()
	await _poll()

func cancel_random() -> void:
	if busy or not connected or snapshot.get("status")!="waiting": return
	busy=true
	var r: Dictionary=await Network.cancel_room(match_id)
	busy=false
	if not r.ok: message.text=r.error; await _poll(); return
	fields.entries.erase(match_id)
	match_id=""; room_code=""; room.text=""; snapshot={}; drafts={}; chosen=-1
	update_lobby(); _save_match()
	message.text="Кімнату закрито. Поле звільнено."

func render_online_boosters(mine: bool) -> void:
	_clear_children(booster_row); booster_buttons.clear()
	var stock: Dictionary=account_snapshot.get("stock",{})
	var names: Array=["Підказка","+15 с","Заміна","Супер"]
	for i in range(4):
		var id: String=Wallet.IDS[i]
		var b:=Button.new()
		Style.compact_booster(b,id,names[i],int(stock.get(id,0)),id=="hint" and pending_hint)
		b.disabled=not mine or account_snapshot.is_empty() or (bool(snapshot.get("booster_used",false)) and booster_request.is_empty()) or (not booster_request.is_empty() and booster_request.get("item")!=id)
		b.pressed.connect(online_booster_pressed.bind(id)); booster_row.add_child(b); booster_buttons[id]=b
		var plus:=Button.new(); b.add_child(plus); Style.compact_booster_plus(plus)
		plus.disabled=not mine or account_snapshot.is_empty() or not booster_request.is_empty()
		plus.pressed.connect(open_online_shop.bind(true))

func online_booster_pressed(id: String) -> void:
	if not can_play_turn(): return
	if not unsynced_draft.is_empty(): clue_line.text="Дочекайтеся збереження літер."; return
	if busy or not connected or not retry_id.is_empty() or is_instance_valid(shop_overlay): return
	if not booster_request.is_empty():
		if booster_request.get("item")==id: await use_online_booster(id,str(booster_request.get("target","")))
		return
	if bool(snapshot.get("booster_used",false)): return
	if int(account_snapshot.get("stock",{}).get(id,0))<=0:
		open_online_shop(true); return
	if id=="hint":
		pending_hint=not pending_hint; chosen=-1
		clue_line.text="Виберіть клітинку для підказки" if pending_hint else "Натисніть на запитання"
		_render(); return
	await use_online_booster(id,"")

func use_online_booster(id: String,target: String) -> void:
	if busy or not connected or not can_play_turn() or not unsynced_draft.is_empty(): return
	if booster_request.is_empty():
		var placed: Array=[]
		for i in drafts: placed.append({"tile":i,"cell":drafts[i]})
		booster_request={"id":_uuid(),"match":match_id,"turn":int(snapshot.turn_no),"item":id,"target":target,"drafts":placed}
	var req: Dictionary=booster_request
	if req.match!=match_id or req.turn!=int(snapshot.turn_no): booster_request={}; return
	busy=true
	var r: Dictionary=await Network.booster(req.match,req.turn,req.id,req.item,req.target,req.drafts)
	busy=false
	if not r.ok:
		if int(r.get("status",0))>=400 and int(r.get("status",0))<500:
			booster_request={}; pending_hint=false; clue_line.text=r.error
		else: clue_line.text="Немає зв'язку. Натисніть цей бустер ще раз."
		_render(); return
	booster_request={}; pending_hint=false
	var data: Dictionary=r.data
	account_snapshot.stock=data.stock
	snapshot.booster_used=true
	match id:
		"hint":
			var hints: Dictionary=snapshot.get("hints",{})
			hints[data.cell]=data.letter; snapshot.hints=hints
			clue_line.text="Підказка: "+str(data.letter)+" • поставте літеру самостійно" if snapshot.tiles.has(data.letter) else "Підказка: "+str(data.letter)+" • залишиться на полі"
		"time":
			snapshot.deadline=data.deadline; clue_line.text="Додано 15 секунд"
		"replace":
			snapshot.tiles=data.tiles; chosen=-1; clue_line.text="Літери замінено"
		"super":
			Drafts.move(drafts,int(data.tile),str(data.cell)); chosen=-1; clue_line.text="Суперпідказка розмістила літеру"
	fields.keep_drafts(match_id,drafts)
	_render()
	if id=="super": await sync_turn_draft()
	await _poll()

func open_online_shop(in_match: bool=false) -> void:
	if (is_blitz_playing() and not in_match) or busy or not connected or account_snapshot.is_empty() or is_instance_valid(shop_overlay): return
	if not in_match:
		remember_current(); _save_match()
		Network.online_shop_tab=0; Network.online_shop_return="res://Main.tscn"
		get_tree().change_scene_to_file("res://OnlineShop.tscn"); return
	if not can_play_turn(): return
	shop_match_only=true
	var dialog: Dictionary=Style.popup(self,450)
	shop_overlay=dialog.overlay
	shop_content=dialog.content
	shop_content.add_child(Style.heading("Магазин",25))
	shop_status=Style.heading("",18); shop_content.add_child(shop_status)
	var scroll:=ScrollContainer.new(); scroll.custom_minimum_size=Vector2(0,360); scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED; shop_content.add_child(scroll)
	var list:=VBoxContainer.new(); list.size_flags_horizontal=Control.SIZE_EXPAND_FILL; list.add_theme_constant_override("separation",5); scroll.add_child(list)
	shop_buttons.clear()
	for id in Wallet.IDS:
		add_online_offer(list,id,2 if in_match else 1,Wallet.NAMES[id],Wallet.price(id,2 if in_match else 1))
		if not in_match: add_online_offer(list,id,5,Wallet.NAMES[id],Wallet.price(id,5))
	if in_match:
		var ad_note:=Style.label("+1 бустер за добровільний перегляд реклами • після підключення",16)
		ad_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; list.add_child(ad_note)
		for id in Wallet.IDS:
			var ad:=Button.new(); ad.text="+1 "+str(Wallet.NAMES[id])+" • реклама"; ad.custom_minimum_size.y=46
			Style.button(ad,Color.WHITE,Style.NAVY,16); ad.disabled=true; list.add_child(ad)
	else:
		for qty in [1,3,5,10]: add_online_offer(list,"pack",qty,"Набір бустерів",int(Wallet.PACKS[qty]))
		add_online_offer(list,"field",1,"+1 поле",Wallet.FIELD_PRICE)
		add_online_offer(list,"unlimited_fields",1,"Безкінечні поля • 6 год",Wallet.FIELD_UNLIMITED_PRICE)
		list.add_child(Style.heading("Поповнення KRO",21))
		commerce_status=Style.label("Google Play Billing ще не підключено. Ціни орієнтовні.",15)
		commerce_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; list.add_child(commerce_status)
		for offer in commerce_catalog.get("products",Commerce.PRODUCTS):
			var coin_row:=HBoxContainer.new(); list.add_child(coin_row)
			coin_row.add_child(Style.art("coin",Vector2(38,38)))
			var amount:=Style.heading("%d KRO"%int(offer.coins),18); amount.size_flags_horizontal=Control.SIZE_EXPAND_FILL; coin_row.add_child(amount)
			var price:=Button.new(); price.text="~%d грн"%int(offer.proposed_uah); price.custom_minimum_size=Vector2(100,48)
			Style.button(price,Style.ORANGE,Color.WHITE,17); price.disabled=true; coin_row.add_child(price)
	var close:=add_button("Закрити",close_online_shop,shop_content)
	shop_buttons.append(close)
	shop_status.text="Онлайн-баланс: %d KRO"%int(account_snapshot.coins)
	board_view.interaction_blocked=func(): return is_instance_valid(shop_overlay) or is_instance_valid(surrender_overlay)

func add_online_offer(parent: VBoxContainer,id: String,qty: int,caption: String,cost: int) -> void:
	var row:=HBoxContainer.new(); parent.add_child(row)
	row.add_child(Style.art("gift" if id=="pack" else id,Vector2(36,36)))
	var name_label:=Style.label(caption+(" ×%d"%qty if id in Wallet.IDS or id=="pack" else ""),15)
	name_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(name_label)
	var b:=add_button("%d KRO"%cost,buy_online_offer.bind(id,qty),row,Style.ORANGE); b.custom_minimum_size.x=106
	shop_buttons.append(b)

func buy_online_offer(id: String,qty: int) -> void:
	if busy or not is_instance_valid(shop_overlay): return
	if not purchase_request.is_empty():
		if purchase_request.item!=id or purchase_request.qty!=qty:
			shop_status.text="Спочатку повторіть попередню покупку"; return
	else: purchase_request={"id":_uuid(),"item":id,"qty":qty}
	busy=true
	var r: Dictionary=await Network.purchase(purchase_request.id,id,qty)
	busy=false
	if not r.ok:
		if int(r.get("status",0))>=400 and int(r.get("status",0))<500: purchase_request={}
		shop_status.text=r.error if purchase_request.is_empty() else "Немає зв'язку. Повторіть ту саму покупку."
		return
	purchase_request={}
	account_snapshot.merge(r.data,true)
	await refresh_online_account()
	shop_status.text="Покупка вдала! • %d KRO"%int(account_snapshot.coins)

func close_online_shop() -> void:
	if busy or not purchase_request.is_empty(): return
	if is_instance_valid(shop_overlay): shop_overlay.hide(); shop_overlay.queue_free(); shop_overlay=null
	if snapshot.has("tiles"): _render()

func refresh_notifications() -> void:
	if busy or not connected: return
	last_notification_refresh=Time.get_ticks_msec()
	var scope: String=field_scope
	busy=true
	var r: Dictionary=await Network.notifications()
	busy=false
	if not is_inside_tree() or scope!=Network.account_scope() or not r.ok: return
	var count: int=Network.unread_count()
	bell_button.disabled=false
	Style.bell_count(bell_button,count)
	bell_button.tooltip_text="Сповіщення • %d непрочитаних"%count
func open_inbox() -> void:
	if is_blitz_playing() or busy or not connected or not unsynced_draft.is_empty() or not purchase_request.is_empty() or not booster_request.is_empty() or not retry_id.is_empty(): return
	remember_current(); _save_match()
	Network.hub_tab=4
	get_tree().change_scene_to_file("res://OnlineHub.tscn")

func integrity_error(value: String) -> String:
	match value:
		"NO_FREE_FIELDS": return "Усі поля зайняті. Завершіть матч, закрийте кімнату або поповніть запас у магазині."
		"NO_FIELDS": return "Немає полів. Дочекайтеся відновлення або поповніть запас."
		"RATING_RANGE": return "Рейтинг суперника поза діапазоном пошуку."
		"REQUEST_CONFLICT": return "Запит уже використано для іншої дії."
		"ROOM_ALREADY_STARTED": return "Матч уже розпочався."
		"TURN_NOT_STARTED": return "Спочатку натисніть «Мій хід»."
		"TURN_EXPIRED": return "Час ходу вичерпано."
		"SESSION_EXPIRED": return "24 години матчу минули."
	return value
func confirm_surrender() -> void:
	if busy or not connected or snapshot.get("status")!="playing" or not retry_id.is_empty() or not booster_request.is_empty() or is_instance_valid(shop_overlay) or is_instance_valid(surrender_overlay): return
	var popup: Dictionary=Style.popup(self)
	surrender_overlay=popup.overlay
	var col: VBoxContainer=popup.content
	col.add_child(Style.heading("Здатися?",28))
	var note:=Style.label("Це поразка незалежно від рахунку. Буде витрачено поле, якщо немає безкінечного режиму. Рейтингові бали зменшаться в рейтинговій грі.",18)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(note)
	var id: String=match_id
	add_button("Продовжити гру",close_surrender,col,Style.TEAL)
	add_button("Підтвердити поразку",surrender_match.bind(id),col,Style.ORANGE)
	board_view.interaction_blocked=func(): return is_instance_valid(shop_overlay) or is_instance_valid(surrender_overlay)
func close_surrender() -> void:
	if is_instance_valid(surrender_overlay): surrender_overlay.hide(); surrender_overlay.queue_free(); surrender_overlay=null
func surrender_match(id: String) -> void:
	if busy: return
	close_surrender()
	if match_id!=id or snapshot.get("status")!="playing": return
	busy=true
	var r: Dictionary=await Network.surrender(id)
	busy=false
	if not r.ok: message.text=integrity_error(r.error); return
	drafts.clear(); pending_hint=false; retry_id=""; unsynced_draft={}; booster_request={}
	await _poll()
	await refresh_online_account()

func refresh_commerce_catalog() -> void:
	if busy or not connected: return
	busy=true
	var r: Dictionary=await Network.commerce_catalog()
	busy=false
	if r.ok: commerce_catalog=r.data

func forget_field(id: String) -> void:
	fields.entries.erase(id)
	if id==match_id:
		match_id=""; room_code=""; room.text=""; snapshot={}; drafts={}; chosen=-1
		retry_id=""; pending_hint=false; booster_request={}
		title_line.text=""; _clear_children(grid); _clear_children(tray); confirm.disabled=true
		update_lobby()
		message.text="Кімната закрита або більше недоступна."
	_save_match()
func open_login() -> void:
	if is_blitz_playing() or busy: return
	Network.hub_tab=0
	get_tree().change_scene_to_file("res://OnlineHub.tscn")

func add_readable_clues(cell: Button,entries: Array) -> void:
	var face:=preload("res://clue_face.gd").new()
	cell.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left=1; face.offset_right=-1; face.offset_top=1; face.offset_bottom=-1
	face.setup(entries)

func decode_saved_drafts(placements: Array) -> Dictionary:
	return Drafts.decode(placements)

func sync_turn_draft() -> void:
	if busy or not can_play_turn(): return
	if not snapshot.has("saved_drafts"):
		clue_line.text="Автозбереження потребує оновлення сервера."
		return
	var placements: Array=[]
	for i in drafts: placements.append({"tile":i,"cell":drafts[i]})
	var id: String=match_id
	var scope: String=field_scope
	var turn: int=int(snapshot.turn_no)
	unsynced_draft={"match":id,"scope":scope,"turn":turn,"tiles":snapshot.tiles.duplicate(),"draft":drafts.duplicate(),"baseline":decode_saved_drafts(snapshot.get("saved_drafts",[]))}
	busy=true
	var r: Dictionary=await Network.save_turn_draft(id,turn,placements)
	busy=false
	if not is_inside_tree() or id!=match_id or scope!=Network.account_scope() or turn!=int(snapshot.get("turn_no",-1)): return
	if r.ok:
		snapshot.saved_drafts=placements
		unsynced_draft={}
		fields.keep_drafts(match_id,drafts)
		clue_line.text="Літери збережено"
	elif Drafts.retryable(r):
		fields.keep_drafts(match_id,drafts)
		clue_line.text="Літери збережено на екрані. Очікуємо зв’язок."
	else:
		unsynced_draft={}
		drafts=decode_saved_drafts(snapshot.get("saved_drafts",[]))
		chosen=-1
		_render()
		clue_line.text="Не вдалося зберегти літери: "+str(r.error)

func clock_text(seconds: int) -> String:
	return "%02d:%02d:%02d"%[int(seconds/3600.0),int(seconds/60.0)%60,seconds%60]

func _process(_delta: float) -> void:
	if is_instance_valid(next_match_button) and next_match_button.visible:
		next_match_button.disabled=not can_switch_next()
	if is_instance_valid(blitz_surrender_button) and blitz_surrender_button.visible:
		blitz_surrender_button.disabled=busy or not retry_id.is_empty() or not booster_request.is_empty() or is_instance_valid(shop_overlay) or is_instance_valid(surrender_overlay)
	if is_instance_valid(match_header) and play_panel.visible and snapshot.get("status")=="playing":
		update_header_clock()

func update_header_clock() -> void:
	var remaining: int=maxi(0,match_clock_seconds-int((Time.get_ticks_msec()-match_clock_started)/1000.0))
	var mine: bool=snapshot.get("turn_player")==snapshot.get("you")
	var waiting: bool=snapshot.get("deadline")==null
	match_header.set_clock(remaining,mine,not waiting,waiting)

func update_match_header() -> void:
	if not is_instance_valid(match_header) or snapshot.is_empty() or not snapshot.has("p1"): return
	var mine_first: bool=snapshot.p1==snapshot.get("you")
	var auth: Dictionary=Network.profile_snapshot().get("identity",{})
	var name_text: String=Network.profile_title(account_snapshot,auth)
	var opponent: String=str(opponent_names.get(match_id,"Суперник"))
	match_header.set_players(name_text,opponent,int(snapshot.get("score1" if mine_first else "score2",0)),int(snapshot.get("score2" if mine_first else "score1",0)),int(account_snapshot.get("avatar",0)))
	match_header.set_resources(int(account_snapshot.get("coins",0)),"%d/5"%int(account_snapshot.get("fields",5)))
	if snapshot.get("status")=="finished": match_header.set_clock(0,false,false)
	var photo_url: String=str(auth.get("photo",""))
	if not photo_url.is_empty() and header_photo_match!=photo_url:
		header_photo_match=photo_url
		load_header_photo.call_deferred(photo_url,Network.account_scope())

func load_header_photo(url: String,scope: String) -> void:
	var photo: Texture2D=await Network.get_profile_photo(url)
	if photo!=null and scope==Network.account_scope() and is_instance_valid(match_header):
		match_header.self_photo.texture=photo
	else: header_photo_match=""

func result_value(data: Dictionary,key: String,suffix: String="") -> String:
	var value: Variant=data.get(key)
	if value==null: return "—"
	if key=="average": return "%.1f"%float(value)
	if key=="delta": return "%+d"%int(value)
	return str(int(value))+suffix

func result_metric(parent: Container,left: String,caption: String,right: String) -> void:
	var panel:=PanelContainer.new(); panel.add_theme_stylebox_override("panel",Style.panel(Color("#f4fbff"),Color("#b9dce9"),12)); parent.add_child(panel)
	var row:=HBoxContainer.new(); panel.add_child(row)
	var a:=Style.heading(left,22); a.custom_minimum_size.x=90; row.add_child(a)
	var label:=Style.label(caption,16); label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(label)
	var b:=Style.heading(right,22); b.custom_minimum_size.x=90; row.add_child(b)

func load_match_result() -> void:
	if busy or match_id.is_empty(): return
	var id: String=match_id
	busy=true
	var r: Dictionary=await Network.match_result(id)
	busy=false
	if id!=match_id or snapshot.get("status")!="finished": return
	_clear_children(result_panel)
	result_loaded_id=id
	add_button("← Головне меню",_go_home,result_panel)
	if not r.ok:
		var error:=Style.label("Результат недоступний: "+str(r.error),18); error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; result_panel.add_child(error)
		add_button("Оновити",load_match_result,result_panel,Style.TEAL); return
	var data: Dictionary=r.data
	var own: Dictionary=data.get("own",{}); var rival: Dictionary=data.get("rival",{})
	var headline: String=str({"win":"Перемога!","loss":"Спробувати ще раз?","draw":"Нічия!"}.get(data.get("outcome"),"Матч завершено"))
	result_panel.add_child(Style.heading(headline,30))
	var scroll:=ScrollContainer.new(); Style.setup_scroll(scroll); result_panel.add_child(scroll)
	result_content=VBoxContainer.new(); result_content.size_flags_horizontal=Control.SIZE_EXPAND_FILL; result_content.add_theme_constant_override("separation",8); scroll.add_child(result_content)
	var players:=HBoxContainer.new(); result_content.add_child(players)
	for i in range(2):
		var player: Dictionary=own if i==0 else rival
		var col:=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(col)
		add_result_avatar(col,player,i,id)
		var name_label:=Style.heading(str(player.get("nickname","Гравець")),18); name_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(name_label)
		col.add_child(Style.heading(str(int(player.get("score",0))),36,Style.NAVY))
		if i==0: players.add_child(Style.heading("VS",25,Style.TEAL))
	result_metric(result_content,result_value(own,"rating"),"Рейтинг Elo",result_value(rival,"rating"))
	result_metric(result_content,result_value(own,"delta"),"Зміна рейтингу",result_value(rival,"delta"))
	result_metric(result_content,result_value(own,"average"),"Літер за хід",result_value(rival,"average"))
	result_metric(result_content,result_value(own,"full_percent","%"),"Ходи з усіма літерами",result_value(rival,"full_percent","%"))
	result_metric(result_content,result_value(own,"words"),"Розгадані слова",result_value(rival,"words"))
	result_metric(result_content,result_value(own,"letters"),"Правильні літери",result_value(rival,"letters"))
	result_metric(result_content,result_value(own,"best"),"Найбільше очок за хід",result_value(rival,"best"))
	if not data.get("detailed",false):
		var note:=Style.label("Для старих матчів детальні показники не зберігалися.",15); note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; result_content.add_child(note)
	result_status=Style.label("",17); result_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; result_panel.add_child(result_status)
	if snapshot.get("mode")=="blitz":
		rematch_button=add_button("Нова швидка гра",new_blitz_after_result,result_panel,Style.ORANGE)
	else:
		rematch_button=add_button("Реванш",request_rematch,result_panel,Style.ORANGE)
	rematch_button.custom_minimum_size.y=60

func new_blitz_after_result() -> void:
	if busy or snapshot.get("status")!="finished": return
	Network.open_blitz_mode=true; Network.open_random_mode=true
	Network.open_match_id=""; Network.open_match_code=""
	get_tree().change_scene_to_file("res://Main.tscn")

func request_rematch() -> void:
	if busy or match_id.is_empty(): return
	busy=true; rematch_button.disabled=true
	var r: Dictionary=await Network.rematch(match_id)
	busy=false
	if not r.ok:
		result_status.text=integrity_error(str(r.error)); rematch_button.disabled=false; return
	var state: String=str(r.data.get("status","pending"))
	result_status.text=str({"pending":"Запрошення на реванш надіслано. Очікуємо суперника.","accepted":"Реванш прийнято. Новий матч у списку ігор.","declined":"Суперник відхилив реванш.","cancelled":"Запрошення скасовано."}.get(state,state))
	rematch_button.text="Реванш запропоновано"

# Show the profile photo when available; distinguish players with initials if
# neither has selected a custom avatar. All image fetches are direct and bounded.
func add_result_avatar(parent: Container,player: Dictionary,side: int,id: String) -> void:
	var frame:=PanelContainer.new()
	frame.custom_minimum_size=Vector2(80,80)
	frame.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	frame.add_theme_stylebox_override("panel",Style.panel(Color("#d9f1fd") if side==0 else Color("#d6f4e8"),Color.WHITE,38))
	parent.add_child(frame)
	var avatar: int=clampi(int(player.get("avatar",0)),0,3)
	var name_text: String=str(player.get("nickname","Гравець")).strip_edges()
	var initials: String=""
	for word in name_text.split(" ",false):
		if not word.is_empty() and initials.length()<2: initials+=word.left(1).to_upper()
	if initials.is_empty(): initials="?"
	var picture:=Style.art("avatar"+str(avatar),Vector2(76,76))
	frame.add_child(picture)
	var fallback:=Style.heading(initials,30)
	frame.add_child(fallback)
	fallback.visible=avatar==0; picture.visible=avatar!=0
	var photo_url: String=str(player.get("photo",""))
	if side==0 and photo_url.is_empty(): photo_url=str(Network.profile_snapshot().get("identity",{}).get("photo",""))
	if preload("res://auth_identity.gd").allowed_photo(photo_url):
		load_result_photo.call_deferred(photo_url,picture,fallback,id,Network.account_scope())

func load_result_photo(url: String,picture: TextureRect,fallback: Label,id: String,scope: String) -> void:
	var identity=preload("res://auth_identity.gd")
	if scope.is_empty() or scope!=Network.account_scope() or not identity.allowed_photo(url): return
	var req:=HTTPRequest.new()
	req.timeout=8; req.max_redirects=0; req.body_size_limit=1048576; add_child(req)
	if req.request(url)!=OK:
		req.queue_free(); return
	var response: Array=await req.request_completed
	req.queue_free()
	if scope!=Network.account_scope() or id!=match_id or not is_instance_valid(picture) or not is_instance_valid(fallback): return
	if int(response[0])!=HTTPRequest.RESULT_SUCCESS or int(response[1])!=200: return
	var bytes: PackedByteArray=response[3]
	var image:=Image.new()
	var err: Error=image.load_jpg_from_buffer(bytes)
	if err!=OK: err=image.load_png_from_buffer(bytes)
	if err!=OK: err=image.load_webp_from_buffer(bytes)
	if err!=OK or image.is_empty() or image.get_width()>2048 or image.get_height()>2048: return
	var side: int=mini(image.get_width(),image.get_height())
	image=image.get_region(Rect2i((image.get_width()-side)/2,(image.get_height()-side)/2,side,side))
	image.resize(128,128,Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var dist: float=Vector2(x-63.5,y-63.5).length()
			if dist>62:
				var c: Color=image.get_pixel(x,y)
				c.a*=clampf(64.0-dist,0.0,1.0)
				image.set_pixel(x,y,c)
	picture.texture=ImageTexture.create_from_image(image)
	fallback.hide(); picture.show()

func ignore_next_input(node: Node) -> void:
	if node is Control: node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): ignore_next_input(child)

func can_switch_next() -> bool:
	return not is_blitz_playing() and not (blitz_entry and snapshot.get("status")!="finished") and connected and not busy and not next_match_loading and unsynced_draft.is_empty() and retry_id.is_empty() and booster_request.is_empty() and purchase_request.is_empty() and not is_instance_valid(shop_overlay) and not is_instance_valid(surrender_overlay) and not field_scope.is_empty() and field_scope==Network.account_scope()

func refresh_next_match() -> void:
	if not is_instance_valid(next_match_button): return
	var count: int=fields.due_count(match_id)
	next_match_button.visible=connected and snapshot.get("status")=="playing" and not is_blitz_playing()
	if is_instance_valid(blitz_surrender_button): blitz_surrender_button.visible=connected and is_blitz_playing()
	Style.update_game_shortcut(next_match_parts,count,next_match_loading)
	next_match_button.disabled=not can_switch_next()

func open_next_match() -> void:
	if not can_switch_next() or snapshot.get("status")!="playing": return
	if fields.due_count(match_id)==0:
		Network.home_modes_requested=true
		_go_home(); return
	var current: String=match_id
	var scope: String=field_scope
	next_match_loading=true; refresh_next_match()
	var ok: bool=await discover_fields(false)
	if not is_inside_tree(): return
	if not ok or scope!=Network.account_scope() or current!=match_id:
		next_match_loading=false; refresh_next_match()
		if current==match_id: clue_line.text="Не вдалося оновити матчі. Спробуйте ще раз."
		return
	# Recheck candidates on the server. Never switch into a stale opponent turn.
	for id in fields.due_ids(current):
		busy=true
		var r: Dictionary=await Network.state(id)
		busy=false
		if not is_inside_tree(): return
		if scope!=Network.account_scope() or current!=match_id: break
		if not r.ok:
			if r.get("error")=="ACCESS_DENIED": fields.entries.erase(id)
			continue
		if not r.data is Dictionary: continue
		var target: Dictionary=r.data
		fields.update_state(id,target)
		if not fields.is_my_turn(id): continue
		if not target.has("width") or not target.has("tiles"): continue
		await activate_next_match(id,target)
		next_match_loading=false; refresh_next_match()
		return
	next_match_loading=false; refresh_field_selector()
	clue_line.text="Інші ходи поки недоступні. Список оновлено."

func activate_next_match(id: String,state: Dictionary) -> void:
	if is_blitz_playing() or id==match_id or not fields.entries.has(id): return
	remember_current()
	pending_hint=false; chosen=-1; retry_id=""; retry_placements=[]; retry_turn=-1
	match_id=id; room_code=str(fields.entries[id].code); room.text=room_code
	snapshot={}; drafts={}; board_view.reset_view()
	clue_line.text="Натисніть на запитання"
	_clear_children(grid); _clear_children(tray); confirm.disabled=true
	# Same rendering path as normal polling. Does not call start_turn or submit a new move.
	await apply_polled_state(state)
	_save_match()
