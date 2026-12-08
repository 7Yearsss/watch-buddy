"""Placeholder fish for night fishing (board ㊽): the pocket fish (NinjaAdventure, see World/Art/LICENSE) recoloured
per kind into World/Art/world-f-<id>.png. To be swapped for drawn ones."""
from pathlib import Path
from PIL import Image

ART = Path(__file__).resolve().parents[2] / "apps/apple/World/Art"
BODY = [(52, 90, 82), (121, 184, 206), (143, 239, 241)]  # dark, mid, light
FIN = (255, 173, 93)
KINDS = {
    "minnow": [(70, 80, 90), (150, 160, 170), (210, 215, 220)], "minnow_fin": (180, 190, 200),
    "carp": [(90, 70, 40), (170, 140, 80), (220, 200, 130)], "carp_fin": (200, 120, 60),
    "perch": [(50, 90, 40), (120, 170, 70), (190, 220, 110)], "perch_fin": (230, 90, 60),
    "trout": [(80, 70, 90), (170, 140, 170), (240, 190, 200)], "trout_fin": (220, 110, 130),
    "koi": [(150, 50, 30), (240, 110, 70), (255, 240, 230)], "koi_fin": (255, 255, 255),
    "puffer": [(110, 90, 30), (220, 190, 80), (255, 240, 170)], "puffer_fin": (120, 160, 90),
    "eel": [(30, 40, 50), (70, 90, 110), (120, 150, 160)], "eel_fin": (90, 200, 180),
    "moonfish": [(70, 80, 150), (170, 180, 240), (250, 245, 210)], "moonfish_fin": (255, 220, 120),
}
src = Image.open(ART / "world-i-fish.png").convert("RGBA")
for kind in [k for k in KINDS if not k.endswith("_fin")]:
    swap = {**dict(zip(BODY, KINDS[kind])), FIN: KINDS[kind + "_fin"]}
    out = Image.new("RGBA", src.size)
    out.putdata([(*swap.get(p[:3], p[:3]), p[3]) if p[3] else p for p in src.getdata()])
    out.save(ART / f"world-f-{kind}.png")
    print(kind)
