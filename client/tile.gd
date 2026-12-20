extends Button
var tile_index: int = -1
func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or tile_index < 0:
		return null
	var preview := Label.new()
	preview.text = text
	preview.add_theme_font_size_override("font_size", 36)
	set_drag_preview(preview)
	return {"tile":tile_index}
