extends Control
const Style=preload("res://ui_style.gd")
var stack: VBoxContainer
func _ready() -> void:
	stack=Style.layout(self); show_home()
func clear() -> void:
	for c in stack.get_children(): stack.remove_child(c); c.queue_free()
func action(value: String,color: Color,callback: Callable,height: int=62,enabled: bool=true) -> void:
	var b:=Button.new()
	b.text=value; b.custom_minimum_size.y=height
	Style.button(b,color,Color.WHITE if color==Style.TEAL or color==Style.BLUE else Style.NAVY,24)
	b.disabled=not enabled
	if enabled: b.pressed.connect(callback)
	stack.add_child(b)
func space() -> void:
	var s:=Control.new(); s.size_flags_vertical=Control.SIZE_EXPAND_FILL; stack.add_child(s)
func version() -> void:
	stack.add_child(Style.label("v"+str(ProjectSettings.get_setting("application/config/version")),16))
func show_home() -> void:
	clear()
	stack.add_child(Style.label("%s  •  %d KRO"%[Profile.nickname,Wallet.coins],19)); space()
	var picture:=TextureRect.new()
	picture.texture=preload("res://icon.webp"); picture.custom_minimum_size=Vector2(160,160)
	picture.expand_mode=TextureRect.EXPAND_IGNORE_SIZE; picture.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(picture); stack.add_child(Style.label("KROZIQ",46)); stack.add_child(Style.label("CROSSWORD BATTLE",20)); space()
	action("ГРАТИ",Style.TEAL,show_modes,78)
	action("Активні ігри · тест сервера",Color.WHITE,open_online)
	action("Рейтинг",Color.WHITE,Callable(),58,false)
	action("Друзі",Color.WHITE,Callable(),58,false)
	action("Профіль і статистика",Color.WHITE,open_profile,58)
	action("Магазин",Style.GOLD,open_shop,58)
	space(); version()
func show_modes() -> void:
	clear(); action("←  Головне меню",Color.WHITE,show_home,56); space()
	stack.add_child(Style.label("Вибір режиму",34))
	action("Випадкова гра · недоступна",Color.WHITE,Callable(),80,false)
	action("Гра з другом · тест сервера",Style.BLUE,open_online,80)
	action("Гра з ботом",Style.TEAL,show_difficulty,80)
	space(); version()
func show_difficulty() -> void:
	clear(); action("←  Режими гри",Color.WHITE,show_modes,56); space()
	stack.add_child(Style.label("Гра з ботом",36)); stack.add_child(Style.label("Оберіть складність",24))
	action("★  Легкий",Color.WHITE,start_bot.bind(0),78)
	action("★★  Середній",Style.BLUE,start_bot.bind(1),78)
	action("★★★  Складний",Style.GOLD,start_bot.bind(2),78)
	space(); version()
func start_bot(level: int) -> void:
	var scene: PackedScene=load("res://Offline.tscn")
	var instance=scene.instantiate()
	instance.difficulty=level
	get_tree().root.add_child(instance)
	get_tree().current_scene=instance
	queue_free()
func open_online() -> void:
	get_tree().change_scene_to_file("res://Main.tscn")

func open_shop() -> void:
	get_tree().change_scene_to_file("res://Shop.tscn")

func open_profile() -> void:
	get_tree().change_scene_to_file("res://Profile.tscn")
