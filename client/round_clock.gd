extends Control
var remaining: int=60
var active: bool=true
var duration: int=60
func set_duration(value: int) -> void:
	if duration==value: return
	duration=maxi(1,value); queue_redraw()
func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	custom_minimum_size=Vector2(86,86)
func update_time(value: int,playing: bool) -> void:
	remaining=value; active=playing; queue_redraw()
func _draw() -> void:
	var center:=size*0.5
	var radius: float=minf(size.x,size.y)*0.5-9.0
	draw_circle(center,radius+5,Color("#ffffff"))
	draw_circle(center,radius-5,Color("#eefbff"))
	draw_arc(center,radius,0,TAU,64,Color("#c8e5ef"),8,true)
	if active:
		draw_arc(center,radius,-PI/2,-PI/2+TAU*clampf(float(remaining)/float(duration),0.0,1.0),64,Color("#12b9b7") if remaining>10 else Color("#f59a20"),8,true)
	var font: Font=ThemeDB.fallback_font
	var value: String=str(remaining) if active else "–"
	var w: float=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,29).x
	draw_string(font,center+Vector2(-w*0.5,4),value,HORIZONTAL_ALIGNMENT_LEFT,-1,29,Color("#17355d"))
	var caption: String="сек"
	var cw: float=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
	draw_string(font,center+Vector2(-cw*0.5,22),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#17355d"))
