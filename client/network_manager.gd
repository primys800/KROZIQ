extends Node
# This is the provider-neutral interface used by the scene. Swap the adapter here.
var adapter = preload("res://supabase_adapter.gd").new()
const Identity=preload("res://auth_identity.gd")
const PushStatus=preload("res://push_status.gd")
const PushRoute=preload("res://push_route.gd")
signal push_status_changed
var online_account: Dictionary={}
var online_identity: Dictionary={}
var online_scope: String=""
var online_photo: Texture2D
var online_photo_url: String=""
var training_rewards_requested: bool=false
var home_modes_requested: bool=false
var online_shop_tab: int=0
var online_shop_return: String="res://Home.tscn"

func _ready() -> void:
	add_child(adapter)
	adapter.session_invalidated.connect(on_session_invalidated)
	var timer:=Timer.new(); timer.wait_time=20.0; timer.autostart=true; add_child(timer)
	timer.timeout.connect(sync_push)
	var click_timer:=Timer.new(); click_timer.wait_time=1.0; click_timer.autostart=true; add_child(click_timer)
	click_timer.timeout.connect(route_push_click)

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
	if account_scope()!=online_scope: clear_online_profile()
	inbox={}; inbox_scope=""

func sign_in(allow_guest: bool=true) -> Dictionary:
	return await adapter.sign_in(allow_guest)

func create_room(mode: String="quick") -> Dictionary:
	return await adapter.call_rpc("kroziq_create_mode", {"mode":mode})

func account() -> Dictionary:
	var r: Dictionary=await adapter.call_rpc("kroziq_account", {})
	if r.ok and r.data is Dictionary: remember_online_account(r.data)
	return r

func my_matches() -> Dictionary:
	return await adapter.call_rpc("kroziq_my_matches", {})

func purchase(request_id: String,item: String,quantity: int) -> Dictionary:
	return await adapter.call_rpc("kroziq_purchase", {"request_id":request_id,"item":item,"quantity":quantity})

func identity(nickname: String,avatar: int) -> Dictionary:
	var r: Dictionary=await adapter.call_rpc("kroziq_identity", {"nickname":nickname,"avatar":avatar})
	if r.ok and r.data is Dictionary: remember_online_account(r.data)
	return r

func join_room(code: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_join", {"room_code":code})

func state(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_state", {"match_id":id})

func start_turn(id: String,turn: int) -> Dictionary:
	return await adapter.call_rpc("kroziq_start_turn",{"match_id":id,"expected_turn":turn})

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
var open_blitz_mode: bool=false
func blitz_state(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_blitz_state",{"match_id":id})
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
	if push_paused: return adapter.session_changed()
	push_paused=true
	deactivate_push()
	while push_busy: await get_tree().process_frame
	await unregister_push()
	var r: Dictionary=await adapter.sign_out()
	push_paused=false
	if r.ok:
		clear_online_profile()
		online_shop_tab=0; online_shop_return="res://Home.tscn"
		inbox={}; inbox_scope=""; open_match_id=""; open_match_code=""
	elif not account_scope().is_empty(): sync_push.call_deferred()
	return r

func on_session_invalidated() -> void:
	deactivate_push()
	clear_online_profile()
	inbox={}; inbox_scope=""; inbox_latest={}
	open_match_id=""; open_match_code=""; push_removed_scope=""
	online_shop_tab=0; online_shop_return="res://Home.tscn"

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
	return await adapter.sign_in(false)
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
	var scope: String=account_scope()
	var r: Dictionary=await adapter.call_rpc("kroziq_read_notifications",params)
	if r.ok and not scope.is_empty() and scope==account_scope():
		if inbox_scope==scope: inbox=inbox_after_read(inbox,id,through,int(r.data.get("changed",0)))
		var bridge=push_bridge()
		var context=google_context() if bridge!=null else null
		if context!=null: bridge.dismiss(context,str(id),str(through))
	return r

func surrender(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_surrender",{"match_id":id})
func cancel_room(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_cancel_room",{"match_id":id})

func commerce_catalog() -> Dictionary:
	return await adapter.call_rpc("kroziq_commerce_catalog",{})

const OAuthPKCE=preload("res://oauth_pkce.gd")
var google_requested: bool=false
var facebook_requested: bool=false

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
	return begin_social("google")

func begin_facebook() -> Dictionary:
	return begin_social("facebook")

func begin_social(provider: String) -> Dictionary:
	if provider not in ["google","facebook"]: return {"ok":false,"error":"Невідомий спосіб входу"}
	if has_saved_session(): return {"ok":false,"error":"Спочатку вийдіть із поточного онлайн-акаунта. Гостьовий прогрес не переноситься."}
	var cfg: Dictionary=embedded_config()
	var bridge=google_bridge()
	var context=google_context() if bridge!=null else null
	if context==null or cfg.is_empty(): return {"ok":false,"error":"Соціальний вхід недоступний у цій збірці"}
	if google_pending(): return {"ok":false,"error":"Завершіть або скасуйте попередній вхід"}
	var verifier: String=OAuthPKCE.new_verifier()
	var browser_url: String=OAuthPKCE.authorize_url(cfg.url,verifier,provider)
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
	if payload=="cancelled": return {"ok":false,"error":"Авторизацію скасовано"}
	var parts: PackedStringArray=payload.split("\n")
	var cfg: Dictionary=embedded_config()
	if parts.size()!=2 or parts[0].length()!=64 or parts[1].is_empty() or cfg.is_empty() or has_saved_session():
		return {"ok":false,"error":"Недійсний або завершений запит авторизації"}
	configure(cfg.url,cfg.key)
	if adapter.signing_out: return adapter.session_changed()
	adapter.session_generation+=1
	var r: Dictionary=await adapter.post("/auth/v1/token?grant_type=pkce",{"auth_code":parts[1],"code_verifier":parts[0]},false)
	if not r.ok: return r
	return adapter.accept_session(r)

func current_auth_user() -> Dictionary:
	return await adapter.current_user()

func clear_online_profile() -> void:
	if not online_scope.is_empty() and online_scope!=account_scope(): deactivate_push()
	online_account={}; online_identity={}; online_scope=""; online_photo=null; online_photo_url=""

func remember_online_account(data: Dictionary) -> void:
	var scope: String=account_scope()
	if scope.is_empty(): return
	if online_scope!=scope:
		if not online_scope.is_empty(): deactivate_push()
		clear_online_profile()
		online_scope=scope
		sync_push.call_deferred()
	online_account=data.duplicate(true)

func profile_snapshot() -> Dictionary:
	if online_scope.is_empty() or online_scope!=account_scope(): return {}
	return {"account":online_account.duplicate(true),"identity":online_identity.duplicate(true)}

func refresh_profile() -> Dictionary:
	var session: Dictionary=await resume_session()
	if not session.ok: return session
	var game: Dictionary=await account()
	if not game.ok: return game
	var scope: String=account_scope()
	var auth: Dictionary=await current_auth_user()
	if scope.is_empty() or scope!=account_scope() or scope!=online_scope: return {"ok":false,"error":"Акаунт змінився"}
	if auth.ok and auth.data is Dictionary:
		var verified: Dictionary=Identity.normalize(auth.data)
		if str(online_identity.get("photo",""))!=str(verified.get("photo","")):
			online_photo=null; online_photo_url=""
		online_identity=verified
	else:
		online_identity={}; online_photo=null; online_photo_url=""
	return {"ok":true,"data":profile_snapshot()}

func profile_title(data: Dictionary,auth: Dictionary) -> String:
	var real_name: String=str(auth.get("name","")).strip_edges()
	if not real_name.is_empty(): return real_name
	if str(auth.get("provider",""))=="guest" and str(data.get("nickname","Гравець"))=="Гравець": return "Гість онлайн"
	return str(data.get("nickname","Гравець"))

func profile_status(auth: Dictionary) -> String:
	match str(auth.get("provider","")):
		"google": return "Google • онлайн"
		"facebook": return "Facebook • онлайн"
		"email": return "Email • онлайн"
		"guest": return "Гостьовий онлайн-акаунт"
		"other": return "Онлайн-акаунт"
	return "Статус входу не підтверджено"

func profile_field_status(data: Dictionary) -> String:
	if data.is_empty(): return "Поля • увійдіть для онлайн-гри"
	var value: String="%d/5"%int(data.get("fields",5))
	if int(data.get("extra_fields",0))>0: value+=" +%d"%int(data.extra_fields)
	return "Поля %s • вільно %d"%[value,int(data.get("available_fields",0))]

func get_profile_photo(url: String) -> Texture2D:
	if not Identity.allowed_photo(url) or online_scope.is_empty() or online_scope!=account_scope() or url!=str(online_identity.get("photo","")): return null
	if online_photo!=null and online_photo_url==url: return online_photo
	var scope: String=online_scope
	var req:=HTTPRequest.new(); req.timeout=8; req.max_redirects=0; req.body_size_limit=1048576; add_child(req)
	if req.request(url)!=OK:
		req.queue_free()
		return null
	var response: Array=await req.request_completed
	req.queue_free()
	if scope!=account_scope() or scope!=online_scope or url!=str(online_identity.get("photo","")) or int(response[0])!=HTTPRequest.RESULT_SUCCESS or int(response[1])!=200: return null
	var bytes: PackedByteArray=response[3]
	var image:=Image.new()
	var err: Error=image.load_jpg_from_buffer(bytes)
	if err!=OK: err=image.load_png_from_buffer(bytes)
	if err!=OK: err=image.load_webp_from_buffer(bytes)
	if err!=OK or image.is_empty() or image.get_width()>2048 or image.get_height()>2048: return null
	var side: int=mini(image.get_width(),image.get_height())
	image=image.get_region(Rect2i(int((image.get_width()-side)*0.5),int((image.get_height()-side)*0.5),side,side))
	image.resize(192,192,Image.INTERPOLATE_LANCZOS)
	image.convert(Image.FORMAT_RGBA8)
	for y in range(192):
		for x in range(192):
			var dist: float=Vector2(float(x)-95.5,float(y)-95.5).length()
			if dist>94.0:
				var c: Color=image.get_pixel(x,y)
				c.a*=clampf(96.0-dist,0.0,1.0)
				image.set_pixel(x,y,c)
	online_photo=ImageTexture.create_from_image(image); online_photo_url=url
	return online_photo

func save_turn_draft(id: String,turn: int,placements: Array) -> Dictionary:
	return await adapter.call_rpc("kroziq_save_draft",{"match_id":id,"expected_turn":turn,"placements":placements})

func match_list() -> Dictionary:
	var r: Dictionary=await adapter.call_rpc("kroziq_match_list",{})
	if not r.ok and int(r.get("status",0))==404:
		r=await my_matches()
		if r.ok: r["history_unavailable"]=true
	return r

func player_profile(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_player_profile",{"player_id":id})

func match_result(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_match_result",{"match_id":id})

func rematch(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_rematch",{"match_id":id})

func player_comparison(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_player_comparison",{"player_id":id})

# Android push is opt-in; private delivery remains inactive until the server grants a binding.
var push_busy: bool=false
var push_paused: bool=false
var push_last: String=""
var push_last_at: int=0
var push_removed_scope: String=""
var push_state: String="idle"
var push_click_busy: bool=false
var push_click_retry_at: int=0
var push_click_resolved: Dictionary={}

func set_push_state(value: String) -> void:
	if push_state==value: return
	push_state=value
	push_status_changed.emit()

func push_status_text() -> String:
	return PushStatus.describe(Preferences.enabled("notifications"),google_available(),push_state)

func push_bridge():
	if not google_available(): return null
	return Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.KroziqPush")

func deactivate_push() -> void:
	var bridge=push_bridge()
	var context=google_context() if bridge!=null else null
	if context!=null: bridge.deactivate(context)
	push_last=""; push_last_at=0; push_click_resolved={}
	set_push_state("idle")

func push_preferences_changed(enabled: bool) -> void:
	push_removed_scope=""
	var bridge=push_bridge()
	if bridge==null:
		push_status_changed.emit()
		return
	if enabled:
		var runtime=Engine.get_singleton("AndroidRuntime")
		if runtime!=null: bridge.ask(runtime.getActivity())
	else: deactivate_push()
	push_status_changed.emit()
	sync_push.call_deferred()

func unregister_push() -> bool:
	var bridge=push_bridge()
	var context=google_context() if bridge!=null else null
	if context==null: return false
	var d: Variant=JSON.parse_string(str(bridge.registration(context)))
	if not d is Dictionary: return false
	if str(d.get("installation","")).is_empty(): return true
	if adapter.token.is_empty(): return false
	var r: Dictionary=await adapter.call_rpc("kroziq_unregister_push",{"installation":d.installation,"proof":d.proof})
	return bool(r.get("ok",false))

func sync_push() -> void:
	if push_busy or push_paused: return
	var bridge=push_bridge()
	var context=google_context() if bridge!=null else null
	if context==null:
		set_push_state("unavailable")
		return
	var scope: String=account_scope()
	var enabled: bool=Preferences.enabled("notifications")
	var allowed: bool=bool(bridge.allowed(context))
	if not enabled or not allowed:
		deactivate_push()
		set_push_state("disabled" if not enabled else "permission")
		# Do not rely on the volatile last-registration cache: disabling on a
		# fresh launch must also unregister an installation saved on the server.
		if not scope.is_empty() and push_removed_scope!=scope:
			push_busy=true
			if await unregister_push():
				if scope==account_scope(): push_removed_scope=scope
			push_busy=false
		return
	if scope.is_empty() or scope!=online_scope:
		set_push_state("account")
		return
	push_removed_scope=""
	bridge.prepare(context)
	var d: Variant=JSON.parse_string(str(bridge.registration(context)))
	if not d is Dictionary or str(d.get("fcm_token","")).is_empty():
		set_push_state("token_error" if bool(bridge.tokenError(context)) else "token")
		return
	var signature: String=(scope+"|"+str(d.fcm_token)).sha256_text()
	if push_last==signature and bool(bridge.isBound(context)) and Time.get_ticks_msec()-push_last_at<600000:
		set_push_state("registered")
		return
	push_busy=true
	set_push_state("registering")
	var r: Dictionary=await adapter.call_rpc("kroziq_register_push",d)
	if r.ok and r.data is Dictionary and account_scope()==scope and Preferences.enabled("notifications") and not push_paused and bool(bridge.allowed(context)):
		if bool(bridge.activate(context,str(d.fcm_token),str(r.data.get("binding","")))):
			push_last=signature; push_last_at=Time.get_ticks_msec()
			set_push_state("registered")
		else:
			set_push_state("token")
	elif r.ok and account_scope()==scope:
		deactivate_push()
		if await unregister_push(): push_removed_scope=scope
	elif not r.ok:
		set_push_state("server_error")
	push_busy=false

func push_click_safe() -> bool:
	var scene=get_tree().current_scene
	if not is_instance_valid(scene): return false
	match scene.scene_file_path:
		"res://Home.tscn": return not scene.inbox_busy and not scene.home_action_busy and not scene.home_feed_busy
		"res://OnlineHub.tscn": return not scene.busy
		"res://Main.tscn": return scene.can_switch_next()
	return false

func route_push_click() -> void:
	if push_click_busy or push_paused or not Preferences.enabled("notifications") or not push_click_safe(): return
	if Time.get_ticks_msec()<push_click_retry_at: return
	var bridge=push_bridge()
	var context=google_context() if bridge!=null else null
	if context==null: return
	var raw: String=str(bridge.peekClick(context))
	if raw.is_empty(): push_click_resolved={}; return
	var click: Variant=JSON.parse_string(raw)
	if not click is Dictionary: return
	var id: String=str(click.get("id","")); var binding: String=str(click.get("binding",""))
	if not id.is_valid_int() or int(id)<=0 or binding.is_empty(): return
	if not has_saved_session() and account_scope().is_empty():
		bridge.acknowledgeClick(context,id,binding); return
	push_click_busy=true
	var session: Dictionary=await resume_session()
	var scope: String=account_scope()
	if not session.ok or scope.is_empty() or push_paused:
		push_click_busy=false; push_click_retry_at=Time.get_ticks_msec()+5000; return
	if push_click_resolved.get("raw","")!=raw or push_click_resolved.get("scope","")!=scope:
		var r: Dictionary=await adapter.call_rpc("kroziq_open_push",{"notification_id":int(id),"device_binding":binding})
		if not r.ok or scope!=account_scope() or push_paused:
			push_click_busy=false; push_click_retry_at=Time.get_ticks_msec()+5000; return
		var entry: Dictionary=r.data if r.data is Dictionary else {}
		push_click_resolved={"raw":raw,"scope":scope,"destination":PushRoute.destination(entry) if bool(entry.get("found",false)) else {}}
		if inbox_scope==scope and bool(entry.get("found",false)):
			inbox=inbox_after_read(inbox,int(id),0,int(entry.get("changed",0)))
	if str(bridge.peekClick(context))!=raw or scope!=account_scope() or push_paused:
		push_click_busy=false; push_click_resolved={}; return
	if not push_click_safe():
		push_click_busy=false; return
	var destination: Dictionary=push_click_resolved.destination
	if destination.is_empty():
		bridge.acknowledgeClick(context,id,binding); bridge.dismiss(context,id,"0")
		push_click_resolved={}; push_click_busy=false; return
	var scene=get_tree().current_scene
	if scene.scene_file_path=="res://Main.tscn":
		scene.remember_current(); scene._save_match()
	var transition: int=ERR_INVALID_PARAMETER
	match str(destination.screen):
		"match":
			open_match_id=str(destination.id); open_match_code=str(destination.code)
			open_random_mode=false
			transition=get_tree().change_scene_to_file("res://Main.tscn")
		"hub":
			hub_tab=int(destination.tab)
			transition=get_tree().change_scene_to_file("res://OnlineHub.tscn")
		"home": transition=get_tree().change_scene_to_file("res://Home.tscn")
	if transition==OK:
		bridge.acknowledgeClick(context,id,binding); bridge.dismiss(context,id,"0")
		push_click_resolved={}
	else:
		open_match_id=""; open_match_code=""
		push_click_retry_at=Time.get_ticks_msec()+5000
	push_click_busy=false

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_RESUMED:
		sync_push.call_deferred(); route_push_click.call_deferred()

func rewards() -> Dictionary:
	return await adapter.call_rpc("kroziq_rewards",{})
func claim_online_reward(id: String,period: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_claim_reward",{"task_id":id,"claim_period":period})

func home_matches() -> Dictionary:
	return await adapter.call_rpc("kroziq_home_matches",{})

func inbox_after_read(data: Dictionary,id: int,through: int,changed: int) -> Dictionary:
	var result: Dictionary=data.duplicate(true)
	var remaining: Array=[]
	for row in result.get("rows",[]):
		if not row is Dictionary or row.get("read_at")!=null: continue
		var row_id: int=int(row.get("id",0))
		if (id>0 and row_id==id) or (through>0 and row_id<=through): continue
		remaining.append(row)
	result.rows=remaining
	result.unread=maxi(0,int(result.get("unread",0))-maxi(0,changed))
	return result
