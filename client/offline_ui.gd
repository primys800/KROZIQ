extends Control
const Style=preload("res://ui_style.gd")
const Model=preload("res://offline_game.gd")
const Tile=preload("res://tile.gd")
const Cell=preload("res://cell.gd")
const Drafts=preload("res://drafts.gd")
const Rack=preload("res://rack.gd")
const BoardView=preload("res://board_view.gd")
const BoardRenderCache=preload("res://board_render_cache.gd")
var board_render_cache=BoardRenderCache.new()
const REVIEW_SECONDS:=2.0
const CONFIRMED_COLOR:=Color("#f6f9fb")
var review_actor:=0
var visible_scores: Array[int]=[0,0]
var score_you: Label
var score_bot: Label
var cell_nodes: Dictionary={}
var difficulty:=1
var game=Model.new()
var stack: VBoxContainer
var grid: GridContainer
var board_view: Control
var tray: HBoxContainer
var reviewing:=false
var review_cells: Dictionary={}
var review_timer: Timer
var clock_line: Label
var round_clock: Control
var clue_line: Label
var feedback: Label
var submit_button: Button
var clear_button: Button
var drafts: Dictionary={}
var selected: int=-1
var seconds:=60
var turn_timer: Timer
var bot_timer: Timer
var booster_row: HBoxContainer
var helper_bar: HBoxContainer
var game_shortcut: Dictionary={}
var online_due: Array=[]
var due_scope: String=""
var due_busy: bool=false
var exit_target: String="home"
var next_online: Dictionary={}
var due_timer: Timer
var booster_used:=false
var coin_balance: Label
var booster_overlay: Control
var booster_offer_id: String=""
var booster_notice: Label
var booster_buy_button: Button
var booster_ad_button: Button
var booster_use_button: Button
var booster_buttons: Dictionary={}
var booster_plus: Dictionary={}
var hint_pending: bool=false
# Revealed letters are visual hints, not placements, and persist until filled.
var revealed_hints: Dictionary={}
var inspected_cell: String=""
var turn_badge: PanelContainer
var earned_coins: int=0
var field_loss: int=0
var field_label: Label
var match_started: int=0
var match_id: String=""
var match_saved:=false
var earned_xp: int=0
var old_level: int=1
var exit_overlay: Control
var match_stats: Dictionary={}
var profile_name: String="Гість"
func _ready() -> void:
	if not Wallet.can_start_field():
		go_home.call_deferred(); return
	start_match(); stack=Style.layout(self)
	stack.add_theme_constant_override("separation",5)
	var top:=HBoxContainer.new(); stack.add_child(top)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back); back.pressed.connect(confirm_exit); top.add_child(back)
	var name_label:=Style.heading("KROZIQ • БОТ",25)
	name_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL; top.add_child(name_label)
	var coin_panel:=PanelContainer.new(); coin_panel.custom_minimum_size.x=54; coin_panel.add_theme_stylebox_override("panel",Style.panel(Color("#fff1bf"),Color.WHITE,14)); top.add_child(coin_panel)
	var coin_row:=HBoxContainer.new(); coin_panel.add_child(coin_row)
	coin_row.add_child(Style.art("coin",Vector2(25,25)))
	coin_balance=Style.heading(str(Wallet.coins),17); coin_row.add_child(coin_balance)
	var field_panel:=PanelContainer.new()
	field_panel.add_theme_stylebox_override("panel",Style.panel(Color("#e5f9fa"),Color.WHITE,12)); top.add_child(field_panel)
	var field_row:=HBoxContainer.new(); field_panel.add_child(field_row)
	field_row.add_child(Style.art("field",Vector2(23,23)))
	field_label=Style.heading(Wallet.field_short(),16); field_row.add_child(field_label)
	var score_row:=HBoxContainer.new(); stack.add_child(score_row)
	score_you=player_card(score_row,profile_name,"avatar"+str(Profile.avatar),false)
	round_clock=preload("res://round_clock.gd").new(); score_row.add_child(round_clock)
	score_bot=player_card(score_row,"Бот","bot",true)
	clock_line=Style.heading("",20,Style.NAVY)
	turn_badge=PanelContainer.new(); turn_badge.custom_minimum_size=Vector2(245,34)
	turn_badge.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	turn_badge.add_theme_stylebox_override("panel",turn_skin(Color("#fff1b2"),Color("#e6c16b")))
	clock_line.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	stack.add_child(turn_badge); turn_badge.add_child(clock_line)
	clue_line=Style.label("Натисніть на запитання",18); clue_line.custom_minimum_size.y=36
	clue_line.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; stack.add_child(clue_line)
	board_view=BoardView.new()
	board_view.size_flags_vertical=Control.SIZE_EXPAND_FILL
	board_view.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stack.add_child(board_view)
	grid=GridContainer.new(); grid.columns=Model.WIDTH
	grid.add_theme_constant_override("h_separation",1); grid.add_theme_constant_override("v_separation",1)
	board_view.attach(grid)
	board_view.interaction_blocked=func(): return is_instance_valid(booster_overlay) or is_instance_valid(exit_overlay) or game.finished
	feedback=Style.label("Перетягніть літери або виберіть клітинку",18)
	feedback.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; feedback.custom_minimum_size.y=34; stack.add_child(feedback)
	helper_bar=HBoxContainer.new(); helper_bar.add_theme_constant_override("separation",5); stack.add_child(helper_bar)
	booster_row=HBoxContainer.new(); booster_row.size_flags_horizontal=Control.SIZE_EXPAND_FILL; booster_row.add_theme_constant_override("separation",3); helper_bar.add_child(booster_row)
	game_shortcut=Style.game_shortcut(); helper_bar.add_child(game_shortcut.button); game_shortcut.button.pressed.connect(choose_new_or_next)
	due_timer=Timer.new(); due_timer.wait_time=20; due_timer.timeout.connect(refresh_online_due); add_child(due_timer); due_timer.start()
	if Network.has_saved_session(): refresh_online_due.call_deferred()
	var buttons:=HBoxContainer.new(); buttons.add_theme_constant_override("separation",5); stack.add_child(buttons)
	clear_button=Button.new(); clear_button.text="↶"; clear_button.custom_minimum_size=Vector2(46,60)
	Style.button(clear_button,Color.WHITE,Style.NAVY,24,14); clear_button.pressed.connect(clear_drafts); buttons.add_child(clear_button)
	var rack_panel:=PanelContainer.new(); rack_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var rack_skin:=Style.panel(Color("#a8e5e9"),Color.WHITE,18)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: rack_skin.set_content_margin(side,4)
	rack_panel.add_theme_stylebox_override("panel",rack_skin); buttons.add_child(rack_panel)
	tray=Rack.new(); tray.add_theme_constant_override("separation",4); tray.alignment=BoxContainer.ALIGNMENT_CENTER
	tray.custom_minimum_size=Vector2(276,60); tray.mouse_filter=Control.MOUSE_FILTER_STOP; tray.tile_returned.connect(return_tile); rack_panel.add_child(tray)
	submit_button=Button.new(); submit_button.text="✓  Хід"; submit_button.custom_minimum_size=Vector2(134,60)
	Style.button(submit_button,Style.ORANGE,Color.WHITE,23,22)
	submit_button.tooltip_text="Підтвердити хід або пропустити"
	submit_button.pressed.connect(submit_turn); buttons.add_child(submit_button)
	turn_timer=Timer.new(); turn_timer.wait_time=1.0; turn_timer.timeout.connect(tick); add_child(turn_timer)
	bot_timer=Timer.new(); bot_timer.wait_time=1.0; bot_timer.one_shot=true; bot_timer.timeout.connect(bot_turn); add_child(bot_timer)
	review_timer=Timer.new(); review_timer.wait_time=REVIEW_SECONDS; review_timer.one_shot=true; review_timer.timeout.connect(finish_review); add_child(review_timer)
	turn_timer.start(); render()
func player_card(row: HBoxContainer,nickname: String,icon_id: String,right: bool) -> Label:
	var card:=PanelContainer.new()
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var skin:=Style.panel(Color("#eff9ff"),Color.WHITE,19)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,5)
	card.add_theme_stylebox_override("panel",skin)
	row.add_child(card)
	var body:=HBoxContainer.new(); card.add_child(body)
	if not right: body.add_child(Style.art(icon_id,Vector2(53,53)))
	var col:=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_child(col)
	var player_name:=Style.heading(nickname,17); player_name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; col.add_child(player_name)
	var score_bg:=PanelContainer.new(); score_bg.add_theme_stylebox_override("panel",Style.panel(Color("#ffedac"),Color("#ffe6a0"),11)); col.add_child(score_bg)
	var score_row:=HBoxContainer.new(); score_row.alignment=BoxContainer.ALIGNMENT_CENTER; score_bg.add_child(score_row)
	score_row.add_child(Style.art("score_star",Vector2(23,23)))
	var score:=Style.heading("",27,Style.NAVY); score_row.add_child(score)
	if right: body.add_child(Style.art(icon_id,Vector2(53,53)))
	return score
func clear_children(node: Node) -> void:
	for c in node.get_children(): node.remove_child(c); c.queue_free()
func render() -> void:
	clear_children(tray); cell_nodes.clear()
	board_render_cache.prepare(grid,match_id,Model.WIDTH*Model.HEIGHT)
	var mine: bool=game.player==0 and not game.finished and not reviewing
	tray.accepts_tiles=mine
	if not reviewing: visible_scores.assign(game.scores)
	update_score_labels()
	round_clock.update_time(seconds,mine)
	clock_line.text="Перевірка ходу…" if reviewing else ("Ваш хід • %02d с"%seconds if mine else ("Матч завершено" if game.finished else "Хід бота…"))
	turn_badge.add_theme_stylebox_override("panel",turn_skin(Color("#fff1b2") if mine else Color("#e5eff5"),Color("#e6c16b") if mine else Color("#9abccc")))
	for y in range(Model.HEIGHT):
		for x in range(Model.WIDTH):
			var k: String=game.cell(y,x)
			var idx: int=y*Model.WIDTH+x
			if game.clues.has(k):
				var signature: Array=["clue",game.clues[k]]
				if board_render_cache.reuse(grid,idx,signature)==null: board_render_cache.put(grid,idx,signature,clue_button(k,game.clues[k]))
				continue
			if not game.solution.has(k):
				if board_render_cache.reuse(grid,idx,["blank"])!=null: continue
				var blank:=Panel.new(); blank.name="Unused_"+k.replace(":","_"); blank.add_theme_stylebox_override("panel",Style.panel(Color("#819bac"),Color("#718b9d"),5)); blank.custom_minimum_size=Vector2(56,26)
				blank.size_flags_vertical=Control.SIZE_EXPAND_FILL; blank.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				blank.mouse_filter=Control.MOUSE_FILTER_IGNORE; board_render_cache.put(grid,idx,["blank"],blank); continue
			var draft_id: int=Drafts.index_at(drafts,k)
			var letter: String=str(game.hand[draft_id]) if draft_id>=0 else ""
			var signature: Array=["cell",mine,game.board.get(k),game.bonuses.has(k),draft_id,letter,selected==draft_id and draft_id>=0,revealed_hints.get(k),hint_pending,k==inspected_cell,review_cells.get(k) if reviewing else null]
			var reused: Control=board_render_cache.reuse(grid,idx,signature)
			if reused!=null:
				cell_nodes[k]=reused; continue
			var c=Cell.new()
			c.cell_id=k; c.custom_minimum_size=Vector2(56,26); c.text=""
			c.size_flags_vertical=Control.SIZE_EXPAND_FILL; c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var color: Color=Color("#cbecf5")
			if game.board.has(k):
				var placed: Dictionary=game.board[k]
				c.text=placed.letter; color=CONFIRMED_COLOR
			elif game.bonuses.has(k):
				c.text="×2"; color=Color("#ffda75")
			if draft_id>=0:
				c.text=game.hand[draft_id]; c.draft_index=draft_id
				color=Style.GOLD if selected==draft_id else Color("#b5eddf")
			var is_revealed: bool=revealed_hints.has(k) and not game.board.has(k) and draft_id<0
			if is_revealed: c.text=str(revealed_hints[k])
			elif hint_pending and mine and not game.board.has(k) and draft_id<0:
				color=Color("#d6eef4")
			if k==inspected_cell and mine and not game.board.has(k) and draft_id<0 and not is_revealed:
				color=Color("#d5e6ed")
			var font_size:=30
			if reviewing and review_cells.has(k):
				var mark: Dictionary=review_cells[k]
				c.text="%s\n%s"%[mark.letter,("+%d"%int(mark.points)) if mark.correct else "×"]
				color=Color("#90e6a5") if mark.correct else Color("#ff9696")
				font_size=15
			var ink: Color=Color("#778b99") if is_revealed and not (reviewing and review_cells.has(k)) else Color("#526eb5")
			Style.button(c,color,ink,font_size,7)
			c.add_theme_font_override("font",Style.title_font())
			c.add_theme_stylebox_override("normal",Style.cell_skin(color))
			c.add_theme_stylebox_override("hover",Style.cell_skin(color.lightened(0.12)))
			c.add_theme_stylebox_override("pressed",Style.cell_skin(color.darkened(0.07)))
			if game.bonuses.has(k) and not game.board.has(k) and draft_id<0 and not (reviewing and review_cells.has(k)) and not is_revealed:
				c.text=""; Style.icon_button(c,"bonus_star",30); c.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
			c.disabled=not mine or game.board.has(k)
			if c.disabled:
				c.add_theme_stylebox_override("disabled",Style.cell_skin(color))
				c.add_theme_color_override("font_disabled_color",ink)
			c.tile_dropped.connect(place); c.pressed.connect(cell_clicked.bind(k)); c.drag_cancelled.connect(cancel_drag); board_render_cache.put(grid,idx,signature,c)
			cell_nodes[k]=c
	if mine:
		for i in Drafts.available(drafts,game.hand.size()):
			var b=Tile.new()
			b.tile_index=i; b.text=game.hand[i]; b.custom_minimum_size=Vector2(50,56)
			Style.button(b,Style.GOLD if selected==i else Color("#f7fcff"),Style.NAVY,29,12)
			b.pressed.connect(select_tile.bind(i)); b.drag_cancelled.connect(cancel_drag); tray.add_child(b)
	else:
		var waiting:=Style.label("Результат ходу" if reviewing else ("Гра завершена" if game.finished else "Хід суперника…"),17)
		waiting.custom_minimum_size.y=56; tray.add_child(waiting)
	submit_button.disabled=not mine; clear_button.disabled=not mine
	render_boosters(mine)
	board_view.sync_minimum()

func render_boosters(mine: bool) -> void:
	clear_children(booster_row)
	booster_buttons.clear(); booster_plus.clear()
	if is_instance_valid(coin_balance): coin_balance.text=str(Wallet.coins)
	if is_instance_valid(field_label): field_label.text=Wallet.field_short()
	var short_names=["Підказка","+15 с","Заміна","Супер"]
	for i in range(4):
		var id: String=Wallet.IDS[i]
		var b:=Button.new()
		Style.compact_booster(b,id,short_names[i],int(Wallet.stock[id]),id=="hint" and hint_pending)
		b.disabled=not mine or booster_used
		b.focus_mode=Control.FOCUS_NONE
		if b.disabled:
			b.add_theme_stylebox_override("disabled",Style.glossy(Color("#e0edf5"),18))
			b.add_theme_color_override("font_disabled_color",Color("#54758d"))
		b.tooltip_text="Один бустер за хід" if booster_used else ("Виберіть клітинку" if id=="hint" and hint_pending else ("Поповнити запас" if int(Wallet.stock[id])==0 else "Використати бустер"))
		if id=="hint" and hint_pending: b.add_theme_stylebox_override("normal",Style.glossy(Color("#d5e6ed"),18))
		b.pressed.connect(on_booster_pressed.bind(id)); booster_row.add_child(b)
		booster_buttons[id]=b
		var plus:=Button.new(); b.add_child(plus); Style.compact_booster_plus(plus)
		plus.tooltip_text="Купити "+str(Wallet.NAMES[id])
		plus.disabled=not mine or game.finished
		plus.focus_mode=Control.FOCUS_NONE
		plus.pressed.connect(open_booster_offer.bind(id))
		booster_plus[id]=plus

func use_booster(id: String) -> void:
	if is_instance_valid(booster_overlay): return
	if reviewing or game.player!=0 or game.finished or booster_used: return
	if id=="hint":
		if int(Wallet.stock.hint)<=0: return
		if hint_pending:
			hint_pending=false; feedback.text="Вибір підказки скасовано"; render(); return
		selected=-1
		hint_pending=true
		if not inspected_cell.is_empty() and not revealed_hints.has(inspected_cell) and not game.reveal_letter(inspected_cell,drafts).is_empty():
			reveal_hint(inspected_cell); return
		feedback.text="Натисніть клітинку, літеру якої хочете відкрити"
		render(); return
	var tile_id: int=-1
	var target: String=""
	var updated: Array=[]
	if id=="super":
		for k in game.solution:
			if game.board.has(k) or drafts.values().has(k): continue
			for i in Drafts.available(drafts,game.hand.size()):
				if game.hand[i]==game.solution[k]: target=k; tile_id=i; break
			if not target.is_empty(): break
		if target.is_empty():
			feedback.text="Немає вільної клітинки для цієї літери"; return
	elif id=="replace":
		if Drafts.available(drafts,game.hand.size()).is_empty(): return
		updated=game.replacement_hand(drafts)
		if updated.is_empty() or updated==game.hand:
			feedback.text="Іншого набору зараз немає"; return
	elif id!="time": return
	if not Wallet.consume(id):
		feedback.text="Бустер недоступний"; return
	booster_used=true
	hint_pending=false
	match_stats.boosters+=1
	if id=="super":
		Drafts.move(drafts,tile_id,target); selected=-1
		feedback.text="Суперпідказка розмістила літеру"
	elif id=="replace":
		game.hand=updated; selected=-1
		feedback.text="Літери замінено"
	else:
		seconds+=15; feedback.text="Додано 15 секунд"
	render()

func update_score_labels() -> void:
	score_you.text="%d"%visible_scores[0]
	score_bot.text="%d"%visible_scores[1]

func cancel_drag() -> void:
	# Invalid drops do not change the draft map. Rebuild after the drag ends
	# to clear the native touch button's stuck pressed/hover state.
	if reviewing or game.finished: return
	selected=-1
	render.call_deferred()

func short_clue(value: String,arrow: String) -> String:
	var lines: Array[String]=[]
	var current: String=""
	for word in value.split(" ",false):
		if word.length()>9: word=word.substr(0,8)+"…"
		if current.is_empty(): current=word
		elif current.length()+word.length()+1<=9: current+=" "+word
		else:
			lines.append(current)
			current=word
	if not current.is_empty(): lines.append(current)
	if lines.size()>2:
		lines.resize(2)
		lines[1]=lines[1].substr(0,8)+"…"
	return "\n".join(lines)+"\n"+arrow
func show_clue(k: String) -> void:
	if board_view.blocks_board_action(): return
	var parts: Array[String]=[]
	for cl in game.clues[k]:
		parts.append(str(cl.arrow)+" "+str(cl.text))
	clue_line.text="  •  ".join(parts)
func select_tile(i: int) -> void:
	if reviewing or game.player!=0 or game.finished: return
	selected=-1 if selected==i else i
	hint_pending=false; inspected_cell=""
	Preferences.play_effect("tap"); render()
func cell_clicked(k: String) -> void:
	if board_view.blocks_board_action(): return
	if reviewing or game.player!=0 or game.finished: return
	if hint_pending:
		reveal_hint(k); return
	var occupant: int=Drafts.index_at(drafts,k)
	if selected>=0:
		if occupant==selected: selected=-1; render()
		else: place(k,selected)
	elif occupant>=0:
		selected=occupant; render()
	elif game.solution.has(k) and not game.board.has(k):
		inspected_cell=k; render()
func place(k: String,i: int) -> void:
	if board_view.blocks_board_action(): return
	if reviewing or game.player!=0 or game.finished or not game.solution.has(k) or game.board.has(k) or i<0 or i>=game.hand.size(): return
	# A drag or manual tile selection is required, even on a revealed cell.
	hint_pending=false; inspected_cell=""
	Drafts.move(drafts,i,k)
	selected=-1; Preferences.play_effect("tap"); Preferences.pulse(25); render()
func return_tile(i: int) -> void:
	if reviewing or game.player!=0 or game.finished: return
	drafts.erase(i); selected=-1; render()
func clear_drafts() -> void:
	if reviewing or game.player!=0 or game.finished: return
	drafts.clear(); cancel_hint_selection(); selected=-1; render()
func tick() -> void:
	if is_instance_valid(field_label): field_label.text=Wallet.field_short()
	if is_instance_valid(booster_overlay): return
	if reviewing or game.player!=0 or game.finished: return
	seconds=maxi(0,seconds-1); round_clock.update_time(seconds,true); clock_line.text="Ваш хід • %02d с"%seconds
	if seconds==0: submit_turn()
func submit_turn() -> void:
	if is_instance_valid(booster_overlay): return
	if reviewing or game.player!=0 or game.finished: return
	var result: Dictionary=game.submit(drafts)
	if not result.ok: return
	drafts.clear(); cancel_hint_selection(); selected=-1
	begin_review(result)
func bot_turn() -> void:
	if reviewing: return
	var result: Dictionary=game.bot_move()
	if not result.ok: return
	begin_review(result)
func begin_review(result: Dictionary) -> void:
	turn_timer.stop()
	reviewing=true; review_cells=result.review
	review_actor=int(result.actor)
	if review_actor==0:
		Preferences.play_effect("correct" if int(result.correct)>0 else ("wrong" if not result.review.is_empty() else "tap"))
		Preferences.pulse(45)
		match_stats.correct+=int(result.correct)
		match_stats.wrong+=result.review.size()-int(result.correct)
		match_stats.words+=int(result.words)
		for mark in result.review.values():
			if int(mark.points)==2: match_stats.doubles+=1
	visible_scores.assign(game.scores)
	visible_scores[review_actor]-=int(result.points)
	var who: String="Ви" if result.actor==0 else "Бот"
	var wrong: int=review_cells.size()-int(result.correct)
	feedback.text="%s: +%d • помилки: %d"%[who,result.points,wrong]
	if int(result.word_bonus)>0: feedback.text+=" • за слова +%d"%int(result.word_bonus)
	render()
	animate_review.call_deferred(result)
	review_timer.start()
func animate_review(result: Dictionary) -> void:
	await get_tree().process_frame
	if not reviewing: return
	var awards: Array=[]
	for k in review_cells:
		var mark: Dictionary=review_cells[k]
		if mark.correct: awards.append({"cell":k,"points":int(mark.points)})
	for w in result.get("word_awards",[]): awards.append(w)
	var count: int=awards.size()
	if count==0: return
	var interval: float=minf(0.15,0.65/maxi(1,count-1))
	for i in range(count):
		var award: Dictionary=awards[i]
		var k: String=award.cell
		if not cell_nodes.has(k): continue
		var target: Label=score_you if review_actor==0 else score_bot
		var origin: Vector2=cell_nodes[k].get_global_rect().get_center()-global_position
		var destination: Vector2=target.get_global_rect().get_center()-global_position
		var points: int=int(award.points)
		var pop:=Style.label("+%d"%points,26,Color("#136c3a"))
		pop.add_theme_color_override("font_outline_color",Color.WHITE)
		pop.add_theme_constant_override("outline_size",6)
		pop.mouse_filter=Control.MOUSE_FILTER_IGNORE
		pop.z_index=20; pop.custom_minimum_size=Vector2(68,36)
		add_child(pop); pop.size=Vector2(68,36); pop.position=origin-pop.size*0.5
		pop.modulate.a=0.0
		var flight:=create_tween()
		flight.tween_interval(0.32+i*interval)
		flight.tween_callback(show_flight.bind(pop))
		flight.tween_property(pop,"position",destination-pop.size*0.5,0.66).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		flight.parallel().tween_property(pop,"scale",Vector2(0.65,0.65),0.66)
		flight.tween_callback(credit_points.bind(review_actor,points))
		flight.tween_callback(pop.queue_free)
func show_flight(pop: Label) -> void:
	pop.modulate.a=1.0
func credit_points(actor: int,points: int) -> void:
	if not reviewing: return
	visible_scores[actor]+=points
	update_score_labels()
func finish_review() -> void:
	reviewing=false; review_cells.clear()
	visible_scores.assign(game.scores)
	if game.finished: show_result()
	elif game.player==1: bot_timer.start()
	else:
		seconds=60; booster_used=false; cancel_hint_selection(); turn_timer.start()
		if Preferences.enabled("notifications"):
			feedback.text="Ваш хід! Можна розміщувати літери."
			Preferences.play_effect("turn")
			Preferences.pulse(70)
	render()
func start_match() -> void:
	game.start(difficulty,-1,Profile.next_puzzle())
	match_started=Time.get_ticks_msec()
	match_id=Crypto.new().generate_random_bytes(16).hex_encode()
	match_saved=false; earned_xp=0; earned_coins=0; field_loss=0; old_level=Profile.level()
	revealed_hints.clear(); cancel_hint_selection()
	match_stats={"correct":0,"wrong":0,"words":0,"doubles":0,"boosters":0}
	profile_name=Profile.nickname

func save_match_stats() -> void:
	if not game.finished: return
	field_loss=Wallet.settle_field_loss(match_id,game.scores[0]<game.scores[1])
	if not match_saved:
		var row: Dictionary=match_stats.duplicate()
		row.merge({"id":match_id,"score":game.scores[0],"rival":game.scores[1],"level":difficulty,"puzzle":game.puzzle_index,"seconds":int((Time.get_ticks_msec()-match_started)/1000),"date":Time.get_date_string_from_system()})
		match_saved=Profile.record(row)
		if match_saved: earned_xp=Profile.match_xp(row)
	if match_saved:
		earned_coins=Wallet.settle_match(match_id,game.scores[0],game.finished)
		if is_instance_valid(coin_balance): coin_balance.text=str(Wallet.coins)

func show_result() -> void:
	turn_timer.stop()
	save_match_stats()
	var won: bool=game.scores[0]>game.scores[1]
	var tied: bool=game.scores[0]==game.scores[1]
	var headline: String="Перемога!" if won else ("Нічия!" if tied else "Переміг бот")
	Preferences.play_effect("win" if won else "tap")
	var overlay:=ColorRect.new()
	overlay.color=Color(0.06,0.20,0.32,0.64)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index=50; overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var center:=CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); overlay.add_child(center)
	var card:=PanelContainer.new(); card.custom_minimum_size.x=420
	var skin:=Style.panel(Color.WHITE,Color("#9fcfe6"),24)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,18)
	card.add_theme_stylebox_override("panel",skin); center.add_child(card)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",12); card.add_child(col)
	col.add_child(Style.heading("Результат матчу",27))
	col.add_child(Style.art("trophy" if won or tied else "bot",Vector2(140,130)))
	var ribbon:=PanelContainer.new(); ribbon.add_theme_stylebox_override("panel",Style.glossy(Style.ORANGE if won else Style.BLUE,18)); col.add_child(ribbon)
	ribbon.custom_minimum_size.y=64; ribbon.add_child(Style.heading(headline,36,Color.WHITE))
	var players:=HBoxContainer.new(); col.add_child(players)
	var left:=VBoxContainer.new(); left.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(left)
	left.add_child(Style.art("avatar"+str(Profile.avatar),Vector2(92,92)))
	var player_title:=Style.heading(profile_name,17); player_title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; left.add_child(player_title)
	left.add_child(Style.label("Переможець" if won else ("Нічия" if tied else "Поразка"),16,Style.TEAL if won else Style.NAVY))
	var score_box:=PanelContainer.new(); score_box.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	score_box.add_theme_stylebox_override("panel",Style.panel(Color("#e0f2fc"),Color.WHITE,16)); players.add_child(score_box)
	var result:=Style.heading("%d : %d"%[game.scores[0],game.scores[1]],32); score_box.add_child(result)
	var right:=VBoxContainer.new(); right.size_flags_horizontal=Control.SIZE_EXPAND_FILL; players.add_child(right)
	right.add_child(Style.art("bot",Vector2(92,92)))
	right.add_child(Style.heading("Бот",17))
	right.add_child(Style.label("Поразка" if won else ("Нічия" if tied else "Переможець"),16,Style.TEAL if not won and not tied else Style.NAVY))
	var stats_card:=PanelContainer.new(); stats_card.add_theme_stylebox_override("panel",Style.panel(Color("#eef8ff"),Color("#c5e2f1"),16)); col.add_child(stats_card)
	var stats:=VBoxContainer.new(); stats_card.add_child(stats)
	stats.add_child(Style.heading("Статистика матчу",23))
	stats.add_child(Style.label("Правильні літери    %d"%match_stats.correct,19))
	stats.add_child(Style.label("Завершені слова    %d"%match_stats.words,19))
	stats.add_child(Style.label("Точність    %.1f%%"%(100.0*match_stats.correct/maxi(1,match_stats.correct+match_stats.wrong)),19))
	if earned_xp>0:
		col.add_child(Style.heading("+%d XP • рівень %d"%[earned_xp,Profile.level()],22,Style.TEAL))
		if Profile.level()>old_level: col.add_child(Style.heading("Новий рівень!",23,Style.ORANGE))
	if earned_coins>0: col.add_child(Style.heading("+%d KRO на баланс"%earned_coins,22,Style.TEAL))
	var field_info: String=("−1 поле • " if field_loss==1 else ("Поля не списано • " if field_loss==0 else "Помилка збереження • "))+Wallet.field_status()
	var fields_note:=Style.label(field_info,17); fields_note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(fields_note)
	col.add_child(Style.label("Тренувальний матч • без рейтингу",16))
	var again:=Style.primary_button("Нова гра" if Wallet.can_start_field() else "Поповнити поля","play",74)
	again.pressed.connect(restart_from_result.bind(overlay)); col.add_child(again)
	var home:=Button.new(); home.text="До меню"; home.custom_minimum_size.y=54; Style.button(home)
	home.pressed.connect(go_home); col.add_child(home)
	overlay.modulate.a=0
	var fade:=create_tween(); fade.tween_property(overlay,"modulate:a",1.0,0.22)

func restart_from_result(overlay: Control) -> void:
	if not Wallet.can_start_field():
		Wallet.shop_initial_tab=3; get_tree().change_scene_to_file("res://Shop.tscn"); return
	overlay.hide(); overlay.queue_free()
	restart()

func restart() -> void:
	if not Wallet.can_start_field(): return
	reset_board_zoom()
	review_timer.stop(); bot_timer.stop(); reviewing=false; review_cells.clear()
	start_match(); drafts.clear(); booster_used=false; cancel_hint_selection(); selected=-1; seconds=60; feedback.text="Нова тренувальна гра"; turn_timer.start(); render()
func go_home() -> void:
	get_tree().change_scene_to_file("res://Home.tscn")

func confirm_exit() -> void:
	exit_target="home"; next_online={}
	show_exit_confirmation()

func show_exit_confirmation() -> void:
	if is_instance_valid(booster_overlay): close_booster_offer(); return
	if game.finished: navigate_after_training(); return
	if is_instance_valid(exit_overlay): return
	var dialog: Dictionary=Style.popup(self)
	exit_overlay=dialog.overlay
	var col: VBoxContainer=dialog.content
	col.add_child(Style.art("history",Vector2(80,80)))
	col.add_child(Style.heading("Вийти з матчу?",30))
	var detail:=Style.label("Вихід із незавершеного матчу — поразка. Буде списано 1 поле, якщо не діє безкінечний режим.",20)
	detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(detail)
	var buttons:=HBoxContainer.new(); col.add_child(buttons)
	var stay:=Button.new(); stay.text="Продовжити"; stay.custom_minimum_size.y=58; stay.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(stay,Style.TEAL,Color.WHITE,19); stay.pressed.connect(close_exit); buttons.add_child(stay)
	var leave:=Button.new(); leave.text="Вийти"; leave.custom_minimum_size.y=58; leave.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(leave,Color("#d55858"),Color.WHITE,20); leave.pressed.connect(abandon_match); buttons.add_child(leave)
func close_exit() -> void:
	if is_instance_valid(exit_overlay): exit_overlay.hide(); exit_overlay.queue_free()
	exit_overlay=null

func clue_button(k: String,entries: Array) -> Button:
	var q:=Button.new(); q.custom_minimum_size=Vector2(56,26)
	q.clip_contents=true
	q.size_flags_horizontal=Control.SIZE_EXPAND_FILL; q.size_flags_vertical=Control.SIZE_EXPAND_FILL
	Style.button(q,Color("#f5fbff"),Style.NAVY,10,5)
	q.add_theme_stylebox_override("normal",Style.cell_skin(Color("#f5fbff"),true))
	q.add_theme_stylebox_override("hover",Style.cell_skin(Color("#def6ff"),true))
	q.add_theme_stylebox_override("pressed",Style.cell_skin(Color("#b6e7ff"),true))
	var face:=preload("res://clue_face.gd").new()
	q.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left=1; face.offset_right=-1; face.offset_top=1; face.offset_bottom=-1
	face.setup(entries)
	var parts: Array[String]=[]
	for cl in entries: parts.append(str(cl.arrow)+" "+str(cl.text))
	q.tooltip_text="\n".join(parts)
	q.pressed.connect(show_clue.bind(k))
	return q

func on_booster_pressed(id: String) -> void:
	if int(Wallet.stock[id])==0: open_booster_offer(id)
	else: use_booster(id)
func open_booster_offer(id: String) -> void:
	if is_instance_valid(booster_overlay) or is_instance_valid(exit_overlay) or reviewing or game.finished or game.player!=0 or not Wallet.IDS.has(id): return
	booster_offer_id=id
	turn_timer.paused=true
	var dialog: Dictionary=Style.popup(self,420)
	booster_overlay=dialog.overlay
	var col: VBoxContainer=dialog.content
	col.add_child(Style.art(id,Vector2(92,92)))
	col.add_child(Style.heading(str(Wallet.NAMES[id]),28))
	col.add_child(Style.heading("Поповнити запас",22))
	booster_notice=Style.label("",19)
	booster_notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	col.add_child(booster_notice)
	booster_ad_button=Button.new()
	booster_ad_button.text="+1 за рекламу • скоро"
	booster_ad_button.custom_minimum_size.y=62
	Style.button(booster_ad_button,Color("#e0edf5"),Style.NAVY,19)
	booster_ad_button.disabled=true
	col.add_child(booster_ad_button)
	booster_buy_button=Button.new()
	booster_buy_button.custom_minimum_size.y=66
	Style.button(booster_buy_button,Style.ORANGE,Color.WHITE,23)
	Style.icon_button(booster_buy_button,"coin",30)
	booster_buy_button.pressed.connect(buy_match_boosters)
	col.add_child(booster_buy_button)
	booster_use_button=Button.new()
	booster_use_button.text="Використати зараз"
	booster_use_button.custom_minimum_size.y=58
	Style.button(booster_use_button,Style.TEAL,Color.WHITE,20)
	booster_use_button.pressed.connect(use_purchased_booster)
	col.add_child(booster_use_button)
	var note:=Style.label("У матчі можна використати один бустер за хід. Куплені залишаються в запасі.",16)
	note.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; col.add_child(note)
	var close:=Button.new(); close.text="До гри"; close.custom_minimum_size.y=54
	Style.button(close); close.pressed.connect(close_booster_offer); col.add_child(close)
	refresh_booster_offer()
func refresh_booster_offer(message: String="") -> void:
	if not is_instance_valid(booster_overlay): return
	var cost: int=Wallet.price(booster_offer_id,2)
	booster_buy_button.text="+2 за %d KRO"%cost
	booster_buy_button.disabled=Wallet.coins<cost
	booster_use_button.disabled=booster_used or int(Wallet.stock[booster_offer_id])<=0
	booster_use_button.text="Наступного ходу" if booster_used else "Використати зараз"
	var balance_text: String="У запасі: ×%d   •   Баланс: %d KRO"%[Wallet.stock[booster_offer_id],Wallet.coins]
	if Wallet.coins<cost: balance_text+="\nНе вистачає %d KRO"%(cost-Wallet.coins)
	booster_notice.text=(message+"\n" if not message.is_empty() else "")+balance_text
func buy_match_boosters() -> void:
	if not is_instance_valid(booster_overlay) or booster_offer_id.is_empty(): return
	if Wallet.buy(booster_offer_id,2):
		Preferences.play_effect("correct"); Preferences.pulse(40)
		render()
		refresh_booster_offer("Покупка вдала! +2")
	else:
		refresh_booster_offer("Покупку не завершено.")
func use_purchased_booster() -> void:
	if not is_instance_valid(booster_overlay) or booster_used or booster_offer_id.is_empty() or int(Wallet.stock[booster_offer_id])<=0: return
	var id: String=booster_offer_id
	close_booster_offer()
	use_booster(id)
func close_booster_offer() -> void:
	if not is_instance_valid(booster_overlay): return
	booster_overlay.hide(); booster_overlay.queue_free(); booster_overlay=null
	booster_offer_id=""
	turn_timer.paused=false
	render()

func cancel_hint_selection() -> void:
	hint_pending=false; inspected_cell=""
func reveal_hint(k: String) -> void:
	if not hint_pending or booster_used or reviewing or game.player!=0 or game.finished: return
	var letter: String=game.reveal_letter(k,drafts)
	if letter.is_empty() or revealed_hints.has(k):
		feedback.text="Виберіть іншу порожню клітинку"; return
	if not Wallet.consume("hint"):
		cancel_hint_selection(); feedback.text="Бустер недоступний"; render(); return
	revealed_hints[k]=letter
	cancel_hint_selection()
	selected=-1; booster_used=true; match_stats.boosters+=1
	var in_rack: bool=false
	for i in Drafts.available(drafts,game.hand.size()):
		if game.hand[i]==letter: in_rack=true; break
	feedback.text="Підказка: %s • поставте літеру самостійно"%letter if in_rack else "Підказка: %s • немає серед літер, залишиться на полі"%letter
	render()
func turn_skin(tint: Color,edge: Color) -> StyleBoxFlat:
	var skin:=Style.panel(tint,edge,13)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: skin.set_content_margin(side,3)
	skin.shadow_size=2; skin.shadow_offset=Vector2(0,2)
	return skin

func reset_board_zoom() -> void:
	board_view.reset_view()

func abandon_match() -> void:
	if not game.finished:
		var spent: int=Wallet.settle_field_loss(match_id,true)
		if spent<0:
			feedback.text="Не вдалося зберегти результат"; close_exit(); return
	navigate_after_training()

func refresh_online_due() -> void:
	if due_busy or not is_instance_valid(helper_bar): return
	if not Network.has_saved_session():
		online_due=[]; due_scope=""; Style.update_game_shortcut(game_shortcut,0); return
	due_busy=true
	var session: Dictionary=await Network.resume_session()
	if not is_inside_tree(): return
	var scope: String=Network.account_scope()
	if not session.ok or scope.is_empty():
		due_busy=false; online_due=[]; due_scope=""; Style.update_game_shortcut(game_shortcut,0); return
	var r: Dictionary=await Network.match_list()
	if not is_inside_tree(): return
	due_busy=false
	if scope!=Network.account_scope() or not r.ok or not r.data is Array:
		online_due=[]; due_scope=""; Style.update_game_shortcut(game_shortcut,0); return
	online_due=[]
	for row in r.data:
		if row is Dictionary and row.get("status")=="playing" and row.get("you")!=null and row.get("you")==row.get("turn_player"): online_due.append(row)
	due_scope=scope; Style.update_game_shortcut(game_shortcut,online_due.size())

func choose_new_or_next() -> void:
	if reviewing or is_instance_valid(booster_overlay) or is_instance_valid(exit_overlay) or due_busy: return
	exit_target="modes"; next_online={}
	if not online_due.is_empty() and not due_scope.is_empty() and due_scope==Network.account_scope():
		# Verify again before asking to leave the local game.
		due_busy=true
		Style.update_game_shortcut(game_shortcut,online_due.size(),true)
		var candidates: Array=online_due.duplicate(true)
		for row in candidates:
			var r: Dictionary=await Network.state(str(row.id))
			if not is_inside_tree(): return
			if due_scope!=Network.account_scope(): break
			if r.ok and r.data is Dictionary and r.data.get("status")=="playing" and r.data.get("you")!=null and r.data.get("you")==r.data.get("turn_player"):
				next_online=row; exit_target="online"; break
		due_busy=false
		Style.update_game_shortcut(game_shortcut,online_due.size())
		if exit_target!="online":
			await refresh_online_due()
			return
	# The existing confirmation is required for unfinished bot games.
	show_exit_confirmation()

func navigate_after_training() -> void:
	if exit_target=="online" and not next_online.is_empty() and due_scope==Network.account_scope():
		Network.open_match_id=str(next_online.id); Network.open_match_code=str(next_online.get("code",""))
		get_tree().change_scene_to_file("res://Main.tscn"); return
	if exit_target=="modes": Network.home_modes_requested=true
	go_home()
