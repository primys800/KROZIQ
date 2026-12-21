extends SceneTree
const PKCE=preload("res://oauth_pkce.gd")
func _initialize() -> void:
	var verifier: String="dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
	if PKCE.challenge(verifier)!="E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM": fail("RFC 7636 S256 vector mismatch"); return
	var a: String=PKCE.new_verifier()
	var b: String=PKCE.new_verifier()
	if a.length()!=64 or a==b: fail("Invalid verifier"); return
	if not PKCE.authorize_url("https://example.invalid",a).is_empty(): fail("Unexpected provider host"); return
	var url: String=PKCE.authorize_url("https://qxrwtbrtfrbytgznfxgk.supabase.co",a)
	if not url.contains("code_challenge_method=s256") or url.contains(a): fail("Verifier must never enter browser URL"); return
	var fb: String=PKCE.authorize_url("https://qxrwtbrtfrbytgznfxgk.supabase.co",a,"facebook")
	if not fb.contains("provider=facebook") or not fb.contains("code_challenge_method=s256") or fb.contains(a) or not PKCE.authorize_url("https://qxrwtbrtfrbytgznfxgk.supabase.co",a,"other").is_empty(): fail("Facebook PKCE"); return
	if not fb.contains("redirect_to="+PKCE.FACEBOOK_REDIRECT.uri_encode()) or fb.contains("&scopes="): fail("Facebook must use HTTPS bridge with default scopes"); return
	if not url.contains("redirect_to="+PKCE.REDIRECT.uri_encode()): fail("Google redirect changed"); return
	print("Google and Facebook PKCE unit tests passed")
	quit(0)
func fail(message: String) -> void:
	push_error(message)
	quit(1)
