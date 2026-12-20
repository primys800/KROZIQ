extends Button
signal drag_cancelled
var dragging:=false

func _ready() -> void:
	focus_mode=Control.FOCUS_NONE

func _notification(what: int) -> void:
	if what==NOTIFICATION_DRAG_END and dragging:
		dragging=false
		set_pressed_no_signal(false)
		modulate=Color.WHITE
		queue_redraw()
		if not is_drag_successful(): drag_cancelled.emit()
var tile_index: int = -1
func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or tile_index < 0:
		return null
	var preview := Label.new()
	preview.text = text
	preview.add_theme_font_size_override("font_size", 36)
	dragging=true
	set_drag_preview(preview)
	return {"tile":tile_index}
