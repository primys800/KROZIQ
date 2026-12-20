extends RefCounted
const NAVY := Color("#14365a")
const TEAL := Color("#13aa9c")
const BLUE := Color("#40a9dc")
const GOLD := Color("#f8b437")
const PALE := Color("#e0f3fc")
static func panel(color: Color,edge: Color,radius: int=16) -> StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=color; s.border_color=edge
	s.set_border_width_all(2); s.set_corner_radius_all(radius)
	s.shadow_color=Color(0.1,0.3,0.45,0.18); s.shadow_size=3; s.shadow_offset=Vector2(0,3)
	return s
static func button(b: Button,color: Color=Color.WHITE,ink: Color=NAVY,font: int=22,radius: int=16) -> void:
	b.add_theme_stylebox_override("normal",panel(color,color.darkened(0.15),radius))
	b.add_theme_stylebox_override("hover",panel(color.lightened(0.08),color.darkened(0.15),radius))
	b.add_theme_stylebox_override("pressed",panel(color.darkened(0.12),color.darkened(0.22),radius))
	b.add_theme_stylebox_override("disabled",panel(Color("#d9e5eb"),Color("#bfd1da"),radius))
	b.add_theme_color_override("font_color",ink); b.add_theme_color_override("font_hover_color",ink)
	b.add_theme_color_override("font_pressed_color",ink); b.add_theme_color_override("font_disabled_color",Color("#70879a"))
	b.add_theme_font_size_override("font_size",font)
static func label(value: String,size: int=22,color: Color=NAVY) -> Label:
	var l:=Label.new()
	l.text=value; l.add_theme_font_size_override("font_size",size); l.add_theme_color_override("font_color",color)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return l
static func layout(screen: Control) -> VBoxContainer:
	var bg:=ColorRect.new()
	bg.color=PALE; bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter=Control.MOUSE_FILTER_IGNORE; screen.add_child(bg)
	var margin:=MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]: margin.add_theme_constant_override("margin_"+side,14)
	screen.add_child(margin)
	var stack:=VBoxContainer.new(); stack.add_theme_constant_override("separation",8); margin.add_child(stack)
	return stack
