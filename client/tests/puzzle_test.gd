extends SceneTree
const Model=preload("res://offline_game.gd")
const Puzzles=preload("res://puzzle_bank.gd")
var failed:=false
func check(value: bool,reason: String) -> void:
	if not value:
		failed=true
		push_error(reason)
func _initialize() -> void:
	var min_coverage:=112
	var min_letters:=112
	var signatures: Dictionary={}
	var vocabulary: Dictionary={}
	check(Puzzles.BOARDS.size()==1000,"exactly 1000 boards")
	for index in range(Puzzles.BOARDS.size()):
		var entries: Array=Puzzles.BOARDS[index]
		var letters: Dictionary={}
		var clues: Dictionary={}
		var directions: Dictionary={}
		var answers: Dictionary={}
		var pictures:=0
		var crossings:=0
		var horizontal:=0
		var vertical:=0
		var end_cells: Array=[]
		for entry in entries:
			var word: String=entry[0]
			var y: int=entry[1]; var x: int=entry[2]
			var dy: int=entry[3]; var dx: int=entry[4]
			check(word.length()>=2 and word==word.to_upper() and not answers.has(word),"invalid or repeated word %d %s"%[index,word])
			answers[word]=true
			vocabulary[word]=true
			check(dy+dx==1 and dy>=0 and dx>=0 and not str(entry[5]).is_empty(),"invalid clue direction")
			var cy:=y-dy; var cx:=x-dx
			var clue: String="%d:%d"%[cy,cx]
			check(cy>=0 and cy<Model.HEIGHT and cx>=0 and cx<Model.WIDTH and (int(clues.get(clue,0)) & (1 if dx==1 else 2))==0,"clue bounds or collision")
			clues[clue]=int(clues.get(clue,0)) | (1 if dx==1 else 2)
			horizontal+=dx; vertical+=dy
			var ey:=y+dy*word.length(); var ex:=x+dx*word.length()
			if ey<Model.HEIGHT and ex<Model.WIDTH: end_cells.append("%d:%d"%[ey,ex])
			if not str(entry[6]).is_empty():
				pictures+=1
				check(ResourceLoader.exists("res://art/clues/"+str(entry[6])+".svg"),"missing picture")
			var direction: int=1 if dx==1 else 2
			for i in range(word.length()):
				var ry:=y+dy*i; var rx:=x+dx*i
				var key: String="%d:%d"%[ry,rx]
				check(ry>=0 and ry<Model.HEIGHT and rx>=0 and rx<Model.WIDTH,"letter bounds")
				if letters.has(key):
					check(letters[key]==word[i] and (int(directions[key])&direction)==0,"intersection conflict")
					crossings+=1
				letters[key]=word[i]
				directions[key]=int(directions.get(key,0))|direction
		var answer_list: Array=answers.keys(); answer_list.sort()
		var signature: String="|".join(PackedStringArray(answer_list))
		check(not signatures.has(signature),"duplicate answer set")
		signatures[signature]=true
		for key in clues: check(not letters.has(key),"letter overlaps clue")
		for key in end_cells: check(not letters.has(key),"word lacks end boundary")
		check(entries.size()>=30 and horizontal>=10 and vertical>=10,"at least 30 balanced questions")
		var coverage: int=letters.size()+clues.size()
		min_coverage=mini(min_coverage,coverage); min_letters=mini(min_letters,letters.size())
		check(coverage>=104 and letters.size()>=75 and pictures>=2 and crossings>=12,"density or picture count: %d"%index)
		for y in range(Model.HEIGHT):
			var row_count:=0
			for x in range(Model.WIDTH):
				var k: String="%d:%d"%[y,x]
				if letters.has(k) or clues.has(k): row_count+=1
			check(row_count>=6,"empty row: %d"%index)
		for x in range(Model.WIDTH):
			var column_count:=0
			for y in range(Model.HEIGHT):
				var k: String="%d:%d"%[y,x]
				if letters.has(k) or clues.has(k): column_count+=1
			check(column_count>=11,"empty column: %d"%index)
		for difficulty in range(3):
			var game=Model.new(); game.start(difficulty,index+100,index)
			var turns:=0
			while not game.finished and turns<200:
				var result: Dictionary
				if game.player==0:
					var placement: Dictionary={}
					var used: Array=[]
					for i in range(game.hand.size()):
						for k in game.solution:
							if not game.board.has(k) and not used.has(k) and game.solution[k]==game.hand[i]:
								placement[i]=k; used.append(k); break
					check(placement.size()==game.hand.size(),"unusable letter")
					result=game.submit(placement)
				else: result=game.bot_move()
				check(result.ok,"turn rejected")
				turns+=1
			check(game.finished,"unsolvable board")
			var expected: int=letters.size()+game.bonuses.size()
			for word in game.words: expected+=word.size()
			check(game.scores[0]+game.scores[1]==expected,"incorrect final score")
	check(vocabulary.size()>500,"expanded vocabulary")
	print("Validated %d puzzles, %d complete games, minimum coverage %d/112, minimum letters %d"%[Puzzles.BOARDS.size(),Puzzles.BOARDS.size()*3,min_coverage,min_letters])
	quit(1 if failed else 0)
