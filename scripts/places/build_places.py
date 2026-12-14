"""The four places you can sail to (docs/design/35, boards ㊲–㊸), drawn from scarloxy's Monster Pixel World tileset
(CC BY 4.0, credited in Settings and apps/apple/Shared/Sprites/LICENSE-creatures.txt).

    python -I scripts/places/build_places.py <dir holding mpw/tileset/tileset.png> apps/apple/iOS/World/Places

Writes place-<land>.png (14 x 26 tiles of 16 px, portrait, the boat lands at the bottom) and places.json: where you
start, where each resident lives, where the day's keepsake lies and which tiles can be walked on, all in map pixels.
"""
import json
import os
import random
import sys

from PIL import Image

SRC, OUT = sys.argv[1], sys.argv[2]
TS = Image.open(os.path.join(SRC, 'mpw', 'tileset', 'tileset.png')).convert('RGBA')
T, W, H = 16, 14, 26


def tile(tx, ty):
    return TS.crop((tx * T, ty * T, tx * T + T, ty * T + T))


def trim(im):
    bb = im.getbbox()
    return im.crop(bb) if bb else im


GRASS, SAND, SNOW, SEA = (0, 0), (1, 0), (2, 0), (7, 0)
# autotiles: the top-left of a 3 x 3 block (corners, edges, middle)
PATH, POND, ISLAND, POOL, SNOWPOND, ICE = (0, 1), (0, 13), (6, 7), (9, 7), (18, 7), (18, 19)
TREE, BLUETREE, SNOWTREE, PALM = (0, 304, 32, 352), (32, 304, 64, 352), (64, 304, 96, 352), (96, 304, 128, 352)
ROUND, SMALL, SROUND = (16, 352, 48, 400), (0, 352, 16, 384), (64, 352, 96, 400)
HOUSE, HOUSE_G = (558, 112, 672, 224), (480, 144, 560, 224)
FLOWERS = [(9, 19), (10, 19), (11, 19)]
SHELLS = [(12, 19), (13, 19), (14, 19)]
SNOWBITS = [(15, 19), (16, 19), (17, 19)]


class Place:
    def __init__(self, base):
        self.im = Image.new('RGBA', (W * T, H * T))
        for y in range(H):
            for x in range(W):
                self.im.alpha_composite(tile(*base), (x * T, y * T))
        self.walk = [[True] * W for _ in range(H)]
        self.taken = set()   # tiles that already hold something
        self.props = []      # drawn last, top to bottom

    def area(self, auto, cells, walk=True):
        """Lays an autotile over a set of (x, y) cells; neighbours off the map count as inside."""
        cells = set(cells)

        def inside(x, y):
            return (x, y) in cells or not (0 <= x < W and 0 <= y < H)

        for (x, y) in cells:
            if not (0 <= x < W and 0 <= y < H):
                continue
            cx = 0 if not inside(x - 1, y) else 2 if not inside(x + 1, y) else 1
            cy = 0 if not inside(x, y - 1) else 2 if not inside(x, y + 1) else 1
            self.im.alpha_composite(tile(auto[0] + cx, auto[1] + cy), (x * T, y * T))
            self.walk[y][x] = walk
            self.taken.add((x, y))

    def rect(self, auto, x0, y0, w, h, walk=True):
        self.area(auto, [(x, y) for y in range(y0, y0 + h) for x in range(x0, x0 + w)], walk)

    def put(self, box, tx, ty, block=1):
        """A prop standing with its feet on the bottom of tile row ty - 1, its left edge at tile column tx."""
        im = trim(TS.crop(box))
        self.props.append((ty, im, tx * T, ty * T - im.height))
        cols = max(1, round(im.width / T))
        for y in range(ty - block, ty):
            for x in range(tx, tx + cols):
                if 0 <= x < W and 0 <= y < H:
                    self.walk[y][x] = False
                    self.taken.add((x, y))

    def bits(self, kinds, n, seed, keep):
        rnd = random.Random(seed)
        for i in range(n * 4):
            if n <= 0:
                break
            x, y = rnd.randrange(W), rnd.randrange(H)
            if (x, y) in self.taken or not self.walk[y][x] or any(abs(x - a) < 2 and abs(y - b) < 2 for a, b in keep):
                continue
            self.im.alpha_composite(tile(*kinds[i % len(kinds)]), (x * T, y * T))
            self.taken.add((x, y))
            n -= 1

    def trees(self, kinds, n, seed, keep, gap=2):
        rnd, pts = random.Random(seed), []
        for _ in range(n * 30):
            if len(pts) >= n:
                break
            x, y = rnd.randrange(-1, W), rnd.randrange(2, H + 1)
            foot = [(x, y - 1), (x + 1, y - 1), (x, y - 2), (x + 1, y - 2)]
            if any(f in self.taken for f in foot) or any(abs(x - a) < gap and abs(y - b) < gap for a, b in pts):
                continue
            if any(abs(x + 1 - a) < 3 and abs(y - 1 - b) < 3 for a, b in keep):
                continue
            pts.append((x, y))
            self.put(kinds[len(pts) % len(kinds)], x, y)

    def render(self):
        for _, im, x, y in sorted(self.props, key=lambda p: p[0]):
            self.im.alpha_composite(im, (x, y))
        return self.im


def px(p):
    return [round(p[0] * T), round(p[1] * T)]


def meadow():
    p = Place(GRASS)
    p.rect(PATH, 5, 8, 3, 19)
    p.rect(PATH, -1, 13, 16, 3)
    p.rect(POND, 9, 2, 4, 4, walk=False)
    p.put(HOUSE, 0, 7, block=3)
    spots = {'leafcat': (2.5, 12), 'tit': (11, 8), 'sproutbug': (10.5, 20)}
    start, gather = (6.5, 24), (2.5, 19)
    keep = list(spots.values()) + [start, gather, (6.5, 9)]
    for b, x, y in [(TREE, -1, 11), (ROUND, 12, 12), (SMALL, 8, 5), (TREE, 0, 24), (ROUND, 11, 25), (SMALL, 12, 17)]:
        p.put(b, x, y)
    p.bits(FLOWERS, 26, 3, keep)
    return p, spots, start, gather


def forest():
    p = Place(GRASS)
    p.rect(PATH, 5, 17, 3, 10)
    p.rect(PATH, 5, 14, 7, 3)
    p.rect(PATH, 9, 3, 3, 12)
    p.rect(PATH, 2, 3, 8, 3)
    p.rect(POND, 1, 8, 4, 4, walk=False)
    spots = {'capybara': (3, 14), 'startapir': (12.5, 9), 'squirrel': (3.5, 7.5)}
    start, gather = (6.5, 24), (12, 18.5)
    keep = list(spots.values()) + [start, gather]
    p.trees([TREE, ROUND, SMALL, TREE], 26, 7, keep)
    p.bits(FLOWERS[:1], 6, 4, keep)
    return p, spots, start, gather


def seaside():
    p = Place(SEA)
    p.rect(ISLAND, -2, 9, W + 4, H)
    p.rect(ISLAND, 8, 2, 4, 3, walk=False)   # a sandbar out at sea
    p.rect(POOL, 2, 17, 4, 3, walk=False)    # a tide pool
    for y in range(9):
        for x in range(W):
            p.walk[y][x] = False
    spots = {'dolphin': (3.5, 8.6), 'wavedolphin': (10, 4.4), 'emberrat': (9.5, 14)}
    start, gather = (7, 24), (11.5, 20)
    keep = list(spots.values()) + [start, gather]
    for b, x, y in [(PALM, 0, 13), (PALM, 12, 12), (PALM, 6, 18), (PALM, 0, 25), (PALM, 12, 24), (PALM, 4, 11)]:
        p.put(b, x, y)
    p.bits(SHELLS, 10, 5, keep)
    return p, spots, start, gather


def mountain():
    p = Place(SNOW)
    p.rect(ICE, 2, 15, 5, 4)                         # frozen: you can slide across
    p.rect(SNOWPOND, 8, 3, 5, 4, walk=False)
    spots = {'frostdeer': (4.5, 13), 'snowfox': (10.5, 12), 'moth': (3.5, 6)}
    start, gather = (7, 24), (11, 19.5)
    keep = list(spots.values()) + [start, gather]
    p.trees([SNOWTREE, BLUETREE, SROUND], 18, 11, keep, gap=3)
    p.bits(SNOWBITS, 8, 6, keep)
    return p, spots, start, gather


PLACES = {'meadow': meadow, 'forest': forest, 'seaside': seaside, 'mountain': mountain}

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    data = {}
    for land, make in PLACES.items():
        p, spots, start, gather = make()
        p.render().save(os.path.join(OUT, 'place-%s.png' % land), optimize=True)
        for name, at in list(spots.items()) + [('start', start), ('gather', gather)]:
            x, y = int(at[0]), int(at[1] - 0.01)
            if name in ('start', 'gather') and not p.walk[y][x]:
                raise SystemExit('%s: %s stands on a blocked tile' % (land, name))
        data[land] = {
            'width': W * T, 'height': H * T, 'tile': T,
            'start': px(start), 'gather': px(gather),
            'residents': {k: px(v) for k, v in spots.items()},
            'walk': [''.join('.' if c else '#' for c in row) for row in p.walk],
        }
    with open(os.path.join(OUT, 'places.json'), 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, indent=1)
        f.write('\n')
    print('ok', len(data), 'places')
