extends Node
const SESSION_PATH := "user://session.cfg"
var base_url: String = ""
var key: String = ""
var token: String = ""
var refresh_token: String = ""
var expires_at: float = 0.0
var refresh_busy: bool=false
var session_generation: int=0
var signing_out: bool=false
var session_storage_error: bool=false
signal refresh_finished(result: Dictionary)
signal session_invalidated

func configure(url: String, public_key: String) -> void:
	var next_url: String=url.strip_edges().trim_suffix("/")
	var next_key: String=public_key.strip_edges()
	if next_url==base_url and next_key==key and not session_storage_error: return
	session_generation+=1
	base_url = next_url
	key = next_key
	token = ""
	refresh_token = ""
	expires_at = 0.0
	session_storage_error=false
	var cfg := ConfigFile.new()
	if cfg.load(SESSION_PATH) == OK and cfg.get_value("session","url","") == base_url and cfg.get_value("session","key","") == key:
		load_saved_refresh(cfg)

func android_vault():
	if not OS.has_feature("android") or not Engine.has_singleton("JavaClassWrapper"): return null
	return Engine.get_singleton("JavaClassWrapper").wrap("com.godot.game.KroziqSessionVault")

func session_binding() -> String:
	return "kroziq-session-v1|"+base_url+"|"+key.sha256_text()

static func stored_refresh_present(cfg: ConfigFile) -> bool:
	return not str(cfg.get_value("session","refresh_sealed","")).is_empty() or not str(cfg.get_value("session","refresh","")).is_empty()

# Save to a sibling temp file first; Android rename is atomic on the same filesystem.
# Android temp files never contain a new plaintext refresh token.
func save_session_config(cfg: ConfigFile) -> bool:
	var tmp: String=SESSION_PATH+".tmp"
	if cfg.save(tmp)!=OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp)); return false
	var err: int=DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),ProjectSettings.globalize_path(SESSION_PATH))
	if err!=OK: DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return err==OK

func save_refresh(value: String) -> bool:
	var cfg:=ConfigFile.new()
	cfg.set_value("session","url",base_url); cfg.set_value("session","key",key)
	if OS.has_feature("android"):
		if not value.is_empty():
			var vault=android_vault()
			if vault==null: return false
			var sealed: String=str(vault.seal(value,session_binding()))
			if not sealed.begins_with("v1:") or str(vault.open(sealed,session_binding()))!=value: return false
			cfg.set_value("session","refresh_sealed",sealed)
	else:
		cfg.set_value("session","refresh",value)
	return save_session_config(cfg)

func load_saved_refresh(cfg: ConfigFile) -> void:
	var encrypted: String=str(cfg.get_value("session","refresh_sealed",""))
	var legacy: String=str(cfg.get_value("session","refresh",""))
	if OS.has_feature("android"):
		if not encrypted.is_empty():
			var vault=android_vault()
			if vault!=null: refresh_token=str(vault.open(encrypted,session_binding()))
			session_storage_error=refresh_token.is_empty()
		elif not legacy.is_empty():
			# Do not destroy the original until encryption and atomic save succeed.
			if save_refresh(legacy): refresh_token=legacy
			else: session_storage_error=true
	else:
		refresh_token=legacy

func saved_config() -> Dictionary:
	var cfg := ConfigFile.new()
	if cfg.load(SESSION_PATH) != OK: return {}
	return {"url":str(cfg.get_value("session","url","")),"key":str(cfg.get_value("session","key",""))}

func valid_config() -> bool:
	if not base_url.begins_with("https://") or key.is_empty() or key.begins_with("sb_secret_"): return false
	if key.begins_with("sb_publishable_"): return true
	var parts := key.split(".")
	if parts.size()!=3: return false
	var encoded: String = parts[1].replace("-","+").replace("_","/")
	while encoded.length()%4!=0: encoded+="="
	var claims: Variant = JSON.parse_string(Marshalls.base64_to_utf8(encoded))
	return claims is Dictionary and claims.get("role","")=="anon"

func sign_in(allow_guest: bool=true) -> Dictionary:
	if signing_out: return session_changed()
	if not valid_config(): return {"ok":false,"error":"Вкажіть HTTPS URL і публічний publishable або anon ключ"}
	if not token.is_empty() and Time.get_unix_time_from_system()+60<expires_at: return {"ok":true}
	if not refresh_token.is_empty(): return await refresh_session()
	if session_storage_error: return {"ok":false,"error":"Не вдалося відкрити захищену сесію. Спробуйте відновити вхід або вийдіть з акаунта."}
	if not allow_guest: return {"ok":false,"error":"Увійдіть до акаунта або явно виберіть гостьовий вхід"}
	session_generation+=1
	var r: Dictionary = await post("/auth/v1/signup", {}, false)
	if not r.ok: return r
	return accept_session(r)

func refresh_session() -> Dictionary:
	if signing_out: return session_changed()
	var generation: int=session_generation
	if refresh_busy:
		var shared: Dictionary=await refresh_finished
		return shared if generation==session_generation and not signing_out else session_changed()
	if refresh_token.is_empty():
		if session_storage_error: return {"ok":false,"error":"Не вдалося відкрити захищену сесію. Спробуйте відновити вхід або вийдіть з акаунта."}
		return {"ok":false,"error":"Немає збереженої сесії"}
	refresh_busy=true
	var original_url: String=base_url
	var original_refresh: String=refresh_token
	var r: Dictionary = await post("/auth/v1/token?grant_type=refresh_token", {"refresh_token":refresh_token}, false)
	if generation!=session_generation or signing_out or original_url!=base_url or original_refresh!=refresh_token:
		r={"ok":false,"error":"Сесія змінилася"}
	elif r.ok: r=accept_session(r)
	elif terminal_refresh_error(r):
		var cleared: bool=clear_local_session()
		r={"ok":false,"error":"Сесія завершена. Увійдіть знову." if cleared else "Сесія завершена, але не вдалося очистити збережений вхід.","status":401,"session_expired":true}
	refresh_busy=false
	refresh_finished.emit(r)
	return r

func accept_session(r: Dictionary) -> Dictionary:
	if not r.data is Dictionary: return {"ok":false,"error":"Некоректна відповідь авторизації"}
	var next_token: String = str(r.data.get("access_token",""))
	var next_refresh: String = str(r.data.get("refresh_token",""))
	if next_token.is_empty() or next_refresh.is_empty(): return {"ok":false,"error":"Немає токена авторизації"}
	token=next_token
	refresh_token=next_refresh
	expires_at=Time.get_unix_time_from_system()+float(r.data.get("expires_in",3600))
	session_storage_error=not save_refresh(refresh_token)
	if session_storage_error:
		return {"ok":false,"error":"Не вдалося зберегти захищену сесію на пристрої"}
	return {"ok":true}

func call_rpc(name: String, body: Dictionary) -> Dictionary:
	if signing_out: return session_changed()
	var generation: int=session_generation
	if token.is_empty() or Time.get_unix_time_from_system()+60>=expires_at:
		var refreshed: Dictionary = await refresh_session()
		if not refreshed.ok: return refreshed
	if generation!=session_generation or signing_out: return session_changed()
	var sent_token: String=token
	var sent_url: String=base_url
	var r: Dictionary = await post("/rest/v1/rpc/"+name,body,true)
	if sent_url!=base_url or generation!=session_generation or signing_out: return session_changed()
	if int(r.get("status",0))==401:
		if sent_token==token:
			var refreshed: Dictionary=await refresh_session()
			if not refreshed.ok: return refreshed
		elif token.is_empty(): return {"ok":false,"error":"Сесія завершена"}
		if generation!=session_generation or signing_out: return session_changed()
		r=await post("/rest/v1/rpc/"+name,body,true)
	return r if generation==session_generation and not signing_out else session_changed()

func post(path: String, body: Dictionary, authenticated: bool, method: int=HTTPClient.METHOD_POST) -> Dictionary:
	var generation: int=session_generation
	if signing_out and path!="/auth/v1/logout?scope=local": return session_changed()
	if not valid_config():
		return {"ok":false,"error":"Потрібні HTTPS URL та публічний ключ"}
	if authenticated and token.is_empty():
		return {"ok":false,"error":"Потрібна авторизація"}
	var req := HTTPRequest.new()
	add_child(req)
	req.timeout = 12
	req.max_redirects=0
	req.body_size_limit=4194304
	var headers := PackedStringArray(["apikey: " + key,"Content-Type: application/json"])
	if authenticated:
		headers.append("Authorization: Bearer " + token)
	var err := req.request(base_url + path, headers, method, "" if method==HTTPClient.METHOD_GET else JSON.stringify(body))
	if err != OK:
		req.queue_free()
		return {"ok":false,"error":"Помилка HTTP: " + str(err)}
	var res: Array = await req.request_completed
	req.queue_free()
	if generation!=session_generation: return session_changed()
	var raw := (res[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(raw)
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"ok":false,"error":"Немає зв'язку із сервером"}
	if res[1] < 200 or res[1] >= 300:
		return {"ok":false,"error":str(parsed.get("message",parsed.get("msg","HTTP "+str(res[1])))) if parsed is Dictionary else "HTTP "+str(res[1]),"status":res[1],"error_code":str(parsed.get("error_code",parsed.get("code",""))) if parsed is Dictionary else ""}
	return {"ok":true,"data":parsed}

# Passwords are sent over HTTPS only, never stored in config files.
func email_sign_in(email: String,password: String,register: bool=false) -> Dictionary:
	if email.strip_edges().is_empty() or password.is_empty(): return {"ok":false,"error":"Введіть email і пароль"}
	if register and password.length()<8: return {"ok":false,"error":"Пароль має містити щонайменше 8 символів"}
	if signing_out: return session_changed()
	session_generation+=1
	var r: Dictionary=await post("/auth/v1/signup" if register else "/auth/v1/token?grant_type=password",{"email":email.strip_edges(),"password":password},false)
	if not r.ok: return r
	if register and r.data is Dictionary and str(r.data.get("access_token","")).is_empty():
		return {"ok":true,"confirmation_required":true}
	return accept_session(r)

func session_changed() -> Dictionary:
	return {"ok":false,"error":"Сесія змінилася"}

# Only explicit terminal Auth errors invalidate credentials. Network failures,
# rate limits, generic 401 responses and server outages must preserve them.
static func terminal_refresh_error(result: Dictionary) -> bool:
	return int(result.get("status",0)) in [400,401,403,404,422] and str(result.get("error_code","")) in ["refresh_token_not_found","session_not_found","session_expired","user_not_found"]

func clear_local_session() -> bool:
	session_generation+=1
	token=""; refresh_token=""; expires_at=0
	var saved: bool=save_refresh("")
	session_storage_error=not saved
	session_invalidated.emit()
	return saved

func sign_out() -> Dictionary:
	if signing_out: return session_changed()
	# Resolve a saved/expired session before attempting to revoke it.
	if not refresh_token.is_empty() and (token.is_empty() or Time.get_unix_time_from_system()+60>=expires_at):
		var refreshed: Dictionary=await refresh_session()
		if not refreshed.ok and int(refreshed.get("status",0)) not in [400,401,403]: return refreshed
	signing_out=true
	session_generation+=1
	if not token.is_empty():
		var r: Dictionary=await post("/auth/v1/logout?scope=local",{},true)
		if not r.ok and int(r.get("status",0)) not in [401,403]:
			signing_out=false; return r
	var saved: bool=clear_local_session()
	signing_out=false
	if not saved: return {"ok":false,"error":"Не вдалося очистити збережену сесію"}
	return {"ok":true}

func session_saved() -> bool:
	var cfg:=ConfigFile.new()
	return cfg.load(SESSION_PATH)==OK and stored_refresh_present(cfg)

func current_user() -> Dictionary:
	if signing_out: return session_changed()
	var generation: int=session_generation
	if token.is_empty() or Time.get_unix_time_from_system()+60>=expires_at:
		var refreshed: Dictionary=await refresh_session()
		if not refreshed.ok: return refreshed
	if generation!=session_generation or signing_out: return session_changed()
	var sent: String=token
	var origin: String=base_url
	var r: Dictionary=await post("/auth/v1/user",{},true,HTTPClient.METHOD_GET)
	if origin!=base_url or token.is_empty() or generation!=session_generation or signing_out: return session_changed()
	if int(r.get("status",0))==401:
		if token==sent:
			var refreshed: Dictionary=await refresh_session()
			if not refreshed.ok: return refreshed
		if generation!=session_generation or signing_out: return session_changed()
		r=await post("/auth/v1/user",{},true,HTTPClient.METHOD_GET)
	return r if generation==session_generation and not signing_out else session_changed()
