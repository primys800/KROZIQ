extends Node
# This is the provider-neutral interface used by the scene. Swap the adapter here.
var adapter = preload("res://supabase_adapter.gd").new()

func _ready() -> void:
	add_child(adapter)

func configure(url: String, public_key: String) -> void:
	adapter.configure(url, public_key)

func sign_in() -> Dictionary:
	return await adapter.sign_in()

func create_room(mode: String="quick") -> Dictionary:
	return await adapter.call_rpc("kroziq_create_mode", {"mode":mode})

func account() -> Dictionary:
	return await adapter.call_rpc("kroziq_account", {})

func my_matches() -> Dictionary:
	return await adapter.call_rpc("kroziq_my_matches", {})

func purchase(request_id: String,item: String,quantity: int) -> Dictionary:
	return await adapter.call_rpc("kroziq_purchase", {"request_id":request_id,"item":item,"quantity":quantity})

func identity(nickname: String,avatar: int) -> Dictionary:
	return await adapter.call_rpc("kroziq_identity", {"nickname":nickname,"avatar":avatar})

func join_room(code: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_join", {"room_code":code})

func state(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_state", {"match_id":id})

func submit(id: String, turn: int, request_id: String, placements: Array) -> Dictionary:
	return await adapter.call_rpc("kroziq_submit", {"match_id":id,"expected_turn":turn,"request_id":request_id,"placements":placements})

func saved_config() -> Dictionary:
	return adapter.saved_config()

func account_scope() -> String:
	var parts: PackedStringArray=adapter.token.split(".")
	if parts.size()!=3: return ""
	var encoded: String=parts[1].replace("-","+").replace("_","/")
	while encoded.length()%4!=0: encoded+="="
	var claims: Variant=JSON.parse_string(Marshalls.base64_to_utf8(encoded))
	if not claims is Dictionary or str(claims.get("sub","")).is_empty(): return ""
	return (adapter.base_url+"|"+str(claims.sub)).sha256_text()

var open_random_mode: bool=false
func find_match(mode: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_find_match",{"mode":mode})
func cancel_search(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_cancel_search",{"match_id":id})
func booster(id: String,turn: int,request_id: String,item: String,target: String,placements: Array) -> Dictionary:
	return await adapter.call_rpc("kroziq_booster",{"match_id":id,"expected_turn":turn,"request_id":request_id,"item":item,"target":target,"drafts":placements})

var hub_tab: int=0
var open_match_id: String=""
func email_sign_in(email: String,password: String,register: bool=false) -> Dictionary:
	return await adapter.email_sign_in(email,password,register)
func sign_out() -> Dictionary:
	return await adapter.sign_out()
func has_saved_session() -> bool:
	return adapter.session_saved()
func resume_session() -> Dictionary:
	if adapter.token.is_empty():
		var cfg: Dictionary=saved_config()
		if cfg.is_empty() or not has_saved_session(): return {"ok":false,"error":"Увійдіть до онлайн-акаунта"}
		configure(cfg.url,cfg.key)
		return await adapter.refresh_session()
	return {"ok":true}
func social_rpc(name: String,body: Dictionary={}) -> Dictionary:
	return await adapter.call_rpc("kroziq_"+name,body)

var ranking_period: int=0
func leaderboard(period: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_leaderboard",{"period":period})
