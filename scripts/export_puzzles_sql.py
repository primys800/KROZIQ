"""Build server-only puzzle seed from the tested Godot bank. Never expose answer rows through REST."""
import json
from pathlib import Path
import sys
root = Path(__file__).resolve().parents[1]
raw = (root / "client/puzzles.gd").read_text(encoding="utf-8")
boards = json.loads(raw.split("const BOARDS = ",1)[1])
assert len(boards) == 500
def literal(v):
    return "'" + json.dumps(v, ensure_ascii=False, separators=(",",":")).replace("'","''") + "'::jsonb"
out = ["begin;"]
for index, entries in enumerate(boards):
    clues, solution, words = [], {}, []
    assert len(entries) >= 30
    for word,y,x,dy,dx,clue,img in entries:
        cy,cx=y-dy,x-dx
        assert 0<=cy<14 and 0<=cx<8 and (dy,dx) in ((1,0),(0,1))
        clues.append(dict(cell=f"{cy}:{cx}",text=clue,direction="down" if dy else "right",image=img))
        cells=[]
        for j,ch in enumerate(word):
            yy,xx=y+j*dy,x+j*dx
            assert 0<=yy<14 and 0<=xx<8
            k=f"{yy}:{xx}"
            assert solution.get(k,ch)==ch
            solution[k]=ch
            cells.append(k)
        words.append(cells)
    assert not any(c["cell"] in solution for c in clues)
    assert len(solution)>=75
    out.append(f"insert into kroziq_private.puzzles(id,width,height,clues,solution,words) values ('uk14_{index:03d}',8,14,{literal(clues)},{literal(solution)},{literal(words)}) on conflict(id) do nothing;")
out.append("commit;")
dest=Path(sys.argv[1]) if len(sys.argv)>1 else root/"server/003_puzzles.generated.sql"
dest.write_text("\n".join(out)+"\n",encoding="utf-8")
print(f"Exported {len(boards)} server-only puzzles to {dest}")
