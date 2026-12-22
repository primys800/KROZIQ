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
func due_ids(except: String="") -> Array[String]:
	var ids: Array[String]=[]
	for id in entries:
		if id!=except and is_my_turn(id): ids.append(str(id))
	return ids
func due_count(except: String="") -> int:
	return due_ids(except).size()
# A verified server response replaces stale list statuses. Current match and
# locally remembered rooms not in a truncated feed stay cached but cannot alert.
func reconcile_list(rows: Array,current: String="") -> void:
	var seen: Dictionary={}
	for entry in rows:
		if not entry is Dictionary: continue
		var id: String=str(entry.get("id",""))
		if id.is_empty(): continue
		seen[id]=true
		if entry.get("status")=="finished":
			if entries.has(id):
				if id==current: update_state(id,entry)
				else: entries.erase(id)
			continue
		if entry.get("status") not in ["waiting","playing"]: continue
		remember(id,str(entry.get("code","")))
		var old: Dictionary=entries[id].state
		if old.get("turn_no")==entry.get("turn_no") and old.get("status")==entry.get("status") and old.get("turn_player")==entry.get("turn_player"):
			var merged: Dictionary=old.duplicate(true)
			merged.merge(entry,true)
			update_state(id,merged)
		else: update_state(id,entry)
	for id in entries.keys():
		if seen.has(id) or id==current: continue
		if rows.size()<200: entries.erase(id)
		else: update_state(id,{})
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
