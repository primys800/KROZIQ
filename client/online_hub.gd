extends Control
const Style=preload("res://ui_style.gd")
const NoticeText=preload("res://notification_text.gd")
const AuthIdentity=preload("res://auth_identity.gd")
var auth_identity: Dictionary={}
var auth_photo: Texture2D
var auth_photo_url: String=""
var root: VBoxContainer
var body: VBoxContainer
var scroll: ScrollContainer
var status: Label
var busy: bool=false
var account: Dictionary={}
var tab: int=0
var search_field: LineEdit
var email_field: LineEdit
var password_field: LineEdit
var url_field: LineEdit
var key_field: LineEdit
var nickname_field: LineEdit
var avatar_field: OptionButton
var result_list: VBoxContainer
var auth_generation: int=0
var rank_period: int=0
var rank_summary: Label
var bell_button: Button
var inbox_timer: Timer
var inbox_summary: Label
var inbox_snapshot: Dictionary={}
const PERIODS=["all","week","month","friends"]
const LEAGUES={"bronze":"Бронзова","silver":"Срібна","gold":"Золота","platinum":"Платинова","diamond":"Діамантова"}
const LEAGUE_COLORS={"bronze":"#a56a43","silver":"#657d91","gold":"#c99513","platinum":"#27848b","diamond":"#486ad0"}

func _ready() -> void:
	tab=Network.hub_tab
	rank_period=clampi(Network.ranking_period,0,3)
	root=Style.layout(self,true)
	root.get_parent().add_theme_constant_override("margin_top",30)
	var nav:=HBoxContainer.new(); nav.add_theme_constant_override("separation",8); root.add_child(nav)
	var back:=make_button(nav,"←",go_home,Color.WHITE,58); back.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var title:=Style.heading("Онлайн",26); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; nav.add_child(title)
	bell_button=make_button(nav,"",show_tab.bind(4),Color.WHITE,58)
	Style.icon_button(bell_button,"bell",26); bell_button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
	bell_button.size_flags_horizontal=Control.SIZE_SHRINK_END
	var tabs:=HBoxContainer.new(); tabs.add_theme_constant_override("separation",6); root.add_child(tabs)
	make_button(tabs,"Акаунт",show_tab.bind(0))
	make_button(tabs,"Друзі",show_tab.bind(1))
	make_button(tabs,"Запити",show_tab.bind(2))
	make_button(tabs,"Рейтинг",show_tab.bind(3))
	var spacer:=Control.new(); spacer.custom_minimum_size.y=8; root.add_child(spacer)
	status=Style.label("",16); status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; root.add_child(status)
	scroll=ScrollContainer.new(); Style.setup_scroll(scroll); root.add_child(scroll)
	body=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",9); scroll.add_child(body)
	show_tab(tab)
	update_bell()
	inbox_timer=Timer.new(); inbox_timer.wait_time=15; inbox_timer.timeout.connect(refresh_inbox); add_child(inbox_timer); inbox_timer.start()
	var requested: bool=Network.google_requested
	Network.google_requested=false
	if Network.has_saved_session(): restore_session.call_deferred()
	elif requested and not Network.google_pending(): google_action.call_deferred()
	var oauth_timer:=Timer.new(); oauth_timer.wait_time=0.5; oauth_timer.timeout.connect(check_google); add_child(oauth_timer); oauth_timer.start()

func make_button(parent: Container,caption: String,callback: Callable,color: Color=Color.WHITE,width: int=0) -> Button:
	var b:=Button.new()
	b.text=caption; b.custom_minimum_size=Vector2(width,54); b.alignment=HORIZONTAL_ALIGNMENT_CENTER
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	Style.button(b,color,Color.WHITE if color==Style.TEAL or color==Style.ORANGE else Style.NAVY,17)
	b.pressed.connect(callback); parent.add_child(b); return b

func note(parent: Container,value: String,size: int=17) -> Label:
	var l:=Style.label(value,size); l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; parent.add_child(l); return l

func input_field(parent: Container,placeholder: String,value: String="",secret: bool=false) -> LineEdit:
	var f:=LineEdit.new()
	f.placeholder_text=placeholder; f.text=value; f.secret=secret
	Style.input_field(f); parent.add_child(f); return f

func clear_body() -> void:
	for c in body.get_children(): body.remove_child(c); c.queue_free()

func show_tab(index: int) -> void:
	if busy: return
	tab=index; clear_body(); status.text=""
	if account.is_empty():
		if tab!=0:
			body.add_child(Style.art("friends",Vector2(100,100)))
			note(body,"Для рейтингу, друзів і запрошень потрібен онлайн-акаунт.")
			make_button(body,"Увійти до акаунта",show_tab.bind(0),Style.ORANGE)
			return
		show_login()
		return
	match tab:
		0: show_profile()
		1: show_friends()
		2: show_invites()
		3: show_ranking()
		4: show_inbox()

func show_login() -> void:
	body.add_child(Style.heading("Онлайн-акаунт",28))
	note(body,"Вхід на інших пристроях через Google або email. Локальний прогрес і гостьовий онлайн-акаунт не об'єднуються автоматично.",16)
	var cfg: Dictionary=Network.saved_config()
	url_field=input_field(body,"HTTPS URL Supabase",str(cfg.get("url","")))
	key_field=input_field(body,"Публічний publishable / anon ключ",str(cfg.get("key","")))
	var embedded: bool=not Network.embedded_config().is_empty()
	url_field.visible=not embedded; key_field.visible=not embedded
	email_field=input_field(body,"Електронна пошта")
	password_field=input_field(body,"Пароль (від 8 символів)","",true)
	make_button(body,"Увійти",email_action.bind(false),Style.ORANGE)
	make_button(body,"Зареєструватися",email_action.bind(true),Style.TEAL)
	make_button(body,"Відновити збережену сесію",restore_session)
	if Network.google_available():
		make_button(body,"Продовжити з Google",google_action,Style.TEAL)
		make_button(body,"Скасувати вхід Google",cancel_google_action)
	make_button(body,"Увійти як гість онлайн",guest_action,Style.ORANGE)
	note(body,"Facebook — ще недоступний. Гостьовий акаунт також створюється на сервері.",15)

func restore_session() -> void:
	if busy: return
	busy=true; status.text="Перевірка сесії…"
	var r: Dictionary=await Network.resume_session()
	busy=false
	if not r.ok: status.text=r.error; return
	await load_account()

func email_action(register: bool) -> void:
	if busy or not is_instance_valid(email_field): return
	Network.cancel_google()
	var email: String=email_field.text
	var password: String=password_field.text
	Network.configure(url_field.text,key_field.text)
	busy=true; status.text="Авторизація…"
	var r: Dictionary=await Network.email_sign_in(email,password,register)
	busy=false
	if not r.ok: status.text=r.error; return
	password_field.clear()
	if bool(r.get("confirmation_required",false)):
		status.text="Перевірте пошту та підтвердьте адресу, потім увійдіть."
		return
	await load_account()

func load_account() -> void:
	if busy: return
	busy=true
	var r: Dictionary=await Network.refresh_profile()
	busy=false
	if not r.ok: status.text=r.error; return
	account=r.data.get("account",{})
	auth_identity=r.data.get("identity",{})
	show_tab(tab)
	if tab!=4: await refresh_inbox()

func profile_card(parent: Container,tint: Color=Color("#f5fbff"),edge: Color=Color("#b9d9ed")) -> VBoxContainer:
	var panel:=PanelContainer.new()
	var skin:=Style.panel(tint,edge,20)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,14)
	panel.add_theme_stylebox_override("panel",skin)
	parent.add_child(panel)
	var col:=VBoxContainer.new()
	col.add_theme_constant_override("separation",8)
	panel.add_child(col)
	return col

func profile_metric(parent: Container,caption: String,value: String,ink: Color=Style.NAVY) -> void:
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var skin:=Style.panel(Color("#ffffff"),Color("#c2e2ef"),14)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,8)
	panel.add_theme_stylebox_override("panel",skin)
	parent.add_child(panel)
	var col:=VBoxContainer.new(); panel.add_child(col)
	col.add_child(Style.heading(value,25,ink))
	col.add_child(Style.label(caption,15))

func show_profile() -> void:
	body.add_child(Style.heading("Мій профіль",30))
	var hero:=profile_card(body)
	var provider: String=str(auth_identity.get("provider",""))
	var auth_label: String="Статус входу не підтверджено"
	if provider=="google": auth_label="Google • акаунт підтверджено"
	elif provider=="email": auth_label="Email • акаунт підтверджено"
	elif provider=="guest": auth_label="Гостьовий акаунт"
	elif provider=="other": auth_label="Онлайн-акаунт підтверджено"
	var auth_badge:=Style.heading(auth_label,18,Color("#16776b") if not provider.is_empty() and provider!="guest" else Color("#805b35"))
	auth_badge.name="AuthStatus"; auth_badge.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; hero.add_child(auth_badge)
	var identity_row:=HBoxContainer.new(); identity_row.add_theme_constant_override("separation",14); hero.add_child(identity_row)
	var photo:=Style.art("avatar"+str(clampi(int(account.get("avatar",0)),0,3)),Vector2(104,104))
	photo.name="ProfilePhoto"; photo.size_flags_vertical=Control.SIZE_SHRINK_CENTER; identity_row.add_child(photo)
	var photo_url: String=str(auth_identity.get("photo",""))
	if not photo_url.is_empty():
		load_google_photo.call_deferred(photo_url,photo,auth_generation)
	var text_col:=VBoxContainer.new(); text_col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; text_col.alignment=BoxContainer.ALIGNMENT_CENTER; identity_row.add_child(text_col)
	var nickname: String=str(account.get("nickname","Гравець"))
	var real_name: String=str(auth_identity.get("name",""))
	var name_label:=Style.heading(real_name if not real_name.is_empty() else nickname,26)
	name_label.name="ProfileName"; name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	name_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; text_col.add_child(name_label)
	var mail: String=str(auth_identity.get("email",""))
	if not mail.is_empty():
		var email_label:=Style.label(mail,15); email_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; email_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; text_col.add_child(email_label)
	if not real_name.is_empty() and nickname!="Гравець" and nickname!=real_name:
		var nick:=Style.label("Нікнейм: "+nickname,15); nick.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; nick.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; text_col.add_child(nick)
	var metrics:=HBoxContainer.new(); metrics.add_theme_constant_override("separation",8); body.add_child(metrics)
	profile_metric(metrics,"Рівень",str(int(account.get("level",1))))
	profile_metric(metrics,"KRO",str(int(account.get("coins",0))),Color("#b77519"))
	profile_metric(metrics,"Поля","%d/5"%int(account.get("fields",5)),Color("#16776b"))
	var rating_card:=profile_card(body)
	add_league(rating_card,str(account.get("league","bronze")),int(account.get("rating",1000)))
	note(rating_card,"Рейтингових матчів: %d"%int(account.get("rated_games",0)),16)
	note(rating_card,"Зайнято полів: %d  •  Вільно: %d"%[int(account.get("occupied_fields",0)),int(account.get("available_fields",0))],16)
	var stats:=profile_card(body)
	add_game_statistics(stats,account)
	var history:=profile_card(body)
	history.add_child(Style.heading("Останні онлайн-ігри",22))
	var history_status:=note(history,"Завантаження…",16)
	load_profile_history.call_deferred(str(account.get("user_id","")),history,history_status)
	var edit:=profile_card(body)
	edit.add_child(Style.heading("Ігровий профіль",22))
	note(edit,"Нікнейм, який бачать інші гравці",15)
	var initial: String=real_name.left(24).strip_edges() if nickname=="Гравець" and not real_name.is_empty() else nickname
	nickname_field=input_field(edit,"Нікнейм",initial)
	nickname_field.max_length=24
	avatar_field=OptionButton.new(); avatar_field.custom_minimum_size.y=54; Style.button(avatar_field,Color.WHITE,Style.NAVY,18); avatar_field.alignment=HORIZONTAL_ALIGNMENT_CENTER
	for i in range(4): avatar_field.add_icon_item(Style.texture("avatar"+str(i)),"Ігровий аватар %d"%(i+1))
	avatar_field.select(clampi(int(account.get("avatar",0)),0,3)); edit.add_child(avatar_field)
	if not photo_url.is_empty(): note(edit,"Фото Google у вашому профілі; ігровий аватар — для матчів.",14)
	make_button(edit,"Зберегти профіль",save_identity,Style.ORANGE)
	make_button(body,"До онлайн-матчів",open_matches,Style.TEAL)
	if provider=="guest": note(body,"Вихід із гостьового акаунта може призвести до втрати доступу до його прогресу.",15)
	elif provider.is_empty(): make_button(body,"Перевірити статус входу",load_account)
	make_button(body,"Вийти з акаунта",confirm_logout)

func load_google_photo(url: String,target: TextureRect,generation: int) -> void:
	var photo: Texture2D=await Network.get_profile_photo(url)
	if photo!=null and generation==auth_generation and is_instance_valid(target) and target.is_inside_tree(): target.texture=photo

func save_identity() -> void:
	if busy: return
	busy=true
	var r: Dictionary=await Network.identity(nickname_field.text,avatar_field.selected)
	busy=false
	if not r.ok: status.text=r.error; return
	account=r.data; show_tab(0); status.text="Профіль збережено"

func confirm_logout() -> void:
	if busy: return
	var popup: Dictionary=Style.popup(self)
	var overlay: Control=popup.overlay
	var col: VBoxContainer=popup.content
	var warning: String="Вийти з онлайн-акаунта?"
	if auth_identity.get("provider","") in ["guest",""]: warning+=" Для гостьового акаунта відновлення доступу не гарантується."
	note(col,warning)
	make_button(col,"Залишитися",func(): overlay.queue_free())
	make_button(col,"Вийти",func(): overlay.queue_free(); logout(),Style.ORANGE)

func logout() -> void:
	if busy: return
	busy=true
	var r: Dictionary=await Network.sign_out()
	busy=false
	if not r.ok: status.text=r.error; return
	auth_generation+=1; auth_identity={}; auth_photo=null; auth_photo_url=""
	account={}; inbox_snapshot={}; update_bell(); show_tab(0); status.text="Ви вийшли з акаунта"

func show_friends() -> void:
	body.add_child(Style.heading("Друзі",28))
	search_field=input_field(body,"Пошук за нікнеймом")
	search_field.max_length=24
	make_button(body,"Знайти",search_players,Style.TEAL)
	make_button(body,"Оновити список друзів",load_friends)
	result_list=VBoxContainer.new(); body.add_child(result_list)
	load_friends.call_deferred()

func clear_results() -> void:
	if not is_instance_valid(result_list): return
	for c in result_list.get_children(): result_list.remove_child(c); c.queue_free()

func player_card(entry: Dictionary) -> VBoxContainer:
	var col:=VBoxContainer.new(); result_list.add_child(col)
	var row:=HBoxContainer.new(); col.add_child(row)
	row.add_child(Style.art("avatar"+str(clampi(int(entry.get("avatar",0)),0,3)),Vector2(56,56)))
	var label:=note(row,str(entry.get("nickname","Гравець"))+" • рівень %d"%int(entry.get("level",1)),18)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return col

func search_players() -> void:
	if busy or tab!=1 or not is_instance_valid(search_field): return
	var q: String=search_field.text.strip_edges()
	if q.length()<2: status.text="Введіть щонайменше 2 символи"; return
	busy=true
	var r: Dictionary=await Network.social_rpc("player_search",{"query":q})
	busy=false
	if not r.ok: status.text=r.error; return
	clear_results()
	if r.data.is_empty(): note(result_list,"Нікого не знайдено")
	for entry in r.data:
		var col:=player_card(entry)
		make_button(col,"Додати в друзі",social_action.bind("friend_request",{"player_id":entry.user_id}),Style.TEAL)

func load_friends() -> void:
	if busy or tab!=1 or account.is_empty(): return
	busy=true
	var r: Dictionary=await Network.social_rpc("friends")
	busy=false
	if not r.ok: status.text=r.error; return
	clear_results()
	if r.data.is_empty(): note(result_list,"Список друзів порожній. Знайдіть гравця за нікнеймом.")
	for entry in r.data:
		var col:=player_card(entry)
		var id: String=str(entry.user_id)
		match str(entry.status):
			"friend":
				var row:=HBoxContainer.new(); col.add_child(row)
				make_button(row,"Запросити",social_action.bind("invite",{"player_id":id,"mode":"quick"}),Style.TEAL)
				make_button(col,"Видалити",social_action.bind("friend_remove",{"player_id":id}))
			"incoming":
				var row:=HBoxContainer.new(); col.add_child(row)
				make_button(row,"Прийняти",social_action.bind("friend_reply",{"player_id":id,"accept":true}),Style.TEAL)
				make_button(row,"Відхилити",social_action.bind("friend_reply",{"player_id":id,"accept":false}))
			"sent":
				note(col,"Запит надіслано",15)
				make_button(col,"Скасувати запит",social_action.bind("friend_remove",{"player_id":id}))
		col.add_child(HSeparator.new())

func show_invites() -> void:
	body.add_child(Style.heading("Запрошення до гри",27))
	make_button(body,"Оновити",load_invites,Style.TEAL)
	result_list=VBoxContainer.new(); body.add_child(result_list)
	load_invites.call_deferred()

func load_invites() -> void:
	if busy or tab!=2 or account.is_empty(): return
	busy=true
	var r: Dictionary=await Network.social_rpc("invitations")
	busy=false
	if not r.ok: status.text=r.error; return
	clear_results()
	if r.data.is_empty(): note(result_list,"Немає нових запрошень")
	for entry in r.data:
		var col:=player_card(entry)
		note(col,("Реванш • " if bool(entry.get("rematch",false)) else "")+"24 години на матч • 60 секунд на хід",16)
		var id: String=str(entry.id)
		if bool(entry.incoming):
			var row:=HBoxContainer.new(); col.add_child(row)
			make_button(row,"Грати",social_action.bind("invite_reply",{"invite_id":id,"accept":true}),Style.ORANGE)
			make_button(row,"Відхилити",social_action.bind("invite_reply",{"invite_id":id,"accept":false}))
		else:
			note(col,"Очікуємо відповіді",15)
			make_button(col,"Скасувати",social_action.bind("invite_cancel",{"invite_id":id}))
		col.add_child(HSeparator.new())

func social_action(method: String,payload: Dictionary) -> void:
	if busy or account.is_empty(): return
	busy=true
	var r: Dictionary=await Network.social_rpc(method,payload)
	busy=false
	if not r.ok: status.text=r.error; return
	if method=="invite_reply" and bool(payload.get("accept",false)):
		Network.open_match_id=str(r.data.id); open_matches(); return
	status.text="Запрошення надіслано" if method=="invite" else "Збережено"
	if tab==1: await load_friends()
	elif tab==2: await load_invites()

func open_matches() -> void:
	if not busy: get_tree().change_scene_to_file("res://Main.tscn")
func go_home() -> void:
	if not busy: get_tree().change_scene_to_file("res://Home.tscn")

func add_league(parent: Container,id: String,rating: int) -> void:
	var panel:=PanelContainer.new()
	var color:=Color(str(LEAGUE_COLORS.get(id,"#a56a43")))
	panel.add_theme_stylebox_override("panel",Style.panel(color.lightened(0.82),color,18))
	parent.add_child(panel)
	var row:=HBoxContainer.new(); panel.add_child(row)
	row.add_child(Style.art("trophy",Vector2(60,60)))
	var col:=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(col)
	col.add_child(Style.heading(str(LEAGUES.get(id,"Бронзова"))+" ліга",21,color.darkened(0.2)))
	col.add_child(Style.heading("%d Elo"%rating,26))
func show_ranking() -> void:
	body.add_child(Style.heading("Рейтинг та ліги",30))
	add_league(body,str(account.get("league","bronze")),int(account.get("rating",1000)))
	var periods:=HBoxContainer.new(); body.add_child(periods)
	for i in range(4):
		make_button(periods,["Усі","Тиждень","Місяць","Друзі"][i],select_period.bind(i),Style.TEAL if i==rank_period else Color.WHITE)
	rank_summary=note(body,"Завантаження рейтингу…",16)
	result_list=VBoxContainer.new(); result_list.add_theme_constant_override("separation",6); body.add_child(result_list)
	make_button(body,"Оновити",load_ranking,Style.TEAL)
	note(body,"Рейтинг змінюється лише у випадкових онлайн-матчах. Тиждень та місяць — приріст Elo за календарний період UTC.",15)
	load_ranking.call_deferred()
func select_period(index: int) -> void:
	if busy: return
	rank_period=index
	Network.ranking_period=index
	show_tab(3)
func load_ranking() -> void:
	if busy or tab!=3 or account.is_empty(): return
	busy=true
	var r: Dictionary=await Network.leaderboard(PERIODS[rank_period])
	busy=false
	if not r.ok:
		rank_summary.text="Рейтинг недоступний"; status.text=r.error; return
	render_ranking(r.data)
func render_ranking(data: Dictionary) -> void:
	clear_results()
	var own: Variant=data.get("you")
	rank_summary.text="Ваше місце: %d"%int(own.position) if own is Dictionary else "Зіграйте рейтинговий матч для участі"
	var rows: Array=data.get("rows",[])
	if rows.is_empty(): note(result_list,"У цьому розділі ще немає рейтингових матчів.")
	for entry in rows:
		var panel:=PanelContainer.new()
		var mine: bool=str(entry.get("user_id",""))==str(account.get("user_id",""))
		panel.add_theme_stylebox_override("panel",Style.panel(Color("#e1f8ed") if mine else Color.WHITE,Color("#99d4c4") if mine else Color("#c3dce8"),14))
		result_list.add_child(panel)
		var row:=HBoxContainer.new(); row.add_theme_constant_override("separation",7); panel.add_child(row)
		var position:=Style.heading(str(int(entry.position)),19); position.custom_minimum_size.x=32; row.add_child(position)
		row.add_child(Style.art("avatar"+str(clampi(int(entry.avatar),0,3)),Vector2(42,42)))
		var col:=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(col)
		var name_label:=Style.heading(str(entry.nickname)+(" (ви)" if mine else ""),18)
		name_label.clip_text=true; name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; col.add_child(name_label)
		var detail:=Style.label(str(LEAGUES.get(str(entry.league),"Бронзова"))+" • %d матчів"%int(entry.games),14)
		detail.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT; col.add_child(detail)
		var points: int=int(entry.points)
		var score: String=("%+d"%points) if rank_period in [1,2] else str(points)
		row.add_child(Style.heading(score,23,Style.TEAL if points>=0 else Color("#b24d46")))
		var profile_button:=make_button(row,"›",open_rank_profile.bind(str(entry.user_id)),Color.WHITE,48)
		profile_button.size_flags_horizontal=Control.SIZE_SHRINK_END
		profile_button.tooltip_text="Переглянути профіль "+str(entry.nickname)
		panel.mouse_filter=Control.MOUSE_FILTER_STOP
		row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		for child in row.get_children():
			if child!=profile_button: ignore_profile_input(child)
		panel.gui_input.connect(rank_row_input.bind(str(entry.user_id)))

func update_bell() -> void:
	if not is_instance_valid(bell_button): return
	var count: int=Network.unread_count()
	bell_button.text=("%d"%mini(count,99)+("+" if count>99 else "")) if count>0 else ""
	bell_button.tooltip_text="Сповіщення • %d непрочитаних"%count
func show_inbox() -> void:
	body.add_child(Style.heading("Сповіщення",29))
	inbox_summary=note(body,"Завантаження…",16)
	var actions:=HBoxContainer.new(); body.add_child(actions)
	make_button(actions,"Оновити",refresh_inbox,Style.TEAL)
	make_button(actions,"Прочитати всі",mark_all)
	result_list=VBoxContainer.new(); result_list.add_theme_constant_override("separation",7); body.add_child(result_list)
	note(body,"Події зберігаються на сервері. Сповіщення Android при закритій грі ще не підключені.",15)
	refresh_inbox.call_deferred()
func refresh_inbox() -> void:
	if busy or account.is_empty(): return
	busy=true
	var r: Dictionary=await Network.notifications()
	busy=false
	if not r.ok:
		if tab==4 and is_instance_valid(inbox_summary): inbox_summary.text=r.error
		return
	inbox_snapshot=r.data
	update_bell()
	if tab==4 and is_instance_valid(inbox_summary): render_inbox(r.data)
func render_inbox(data: Dictionary) -> void:
	clear_results()
	inbox_summary.text="Непрочитаних: %d"%int(data.get("unread",0))
	var rows: Array=data.get("rows",[])
	if rows.is_empty(): note(result_list,"Нових повідомлень немає.")
	for entry in rows:
		var panel:=PanelContainer.new()
		var unread: bool=entry.get("read_at")==null
		panel.add_theme_stylebox_override("panel",Style.panel(Color("#e6f8f2") if unread else Color.WHITE,Color("#9bd5c7") if unread else Color("#c5dce7"),16))
		result_list.add_child(panel)
		var col:=VBoxContainer.new(); panel.add_child(col)
		var heading:=HBoxContainer.new(); col.add_child(heading)
		heading.add_child(Style.art("bell",Vector2(28,28)))
		var title:=Style.heading(("• " if unread else "")+NoticeText.caption(entry),20); title.size_flags_horizontal=Control.SIZE_EXPAND_FILL; heading.add_child(title)
		note(col,NoticeText.detail(entry),17)
		note(col,str(entry.get("created_at","")).substr(0,16).replace("T"," ")+" UTC",13)
		var kind: String=str(entry.get("kind",""))
		make_button(col,"Відкрити" if kind in ["turn","result","invite","friend"] else "Прочитано",open_notice.bind(entry),Style.TEAL if unread else Color.WHITE)
func mark_all() -> void:
	if busy or int(inbox_snapshot.get("latest",0))<=0: return
	busy=true
	var r: Dictionary=await Network.read_notifications(0,int(inbox_snapshot.latest))
	busy=false
	if not r.ok: status.text=r.error; return
	await refresh_inbox()
func open_notice(entry: Dictionary) -> void:
	if busy: return
	busy=true
	var r: Dictionary=await Network.read_notifications(int(entry.id))
	busy=false
	if not r.ok: status.text=r.error; return
	await refresh_inbox()
	var payload: Dictionary=entry.get("payload",{})
	match str(entry.get("kind","")):
		"turn","result":
			Network.open_match_id=str(payload.get("match_id",""))
			Network.open_match_code=str(payload.get("code",""))
			open_matches()
		"invite": show_tab(2)
		"friend": show_tab(1)

func google_action() -> void:
	if busy: return
	var r: Dictionary=Network.begin_google()
	status.text="Завершіть вхід у браузері та поверніться в KROZIQ." if r.ok else r.error

func cancel_google_action() -> void:
	if busy: return
	Network.cancel_google()
	status.text="Вхід Google скасовано."

func check_google() -> void:
	if busy or not account.is_empty(): return
	var result: String=Network.take_google_result()
	if result.is_empty(): return
	busy=true; status.text="Перевірка Google-авторизації…"
	var r: Dictionary=await Network.finish_google(result)
	busy=false
	if not r.ok: status.text=r.error; return
	await load_account()

func guest_action() -> void:
	if busy: return
	Network.cancel_google()
	var cfg: Dictionary=Network.saved_config()
	if cfg.is_empty(): status.text="Сервер не налаштовано"; return
	Network.configure(cfg.url,cfg.key)
	busy=true
	var r: Dictionary=await Network.sign_in(true)
	busy=false
	if not r.ok: status.text=r.error; return
	await load_account()

func ignore_profile_input(node: Node) -> void:
	if node is Control: node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for c in node.get_children(): ignore_profile_input(c)

func rank_row_input(event: InputEvent,id: String) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		open_rank_profile(id)

func add_game_statistics(parent: Container,data: Dictionary) -> void:
	parent.add_child(Style.heading("Статистика онлайн-ігор",23))
	var games: int=int(data.get("games",0)); var wins: int=int(data.get("wins",0)); var draws: int=int(data.get("draws",0))
	var row:=HBoxContainer.new(); parent.add_child(row)
	profile_metric(row,"Матчі",str(games)); profile_metric(row,"Перемоги",str(wins),Style.TEAL)
	var second:=HBoxContainer.new(); parent.add_child(second)
	profile_metric(second,"Поразки",str(maxi(0,games-wins-draws))); profile_metric(second,"Нічиї",str(draws))
	note(parent,"Частка перемог: %.1f%%"%(100.0*wins/maxi(1,games)),18)

func add_history(parent: Container,entries: Array) -> void:
	if entries.is_empty(): note(parent,"Завершених онлайн-ігор ще немає.",16)
	for item in entries:
		var card:=profile_card(parent,Color.WHITE)
		var outcome: String=str({"win":"Перемога","loss":"Поразка","draw":"Нічия"}.get(item.get("outcome"),"Завершено"))
		card.add_child(Style.heading(str(item.get("opponent","Гравець")),18))
		card.add_child(Style.heading("%d : %d"%[int(item.get("own_score",0)),int(item.get("rival_score",0))],23))
		note(card,outcome+" • "+("Рейтинг" if item.get("rated",false) else "Товариський матч"),15)
		note(card,str(item.get("created_at","")).left(10),14)

func load_profile_history(id: String,parent: Container,loading: Label) -> void:
	if id.is_empty() or not is_instance_valid(parent): return
	var r: Dictionary=await Network.player_profile(id)
	if not is_instance_valid(parent) or not is_instance_valid(loading): return
	if not r.ok: loading.text="Історія недоступна. Потрібне оновлення сервера."; return
	loading.hide(); loading.queue_free()
	add_history(parent,r.data.get("history",[]))

func open_rank_profile(id: String) -> void:
	if busy or id.is_empty(): return
	busy=true
	var r: Dictionary=await Network.player_profile(id)
	busy=false
	if not r.ok: status.text="Профіль недоступний: "+str(r.error); return
	clear_body(); status.text=""
	make_button(body,"← До рейтингу",show_tab.bind(3))
	var data: Dictionary=r.data
	var card:=profile_card(body)
	card.add_child(Style.art("avatar"+str(clampi(int(data.get("avatar",0)),0,3)),Vector2(92,92)))
	note(card,str(data.get("nickname","Гравець")),25)
	note(card,"Рівень %d"%int(data.get("level",1)),17)
	add_league(card,str(data.get("league","bronze")),int(data.get("rating",1000)))
	add_game_statistics(profile_card(body),data)
	var recent:=profile_card(body); recent.add_child(Style.heading("Останні 10 ігор",22))
	add_history(recent,data.get("history",[]))
	scroll.scroll_vertical=0
