"""Generate the tileable terrain textures (Module 16).

Writes two vertical strips, one 512 px tile per layer, imported by Godot as Texture2DArray:
  textures/terrain/terrain_albedo.png  RGB = color (sRGB), A = height (for height blending)
  textures/terrain/terrain_normal.png  RG = normal x/y (0.5 = flat), B = roughness, A = ambient occlusion

Layers (array index, must match scripts/core/terrain.gdshader and TerrainBuilder):
  0 sand    wind ripples and grain        1 dirt    compacted base ground with dry cracks
  2 road    packed track with fine grit   3 rock    layered sandstone with cracks
  4 gravel  pebbles in sand               5 scrub   dry grass clumps

Every pattern is built from periodic noise, so tiles repeat without seams. Deterministic (fixed seeds).
Usage: python3 tools/textures/terrain_textures.py   (or tools/build_textures.sh)
"""
import os
import numpy as np
from PIL import Image

N = 512
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "textures", "terrain")
LAYERS = ["sand", "dirt", "road", "rock", "gravel", "scrub"]

_yy, _xx = np.mgrid[0:N, 0:N].astype(np.float64) / N   # 0..1 texture coordinates


# ------------------------------------------------------------------ periodic noise

def value_noise(period, rng):
    """Smooth value noise on a `period` x `period` grid that wraps, so the tile repeats seamlessly."""
    g = rng.random((period, period))
    x = _xx * period
    y = _yy * period
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    tx = x - x0
    ty = y - y0
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    x0 %= period
    y0 %= period
    x1 = (x0 + 1) % period
    y1 = (y0 + 1) % period
    a = g[y0, x0] * (1 - tx) + g[y0, x1] * tx
    b = g[y1, x0] * (1 - tx) + g[y1, x1] * tx
    return a * (1 - ty) + b * ty


def fbm(base_period, octaves, rng, persistence=0.5):
    total = np.zeros((N, N))
    amp = 1.0
    norm = 0.0
    period = base_period
    for _ in range(octaves):
        total += value_noise(period, rng) * amp
        norm += amp
        amp *= persistence
        period *= 2
    return total / norm


def voronoi(cells, rng, jitter=0.9):
    """Periodic Voronoi with one jittered point per cell of a `cells` x `cells` grid.
    Returns (F1, F2, cell_id), distances in units of one cell."""
    pts = (rng.random((cells, cells, 2)) - 0.5) * jitter + 0.5   # point inside each cell, cell units
    ids = rng.random((cells, cells))
    x = _xx * cells
    y = _yy * cells
    cx = np.floor(x).astype(int)
    cy = np.floor(y).astype(int)
    f1 = np.full((N, N), 9.0)
    f2 = np.full((N, N), 9.0)
    cid = np.zeros((N, N))
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            nx = cx + ox
            ny = cy + oy
            p = pts[ny % cells, nx % cells]
            dx = nx + p[..., 0] - x
            dy = ny + p[..., 1] - y
            d = np.sqrt(dx * dx + dy * dy)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            cid = np.where(closer, ids[ny % cells, nx % cells], cid)
            f1 = np.where(closer, d, f1)
    return f1, f2, cid


def norm01(a):
    lo, hi = np.percentile(a, 0.5), np.percentile(a, 99.5)
    return np.clip((a - lo) / max(hi - lo, 1e-6), 0.0, 1.0)


def lerp(a, b, t):
    t = t[..., None] if np.ndim(t) == 2 else t
    return a + (b - a) * t


def rgb(r, g, b):
    return np.array([r, g, b], dtype=np.float64) / 255.0


# ------------------------------------------------------------------ layers
# Each returns (albedo HxWx3 in 0..1 sRGB, height 0..1, roughness 0..1, normal strength).

def sand(rng):
    ripple_warp = fbm(3, 3, rng)
    ripples = 0.5 + 0.5 * np.sin(2 * np.pi * (19 * _yy + 2.5 * ripple_warp))
    ripples = ripples ** 1.6
    dunes = fbm(2, 3, rng)
    grain = value_noise(256, rng)
    speck = (value_noise(160, rng) > 0.82).astype(float)
    h = 0.55 * ripples + 0.25 * dunes + 0.12 * grain
    h = norm01(h)
    tone = fbm(4, 4, rng)
    col = lerp(rgb(184, 152, 112), rgb(206, 178, 136), tone)
    col = lerp(col, rgb(170, 136, 96), (1 - ripples) * 0.14)
    col *= (0.93 + 0.12 * grain)[..., None]
    col = lerp(col, rgb(120, 92, 66), speck * 0.35)
    rough = 0.9 - 0.05 * ripples
    return col, h, rough, 2.0


def dirt(rng):
    f1, f2, cid = voronoi(14, rng)
    cracks = np.clip((f2 - f1) / 0.09, 0.0, 1.0)     # 0 on crack lines
    f1b, f2b, _ = voronoi(40, rng)
    fine = np.clip((f2b - f1b) / 0.12, 0.0, 1.0)
    base = fbm(4, 4, rng)
    grain = value_noise(220, rng)
    h = 0.6 * cracks ** 0.5 + 0.15 * fine + 0.15 * base + 0.1 * grain
    h = norm01(h)
    col = lerp(rgb(146, 112, 78), rgb(170, 134, 96), base)
    col = lerp(col, rgb(158, 124, 88), cid * 0.5)
    col = lerp(rgb(112, 84, 60), col, 0.55 + 0.45 * cracks)
    col *= (0.92 + 0.14 * grain)[..., None]
    rough = 0.92 - 0.06 * cracks
    return col, h, rough, 3.0


def road(rng):
    f1, f2, cid = voronoi(70, rng, jitter=1.0)
    grit = np.clip(1.0 - f1 / 0.38, 0.0, 1.0) * (cid > 0.55)
    base = fbm(3, 5, rng)
    grain = value_noise(256, rng)
    ruts = fbm(6, 3, rng)
    h = 0.35 * grit + 0.35 * base + 0.2 * grain + 0.1 * ruts
    h = norm01(h)
    col = lerp(rgb(120, 94, 68), rgb(146, 116, 84), base)
    col = lerp(col, rgb(96, 82, 70), grit * 0.6)
    col = lerp(col, rgb(170, 150, 120), grit * (cid > 0.85) * 0.5)
    col *= (0.9 + 0.16 * grain)[..., None]
    rough = 0.85 - 0.1 * base
    return col, h, rough, 2.0


def rock(rng):
    # sandstone: horizontal strata (texture y = up on cliff faces), warped, with cracks
    strata_noise = fbm(4, 4, rng)
    strata = 0.5 + 0.5 * np.sin(2 * np.pi * (9 * _yy + 1.6 * strata_noise))
    bands = value_noise(9, rng)
    f1, f2, _ = voronoi(5, rng)
    cracks = np.clip((f2 - f1) / 0.05, 0.0, 1.0)
    f1b, f2b, _ = voronoi(22, rng)
    chips = np.clip((f2b - f1b) / 0.1, 0.0, 1.0)
    detail = fbm(16, 4, rng)
    h = 0.35 * strata + 0.3 * cracks ** 0.6 + 0.15 * chips + 0.2 * detail
    h = norm01(h)
    col = lerp(rgb(104, 76, 58), rgb(184, 146, 108), strata * 0.75 + bands * 0.25)
    col = lerp(col, rgb(108, 82, 64), detail * 0.4)
    col = lerp(rgb(52, 40, 32), col, 0.3 + 0.7 * cracks)
    rough = 0.8 + 0.1 * (1 - cracks)
    return col, h, rough, 4.0


def gravel(rng):
    f1, f2, cid = voronoi(34, rng, jitter=0.8)
    size = 0.32 + 0.16 * value_noise(34, rng)
    dome = np.clip(1.0 - (f1 / size) ** 2, 0.0, 1.0)
    pebble = dome > 0.0
    base = fbm(4, 3, rng)
    grain = value_noise(256, rng)
    h = 0.75 * np.sqrt(dome) + 0.15 * base + 0.1 * grain
    h = norm01(h)
    palette = np.array([rgb(150, 140, 128), rgb(118, 104, 92), rgb(170, 150, 124), rgb(96, 88, 82), rgb(140, 110, 84)])
    pc = palette[np.minimum((cid * len(palette)).astype(int), len(palette) - 1)]
    pc *= (0.85 + 0.25 * dome)[..., None]
    sandc = lerp(rgb(170, 132, 90), rgb(190, 150, 104), base)
    col = np.where(pebble[..., None], pc, sandc * 0.85)
    col *= (0.94 + 0.1 * grain)[..., None]
    rough = np.where(pebble, 0.6, 0.9)
    return col, h, rough, 4.0


def scrub(rng):
    clumps = fbm(10, 4, rng)
    tuft_mask = np.clip((clumps - 0.47) / 0.22, 0.0, 1.0)
    # grass blades: the brightest specks of a few high-frequency noise fields
    blades = np.zeros((N, N))
    for _ in range(3):
        blades = np.maximum(blades, value_noise(160, rng))
    blades = np.clip((blades - 0.55) / 0.3, 0.0, 1.0)
    base = fbm(4, 4, rng)
    grain = value_noise(256, rng)
    grass = tuft_mask * blades
    h = 0.55 * grass + 0.25 * tuft_mask + 0.2 * grain
    h = norm01(h)
    soil = lerp(rgb(160, 124, 84), rgb(180, 142, 96), base)
    dry = lerp(rgb(118, 108, 58), rgb(150, 134, 74), base)
    col = lerp(soil, rgb(130, 104, 70), tuft_mask * 0.4)
    col = lerp(col, dry, grass)
    col *= (0.92 + 0.14 * grain)[..., None]
    rough = 0.9 - 0.05 * grass
    return col, h, rough, 2.5


# ------------------------------------------------------------------ maps

def normal_and_ao(h, strength):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    nx, ny, nz = -dx, dy, np.ones_like(h)          # OpenGL-style green (y up)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nx, ny = nx / ln, ny / ln
    # cavity AO: how far below its blurred surroundings a pixel sits
    blur = h.copy()
    for _ in range(6):
        blur = (blur + np.roll(blur, 3, 0) + np.roll(blur, -3, 0) + np.roll(blur, 3, 1) + np.roll(blur, -3, 1)) / 5
    ao = np.clip(1.0 - (blur - h) * 2.5, 0.45, 1.0)
    return nx, ny, ao


def main():
    os.makedirs(OUT, exist_ok=True)
    makers = {"sand": sand, "dirt": dirt, "road": road, "rock": rock, "gravel": gravel, "scrub": scrub}
    albedo = np.zeros((N * len(LAYERS), N, 4), dtype=np.uint8)
    normal = np.zeros((N * len(LAYERS), N, 4), dtype=np.uint8)
    for i, name in enumerate(LAYERS):
        rng = np.random.default_rng(1000 + i * 37)
        col, h, rough, strength = makers[name](rng)
        nx, ny, ao = normal_and_ao(h, strength * 6.0)
        rows = slice(i * N, (i + 1) * N)
        albedo[rows, :, :3] = np.clip(col * 255.0 + 0.5, 0, 255).astype(np.uint8)
        albedo[rows, :, 3] = np.clip(h * 255.0 + 0.5, 0, 255).astype(np.uint8)
        normal[rows, :, 0] = np.clip((nx * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)
        normal[rows, :, 1] = np.clip((ny * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)
        normal[rows, :, 2] = np.clip(rough * 255.0 + 0.5, 0, 255).astype(np.uint8)
        normal[rows, :, 3] = np.clip(ao * 255.0 + 0.5, 0, 255).astype(np.uint8)
        print("  layer %d %-6s mean color %s" % (i, name, tuple(int(c) for c in albedo[rows, :, :3].reshape(-1, 3).mean(0))))
    Image.fromarray(albedo, "RGBA").save(os.path.join(OUT, "terrain_albedo.png"), optimize=True)
    Image.fromarray(normal, "RGBA").save(os.path.join(OUT, "terrain_normal.png"), optimize=True)
    print("  wrote %s (%d layers of %d px)" % (OUT, len(LAYERS), N))


if __name__ == "__main__":
    main()
