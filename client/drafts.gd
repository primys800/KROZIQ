extends RefCounted
# Tile IDs remain stable even when the visible rack compacts.
static func index_at(drafts: Dictionary, cell_id: String) -> int:
	for i in drafts:
		if drafts[i]==cell_id: return int(i)
	return -1

static func move(drafts: Dictionary, tile_id: int, target: String) -> void:
	var source: String=str(drafts.get(tile_id,""))
	if source==target: return
	var other: int=index_at(drafts,target)
	if other>=0:
		if source.is_empty(): drafts.erase(other)
		else: drafts[other]=source
	drafts[tile_id]=target

static func available(drafts: Dictionary, count: int) -> Array[int]:
	var ids: Array[int]=[]
	for i in range(count):
		if not drafts.has(i): ids.append(i)
	return ids
