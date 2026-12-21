extends Control
# Shared clue face: compact text, edge direction markers, original tooltip.
const Text=preload("res://clue_text.gd")
var entries: Array=[]
var parts: Array[Control]=[]
var arrows: Array[String]=[]
func setup(items: Array) -> void:
	entries=items.duplicate()
	entries.sort_custom(func(a,b): return direction(a)=="→" and direction(b)!="→")
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	for i in range(entries.size()):
		var item: Dictionary=entries[i]
		var image_id: String=str(item.get("image",""))
		var path: String="res://art/clues/"+image_id+".svg"
		var node: Control
		if not image_id.is_empty() and ResourceLoader.exists(path):
			var art:=TextureRect.new()
			art.texture=load(path); art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			node=art
		else:
			var label:=Text.new()
			label.name="ClueText"+str(i)
			label.setup(str(item.get("text","")),entries.size()>1)
			node=label
		node.mouse_filter=Control.MOUSE_FILTER_IGNORE
		add_child(node); parts.append(node); arrows.append(direction(item))
	resized.connect(reflow)
	reflow.call_deferred()

static func direction(item: Dictionary) -> String:
	return str(item.get("arrow","↓" if item.get("direction")=="down" else "→"))

func reflow() -> void:
	if parts.is_empty(): return
	var band: float=size.y/float(parts.size())
	for i in range(parts.size()):
		var right: float=6.0 if arrows[i]=="→" else 0.0
		var bottom: float=4.0 if arrows[i]=="↓" else 0.0
		parts[i].position=Vector2(1.0,band*i+0.5)
		parts[i].size=Vector2(maxf(1.0,size.x-right-2.0),maxf(1.0,band-bottom-1.0))
		parts[i].queue_redraw()
	queue_redraw()

func _draw() -> void:
	if parts.is_empty(): return
	var band: float=size.y/float(parts.size())
	for i in range(parts.size()):
		if i>0: draw_line(Vector2(0,band*i),Vector2(size.x,band*i),Color("#90bbcb"),1.0)
		var pts: PackedVector2Array
		if arrows[i]=="→":
			var y: float=band*(i+0.5)
			pts=PackedVector2Array([Vector2(size.x-5,y-3),Vector2(size.x-1,y),Vector2(size.x-5,y+3)])
		else:
			var y: float=band*(i+1)-1
			pts=PackedVector2Array([Vector2(size.x*0.5-3,y-4),Vector2(size.x*0.5+3,y-4),Vector2(size.x*0.5,y)])
		draw_colored_polygon(pts,Color("#526eb5"))
