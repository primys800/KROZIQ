extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var commerce=load("res://commerce_catalog.gd")
	if commerce.PRODUCTS.size()!=4 or commerce.can_checkout({"play_enabled":true}) or commerce.can_reward({"ads_enabled":true}):
		push_error("Unintegrated commerce must remain disabled"); quit(1); return
	var adapter=load("res://supabase_adapter.gd").new()
	adapter.base_url="https://test.invalid"; adapter.key="sb_publishable_test"
	var signed: Dictionary=await adapter.sign_in(false)
	if signed.ok or not adapter.token.is_empty():
		push_error("Auto-resume created a guest"); adapter.free(); quit(1); return
	adapter.free()
	var home=load("res://Home.tscn").instantiate()
	get_root().add_child(home)
	await process_frame
	for method in ["show_auth","show_rank","show_friends","show_search","show_active","show_modes","show_difficulty","show_settings","show_rules","show_rewards","begin_tutorial","show_home"]:
		home.call(method)
		await process_frame
		if home.stack.get_child_count()==0:
			push_error("Empty screen: "+method)
			quit(1); return
	home.queue_free()
	await process_frame
	var hub=load("res://OnlineHub.tscn").instantiate()
	get_root().add_child(hub)
	await process_frame
	for index in range(5):
		hub.show_tab(index)
		await process_frame
		if hub.body.get_child_count()==0:
			push_error("Empty online hub tab"); quit(1); return
	hub.account={"user_id":"me","rating":1016,"league":"bronze"}
	hub.tab=3
	hub.clear_body()
	hub.rank_summary=Label.new(); hub.body.add_child(hub.rank_summary)
	hub.result_list=VBoxContainer.new(); hub.body.add_child(hub.result_list)
	hub.render_ranking({"you":{"position":1},"rows":[{"user_id":"me","nickname":"Test","avatar":0,"league":"bronze","games":1,"points":1016,"position":1}]})
	if hub.rank_summary.text!="Ваше місце: 1" or hub.result_list.get_child_count()!=1:
		push_error("Ranking row rendering failed"); quit(1); return
	hub.tab=4
	hub.clear_body()
	hub.inbox_summary=Label.new(); hub.body.add_child(hub.inbox_summary)
	hub.result_list=VBoxContainer.new(); hub.body.add_child(hub.result_list)
	hub.render_inbox({"unread":2,"rows":[{"id":1,"kind":"turn","payload":{"code":"ABC","turn_no":2}},{"id":2,"kind":"fields","payload":{"count":1,"fields":5}}]})
	if hub.inbox_summary.text!="Непрочитаних: 2" or hub.result_list.get_child_count()!=2:
		push_error("Notification inbox rendering failed"); quit(1); return
	hub.queue_free(); await process_frame
	print("Navigation and online hub screens render without online data")
	quit(0)
