extends Node
const IDS=["hint","time","replace","super"]
const PRICES={"hint":180,"time":220,"replace":260,"super":400}
const NAMES={"hint":"Підказка","time":"+15 секунд","replace":"Заміна літер","super":"Суперпідказка"}
const PACKS={1:1000,3:2850,5:4500,10:8500}
const SAVE_PATH="user://training_wallet.cfg"
const FIELD_MAX: int=5
const FIELD_REGEN: int=1800
const FIELD_UNLIMITED_SECONDS: int=21600
const FIELD_PRICE: int=450
const FIELD_UNLIMITED_PRICE: int=1800
const STARTING_COINS: int=50
const MATCH_REWARD_PERCENT: int=70
var fields: int=5
var extra_fields: int=0
var field_next_at: int=0
var unlimited_until: int=0
var field_results: Dictionary={}
var shop_initial_tab: int=0
var coins:=STARTING_COINS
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
		coins=maxi(0,int(c.get_value("wallet","coins",STARTING_COINS)))
		for id in IDS: stock[id]=maxi(0,int(c.get_value("stock",id,0)))
		last_day=str(c.get_value("wallet","day",""))
		daily_streak=maxi(0,int(c.get_value("wallet","daily_streak",1 if not last_day.is_empty() else 0)))
		var claims: Variant=c.get_value("wallet","reward_claims",{})
		reward_claims=claims if claims is Dictionary else {}
		fields=clampi(int(c.get_value("fields","count",5)),0,FIELD_MAX)
		extra_fields=maxi(0,int(c.get_value("fields","extra",0)))
		field_next_at=maxi(0,int(c.get_value("fields","next",0)))
		unlimited_until=maxi(0,int(c.get_value("fields","unlimited_until",0)))
		var settled: Variant=c.get_value("fields","results",{})
		field_results=settled if settled is Dictionary else {}
func save_wallet() -> bool:
	var c:=ConfigFile.new()
	c.set_value("wallet","coins",coins)
	c.set_value("wallet","day",last_day)
	c.set_value("wallet","daily_streak",daily_streak)
	c.set_value("wallet","reward_claims",reward_claims)
	for id in IDS: c.set_value("stock",id,stock[id])
	c.set_value("fields","count",fields)
	c.set_value("fields","extra",extra_fields)
	c.set_value("fields","next",field_next_at)
	c.set_value("fields","unlimited_until",unlimited_until)
	c.set_value("fields","results",field_results)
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

# Award floor(score × 0.7) only after completion; saved claims retain their original amount.
static func match_reward(score: int) -> int:
	return maxi(0,score)*MATCH_REWARD_PERCENT/100
func settle_match(match_id: String,score: int,completed: bool) -> int:
	if not completed or match_id.is_empty() or score<=0: return 0
	var key: String="match:"+match_id
	if reward_claims.has(key): return int(reward_claims[key])
	var reward: int=match_reward(score)
	return reward if grant_reward(key,reward) else 0

func field_now(now: int=-1) -> int:
	return int(Time.get_unix_time_from_system()) if now<0 else now
func field_state() -> Dictionary:
	return {"fields":fields,"extra":extra_fields,"next":field_next_at,"unlimited":unlimited_until,"coins":coins,"results":field_results.duplicate()}
func restore_field_state(state: Dictionary) -> void:
	fields=state.fields; extra_fields=state.extra; field_next_at=state.next
	unlimited_until=state.unlimited; coins=state.coins; field_results=state.results.duplicate()
func refresh_fields(now: int=-1,persist: bool=true) -> void:
	now=field_now(now)
	var before: Dictionary=field_state()
	if fields>=FIELD_MAX:
		fields=FIELD_MAX; field_next_at=0
	elif field_next_at<=0:
		field_next_at=now+FIELD_REGEN
	elif now>=field_next_at:
		var recovered: int=mini(FIELD_MAX-fields,1+int((now-field_next_at)/FIELD_REGEN))
		fields+=recovered
		field_next_at=0 if fields==FIELD_MAX else field_next_at+recovered*FIELD_REGEN
	if persist and (before.fields!=fields or before.next!=field_next_at):
		if not save_wallet(): restore_field_state(before)
func unlimited_active(now: int=-1) -> bool:
	return unlimited_until>field_now(now)
func can_start_field(now: int=-1) -> bool:
	refresh_fields(now)
	return unlimited_active(now) or fields+extra_fields>0
func field_clock(seconds: int) -> String:
	var left: int=maxi(0,seconds)
	return "%02d:%02d"%[int(left/60),left%60] if left<3600 else "%02d:%02d:%02d"%[int(left/3600),int(left/60)%60,left%60]
func field_short(now: int=-1) -> String:
	refresh_fields(now)
	if unlimited_active(now): return "∞"
	return "%d/5"%fields+(" +%d"%extra_fields if extra_fields>0 else "")
func field_status(now: int=-1) -> String:
	now=field_now(now)
	var value: String=field_short(now)
	if unlimited_active(now): return "Поля ∞ • "+field_clock(unlimited_until-now)
	if fields<FIELD_MAX: return "Поля "+value+" • +1 через "+field_clock(field_next_at-now)
	return "Поля "+value+" • повний запас"
func buy_field_offer(id: String,now: int=-1) -> bool:
	now=field_now(now)
	var cost: int=FIELD_PRICE if id=="field" else (FIELD_UNLIMITED_PRICE if id=="unlimited_fields" else -1)
	if cost<0 or coins<cost: return false
	var before: Dictionary=field_state()
	refresh_fields(now,false)
	coins-=cost
	if id=="field":
		if fields<FIELD_MAX:
			fields+=1
			if fields==FIELD_MAX: field_next_at=0
		else: extra_fields+=1
	else:
		unlimited_until=maxi(now,unlimited_until)+FIELD_UNLIMITED_SECONDS
	if save_wallet(): return true
	restore_field_state(before); return false
# A resolved loss is charged once. Wins/draws never consume fields.
func settle_field_loss(id: String,lost: bool,now: int=-1) -> int:
	if not lost or id.is_empty(): return 0
	if field_results.has(id): return int(field_results[id])
	now=field_now(now)
	var before: Dictionary=field_state()
	refresh_fields(now,false)
	var spent: int=0
	if not unlimited_active(now):
		if fields>0:
			if fields==FIELD_MAX or field_next_at<=0: field_next_at=now+FIELD_REGEN
			fields-=1; spent=1
		elif extra_fields>0:
			extra_fields-=1; spent=1
	field_results[id]=spent
	if save_wallet(): return spent
	restore_field_state(before); return -1
