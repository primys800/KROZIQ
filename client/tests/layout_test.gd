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
		for item in [screen.board_view,screen.grid,screen.tray,screen.submit_button,screen.clear_button,screen.booster_row,screen.helper_bar,screen.game_shortcut.button]:
			var rect: Rect2=item.get_global_rect()
			if not boundary.grow(1).encloses(rect):
				failed=true
				push_error("Layout outside screen: %s %s %s"%[dimensions,item.name,rect])
		var parts: Dictionary=screen.game_shortcut
		for count in [0,1,12,99,100]:
			preload("res://ui_style.gd").update_game_shortcut(parts,count)
			for frame in range(3): await process_frame
			var rect: Rect2=parts.button.get_global_rect()
			check(rect.grow(1).encloses(parts.caption.get_global_rect()),"Shortcut caption inside button")
			check(rect.grow(1).encloses(parts.icon.get_global_rect()),"Shortcut icon inside button")
			if count>0: check(rect.grow(1).encloses(parts.badge.get_global_rect()),"Shortcut badge inside button")
			check(not parts.caption.text.contains("\n"),"Single-line caption")
			var font: Font=parts.caption.get_theme_font("font")
			var font_size: int=parts.caption.get_theme_font_size("font_size")
			check(font.get_string_size(parts.caption.text,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x<=parts.caption.size.x+1,"Full text fits caption")
			check(not parts.icon.get_global_rect().intersects(parts.caption.get_global_rect()),"Icon and caption do not overlap")
		preload("res://ui_style.gd").update_game_shortcut(parts,0)
		var viewport: Control=screen.board_view
		var initial: Rect2=viewport.get_global_rect()
		var rack_before: Rect2=screen.tray.get_global_rect()
		var center: Vector2=viewport.size*0.5
		check(screen.turn_badge.get_parent()==screen.stack,"turn badge without zoom buttons")
		viewport.begin_touch(0,center-Vector2(30,0))
		viewport.begin_touch(1,center+Vector2(30,0))
		viewport.move_touch(1,center+Vector2(90,0))
		check(is_equal_approx(viewport.zoom,2.0) and viewport.blocks_board_action(),"pinch to zoom")
		viewport.move_touch(1,center+Vector2(150,0))
		check(viewport.zoom==2.5 and screen.grid.scale==Vector2(2.5,2.5),"maximum pinch zoom")
		var target: String=screen.game.solution.keys()[0]
		screen.place(target,0)
		check(screen.drafts.is_empty(),"gesture cannot place tile")
		var before: Vector2=viewport.content.position
		viewport.move_touch(0,center-Vector2(10,20))
		viewport.move_touch(1,center+Vector2(170,-20))
		check(viewport.content.position!=before,"two finger pan moves board")
		viewport.end_touch(1)
		check(viewport.blocks_board_action(),"gesture remains active until both fingers released")
		viewport.end_touch(0)
		check(viewport.touches.is_empty() and not viewport.gesturing,"gesture ends cleanly")
		viewport.suppress_until=0
		viewport.pan_by(Vector2(-10000,-10000))
		check(viewport.content.position.x<=0 and viewport.content.position.y<=0,"pan clamps")
		check(viewport.content.position.x+viewport.content.size.x*viewport.zoom>=viewport.size.x-1,"right edge reachable")
		check(viewport.content.position.y+viewport.content.size.y*viewport.zoom>=viewport.size.y-1,"bottom edge reachable")
		check(viewport.clip_contents,"zoom clipped")
		check(viewport.get_global_rect()==initial and screen.tray.get_global_rect()==rack_before,"zoom leaves rack and viewport fixed")
		screen.place(target,0)
		check(screen.drafts.get(0,"")==target,"placement works after gesture")
		check(is_equal_approx(viewport.zoom,2.5),"render retains zoom")
		screen.clear_drafts()
		viewport.begin_touch(0,center-Vector2(100,0))
		viewport.begin_touch(1,center+Vector2(100,0))
		viewport.move_touch(1,center-Vector2(50,0))
		check(viewport.zoom==1.0 and viewport.content.position==Vector2.ZERO,"pinch inward restores full board")
		viewport.end_touch(1)
		viewport.end_touch(0)
		viewport.suppress_until=0
		viewport.reset_view()
		# Confirm both single and double textual clue labels fit more lines.
		var q: Button=screen.clue_button("0:0",[{"text":"Велика солона водойма","arrow":"→","image":""},{"text":"Природна водойма","arrow":"↓","image":""}])
		var label=q.find_child("ClueText0",true,false)
		var fit: Dictionary=label.fit(Vector2(46,23))
		check(label.double_clue and fit.font_size==10 and fit.scale==1.0 and not fit.lines.is_empty(),"fixed double clue font")
		q.free()
		screen.queue_free()
		await process_frame
	print("Game layout and zoom checked at 16:9, 18:9 and 20:9")
	quit(1 if failed else 0)
