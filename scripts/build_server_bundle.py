"""Build a clean-install-only SQL bundle, never includes credentials or CI auth fixtures."""
from pathlib import Path
import subprocess
import sys
import tempfile
root = Path(__file__).resolve().parents[1]
target = Path(sys.argv[1]) if len(sys.argv)>1 else root / "build" / "KROZIQ-server-install.sql"
with tempfile.TemporaryDirectory() as tmp:
    seed = Path(tmp) / "seed.sql"
    subprocess.run([sys.executable, str(root/"scripts/export_puzzles_sql.py"), str(seed)], check=True)
    migrations = sorted((root/"server").glob("[0-9][0-9][0-9]_*.sql"))
    migrations = [p for p in migrations if not p.name.endswith(".generated.sql")]
    assert [int(p.name[:3]) for p in migrations] == list(range(1, 21)), "Update bundle manifest when adding a migration"
    parts = ["-- KROZIQ clean install: NEW Supabase project only. No auth fixtures or credentials.\n",
             "begin;\ndo $$ begin if to_regclass('public.kroziq_matches') is not null then raise exception 'KROZIQ_ALREADY_INSTALLED'; end if; end $$;\n"]
    for path in migrations:
        text = path.read_text(encoding="utf-8").strip()
        start = text.index("begin;")
        assert text.endswith("commit;"), path
        parts.append("-- "+path.name+"\n"+text[start+6:-7])
        if path.name.startswith("002_"):
            text = seed.read_text(encoding="utf-8").strip()
            assert text.startswith("begin;") and text.endswith("commit;")
            parts.append("-- Puzzle bank\n"+text[6:-7])
    parts.append("commit;\n")
    target.parent.mkdir(parents=True,exist_ok=True)
    target.write_text("\n".join(parts),encoding="utf-8")
    print(f"Created {target} ({target.stat().st_size} bytes)")
