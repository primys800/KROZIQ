"""Generate Android launcher layers from the approved KROZIQ icon."""
from pathlib import Path
from PIL import Image, ImageOps
root = Path(__file__).resolve().parents[1] / "client"
source = Image.open(root / "icon.webp").convert("RGBA")
folder = root / "launcher"
folder.mkdir(exist_ok=True)
# Android adaptive safe zone is a centered 264px circle in a 432px layer.
# Keep the full square inside that circle, preserving the original artwork.
fg = Image.new("RGBA", (432, 432))
mark = ImageOps.contain(source, (184, 184), Image.Resampling.LANCZOS)
fg.alpha_composite(mark, ((432-mark.width)//2, (432-mark.height)//2))
fg.save(folder / "foreground.png")
bg = Image.new("RGB", (432, 432), "#157a9e")
bg.save(folder / "background.png")
legacy = Image.new("RGBA", (192, 192), "#157a9e")
mark = ImageOps.contain(source, (174, 174), Image.Resampling.LANCZOS)
legacy.alpha_composite(mark, ((192-mark.width)//2, (192-mark.height)//2))
legacy.save(folder / "main.png")
assert fg.size == (432,432) and legacy.size == (192,192)
print("Launcher assets: 192px legacy, 432px adaptive foreground/background")
