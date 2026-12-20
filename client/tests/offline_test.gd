extends SceneTree
const Model=preload("res://offline_game.gd")
var failed:=false
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func _initialize() -> void:
	for level in range(3):
		for seed_value in range(25):
			var g=Model.new(); g.start(level,seed_value)
			check(g.bonuses.size()==3,"bonus count")
			for k in g.clues: check(not g.solution.has(k),"clue collision")
			var rounds:=0
			while not g.finished and rounds<100:
				var available: Array=[]
				for k in g.solution:
					if not g.board.has(k): available.append(g.solution[k])
				for t in g.hand:
					check(available.has(t),"invalid dealt tile"); available.erase(t)
				var r: Dictionary
				if g.player==0: r=g.submit({})
				else: r=g.bot_move()
				check(r.ok,"turn rejected"); rounds+=1
			check(g.finished,"bot never finished")
			var total: int=g.solution.size()+g.bonuses.size()
			for w in g.words: total+=w.size()
			check(g.scores[0]+g.scores[1]==total,"score total incorrect")
	print("Offline tests: 75 complete games, all difficulties")
	quit(1 if failed else 0)
