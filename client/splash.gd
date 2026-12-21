extends Control
const Style=preload("res://ui_style.gd")
const HOME="res://Home.tscn"
var bar: ProgressBar
var status: Label
var requested:=false
var leaving:=false
func _ready() -> void:
	if Network.google_pending():
		Network.hub_tab=0
		get_tree().call_deferred("change_scene_to_file","res://OnlineHub.tscn")
		return
	var stack:=Style.layout(self,true)
	var upper:=Control.new(); upper.size_flags_vertical=Control.SIZE_EXPAND_FILL; stack.add_child(upper)
	var mark:=Style.art("logo",Vector2(290,220)); stack.add_child(mark)
	stack.add_child(Style.brand(Vector2(420,128)))
	var lower:=Control.new(); lower.size_flags_vertical=Control.SIZE_EXPAND_FILL; stack.add_child(lower)
	bar=ProgressBar.new(); bar.custom_minimum_size.y=30; bar.show_percentage=false
	bar.add_theme_stylebox_override("background",Style.panel(Color("#d7edf8"),Color.WHITE,14))
	bar.add_theme_stylebox_override("fill",Style.glossy(Style.BLUE,12))
	stack.add_child(bar)
	status=Style.label("Завантаження…",21); stack.add_child(status)
	stack.add_child(Style.label("v"+str(ProjectSettings.get_setting("application/config/version")),16))
	requested=ResourceLoader.load_threaded_request(HOME)==OK
	if not requested: finish.call_deferred()
func _process(_delta: float) -> void:
	if not requested or leaving: return
	var progress: Array=[]
	var state:=ResourceLoader.load_threaded_get_status(HOME,progress)
	if not progress.is_empty(): bar.value=float(progress[0])*100.0
	if state==ResourceLoader.THREAD_LOAD_LOADED:
		var scene: Resource=ResourceLoader.load_threaded_get(HOME)
		if scene is PackedScene:
			leaving=true; bar.value=100; status.text="Готово"
			await get_tree().create_timer(0.30).timeout
			get_tree().change_scene_to_packed(scene)
		else: finish()
	elif state==ResourceLoader.THREAD_LOAD_FAILED or state==ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: finish()
func finish() -> void:
	leaving=true
	get_tree().change_scene_to_file(HOME)
