extends Control
const Tile = preload("res://tile.gd")
const Cell = preload("res://cell.gd")
const Drafts = preload("res://drafts.gd")
const Rack = preload("res://rack.gd")
const Style = preload("res://ui_style.gd")
const ActiveFields=preload("res://active_fields.gd")
const BoardView=preload("res://board_view.gd")
var root: VBoxContainer
var message: Label
var url: LineEdit
var key: LineEdit
var room: LineEdit
var grid: GridContainer
var tray: HBoxContainer
var title_line: Label
var confirm: Button
var match_id := ""
var room_code := ""
var snapshot: Dictionary = {}
var drafts: Dictionary = {} # tile index -> cell id
var chosen: int = -1
var busy := false
var retry_id := ""
var retry_placements: Array = []
var retry_turn := -1
var timer: Timer
var connection_panel: PanelContainer
var lobby_panel: PanelContainer
var play_panel: VBoxContainer
var room_label: Label
var opponent_label: Label
var config_button: Button
var fields=ActiveFields.new()
var field_selector: OptionButton
var field_alert: Label
var field_bar: HBoxContainer
var new_field_button: Button
var field_ids: Array[String]=[]
var field_scope: String=""
var background_cursor: int=0
var connected: bool=false
var mode_select: OptionButton
var account_line: Label
var account_snapshot: Dictionary={}
var header_brand: Control
var header_title: Label
var board_view: Control
var clue_line: Label
var last_discovery: int=0

func _ready() -> void:
	root=Style.layout(self,true)
	header_brand=Style.brand(Vector2(280,82)); root.add_child(header_brand)
	add_button("← Головне меню",_go_home)
	header_title=Style.heading("Приватна кімната",28); root.add_child(header_title)
	connection_panel=PanelContainer.new()
	connection_panel.add_theme_stylebox_override("panel",Style.panel(Color.WHITE,Color("#b9d9ed"),18))
	root.add_child(connection_panel)
	var connection:=VBoxContainer.new(); connection_panel.add_child(connection)
	connection.add_child(Style.label("Налаштування тестового сервера",21))
	url=LineEdit.new(); url.placeholder_text="HTTPS URL проєкту Supabase"; url.custom_minimum_size.y=48; Style.input_field(url); connection.add_child(url)
	key=LineEdit.new(); key.placeholder_text="Публічний publishable / anon key"; key.custom_minimum_size.y=48; Style.input_field(key); connection.add_child(key)
	var login:=add_button("Підключитися як гість",_sign_in,connection,Style.TEAL)
	config_button=add_button("Налаштування сервера",toggle_connection)
	field_bar=HBoxContainer.new(); root.add_child(field_bar)
	field_bar.add_child(Style.art("field",Vector2(32,32)))
	field_selector=OptionButton.new(); field_selector.size_flags_horizontal=Control.SIZE_EXPAND_FILL; field_selector.custom_minimum_size.y=44
	Style.button(field_selector,Color.WHITE,Style.NAVY,16); field_bar.add_child(field_selector)
	field_selector.item_selected.connect(switch_field)
	field_alert=Style.heading("",17,Style.TEAL); field_bar.add_child(field_alert)
	new_field_button=add_button("+ Матч",new_field,field_bar,Style.TEAL)
	field_bar.hide()
	account_line=Style.label("",16); account_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; root.add_child(account_line); account_line.hide()
	lobby_panel=PanelContainer.new()
	var skin:=Style.panel(Color("#f2faff"),Color.WHITE,22)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,12)
	lobby_panel.add_theme_stylebox_override("panel",skin); root.add_child(lobby_panel)
	var lobby:=VBoxContainer.new(); lobby_panel.add_child(lobby)
	lobby.add_child(Style.art("friends",Vector2(78,78)))
	lobby.add_child(Style.label("Код кімнати",20))
	var code_row:=HBoxContainer.new(); lobby.add_child(code_row)
	room_label=Style.label("— — —",30); room_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; code_row.add_child(room_label)
	var copy_button:=add_button("Копіювати",copy_code,code_row); copy_button.custom_minimum_size.x=130
	lobby.add_child(Style.label("Поділися кодом із другом",18))
	var players:=HBoxContainer.new(); lobby.add_child(players)
	var me:=VBoxContainer.new(); me.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(me)
	me.add_child(Style.art("avatar"+str(Profile.avatar),Vector2(65,65)))
	me.add_child(Style.label("Ви",20))
	var other:=VBoxContainer.new(); other.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(other)
	other.add_child(Style.art("friends",Vector2(65,65)))
	opponent_label=Style.label("Очікуємо друга",17); other.add_child(opponent_label)
	mode_select=OptionButton.new(); mode_select.custom_minimum_size.y=46
	Style.button(mode_select,Color.WHITE,Style.NAVY,18)
	mode_select.add_item("Швидка • 60 секунд",0); mode_select.add_item("Звичайна • 24 години",1)
	lobby.add_child(mode_select)
	add_button("Створити кімнату",_create,lobby,Style.ORANGE)
	room=LineEdit.new(); room.placeholder_text="Введіть код друга"; room.custom_minimum_size.y=50; Style.input_field(room); lobby.add_child(room)
	add_button("Приєднатися",_join,lobby,Style.TEAL)
	message=Style.label("Для онлайн потрібен тестовий сервер.",18)
	message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; root.add_child(message)
	play_panel=VBoxContainer.new(); play_panel.size_flags_vertical=Control.SIZE_EXPAND_FILL; root.add_child(play_panel)
	title_line=Style.label("",23); play_panel.add_child(title_line)
	clue_line=Style.label("Натисніть на запитання",16); clue_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; clue_line.custom_minimum_size.y=32; play_panel.add_child(clue_line)
	board_view=BoardView.new(); board_view.size_flags_vertical=Control.SIZE_EXPAND_FILL; play_panel.add_child(board_view)
	grid=GridContainer.new(); grid.add_theme_constant_override("h_separation",2); grid.add_theme_constant_override("v_separation",2); board_view.attach(grid)
	tray=Rack.new(); tray.custom_minimum_size.y=64; tray.mouse_filter=Control.MOUSE_FILTER_STOP; tray.tile_returned.connect(_return_tile); play_panel.add_child(tray)
	confirm=add_button("Підтвердити / пропустити",_submit,play_panel,Style.ORANGE); confirm.disabled=true
	add_button("Повернути літери",_clear,play_panel)
	play_panel.hide()
	timer=Timer.new(); timer.wait_time=2.5; timer.timeout.connect(_poll); add_child(timer); timer.start()
	var saved: Dictionary=Network.saved_config()
	if not saved.is_empty():
		url.text=saved.url; key.text=saved.key
		connection_panel.hide()
		_sign_in.call_deferred()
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
	var status: String=str(snapshot.get("status",""))
	var playing: bool=status=="playing" or status=="finished"
	lobby_panel.visible=not playing
	config_button.visible=not playing
	play_panel.visible=playing
	header_brand.visible=not playing; header_title.visible=not playing
	if playing: connection_panel.hide()
	opponent_label.text="Друг приєднався" if playing else "Очікуємо друга"

func _sign_in() -> void:
	if busy: return
	busy=true
	connected=false; account_snapshot={}; account_line.hide(); field_bar.hide()
	Network.configure(url.text,key.text)
	var r: Dictionary=await Network.sign_in()
	busy=false
	message.text="Гостьова сесія активна" if r.ok else r.error
	if r.ok:
		connected=true; field_scope=Network.account_scope(); fields.entries.clear()
		connection_panel.hide()
		match_id=""; snapshot={}; drafts={}; retry_id=""; title_line.text=""; _clear_children(grid); _clear_children(tray); confirm.disabled=true
		room_code=""; update_lobby()
		load_fields()
		await refresh_online_account()
		await discover_fields()
		field_bar.show()
		refresh_field_selector()
		if not match_id.is_empty(): await _poll()

func _create() -> void:
	if busy: return
	if not connected: message.text="Спочатку підключіться до сервера"; return
	busy=true
	var r: Dictionary=await Network.create_room("daily" if mode_select.selected==1 else "quick")
	busy=false
	if not r.ok: message.text=r.error; return
	remember_current()
	match_id=str(r.data.id); room_code=str(r.data.code); room.text=room_code
	fields.remember(match_id,room_code)
	snapshot={}; drafts={}; retry_id=""
	message.text="Код кімнати: "+room_code
	update_lobby()
	_save_match()
	await _poll()

func _join() -> void:
	if busy: return
	if not connected: message.text="Спочатку підключіться до сервера"; return
	busy=true
	var r: Dictionary=await Network.join_room(room.text)
	busy=false
	if not r.ok: message.text=r.error; return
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
	if not is_instance_valid(field_selector): return
	var due: int=fields.due_count(match_id)
	field_alert.text="! %d"%due if due>0 else ""
	field_alert.tooltip_text="Інші поля, де настав ваш хід"
	if field_selector.get_popup().visible: return
	field_selector.clear(); field_ids.clear()
	field_selector.add_item("Вибрати поле")
	field_ids.append("")
	var current_index: int=0
	for id in fields.entries:
		var mode: String="24 год" if fields.entries[id].state.get("mode")=="daily" else "60 с"
		var label_text: String=str(fields.entries[id].code)+" • "+mode+" • "+fields.status_text(id)
		if fields.is_my_turn(id): label_text="! "+label_text
		field_selector.add_item(label_text); field_ids.append(id)
		if id==match_id: current_index=field_ids.size()-1
	field_selector.select(current_index)
	new_field_button.disabled=not retry_id.is_empty()

func new_field() -> void:
	if busy or not retry_id.is_empty(): return
	remember_current()
	match_id=""; room_code=""; room.text=""; snapshot={}; drafts={}; chosen=-1
	retry_id=""; title_line.text=""; _clear_children(grid); _clear_children(tray); confirm.disabled=true
	update_lobby(); _save_match()
	message.text="Створіть нову кімнату або введіть код друга."

func switch_field(index: int) -> void:
	if busy or not retry_id.is_empty():
		refresh_field_selector(); return
	if index<=0 or index>=field_ids.size(): return
	var id: String=field_ids[index]
	if id==match_id or not fields.entries.has(id): return
	remember_current()
	match_id=id; room_code=str(fields.entries[id].code); room.text=room_code
	board_view.reset_view()
	snapshot=fields.entries[id].state.duplicate(true)
	drafts=fields.entries[id].drafts.duplicate(); chosen=-1; retry_id=""
	_clear_children(grid); _clear_children(tray); confirm.disabled=true
	update_lobby()
	_save_match()
	await _poll()

func poll_other_field() -> void:
	if busy or not connected: return
	var ids: Array=[]
	for id in fields.entries:
		if id!=match_id and fields.entries[id].state.get("status")!="finished": ids.append(id)
	if ids.is_empty(): return
	background_cursor=background_cursor%ids.size()
	var id: String=ids[background_cursor]
	background_cursor+=1
	busy=true
	var r: Dictionary=await Network.state(id)
	if r.ok:
		var state: Dictionary=r.data
		if state.get("status")=="playing" and _timestamp(str(state.get("server_time")))>=_timestamp(str(state.get("deadline"))):
			await Network.submit(id,int(state.turn_no),_uuid(),[])
			r=await Network.state(id)
		if r.ok: fields.update_state(id,r.data)
	busy=false
	refresh_field_selector()

func _poll() -> void:
	if busy or not connected: return
	if Time.get_ticks_msec()-last_discovery>=15000:
		await discover_fields(false)
		await refresh_online_account()
	if match_id.is_empty(): await poll_other_field(); return
	busy=true
	var r: Dictionary=await Network.state(match_id)
	busy=false
	if not r.ok: message.text=r.error; return
	var s: Dictionary=r.data
	var changed: bool=s.get("turn_no")!=snapshot.get("turn_no") or s.get("status")!=snapshot.get("status")
	if changed:
		drafts.clear(); chosen=-1; retry_id=""
	snapshot=s
	fields.remember(match_id,room_code); fields.update_state(match_id,snapshot)
	refresh_field_selector()
	update_lobby()
	message.text="Кімната: "+room_code
	var mine: bool=s.turn_player==s.you and s.status=="playing"
	title_line.text="%s : %s   •   %s" % [s.score1,s.score2,"Ваш хід" if mine else ("Матч завершено" if s.status=="finished" else ("Очікуємо друга" if s.status=="waiting" else "Хід суперника"))]
	if changed or grid.get_child_count()==0: _render()
	if changed and s.status=="finished": await refresh_online_account()
	if s.status=="playing":
		var remaining: int=maxi(0, _timestamp(str(s.deadline))-_timestamp(str(s.server_time)))
		title_line.text += "  •  %02d:%02d:%02d"%[int(remaining/3600),int(remaining/60)%60,remaining%60] if s.get("mode")=="daily" else "  •  %02d с"%remaining
	# Only the server deadline is authoritative. An empty request advances an expired turn.
	if s.status=="playing" and _timestamp(str(s.server_time))>=_timestamp(str(s.deadline)):
		drafts.clear(); await _submit(true)
	else: await poll_other_field()

func _clear_children(n: Node) -> void:
	for c in n.get_children(): n.remove_child(c); c.queue_free()

func _render() -> void:
	_clear_children(grid); _clear_children(tray)
	if snapshot.is_empty(): return
	grid.columns=int(snapshot.width)
	var mine: bool=snapshot.status=="playing" and snapshot.turn_player==snapshot.you
	tray.accepts_tiles=mine and retry_id.is_empty()
	var clue_map: Dictionary={}
	for clue in snapshot.clues:
		if not clue_map.has(clue.cell): clue_map[clue.cell]=[]
		clue_map[clue.cell].append(clue.text+(" ↓" if clue.direction=="down" else " →"))
	for y in range(int(snapshot.height)):
		for x in range(int(snapshot.width)):
			var k: String="%d:%d"%[y,x]
			var c=Cell.new(); c.cell_id=k; c.custom_minimum_size=Vector2(48,26); c.size_flags_horizontal=Control.SIZE_EXPAND_FILL; c.size_flags_vertical=Control.SIZE_EXPAND_FILL; Style.button(c,Color("#e8f8ff"),Color.BLACK,22,7)
			c.disabled=not mine or not snapshot.cells.has(k) or snapshot.board.has(k) or not retry_id.is_empty()
			if clue_map.has(k):
				c.disabled=false
				var clue_text: String="\n".join(PackedStringArray(clue_map[k]))
				c.text=clue_text; c.add_theme_font_size_override("font_size",8); c.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; c.tooltip_text=clue_text
				c.add_theme_stylebox_override("normal",Style.cell_skin(Color("#f5fbff"),true))
			elif snapshot.board.has(k):
				c.text=snapshot.board[k].letter
				c.add_theme_color_override("font_disabled_color", Color.BLACK)
				var filled := StyleBoxFlat.new()
				filled.bg_color=Color("#f6f9fb")
				filled.set_corner_radius_all(6)
				c.add_theme_stylebox_override("disabled",filled)
			elif snapshot.cells.has(k):
				c.text="×2" if snapshot.bonus_cells.has(k) else ""
				if snapshot.bonus_cells.has(k):
					var bonus := StyleBoxFlat.new()
					bonus.bg_color=Color("ffe197")
					bonus.set_corner_radius_all(6)
					c.add_theme_stylebox_override("normal",bonus)
				var draft_id: int=Drafts.index_at(drafts,k)
				if draft_id>=0:
					c.text=snapshot.tiles[draft_id]; c.draft_index=draft_id
					var draft_color: Color=Style.GOLD if chosen==draft_id else Color("#b5eddf")
					c.add_theme_stylebox_override("normal",Style.panel(draft_color,draft_color.darkened(0.15),7))
					c.add_theme_color_override("font_color",Style.NAVY)
			else: c.modulate=Color("8da9bc")
			c.tile_dropped.connect(_place)
			if clue_map.has(k): c.pressed.connect(show_online_clue.bind(" • ".join(PackedStringArray(clue_map[k]))))
			else: c.pressed.connect(_click_cell.bind(k))
			c.drag_cancelled.connect(_cancel_drag); grid.add_child(c)
	for i in Drafts.available(drafts,snapshot.tiles.size()):
		var b=Tile.new(); b.tile_index=i; b.text=snapshot.tiles[i]; b.custom_minimum_size=Vector2(70,52); Style.button(b,Color.WHITE,Style.NAVY,28,12)
		b.disabled=not mine or not retry_id.is_empty(); b.pressed.connect(_choose.bind(i)); b.drag_cancelled.connect(_cancel_drag); tray.add_child(b)
	confirm.disabled=not mine
	board_view.sync_minimum()

func _cancel_drag() -> void:
	chosen=-1
	_render.call_deferred()

func _choose(i: int) -> void:
	if busy or not retry_id.is_empty(): return
	chosen=-1 if chosen==i else i
	_render()
func _click_cell(k: String) -> void:
	if board_view.blocks_board_action(): return
	if busy or not retry_id.is_empty(): return
	var occupant: int=Drafts.index_at(drafts,k)
	if chosen>=0:
		if chosen==occupant: chosen=-1; _render()
		else: _place(k,chosen)
	elif occupant>=0: chosen=occupant; _render()
func _return_tile(i: int) -> void:
	if busy or not retry_id.is_empty(): return
	drafts.erase(i); chosen=-1; _render()
func _place(k: String, i: int) -> void:
	if board_view.blocks_board_action(): return
	if busy or not retry_id.is_empty() or snapshot.get("turn_player")!=snapshot.get("you") or not snapshot.cells.has(k) or snapshot.board.has(k) or i<0 or i>=snapshot.tiles.size(): return
	Drafts.move(drafts,i,k); chosen=-1; _render()
func _clear() -> void:
	if busy or not retry_id.is_empty(): return
	drafts.clear(); chosen=-1; _render()
func _submit(expire: bool=false) -> void:
	if busy or snapshot.is_empty() or snapshot.status!="playing": return
	if not expire and snapshot.turn_player!=snapshot.you: return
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
		message.text=r.error
		if int(r.get("status",0))>=400 and int(r.get("status",0))<500: retry_id=""
		return
	retry_id=""; drafts.clear(); fields.keep_drafts(match_id,drafts); await _poll()
func _uuid() -> String:
	var bytes: PackedByteArray=Crypto.new().generate_random_bytes(16)
	bytes[6]=(bytes[6]&15)|64; bytes[8]=(bytes[8]&63)|128
	var h: String=bytes.hex_encode()
	return "%s-%s-%s-%s-%s"%[h.substr(0,8),h.substr(8,4),h.substr(12,4),h.substr(16,4),h.substr(20,12)]

func _timestamp(value: String) -> int:
	return Time.get_unix_time_from_datetime_string(value.substr(0,19))

func _go_home() -> void:
	if not busy:
		remember_current(); _save_match(); get_tree().change_scene_to_file("res://Home.tscn")

func show_online_clue(value: String) -> void:
	if not board_view.blocks_board_action(): clue_line.text=value

func refresh_online_account() -> void:
	if busy or not connected: return
	busy=true
	var r: Dictionary=await Network.account()
	busy=false
	if not r.ok:
		account_line.text="Онлайн-баланс недоступний"; account_line.show(); return
	account_snapshot=r.data
	var amount: String="%d/5"%int(account_snapshot.fields)
	if int(account_snapshot.extra_fields)>0: amount+=" +%d"%int(account_snapshot.extra_fields)
	if str(account_snapshot.get("unlimited_until",""))!="<null>" and account_snapshot.get("unlimited_until")!=null and _timestamp(str(account_snapshot.unlimited_until))>_timestamp(str(account_snapshot.server_time)): amount="∞"
	account_line.text="Онлайн: %d KRO • Поля %s • Рівень %d"%[int(account_snapshot.coins),amount,int(account_snapshot.level)]
	account_line.show()

func discover_fields(select_first: bool=true) -> void:
	if busy or not connected: return
	busy=true
	var r: Dictionary=await Network.my_matches()
	busy=false
	last_discovery=Time.get_ticks_msec()
	if not r.ok: return
	for entry in r.data:
		var id: String=str(entry.id)
		fields.remember(id,str(entry.code))
		# List rows contain no board or hand. Retain a full state on the same turn,
		# otherwise clear stale drafts and let the next poll fetch a fresh board.
		var old: Dictionary=fields.entries[id].state
		if old.get("turn_no")==entry.get("turn_no") and old.get("status")==entry.get("status"):
			old.merge(entry,true)
			fields.update_state(id,old)
		else: fields.update_state(id,entry)
	if select_first and match_id.is_empty() and not fields.entries.is_empty():
		match_id=str(fields.entries.keys()[0]); room_code=str(fields.entries[match_id].code); room.text=room_code
	_save_match()
