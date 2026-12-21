extends Control
const COLORS=[Color("#199b88"),Color("#e3ae48"),Color("#d57572")]
var counts: Array[int]=[0,0,0]
func _ready() -> void:
	custom_minimum_size=Vector2(0,144)
	mouse_filter=Control.MOUSE_FILTER_PASS
	resized.connect(queue_redraw)
func set_counts(wins: int,draws: int,losses: int) -> void:
	counts=[wins,draws,losses]; queue_redraw()
func _draw() -> void:
	var center:=size*0.5
	var radius: float=maxf(1.0,minf(size.x,size.y)*0.36)
	draw_arc(center,radius,0,TAU,64,Color("#d3e5ed"),12,true)
	var total: int=counts[0]+counts[1]+counts[2]
	var angle: float=-PI/2.0
	if total>0:
		for i in range(3):
			if counts[i]<=0: continue
			var end: float=angle+TAU*float(counts[i])/float(total)
			draw_arc(center,radius,angle,end,64,COLORS[i],12,true); angle=end
	var font: Font=ThemeDB.fallback_font
	var value: String="%d%%"%int(round(100.0*counts[0]/maxi(1,total))) if total>0 else "—"
	var width: float=font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,26).x
	draw_string(font,center+Vector2(-width*0.5,9),value,HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color("#14365a"))
