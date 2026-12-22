extends RefCounted
const NAVY := Color("#14365a")
const TEAL := Color("#13aa9c")
const BLUE := Color("#40a9dc")
const GOLD := Color("#f8b437")
const ORANGE := Color("#f58b12")
const PALE := Color("#e0f3fc")
static func panel(color: Color,edge: Color,radius: int=16) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=color; s.border_color=edge
	s.set_border_width_all(2); s.set_corner_radius_all(radius)
	s.shadow_color=Color(0.16,0.47,0.66,0.20); s.shadow_size=4; s.shadow_offset=Vector2(0,3)
	return s
static var texture_cache: Dictionary={}
static func texture(id: String) -> Texture2D:
	match id:
		"avatar0": return preload("res://art/ui/avatar_ref.webp")
		"bot": return preload("res://art/ui/bot_ref.webp")
		"friends_duel": return preload("res://art/ui/friends_ref.webp")
	return load("res://art/ui/"+id+".svg") as Texture2D
static func art(id: String,dimensions: Vector2) -> TextureRect:
	var t:=TextureRect.new()
	t.texture=texture(id)
	t.custom_minimum_size=dimensions
	t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return t
static func icon_button(b: Button,id: String,icon_width: int=38) -> void:
	b.icon=texture(id)
	b.expand_icon=true
	b.add_theme_constant_override("icon_max_width",icon_width)
	b.add_theme_constant_override("h_separation",8)
static func glossy(color: Color,radius: int) -> StyleBoxTexture:
	var r: int=clampi(radius,10,40)
	var key: String=color.to_html()+":"+str(r)
	if texture_cache.has(key): return texture_cache[key]
	var image:=Image.new()
	var top: String=(Color("#ffcb4e") if color==ORANGE else color.lightened(0.65)).to_html(false)
	var bottom: String=(Color("#ff7909") if color==ORANGE else color.darkened(0.055)).to_html(false)
	var edge: String=color.darkened(0.19).to_html(false)
	var shadow: String=Color("#78b6d4").to_html(false)
	var source: String='<svg xmlns="http://www.w3.org/2000/svg" width="160" height="100"><defs><linearGradient id="g" x1="0%%" y1="0%%" x2="0%%" y2="100%%"><stop stop-color="#%s"/><stop offset=".48" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs><rect x="3" y="9" width="154" height="86" rx="%d" fill="#%s" opacity=".22"/><rect x="2" y="5" width="156" height="87" rx="%d" fill="#%s" opacity=".30"/><rect x="2" y="1" width="156" height="88" rx="%d" fill="url(#g)" stroke="#%s" stroke-width="2"/><rect x="4" y="3" width="152" height="84" rx="%d" fill="none" stroke="white" stroke-opacity=".92" stroke-width="2.8"/><path d="M49 7H111" stroke="white" stroke-width="2.2" opacity=".65" stroke-linecap="round"/></svg>'%[top,color.to_html(false),bottom,r,shadow,r,edge,r,edge,r-2]
	if image.load_svg_from_string(source)!=OK: return StyleBoxTexture.new()
	var s:=StyleBoxTexture.new()
	s.texture=ImageTexture.create_from_image(image)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]:
		s.set_texture_margin(side,float(r+6))
		s.set_content_margin(side,5.0)
	# The painted face ends above its drop shadow; center content in that face.
	s.set_content_margin(SIDE_TOP,3.0); s.set_content_margin(SIDE_BOTTOM,9.0)
	texture_cache[key]=s
	return s
static func button(b: Button,color: Color=Color.WHITE,ink: Color=NAVY,font: int=22,radius: int=16) -> void:
	if radius>=10:
		b.add_theme_stylebox_override("normal",glossy(color,radius))
		b.add_theme_stylebox_override("hover",glossy(color.lightened(0.08),radius))
		b.add_theme_stylebox_override("pressed",glossy(color.darkened(0.12),radius))
	else:
		b.add_theme_stylebox_override("normal",panel(color,color.darkened(0.15),radius))
		b.add_theme_stylebox_override("hover",panel(color.lightened(0.08),color.darkened(0.15),radius))
		b.add_theme_stylebox_override("pressed",panel(color.darkened(0.12),color.darkened(0.22),radius))
	b.add_theme_stylebox_override("disabled",panel(Color("#d9e5eb"),Color("#bfd1da"),radius))
	b.add_theme_color_override("font_color",ink); b.add_theme_color_override("font_hover_color",ink)
	b.add_theme_color_override("font_pressed_color",ink); b.add_theme_color_override("font_disabled_color",Color("#70879a"))
	# Touch focus and hover+pressed must preserve the same contrast as normal state.
	b.add_theme_color_override("font_focus_color",ink); b.add_theme_color_override("font_hover_pressed_color",ink)
	b.add_theme_font_size_override("font_size",font)
	if font>=18: b.add_theme_font_override("font",title_font())
static func label(value: String,size: int=22,color: Color=NAVY) -> Label:
	var l:=Label.new()
	l.text=value; l.add_theme_font_size_override("font_size",size); l.add_theme_color_override("font_color",color)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return l
static func layout(screen: Control,scenic: bool=false) -> VBoxContainer:
	var bg:=TextureRect.new()
	bg.texture=preload("res://art/ui/landscape.svg") if scenic else preload("res://art/ui/game_bg.svg")
	bg.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode=TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE; screen.add_child(bg)
	var margin:=MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,14)
	screen.add_child(margin)
	var stack:=VBoxContainer.new(); stack.add_theme_constant_override("separation",8); margin.add_child(stack)
	stack.modulate.a=0.0
	var fade:=screen.create_tween()
	fade.tween_property(stack,"modulate:a",1.0,0.18)
	return stack

static func brand(dimensions: Vector2) -> Control:
	var root:=Control.new()
	root.custom_minimum_size=dimensions
	root.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mark:=art("brand",Vector2.ZERO)
	root.add_child(mark); mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var subtitle:=label("Crossword Battle",int(dimensions.y*0.155),Color.WHITE)
	root.add_child(subtitle)
	subtitle.set_anchor(SIDE_LEFT,0.0); subtitle.set_anchor(SIDE_RIGHT,1.0)
	subtitle.set_anchor(SIDE_TOP,0.68); subtitle.set_anchor(SIDE_BOTTOM,0.89)
	subtitle.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	subtitle.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return root

static func input_field(field: LineEdit) -> void:
	field.custom_minimum_size.y=maxf(48,field.custom_minimum_size.y)
	var skin:=panel(Color("#f5fbff"),Color("#9fcce6"),15)
	skin.content_margin_left=14; skin.content_margin_right=14
	skin.content_margin_top=8; skin.content_margin_bottom=8
	field.add_theme_stylebox_override("normal",skin)
	field.add_theme_stylebox_override("focus",panel(Color("#ffffff"),TEAL,15))
	field.add_theme_color_override("font_color",NAVY)
	field.add_theme_color_override("font_placeholder_color",Color("#54718d"))
	field.add_theme_color_override("caret_color",NAVY)
	field.add_theme_font_size_override("font_size",20)
static func popup(screen: Control,width: float=410.0) -> Dictionary:
	var shade:=ColorRect.new()
	shade.color=Color(0.05,0.18,0.30,0.63); shade.z_index=60
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	screen.add_child(shade); shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new(); shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card:=PanelContainer.new()
	card.custom_minimum_size.x=minf(width,maxf(240.0,screen.size.x-36.0))
	var skin:=panel(Color.WHITE,Color("#b0d9ef"),24)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,18)
	card.add_theme_stylebox_override("panel",skin); center.add_child(card)
	var col:=VBoxContainer.new(); col.add_theme_constant_override("separation",12); card.add_child(col)
	shade.modulate.a=0.0
	var fade:=screen.create_tween(); fade.tween_property(shade,"modulate:a",1.0,0.18)
	return {"overlay":shade,"content":col}

static func counter_badge(button: Button,count: int) -> void:
	var badge:=PanelContainer.new()
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var skin:=panel(Color("#ffd64b"),Color.WHITE,13)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,2)
	badge.add_theme_stylebox_override("panel",skin)
	button.add_child(badge)
	badge.set_anchor(SIDE_LEFT,1.0); badge.set_anchor(SIDE_RIGHT,1.0)
	badge.offset_left=-29; badge.offset_right=-2; badge.offset_top=1; badge.offset_bottom=27
	var number:=label(str(count),15,Color("#49330e"))
	number.mouse_filter=Control.MOUSE_FILTER_IGNORE
	badge.add_child(number)

static var bold_font: FontVariation
static func title_font() -> FontVariation:
	if bold_font==null:
		bold_font=FontVariation.new()
		bold_font.base_font=ThemeDB.fallback_font
		bold_font.variation_embolden=0.65
	return bold_font
static func heading(value: String,font_size: int=24,color: Color=NAVY) -> Label:
	var l:=label(value,font_size,color)
	l.add_theme_font_override("font",title_font())
	return l

static func primary_button(value: String,icon_id: String,height: int=94) -> Button:
	var b:=Button.new()
	b.custom_minimum_size.y=height
	button(b,ORANGE,Color.WHITE,30,40)
	b.tooltip_text=value
	var center:=CenterContainer.new()
	b.add_child(center); center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var row:=HBoxContainer.new(); row.mouse_filter=Control.MOUSE_FILTER_IGNORE; row.add_theme_constant_override("separation",12); center.add_child(row)
	row.add_child(art(icon_id,Vector2(48,48)))
	var title:=heading(value,34,Color.WHITE)
	title.add_theme_color_override("font_shadow_color",Color("#bc570b"))
	title.add_theme_constant_override("shadow_offset_y",2)
	title.mouse_filter=Control.MOUSE_FILTER_IGNORE; row.add_child(title)
	return b

static var cell_cache: Dictionary={}
static func cell_skin(tint: Color,clue: bool=false) -> StyleBoxFlat:
	var key:=tint.to_html()+str(clue)
	if cell_cache.has(key): return cell_cache[key]
	var skin:=StyleBoxFlat.new()
	skin.bg_color=tint
	skin.border_color=Color("#9dcedf") if not clue else Color("#ffffff")
	if tint==Color("#ffda75"): skin.border_color=Color("#e7b83c")
	elif tint!=Color("#cbecf5") and not clue: skin.border_color=tint.darkened(0.14)
	skin.set_border_width_all(1)
	skin.border_width_bottom=1
	skin.set_corner_radius_all(2)
	skin.shadow_size=0
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,2)
	cell_cache[key]=skin
	return skin

static func setup_scroll(scroll: ScrollContainer) -> void:
	scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	scroll.scroll_deadzone=12
	scroll.follow_focus=false
	var bar:=scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x=8
	bar.add_theme_stylebox_override("scroll",panel(Color("#d4edf7"),Color("#d4edf7"),4))
	bar.add_theme_stylebox_override("grabber",panel(Color("#6eb6cf"),Color("#6eb6cf"),4))
static func touch_scroll_content(node: Node) -> void:
	if node is BaseButton:
		node.mouse_filter=Control.MOUSE_FILTER_PASS
		node.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
		node.focus_mode=Control.FOCUS_NONE
	elif node is LineEdit:
		node.mouse_filter=Control.MOUSE_FILTER_PASS
	elif node is Control:
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): touch_scroll_content(child)
static func settings_switch(value: bool) -> CheckButton:
	var b:=CheckButton.new()
	b.custom_minimum_size=Vector2(76,48)
	b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var on:=preload("res://art/ui/switch_on.svg")
	var off:=preload("res://art/ui/switch_off.svg")
	b.add_theme_icon_override("checked",on)
	b.add_theme_icon_override("unchecked",off)
	b.add_theme_icon_override("checked_disabled",on)
	b.add_theme_icon_override("unchecked_disabled",off)
	b.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover",StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed",StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover_pressed",StyleBoxEmpty.new())
	b.set_pressed_no_signal(value)
	return b

static func progress_bar(value: int,target: int) -> ProgressBar:
	var bar:=ProgressBar.new()
	bar.max_value=maxi(1,target); bar.value=clampi(value,0,target)
	bar.custom_minimum_size.y=19; bar.show_percentage=false
	bar.add_theme_stylebox_override("background",panel(Color("#dcecf5"),Color.WHITE,10))
	bar.add_theme_stylebox_override("fill",glossy(TEAL,10))
	return bar

static func compact_booster(b: Button,id: String,caption: String,count: int,selected: bool=false) -> void:
	b.text=caption
	b.custom_minimum_size=Vector2(0,58); b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	button(b,Color("#d5e6ed") if selected else Color("#f1f9ff"),NAVY,12,13)
	icon_button(b,id,27)
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER; b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("h_separation",1)
	var badge:=PanelContainer.new(); badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var skin:=panel(Color("#ffd64b"),Color.WHITE,10)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,1)
	badge.add_theme_stylebox_override("panel",skin); b.add_child(badge)
	badge.set_anchor(SIDE_LEFT,1.0); badge.set_anchor(SIDE_RIGHT,1.0)
	badge.offset_left=-22; badge.offset_right=-1; badge.offset_top=0; badge.offset_bottom=21
	var n:=label(str(count),12,Color("#49330e")); n.mouse_filter=Control.MOUSE_FILTER_IGNORE; badge.add_child(n)

static func compact_booster_plus(b: Button) -> void:
	b.text="+"; b.custom_minimum_size=Vector2(22,22)
	button(b,TEAL,Color.WHITE,15,8)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	b.offset_left=1; b.offset_top=0; b.offset_right=23; b.offset_bottom=22
	b.focus_mode=Control.FOCUS_NONE

static func game_shortcut() -> Dictionary:
	var b:=Button.new(); b.custom_minimum_size=Vector2(144,58); b.size_flags_vertical=Control.SIZE_FILL
	button(b,TEAL,Color.WHITE,15,22)
	# Use a dedicated single-line layout with room for the icon and badge.
	# The visual contents are centered in the painted face, above its shadow.
	var m:=MarginContainer.new(); b.add_child(m); m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.offset_left=9; m.offset_right=-9; m.offset_top=4; m.offset_bottom=-10
	for side in ["left","right","top","bottom"]: m.add_theme_constant_override("margin_"+side,0)
	var row:=HBoxContainer.new(); row.add_theme_constant_override("separation",3); row.alignment=BoxContainer.ALIGNMENT_CENTER; m.add_child(row)
	var icon:=art("play",Vector2(20,20)); icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER; row.add_child(icon)
	var caption:=heading("Нова гра",14,Color.WHITE)
	caption.size_flags_vertical=Control.SIZE_SHRINK_CENTER; caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER; row.add_child(caption)
	var badge:=PanelContainer.new(); badge.custom_minimum_size=Vector2(25,25); badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var badge_skin:=panel(Color("#d95443"),Color.WHITE,12)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: badge_skin.set_content_margin(side,2)
	badge.add_theme_stylebox_override("panel",badge_skin); row.add_child(badge)
	var number:=heading("0",13,Color.WHITE); badge.add_child(number); badge.hide()
	ignore_shortcut_input(m)
	return {"button":b,"caption":caption,"badge":badge,"number":number,"icon":icon,"row":row}

static func ignore_shortcut_input(node: Node) -> void:
	if node is Control: node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for child in node.get_children(): ignore_shortcut_input(child)

static func update_game_shortcut(parts: Dictionary,count: int,loading: bool=false) -> void:
	parts.caption.text="Пошук…" if loading else ("Мій хід" if count>0 else "Нова гра")
	parts.number.text=str(count) if count<100 else "99+"; parts.badge.visible=count>0 and not loading
	parts.icon.texture=texture("friends" if count>0 else "play"); parts.icon.visible=not loading
	parts.button.tooltip_text="Інші матчі, де ваш хід: %d"%count if count>0 else "Вибрати нову гру"

# Keep the numeric overlay independently centered over the bell icon.
static func bell_count(b: Button,count: int) -> void:
	b.text=""; b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER; b.vertical_icon_alignment=VERTICAL_ALIGNMENT_CENTER
	var number: Label=b.get_node_or_null("BellCount")
	if number==null:
		number=heading("",14,Color("#10334c")); number.name="BellCount"
		number.mouse_filter=Control.MOUSE_FILTER_IGNORE; b.add_child(number)
		number.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# Match the glossy button's painted area instead of its shadow.
		number.offset_top=3; number.offset_bottom=-9
		number.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		number.add_theme_color_override("font_outline_color",Color("#fff7d7"))
		number.add_theme_constant_override("outline_size",2)
	number.text=str(count) if count<100 else "99+"
	number.add_theme_font_size_override("font_size",12 if count>=10 else 15)
	number.visible=count>0
