"""Texture baking for the models (Module 22), called by common.export_glb() just before export.

Every model gets one small texture, laid out by a fresh UV unwrap of all its meshes, holding:
  - ambient occlusion: rays cast from every texel against the model itself and the ground, so creases,
    undersides and contact points stay dark even where the renderer has no ambient occlusion (web build);
  - weathering: dust near the ground, rain streaks down the sides, grime blotches, and per faction style
    (Alliance kept clean, Federation worn, Rebels rusty and patched).
The texture is a colour MULTIPLIER: every material keeps its own colour as the glTF base colour factor and
uses this texture as its base colour texture, so team colour recolouring in the game still works.
Glass and glowing materials are left untouched.

There is no Cycles in the bpy module used here, so the occlusion is traced in Python with a BVH tree.
"""
import math
import os
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

# per faction weathering: (dust, streaks, blotches, rust)
STYLE = {
    "alliance": (0.7, 0.5, 0.5, 0.0),
    "federation": (1.0, 0.9, 0.9, 0.15),
    "rebels": (1.1, 1.0, 1.1, 0.75),
    "props": (0.8, 0.3, 0.6, 0.0),
    "common": (0.5, 0.3, 0.3, 0.0),
}
DUST = np.array([0.80, 0.70, 0.56])      # multiplier tint near the ground
RUST = np.array([0.95, 0.58, 0.38])
SKIP = ("glass", "light", "lamp", "lens", "glow", "fire", "flame", "screen", "tread")
RAYS = 14


def _skip(mat):
    if mat is None:
        return True
    n = mat.name.lower()
    if any(s in n for s in SKIP):
        return True
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.use_nodes else None
    return bool(bsdf and bsdf.inputs["Emission Strength"].default_value > 0.0)


# --------------------------------------------------------------------------- unwrap

def _unwrap(meshes):
    for o in meshes:
        while o.data.uv_layers:
            o.data.uv_layers.remove(o.data.uv_layers[0])
        o.data.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.004, area_weight=0.0,
                             correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")


# --------------------------------------------------------------------------- raster

def _triangles(o):
    me = o.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    loops = np.empty(n * 3, np.int32)
    me.loop_triangles.foreach_get("loops", loops)
    verts = np.empty(n * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", verts)
    mats = np.empty(n, np.int32)
    me.loop_triangles.foreach_get("material_index", mats)
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    m = np.array(o.matrix_world)
    wco = co @ m[:3, :3].T + m[:3, 3]
    return wco[verts.reshape(-1, 3)], uv[loops.reshape(-1, 3)], mats


def _raster(tri_pos, tri_uv, size):
    """Pixels covered by each triangle: returns (pixel index, world position, face normal, triangle index)."""
    pix, pos, nrm, tid = [], [], [], []
    for i in range(len(tri_pos)):
        p = tri_pos[i]
        n = np.cross(p[1] - p[0], p[2] - p[0])
        ln = np.linalg.norm(n)
        if ln < 1e-12:
            continue
        n /= ln
        t = tri_uv[i] * size - 0.5          # pixel centres at integer coordinates
        x0, y0 = np.floor(t.min(0)).astype(int) - 1
        x1, y1 = np.ceil(t.max(0)).astype(int) + 1
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        xs, ys = xs.ravel(), ys.ravel()
        d = (t[1, 0] - t[0, 0]) * (t[2, 1] - t[0, 1]) - (t[2, 0] - t[0, 0]) * (t[1, 1] - t[0, 1])
        if abs(d) < 1e-9:
            continue
        w1 = ((xs - t[0, 0]) * (t[2, 1] - t[0, 1]) - (t[2, 0] - t[0, 0]) * (ys - t[0, 1])) / d
        w2 = ((t[1, 0] - t[0, 0]) * (ys - t[0, 1]) - (xs - t[0, 0]) * (t[1, 1] - t[0, 1])) / d
        w0 = 1 - w1 - w2
        # a little outside the triangle too (half a pixel), so edges have no gaps
        e = 0.7 / max(np.abs(t[1] - t[0]).max(), np.abs(t[2] - t[0]).max(), 1.0)
        inside = (w0 >= -e) & (w1 >= -e) & (w2 >= -e)
        if not inside.any():
            continue
        w = np.clip(np.stack([w0[inside], w1[inside], w2[inside]], 1), 0, 1)
        w /= w.sum(1, keepdims=True)
        pix.append(ys[inside] * size + xs[inside])
        pos.append(w @ p)
        nrm.append(np.repeat(n[None], inside.sum(), 0))
        tid.append(np.full(inside.sum(), i))
    if not pix:
        return np.zeros(0, int), np.zeros((0, 3)), np.zeros((0, 3)), np.zeros(0, int)
    return np.concatenate(pix), np.concatenate(pos), np.concatenate(nrm), np.concatenate(tid)


# --------------------------------------------------------------------------- shading

def _hemisphere(count):
    """Fixed cosine-weighted directions around +Z (deterministic, so builds are reproducible)."""
    out = []
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(count):
        r = math.sqrt((i + 0.5) / count)
        a = i * golden
        out.append((r * math.cos(a), r * math.sin(a), math.sqrt(max(0.0, 1 - r * r))))
    return np.array(out)


def _ao(bvh, pos, nrm, reach):
    dirs = _hemisphere(RAYS)
    helper = np.where(np.abs(nrm[:, 2:3]) < 0.9, [[0, 0, 1]], [[1, 0, 0]])
    tx = np.cross(helper, nrm)
    tx /= np.linalg.norm(tx, axis=1, keepdims=True)
    ty = np.cross(nrm, tx)
    origin = pos + nrm * (reach * 0.01)
    occ = np.zeros(len(pos))
    for d in dirs:
        world = tx * d[0] + ty * d[1] + nrm * d[2]
        # the ground plane at z = 0
        with np.errstate(divide="ignore", invalid="ignore"):
            tg = np.where(world[:, 2] < -1e-4, -origin[:, 2] / world[:, 2], np.inf)
        tg = np.where(tg < 0, np.inf, tg)
        for k in range(len(pos)):
            hit = bvh.ray_cast(Vector(origin[k]), Vector(world[k]), reach)
            t = hit[3] if hit[0] is not None else math.inf
            t = min(t, tg[k])
            if t < reach:
                occ[k] += 1.0 - t / reach
    return 1.0 - occ / RAYS


def _hash(ix, iy, iz):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791)
    h = (h ^ (h >> 13)) * 1274126177
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def _noise(p):
    """Smooth value noise in [0, 1] at points p (N, 3)."""
    f = np.floor(p)
    i = f.astype(np.int64)
    t = p - f
    t = t * t * (3 - 2 * t)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
                out = out + w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz)
    return out


def _fbm(p, octaves=3):
    total, amp, norm = 0.0, 1.0, 0.0
    for o in range(octaves):
        total = total + amp * _noise(p * (2.0 ** o) + o * 17.3)
        norm += amp
        amp *= 0.5
    return total / norm


def _smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _weather(pos, nrm, ao, style, height):
    dust, streaks, blotch, rust = style
    col = np.repeat(ao[:, None], 3, 1)
    # dust settles low down and on top faces
    low = (1.0 - _smooth(0.0, min(1.2, height * 0.45), pos[:, 2])) ** 1.5
    top = np.clip(nrm[:, 2], 0, 1) * 0.35 * _fbm(pos * 1.3)
    f = np.clip((low * 0.75 + top) * dust, 0, 1)[:, None]
    col *= 1.0 + f * (DUST - 1.0)
    # rain streaks: dark vertical runs down the sides
    side = 1.0 - np.abs(nrm[:, 2])
    s = _noise(np.stack([pos[:, 0] * 7 + pos[:, 1] * 7, pos[:, 2] * 0.6, nrm[:, 0] * 3 + nrm[:, 1] * 5], 1))
    col *= (1.0 - 0.16 * streaks * side * _smooth(0.55, 0.85, s))[:, None]
    # grime blotches
    col *= (1.0 - 0.14 * blotch * _smooth(0.45, 0.8, _fbm(pos * 0.9 + 3.1)))[:, None]
    # rust patches and runs
    if rust > 0:
        r = _smooth(0.55, 0.75, _fbm(pos * 1.7 + 11.0)) * rust
        r = np.maximum(r, side * _smooth(0.7, 0.9, s) * rust * 0.6)
        col *= 1.0 + r[:, None] * (RUST - 1.0)
    return np.clip(col, 0.0, 1.0)


def _dilate(img, filled, size, steps=4):
    img = img.reshape(size, size, 3)
    filled = filled.reshape(size, size)
    for _ in range(steps):
        acc = np.zeros_like(img)
        cnt = np.zeros((size, size))
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            f = np.roll(filled, (dy, dx), (0, 1))
            acc += np.roll(img, (dy, dx), (0, 1)) * f[..., None]
            cnt += f
        grow = (~filled) & (cnt > 0)
        img[grow] = acc[grow] / cnt[grow][:, None]
        filled = filled | grow
    img[~filled] = img[filled].mean(0) if filled.any() else 1.0
    return img.reshape(-1, 3)


# --------------------------------------------------------------------------- material hookup

def _hook(mat, image):
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    if bsdf is None or bsdf.inputs["Base Color"].is_linked:
        return
    color = tuple(bsdf.inputs["Base Color"].default_value)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = image
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs[7].default_value = color          # B (colour)
    nt.links.new(tex.outputs["Color"], mix.inputs[6])   # A (colour)
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])


# --------------------------------------------------------------------------- entry point

IMPORT_FILE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=1
compress/lossy_quality=0.45
mipmaps/generate=true
detect_3d/compress_to=0
"""


def bake(name, faction, out_dir):
    """Bake the texture of the model in the scene, save it as <out_dir>/<name>_bake.jpg (with the Godot import
    settings: lossy WebP with mipmaps, so it stays small in the web build) and hook it into the materials."""
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and len(o.data.polygons) > 0]
    if not meshes:
        return None
    bpy.context.view_layer.update()
    lo = np.array([math.inf] * 3)
    hi = -lo
    for o in meshes:
        for c in o.bound_box:
            w = np.array(o.matrix_world @ Vector(c))
            lo, hi = np.minimum(lo, w), np.maximum(hi, w)
    extent = hi - lo
    span = float(max(extent[0], extent[1]))
    rigged = any(o.type == "ARMATURE" for o in bpy.data.objects)
    import kit
    building = bool(kit.CONTEXT and kit.CONTEXT["kind"] == "building") or faction == "props" and span > 6
    size = 64 if rigged else (256 if building and span > 5.0 else 128)
    if kit.CONTEXT and kit.CONTEXT.get("tex"):
        size = int(kit.CONTEXT["tex"])
    reach = float(np.clip(span * 0.18, 0.25, 2.5))
    style = STYLE.get(faction, STYLE["common"])

    _unwrap(meshes)
    verts, polys = [], []
    tris = []
    for o in meshes:
        tp, tu, tm = _triangles(o)
        base = len(verts)
        verts.extend(Vector(v) for t in tp for v in t)
        polys.extend((base + 3 * i, base + 3 * i + 1, base + 3 * i + 2) for i in range(len(tp)))
        skip = np.array([_skip(o.material_slots[m].material if m < len(o.material_slots) else None) for m in tm], bool)
        tris.append((tp, tu, skip))
    bvh = BVHTree.FromPolygons(verts, polys, epsilon=0.0)

    img = np.ones((size * size, 3))
    filled = np.zeros(size * size, bool)
    for tp, tu, skip in tris:
        pix, pos, nrm, tid = _raster(tp, tu, size)
        keep = ~skip[tid]
        pix, pos, nrm = pix[keep], pos[keep], nrm[keep]
        if len(pix) == 0:
            continue
        # one sample per pixel is enough: drop pixels already done
        first = ~filled[pix]
        _, uniq = np.unique(pix, return_index=True)
        sel = np.zeros(len(pix), bool)
        sel[uniq] = True
        sel &= first
        pix, pos, nrm = pix[sel], pos[sel], nrm[sel]
        ao = _ao(bvh, pos, nrm, reach)
        ao = 0.22 + 0.78 * np.clip(1.0 - (1.0 - ao) * 1.8, 0, 1) ** 1.2
        img[pix] = _weather(pos, nrm, ao, style, float(extent[2]))
        filled[pix] = True
    img = _dilate(img, filled, size)

    image = bpy.data.images.new(name + "_bake", size, size, alpha=False)
    image.colorspace_settings.name = "sRGB"
    # texture rows run bottom-up in Blender; colours are written in sRGB so the multiplier is exact
    srgb = np.where(img <= 0.0031308, img * 12.92, 1.055 * np.power(img, 1 / 2.4) - 0.055)
    rgba = np.concatenate([srgb, np.ones((len(srgb), 1))], 1).astype(np.float32)
    image.pixels.foreach_set(rgba.ravel())
    path = os.path.join(out_dir, name + "_bake.jpg")
    image.filepath_raw = path
    image.file_format = "JPEG"
    image.save(filepath=path, quality=88)
    if not os.path.exists(path + ".import"):
        with open(path + ".import", "w") as f:
            f.write(IMPORT_FILE)
    done = set()
    for o in meshes:
        for slot in o.material_slots:
            m = slot.material
            if m and m not in done and not _skip(m):
                _hook(m, image)
                done.add(m)
    return image
