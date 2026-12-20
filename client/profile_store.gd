extends Node
const Puzzles=preload("res://puzzles.gd")
const SAVE_PATH="user://training_profile.cfg"
var storage_path: String=SAVE_PATH
var nickname: String="Гість"
var avatar: int=0
var last_puzzle: int=-1
var totals: Dictionary={}
var history: Array=[]
const AVATARS=["К","Q","★","♛"]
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
	return cfg.save(storage_path)==OK
func set_identity(name: String,icon: int) -> bool:
	var clean: String=name.strip_edges().substr(0,24)
	if clean.is_empty(): clean="Гість"
	var old_name:=nickname
	var old_avatar:=avatar
	nickname=clean; avatar=clampi(icon,0,AVATARS.size()-1)
	if save_profile(): return true
	nickname=old_name; avatar=old_avatar
	return false
func next_puzzle() -> int:
	var count: int=Puzzles.BOARDS.size()
	var next: int=randi_range(0,count-1)
	if next==last_puzzle: next=(next+1)%count
	last_puzzle=next
	save_profile()
	return next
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
