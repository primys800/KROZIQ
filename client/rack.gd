extends HBoxContainer
signal tile_returned(tile_index: int)
var accepts_tiles:=false
func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return accepts_tiles and data is Dictionary and data.has("tile") and data.get("from_board",false)==true
func _drop_data(_position: Vector2, data: Variant) -> void:
	tile_returned.emit(int(data.tile))
