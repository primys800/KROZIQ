extends Node
const IDS=["hint","time","replace","super"]
const PRICES={"hint":30,"time":40,"replace":50,"super":80}
const NAMES={"hint":"Підказка","time":"+15 секунд","replace":"Заміна літер","super":"Суперпідказка"}
const PACKS={1:180,3:510,5:800,10:1500}
const SAVE_PATH="user://training_wallet.cfg"
var coins:=200
var stock: Dictionary={"hint":0,"time":0,"replace":0,"super":0}
var last_day: String=""
var daily_streak: int=0
var reward_claims: Dictionary={}
var storage_path: String=SAVE_PATH
func _ready() -> void:
	load_wallet()
func load_wallet() -> void:
	var c:=ConfigFile.new()
	if c.load(storage_path)==OK:
		coins=maxi(0,int(c.get_value("wallet","coins",200)))
		for id in IDS: stock[id]=maxi(0,int(c.get_value("stock",id,0)))
		last_day=str(c.get_value("wallet","day",""))
		daily_streak=maxi(0,int(c.get_value("wallet","daily_streak",1 if not last_day.is_empty() else 0)))
		var claims: Variant=c.get_value("wallet","reward_claims",{})
		reward_claims=claims if claims is Dictionary else {}
func save_wallet() -> bool:
	var c:=ConfigFile.new()
	c.set_value("wallet","coins",coins)
	c.set_value("wallet","day",last_day)
	c.set_value("wallet","daily_streak",daily_streak)
	c.set_value("wallet","reward_claims",reward_claims)
	for id in IDS: c.set_value("stock",id,stock[id])
	return c.save(storage_path)==OK
func price(id: String,quantity: int) -> int:
	if not PRICES.has(id) or quantity not in [1,2,5]: return -1
	return int(PRICES[id])*quantity*(9 if quantity==5 else 10)/10
func buy(id: String,quantity: int) -> bool:
	var cost:=price(id,quantity)
	if cost<0 or coins<cost: return false
	coins-=cost; stock[id]+=quantity
	if save_wallet(): return true
	coins+=cost; stock[id]-=quantity
	return false
func buy_pack(quantity: int) -> bool:
	if not PACKS.has(quantity) or coins<int(PACKS[quantity]): return false
	var cost: int=PACKS[quantity]
	coins-=cost
	for id in IDS: stock[id]+=quantity
	if save_wallet(): return true
	coins+=cost
	for id in IDS: stock[id]-=quantity
	return false
func consume(id: String) -> bool:
	if not stock.has(id) or int(stock[id])<=0: return false
	stock[id]-=1
	if save_wallet(): return true
	stock[id]+=1
	return false
func next_daily_streak(day: String) -> int:
	if last_day.is_empty(): return 1
	if day<=last_day: return daily_streak
	var previous: int=Time.get_unix_time_from_datetime_string(last_day+"T00:00:00")
	var current: int=Time.get_unix_time_from_datetime_string(day+"T00:00:00")
	return daily_streak+1 if current-previous==86400 else 1
func daily_reward(day: String) -> int:
	return 20+5*(clampi(next_daily_streak(day),1,7)-1)
func claim_daily(day: String) -> bool:
	if day.is_empty() or day<=last_day: return false
	var old:=last_day
	var old_streak:=daily_streak
	var amount:=daily_reward(day)
	daily_streak=next_daily_streak(day)
	last_day=day; coins+=amount
	if save_wallet(): return true
	last_day=old; daily_streak=old_streak; coins-=amount
	return false
func grant_reward(key: String,amount: int) -> bool:
	if key.is_empty() or amount<=0 or reward_claims.has(key): return false
	coins+=amount; reward_claims[key]=amount
	if save_wallet(): return true
	coins-=amount; reward_claims.erase(key)
	return false

# Award match points as KRO only after the completed match is persisted.
func settle_match(match_id: String,score: int,completed: bool) -> int:
	if not completed or match_id.is_empty() or score<=0: return 0
	var key: String="match:"+match_id
	if reward_claims.has(key): return int(reward_claims[key])
	return score if grant_reward(key,score) else 0
