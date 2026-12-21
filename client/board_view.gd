extends Control
# Only the crossword content is transformed. All other game UI stays fixed.
signal zoom_changed(value: float)
const MIN_ZOOM: float=1.0
const MAX_ZOOM: float=2.5
var content: GridContainer
var zoom: float=1.0
var pan_mode: bool=false
var interaction_blocked: Callable
var touches: Dictionary={}
var gesturing: bool=false
var mouse_panning: bool=false
var last_mouse: Vector2=Vector2.ZERO
var suppress_until: int=0

func _ready() -> void:
	clip_contents=true
	mouse_filter=Control.MOUSE_FILTER_STOP
	resized.connect(sync_layout)

func attach(board: GridContainer) -> void:
	content=board
	add_child(content)
	content.minimum_size_changed.connect(sync_minimum)
	sync_minimum()
	sync_layout()

func sync_minimum() -> void:
	if not is_instance_valid(content): return
	custom_minimum_size=content.get_combined_minimum_size()
	sync_layout.call_deferred()

func sync_layout() -> void:
	if not is_instance_valid(content): return
	content.size=Vector2(maxf(size.x,content.get_combined_minimum_size().x),maxf(size.y,content.get_combined_minimum_size().y))
	clamp_position()

func clamp_position() -> void:
	if not is_instance_valid(content): return
	var extent: Vector2=content.size*zoom
	content.position=Vector2(clampf(content.position.x,minf(0.0,size.x-extent.x),0.0),clampf(content.position.y,minf(0.0,size.y-extent.y),0.0))

func set_zoom(value: float,anchor: Vector2=Vector2(-1,-1)) -> void:
	if not is_instance_valid(content): return
	var next: float=clampf(value,MIN_ZOOM,MAX_ZOOM)
	if anchor.x<0.0 or anchor.y<0.0: anchor=size*0.5
	var board_point: Vector2=(anchor-content.position)/zoom
	zoom=next
	content.scale=Vector2.ONE*zoom
	content.position=anchor-board_point*zoom
	if is_equal_approx(zoom,MIN_ZOOM):
		content.position=Vector2.ZERO
		pan_mode=false
	clamp_position()
	zoom_changed.emit(zoom)

func pan_by(delta: Vector2) -> void:
	if not is_instance_valid(content): return
	content.position+=delta
	clamp_position()

func reset_view() -> void:
	pan_mode=false
	set_zoom(1.0)
	if is_instance_valid(content): content.position=Vector2.ZERO

func set_pan_mode(value: bool) -> void:
	pan_mode=value and zoom>MIN_ZOOM

func blocks_board_action() -> bool:
	return pan_mode or gesturing or Time.get_ticks_msec()<suppress_until

func local_point(point: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse()*point

func begin_touch(index: int,point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO,size).has_point(point): return false
	touches[index]=point
	if touches.size()>=2 or pan_mode:
		gesturing=true
		if get_viewport().gui_is_dragging(): get_viewport().gui_cancel_drag()
		return true
	return false

func move_touch(index: int,point: Vector2) -> bool:
	if not touches.has(index): return false
	var previous: Vector2=touches[index]
	if touches.size()>=2:
		var ids: Array=touches.keys()
		if index!=ids[0] and index!=ids[1]:
			touches[index]=point
			return gesturing
		var other_id: int=int(ids[1] if index==ids[0] else ids[0])
		var other: Vector2=touches[other_id]
		var old_center: Vector2=(previous+other)*0.5
		var new_center: Vector2=(point+other)*0.5
		var old_distance: float=previous.distance_to(other)
		var new_distance: float=point.distance_to(other)
		touches[index]=point
		if old_distance>8.0 and new_distance>8.0:
			set_zoom(zoom*new_distance/old_distance,old_center)
		pan_by(new_center-old_center)
		gesturing=true
		return true
	touches[index]=point
	if gesturing or pan_mode:
		pan_by(point-previous)
		return true
	return false

func end_touch(index: int) -> bool:
	if not touches.has(index): return false
	var handled: bool=gesturing or pan_mode
	touches.erase(index)
	if touches.is_empty():
		gesturing=false
		if handled: suppress_until=Time.get_ticks_msec()+180
	return handled

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or (interaction_blocked.is_valid() and interaction_blocked.call()):
		touches.clear()
		gesturing=false; mouse_panning=false
		return
	if event is InputEventScreenTouch:
		if event.pressed and not event.canceled: begin_touch(event.index,local_point(event.position))
		else: end_touch(event.index)
		# Keep the emulated mouse release available to clear a pressed button.
		# Board callbacks are gated during and immediately after gestures.
	elif event is InputEventScreenDrag:
		if move_touch(event.index,local_point(event.position)): get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device!=-1:
		var point: Vector2=local_point(event.position)
		if event.pressed and Rect2(Vector2.ZERO,size).has_point(point):
			if event.button_index==MOUSE_BUTTON_WHEEL_UP or event.button_index==MOUSE_BUTTON_WHEEL_DOWN:
				set_zoom(zoom+(0.25 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -0.25),point)
				get_viewport().set_input_as_handled()
			elif event.button_index==MOUSE_BUTTON_LEFT and pan_mode:
				mouse_panning=true; last_mouse=point; get_viewport().set_input_as_handled()
		elif not event.pressed and mouse_panning:
			mouse_panning=false; suppress_until=Time.get_ticks_msec()+180
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and mouse_panning and event.device!=-1:
		var point: Vector2=local_point(event.position)
		pan_by(point-last_mouse); last_mouse=point
		get_viewport().set_input_as_handled()
