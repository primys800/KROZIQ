extends RefCounted
static func groups(rows: Array) -> Dictionary:
	var result: Dictionary={"search":[],"mine":[],"waiting":[]}
	var seen: Dictionary={}
	for entry in rows:
		if not entry is Dictionary: continue
		var id: String=str(entry.get("id",""))
		if id.is_empty() or seen.has(id): continue
		seen[id]=true
		var state: String=str(entry.get("status",""))
		if state=="waiting" and bool(entry.get("random_room",false)):
			result.search.append(entry)
		elif state=="playing" and entry.get("you")!=null and not str(entry.get("you","")).is_empty() and entry.get("turn_player")==entry.get("you"):
			result.mine.append(entry)
		elif state in ["playing","waiting"]:
			result.waiting.append(entry)
	return result

static func timestamp(value: Variant) -> int:
	if value==null: return 0
	var s: String=str(value)
	if s.length()<19: return 0
	# PostgREST uses UTC; also honor explicit offsets.
	var base: int=Time.get_unix_time_from_datetime_string(s.substr(0,19))
	var tail: String=s.substr(19)
	var pos: int=tail.find("+")
	if pos<0: pos=tail.find("-")
	if pos>=0 and tail.length()>=pos+3:
		var offset: int=tail.substr(pos+1,2).to_int()*3600
		var mins: String=tail.substr(pos+3).replace(":","")
		if mins.length()>=2: offset+=mins.left(2).to_int()*60
		base-=offset if tail[pos]=="+" else -offset
	return base

static func remaining(deadline: Variant,server_now: int) -> String:
	var end: int=timestamp(deadline)
	if end<=0 or server_now<=0: return "—"
	var sec: int=maxi(0,end-server_now)
	if sec<=0: return "0:00"
	if sec>=3600: return "%d год %02d хв"%[int(sec/3600.0),int(sec/60.0)%60]
	return "%02d:%02d"%[int(sec/60.0),sec%60]

# The compact home badge shows available slots, not occupied slots or local lives.
# Extra fields expand the denominator; unlimited mode still respects server capacity.
static func compact_fields(data: Dictionary) -> String:
	if data.is_empty() or not data.has("available_fields"): return "—"
	var available: int=maxi(0,int(data.get("available_fields",0)))
	var capacity: int=5+maxi(0,int(data.get("extra_fields",0)))
	var unlimited: bool=timestamp(data.get("unlimited_until"))>timestamp(data.get("server_time")) and timestamp(data.get("server_time"))>0
	if unlimited: return "∞ · %d"%available
	return "%d/%d"%[available,capacity]
