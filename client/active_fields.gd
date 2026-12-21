extends RefCounted
# Client cache only. Turns and scores come from authenticated server snapshots.
var entries: Dictionary={}
func remember(id: String,code: String) -> void:
	if id.is_empty(): return
	if not entries.has(id): entries[id]={"code":code,"state":{},"drafts":{}}
	elif not code.is_empty(): entries[id].code=code
func update_state(id: String,state: Dictionary) -> void:
	if not entries.has(id): return
	var old: Dictionary=entries[id].state
	if old.get("turn_no")!=state.get("turn_no") or old.get("status")!=state.get("status"):
		entries[id].drafts={}
	entries[id].state=state.duplicate(true)
func keep_drafts(id: String,draft: Dictionary) -> void:
	if entries.has(id): entries[id].drafts=draft.duplicate()
func is_my_turn(id: String) -> bool:
	if not entries.has(id): return false
	var state: Dictionary=entries[id].state
	return state.get("status")=="playing" and not str(state.get("you","")).is_empty() and state.get("turn_player")==state.get("you")
func due_count(except: String="") -> int:
	var total: int=0
	for id in entries:
		if id!=except and is_my_turn(id): total+=1
	return total
func status_text(id: String) -> String:
	if not entries.has(id): return ""
	if is_my_turn(id): return "Ваш хід"
	match str(entries[id].state.get("status","")):
		"playing": return "Хід суперника"
		"finished": return "Завершено"
		"waiting": return "Очікування"
	return "Перевірка…"
func export_rooms() -> Dictionary:
	var rooms: Dictionary={}
	for id in entries: rooms[id]=entries[id].code
	return rooms
func import_rooms(rooms: Dictionary) -> void:
	entries.clear()
	for id in rooms: remember(str(id),str(rooms[id]))
