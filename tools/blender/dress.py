"""Faction-styled shape detail added to every model automatically (Module 22), called by kit.finalize().

Details are placed by casting rays at the finished model, so they sit on its real surfaces whatever its
shape: headlights and tail lights, antennas, faction emblems, stowage, exhausts on vehicles; roof units,
wall lamps, a ladder and ground clutter on buildings. Each faction has its own style:
  alliance   - few, neat additions: sensor domes, slim antennas, a white star emblem, bollards
  federation - heavy and practical: toolboxes, twin exhaust stacks, a red star, crates and sandbags
  rebels     - improvised: spare tyres, jerrycans, welded scrap plates, a claw emblem, barrels and tyre stacks
Details land on static geometry or on the Turret (then they turn with it), never on other moving parts.
Placement is deterministic, so rebuilding a model gives the same result.
"""
import math
import bmesh
import bpy
from mathutils import Vector, Matrix
from common import box, cylinder, cone, sphere, parent, material

# moving parts that must not receive details (they would be joined into them and move)
NO_DRESS = ("Wheel", "Rotor", "TailRotor", "Radar", "PumpArm", "Door", "Flag", "Fan", "Scan", "Piston", "Rocker",
            "Sway", "Crane")


def _mats(faction):
    m = {
        "lamp": material("Headlight", (0.8, 0.78, 0.7), emission=(1.0, 0.9, 0.7), emission_strength=0.5),
        "tail": material("TailLight", (0.5, 0.03, 0.02), emission=(0.9, 0.05, 0.02), emission_strength=0.6),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "steel": material("DressSteel", (0.28, 0.28, 0.29), metallic=0.8, roughness=0.5),
        "white": material("Emblem", (0.75, 0.75, 0.72), roughness=0.6),
        "red": material("EmblemRed", (0.55, 0.03, 0.02), roughness=0.6),
        "yellow": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
        "crate": material("Crate", (0.16, 0.1, 0.05), roughness=0.9),
        "can": material("Jerrycan", (0.06, 0.08, 0.03), metallic=0.3, roughness=0.6),
        "rust": material("RbRust", (0.17, 0.06, 0.02), metallic=0.3, roughness=0.8),
        "bag": material("Sandbag", (0.25, 0.21, 0.14), roughness=1.0),
        "barrel": material("Barrel", (0.12, 0.05, 0.03), metallic=0.4, roughness=0.6),
        "unit_lamp": material("WallLamp", (1.0, 0.8, 0.5), emission=(1.0, 0.75, 0.4), emission_strength=1.5),
    }
    return m


# --------------------------------------------------------------------------- ray casting

def _bounds():
    lo = Vector((math.inf,) * 3)
    hi = -lo
    for o in bpy.data.objects:
        if o.type == "MESH":
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c)
                lo = Vector(map(min, lo, w))
                hi = Vector(map(max, hi, w))
    return lo, hi


def _cast(origin, direction, dist=100.0):
    """First hit: (location, normal, object) or None if nothing or a moving part (other than Turret) is hit."""
    dg = bpy.context.evaluated_depsgraph_get()
    hit, loc, nrm, _, obj, _ = bpy.context.scene.ray_cast(dg, Vector(origin), Vector(direction).normalized(),
                                                          distance=dist)
    if not hit:
        return None
    root = obj
    while root.parent:
        root = root.parent
    if root.name.startswith(NO_DRESS) or obj.name.startswith(NO_DRESS):
        return None
    name = obj.name.lower()
    if "glass" in name or "window" in name or "tread" in name or "track" in name:
        return None
    return loc, nrm, (root if root.name.startswith("Turret") else None)


def _attach(objs, owner):
    if owner:
        for o in objs:
            parent(o, owner)


def _orient(obj, loc, nrm, up=Vector((0, 0, 1))):
    """Place a flat object (built facing +Z) on a surface at loc with normal nrm."""
    z = nrm.normalized()
    x = up.cross(z)
    if x.length < 1e-3:
        x = Vector((1, 0, 0))
    x.normalize()
    y = z.cross(x)
    obj.matrix_world = Matrix.Translation(loc + z * 0.012) @ Matrix((x, y, z)).transposed().to_4x4()


# --------------------------------------------------------------------------- shapes

def _flat(name, points, mat, thickness=0.02):
    """Thin plate from a 2D outline (in the XY plane, facing +Z)."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    verts = [bm.verts.new((x, y, 0)) for x, y in points]
    face = bm.faces.new(verts)
    res = bmesh.ops.extrude_face_region(bm, geom=[face])
    for v in res["geom"]:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z += thickness
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def _star(r, points=5, inner=0.42):
    out = []
    for i in range(points * 2):
        a = math.pi / 2 + i * math.pi / points
        rr = r if i % 2 == 0 else r * inner
        out.append((math.cos(a) * rr, math.sin(a) * rr))
    return out


def emblem(faction, loc, nrm, size, m):
    """The faction's emblem flat on a surface."""
    parts = []
    if faction == "alliance":
        ring = [(math.cos(a) * size, math.sin(a) * size) for a in [i * math.tau / 16 for i in range(16)]]
        parts.append(_flat("EmblemDisc", ring, m["white"], 0.01))
        parts.append(_flat("EmblemStar", _star(size * 0.82), m["steel"], 0.02))
    elif faction == "federation":
        parts.append(_flat("EmblemStar", _star(size), m["red"], 0.015))
    else:
        for k in (-1, 0, 1):
            x = k * size * 0.45
            parts.append(_flat("EmblemClaw", [(x - size * 0.12, -size), (x + size * 0.05, -size),
                                              (x + size * 0.3, size), (x + size * 0.1, size)], m["white"], 0.015))
    for p in parts:
        _orient(p, loc, nrm)
    return parts


# --------------------------------------------------------------------------- vehicles

def dress_vehicle(faction, aircraft=False):
    m = _mats(faction)
    lo, hi = _bounds()
    W, L, H = hi.x - lo.x, hi.y - lo.y, hi.z - lo.z
    s = min(W, L) / 2.4                     # detail scale: 1 for a typical tank
    cx = (lo.x + hi.x) / 2
    added = []

    def front_hit(x, rear=False):
        for f in (0.45, 0.55, 0.35, 0.65, 0.25):
            z = lo.z + H * f
            y0 = hi.y + 1 if rear else lo.y - 1
            h = _cast((x, y0, z), (0, -1 if rear else 1, 0))
            if h and (h[1].y > 0.6 if rear else h[1].y < -0.6) and h[0].z > 0.25:
                return h
        return None

    # lights
    for side in (-1, 1):
        h = front_hit(cx + side * W * 0.32)
        if h:
            lamp = cylinder("Headlamp", h[0] + Vector((0, -0.03, 0)), 0.07 * s, 0.08, m["lamp"], vertices=10,
                            rotation=(math.pi / 2, 0, 0))
            rim = cylinder("HeadlampRim", h[0] + Vector((0, -0.01, 0)), 0.12 * s, 0.06, m["steel"], vertices=10,
                           rotation=(math.pi / 2, 0, 0))
            _attach([lamp, rim], h[2])
            added += [lamp, rim]
        h = front_hit(cx + side * W * 0.36, rear=True)
        if h:
            tl = box("TailLamp", h[0] + Vector((0, 0.02, 0)), (0.14 * s, 0.05, 0.08 * s), m["tail"])
            _attach([tl], h[2])
            added.append(tl)

    # antenna on the rear top (on the turret if it is there)
    for (fx, fy) in ((0.3, 0.25), (0.25, 0.15), (0.2, 0.35)):
        h = _cast((cx + W * fx, (lo.y + hi.y) / 2 + L * fy, hi.z + 5), (0, 0, -1))
        if h and h[1].z > 0.8:
            length = {"alliance": 1.6, "federation": 1.2, "rebels": 1.4}[faction] * max(s, 0.7)
            base = cylinder("AntennaBase", h[0] + Vector((0, 0, 0.05)), 0.05, 0.1, m["steel"], vertices=8)
            ant = cylinder("Antenna", h[0] + Vector((0, 0, length / 2)), 0.012, length, m["steel"], vertices=5)
            if faction == "rebels":
                ant.rotation_euler.x = 0.25
            _attach([base, ant], h[2])
            added += [base, ant]
            break

    # emblems on both sides
    for side in (-1, 1):
        tries = [(fy, fz) for fz in (0.55, 0.4, 0.7) for fy in (0.0, -0.15, 0.15, -0.3)]
        for fy, fz in tries:
            h = _cast((cx + side * (W + 2), (lo.y + hi.y) / 2 + L * fy, lo.z + H * fz), (-side, 0, 0))
            if h and abs(h[1].x) > 0.8:
                parts = emblem(faction, h[0], h[1], 0.22 * max(s, 0.6), m)
                _attach(parts, h[2])
                added += parts
                break

    if aircraft:
        return added

    # faction stowage
    if faction == "alliance":
        h = _cast((cx - W * 0.25, (lo.y + hi.y) / 2 - L * 0.1, hi.z + 5), (0, 0, -1))
        if h and h[1].z > 0.8:
            dome = sphere("SensorDome", h[0], 0.13 * max(s, 0.7), m["steel"], segments=10, scale=(1, 1, 0.7))
            _attach([dome], h[2])
            added.append(dome)
    elif faction == "federation":
        for side in (-1, 1):
            for fy in (-0.1, 0.25):
                h = _cast((cx + side * W * 0.38, (lo.y + hi.y) / 2 + L * fy, hi.z + 5), (0, 0, -1))
                if h and h[1].z > 0.8 and h[2] is None:
                    tb = box("Toolbox", h[0] + Vector((0, 0, 0.12 * s)), (0.28 * s, 0.6 * s, 0.24 * s), m["can"])
                    added.append(tb)
                    break
        # twin exhaust stacks at the back
        for side in (-1, 1):
            h = _cast((cx + side * W * 0.3, hi.y - L * 0.08, hi.z + 5), (0, 0, -1))
            if h and h[2] is None:
                st = cylinder("Exhaust", h[0] + Vector((0, 0, 0.3 * s)), 0.07 * s, 0.6 * s, m["steel"], vertices=8)
                added.append(st)
    else:
        h = front_hit(cx, rear=True)
        if h:
            tyre = cylinder("SpareTyre", h[0] + Vector((0, 0.12 * s, 0)), 0.32 * s, 0.2 * s, m["rubber"],
                            vertices=12, rotation=(math.pi / 2, 0, 0))
            hub = cylinder("SpareHub", h[0] + Vector((0, 0.2 * s, 0)), 0.14 * s, 0.06, m["steel"], vertices=8,
                           rotation=(math.pi / 2, 0, 0))
            _attach([tyre, hub], h[2])
            added += [tyre, hub]
        for k, fy in enumerate((0.1, 0.22, 0.34)):
            h = _cast((cx + W * 0.36, (lo.y + hi.y) / 2 + L * fy, hi.z + 5), (0, 0, -1))
            if h and h[1].z > 0.8 and h[2] is None:
                can = box("Jerrycan", h[0] + Vector((0, 0, 0.17 * s)), (0.12 * s, 0.25 * s, 0.34 * s), m["can"])
                can.rotation_euler.z = 0.1 * (k - 1)
                added.append(can)
        # a welded scrap plate on one side
        h = _cast((cx - (W + 2), (lo.y + hi.y) / 2 + L * 0.2, lo.z + H * 0.45), (1, 0, 0))
        if h and abs(h[1].x) > 0.8:
            plate = _flat("ScrapPlate", [(-0.3, -0.2), (0.32, -0.25), (0.28, 0.22), (-0.26, 0.18)], m["rust"], 0.03)
            plate.scale = (s, s, 1)
            _orient(plate, h[0], h[1])
            plate.rotation_euler.rotate_axis("Z", 0.12)
            _attach([plate], h[2])
            added.append(plate)
    return added


# --------------------------------------------------------------------------- buildings

def _flat_spot(x, y, top_min):
    """A flat roof spot at (x, y) whose neighbours are at the same height, or None."""
    h = _cast((x, y, 60), (0, 0, -1))
    if not h or h[1].z < 0.95 or h[0].z < top_min:
        return None
    for dx, dy in ((0.7, 0), (-0.7, 0), (0, 0.7), (0, -0.7)):
        n = _cast((x + dx, y + dy, 60), (0, 0, -1))
        if not n or abs(n[0].z - h[0].z) > 0.02:
            return None
    return h[0]


def dress_building(faction, small=False):
    m = _mats(faction)
    lo, hi = _bounds()
    W, L, H = hi.x - lo.x, hi.y - lo.y, hi.z - lo.z
    cx, cy = (lo.x + hi.x) / 2, (lo.y + hi.y) / 2
    added = []

    # roof units on flat spots, spread out
    spots = []
    steps = 7
    for i in range(steps):
        for j in range(steps):
            x = lo.x + W * (0.15 + 0.7 * i / (steps - 1))
            y = lo.y + L * (0.15 + 0.7 * j / (steps - 1))
            p = _flat_spot(x, y, max(1.8, H * 0.35))
            if p and all((p - q).length > 2.2 for q in spots):
                spots.append(p)
    spots.sort(key=lambda p: (-p.z, p.x, p.y))
    for k, p in enumerate(spots[:1 if small else 3]):
        if faction == "alliance":
            unit = box("AcUnit", p + Vector((0, 0, 0.3)), (1.0, 0.8, 0.6), m["steel"])
            grille = cylinder("AcGrille", p + Vector((0, 0, 0.61)), 0.3, 0.03, m["rubber"], vertices=12)
            added += [unit, grille]
        elif faction == "federation":
            vent = box("Vent", p + Vector((0, 0, 0.35)), (0.9, 0.9, 0.7), m["steel"])
            cap = box("VentCap", p + Vector((0, 0, 0.78)), (1.1, 1.1, 0.12), m["steel"])
            pipe = cylinder("Pipe", p + Vector((0.6, 0, 0.25)), 0.1, 1.2, m["steel"], vertices=8,
                            rotation=(math.pi / 2, 0, 0))
            added += [vent, cap, pipe]
        else:
            if k % 2 == 0:
                tank = cylinder("WaterTank", p + Vector((0, 0, 0.9)), 0.5, 0.9, m["barrel"], vertices=12)
                legs = [box("TankLeg", p + Vector((dx, dy, 0.25)), (0.08, 0.08, 0.5), m["steel"])
                        for dx, dy in ((0.3, 0.3), (-0.3, 0.3), (0.3, -0.3), (-0.3, -0.3))]
                added += [tank] + legs
            else:
                dish = cone("Dish", p + Vector((0, 0, 0.7)), 0.55, 0.08, 0.12, m["steel"], vertices=12,
                            rotation=(0.9, 0, 0.6))
                post = cylinder("DishPost", p + Vector((0, 0, 0.3)), 0.05, 0.6, m["steel"], vertices=6)
                added += [dish, post]

    # wall lamps on the front, a ladder on the right side
    for fx in (-0.3, 0.3):
        for z in (3.0, 2.4, 1.8):
            h = _cast((cx + W * fx, lo.y - 2, z), (0, 1, 0))
            if h and h[1].y < -0.9:
                lamp = box("WallLampHood", h[0] + Vector((0, -0.12, 0.05)), (0.3, 0.25, 0.08), m["steel"])
                bulb = box("WallLamp", h[0] + Vector((0, -0.12, -0.02)), (0.2, 0.15, 0.05), m["unit_lamp"])
                added += [lamp, bulb]
                break
    if not small:
        for fy in (0.2, -0.2, 0.35):
            h = _cast((hi.x + 2, cy + L * fy, 1.2), (-1, 0, 0))
            if h and h[1].x > 0.9:
                top = h[0].z
                for z in [1.2 + 0.25 * k for k in range(60)]:
                    t = _cast((hi.x + 2, cy + L * fy, z), (-1, 0, 0))
                    if not t or abs(t[0].x - h[0].x) > 0.05:
                        break
                    top = z
                if top > 2.0:
                    x = h[0].x + 0.12
                    added += [box("LadderRail", (x, h[0].y + s, top / 2 + 0.3), (0.06, 0.06, top + 0.6), m["steel"])
                              for s in (-0.25, 0.25)]
                    added += [box("LadderRung", (x, h[0].y, 0.5 + 0.4 * k), (0.05, 0.5, 0.04), m["steel"])
                              for k in range(int((top - 0.3) / 0.4))]
                break

    # ground clutter at the free back corners of the slab
    for sx, sy in ((-1, 1), (1, 1), (-1, -1)):
        x, y = cx + sx * (W / 2 - 0.7), cy + sy * (L / 2 - 0.7)
        h = _cast((x, y, 60), (0, 0, -1))
        if not h or h[0].z > 0.7 or h[1].z < 0.95:
            continue
        p = h[0]
        if faction == "alliance":
            added += [cylinder("Bollard", p + Vector((dx, 0, 0.4)), 0.09, 0.8, m["yellow"], vertices=8)
                      for dx in (-0.25, 0.25)]
        elif faction == "federation":
            added.append(box("Crate", p + Vector((0, 0, 0.3)), (0.6, 0.6, 0.6), m["crate"]))
            added.append(box("Crate", p + Vector((0.1, 0.05, 0.85)), (0.5, 0.5, 0.5), m["crate"]))
        else:
            added += [cylinder("Barrel", p + Vector((dx, dy, 0.4)), 0.25, 0.8, m["barrel"], vertices=10)
                      for dx, dy in ((0, 0), (0.45, 0.2))]
            added += [cylinder("TyreStack", p + Vector((-0.5, -0.2, 0.12 + 0.22 * k)), 0.32, 0.2, m["rubber"],
                               vertices=12) for k in range(2)]
        if small:
            break
    return added
