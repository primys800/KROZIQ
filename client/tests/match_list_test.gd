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
	var clue=b.find_child("ClueText0",true,false)
	if clue==null or clue.value!="ВЕЛИКА ВОДОЙМА" or clue.fit(Vector2(50,44)).lines.is_empty():
		push_error("Readable clue"); game.free(); quit(1); return
	var long_clue="ПРОТИТАНКОВИЙ ГРАНАТОМЕТ"
	clue.setup(long_clue,false)
	var fit: Dictionary=clue.fit(Vector2(42,46))
	if fit.lines.is_empty() or fit.font_size!=12 or fit.scale!=1.0 or game.clock_text(86400)!="24:00:00":
		push_error("Complete clue or session clock"); game.free(); quit(1); return
	var header=preload("res://match_header.gd").new(); game.add_child(header); header.setup(func(): pass)
	header.set_players("Гравець А","Гравець Б",12,8,0); header.set_resources(200,"5/5"); header.set_clock(38,true,true)
	if header.self_score.text!="12" or header.rival_score.text!="8" or header.turn_label.text!="Ваш хід • 38 с":
		push_error("Online header"); game.free(); quit(1); return
	clue.setup("Вказівний займенник середнього роду",true)
	var words: String=" ".join(clue.fit(Vector2(50,24)).lines)
	if not words.contains("ЦЕ") or words.contains("В. З.") or game.result_value({"delta":-16},"delta")!="-16" or game.result_value({},"words")!="—":
		push_error("Readable clue or result formatting"); game.free(); quit(1); return
	game.free()
	print("Match list, meaningful clues, header and result formatting checked")
	quit(0)
