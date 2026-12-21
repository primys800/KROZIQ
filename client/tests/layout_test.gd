extends SceneTree
var failed:=false
func _initialize() -> void:
	run.call_deferred()
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func run() -> void:
	var root:=get_root()
	for dimensions in [Vector2i(540,960),Vector2i(540,1080),Vector2i(540,1200)]:
		root.size=dimensions
		var screen=load("res://Offline.tscn").instantiate()
		root.add_child(screen)
		for frame in range(5): await process_frame
		var boundary: Rect2=screen.get_global_rect()
		for item in [screen.board_view,screen.grid,screen.tray,screen.submit_button,screen.clear_button,screen.booster_row,screen.zoom_reset]:
			var rect: Rect2=item.get_global_rect()
			if not boundary.grow(1).encloses(rect):
				failed=true
				push_error("Layout outside screen: %s %s %s"%[dimensions,item.name,rect])
		var viewport: Control=screen.board_view
		var initial: Rect2=viewport.get_global_rect()
		var rack_before: Rect2=screen.tray.get_global_rect()
		screen.zoom_plus.pressed.emit()
		check(is_equal_approx(viewport.zoom,1.25),"zoom plus")
		check(screen.zoom_reset.text=="125%","scale percentage")
		viewport.set_zoom(2.5)
		check(screen.zoom_plus.disabled and screen.grid.scale==Vector2(2.5,2.5),"maximum zoom")
		viewport.pan_by(Vector2(-10000,-10000))
		check(viewport.content.position.x<=0 and viewport.content.position.y<=0,"pan clamps")
		check(viewport.content.position.x+viewport.content.size.x*viewport.zoom>=viewport.size.x-1,"right edge remains reachable")
		check(viewport.content.position.y+viewport.content.size.y*viewport.zoom>=viewport.size.y-1,"bottom edge remains reachable")
		check(viewport.clip_contents,"zoom clipped")
		check(viewport.get_global_rect()==initial and screen.tray.get_global_rect()==rack_before,"zoom never moves rack or board viewport")
		screen.zoom_pan.button_pressed=true
		check(viewport.blocks_board_action(),"pan mode blocks gameplay taps")
		var target: String=screen.game.solution.keys()[0]
		screen.place(target,0)
		check(screen.drafts.is_empty(),"pan cannot place a tile")
		screen.zoom_pan.button_pressed=false
		screen.place(target,0)
		check(screen.drafts.get(0,"")==target,"tile placement still works when zoomed")
		check(is_equal_approx(viewport.zoom,2.5),"render retains zoom")
		screen.clear_drafts()
		screen.zoom_reset.pressed.emit()
		check(viewport.zoom==1.0 and viewport.content.position==Vector2.ZERO and not viewport.pan_mode,"reset restores full board")
		var center: Vector2=viewport.size*0.5
		viewport.begin_touch(0,center-Vector2(30,0))
		viewport.begin_touch(1,center+Vector2(30,0))
		viewport.move_touch(1,center+Vector2(90,0))
		check(viewport.zoom>1.9 and viewport.blocks_board_action(),"two-finger pinch increases scale")
		viewport.end_touch(1)
		viewport.end_touch(0)
		check(viewport.touches.is_empty() and not viewport.gesturing,"gesture ends cleanly")
		viewport.suppress_until=0
		viewport.reset_view()
		# Confirm both single and double textual clue labels fit more lines.
		var q: Button=screen.clue_button("0:0",[{"text":"Велика солона водойма","arrow":"→","image":""},{"text":"Природна водойма","arrow":"↓","image":""}])
		var label: Label=q.find_child("ClueText0",true,false)
		check(label.max_lines_visible==2 and label.get_theme_font_size("font_size")==7,"double clue smaller and multiline")
		q.free()
		screen.queue_free()
		await process_frame
	print("Game layout and zoom checked at 16:9, 18:9 and 20:9")
	quit(1 if failed else 0)
