extends RefCounted
const WIDTH := 8
const HEIGHT := 14
const Puzzles=preload("res://puzzle_bank.gd")
var puzzle_index: int=-1
var solution: Dictionary={}
var clues: Dictionary={}
var words: Array=[]
var board: Dictionary={}
var bonuses: Array=[]
var hand: Array=[]
# Keep the human rack between turns; it never restricts the bot's independent deal.
var retained_hand: Array=[]
var scores: Array[int]=[0,0]
var player:=0
var finished:=false
var difficulty:=1
var rng:=RandomNumberGenerator.new()

func start(level: int=1, seed_value: int=-1, requested_puzzle: int=-1) -> void:
	difficulty=clampi(level,0,2)
	if seed_value<0: rng.randomize()
	else: rng.seed=seed_value
	solution.clear(); clues.clear(); words.clear(); board.clear(); bonuses.clear()
	scores=[0,0]; player=0; finished=false
	hand.clear(); retained_hand.clear()
	var count: int=Puzzles.BOARDS.size()
	if requested_puzzle>=0 and requested_puzzle<count: puzzle_index=requested_puzzle
	else:
		var next: int=rng.randi_range(0,count-1)
		if next==puzzle_index: next=(next+1)%count
		puzzle_index=next
	for e in Puzzles.BOARDS[puzzle_index]:
		var word: String=e[0]
		var y: int=e[1]
		var x: int=e[2]
		var dy: int=e[3]
		var dx: int=e[4]
		var clue_key: String=cell(y-dy,x-dx)
		if not clues.has(clue_key): clues[clue_key]=[]
		clues[clue_key].append({"text":e[5],"arrow":"↓" if dy==1 else "→","image":e[6]})
		var cells: Array=[]
		for i in range(word.length()):
			var k: String=cell(y+dy*i,x+dx*i)
			assert(not solution.has(k) or solution[k]==word[i])
			solution[k]=word[i]; cells.append(k)
		words.append(cells)
	var available: Array=solution.keys()
	for _i in range(3):
		bonuses.append(available.pop_at(rng.randi_range(0,available.size()-1)))
	deal()

func cell(y: int,x: int) -> String:
	return "%d:%d"%[y,x]

func remaining_letters() -> Array:
	var pool: Array=[]
	for k in solution:
		if not board.has(k): pool.append(solution[k])
	return pool

func deal() -> void:
	var available: Array=remaining_letters()
	hand.clear()
	if player==0:
		# Keep unused/wrong letters as long as a matching vacant cell exists.
		# An opponent can fill that cell first; only then replace unusable tiles.
		for letter in retained_hand:
			if not available.has(letter): continue
			available.erase(letter); hand.append(letter)
		retained_hand.clear()
	# The bot always draws from the entire vacant-cell multiset.
	# No deduction for letters present on the human rack.
	for _i in range(mini(5-hand.size(),available.size())):
		hand.append(available.pop_at(rng.randi_range(0,available.size()-1)))

func reveal_letter(target: String,drafts: Dictionary) -> String:
	if player!=0 or finished or not solution.has(target) or board.has(target) or drafts.values().has(target): return ""
	return str(solution[target])

func complete(word: Array,state: Dictionary) -> bool:
	for k in word:
		if not state.has(k): return false
	return true

func submit(placements: Dictionary) -> Dictionary:
	if finished or placements.size()>hand.size(): return {"ok":false}
	var seen: Array=[]
	for i in placements:
		var k: String=str(placements[i])
		if not i is int or i<0 or i>=hand.size() or not solution.has(k) or board.has(k) or seen.has(k): return {"ok":false}
		seen.append(k)
	var before: Dictionary=board.duplicate()
	var points:=0
	var correct:=0
	var completed:=0
	var word_bonus:=0
	var word_awards: Array=[]
	var review: Dictionary={}
	var actor: int=player
	for i in placements:
		var k: String=str(placements[i])
		var ok: bool=hand[i]==solution[k]
		var letter_points: int=(2 if bonuses.has(k) else 1) if ok else 0
		review[k]={"letter":hand[i],"correct":ok,"points":letter_points}
		if ok:
			board[k]={"letter":hand[i],"player":player}
			points+=letter_points
			correct+=1
	for w in words:
		if complete(w,board) and not complete(w,before):
			points+=w.size(); word_bonus+=w.size(); completed+=1
			for k in w:
				if not before.has(k):
					word_awards.append({"cell":k,"points":w.size()})
					break
	if actor==0:
		retained_hand.clear()
		for i in range(hand.size()):
			if not placements.has(i) or not bool(review[str(placements[i])].correct):
				retained_hand.append(hand[i])
	scores[player]+=points
	finished=board.size()==solution.size()
	if finished:
		hand.clear(); retained_hand.clear()
	else:
		player=1-player; deal()
	return {"ok":true,"points":points,"correct":correct,"words":completed,"word_bonus":word_bonus,"word_awards":word_awards,"review":review,"actor":actor}

func bot_move() -> Dictionary:
	if player!=1 or finished: return {"ok":false}
	var limit: int=[1,3,5][difficulty]
	var planned: Dictionary={}
	var used: Array=[]
	for i in range(mini(limit,hand.size())):
		var candidates: Array=[]
		for k in solution:
			if not board.has(k) and not used.has(k) and solution[k]==hand[i]: candidates.append(k)
		if not candidates.is_empty():
			var target: String=candidates[rng.randi_range(0,candidates.size()-1)]
			planned[i]=target; used.append(target)
	return submit(planned)

# Find a matching vacant cell without disturbing existing draft letters.
func hint_target(tile_id: int,drafts: Dictionary) -> String:
	if tile_id<0 or tile_id>=hand.size(): return ""
	for k in solution:
		if not board.has(k) and not drafts.values().has(k) and solution[k]==hand[tile_id]: return k
	return ""

func replacement_hand(drafts: Dictionary) -> Array:
	var pool: Array=[]
	for k in solution:
		if not board.has(k): pool.append(solution[k])
	for i in drafts:
		if i<0 or i>=hand.size() or not pool.has(hand[i]): return []
		pool.erase(hand[i])
	var updated: Array=hand.duplicate()
	for i in range(hand.size()):
		if drafts.has(i): continue
		if pool.is_empty(): return []
		updated[i]=pool.pop_at(rng.randi_range(0,pool.size()-1))
	return updated
