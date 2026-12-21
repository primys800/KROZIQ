extends SceneTree

func _initialize() -> void:
	call_deferred("run_tests")

func run_tests() -> void:
	var manager = root.get_node("Network")
	var fake_key: String="sb_publishable_test_not_a_real_key"
	ProjectSettings.set_setting("kroziq/server/url","https://qxrwtbrtfrbytgznfxgk.supabase.co")
	ProjectSettings.set_setting("kroziq/server/publishable_key","")
	if not manager.embedded_config().is_empty(): fail("Empty key must not configure server"); return
	ProjectSettings.set_setting("kroziq/server/publishable_key","sb_secret_test_not_a_real_key")
	if not manager.embedded_config().is_empty(): fail("Privileged key must be rejected"); return
	ProjectSettings.set_setting("kroziq/server/publishable_key",fake_key)
	var cfg: Dictionary=manager.saved_config()
	if cfg.get("key","")!=fake_key or cfg.get("url","")!="https://qxrwtbrtfrbytgznfxgk.supabase.co": fail("Public config must be available"); return
	manager.configure("https://example.invalid","sb_secret_test_not_a_real_key")
	if manager.adapter.base_url!=cfg.url or manager.adapter.key!=fake_key: fail("Configured build must ignore manual endpoint overrides"); return
	ProjectSettings.set_setting("kroziq/server/url","https://example.invalid")
	if not manager.embedded_config().is_empty(): fail("Unexpected embedded host must be rejected"); return
	print("Server configuration tests passed")
	quit(0)

func fail(message: String) -> void:
	push_error(message)
	quit(1)
