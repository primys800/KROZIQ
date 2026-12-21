extends RefCounted

static func text_value(data: Dictionary, keys: Array) -> String:
	for k in keys:
		var value: Variant=data.get(k)
		if value is String and not value.strip_edges().is_empty(): return value.strip_edges()
	return ""

static func google_photo(url: String) -> bool:
	# Only the known Google image hosts, never arbitrary metadata URLs or redirects.
	if url.length()>2048 or url.contains("\\") or url.contains("@"): return false
	return url.begins_with("https://lh3.googleusercontent.com/") or url.begins_with("https://lh4.googleusercontent.com/") or url.begins_with("https://lh5.googleusercontent.com/") or url.begins_with("https://lh6.googleusercontent.com/")

static func facebook_photo(url: String) -> bool:
	# Allow direct HTTPS Meta CDN images only; never Graph URLs, redirects or tokens.
	if not url.begins_with("https://") or url.length()>2048 or url.contains("@") or url.contains("\\") or url.contains("#") or url.to_lower().contains("access_token"): return false
	var rest: String=url.substr(8)
	var slash: int=rest.find("/")
	if slash<1: return false
	var host: String=rest.left(slash).to_lower()
	if not host.ends_with(".fbcdn.net") and not host.ends_with(".fbsbx.com"): return false
	for letter in host:
		if not "abcdefghijklmnopqrstuvwxyz0123456789.-".contains(letter): return false
	return true

static func allowed_photo(url: String) -> bool:
	return google_photo(url) or facebook_photo(url)

static func normalize(user: Dictionary) -> Dictionary:
	if text_value(user,["id"]).is_empty(): return {}
	var app: Dictionary=user.get("app_metadata",{}) if user.get("app_metadata") is Dictionary else {}
	var meta: Dictionary=user.get("user_metadata",{}) if user.get("user_metadata") is Dictionary else {}
	var provider: String=text_value(app,["provider"])
	var providers: Array=app.get("providers",[]) if app.get("providers") is Array else []
	var identity_data: Dictionary={}
	var by_provider: Dictionary={}
	var identities: Array=user.get("identities",[]) if user.get("identities") is Array else []
	for entry in identities:
		if entry is Dictionary and entry.get("identity_data") is Dictionary:
			by_provider[str(entry.get("provider",""))]=entry.identity_data
	if provider not in ["google","facebook"]:
		if providers.has("google") or by_provider.has("google"): provider="google"
		elif providers.has("facebook") or by_provider.has("facebook"): provider="facebook"
	identity_data=by_provider.get(provider,{})
	var guest: bool=bool(user.get("is_anonymous",false))
	var name: String=""
	var photo: String=""
	if provider in ["google","facebook"] and not guest:
		name=text_value(identity_data,["full_name","name"])
		if name.is_empty(): name=text_value(meta,["full_name","name"])
		photo=text_value(identity_data,["picture","avatar_url"])
		if not allowed_photo(photo): photo=text_value(meta,["picture","avatar_url"])
		if not allowed_photo(photo): photo=""
	var linked: Array[String]=[]
	if not guest:
		for method in ["google","facebook","email"]:
			if providers.has(method) or by_provider.has(method) or provider==method:
				linked.append(method)
	return {"providers":linked,"provider":"guest" if guest else (provider if provider in ["google","facebook"] else ("email" if provider=="email" or providers.has("email") else "other")),"name":name,"photo":photo,"email":text_value(user,["email"])}
