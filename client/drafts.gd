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

# A failed transport is not proof that the server rejected a write.
static func retryable(result: Dictionary) -> bool:
	var status: int=int(result.get("status",0))
	return status==0 or status==408 or status==429 or status>=500

static func decode(placements: Array) -> Dictionary:
	var result: Dictionary={}
	for item in placements:
		if item is Dictionary and item.has("tile") and item.has("cell"): result[int(item.tile)]=str(item.cell)
	return result

# Keep an unsent draft only for the identical authenticated match, hand and turn.
# If a second device changed the saved draft, the authoritative state wins.
static func reconcile_pending(pending: Dictionary,state: Dictionary,id: String,scope: String) -> String:
	if pending.is_empty(): return "none"
	if scope.is_empty() or pending.get("scope")!=scope or pending.get("match")!=id or pending.get("turn")!=state.get("turn_no"): return "discard"
	if state.get("status")!="playing" or state.get("you")!=state.get("turn_player") or state.get("deadline")==null or state.get("tiles")!=pending.get("tiles"): return "discard"
	var saved: Dictionary=decode(state.get("saved_drafts",[]))
	if saved==pending.get("draft"): return "confirmed"
	if saved!=pending.get("baseline"): return "discard"
	return "retry"
