extends RefCounted
# No checkout or ad SDK in this build. Never enable a button based only on server flags.
const PLAY_SDK_READY=false
const ADS_SDK_READY=false
const PRODUCTS=[
	{"sku":"kro_100","coins":100,"proposed_uah":39},
	{"sku":"kro_300","coins":300,"proposed_uah":99},
	{"sku":"kro_650","coins":650,"proposed_uah":199},
	{"sku":"kro_1400","coins":1400,"proposed_uah":399}
]
static func can_checkout(catalog: Dictionary) -> bool:
	return PLAY_SDK_READY and bool(catalog.get("play_enabled",false))
static func can_reward(catalog: Dictionary) -> bool:
	return ADS_SDK_READY and bool(catalog.get("ads_enabled",false))
