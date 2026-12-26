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
var login_keyboard_inset: int=0
var login_full_window_height: int=0
var login_focus_id: int=0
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
var rank_press_position: Vector2=Vector2.ZERO
var rank_press_scroll: int=0
var rank_pressed_id: String=""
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
	scroll=ScrollContainer.new(); Style.setup_scroll(scroll); scroll.name="ProfileScroll"; root.add_child(scroll)
	scroll.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.clip_contents=true
	login_full_window_height=DisplayServer.window_get_size().y
	body=VBoxContainer.new(); body.size_flags_horizontal=Control.SIZE_EXPAND_FILL; body.add_theme_constant_override("separation",9); scroll.add_child(body)
	body.mouse_filter=Control.MOUSE_FILTER_PASS
	get_tree().node_added.connect(profile_node_added)
	show_tab(tab)
	update_bell()
	inbox_timer=Timer.new(); inbox_timer.wait_time=15; inbox_timer.timeout.connect(refresh_inbox); add_child(inbox_timer); inbox_timer.start()
	var requested: bool=Network.google_requested
	var facebook_requested: bool=Network.facebook_requested
	Network.google_requested=false; Network.facebook_requested=false
	if Network.has_saved_session(): restore_session.call_deferred()
	elif not Network.google_pending():
		if facebook_requested: facebook_action.call_deferred()
		elif requested: google_action.call_deferred()
	var oauth_timer:=Timer.new(); oauth_timer.wait_time=0.5; oauth_timer.timeout.connect(check_google); add_child(oauth_timer); oauth_timer.start()

func _process(_delta: float) -> void:
	if not OS.has_feature("android") or not is_instance_valid(scroll): return
	var window_height: int=DisplayServer.window_get_size().y
	var keyboard_height: int=maxi(0,DisplayServer.virtual_keyboard_get_height())
	if keyboard_height==0:
		login_full_window_height=window_height
	var on_login: bool=account.is_empty() and tab==0 and is_instance_valid(email_field) and body.is_ancestor_of(email_field)
	var inset: int=0
	var focus_id: int=0
	var focused: Control=get_viewport().gui_get_focus_owner()
	if on_login and keyboard_height>0:
		var scale_y: float=absf(get_viewport_transform().get_scale().y)
		inset=login_keyboard_overlap(keyboard_height,login_full_window_height,window_height,scale_y)
		if is_instance_valid(focused) and body.is_ancestor_of(focused) and focused is LineEdit:
			focus_id=focused.get_instance_id()
	var changed: bool=inset!=login_keyboard_inset
	if changed:
		login_keyboard_inset=inset
		var margin: MarginContainer=root.get_parent() as MarginContainer
		margin.add_theme_constant_override("margin_bottom",14+inset)
	if focus_id!=0 and (changed or focus_id!=login_focus_id):
		reveal_login_field.call_deferred(focus_id)
	login_focus_id=focus_id

static func login_keyboard_overlap(height: int,full_height: int,current_height: int,scale_y: float) -> int:
	var already_resized: int=maxi(0,full_height-current_height)
	return ceili(float(maxi(0,height-already_resized))/maxf(0.01,scale_y))

func reveal_login_field(field_id: int) -> void:
	await get_tree().process_frame
	var field: Object=instance_from_id(field_id)
	if not is_instance_valid(field) or not field is LineEdit: return
	if not is_instance_valid(scroll) or not body.is_ancestor_of(field): return
	if field!=get_viewport().gui_get_focus_owner(): return
	scroll.ensure_control_visible(field as Control)

func login_next_field(_submitted: String) -> void:
	if is_instance_valid(password_field): password_field.grab_focus()

func login_done_editing(_submitted: String) -> void:
	var focused: Control=get_viewport().gui_get_focus_owner()
	if is_instance_valid(focused) and focused is LineEdit: focused.release_focus()
	if OS.has_feature("android"): DisplayServer.virtual_keyboard_hide()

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
	tab=index; clear_body(); status.text=""; scroll.set_deferred("scroll_vertical",0)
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
	body.add_child(Style.heading("Вхід в акаунт",30))
	note(body,"Зберігайте прогрес і грайте з друзями на різних пристроях.",17)
	var cfg: Dictionary=Network.saved_config()
	url_field=input_field(body,"HTTPS URL Supabase",str(cfg.get("url","")))
	key_field=input_field(body,"Публічний publishable / anon ключ",str(cfg.get("key","")))
	var embedded: bool=not Network.embedded_config().is_empty()
	url_field.visible=not embedded; key_field.visible=not embedded
	if Network.google_available():
		var social:=profile_card(body)
		social.add_child(Style.heading("Швидкий вхід",23))
		var google:=make_button(social,"Продовжити з Google",google_action,Color.WHITE)
		var facebook:=make_button(social,"Продовжити з Facebook",facebook_action,Color("#1877f2"))
		facebook.add_theme_color_override("font_color",Color.WHITE)
		facebook.add_theme_color_override("font_hover_color",Color.WHITE)
		facebook.add_theme_color_override("font_pressed_color",Color.WHITE)
		make_button(social,"Скасувати вхід",cancel_google_action)
	var mail:=profile_card(body)
	mail.add_child(Style.heading("Вхід через email",23))
	email_field=input_field(mail,"Електронна пошта")
	password_field=input_field(mail,"Пароль (від 8 символів)","",true)
	email_field.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	password_field.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_PASSWORD
	email_field.text_submitted.connect(login_next_field)
	password_field.text_submitted.connect(login_done_editing)
	make_button(mail,"Увійти",email_action.bind(false),Style.ORANGE)
	make_button(mail,"Створити акаунт",email_action.bind(true))
	if Network.has_saved_session(): make_button(mail,"Відновити сесію",restore_session)
	var guest:=profile_card(body)
	guest.add_child(Style.heading("Гостьовий доступ",23))
	note(guest,"Гостьовий прогрес не об’єднується автоматично з іншим акаунтом.",15)
	make_button(guest,"Увійти як гість",guest_action,Style.TEAL)
	add_privacy_links(body)
	Style.touch_scroll_content(body)
	body.mouse_filter=Control.MOUSE_FILTER_PASS

func restore_session() -> void:
	if busy: return
	busy=true; status.text="Перевірка сесії…"
	var r: Dictionary=await Network.resume_session()
	busy=false
	if not r.ok:
		if not Network.has_saved_session(): show_signed_out()
		status.text=r.error; return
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
	if not r.ok:
		if not Network.has_saved_session(): show_signed_out()
		status.text=r.error; return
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
	elif provider=="facebook": auth_label="Facebook • акаунт підтверджено"
	elif provider=="email": auth_label="Email • акаунт підтверджено"
	elif provider=="guest": auth_label="Гостьовий акаунт"
	elif provider=="other": auth_label="Онлайн-акаунт підтверджено"
	var linked: Array=auth_identity.get("providers",[])
	if provider!="guest" and linked.size()>1:
		var names: PackedStringArray=[]
		for method in ["google","facebook","email"]:
			if linked.has(method): names.append({"google":"Google","facebook":"Facebook","email":"Email"}[method])
		if names.size()>1: auth_label=" + ".join(names)+" • акаунт підтверджено"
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
	make_button(hero,"Редагувати нікнейм",edit_account_identity,Color.WHITE)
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
	make_button(body,"До онлайн-матчів",open_matches,Style.TEAL)
	if provider=="guest": note(body,"Вихід із гостьового акаунта може призвести до втрати доступу до його прогресу.",15)
	elif provider.is_empty(): make_button(body,"Перевірити статус входу",load_account)
	make_button(body,"Вийти з акаунта",confirm_logout)
	var deletion:=make_button(body,"Видалити акаунт",open_deletion_request,Color.WHITE)
	deletion.name="AccountDeletion"; deletion.add_theme_color_override("font_color",Color("#a52626"))
	add_privacy_links(body)

func add_privacy_links(parent: Container) -> void:
	var privacy:=make_button(parent,"Політика конфіденційності",open_privacy)
	privacy.name="PrivacyPolicy"
	var deletion_web:=make_button(parent,"Видалення акаунта через сайт",open_web_deletion)
	deletion_web.name="WebDeletion"

func open_privacy() -> void:
	if OS.shell_open("https://primys800.github.io/KROZIQ/privacy.html")!=OK:
		status.text="Не вдалося відкрити політику конфіденційності."

func open_web_deletion() -> void:
	if OS.shell_open("https://primys800.github.io/KROZIQ/data-deletion.html")!=OK:
		status.text="Не вдалося відкрити сторінку видалення."

func load_google_photo(url: String,target: TextureRect,generation: int) -> void:
	var photo: Texture2D=await Network.get_profile_photo(url)
	if photo!=null and generation==auth_generation and is_instance_valid(target) and target.is_inside_tree(): target.texture=photo

func edit_account_identity() -> void:
	if busy: return
	var popup: Dictionary=Style.popup(self)
	var overlay: Control=popup.overlay
	var col: VBoxContainer=popup.content
	col.add_child(Style.heading("Мій акаунт",24))
	note(col,"Нікнейм у матчах та рейтингу",16)
	var current: String=str(account.get("nickname","Гравець"))
	var real_name: String=str(auth_identity.get("name",""))
	var field:=input_field(col,"Нікнейм",real_name.left(24).strip_edges() if current=="Гравець" and not real_name.is_empty() else current)
	field.max_length=24
	var avatar:=OptionButton.new(); avatar.custom_minimum_size.y=54; Style.button(avatar,Color.WHITE,Style.NAVY,18)
	for i in range(4): avatar.add_item("Аватар %d"%(i+1))
	avatar.select(clampi(int(account.get("avatar",0)),0,3))
	if str(auth_identity.get("photo","")).is_empty(): col.add_child(avatar)
	else:
		# Google photo is the profile photo; no duplicate avatar selector.
		avatar.free(); avatar=null
	var selected: int=int(account.get("avatar",0))
	var feedback:=note(col,"",16)
	make_button(col,"Зберегти",func():
		var index: int=selected if avatar==null else avatar.selected
		await save_account_identity(field.text,index,overlay,feedback),Style.ORANGE)
	make_button(col,"Скасувати",func(): overlay.queue_free())

func save_account_identity(nickname: String,avatar: int,overlay: Control,feedback: Label) -> void:
	if busy: return
	busy=true
	var r: Dictionary=await Network.identity(nickname,avatar)
	busy=false
	if not is_instance_valid(overlay): return
	if not r.ok: feedback.text=r.error; return
	overlay.queue_free()
	account=r.data; show_tab(0); status.text="Профіль збережено"

func open_deletion_request() -> void:
	if busy or account.is_empty(): return
	var scope: String=Network.account_scope()
	if scope.is_empty(): status.text="Спочатку підтвердьте вхід до акаунта."; return
	busy=true
	var r: Dictionary=await Network.social_rpc("deletion_status")
	busy=false
	if not is_inside_tree() or scope!=Network.account_scope(): return
	if not r.ok: status.text=r.error; return
	var popup: Dictionary=Style.popup(self)
	var overlay: Control=popup.overlay
	var col: VBoxContainer=popup.content
	col.add_child(Style.heading("Видалення акаунта",24))
	if r.data.get("status")=="pending":
		note(col,"Запит прийнято сервером. Акаунт ще не видалено. Номер запиту:",16)
		note(col,str(r.data.get("request_id","")),15)
		make_button(col,"Закрити",func(): overlay.queue_free())
		return
	note(col,"Після остаточного видалення ви втратите доступ до профілю, прогресу, монет, бустерів та рейтингу. Цю дію неможливо скасувати після виконання.",16)
	note(col,"Зараз ви подаєте запит на видалення, а не видаляєте акаунт негайно. Для підтвердження введіть ВИДАЛИТИ.",15)
	var field:=input_field(col,"ВИДАЛИТИ")
	var feedback:=note(col,"",15)
	var submit:=make_button(col,"Подати запит",func(): await submit_deletion_request(field.text,scope,overlay,feedback),Style.ORANGE)
	submit.disabled=true
	field.text_changed.connect(func(value: String): submit.disabled=value.strip_edges().to_upper()!="ВИДАЛИТИ")
	make_button(col,"Скасувати",func(): overlay.queue_free())

func submit_deletion_request(value: String,scope: String,overlay: Control,feedback: Label) -> void:
	if busy or value.strip_edges().to_upper()!="ВИДАЛИТИ" or scope!=Network.account_scope(): return
	busy=true
	var r: Dictionary=await Network.social_rpc("request_deletion",{"confirmed":true})
	busy=false
	if not is_inside_tree() or scope!=Network.account_scope(): return
	if not is_instance_valid(overlay) or not is_instance_valid(feedback): return
	if not r.ok: feedback.text=r.error; return
	if r.data.get("status")!="pending": feedback.text="Не отримано підтвердження сервера."; return
	overlay.queue_free()
	status.text="Запит на видалення прийнято. Акаунт ще не видалено. Номер: "+str(r.data.get("request_id",""))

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
	show_signed_out(); status.text="Ви вийшли з акаунта"

func show_signed_out() -> void:
	auth_generation+=1; auth_identity={}; auth_photo=null; auth_photo_url=""
	account={}; inbox_snapshot={}; update_bell(); show_tab(0)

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
		panel.mouse_filter=Control.MOUSE_FILTER_PASS
		row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		for child in row.get_children():
			if child!=profile_button: ignore_profile_input(child)
		panel.gui_input.connect(rank_row_input.bind(str(entry.user_id)))

func update_bell() -> void:
	if not is_instance_valid(bell_button): return
	var count: int=Network.unread_count()
	Style.bell_count(bell_button,count)
	bell_button.tooltip_text="Сповіщення • %d непрочитаних"%count
func show_inbox() -> void:
	body.add_child(Style.heading("Сповіщення",29))
	inbox_summary=note(body,"Завантаження…",16)
	var actions:=HBoxContainer.new(); body.add_child(actions)
	make_button(actions,"Оновити",refresh_inbox,Style.TEAL)
	make_button(actions,"Прочитати всі",mark_all)
	result_list=VBoxContainer.new(); result_list.add_theme_constant_override("separation",7); body.add_child(result_list)
	note(body,"Тут відображаються лише непрочитані повідомлення. Прочитані події залишаються на сервері.",15)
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
	var rows: Array=unread_rows(data.get("rows",[]))
	if rows.is_empty(): note(result_list,"Нових повідомлень немає.")
	for entry in rows:
		var panel:=PanelContainer.new()
		var unread: bool=true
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
	apply_read_to_inbox(0,int(inbox_snapshot.latest),int(r.data.get("changed",0)))
	await refresh_inbox()
func open_notice(entry: Dictionary) -> void:
	if busy: return
	busy=true
	var r: Dictionary=await Network.read_notifications(int(entry.id))
	busy=false
	if not r.ok: status.text=r.error; return
	apply_read_to_inbox(int(entry.id),0,int(r.data.get("changed",0)))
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

func facebook_action() -> void:
	if busy: return
	var r: Dictionary=Network.begin_facebook()
	status.text="Підтвердьте вхід Facebook, потім натисніть «Відкрити KROZIQ» на сторінці повернення." if r.ok else r.error

func cancel_google_action() -> void:
	if busy: return
	Network.cancel_google()
	status.text="Вхід скасовано."

func check_google() -> void:
	if busy or not account.is_empty(): return
	var result: String=Network.take_google_result()
	if result.is_empty(): return
	busy=true; status.text="Перевірка авторизації…"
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
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			rank_pressed_id=id; rank_press_position=get_viewport().get_mouse_position(); rank_press_scroll=scroll.scroll_vertical
		else:
			if rank_pressed_id==id and rank_press_position.distance_to(get_viewport().get_mouse_position())<12.0 and absi(scroll.scroll_vertical-rank_press_scroll)<8: open_rank_profile(id)
			rank_pressed_id=""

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
	if id==str(account.get("user_id","")): show_tab(0); return
	busy=true
	var r: Dictionary=await Network.player_profile(id)
	if not r.ok:
		busy=false; status.text="Профіль недоступний: "+str(r.error); return
	var comparison: Dictionary=await Network.player_comparison(id)
	busy=false
	if not is_inside_tree(): return
	show_other_profile(id,r.data,comparison.data if comparison.ok else {})

func show_other_profile(id: String,data: Dictionary,comparison: Dictionary) -> void:
	clear_body(); status.text=""
	make_button(body,"← До рейтингу",show_tab.bind(3))
	var card:=profile_card(body)
	var photo:=Style.art("avatar"+str(clampi(int(data.get("avatar",0)),0,3)),Vector2(82,82)); photo.size_flags_horizontal=Control.SIZE_SHRINK_CENTER; card.add_child(photo)
	note(card,str(data.get("nickname","Гравець")),25)
	note(card,"Рівень %d"%int(data.get("level",1)),17)
	add_league(card,str(data.get("league","bronze")),int(data.get("rating",1000)))
	if comparison.get("friends",false):
		make_button(card,"Викликати на гру",social_action.bind("invite",{"player_id":id,"mode":"quick"}),Style.ORANGE)
	if not comparison.is_empty():
		add_comparison(comparison)
	else:
		note(body,"Особисті зустрічі недоступні. Перевірте оновлення сервера.",16)
	add_game_statistics(profile_card(body),data)
	var recent:=profile_card(body); recent.add_child(Style.heading("Останні 10 ігор гравця",22))
	add_history(recent,data.get("history",[]))
	scroll.set_deferred("scroll_vertical",0)

func profile_node_added(node: Node) -> void:
	if not is_instance_valid(body) or not body.is_ancestor_of(node): return
	if node is BaseButton:
		node.mouse_filter=Control.MOUSE_FILTER_PASS
		node.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
		node.focus_mode=Control.FOCUS_NONE
	elif node is LineEdit:
		node.mouse_filter=Control.MOUSE_FILTER_PASS
	elif node is Control:
		# Decorative cards and labels must allow touch drags to reach ScrollContainer.
		node.mouse_filter=Control.MOUSE_FILTER_PASS

func comparison_value(data: Dictionary,key: String) -> String:
	var v: Variant=data.get(key)
	if v==null: return "—"
	if key=="average": return "%.1f"%float(v)
	if key=="full_percent": return "%.1f%%"%float(v)
	return str(v)

func comparison_metric(parent: Container,label: String,left: String,right: String) -> void:
	var panel:=PanelContainer.new()
	var skin:=Style.panel(Color.WHITE,Color("#c2e2ef"),12)
	for side in [SIDE_LEFT,SIDE_TOP,SIDE_RIGHT,SIDE_BOTTOM]: skin.set_content_margin(side,6)
	panel.add_theme_stylebox_override("panel",skin); parent.add_child(panel)
	var row:=HBoxContainer.new(); panel.add_child(row)
	var own:=Style.heading(left,19,Style.TEAL); own.custom_minimum_size.x=100; row.add_child(own)
	var caption:=Style.label(label,16); caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART; caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL; row.add_child(caption)
	var rival:=Style.heading(right,19); rival.custom_minimum_size.x=100; row.add_child(rival)

func add_comparison(data: Dictionary) -> void:
	var own: Dictionary=data.get("own",{}); var rival: Dictionary=data.get("rival",{})
	var versus: Dictionary=own.get("versus",{}); var other_versus: Dictionary=rival.get("versus",{})
	var a: Dictionary=own.get("stats",{}); var b: Dictionary=rival.get("stats",{})
	var card:=profile_card(body)
	card.name="HeadToHead"
	card.add_child(Style.heading("Особисті зустрічі",24))
	var games: int=int(versus.get("games",0)); var wins: int=int(versus.get("wins",0)); var losses: int=int(versus.get("losses",0)); var draws: int=int(versus.get("draws",0))
	note(card,"%d перемог із %d матчів"%[wins,games],21)
	var chart:=preload("res://match_comparison_ring.gd").new()
	chart.set_counts(wins,draws,losses); card.add_child(chart)
	var outcomes:=HBoxContainer.new(); card.add_child(outcomes)
	profile_metric(outcomes,"Перемоги",str(wins),Color("#168575")); profile_metric(outcomes,"Нічиї",str(draws),Color("#ad7b29")); profile_metric(outcomes,"Поразки",str(losses),Color("#a24c4d"))
	if games==0: note(card,"Спільних завершених ігор поки немає.",16)
	else:
		note(card,"Ви  •  проти  •  "+str(rival.get("nickname","Суперник")),17)
		comparison_metric(card,"Найкращий рахунок",comparison_value(versus,"best_game"),comparison_value(other_versus,"best_game"))
		comparison_metric(card,"Літер за хід",comparison_value(versus,"average"),comparison_value(other_versus,"average"))
		comparison_metric(card,"Ходи з усіма літерами",comparison_value(versus,"full_percent"),comparison_value(other_versus,"full_percent"))
		comparison_metric(card,"Найбільше очок за хід",comparison_value(versus,"best_turn"),comparison_value(other_versus,"best_turn"))
	var total:=profile_card(body); total.name="AllTimeComparison"; total.add_child(Style.heading("За весь час",24))
	var heads:=HBoxContainer.new(); total.add_child(heads)
	for entry in [own,rival]:
		var col:=VBoxContainer.new(); col.size_flags_horizontal=Control.SIZE_EXPAND_FILL; heads.add_child(col)
		var avatar:=Style.art("avatar"+str(clampi(int(entry.get("avatar",0)),0,3)),Vector2(64,64)); avatar.size_flags_horizontal=Control.SIZE_SHRINK_CENTER; col.add_child(avatar)
		note(col,"Ви" if entry==own else str(entry.get("nickname","Суперник")),17)
		col.add_child(Style.heading("%d Elo"%int(entry.get("rating",1000)),23))
	for field in [["average","Середня кількість літер за хід"],["full_percent","Ходи з усіма літерами"],["peak_rating","Найвищий рейтинг Elo"],["streak","Найдовша серія перемог"],["best_game","Найбільше очок за гру"],["best_turn","Найбільше очок за хід"],["registered","Дата реєстрації"]]:
		comparison_metric(total,field[1],comparison_value(a,field[0]),comparison_value(b,field[0]))
	note(total,"Показники ходів — лише за матчами, де зберігалася детальна статистика. Серія перемог — за порядком початку матчів.",14)
	var shared:=profile_card(body); shared.add_child(Style.heading("Ваші останні зустрічі",22))
	add_history(shared,data.get("history",[]))

static func unread_rows(rows: Array) -> Array:
	var result: Array=[]
	for row in rows:
		if row is Dictionary and row.get("read_at")==null: result.append(row)
	return result

func apply_read_to_inbox(id: int,through: int,changed: int) -> void:
	inbox_snapshot=Network.inbox_after_read(inbox_snapshot,id,through,changed)
	update_bell()
	if tab==4 and is_instance_valid(inbox_summary): render_inbox(inbox_snapshot)
