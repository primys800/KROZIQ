extends VBoxContainer
const Style=preload("res://ui_style.gd")
var self_name: Label
var rival_name: Label
var self_score: Label
var rival_score: Label
var self_photo: TextureRect
var turn_label: Label
var turn_badge: PanelContainer
var clock: Control
var coins: Label
var fields: Label
var mode_title: Label

func setup(back_action: Callable) -> void:
	add_theme_constant_override("separation",5)
	var top:=HBoxContainer.new(); top.add_theme_constant_override("separation",5); add_child(top)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back); back.pressed.connect(back_action); top.add_child(back)
	mode_title=Style.heading("KROZIQ • ОНЛАЙН",23); mode_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; top.add_child(mode_title)
	coins=resource_chip(top,"coin","—",Color("#fff1bf"))
	fields=resource_chip(top,"field","—",Color("#e5f9fa"))
	var scores:=HBoxContainer.new(); scores.add_theme_constant_override("separation",5); add_child(scores)
	var own: Dictionary=player_card(scores,false)
	self_name=own.name_label; self_score=own.score; self_photo=own.photo
	clock=preload("res://round_clock.gd").new(); scores.add_child(clock)
	var rival: Dictionary=player_card(scores,true)
	rival_name=rival.name_label; rival_score=rival.score
	turn_badge=PanelContainer.new(); turn_badge.custom_minimum_size=Vector2(245,34); turn_badge.size_flags_horizontal=Control.SIZE_SHRINK_CENTER; add_child(turn_badge)
	turn_label=Style.heading("Очікуємо…",20); turn_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; turn_badge.add_child(turn_label)
	set_clock(60,true,true)

func resource_chip(parent: Container,icon: String,value: String,tint: Color) -> Label:
	var panel:=PanelContainer.new()
	var skin:=Style.panel(tint,Color.WHITE,13)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,3)
	panel.add_theme_stylebox_override("panel",skin); parent.add_child(panel)
	var row:=HBoxContainer.new(); row.alignment=BoxContainer.ALIGNMENT_CENTER; panel.add_child(row)
	row.add_child(Style.art(icon,Vector2(22,22)))
	var label:=Style.heading(value,17); row.add_child(label)
	return label

func player_card(parent: Container,right: bool) -> Dictionary:
	var panel:=PanelContainer.new(); panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var skin:=Style.panel(Color("#eff9ff"),Color.WHITE,19)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,5)
	panel.add_theme_stylebox_override("panel",skin); parent.add_child(panel)
	var row:=HBoxContainer.new(); panel.add_child(row)
	var photo:=Style.art("friends" if right else "avatar0",Vector2(53,53)); photo.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if not right: row.add_child(photo)
	var col:=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; col.alignment=BoxContainer.ALIGNMENT_CENTER; row.add_child(col)
	var name_label:=Style.heading("Суперник" if right else "Ви",16); name_label.clip_text=true; name_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS; col.add_child(name_label)
	var score_bg:=PanelContainer.new(); score_bg.add_theme_stylebox_override("panel",Style.panel(Color("#ffedac"),Color("#ffe6a0"),11)); col.add_child(score_bg)
	var score_row:=HBoxContainer.new(); score_row.alignment=BoxContainer.ALIGNMENT_CENTER; score_bg.add_child(score_row)
	score_row.add_child(Style.art("score_star",Vector2(23,23)))
	var score:=Style.heading("0",27); score_row.add_child(score)
	if right: row.add_child(photo)
	return {"name_label":name_label,"score":score,"photo":photo}

func set_players(own: String,rival: String,a: int,b: int,avatar: int) -> void:
	self_name.text=own; self_name.tooltip_text=own
	rival_name.text=rival; rival_name.tooltip_text=rival
	self_score.text=str(a); rival_score.text=str(b)
	if self_photo.texture==null or self_photo.texture==Style.texture("avatar0"):
		self_photo.texture=Style.texture("avatar"+str(clampi(avatar,0,3)))

func set_resources(balance: int,field_count: String) -> void:
	coins.text=str(balance); fields.text=field_count

func set_mode(blitz: bool) -> void:
	mode_title.text="ШВИДКА ГРА" if blitz else "KROZIQ • ОНЛАЙН"
	clock.set_duration(45 if blitz else 60)

func set_clock(seconds: int,mine: bool,playing: bool,waiting: bool=false) -> void:
	if clock.remaining!=seconds or clock.active!=playing: clock.update_time(seconds,playing)
	var label: String=("Ваш хід • натисніть «Мій хід»" if mine else "Суперник ще не почав хід") if waiting else (("Ваш хід" if mine else "Хід суперника")+" • %02d с"%seconds if playing else "Матч завершено")
	if turn_label.text==label: return
	turn_label.text=label
	var skin:=Style.panel(Color("#fff1b2") if mine and playing else Color("#e5eff5"),Color("#e6c16b") if mine and playing else Color("#9abccc"),13)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,3)
	turn_badge.add_theme_stylebox_override("panel",skin)
