extends RefCounted
# Only server-resolved, account-owned events can be routed.
static func destination(entry: Dictionary) -> Dictionary:
	var payload: Variant=entry.get("payload",{})
	if not payload is Dictionary: return {}
	match str(entry.get("kind","")):
		"turn","result":
			var id: String=str(payload.get("match_id",""))
			var regex:=RegEx.new()
			regex.compile("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
			if regex.search(id)==null: return {"screen":"hub","tab":4}
			return {"screen":"match","id":id,"code":str(payload.get("code",""))}
		"invite": return {"screen":"hub","tab":2}
		"friend": return {"screen":"hub","tab":1}
		"fields": return {"screen":"home"}
	return {}
