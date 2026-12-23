extends SceneTree
const Identity=preload("res://auth_identity.gd")
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var photo="https://lh3.googleusercontent.com/test"
	var user={"id":"test","email":"test@example.invalid","is_anonymous":false,"app_metadata":{"provider":"google"},"user_metadata":{"full_name":"Test Google","picture":photo}}
	var verified: Dictionary=Identity.normalize(user)
	if verified.get("provider")!="google" or verified.get("name")!="Test Google" or verified.get("photo")!=photo: fail("Google metadata"); return
	var linked: Dictionary=Identity.normalize({"id":"linked","app_metadata":{"provider":"google","providers":["google","facebook"]},"identities":[{"provider":"facebook","identity_data":{"name":"Test Facebook"}}]})
	if linked.get("provider")!="google" or linked.get("providers",[])!=["google","facebook"]: fail("Linked providers"); return
	if Identity.normalize({"id":"guest","is_anonymous":true}).get("provider")!="guest": fail("Guest status"); return
	if Identity.normalize({}).size()!=0: fail("Unknown auth status"); return
	if Identity.google_photo("https://lh3.googleusercontent.com.evil.invalid/a") or Identity.google_photo("http://lh3.googleusercontent.com/a"): fail("Unsafe avatar URL"); return
	var fb_photo: String="https://scontent.example.fbcdn.net/photo.jpg"
	var facebook: Dictionary=Identity.normalize({"id":"fb-test","email":"fb@example.invalid","app_metadata":{"provider":"facebook"},"user_metadata":{"name":"Test Facebook","avatar_url":fb_photo}})
	if facebook.get("provider")!="facebook" or facebook.get("name")!="Test Facebook" or facebook.get("photo")!=fb_photo: fail("Facebook metadata"); return
	if Identity.facebook_photo("https://fbcdn.net.evil.invalid/photo") or Identity.facebook_photo("https://graph.facebook.com/1/picture?access_token=example") or Identity.facebook_photo("https://evil.invalid/a"): fail("Unsafe Facebook image"); return
	var hub=load("res://OnlineHub.tscn").instantiate()
	root.add_child(hub)
	await process_frame
	hub.account={"nickname":"Гравець","avatar":0,"level":1,"coins":200,"fields":5}
	hub.auth_identity=verified.duplicate()
	hub.auth_identity.photo=""
	hub.show_tab(0)
	await process_frame
	var status: Label=hub.find_child("AuthStatus",true,false)
	var profile_name: Label=hub.find_child("ProfileName",true,false)
	if status==null or not status.text.contains("Google") or profile_name==null or profile_name.text!="Test Google": fail("Profile UI"); return
	if hub.find_child("AccountDeletion",true,false)==null: fail("Missing account deletion entry"); return
	if hub.find_child("PrivacyPolicy",true,false)==null or hub.find_child("WebDeletion",true,false)==null: fail("Missing privacy or external deletion link"); return
	await process_frame
	var bar: VScrollBar=hub.scroll.get_v_scroll_bar()
	if bar.max_value<=bar.page or hub.body.mouse_filter!=Control.MOUSE_FILTER_PASS: fail("Profile scroll range"); return
	hub.scroll.scroll_vertical=int(bar.max_value-bar.page)
	if hub.scroll.scroll_vertical<=0: fail("Profile cannot scroll"); return
	hub.show_other_profile("rival",{"nickname":"Test Rival","rating":1000},{"own":{"nickname":"Me","versus":{"games":3,"wins":1,"draws":1,"losses":1},"stats":{"average":2}},"rival":{"nickname":"Test Rival","versus":{"games":3},"stats":{"average":3}},"history":[]})
	await process_frame
	if hub.find_child("HeadToHead",true,false)==null or hub.find_child("AllTimeComparison",true,false)==null: fail("Comparison cards"); return
	if hub.comparison_value({},"best_turn")!="—": fail("Missing metric"); return
	hub.auth_identity=facebook.duplicate(); hub.auth_identity.photo=""
	hub.show_tab(0)
	await process_frame
	status=hub.find_child("AuthStatus",true,false)
	profile_name=hub.find_child("ProfileName",true,false)
	if status==null or not status.text.contains("Facebook") or profile_name==null or profile_name.text!="Test Facebook": fail("Facebook profile UI"); return
	hub.auth_identity=linked.duplicate(); hub.auth_identity.photo=""
	hub.show_tab(0)
	await process_frame
	status=hub.find_child("AuthStatus",true,false)
	if status==null or not status.text.contains("Google + Facebook"): fail("Linked provider label"); return
	hub.auth_identity={"provider":"guest"}
	hub.show_tab(0)
	await process_frame
	status=hub.find_child("AuthStatus",true,false)
	if status==null or status.text!="Гостьовий акаунт": fail("Guest label"); return
	hub.queue_free()
	await process_frame
	print("Auth metadata and profile tests passed")
	quit(0)
func fail(message: String) -> void:
	push_error(message)
	quit(1)
