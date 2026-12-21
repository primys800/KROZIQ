extends Control
# Narrow, centered, measured text shared by both crossword modes.
# Draw the whole clue, never clip with ellipsis. Full original remains on tap.
const MAX_SINGLE: int=13
const MAX_DOUBLE: int=11
const MIN_SIZE: int=7
static var clue_font: Font
var value: String=""
var double_clue: bool=false

static func typeface() -> Font:
	if clue_font==null:
		var family:=SystemFont.new()
		family.font_names=PackedStringArray(["Arial","Roboto","Liberation Sans","DejaVu Sans"])
		family.font_weight=600
		var narrow:=FontVariation.new()
		narrow.base_font=family if family.has_char(0x0410) and family.has_char(0x0407) else ThemeDB.fallback_font
		narrow.variation_transform=Transform2D(Vector2(0.94,0),Vector2(0,1),Vector2.ZERO)
		clue_font=narrow
	return clue_font

func setup(text: String,split: bool) -> void:
	value=text.strip_edges().to_upper()
	double_clue=split
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	size_flags_vertical=Control.SIZE_EXPAND_FILL
	queue_redraw()

func _ready() -> void:
	resized.connect(queue_redraw)
	queue_redraw()

static func measure(font: Font,s: String,n: int) -> float:
	return font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,n).x

static func lines_for(text: String,font: Font,n: int,width: float) -> PackedStringArray:
	var lines:=PackedStringArray()
	var line: String=""
	var normalized: String=text.replace("\n"," ").replace("\t"," ")
	for raw in normalized.split(" ",false):
		var word: String=raw
		while not word.is_empty():
			var candidate: String=word if line.is_empty() else line+" "+word
			if measure(font,candidate,n)<=width:
				line=candidate
				break
			if not line.is_empty():
				lines.append(line); line=""
				continue
			var cut: int=word.length()-1
			while cut>1 and measure(font,word.left(cut)+"-",n)>width: cut-=1
			if cut<=0: cut=1
			if cut>=word.length():
				lines.append(word)
				break
			if word.length()-cut==1 and cut>2: cut-=1
			lines.append(word.left(cut)+"-")
			word=word.substr(cut)
	if not line.is_empty(): lines.append(line)
	if lines.is_empty(): lines.append("")
	return lines

func fit(area: Vector2) -> Dictionary:
	var font: Font=typeface()
	var width: float=maxf(1.0,area.x-2.0)
	var height: float=maxf(1.0,area.y-2.0)
	var lines:=PackedStringArray()
	var line_height: float=1.0
	var largest: int=MAX_DOUBLE if double_clue else MAX_SINGLE
	for n in range(largest,MIN_SIZE-1,-1):
		lines=lines_for(value,font,n,width)
		line_height=font.get_height(n)*0.93
		var total: float=font.get_height(n)+line_height*(lines.size()-1)
		var widest: float=1.0
		for line in lines: widest=maxf(widest,measure(font,line,n))
		if total<=height and widest<=width:
			return {"lines":lines,"font_size":n,"step":line_height,"scale":1.0}
	var widest: float=1.0
	for line in lines: widest=maxf(widest,measure(font,line,MIN_SIZE))
	var total: float=font.get_height(MIN_SIZE)+line_height*(lines.size()-1)
	return {"lines":lines,"font_size":MIN_SIZE,"step":line_height,"scale":minf(1.0,minf(width/widest,height/maxf(1.0,total)))}

func _draw() -> void:
	if size.x<2 or size.y<2: return
	var font: Font=typeface()
	var layout: Dictionary=fit(size)
	var n: int=layout.font_size
	var step: float=layout.step
	var factor: float=layout.scale
	var lines: PackedStringArray=layout.lines
	var logical: Vector2=size/factor
	var total: float=font.get_height(n)+step*(lines.size()-1)
	var y: float=(logical.y-total)*0.5+font.get_ascent(n)
	draw_set_transform(Vector2.ZERO,0.0,Vector2.ONE*factor)
	for line in lines:
		var x: float=(logical.x-measure(font,line,n))*0.5
		draw_string(font,Vector2(x,y),line,HORIZONTAL_ALIGNMENT_LEFT,-1,n,Color("#27343e"))
		y+=step
