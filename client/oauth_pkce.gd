extends RefCounted

const REDIRECT: String="com.kroziq.game://auth/callback"
const FACEBOOK_REDIRECT: String="https://primys800.github.io/KROZIQ/auth-callback.html"

static func challenge(verifier: String) -> String:
	return Marshalls.raw_to_base64(verifier.sha256_buffer()).replace("+","-").replace("/","_").replace("=","")

static func new_verifier() -> String:
	var random: PackedByteArray=Crypto.new().generate_random_bytes(32)
	return random.hex_encode() if random.size()==32 else ""

static func authorize_url(base_url: String,verifier: String,provider: String="google") -> String:
	if provider not in ["google","facebook"]: return ""
	if base_url!="https://qxrwtbrtfrbytgznfxgk.supabase.co" or verifier.length()<43 or verifier.length()>128: return ""
	var redirect: String=FACEBOOK_REDIRECT if provider=="facebook" else REDIRECT
	return base_url+"/auth/v1/authorize?provider="+provider+"&redirect_to="+redirect.uri_encode()+"&code_challenge="+challenge(verifier)+"&code_challenge_method=s256&flow_type=pkce"
