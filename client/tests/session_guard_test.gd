extends SceneTree
const Adapter=preload("res://supabase_adapter.gd")
func _initialize() -> void:
	var a=Adapter.new()
	a.configure("https://example.invalid","sb_publishable_fixture")
	var first: int=a.session_generation
	a.configure("https://example.invalid","sb_publishable_fixture")
	if a.session_generation!=first: fail(a,"Same endpoint reset session"); return
	a.configure("https://other.invalid","sb_publishable_fixture")
	if a.session_generation!=first+1: fail(a,"Endpoint switch must invalidate pending requests"); return
	a.signing_out=true
	var r: Dictionary=await a.call_rpc("kroziq_account",{})
	if r.ok or r.error!="Сесія змінилася": fail(a,"Request during logout"); return
	r=await a.refresh_session()
	if r.ok: fail(a,"Refresh during logout"); return
	for code in ["refresh_token_not_found","session_not_found","session_expired","user_not_found"]:
		if not Adapter.terminal_refresh_error({"status":400,"error_code":code}): fail(a,"Terminal auth error not recognized"); return
	for result in [{"status":0},{"status":429,"error_code":"session_expired"},{"status":503,"error_code":"session_expired"},{"status":401},{"status":400,"error_code":"refresh_token_already_used"}]:
		if Adapter.terminal_refresh_error(result): fail(a,"Transient or ambiguous error cleared credentials"); return
	var cfg:=ConfigFile.new()
	if Adapter.stored_refresh_present(cfg): fail(a,"Empty config reports saved session"); return
	cfg.set_value("session","refresh","legacy-test")
	if not Adapter.stored_refresh_present(cfg): fail(a,"Legacy session not detected"); return
	cfg.erase_section_key("session","refresh")
	cfg.set_value("session","refresh_sealed","v1:fixture")
	if not Adapter.stored_refresh_present(cfg): fail(a,"Encrypted session not detected"); return
	a.free()
	print("PASS: session generation, logout guards and refresh error classification")
	quit(0)
func fail(a: Node,reason: String) -> void:
	a.free()
	push_error(reason)
	quit(1)
