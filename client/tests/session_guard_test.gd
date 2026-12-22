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
	a.free()
	print("PASS: session generation and logout guards")
	quit(0)
func fail(a: Node,reason: String) -> void:
	a.free()
	push_error(reason)
	quit(1)
