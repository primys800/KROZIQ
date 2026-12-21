extends Node
const Puzzles=preload("res://puzzles.gd")
const SAVE_PATH="user://training_profile.cfg"
var storage_path: String=SAVE_PATH
var nickname: String="Гість"
var avatar: int=0
var last_puzzle: int=-1
var totals: Dictionary={}
var history: Array=[]
const AVATARS=["К","Q","★","♛","Лис","Сова","Кіт","Робот"]
const AVATAR_REQUIREMENTS=["","","","","first_win","words100","streak3","level10"]
var tutorial_done: bool=false
var played_puzzles: Array=[]
var puzzle_bank_version: int=0
const LEVELS=["Легкий","Середній","Складний"]

func _ready() -> void:
	load_profile()
func defaults() -> Dictionary:
	return {"games":0,"wins":0,"losses":0,"draws":0,"correct":0,"wrong":0,"words":0,"seconds":0,"best":0,"streak":0,"best_streak":0,"doubles":0,"boosters":0,"by_level":[0,0,0]}
func load_profile() -> void:
	totals=defaults()
	var cfg:=ConfigFile.new()
	if cfg.load(storage_path)!=OK: return
	nickname=str(cfg.get_value("profile","nickname","Гість"))
	avatar=clampi(int(cfg.get_value("profile","avatar",0)),0,AVATARS.size()-1)
	last_puzzle=int(cfg.get_value("profile","last_puzzle",-1))
	tutorial_done=bool(cfg.get_value("profile","tutorial_done",false))
	var played: Variant=cfg.get_value("profile","played_puzzles",[])
	played_puzzles=played if played is Array else []
	puzzle_bank_version=int(cfg.get_value("profile","puzzle_bank_version",0))
	if puzzle_bank_version!=Puzzles.BOARDS.size():
		played_puzzles.clear(); puzzle_bank_version=Puzzles.BOARDS.size()
	var saved: Variant=cfg.get_value("profile","totals",{})
	if saved is Dictionary:
		for k in totals:
			if saved.has(k): totals[k]=saved[k]
	var rows: Variant=cfg.get_value("profile","history",[])
	if rows is Array: history=rows.slice(0,100)
func save_profile() -> bool:
	var cfg:=ConfigFile.new()
	cfg.set_value("profile","nickname",nickname)
	cfg.set_value("profile","avatar",avatar)
	cfg.set_value("profile","last_puzzle",last_puzzle)
	cfg.set_value("profile","totals",totals)
	cfg.set_value("profile","history",history)
	cfg.set_value("profile","tutorial_done",tutorial_done)
	cfg.set_value("profile","played_puzzles",played_puzzles)
	cfg.set_value("profile","puzzle_bank_version",Puzzles.BOARDS.size())
	return cfg.save(storage_path)==OK
func set_identity(name: String,icon: int) -> bool:
	var clean: String=name.strip_edges().substr(0,24)
	if clean.is_empty(): clean="Гість"
	var old_name:=nickname
	var old_avatar:=avatar
	if not avatar_unlocked(icon): return false
	nickname=clean; avatar=icon
	if save_profile(): return true
	nickname=old_name; avatar=old_avatar
	return false
func next_puzzle() -> int:
	var count: int=Puzzles.BOARDS.size()
	var available: Array=[]
	for i in range(count):
		if not played_puzzles.has(i): available.append(i)
	if available.is_empty():
		played_puzzles.clear()
		for i in range(count): available.append(i)
	if available.size()>1: available.erase(last_puzzle)
	var next: int=available[randi_range(0,available.size()-1)]
	last_puzzle=next; played_puzzles.append(next)
	save_profile()
	return next
func finish_tutorial() -> bool:
	var previous: bool=tutorial_done
	tutorial_done=true
	if save_profile(): return true
	tutorial_done=previous; return false
func xp() -> int:
	return int(totals.get("games",0))*20+int(totals.get("wins",0))*30+int(totals.get("correct",0))+int(totals.get("words",0))*3
func level() -> int:
	return 1+int(xp()/200)
func match_xp(row: Dictionary) -> int:
	return 20+(30 if int(row.score)>int(row.rival) else 0)+int(row.get("correct",0))+int(row.get("words",0))*3
func daily_progress(day: String) -> Dictionary:
	var result: Dictionary={"games":0,"wins":0,"words":0,"correct":0}
	for row in history:
		if str(row.get("date",""))!=day: continue
		result.games+=1; result.wins+=1 if int(row.score)>int(row.rival) else 0
		result.words+=int(row.get("words",0)); result.correct+=int(row.get("correct",0))
	return result
func daily_tasks(day: String) -> Array:
	var p:=daily_progress(day)
	return [
		{"id":"daily:"+day+":games","title":"Три матчі","description":"Завершіть 3 матчі","value":p.games,"target":3,"reward":30,"icon":"history"},
		{"id":"daily:"+day+":win","title":"Переможець дня","description":"Виграйте 1 матч","value":p.wins,"target":1,"reward":25,"icon":"trophy"},
		{"id":"daily:"+day+":words","title":"Майстер слів","description":"Завершіть 10 слів","value":p.words,"target":10,"reward":40,"icon":"stats"},
		{"id":"daily:"+day+":letters","title":"Точний хід","description":"Поставте 30 правильних літер","value":p.correct,"target":30,"reward":25,"icon":"hint"}]
func achievements() -> Array:
	return [
		{"id":"first_win","title":"Перша перемога","description":"Виграйте 1 матч • аватар Лис","value":totals.get("wins",0),"target":1,"reward":30,"icon":"avatar4"},
		{"id":"games10","title":"Постійний гравець","description":"Завершіть 10 матчів","value":totals.get("games",0),"target":10,"reward":50,"icon":"history"},
		{"id":"words100","title":"Знавець слів","description":"Завершіть 100 слів • аватар Сова","value":totals.get("words",0),"target":100,"reward":80,"icon":"avatar5"},
		{"id":"streak3","title":"Серія з трьох","description":"3 перемоги поспіль • аватар Кіт","value":totals.get("best_streak",0),"target":3,"reward":60,"icon":"avatar6"},
		{"id":"streak5","title":"Серія з п'яти","description":"5 перемог поспіль","value":totals.get("best_streak",0),"target":5,"reward":100,"icon":"trophy"},
		{"id":"streak10","title":"Непереможний","description":"10 перемог поспіль","value":totals.get("best_streak",0),"target":10,"reward":200,"icon":"trophy"},
		{"id":"level10","title":"Десятий рівень","description":"Досягніть рівня 10 • аватар Робот","value":level(),"target":10,"reward":120,"icon":"avatar7"},
		{"id":"letters500","title":"500 літер","description":"Поставте 500 правильних літер","value":totals.get("correct",0),"target":500,"reward":100,"icon":"score_star"},
		{"id":"wins50","title":"Чемпіон","description":"Виграйте 50 матчів","value":totals.get("wins",0),"target":50,"reward":250,"icon":"trophy"}]
func avatar_unlocked(index: int) -> bool:
	if index<0 or index>=AVATARS.size(): return false
	var required: String=AVATAR_REQUIREMENTS[index]
	if required.is_empty(): return true
	for item in achievements():
		if item.id==required: return int(item.value)>=int(item.target)
	return false
func claim_task(key: String,day: String,wallet: Node) -> bool:
	for item in daily_tasks(day)+achievements():
		if item.id==key and int(item.value)>=int(item.target):
			return bool(wallet.grant_reward(key,int(item.reward)))
	return false
func record(row: Dictionary) -> bool:
	if totals.is_empty(): totals=defaults()
	var old_totals: Dictionary=totals.duplicate(true)
	var old_history: Array=history.duplicate(true)
	for previous in history:
		if previous.get("id","")==row.id: return true
	var score: int=row.score
	var rival: int=row.rival
	totals.games+=1
	if score>rival:
		totals.wins+=1; totals.streak+=1
		totals.best_streak=maxi(totals.best_streak,totals.streak)
	elif score<rival: totals.losses+=1; totals.streak=0
	else: totals.draws+=1; totals.streak=0
	for k in ["correct","wrong","words","seconds","doubles","boosters"]: totals[k]+=int(row.get(k,0))
	totals.best=maxi(totals.best,score)
	totals.by_level[clampi(int(row.level),0,2)]+=1
	history.push_front(row.duplicate(true))
	if history.size()>100: history.resize(100)
	if save_profile(): return true
	totals=old_totals; history=old_history
	return false
