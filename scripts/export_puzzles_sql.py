"""Build server-only puzzle seed from the tested Godot bank. Never expose answer rows through REST."""
import json
from pathlib import Path
import sys
root = Path(__file__).resolve().parents[1]
import argparse
parser = argparse.ArgumentParser()
parser.add_argument("destination", nargs="?")
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--legacy-only", action="store_true")
mode.add_argument("--new-only", action="store_true")
args = parser.parse_args()
boards = []
for name in ("puzzles.gd","puzzles_extra_1.gd","puzzles_extra_2.gd"):
    raw = (root / "client" / name).read_text(encoding="utf-8")
    boards.extend(json.loads(raw.split("const BOARDS = ",1)[1]))
assert len(boards) == 1000
assert len({tuple(sorted(e[0] for e in b)) for b in boards}) == 1000
start,end = (0,500) if args.legacy_only else (500,1000) if args.new_only else (0,1000)
def literal(v):
    return "'" + json.dumps(v, ensure_ascii=False, separators=(",",":")).replace("'","''") + "'::jsonb"
out = ["begin;"]
if args.new_only:
    out.append("do $$ begin if (select count(*) from kroziq_private.puzzles where id ~ '^uk14_[0-4][0-9][0-9]$')<>500 then raise exception 'LEGACY_BANK_MISSING'; end if; end $$;")
for index in range(start,end):
    entries = boards[index]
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
if args.new_only:
    out.append("do $$ begin if (select count(*) from kroziq_private.puzzles where id ~ '^uk14_[0-9][0-9][0-9]$')<>1000 then raise exception 'BANK_EXPANSION_FAILED'; end if; end $$;")
out.append("commit;")
dest=Path(args.destination) if args.destination else root/"server/003_puzzles.generated.sql"
dest.write_text("\n".join(out)+"\n",encoding="utf-8")
print(f"Exported {end-start} server-only puzzles to {dest}")
