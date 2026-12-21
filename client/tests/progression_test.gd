extends SceneTree
const Store=preload("res://profile_store.gd")
const WalletStore=preload("res://wallet.gd")
var failed:=false
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var wallet=get_root().get_node("Wallet")
	var backup: Dictionary={"path":wallet.storage_path,"coins":wallet.coins,"stock":wallet.stock.duplicate(),"last_day":wallet.last_day,"streak":wallet.daily_streak,"claims":wallet.reward_claims.duplicate()}
	wallet.storage_path="user://ci_progress_wallet.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wallet.storage_path))
	wallet.coins=200; wallet.last_day=""; wallet.daily_streak=0; wallet.reward_claims={}
	var p=Store.new(); p.storage_path="user://ci_progress_profile.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.storage_path))
	p.load_profile()
	check(p.level()==1 and p.xp()==0 and not p.avatar_unlocked(4),"new profile and avatar locks")
	check(not p.set_identity("Тест",4),"locked avatar rejected")
	check(not p.claim_task("first_win","2026-12-21",wallet),"unearned achievement rejected")
	check(wallet.daily_reward("2026-12-20")==20 and wallet.claim_daily("2026-12-20"),"first login reward")
	check(not wallet.claim_daily("2026-12-20") and wallet.daily_reward("2026-12-21")==25,"next login reward")
	check(wallet.claim_daily("2026-12-21") and wallet.coins==245 and wallet.daily_streak==2,"two login days")
	check(wallet.daily_reward("2026-12-23")==20 and wallet.claim_daily("2026-12-23") and wallet.daily_streak==1,"missed day resets streak")
	for i in range(3):
		var row: Dictionary={"id":"progress-test-%d"%i,"score":80,"rival":20,"level":1,"puzzle":i,"seconds":100,"correct":30,"wrong":3,"words":10,"doubles":1,"boosters":1,"date":"2026-12-21"}
		check(p.record(row) and p.record(row),"idempotent record")
	check(p.totals.games==3 and p.xp()==330 and p.level()==2,"XP computed from unique matches")
	check(p.avatar_unlocked(4) and p.avatar_unlocked(6) and not p.avatar_unlocked(5),"earned avatars unlock")
	check(p.set_identity("Майстер",6),"earned avatar accepted")
	check(p.claim_task("first_win","2026-12-21",wallet) and not p.claim_task("first_win","2026-12-21",wallet),"achievement claim once")
	check(p.claim_task("streak3","2026-12-21",wallet) and not p.claim_task("streak3","2026-12-21",wallet),"win streak claim once")
	for item in p.daily_tasks("2026-12-21"):
		check(p.claim_task(item.id,"2026-12-21",wallet) and not p.claim_task(item.id,"2026-12-21",wallet),"daily mission claim once")
	check(not p.claim_task("daily:2026-12-22:games","2026-12-22",wallet),"daily rollover")
	check(wallet.coins==475,"reward balance")
	check(p.finish_tutorial(),"tutorial flag save")
	var seen: Dictionary={}
	for i in range(40):
		var index: int=p.next_puzzle()
		check(not seen.has(index),"no repeated board in cycle")
		seen[index]=true
	var restored=Store.new(); restored.storage_path=p.storage_path; restored.load_profile()
	check(restored.xp()==330 and restored.avatar==6 and restored.tutorial_done and restored.played_puzzles.size()==40,"profile progress persists")
	var restored_wallet=WalletStore.new(); restored_wallet.storage_path=wallet.storage_path; restored_wallet.load_wallet()
	check(restored_wallet.coins==475 and restored_wallet.reward_claims.size()==6 and restored_wallet.daily_streak==1,"rewards and streak persist")
	var home=load("res://Home.tscn").instantiate()
	get_root().add_child(home); home.show_rewards(0)
	await process_frame
	home.show_rewards(1); await process_frame
	home.begin_tutorial(); await process_frame
	for step in range(1,4):
		home.tutorial_advance(step); await process_frame
	check(home.tutorial_step==3,"interactive tutorial progression")
	home.queue_free(); await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.storage_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(wallet.storage_path))
	wallet.storage_path=backup.path; wallet.coins=backup.coins; wallet.stock=backup.stock
	wallet.last_day=backup.last_day; wallet.daily_streak=backup.streak; wallet.reward_claims=backup.claims
	p.free(); restored.free(); restored_wallet.free()
	print("Progression: XP, avatar locks, streaks, rewards, tutorial and puzzle rotation verified")
	quit(1 if failed else 0)
