"""Reference-model and seed-content tests, not an execution of PostgreSQL/Godot."""
import collections
import json
import random
import re
import unittest
from pathlib import Path

SQL = (Path(__file__).resolve().parents[1] / 'server/001_core.sql').read_text()
raw = re.search(r"insert into kroziq_private\.puzzles values \('demo_uk_01',(\d+),(\d+),\s*'([^']*)',\s*'([^']*)',\s*'([^']*)'\);", SQL)
assert raw, 'Puzzle seed missing'
WIDTH, HEIGHT = map(int, raw.group(1,2))
CLUES, SOL, WORDS = (json.loads(raw.group(i)) for i in (3,4,5))

def deal(board, rng):
    remaining = [v for k,v in SOL.items() if k not in board]
    return rng.sample(remaining, min(5,len(remaining)))

def score(board, tiles, placements, bonuses):
    after = dict(board); points = 0; used = set(); cells = set()
    for i, cell in placements:
        if i in used or cell in cells or i < 0 or i >= len(tiles) or cell not in SOL or cell in board:
            raise ValueError('INVALID_PLACEMENT')
        used.add(i); cells.add(cell)
        if tiles[i] == SOL[cell]:
            after[cell] = tiles[i]; points += 2 if cell in bonuses else 1
    for word in WORDS:
        if all(c in after for c in word) and not all(c in board for c in word):
            points += len(word)
    return after, points

class Rules(unittest.TestCase):
    def test_seed(self):
        self.assertEqual(len(CLUES),len(WORDS))
        self.assertEqual(set(SOL),set().union(*map(set,WORDS)))
        self.assertEqual(['КІТ','АБРИКОС','КНИГА','ТЕАТР','МАК','ЛІС'], [''.join(SOL[c] for c in w) for w in (WORDS[1],WORDS[2],WORDS[0],WORDS[3],WORDS[4],WORDS[5])])
        actual=set(map(tuple,WORDS))
        for clue in CLUES:
            y,x=map(int,clue['cell'].split(':')); dy,dx=(1,0) if clue['direction']=='down' else (0,1)
            self.assertNotIn(clue['cell'], SOL)
            word=[]; y+=dy; x+=dx
            while f'{y}:{x}' in SOL:
                word.append(f'{y}:{x}'); y+=dy; x+=dx
            self.assertIn(tuple(word),actual)
        for k in [*SOL,*[c['cell'] for c in CLUES]]:
            y,x=map(int,k.split(':')); self.assertTrue(0<=x<WIDTH and 0<=y<HEIGHT)
    def test_deal_500(self):
        rng=random.Random(42)
        for _ in range(500):
            board={k:SOL[k] for k in rng.sample(list(SOL),rng.randrange(len(SOL)+1))}
            tiles=deal(board,rng)
            self.assertEqual(len(tiles),min(5,len(SOL)-len(board)))
            self.assertFalse(collections.Counter(tiles)-collections.Counter(v for k,v in SOL.items() if k not in board))
    def test_word_length(self):
        w=WORDS[0]; before={k:SOL[k] for k in w[:-1]}
        after,n=score(before,[SOL[w[-1]]],[(0,w[-1])],[])
        self.assertEqual(n,6)
        self.assertEqual(score(after,[],[],[])[1],0)
    def test_double_letter_only(self):
        w=WORDS[0]; before={k:SOL[k] for k in w[:-1]}
        self.assertEqual(score(before,[SOL[w[-1]]],[(0,w[-1])],[w[-1]])[1],7)
    def test_invalid_and_wrong(self):
        self.assertEqual(score({},['Я'],[(0,'1:1')],[]),({},0))
        for move in ([(0,'1:1'),(0,'1:2')],[(0,'1:0')],[(4,'1:1')]):
            with self.assertRaises(ValueError): score({},['К'],move,[])
    def test_finish_full_board(self):
        rng=random.Random(43); board={}; points=0; bonuses=rng.sample(list(SOL),3)
        while len(board)<len(SOL):
            tiles=deal(board,rng); free=[k for k in SOL if k not in board]; placements=[]
            for i,t in enumerate(tiles):
                k=next(k for k in free if SOL[k]==t); free.remove(k); placements.append((i,k))
            board,p=score(board,tiles,placements,bonuses); points+=p
        self.assertEqual(points,len(SOL)+3+sum(map(len,WORDS)))

if __name__=='__main__': unittest.main(verbosity=2)
