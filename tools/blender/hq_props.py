"""Detailed map props (Module 33 rendering pass): layered pines, clustered broadleaf trees, a desert palm,
noise-sculpted rocks with dust on their tops, a bombed concrete-and-brick ruin and an oil well.

Trees and rocks are drawn many times (MultiMesh scatter, up to ~180 a map), so they stay light: a pine is
about 1k triangles, a rock under 1k. Same names as before: scatter uses the "Body" mesh, the oil field keeps
its moving "PumpArm" (rocks around X at its origin).
"""
import math
import random
import bmesh
import bpy
from mathutils import Vector, noise
from common import material, box, cylinder, cone, sphere, parent
from kit import finalize, pivot
from hq_kit import plate, tube, turn, side_prism, _link, HALF_PI


def _flat(o):
    for p in o.data.polygons:
        p.use_smooth = False
    return o


def _smooth(o):
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def _ground(objs):
    """Move objects so the lowest vertex of them all touches z = 0."""
    bpy.context.view_layer.update()
    low = min(min((o.matrix_world @ v.co).z for v in o.data.vertices) for o in objs)
    for o in objs:
        o.data.transform(__import__("mathutils").Matrix.Translation((0, 0, -low)))


def _bark():
    return material("PropBark", (0.075, 0.05, 0.032), roughness=0.95)


# =========================================================================== trees

def _whorl(name, z, r, drop, n, mat, under, seed, twist=0.0):
    """One tier of pine branches: a jagged star-shaped skirt that droops at the tips, with an underside."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    top = bm.verts.new((0, 0, z + r * 0.35))
    ring, low = [], []
    for i in range(n * 2):
        a = twist + math.pi * i / n + rnd.uniform(-0.08, 0.08)
        rr = r * (rnd.uniform(0.9, 1.08) if i % 2 == 0 else rnd.uniform(0.5, 0.62))
        dz = -drop * (1.0 if i % 2 == 0 else 0.55) + rnd.uniform(-0.08, 0.08)
        ring.append(bm.verts.new((math.cos(a) * rr, math.sin(a) * rr, z + dz)))
        low.append(bm.verts.new((math.cos(a) * rr * 0.55, math.sin(a) * rr * 0.55, z - drop * 0.35 - 0.12)))
    m = len(ring)
    for i in range(m):
        j = (i + 1) % m
        bm.faces.new((top, ring[i], ring[j]))
        f = bm.faces.new((ring[j], ring[i], low[i], low[j]))
        f.material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _link(name, bm, mat)
    o.data.materials.append(under)
    return _flat(o)


def tree_pine():
    """Conifer: tapered trunk with root flare, eight jagged branch tiers in two needle shades."""
    bark = _bark()
    leaf = material("PineNeedles", (0.03, 0.075, 0.035), roughness=0.85)
    leaf2 = material("PineNeedlesLight", (0.05, 0.1, 0.04), roughness=0.85)
    under = material("PineShade", (0.012, 0.03, 0.015), roughness=0.95)
    cone("Trunk", (0, 0, 2.6), 0.26, 0.06, 5.2, bark, vertices=8)
    cone("RootFlare", (0, 0, 0.25), 0.42, 0.22, 0.5, bark, vertices=8)
    tiers = 8
    for i in range(tiers):
        t = i / (tiers - 1)
        z = 1.5 + t * 4.3
        r = 2.1 * (1.0 - t) ** 0.9 + 0.35
        _whorl(f"Tier{i}", z, r, 0.55 + 0.35 * (1 - t), 7 if i < 5 else 5, leaf if i % 2 else leaf2, under, 40 + i,
               twist=i * 0.7)
    cone("Tip", (0, 0, 6.15), 0.3, 0.0, 0.9, leaf, vertices=6)
    finalize()


def _crown(name, c, r, mat, seed, flat_bottom=0.55):
    """Leaf cluster: an icosphere displaced by noise, flattened underneath, flat-shaded facets."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    off = Vector((seed * 3.1, seed * 1.7, seed * 0.9))
    for v in bm.verts:
        d = v.co.normalized()
        n = noise.noise(d * 1.8 + off)
        v.co = d * r * (1.0 + 0.28 * n)
        if v.co.z < -r * flat_bottom:
            v.co.z = -r * flat_bottom + (v.co.z + r * flat_bottom) * 0.3
        v.co += Vector(c)
    o = _link(name, bm, mat)
    return _flat(o)


def tree_broad():
    """Broadleaf: forked trunk with branches and a lumpy crown of noisy leaf clusters in three greens."""
    bark = _bark()
    greens = [material("LeafDark", (0.035, 0.08, 0.02), roughness=0.85),
              material("LeafMid", (0.055, 0.11, 0.025), roughness=0.85),
              material("LeafSun", (0.09, 0.14, 0.03), roughness=0.85)]
    tube("Trunk", (0, 0, 0), (0.1, 0.05, 2.4), 0.3, bark, vertices=8)
    cone("RootFlare", (0, 0, 0.2), 0.5, 0.28, 0.4, bark, vertices=8)
    rnd = random.Random(7)
    tips = []
    for k in range(4):
        a = k * math.pi / 2 + rnd.uniform(-0.4, 0.4)
        tip = Vector((math.cos(a) * 1.4, math.sin(a) * 1.4, 3.6 + rnd.uniform(-0.2, 0.4)))
        tube(f"Branch{k}", (0.1, 0.05, 2.2), tip, 0.13, bark, vertices=6)
        tips.append(tip)
    tube("Leader", (0.1, 0.05, 2.3), (0.0, 0.0, 4.3), 0.15, bark, vertices=6)
    tips.append(Vector((0, 0, 4.4)))
    for k, tp in enumerate(tips):
        _crown(f"Crown{k}", tp + Vector((0, 0, 0.35)), 1.25 + rnd.uniform(0, 0.3), greens[k % 3], k + 3)
    for k in range(3):
        a = k * 2.1 + 0.5
        _crown(f"CrownTop{k}", (math.cos(a) * 0.7, math.sin(a) * 0.7, 4.9 + k * 0.15), 0.95, greens[(k + 2) % 3], k + 11)
    finalize()


def tree_palm():
    """Date palm: curved ringed trunk, a skirt of dead fronds, a crown of arching fronds with leaflets."""
    bark = material("PalmBark", (0.12, 0.085, 0.05), roughness=0.95)
    frond = material("PalmFrond", (0.06, 0.1, 0.03), roughness=0.8)
    dead = material("PalmDead", (0.2, 0.14, 0.07), roughness=0.95)
    H = 6.2
    pts = [Vector((0.35 * (t / 6) ** 2, 0.15 * (t / 6) ** 2, H * t / 6)) for t in range(7)]
    for k in range(6):
        tube(f"Trunk{k}", pts[k], pts[k + 1], 0.24 - k * 0.012, bark, vertices=8)
        for j in range(3):
            p = pts[k].lerp(pts[k + 1], (j + 0.5) / 3)
            cylinder(f"Ring{k}{j}", tuple(p), 0.26 - k * 0.012, 0.07, bark, vertices=8)
    top = pts[-1]
    cone("RootFlare", (0, 0, 0.2), 0.45, 0.25, 0.4, bark, vertices=8)
    rnd = random.Random(9)
    for k in range(16):
        a = k * 2 * math.pi / 16 + rnd.uniform(-0.1, 0.1)
        up = k % 2 == 0
        _frond(f"Frond{k}", top + Vector((0, 0, 0.1 if up else -0.05)), a, 3.0 if up else 2.6,
               (0.75 if up else 0.2) + rnd.uniform(-0.15, 0.15), frond, segs=8)
    for k in range(6):
        a = k * 2 * math.pi / 6 + 0.2
        _frond(f"Dead{k}", top - Vector((0, 0, 0.3)), a, 1.1, -1.6, dead, segs=4)
    sphere("Heart", tuple(top + Vector((0, 0, 0.1))), 0.35, bark, segments=8)
    for k in range(3):
        a = k * 2.0
        sphere(f"Dates{k}", tuple(top + Vector((math.cos(a) * 0.35, math.sin(a) * 0.35, -0.25))), 0.16,
               material("PalmDates", (0.3, 0.15, 0.03), roughness=0.7), segments=6, scale=(1, 1, 1.4))
    finalize()


def _frond(name, base, yaw, length, lift, mat, segs=6):
    """An arching palm frond: a central rib with saw-toothed leaflet blades either side, drooping toward the tip."""
    bm = bmesh.new()
    d = Vector((math.cos(yaw), math.sin(yaw), 0))
    side = Vector((-d.y, d.x, 0))
    spine = []
    for i in range(segs + 1):
        t = i / segs
        p = base + d * (length * t) + Vector((0, 0, length * (lift * t - 0.55 * t * t)))
        spine.append(p)
    for i in range(segs):
        t = (i + 0.5) / segs
        w = 0.7 * math.sin(math.pi * min(1.0, t * 1.1)) + 0.08
        a, b = spine[i], spine[i + 1]
        for s in (-1, 1):
            tip = (a + b) / 2 + side * s * w + Vector((0, 0, -0.18 * w)) + d * 0.12
            va, vb, vt = bm.verts.new(a), bm.verts.new(b), bm.verts.new(tip)
            bm.faces.new((va, vb, vt))
    o = _link(name, bm, mat)
    # two-sided look without backface tricks: duplicate the blades with flipped normals
    bm2 = bmesh.new()
    bm2.from_mesh(o.data)
    bmesh.ops.reverse_faces(bm2, faces=bm2.faces)
    bm2.to_mesh(o.data)
    bm2.free()
    bm3 = bmesh.new()
    bm3.from_mesh(o.data)
    geom = bm3.faces[:] + bm3.verts[:] + bm3.edges[:]
    dup = bmesh.ops.duplicate(bm3, geom=geom)
    bmesh.ops.reverse_faces(bm3, faces=[g for g in dup["geom"] if isinstance(g, bmesh.types.BMFace)])
    bm3.to_mesh(o.data)
    bm3.free()
    return _flat(o)


# =========================================================================== rocks

def _boulder(name, c, size, seed, stone, dust, squash=0.62, subdiv=2, stone2=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    off = Vector((seed * 2.3, seed * 0.7, seed * 1.9))
    rnd = random.Random(seed)
    sx, sy = rnd.uniform(0.85, 1.25), rnd.uniform(0.75, 1.05)
    for v in bm.verts:
        d = v.co.normalized()
        n = noise.noise(d * 1.4 + off) * 0.32 + noise.noise(d * 3.5 + off) * 0.1 + noise.noise(d * 8.0 + off) * 0.035
        # horizontal strata: small steps in the radius by height
        n += 0.04 * math.floor(d.z * 4.0 + noise.noise(d * 2.0 + off)) / 4.0
        p = d * (1.0 + n)
        # flat-cut facets: snap toward a few planes so it reads as broken stone, not a blob
        p.z = max(p.z, -0.35)
        v.co = Vector((p.x * sx * size, p.y * sy * size, p.z * size * squash)) + Vector(c)
    bm.normal_update()
    for f in bm.faces:
        c0 = f.calc_center_median()
        streak = noise.noise(c0 * 0.9 + off) > 0.25
        f.material_index = 1 if f.normal.z > 0.88 else (2 if streak and stone2 else 0)
    o = _link(name, bm, stone)
    o.data.materials.append(dust)
    if stone2:
        o.data.materials.append(stone2)
    return _flat(o)


def _rock(seed, size):
    stone = material("Stone", (0.06, 0.054, 0.047), roughness=0.9)
    stone2 = material("StoneWarm", (0.1, 0.07, 0.045), roughness=0.92)
    dust = material("StoneDust", (0.17, 0.14, 0.1), roughness=1.0)
    rnd = random.Random(seed)
    parts = [_boulder("Rock0", (0, 0, 0), size * 0.75, seed, stone, dust, subdiv=3, stone2=stone2)]
    for i in range(2):
        a = rnd.uniform(0, 2 * math.pi)
        r = size * rnd.uniform(0.3, 0.45)
        parts.append(_boulder(f"Rock{i + 1}", (math.cos(a) * size * 0.75, math.sin(a) * size * 0.65, 0), r, seed + 10 + i,
                              stone, dust, stone2=stone2))
    for i in range(5):
        a = rnd.uniform(0, 2 * math.pi)
        r = size * rnd.uniform(0.07, 0.13)
        parts.append(_boulder(f"Pebble{i}", (math.cos(a) * size * 1.05, math.sin(a) * size * 0.95, 0), r, seed + 20 + i,
                              stone, dust, squash=0.5))
    for k, o in enumerate(parts):
        _ground([o])
        # sink each piece a little so it sits in the ground rather than on it
        o.data.transform(__import__("mathutils").Matrix.Translation((0, 0, -0.06 * size if k == 0 else -0.01 * size)))
    _ground(parts)
    finalize()


def rock_a():
    _rock(3, 1.6)


def rock_b():
    _rock(8, 2.6)


# =========================================================================== ruin

def _wall(name, x0, x1, y, h_profile, t, mat):
    """A wall along X from x0 to x1 at y with a broken top: h_profile is a list of heights along it."""
    n = len(h_profile) - 1
    prof = [(x0, 0.0), (x1, 0.0)]
    for i in range(n, -1, -1):
        prof.append((x0 + (x1 - x0) * i / n, h_profile[i]))
    # the profile is drawn in (y, z) and extruded along X; a quarter turn puts it along X at y
    o = side_prism(name, [(-px, pz) for px, pz in prof], y - t / 2, y + t / 2, mat, 0.0)
    turn(o, (0, 0, HALF_PI), (0, 0, 0))
    return o


def ruined_building():
    """~10 x 8 m bombed two-storey shell: concrete frame, brick infill with window holes, a collapsed floor slab
    with rebar, scorched interior and rubble piles."""
    conc = material("RuinConcrete", (0.17, 0.16, 0.145), roughness=0.95)
    conc_dark = material("RuinConcreteDark", (0.13, 0.12, 0.1), roughness=1.0)
    brick = material("RuinBrick", (0.16, 0.07, 0.04), roughness=0.95)
    plaster = material("RuinPlaster", (0.3, 0.27, 0.22), roughness=0.95)
    soot = material("RuinSoot", (0.025, 0.022, 0.02), roughness=1.0)
    rebar = material("RuinRebar", (0.18, 0.08, 0.04), metallic=0.4, roughness=0.8)
    hole = material("RuinHole", (0.01, 0.01, 0.01), roughness=1.0)
    plate("Floor", (0, 0, 0.12), (10.0, 8.0, 0.24), conc, 0.04)
    box("Scorch", (0.5, 0.5, 0.245), (6.0, 4.5, 0.01), soot)
    # concrete frame: columns and a broken first-floor beam line
    cols = [(-4.8, 3.8, 6.2), (-1.6, 3.8, 5.6), (1.6, 3.8, 6.4), (4.8, 3.8, 3.4), (-4.8, 0.4, 5.0), (-4.8, -3.8, 3.0),
            (4.8, -3.8, 1.6), (-1.6, -3.8, 2.4)]
    for k, (x, y, h) in enumerate(cols):
        plate(f"Column{k}", (x, y, h / 2), (0.4, 0.4, h), conc, 0.02)
    for k, (x0, x1, y) in enumerate(((-4.8, 1.6, 3.8), (-4.8, -1.6, -3.8))):
        plate(f"Beam{k}", ((x0 + x1) / 2, y, 3.1), (x1 - x0, 0.42, 0.45), conc, 0.02)
    plate("BeamSide", (-4.8, 0.0, 3.1), (0.42, 7.6, 0.45), conc, 0.02)
    # back wall: brick with plaster, two storeys of window holes, broken top
    _wall("BackWall", -4.6, 4.6, 3.8, [5.8, 5.6, 4.9, 5.4, 3.9, 4.2, 2.6, 3.0, 1.5], 0.3, brick)
    box("BackPlaster", (-1.5, 3.62, 1.5), (5.8, 0.04, 2.6), plaster)
    for k, x in enumerate((-3.4, -0.2, 3.0)):
        box(f"WinLow{k}", (x, 3.6, 1.6), (1.1, 0.08, 1.3), hole)
        if k < 2:
            box(f"WinHigh{k}", (x, 3.6, 4.3), (1.1, 0.08, 1.2), hole)
    # left wall, mostly standing
    lw = _wall("LeftWallX", -3.6, 3.6, 0.0, [2.6, 3.6, 4.6, 4.9, 4.2, 2.0, 1.1], 0.3, brick)
    turn(lw, (0, 0, HALF_PI), (0, 0, 0))
    lw.data.transform(__import__("mathutils").Matrix.Translation((-4.8, 0, 0)))
    box("LeftPlaster", (-4.62, 1.0, 1.4), (0.04, 4.5, 2.4), plaster)
    box("LeftWin", (-4.6, 1.5, 1.6), (0.08, 1.1, 1.3), hole)
    # front: a stub of wall and a fallen section lying in the street
    _wall("FrontWall", -4.6, -0.6, -3.8, [2.4, 2.8, 1.6, 2.0, 0.7], 0.3, brick)
    fallen = plate("FallenWall", (2.3, -2.6, 0.45), (3.2, 2.0, 0.3), brick, 0.03)
    turn(fallen, (0.25, 0.1, 0.15))
    # collapsed first-floor slab: one end still on the beam, the other on the ground, with rebar
    slab = plate("Slab", (-1.6, 0.6, 1.9), (5.6, 4.8, 0.22), conc, 0.02)
    turn(slab, (0, 0.55, 0.05))
    for k in range(7):
        y = -1.4 + k * 0.6
        tube(f"Rebar{k}", (1.0, y, 0.55), (1.55 + (k % 3) * 0.2, y + 0.1, 0.3 + (k % 2) * 0.5), 0.02, rebar, vertices=4)
    for k in range(5):
        x = -4.2 + k * 0.7
        tube(f"RebarTop{k}", (x, 3.8, 5.0 + (k % 2) * 0.4), (x + 0.1, 3.7, 5.9 + (k % 3) * 0.3), 0.02, rebar, vertices=4)
    # rubble: piles of broken blocks and bricks against the walls and in the street
    rnd = random.Random(11)
    chunks = []
    piles = [((-3.6, 2.6), 1.8, 30), ((2.6, -2.8), 1.6, 24), ((3.8, 2.4), 1.4, 18), ((-2.8, -3.4), 1.1, 12),
             ((1.2, 0.8), 1.0, 10)]
    n = 0
    for (cx, cy), spread, count in piles:
        for i in range(count):
            r = rnd.uniform(0.18, 0.55)
            a = rnd.uniform(0, 2 * math.pi)
            d = rnd.uniform(0, spread) ** 0.8
            z = 0.24 + max(0.0, (spread - d)) * 0.45 * rnd.uniform(0.4, 1.0)
            # stay on the 10 x 8 m slab: the game makes a box collider from the model's bounds
            px = min(max(cx + math.cos(a) * d, -4.4), 4.4)
            py = min(max(cy + math.sin(a) * d, -3.5), 3.5)
            c = box(f"Rubble{n}", (px, py, z), (r * 1.5, r, r * 0.7),
                    [conc, brick, conc_dark, plaster][n % 4])
            turn(c, (rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), rnd.uniform(0, 3.1)))
            chunks.append(_flat(c))
            n += 1
    for k in range(4):
        tube(f"Pipe{k}", (rnd.uniform(-3, 3), rnd.uniform(-3, 3), 0.3), (rnd.uniform(-3, 3), rnd.uniform(-3, 3), 0.35),
             0.05, rebar, vertices=6)
    # tilted pieces must not dip below the ground (the game's bounds put the model's lowest point at y = 0)
    bpy.context.view_layer.update()
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            low = min((o.matrix_world @ v.co).z for v in o.data.vertices)
            if low < 0.0:
                o.data.transform(__import__("mathutils").Matrix.Translation((0, 0, -low)))
    finalize()


# =========================================================================== oil field

def oil_field():
    """~8 m oil seep: glossy black pools in stained earth, a pump jack (moving 'PumpArm'), a wellhead with valves,
    pipes, drums and a fuel tank on a stand."""
    oil = material("Oil", (0.005, 0.005, 0.006), metallic=0.3, roughness=0.05)
    dirt = material("OilDirt", (0.035, 0.028, 0.02), roughness=1.0)
    paint = material("PumpPaint", (0.32, 0.24, 0.04), metallic=0.3, roughness=0.55)
    dark = material("PumpDark", (0.04, 0.04, 0.04), metallic=0.5, roughness=0.6)
    steel = material("PumpSteel", (0.2, 0.2, 0.19), metallic=0.8, roughness=0.45)
    red = material("ValveRed", (0.45, 0.04, 0.03), roughness=0.5)
    barrel = material("Barrel", (0.25, 0.05, 0.02), metallic=0.3, roughness=0.55)
    barrel2 = material("BarrelBlue", (0.04, 0.09, 0.16), metallic=0.3, roughness=0.55)
    conc = material("PadConcrete", (0.24, 0.23, 0.21), roughness=0.95)
    stain = cylinder("Stain", (0, 0, 0.02), 4.0, 0.04, dirt, vertices=24)
    rnd = random.Random(1)
    for v in stain.data.vertices:
        if abs(v.co.z - 0.02) < 0.05:
            v.co.x *= 1 + rnd.uniform(-0.12, 0.12)
            v.co.y *= 1 + rnd.uniform(-0.12, 0.12)
    pool = cylinder("Pool", (-0.6, 0.4, 0.05), 2.4, 0.06, oil, vertices=24)
    for v in pool.data.vertices:
        v.co.x += rnd.uniform(-0.25, 0.25)
        v.co.y += rnd.uniform(-0.25, 0.25)
    for i in range(6):
        a = i * 1.1 + 0.4
        cylinder(f"Puddle{i}", (math.cos(a) * 3.0, math.sin(a) * 2.8, 0.045), 0.35 + (i % 3) * 0.2, 0.05, oil, vertices=10)
    # pump jack on a concrete pad (front right); the arm turns around X at its origin
    plate("Pad", (1.8, -1.5, 0.12), (1.6, 3.6, 0.24), conc, 0.03)
    for s in (-1, 1):
        tube(f"SamsonF{s}", (1.8 + s * 0.45, -2.0, 0.24), (1.8 + s * 0.08, -1.4, 2.15), 0.07, paint, vertices=6)
        tube(f"SamsonB{s}", (1.8 + s * 0.45, -0.8, 0.24), (1.8 + s * 0.08, -1.4, 2.15), 0.07, paint, vertices=6)
    plate("GearBox", (1.8, 0.0, 0.65), (0.7, 0.7, 0.8), dark, 0.03)
    for s in (-1, 1):
        cylinder(f"Crank{s}", (1.8 + s * 0.42, 0.0, 0.75), 0.34, 0.08, paint, vertices=14, rotation=(0, HALF_PI, 0))
    plate("Motor", (1.8, 0.55, 0.45), (0.5, 0.45, 0.45), steel, 0.02)
    arm = cylinder("PumpArm", (1.8, -1.4, 2.25), 0.1, 0.4, dark, vertices=10, rotation=(0, HALF_PI, 0))
    parts = [plate("PumpBeam", (1.8, -1.45, 2.4), (0.24, 3.4, 0.3), paint, 0.01),
             plate("PumpHead", (1.8, -3.15, 2.1), (0.34, 0.4, 0.95), paint, 0.02),
             tube("Bridle", (1.8, -3.35, 1.7), (1.8, -3.15, 0.95), 0.012, steel, vertices=4),
             tube("Pitman", (1.95, -0.05, 2.35), (2.22, 0.0, 0.9), 0.04, dark, vertices=5)]
    for p in parts:
        parent(p, arm)
    pivot(arm, (1.8, -1.4, 2.25))
    tube("WellHead", (1.8, -3.15, 0.0), (1.8, -3.15, 0.95), 0.12, steel, vertices=8)
    cylinder("WellFlange", (1.8, -3.15, 0.55), 0.2, 0.08, dark, vertices=10)
    cylinder("WellValve", (1.8, -3.45, 0.55), 0.14, 0.05, red, vertices=10, rotation=(HALF_PI, 0, 0))
    # flow line to a tank on a stand (back left)
    tube("FlowLine", (1.8, -3.15, 0.3), (-2.6, -3.15, 0.3), 0.06, steel, vertices=6)
    tube("FlowLine2", (-2.6, -3.15, 0.3), (-2.6, 2.4, 0.3), 0.06, steel, vertices=6)
    for s in (-1, 1):
        for t in (-1, 1):
            tube(f"StandLeg{s}{t}", (-2.6 + s * 0.6, 2.8 + t * 0.5, 0.0), (-2.6 + s * 0.55, 2.8 + t * 0.45, 1.0), 0.05, dark,
                 vertices=6)
    tank = cylinder("Tank", (-2.6, 2.8, 1.55), 0.7, 2.0, steel, vertices=14, rotation=(0, HALF_PI, 0))
    cylinder("TankBand", (-2.6, 2.8, 1.55), 0.72, 0.25, red, vertices=14, rotation=(0, HALF_PI, 0))
    for i, (x, y) in enumerate(((-3.0, -2.0), (-2.4, -2.5), (-3.3, -2.7), (3.3, 1.6))):
        b = cylinder(f"Barrel{i}", (x, y, 0.45), 0.3, 0.9, barrel if i % 2 == 0 else barrel2, vertices=12)
        for k, dz in enumerate((-0.27, 0.27)):
            cylinder(f"Hoop{i}{k}", (x, y, 0.45 + dz), 0.31, 0.04, b.data.materials[0], vertices=12)
    lying = cylinder("BarrelDown", (2.9, 2.6, 0.3), 0.3, 0.9, barrel, vertices=12, rotation=(HALF_PI, 0, 0.6))
    finalize(keep=("PumpArm",))
