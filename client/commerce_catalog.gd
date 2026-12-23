extends RefCounted
# Checkout is not enabled in this build; native Play catalog discovery is read-only.
const PLAY_SDK_READY=false
const ADS_SDK_READY=false
const PRODUCTS=[
	{"sku":"kro_pack_300","coins":300,"proposed_uah":39},
	{"sku":"kro_pack_900","coins":900,"proposed_uah":99},
	{"sku":"kro_pack_2000","coins":2000,"proposed_uah":199},
	{"sku":"kro_pack_4500","coins":4500,"proposed_uah":399}
]
static func can_checkout(catalog: Dictionary) -> bool:
	return PLAY_SDK_READY and bool(catalog.get("play_enabled",false))
static func can_reward(catalog: Dictionary) -> bool:
	return ADS_SDK_READY and bool(catalog.get("ads_enabled",false))
