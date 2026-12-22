extends Control
const Style=preload("res://ui_style.gd")
const LABELS={
 "login":["Щоденний вхід","Отримайте бонус за вхід","gift"],
 "games":["Три матчі","Завершіть 3 зіграні онлайн-матчі","history"],
 "win":["Переможець дня","Виграйте 1 зіграний онлайн-матч","trophy"],
 "words":["Майстер слів","Завершіть 10 слів","stats"],
 "letters":["Точний хід","Поставте 30 правильних літер","hint"],
 "first_win":["Перша перемога","Виграйте 1 матч","trophy"],
 "games10":["Постійний гравець","Завершіть 10 матчів","history"],
 "words100":["Знавець слів","Завершіть 100 слів","stats"],
 "streak3":["Серія з трьох","3 перемоги поспіль","trophy"],
 "streak5":["Серія з п'яти","5 перемог поспіль","trophy"],
 "streak10":["Непереможний","10 перемог поспіль","trophy"],
 "level10":["Десятий рівень","Досягніть рівня 10","score_star"],
 "letters500":["500 літер","Поставте 500 правильних літер","hint"],
 "wins50":["Чемпіон","Виграйте 50 матчів","trophy"]}
var auto_load: bool=true
var data: Dictionary={}
var scope: String=""
var busy: bool=false
var selected: int=0
var status: String="Завантаження онлайн-нагород…"
var stack: VBoxContainer
var body: VBoxContainer
var buttons: Dictionary={}
var tabs: Array[Button]=[]
var balance: Label
var message: Label
func _ready() -> void:
	stack=Style.layout(self,true)
	var head:=HBoxContainer.new(); stack.add_child(head)
	var back:=Button.new(); back.text="←"; back.custom_minimum_size=Vector2(54,48); Style.button(back); back.pressed.connect(go_home); head.add_child(back)
	var title:=Style.heading("Завдання та нагороди",26); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; head.add_child(title)
	balance=Style.heading("— KRO",20); head.add_child(balance)
	var row:=HBoxContainer.new(); stack.add_child(row)
	for i in range(2):
		var b:=Button.new(); b.text=["Щоденні","Досягнення"][i]; b.custom_minimum_size.y=52; b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		b.pressed.connect(show_tab.bind(i)); row.add_child(b); tabs.append(b)
	message=Style.label(status,16); message.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; stack.add_child(message)
	var scroll:=ScrollContainer.new(); Style.setup_scroll(scroll); stack.add_child(scroll)
	var inset:=MarginContainer.new(); inset.size_flags_horizontal=Control.SIZE_EXPAND_FILL; scroll.add_child(inset)
	inset.add_theme_constant_override("margin_bottom",20); inset.add_theme_constant_override("margin_right",8)
	body=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",10); inset.add_child(body)
	show_tab(0)
	if auto_load: refresh.call_deferred()
func card() -> VBoxContainer:
	var panel:=PanelContainer.new(); panel.add_theme_stylebox_override("panel",Style.panel(Color("#f5fbff"),Color.WHITE,22)); body.add_child(panel)
	var col:=VBoxContainer.new(); panel.add_child(col); return col
func button(parent: VBoxContainer,caption: String,callback: Callable,enabled: bool=true) -> Button:
	var b:=Button.new(); b.text=caption; b.custom_minimum_size.y=52; Style.button(b,Style.TEAL,Color.WHITE,19)
	b.disabled=not enabled; b.pressed.connect(callback); parent.add_child(b); return b
func show_tab(index: int) -> void:
	selected=index; render()
func render() -> void:
	for c in body.get_children(): body.remove_child(c); c.queue_free()
	buttons.clear()
	for i in range(tabs.size()): Style.button(tabs[i],Style.TEAL if selected==i else Color.WHITE,Color.WHITE if selected==i else Style.NAVY,19)
	message.text=status
	balance.text="— KRO" if data.is_empty() else "%d KRO"%int(data.get("coins",0))
	if data.is_empty():
		var col:=card()
		button(col,"Оновити" if Network.has_saved_session() else "Увійти до акаунта",connect_or_refresh,not busy)
	else:
		var summary:=card()
		summary.add_child(Style.heading("Рівень %d • %d XP"%[int(data.level),int(data.xp)],23))
		summary.add_child(Style.progress_bar(int(data.xp)%200,200))
		summary.add_child(Style.label("Серверний день: "+str(data.day)+" • Київ",16))
		for item in data.get("tasks",[]):
			var id: String=str(item.id)
			if not LABELS.has(id) or (str(item.period)==str(data.day))!=(selected==0): continue
			var col:=card(); var row:=HBoxContainer.new(); col.add_child(row)
			var meta: Array=LABELS[id]; row.add_child(Style.art(meta[2],Vector2(62,62)))
			var details:=VBoxContainer.new(); details.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(details)
			details.add_child(Style.heading(meta[0],22))
			var desc:=Style.label(meta[1],17); desc.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; details.add_child(desc)
			if id=="login": details.add_child(Style.label("Серія: %d днів"%int(data.login_streak),16))
			else:
				col.add_child(Style.progress_bar(int(item.value),int(item.target)))
				col.add_child(Style.label("%d / %d"%[mini(int(item.value),int(item.target)),int(item.target)],17))
			var done: bool=bool(item.claimed)
			buttons[id]=button(col,"Отримано" if done else "Отримати +%d KRO"%int(item.reward),claim.bind(id,str(item.period)),not busy and not done and int(item.value)>=int(item.target))
		button(body,"Оновити прогрес",refresh,not busy)
	button(body,"Нагороди тренування",open_training,not busy)
	Style.touch_scroll_content(body.get_parent())
func connect_or_refresh() -> void:
	if busy: return
	if Network.has_saved_session(): await refresh()
	else:
		Network.hub_tab=0; get_tree().change_scene_to_file("res://OnlineHub.tscn")
func refresh() -> void:
	if busy: return
	busy=true; status="Завантаження онлайн-нагород…"; render()
	var session: Dictionary=await Network.resume_session()
	if not is_inside_tree(): return
	if not session.ok:
		busy=false; data={}; status="Увійдіть до акаунта або перевірте інтернет."; render(); return
	var expected: String=Network.account_scope()
	var r: Dictionary=await Network.rewards()
	if not is_inside_tree(): return
	busy=false
	if not r.ok or expected.is_empty() or expected!=Network.account_scope():
		data={}; status="Онлайн-нагороди недоступні. Перевірте сервер або інтернет."; render(); return
	scope=expected; data=r.data; status="Нагороди надходять на онлайн-баланс."; render()
func claim(id: String,period: String) -> void:
	if busy or scope.is_empty() or scope!=Network.account_scope(): return
	busy=true; status="Перевіряємо нагороду…"; render()
	var r: Dictionary=await Network.claim_online_reward(id,period)
	if not is_inside_tree(): return
	if scope!=Network.account_scope():
		busy=false; data={}; status="Акаунт змінився."; render(); return
	if not r.ok:
		busy=false; status="Не вдалося підтвердити нагороду. Оновіть прогрес."; render(); return
	data=r.data
	var current: Dictionary=await Network.account()
	if not is_inside_tree(): return
	if scope!=Network.account_scope():
		busy=false; data={}; status="Акаунт змінився."; render(); return
	if current.ok: data.coins=current.data.coins
	busy=false
	status="Отримано +%d KRO!"%int(data.get("awarded",0)) if int(data.get("awarded",0))>0 else "Нагорода вже отримана."
	render()
func go_home() -> void:
	if not busy: get_tree().change_scene_to_file("res://Home.tscn")
func open_training() -> void:
	if busy: return
	Network.training_rewards_requested=true; go_home()
