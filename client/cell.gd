extends Button
signal tile_dropped(cell_id: String, tile_index: int)
var cell_id: String
func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return not disabled and data is Dictionary and data.has("tile")
func _drop_data(_at_position: Vector2, data: Variant) -> void:
	tile_dropped.emit(cell_id, int(data.tile))
