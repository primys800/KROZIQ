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

static func normalize(user: Dictionary) -> Dictionary:
	if text_value(user,["id"]).is_empty(): return {}
	var app: Dictionary=user.get("app_metadata",{}) if user.get("app_metadata") is Dictionary else {}
	var meta: Dictionary=user.get("user_metadata",{}) if user.get("user_metadata") is Dictionary else {}
	var provider: String=text_value(app,["provider"])
	var providers: Array=app.get("providers",[]) if app.get("providers") is Array else []
	var google: bool=provider=="google" or providers.has("google")
	var google_data: Dictionary={}
	var identities: Array=user.get("identities",[]) if user.get("identities") is Array else []
	for entry in identities:
		if entry is Dictionary and entry.get("provider","")=="google":
			google=true
			if entry.get("identity_data") is Dictionary: google_data=entry.identity_data
			break
	var guest: bool=bool(user.get("is_anonymous",false))
	var name: String=""
	var photo: String=""
	if google and not guest:
		name=text_value(google_data,["full_name","name"])
		if name.is_empty(): name=text_value(meta,["full_name","name"])
		photo=text_value(google_data,["picture","avatar_url"])
		if not google_photo(photo): photo=text_value(meta,["picture","avatar_url"])
		if not google_photo(photo): photo=""
	return {"provider":"guest" if guest else ("google" if google else ("email" if provider=="email" or providers.has("email") else "other")),"name":name,"photo":photo,"email":text_value(user,["email"])}
