extends Node
# This is the provider-neutral interface used by the scene. Swap the adapter here.
var adapter = preload("res://supabase_adapter.gd").new()

func _ready() -> void:
	add_child(adapter)

# APK builds can include a public, non-privileged endpoint. Never include a service key.
func embedded_config() -> Dictionary:
	var url: String=str(ProjectSettings.get_setting("kroziq/server/url","")).strip_edges().trim_suffix("/")
	var key: String=str(ProjectSettings.get_setting("kroziq/server/publishable_key","")).strip_edges()
	if url!="https://qxrwtbrtfrbytgznfxgk.supabase.co" or not key.begins_with("sb_publishable_") or key.length()<=20:
		return {}
	return {"url":url,"key":key}

func configure(url: String, public_key: String) -> void:
	var embedded: Dictionary=embedded_config()
	if not embedded.is_empty():
		url=embedded.url
		public_key=embedded.key
	adapter.configure(url, public_key)
	inbox={}; inbox_scope=""

func sign_in(allow_guest: bool=true) -> Dictionary:
	return await adapter.sign_in(allow_guest)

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
	var embedded: Dictionary=embedded_config()
	return adapter.saved_config() if embedded.is_empty() else embedded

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
	var r: Dictionary=await adapter.sign_out()
	if r.ok:
		inbox={}; inbox_scope=""; open_match_id=""; open_match_code=""
	return r
func has_saved_session() -> bool:
	if not adapter.session_saved(): return false
	var embedded: Dictionary=embedded_config()
	if embedded.is_empty(): return true
	var saved: Dictionary=adapter.saved_config()
	return saved.get("url","")==embedded.url and saved.get("key","")==embedded.key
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

var inbox: Dictionary={}
var inbox_scope: String=""
var inbox_latest: Dictionary={}
var inbox_busy: bool=false
var open_match_code: String=""
func notifications() -> Dictionary:
	if inbox_busy: return {"ok":false,"error":"Оновлення вже виконується"}
	inbox_busy=true
	var r: Dictionary=await adapter.call_rpc("kroziq_notifications",{})
	inbox_busy=false
	if not r.ok: return r
	var scope: String=account_scope()
	if scope.is_empty(): return {"ok":false,"error":"Немає акаунта"}
	if inbox_scope!=scope: inbox={}
	var latest: int=int(r.data.get("latest",0))
	var previous: int=int(inbox_latest.get(scope,0))
	if latest>previous and int(r.data.get("unread",0))>0 and Preferences.enabled("notifications"):
		Preferences.play_effect("turn"); Preferences.pulse(60)
	inbox_scope=scope; inbox=r.data
	inbox_latest[scope]=maxi(previous,latest)
	return r
func unread_count() -> int:
	return int(inbox.get("unread",0)) if not inbox_scope.is_empty() and inbox_scope==account_scope() else 0
func read_notifications(id: int=0,through: int=0) -> Dictionary:
	var params: Dictionary={"notification_id":id} if id>0 else {"through_id":through}
	return await adapter.call_rpc("kroziq_read_notifications",params)

func surrender(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_surrender",{"match_id":id})
func cancel_room(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_cancel_room",{"match_id":id})

func commerce_catalog() -> Dictionary:
	return await adapter.call_rpc("kroziq_commerce_catalog",{})

const OAuthPKCE=preload("res://oauth_pkce.gd")
var google_requested: bool=false

func google_available() -> bool:
	return OS.has_feature("android") and Engine.has_singleton("AndroidRuntime") and Engine.has_singleton("JavaClassWrapper") and not embedded_config().is_empty()

func google_bridge():
	if not google_available(): return null
	return Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.KroziqOAuthCallback")

func google_context():
	var runtime=Engine.get_singleton("AndroidRuntime")
	return runtime.getApplicationContext() if runtime!=null else null

func google_pending() -> bool:
	var bridge=google_bridge()
	var context=google_context() if bridge!=null else null
	return bool(bridge.pending(context)) if context!=null else false

func cancel_google() -> void:
	var bridge=google_bridge()
	var context=google_context() if bridge!=null else null
	if context!=null: bridge.cancel(context)

func begin_google() -> Dictionary:
	if has_saved_session(): return {"ok":false,"error":"Спочатку вийдіть із поточного онлайн-акаунта. Гостьовий прогрес не переноситься."}
	var cfg: Dictionary=embedded_config()
	var bridge=google_bridge()
	var context=google_context() if bridge!=null else null
	if context==null or cfg.is_empty(): return {"ok":false,"error":"Google-вхід недоступний у цій збірці"}
	if google_pending(): return {"ok":false,"error":"Завершіть або скасуйте попередній вхід Google"}
	var verifier: String=OAuthPKCE.new_verifier()
	var browser_url: String=OAuthPKCE.authorize_url(cfg.url,verifier)
	if browser_url.is_empty() or not bool(bridge.begin(context,verifier)): return {"ok":false,"error":"Не вдалося почати захищену авторизацію"}
	if OS.shell_open(browser_url)!=OK:
		cancel_google()
		return {"ok":false,"error":"Не вдалося відкрити браузер"}
	return {"ok":true}

func take_google_result() -> String:
	var bridge=google_bridge()
	var context=google_context() if bridge!=null else null
	return str(bridge.take(context)) if context!=null else ""

func finish_google(payload: String) -> Dictionary:
	if payload=="cancelled": return {"ok":false,"error":"Авторизацію Google скасовано"}
	var parts: PackedStringArray=payload.split("\n")
	var cfg: Dictionary=embedded_config()
	if parts.size()!=2 or parts[0].length()!=64 or parts[1].is_empty() or cfg.is_empty() or has_saved_session():
		return {"ok":false,"error":"Недійсний або завершений запит Google"}
	configure(cfg.url,cfg.key)
	var r: Dictionary=await adapter.post("/auth/v1/token?grant_type=pkce",{"auth_code":parts[1],"code_verifier":parts[0]},false)
	if not r.ok: return r
	return adapter.accept_session(r)

func current_auth_user() -> Dictionary:
	return await adapter.current_user()
