extends Node
# This is the provider-neutral interface used by the scene. Swap the adapter here.
var adapter = preload("res://supabase_adapter.gd").new()

func _ready() -> void:
	add_child(adapter)

func configure(url: String, public_key: String) -> void:
	adapter.configure(url, public_key)

func sign_in() -> Dictionary:
	return await adapter.sign_in()

func create_room() -> Dictionary:
	return await adapter.call_rpc("kroziq_create", {})

func join_room(code: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_join", {"room_code":code})

func state(id: String) -> Dictionary:
	return await adapter.call_rpc("kroziq_state", {"match_id":id})

func submit(id: String, turn: int, request_id: String, placements: Array) -> Dictionary:
	return await adapter.call_rpc("kroziq_submit", {"match_id":id,"expected_turn":turn,"request_id":request_id,"placements":placements})

func saved_config() -> Dictionary:
	return adapter.saved_config()
