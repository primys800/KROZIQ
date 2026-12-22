extends SceneTree
const Store=preload("res://wallet.gd")
const ActiveFields=preload("res://active_fields.gd")
var failed: bool=false
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var w=Store.new()
	w.storage_path="user://ci_fields.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(w.storage_path))
	w.load_wallet()
	var now: int=2000000000
	check(w.fields==5 and w.can_start_field(now),"five free fields")
	check(w.settle_field_loss("win",false,now)==0 and w.fields==5,"win/draw do not charge")
	check(w.settle_field_loss("loss1",true,now)==1 and w.fields==4 and w.field_next_at==now+1800,"loss consumes one")
	check(w.settle_field_loss("loss1",true,now)==1 and w.fields==4,"idempotent loss")
	for i in range(4): w.settle_field_loss("loss-%d"%i,true,now)
	check(w.fields==0 and not w.can_start_field(now),"zero blocks new match")
	check(not w.can_start_field(now+1799),"no early regeneration")
	check(w.can_start_field(now+1800) and w.fields==1,"one after 30 minutes")
	w.refresh_fields(now+5400)
	check(w.fields==3 and w.field_next_at==now+7200,"offline elapsed recovery")
	w.refresh_fields(now+10000)
	check(w.fields==5 and w.field_next_at==0,"cap at five")
	w.coins=3000
	check(w.buy_field_offer("field",now+10000) and w.extra_fields==1 and w.coins==2550,"paid extra field")
	w.settle_field_loss("loss-after-buy",true,now+10000)
	check(w.buy_field_offer("field",now+10000) and w.fields==5 and w.extra_fields==1 and w.coins==2100,"refill missing field")
	check(w.buy_field_offer("unlimited_fields",now+10000) and w.unlimited_until==now+31600 and w.coins==300,"six hour pass")
	check(w.settle_field_loss("protected",true,now+10001)==0 and w.fields==5,"unlimited protects loss")
	check(w.settle_field_loss("protected",true,now+31600)==0 and w.fields==5,"protected result not charged again")
	check(w.settle_field_loss("expired",true,now+31600)==1 and w.fields==4,"expiry re-enables deduction")
	check(not w.buy_field_offer("unlimited_fields",now+31600) and w.coins==300,"insufficient funds")
	var restored=Store.new(); restored.storage_path=w.storage_path; restored.load_wallet()
	check(restored.fields==4 and restored.extra_fields==1 and restored.unlimited_until==now+31600 and restored.coins==300,"field state persists")
	check(restored.settle_field_loss("expired",true,now+31600)==1 and restored.fields==4,"loss id survives restart")
	check(not restored.buy("field",1),"field not an in-game booster")
	var registry=ActiveFields.new()
	registry.remember("a","AAA"); registry.remember("b","BBB"); registry.remember("c","CCC")
	check(registry.due_count()==0,"unknown status never alerts")
	registry.update_state("a",{"status":"playing","turn_no":1,"you":"me","turn_player":"me"})
	registry.update_state("b",{"status":"playing","turn_no":2,"you":"me","turn_player":"other"})
	registry.update_state("c",{"status":"playing","turn_no":3,"you":"me","turn_player":"me"})
	check(registry.due_count()==2 and registry.due_count("a")==1,"other field indicator")
	check(registry.due_ids("a")==["c"],"next match excludes current and opponents turn")
	registry.keep_drafts("a",{0:"2:3"})
	registry.update_state("a",{"status":"playing","turn_no":1,"you":"me","turn_player":"me"})
	check(registry.entries.a.drafts.get(0)=="2:3","draft survives same turn")
	registry.update_state("a",{"status":"playing","turn_no":2,"you":"me","turn_player":"other"})
	check(registry.entries.a.drafts.is_empty() and registry.due_count()==1,"turn change invalidates old draft")
	registry.update_state("c",{"status":"finished","turn_no":3,"you":"me","turn_player":"me"})
	check(registry.due_count()==0,"finished match no alert")
	var fresh=ActiveFields.new(); fresh.remember("stale","OLD"); fresh.update_state("stale",{"status":"playing","you":"me","turn_player":"me"})
	fresh.reconcile_list([{"id":"new","code":"NEW","status":"playing","you":"me","turn_player":"me"},{"id":"waiting","status":"waiting"}])
	check(fresh.due_ids()==["new"] and not fresh.entries.has("stale"),"server list reconciles stale alerts")
	fresh.reconcile_list([{"id":"new","status":"finished"}])
	check(fresh.due_count()==0,"finished and vanished rooms removed")
	var cache=ActiveFields.new(); cache.import_rooms(registry.export_rooms())
	check(cache.entries.size()==3 and cache.due_count()==0,"room IDs persist without stale alert")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(w.storage_path))
	w.free(); restored.free()
	await check_ui()
	print("Fields: five slots, 30-minute refill, paid reserve, six-hour pass, idempotent loss, persisted state and multi-room indicators")
	quit(1 if failed else 0)

func check_ui() -> void:
	var wallet=get_root().get_node("Wallet")
	var old_path: String=wallet.storage_path
	var before: Dictionary=wallet.field_state()
	wallet.storage_path="user://ci_fields_ui.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wallet.storage_path))
	wallet.fields=1; wallet.extra_fields=0; wallet.field_next_at=0
	wallet.unlimited_until=0; wallet.field_results={}; wallet.coins=3000
	var old_claims: Dictionary=wallet.reward_claims.duplicate()
	var screen=load("res://Offline.tscn").instantiate()
	get_root().add_child(screen)
	await process_frame
	check(wallet.fields==1,"entering match does not spend a field")
	screen.game.scores[0]=0; screen.game.scores[1]=1
	screen.save_match_stats()
	check(wallet.fields==1,"unfinished match does not spend")
	screen.game.finished=true; screen.match_saved=true
	screen.save_match_stats(); screen.save_match_stats()
	check(wallet.fields==0 and screen.field_loss==1,"completed defeat charged exactly once")
	var old_id: String=screen.match_id
	screen.restart()
	check(screen.match_id==old_id,"restart blocked at zero")
	screen.queue_free(); await process_frame
	var home=load("res://Home.tscn").instantiate()
	get_root().add_child(home)
	await process_frame
	home.start_bot(1)
	check(is_instance_valid(home.fields_overlay),"zero fields opens refill dialog")
	home.queue_free(); await process_frame
	wallet.shop_initial_tab=3
	var shop=load("res://Shop.tscn").instantiate()
	get_root().add_child(shop)
	for frame in range(4): await process_frame
	check(shop.tab==3 and shop.field_offer_buttons.size()==2,"shop-only field offers")
	shop.field_offer_buttons.field.pressed.emit()
	check(wallet.fields==1 and wallet.coins==2550 and shop.notice_title.text=="Покупка вдала!","purchase restores field")
	shop.close_notice()
	shop.field_offer_buttons.unlimited_fields.pressed.emit()
	check(wallet.unlimited_active() and wallet.coins==750,"unlimited offer activates")
	shop.queue_free(); await process_frame
	wallet.restore_field_state(before); wallet.reward_claims=old_claims; wallet.storage_path=old_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://ci_fields_ui.cfg"))
