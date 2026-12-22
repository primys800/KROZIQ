extends SceneTree
const Model=preload("res://offline_game.gd")
const Drafts=preload("res://drafts.gd")
var failed:=false
func check(value: bool,reason: String) -> void:
	if not value: failed=true; push_error(reason)
func _initialize() -> void:
	test_drafts_and_review()
	test_retained_hand()
	test_wallet_and_boosters()
	test_puzzles_and_profile()
	for level in range(3):
		for seed_value in range(25):
			var g=Model.new(); g.start(level,seed_value)
			check(g.bonuses.size()==3,"bonus count")
			for k in g.clues: check(not g.solution.has(k),"clue collision")
			var rounds:=0
			while not g.finished and rounds<200:
				var available: Array=[]
				for k in g.solution:
					if not g.board.has(k): available.append(g.solution[k])
				for t in g.hand:
					check(available.has(t),"invalid dealt tile"); available.erase(t)
				var r: Dictionary
				if g.player==0:
					var planned: Dictionary={}
					if g.solution.size()-g.board.size()<=g.hand.size():
						var occupied: Array=[]
						for i in range(g.hand.size()):
							for k in g.solution:
								if not g.board.has(k) and not occupied.has(k) and g.solution[k]==g.hand[i]:
									planned[i]=k; occupied.append(k); break
					r=g.submit(planned)
				else: r=g.bot_move()
				check(r.ok,"turn rejected"); rounds+=1
			check(g.finished,"bot never finished")
			var total: int=g.solution.size()+g.bonuses.size()
			for w in g.words: total+=w.size()
			check(g.scores[0]+g.scores[1]==total,"score total incorrect")
	print("Offline tests: 75 complete games, all difficulties")
	quit(1 if failed else 0)

func test_drafts_and_review() -> void:
	var d: Dictionary={}
	Drafts.move(d,0,"1:1"); Drafts.move(d,1,"1:2")
	check(Drafts.available(d,5)==[2,3,4],"rack compaction")
	Drafts.move(d,0,"1:2")
	check(d[0]=="1:2" and d[1]=="1:1","swap two board tiles")
	Drafts.move(d,0,"1:3")
	check(d[0]=="1:3" and Drafts.index_at(d,"1:2")==-1,"move to empty cell")
	Drafts.move(d,2,"1:1")
	check(not d.has(1) and d[2]=="1:1" and Drafts.available(d,5)==[1,3,4],"replace with rack tile")
	d.erase(0)
	check(Drafts.available(d,5)==[0,1,3,4],"return to rack")
	var g=Model.new(); g.start(0,23)
	var target: String=g.bonuses[0]
	var other: String=""
	for k in g.solution:
		if k!=target and g.solution[k]!=g.solution[target]: other=k; break
	# Ensure the manually constructed test rack is a valid multiset.
	var wrong_letter: String=""
	for k in g.solution:
		if k!=target and g.solution[k]!=g.solution[other]:
			wrong_letter=g.solution[k]; break
	check(not wrong_letter.is_empty(),"valid wrong-letter fixture")
	g.hand=[g.solution[target],wrong_letter]
	var r: Dictionary=g.submit({0:target,1:other})
	check(r.ok and r.review[target].correct and r.review[target].points==2,"correct double letter review")
	check(not r.review[other].correct and r.review[other].points==0 and not g.board.has(other),"wrong red review data")
	check(r.points==2 and r.word_bonus==0,"review points")
	var word_game=Model.new(); word_game.start(0,42)
	var word: Array=word_game.words[0]
	var last: String=word.back()
	for k in word.slice(0,word.size()-1): word_game.board[k]={"letter":word_game.solution[k],"player":0}
	word_game.hand=[word_game.solution[last]]
	var award: Dictionary=word_game.submit({0:last})
	var animated_sum:=0
	for mark in award.review.values(): animated_sum+=int(mark.points)
	for w in award.word_awards: animated_sum+=int(w.points)
	check(award.word_bonus==word.size() and award.word_awards.size()==1,"word flight award")
	check(animated_sum==award.points,"animated points equal awarded points")
	print("Draft movement, rack and per-cell review tests passed")

func test_wallet_and_boosters() -> void:
	var w=preload("res://wallet.gd").new()
	w.storage_path="user://ci_wallet_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(w.storage_path))
	check(w.coins==50 and w.match_reward(98)==68 and w.match_reward(1)==0,"new wallet and integer reward")
	check(w.price("hint",5)==810,"bundle pricing")
	check(w.price("hint",2)==360 and w.price("time",2)==440 and w.price("replace",2)==520 and w.price("super",2)==800,"two booster pricing")
	check(not w.buy("hint",1),"new wallet cannot buy immediately")
	w.coins=875
	check(w.buy("hint",5) and w.coins==65 and w.stock.hint==5,"buy five")
	check(not w.buy("super",1),"insufficient balance")
	check(w.consume("hint") and w.stock.hint==4,"consume")
	check(w.claim_daily("2026-12-20") and not w.claim_daily("2026-12-20"),"daily once")
	var restored=preload("res://wallet.gd").new()
	restored.storage_path=w.storage_path; restored.load_wallet()
	check(restored.coins==85 and restored.stock.hint==4,"wallet persistence")
	check(restored.settle_match("test",70,false)==0 and restored.coins==85,"no KRO before completion")
	check(restored.settle_match("test",70,true)==49 and restored.coins==134,"KRO paid after match")
	check(restored.settle_match("test",70,true)==49 and restored.coins==134,"no duplicate match reward")
	restored.coins=1020
	check(restored.buy_pack(1) and restored.coins==20 and restored.stock.super==1,"mixed pack")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(w.storage_path))
	w.free(); restored.free()
	var g=Model.new(); g.start(0,10)
	var target: String=g.hint_target(0,{})
	check(not target.is_empty() and g.solution[target]==g.hand[0],"valid hint")
	var drafts: Dictionary={0:target}
	var replacement: Array=g.replacement_hand(drafts)
	check(replacement.size()==g.hand.size() and replacement[0]==g.hand[0],"keep placed tile")
	var pool: Array=g.solution.values()
	for letter in replacement:
		check(pool.has(letter),"valid replacement multiset"); pool.erase(letter)
	print("Wallet and booster model tests passed")

func test_puzzles_and_profile() -> void:
	var puzzles=preload("res://puzzle_bank.gd")
	var g=Model.new()
	for index in range(puzzles.BOARDS.size()):
		g.start(1,42,index)
		check(g.solution.size()>=35 and g.words.size()>=30,"puzzle density")
		var images:=0
		for k in g.clues:
			check(not g.solution.has(k),"clue overlap")
			for clue in g.clues[k]:
				if not str(clue.image).is_empty():
					images+=1
					check(ResourceLoader.exists("res://art/clues/"+str(clue.image)+".svg"),"image asset")
		check(images>=2,"picture clues")
		for w in g.words:
			for k in w: check(g.solution.has(k),"word cell")
		var old: int=g.puzzle_index
		g.start(1,42)
		check(g.puzzle_index!=old,"no repeat puzzle")
	var p=preload("res://profile_store.gd").new()
	p.storage_path="user://ci_profile_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.storage_path))
	p.load_profile()
	check(p.set_identity("Тест",2),"save nickname")
	var row={"id":"test1","score":30,"rival":20,"level":1,"puzzle":0,"seconds":75,"correct":15,"wrong":5,"words":3,"doubles":2,"boosters":1,"date":"2026-12-20"}
	check(p.record(row) and p.record(row),"record idempotent")
	check(p.totals.games==1 and p.totals.wins==1 and p.totals.correct==15,"aggregate stats")
	var restored=preload("res://profile_store.gd").new()
	restored.storage_path=p.storage_path; restored.load_profile()
	check(restored.nickname=="Тест" and restored.avatar==2 and restored.history.size()==1,"restore profile")
	check(restored.totals.best==30 and restored.totals.by_level[1]==1,"restore aggregate stats")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p.storage_path))
	p.free(); restored.free()
	print("%d puzzle grids, image assets, profile and match history verified"%puzzles.BOARDS.size())

func test_retained_hand() -> void:
	for seed_value in range(50):
		var g=Model.new(); g.start(seed_value%3,seed_value)
		var first: Array=g.hand.duplicate()
		check(first.size()==5,"five starting tiles")
		check(g.submit({}).ok and g.retained_hand==first,"pass keeps all five pending opponent move")
		check(g.bot_move().ok,"independent bot move")
		check_refill(g,first)
		first=g.hand.duplicate()
		var placements: Dictionary={}
		var occupied: Array=[]
		for i in [0,2]:
			for k in g.solution:
				if not g.board.has(k) and not occupied.has(k) and g.solution[k]==first[i]:
					placements[i]=k; occupied.append(k); break
		check(placements.size()==2,"two placements available")
		var kept: Array=[first[1],first[3],first[4]]
		check(g.submit(placements).ok and g.retained_hand==kept,"retain precisely three unused tiles")
		check(g.bot_move().ok,"bot plays after two placements")
		check_refill(g,kept)
		var remaining: Array=[]
		for k in g.solution:
			if not g.board.has(k): remaining.append(g.solution[k])
		for letter in g.hand:
			check(remaining.has(letter),"refill respects remaining multiset")
			remaining.erase(letter)
		var wrong_tile: String=g.hand[0]
		var wrong_target: String=""
		for k in g.solution:
			if not g.board.has(k) and g.solution[k]!=wrong_tile: wrong_target=k; break
		var before_wrong: Array=g.hand.duplicate()
		var wrong: Dictionary=g.submit({0:wrong_target})
		check(wrong.ok and wrong.correct==0 and wrong.points==0 and not g.board.has(wrong_target),"incorrect letter rejected")
		check(g.retained_hand==before_wrong,"incorrect and unplayed tiles all retained")
		check(g.bot_move().ok,"bot plays after wrong placement")
		check_refill(g,before_wrong)
		var mixed: Dictionary={}
		for k in g.solution:
			if not g.board.has(k) and g.solution[k]==g.hand[0]:
				mixed[0]=k; break
		for k in g.solution:
			if not g.board.has(k) and k!=mixed.get(0,"") and g.solution[k]!=g.hand[1]:
				mixed[1]=k; break
		var expected: Array=g.hand.slice(1)
		check(mixed.size()==2,"mixed turn targets")
		var result: Dictionary=g.submit(mixed)
		check(result.ok and result.correct==1 and g.retained_hand==expected,"mixed turn consumes only correct tile")
		check(g.bot_move().ok,"bot plays after mixed turn")
		check_refill(g,expected)
	var end=Model.new(); end.start(2,42)
	var last: String=end.solution.keys()[0]
	for k in end.solution:
		if k!=last: end.board[k]={"letter":end.solution[k],"player":0}
	end.hand=[end.solution[last]]
	check(end.submit({}).ok and end.hand==[end.solution[last]],"same last letter available to both players")
	check(end.bot_move().ok and end.finished and end.board.has(last),"bot can finish without a forced pass")
	# The remaining player rack must still correspond to real vacant cells.
	var late=Model.new(); late.start(2,42)
	var remaining: Array=late.solution.keys().slice(0,4)
	for k in late.solution:
		if not remaining.has(k): late.board[k]={"letter":late.solution[k],"player":0}
	late.deal()
	check(late.hand.size()==4,"four final tiles")
	var human_rack: Array=late.hand.duplicate()
	check(late.submit({}).ok and late.hand.size()==4,"bot gets full independent rack")
	for letter in human_rack: check(late.hand.has(letter),"both players can hold the same letter")
	check(late.bot_move().correct==4 and late.finished,"hard bot fills all four remaining cells")
	# Explicit shared letter race with two distinct letters left.
	var race=Model.new(); race.start(0,17)
	var first_cell: String=race.solution.keys()[0]
	var second_cell: String=""
	for k in race.solution:
		if race.solution[k]!=race.solution[first_cell]: second_cell=k; break
	for k in race.solution:
		if k!=first_cell and k!=second_cell: race.board[k]={"letter":race.solution[k],"player":0}
	race.deal()
	var old_rack: Array=race.hand.duplicate()
	check(race.submit({}).ok and race.hand.size()==2,"no exclusive reservation")
	check(race.bot_move().correct==1 and not race.finished,"easy bot plays one of shared letters")
	check_refill(race,old_rack)
	check(race.hand.size()==1,"obsolete letter removed only when no cell remains")
	check(race.reveal_letter(first_cell if not race.board.has(first_cell) else second_cell,{})==race.hand[0],"hint reveals requested cell")
	print("Retained tiles: 50 seeds, independent draws, contested final cells and correct refills")

func check_refill(g,previous: Array) -> void:
	var pool: Array=g.remaining_letters()
	var kept: Array=[]
	for letter in previous:
		if pool.has(letter): pool.erase(letter); kept.append(letter)
	check(g.hand.slice(0,kept.size())==kept,"all still usable unused tiles preserved in order")
	check(g.hand.size()==mini(5,g.remaining_letters().size()),"refill to legal rack size")
	var remaining: Array=g.remaining_letters()
	for letter in g.hand:
		check(remaining.has(letter),"valid rack multiset"); remaining.erase(letter)
