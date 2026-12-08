# -*- coding: utf-8 -*-
"""Adult pet sheets from the two creature packs (docs/design/35, boards ㊹–㊼).

    python -I scripts/sprites/adult_forms.py <packs dir> apps/apple/Shared/Sprites

<packs dir> holds `mpw/` (scarloxy, MPWSP01, CC BY 4.0) and `aaron/` (Aaron Sprites, Generation 0, free for commercial
use). For every form and every starter colour it writes `pet-<starter>-adult-<form>-<action>.png`: a strip of 128 px
square frames, drawn at two pixels per world pixel, facing right like the rest of the pet's sheets, feet on row 120.

The colour: the whole creature is turned to the starter's hue (grass, water, fire); a creature already close to it is
left as drawn. Grey creatures keep their grey and one part takes the colour instead (the rhino's horns and ear, the
badger's tail puff).
"""
import colorsys, math, os, sys
from PIL import Image

PACKS, OUT = sys.argv[1], sys.argv[2]
CELL, FOOT = 128, 120
HUES = {'grass': 95, 'water': 205, 'fire': 14}

# form id: (pack, number, faces left in the pack)
FORMS = {
    'leafcat': ('m', 1, True), 'capybara': ('m', 4, True), 'squirrel': ('a', 19, True),
    'tit': ('m', 5, True), 'owl': ('a', 9, False), 'moth': ('a', 25, False),
    'bear': ('a', 12, True), 'badger': ('a', 1, True), 'ringtail': ('a', 24, False),
    'rhino': ('a', 3, True), 'armadillo': ('m', 8, True), 'whirl': ('a', 17, False),
    'tidedragon': ('m', 14, True), 'scaledragon': ('a', 6, True), 'lavadillo': ('m', 9, True),
    'voltfox': ('a', 11, True), 'shadewolf': ('a', 8, True),
}
# Frames per action, as PetFigure and the world play them.
ACTIONS = {'idle': 4, 'happy': 4, 'talk': 2, 'attack': 3, 'hit': 2, 'sleep': 2, 'sleepy': 2, 'bored': 2}


def load(path):
    return Image.open(path).convert('RGBA')


def strip(im, size=96):
    return [im.crop((i * size, 0, i * size + size, size)) for i in range(im.width // size)]


def source(form):
    pack, n, _ = FORMS[form]
    if pack == 'm':
        base = os.path.join(PACKS, 'mpw', 'sprites', 'sprite%d' % n)
        front = load(base + '.png').crop((0, 0, 96, 96))
        return front, strip(load(base + '_idle.png')), strip(load(base + '_attack.png'))
    front = load(os.path.join(PACKS, 'aaron', 'aaron_gp0_%03d.png' % n))
    return front, None, None


def dominant(im):
    sx = sy = 0.0
    for r, g, b, a in im.getdata():
        if a < 128: continue
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        if s < 0.25 or v < 0.2: continue
        sx += s * math.cos(h * 2 * math.pi); sy += s * math.sin(h * 2 * math.pi)
    return None if sx == 0 and sy == 0 else (math.atan2(sy, sx) / (2 * math.pi)) % 1


def turn(im, d):
    out = im.copy(); po = out.load(); px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0: continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < 0.15: continue
            rr, gg, bb = colorsys.hsv_to_rgb((h + d) % 1, s, v)
            po[x, y] = (round(rr * 255), round(gg * 255), round(bb * 255), a)
    return out


def dark(p):
    return p[3] == 0 or max(p[:3]) < 80


def rhino_part(im):
    """Front horn (rows 20–29 from the left edge in to its outline), back horn, ear; coordinates in the trimmed sprite."""
    bb = im.getbbox(); px = im.load(); ox, oy = bb[0], bb[1]
    at = lambda x, y: px[x + ox, y + oy]
    out = set()
    for y in range(20, 30):
        x = 1
        while not dark(at(x, y)): out.add((x + ox, y + oy)); x += 1
    for y in range(11, 19):
        x = 3
        while x < 10 and not dark(at(x, y)): x += 1
        while x < 10 and dark(at(x, y)): x += 1
        while x < 10 and not dark(at(x, y)): out.add((x + ox, y + oy)); x += 1
    out |= {(x, y) for y in range(im.height) for x in range(im.width) if px[x, y][:3] == (84, 84, 132)}
    return out


def badger_part(im):
    bb = im.getbbox(); px = im.load()
    return {(x, y) for y in range(bb[1] + 26, bb[3]) for x in range(bb[0] + 54, bb[2]) if px[x, y][3] and not dark(px[x, y])}


PARTS = {'rhino': rhino_part, 'badger': badger_part}


def tint(im, pixels, hue):
    out = im.copy(); po = out.load()
    for x, y in pixels:
        r, g, b, a = po[x, y]
        _, _, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        rr, gg, bb = colorsys.hsv_to_rgb(hue / 360, 0.6, min(1, v * 1.1))
        po[x, y] = (round(rr * 255), round(gg * 255), round(bb * 255), a)
    return out


def colour(form, front, frames, hue):
    dom = dominant(front)
    d = 0 if dom is None else hue / 360 - dom
    if abs((d + 0.5) % 1 - 0.5) < 40 / 360: d = 0
    out = [turn(f, d) if d else f for f in frames]
    if form in PARTS:
        part = PARTS[form](front)
        out = [tint(f, part, hue) for f in out]
    return out


def scale_for(h, w):
    """Whole or half steps only, so pixels stay square: the one that lands nearest 84 px tall and still fits."""
    fits = [s for s in (1, 1.5, 2) if max(h, w) * s <= CELL - 8]
    return min(fits, key=lambda s: abs(h * s - 84))


def place(frames, flip, s, box):
    """Each frame cut to the union box, scaled, mirrored if needed, and set into a cell with its feet on FOOT."""
    x0, y0, x1, y1 = box
    out = []
    for f in frames:
        c = f.crop(box)
        if s != 1: c = c.resize((round(c.width * s), round(c.height * s)), Image.NEAREST)
        if flip: c = c.transpose(Image.FLIP_LEFT_RIGHT)
        cell = Image.new('RGBA', (CELL, CELL))
        cell.alpha_composite(c, ((CELL - c.width) // 2, FOOT - c.height))
        out.append(cell)
    return out


def shifted(im, dx=0, dy=0):
    out = Image.new('RGBA', im.size)
    out.alpha_composite(im, (max(0, dx), max(0, dy)), (max(0, -dx), max(0, -dy)))
    return out


def lighter(im, k):
    px = list(im.getdata())
    return Image.frombytes('RGBA', im.size, bytes(
        v for r, g, b, a in px for v in (round(r + (255 - r) * k), round(g + (255 - g) * k), round(b + (255 - b) * k), a)))


def dimmer(im, k):
    px = list(im.getdata())
    return Image.frombytes('RGBA', im.size, bytes(v for r, g, b, a in px for v in (round(r * k), round(g * k), round(b * k), a)))


def sheet(frames):
    out = Image.new('RGBA', (CELL * len(frames), CELL))
    for i, f in enumerate(frames): out.alpha_composite(f, (i * CELL, 0))
    return out


def union(frames):
    boxes = [f.getbbox() for f in frames if f.getbbox()]
    return (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))


def build(form):
    front, idle, attack = source(form)
    flip = FORMS[form][2]
    for starter, hue in HUES.items():
        f0 = colour(form, front, [front], hue)[0]
        if idle:
            idle_c = colour(form, front, idle, hue)
            atk_c = colour(form, front, attack, hue)
            box = union(idle_c + atk_c)
            s = scale_for(box[3] - box[1], box[2] - box[0])
            idle_p = place(idle_c, flip, s, box)
            atk_p = place(atk_c[1:4], flip, s, box)
        else:
            # A still picture: it breathes by sinking a pixel and coming back.
            box = f0.getbbox()
            s = scale_for(box[3] - box[1], box[2] - box[0])
            base = place([f0], flip, s, box)[0]
            idle_p = [base, base, shifted(base, 0, 1), shifted(base, 0, 1)]
            atk_p = [shifted(base, -3, 0), shifted(base, 8, -2), shifted(base, 4, 0)]
        b = idle_p[0]
        acts = {
            'idle': idle_p,
            'happy': [shifted(idle_p[i % len(idle_p)], 0, -dy) for i, dy in enumerate((0, 4, 6, 2))],
            'talk': [b, idle_p[2 % len(idle_p)]],
            'attack': atk_p,
            'hit': [shifted(lighter(b, 0.6), -4, 0), shifted(b, -2, 0)],
            'sleep': [dimmer(b, 0.82), shifted(dimmer(b, 0.82), 0, 1)],
            'sleepy': [b, shifted(b, 0, 1)],
            'bored': [b, idle_p[2 % len(idle_p)]],
        }
        for act, n in ACTIONS.items():
            fr = acts[act]
            assert len(fr) == n, (form, act, len(fr))
            sheet(fr).save(os.path.join(OUT, 'pet-%s-adult-%s-%s.png' % (starter, form, act)), optimize=True)


# The places' residents (docs/design/35, boards ㊳–㊶): `wild-<id>.png`, four idle frames in the same 128 px cells,
# in their own colours, facing right like the other wild sheets.
RESIDENTS = {
    'leafcat': ('m', 1, True), 'sproutbug': ('m', 15, True), 'tit': ('m', 5, True),
    'capybara': ('m', 4, True), 'startapir': ('m', 10, True), 'squirrel': ('a', 19, True),
    'dolphin': ('m', 12, True), 'emberrat': ('m', 7, True), 'wavedolphin': ('m', 13, True),
    'frostdeer': ('m', 6, True), 'snowfox': ('a', 26, True), 'moth': ('a', 25, False),
}


def build_resident(rid):
    FORMS[rid] = RESIDENTS[rid]  # `source` reads FORMS
    front, idle, _ = source(rid)
    flip = RESIDENTS[rid][2]
    if idle:
        box = union(idle)
        s = scale_for(box[3] - box[1], box[2] - box[0])
        frames = place(idle, flip, s, box)
    else:
        box = front.getbbox()
        s = scale_for(box[3] - box[1], box[2] - box[0])
        base = place([front], flip, s, box)[0]
        frames = [base, base, shifted(base, 0, 1), shifted(base, 0, 1)]
    sheet(frames).save(os.path.join(OUT, 'wild-%s.png' % rid), optimize=True)


# The weekly bosses (board ㉞): one creature per type, `wild-boss-<type>.png` (four idle frames) and, where the pack
# has one, `wild-boss-<type>-attack.png` (three). (pack, number, faces left, hue to turn to or None).
BOSSES = {
    'grass': ('m', 3, True, None), 'water': ('a', 13, True, None), 'fire': ('m', 9, True, None),
    'shadow': ('a', 10, False, None), 'ground': ('a', 16, True, None), 'flying': ('m', 16, True, None),
    'fighting': ('a', 7, True, None), 'electric': ('a', 18, True, 26),
}


def build_boss(t):
    pack, n, flip, hue = BOSSES[t]
    FORMS['boss'] = (pack, n, flip)
    front, idle, attack = source('boss')
    d = 0 if hue is None else hue / 360 - (dominant(front) or 0)
    def vivid(f):
        from PIL import ImageEnhance
        out = ImageEnhance.Color(f.convert('RGB')).enhance(2.2).convert('RGBA')
        out.putalpha(f.getchannel('A'))
        return out
    recolour = (lambda fs: [vivid(turn(f, d)) for f in fs]) if d else (lambda fs: fs)
    if idle:
        idle_c, atk_c = recolour(idle), recolour(attack)
        box = union(idle_c + atk_c)
        s = scale_for(box[3] - box[1], box[2] - box[0])
        idle_p = place(idle_c, flip, s, box)
        atk_p = place(atk_c[1:4], flip, s, box)
    else:
        f0 = recolour([front])[0]
        box = f0.getbbox()
        s = scale_for(box[3] - box[1], box[2] - box[0])
        base = place([f0], flip, s, box)[0]
        idle_p = [base, base, shifted(base, 0, 1), shifted(base, 0, 1)]
        atk_p = [shifted(base, -3, 0), shifted(base, 8, -2), shifted(base, 4, 0)]
    sheet(idle_p).save(os.path.join(OUT, 'wild-boss-%s.png' % t), optimize=True)
    sheet(atk_p).save(os.path.join(OUT, 'wild-boss-%s-attack.png' % t), optimize=True)


# Where the fight is (board ㉞): the pack's three fields, `battle-field-<n>.png`.
def build_fields():
    for i in (1, 2, 3):
        load(os.path.join(PACKS, 'mpw', 'backgrounds', 'background%d.png' % i)).save(os.path.join(OUT, 'battle-field-%d.png' % i), optimize=True)


if __name__ == '__main__' and sys.argv[3:] == ['bosses']:
    for t in BOSSES: build_boss(t)
    build_fields()
    print('ok', len(BOSSES), 'bosses')
elif __name__ == '__main__':
    forms = [f for f in FORMS]
    for form in forms: build(form)
    for rid in RESIDENTS: build_resident(rid)
    print('ok', len(forms) * len(HUES) * len(ACTIONS), 'pet sheets,', len(RESIDENTS), 'resident sheets')
