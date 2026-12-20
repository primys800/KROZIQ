extends Button
signal tile_dropped(cell_id: String, tile_index: int)
var cell_id: String
var draft_index: int=-1
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and data is Dictionary and data.has("tile")
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	tile_dropped.emit(cell_id, int(data.tile))

func _get_drag_data(_at_position: Vector2) -> Variant:
	if disabled or draft_index<0: return null
	var preview:=Label.new()
	preview.text=text
	preview.add_theme_font_size_override("font_size",36)
	set_drag_preview(preview)
	return {"tile":draft_index,"from_board":true}
