"""Tiling detail textures, one per faction (Module 22): panel lines, rivets, weld seams, scratches.

The game lays them over every model of that faction as a multiplying detail layer, projected along the
model's own axes (scripts/core/model_utils.gd), so the fine detail stays sharp however small the per-model
baked texture is. White means "no change"; the textures are mostly ~0.93 with darker seams.
Each faction has its own look:
  alliance   - large, clean, precisely cut panels with fine seams and few rivets
  federation - heavy rectangular plates, dense rivet rows, chipped paint
  rebels     - patchwork of welded scrap plates in different shades, weld beads, scratches and dents
"""
import os
import random
import bpy
import numpy as np
from common import MODELS_DIR

SIZE = 256
IMPORT_FILE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=1
compress/lossy_quality=0.9
mipmaps/generate=true
detect_3d/compress_to=0
"""

# faction: (smallest panel, split depth, seam darkness, rivet spacing (0 = none), rivet share, scratches,
#           panel shade spread, base)
STYLE = {
    "alliance": (0.22, 4, 0.55, 0.0, 0.0, 30, 0.03, 0.95),
    "federation": (0.18, 4, 0.5, 0.028, 0.8, 90, 0.05, 0.92),
    "rebels": (0.12, 5, 0.45, 0.04, 0.35, 260, 0.14, 0.9),
}


def _panels(rng, min_size, depth):
    """Recursively split the unit square into rectangles (tiles seamlessly: all cuts lie inside it)."""
    out = []

    def split(x0, y0, x1, y1, d):
        w, h = x1 - x0, y1 - y0
        if d == 0 or (w < 2 * min_size and h < 2 * min_size) or (d < depth - 1 and rng.random() < 0.15):
            out.append((x0, y0, x1, y1))
            return
        if (w > h and w >= 2 * min_size) or h < 2 * min_size:
            c = x0 + w * rng.uniform(0.3, 0.7)
            split(x0, y0, c, y1, d - 1)
            split(c, y0, x1, y1, d - 1)
        else:
            c = y0 + h * rng.uniform(0.3, 0.7)
            split(x0, y0, x1, c, d - 1)
            split(x0, c, x1, y1, d - 1)

    split(0.0, 0.0, 1.0, 1.0, depth)
    return out


def _stamp(img, cx, cy, radius, value, ring=None):
    r = int(radius * SIZE) + 2
    px, py = int(cx * SIZE), int(cy * SIZE)
    ys, xs = np.mgrid[-r:r + 1, -r:r + 1]
    d = np.sqrt(xs ** 2 + ys ** 2) / SIZE
    mask = d <= radius
    yy, xx = (ys + py) % SIZE, (xs + px) % SIZE
    img[yy[mask], xx[mask]] *= value
    if ring:
        rm = (d > radius) & (d <= radius * 1.6)
        img[yy[rm], xx[rm]] *= ring


def make(faction):
    min_size, depth, seam, rivet_gap, rivet_share, scratches, spread, base = STYLE[faction]
    rng = random.Random({"alliance": 11, "federation": 23, "rebels": 37}[faction])
    img = np.full((SIZE, SIZE, 3), base)
    ys, xs = np.mgrid[0:SIZE, 0:SIZE]
    u, v = (xs + 0.5) / SIZE, (ys + 0.5) / SIZE
    panels = _panels(rng, min_size, depth)
    px = 1.0 / SIZE
    for (x0, y0, x1, y1) in panels:
        inside = (u >= x0) & (u < x1) & (v >= y0) & (v < y1)
        shade = 1.0 - rng.random() * spread
        tint = np.array([1.0, 1.0, 1.0])
        if faction == "rebels" and rng.random() < 0.3:
            tint = np.array([1.0, 0.86, 0.74])      # a rusty scrap plate
        img[inside] *= shade * tint
        # seams: a dark groove with a lit lip just below/right of it
        for edge_dist, lip in ((np.minimum(np.abs(u - x0), np.abs(u - x1)), np.abs(u - x0)),
                               (np.minimum(np.abs(v - y0), np.abs(v - y1)), np.abs(v - y0))):
            groove = inside & (edge_dist < 1.2 * px)
            img[groove] *= seam
            lit = inside & (lip >= 1.2 * px) & (lip < 2.6 * px)
            img[lit] = np.minimum(img[lit] * 1.07, 1.0)
        # rivet rows along some panel edges
        if rivet_gap and rng.random() < rivet_share:
            inset = 3.5 * px
            for (a0, a1, fixed, horizontal) in ((x0, x1, y0 + inset, True), (x0, x1, y1 - inset, True),
                                                (y0, y1, x0 + inset, False), (y0, y1, x1 - inset, False)):
                n = int((a1 - a0) / rivet_gap)
                for k in range(1, n):
                    t = a0 + k * (a1 - a0) / n
                    cx, cy = (t, fixed) if horizontal else (fixed, t)
                    _stamp(img, cx, cy, 1.4 * px, 1.06, ring=0.7)
        # weld beads (rebels): a bumpy bright-dark line along one edge
        if faction == "rebels" and rng.random() < 0.5:
            n = int((x1 - x0) / (2.2 * px))
            for k in range(n):
                _stamp(img, x0 + k * 2.2 * px, y0 + 2.5 * px, 1.6 * px, 0.8 if k % 2 else 1.05)
    # scratches: short thin bright lines
    for _ in range(scratches):
        x, y = rng.random(), rng.random()
        ang = rng.uniform(0, np.pi)
        length = rng.uniform(0.01, 0.05)
        for s in np.linspace(0, length, int(length * SIZE * 1.5) + 2):
            ix = int((x + np.cos(ang) * s) * SIZE) % SIZE
            iy = int((y + np.sin(ang) * s) * SIZE) % SIZE
            img[iy, ix] = np.minimum(img[iy, ix] * 1.12, 1.0)
    # dents and chipped paint (federation, rebels): small dark blotches
    for _ in range({"alliance": 0, "federation": 60, "rebels": 120}[faction]):
        _stamp(img, rng.random(), rng.random(), rng.uniform(1.5, 4.0) * px, rng.uniform(0.75, 0.9))
    # fine grain
    grain = np.random.default_rng(len(faction)).normal(0, 0.012, (SIZE, SIZE, 1))
    img = np.clip(img + grain, 0, 1)
    return img


def save(img, path):
    image = bpy.data.images.new(os.path.basename(path), SIZE, SIZE, alpha=False)
    srgb = np.where(img <= 0.0031308, img * 12.92, 1.055 * np.power(img, 1 / 2.4) - 0.055)
    rgba = np.concatenate([srgb, np.ones((SIZE, SIZE, 1))], 2)[::-1].astype(np.float32)
    image.pixels.foreach_set(rgba.ravel())
    image.filepath_raw = path
    image.file_format = "JPEG"
    image.save(filepath=path, quality=90)
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w") as f:
            f.write(IMPORT_FILE)
    print(f"  wrote {path}")


def build():
    out = os.path.join(MODELS_DIR, "common")
    os.makedirs(out, exist_ok=True)
    for faction in STYLE:
        save(make(faction), os.path.join(out, f"detail_{faction}.jpg"))
