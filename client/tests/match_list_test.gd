extends SceneTree
func _initialize() -> void:
	call_deferred("run")
func run() -> void:
	var home=load("res://Home.tscn").instantiate()
	var entries: Array=[{"status":"playing","turn_player":"a","you":"a"},{"status":"playing","turn_player":"b","you":"a"},{"status":"waiting"},{"status":"finished"}]
	if home.filter_active_matches(entries,0).size()!=4 or home.filter_active_matches(entries,1).size()!=1 or home.filter_active_matches(entries,2).size()!=2 or home.filter_active_matches(entries,3).size()!=1:
		push_error("Match filters incorrect"); home.free(); quit(1); return
	home.free()
	var game=load("res://Main.tscn").instantiate()
	var decoded: Dictionary=game.decode_saved_drafts([{"tile":0,"cell":"1:2"},{"tile":3,"cell":"2:2"}])
	if decoded.get(0)!="1:2" or decoded.get(3)!="2:2":
		push_error("Draft restore"); game.free(); quit(1); return
	var b:=Button.new(); game.add_child(b)
	game.add_readable_clues(b,[{"text":"Велика водойма","direction":"down"}])
	var clue: Label=b.find_child("ClueText0",true,false)
	if clue==null or clue.get_theme_font_size("font_size")!=12:
		push_error("Readable clue"); game.free(); quit(1); return
	game.free()
	print("Match list filters and larger clues checked")
	quit(0)
