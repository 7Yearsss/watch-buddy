"""Night-fishing fish (board ㊽): cut from "Pixel Art Fish Pack 1" by iiarielsl (itch.io; royalty free, commercial use
without attribution, no resale of the pack itself; see World/Art/LICENSE) into World/Art/world-f-<id>.png, 32x32,
facing left like the old ones. The sheet (download it from the pack page; it is git-ignored, not to be redistributed) is 7 x 3 cells of 32 px, cells numbered row by row."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
ART = ROOT / "apps/apple/World/Art"
SHEET = Path(__file__).with_name("fish_pack.png")
CELLS = {"minnow": 2, "carp": 1, "perch": 4, "trout": 15, "koi": 7, "puffer": 3, "eel": 14, "moonfish": 11}

src = Image.open(SHEET).convert("RGBA")
for kind, n in CELLS.items():
    r, c = divmod(n, 7)
    src.crop((c * 32, r * 32, c * 32 + 32, r * 32 + 32)).save(ART / f"world-f-{kind}.png")
    print(kind, n)
