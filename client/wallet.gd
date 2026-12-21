extends Node
const IDS=["hint","time","replace","super"]
const PRICES={"hint":30,"time":40,"replace":50,"super":80}
const NAMES={"hint":"Підказка","time":"+15 секунд","replace":"Заміна літер","super":"Суперпідказка"}
const PACKS={1:180,3:510,5:800,10:1500}
const SAVE_PATH="user://training_wallet.cfg"
var coins:=200
var stock: Dictionary={"hint":0,"time":0,"replace":0,"super":0}
var last_day: String=""
var storage_path: String=SAVE_PATH
func _ready() -> void:
	load_wallet()
func load_wallet() -> void:
	var c:=ConfigFile.new()
	if c.load(storage_path)==OK:
		coins=maxi(0,int(c.get_value("wallet","coins",200)))
		for id in IDS: stock[id]=maxi(0,int(c.get_value("stock",id,0)))
		last_day=str(c.get_value("wallet","day",""))
func save_wallet() -> bool:
	var c:=ConfigFile.new()
	c.set_value("wallet","coins",coins)
	c.set_value("wallet","day",last_day)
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
func claim_daily(day: String) -> bool:
	if day.is_empty() or day<=last_day: return false
	var old:=last_day
	last_day=day; coins+=20
	if save_wallet(): return true
	last_day=old; coins-=20
	return false
