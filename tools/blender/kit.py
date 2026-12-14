"""Reusable military parts for the model scripts: wheels, tracks, hulls, turrets, infantry, building pieces.

All functions build in Blender coordinates: X = right, -Y = FRONT, Z = up, metres.
`pal` is a palette dict of materials with keys: body, dark, metal, tire, glass, team (+ optional extras).

Node naming contract used by the game (see tests/test_models.gd):
  Turret     - rotates around Z (Godot Y). Barrels and its Muzzle are its children.
  Muzzle     - empty at the weapon tip (projectiles spawn here).
  Rotor / TailRotor / Radar / PumpArm - parts that spin or move.
  Moving parts (Module 18), animated by scripts/entities/part_animator.gd. The name is the prefix plus only
  digits, L, R or '-' (e.g. Wheel0L, Fan2), and the object's origin is its pivot:
    Wheel  - spins around X as the vehicle rolls       Door   - rolls up while a unit comes out
    Flag   - waves around Z (its pole)                 Fan    - spins around Z
    Scan   - sweeps left and right around Z            Piston - moves up and down
    Rocker - rocks around X (pump jacks)               Sway   - sways a little in the wind
    Crane  - travels back and forth along Y (front to back)
  Tread      - material of tank tracks; the game scrolls a tread pattern on it.
  Exit       - empty where produced units appear (production buildings, HQ).
  Dock       - empty where oil trucks unload (refinery).
  Body       - all static geometry, joined into one mesh by finalize().
  Detail     - the faction-styled shape detail (dress.py), static, kept out of the game's size measurements.
"""
import math
import re
import bpy
from mathutils import Vector
from common import box, cylinder, cone, sphere, parent, material, team_material

# parts that keep their own node (see the naming contract above)
MOVERS = ("Turret", "Rotor", "TailRotor", "Radar", "PumpArm", "Wheel", "Door", "Flag", "Fan", "Scan", "Piston",
          "Rocker", "Sway", "Crane")
MOVER_NAME = re.compile(r"^(%s)[0-9LR\-]*$" % "|".join(MOVERS))

HALF_PI = math.pi / 2

# set by the model scripts' build(): {"faction": ..., "kind": "unit" | "building"}; finalize() then adds the
# faction's shape detail (dress.py) and the bake (bake.py) picks the texture size. Detailed hand-built models
# add "dress": False (they carry their own detail) and "tex": <bake texture size>.
CONTEXT = None


# --------------------------------------------------------------------------- palettes

def unit_palette(faction):
    if faction == "alliance":
        return {
            "body": material("AlBody", (0.19, 0.18, 0.14), metallic=0.05, roughness=0.6),
            "dark": material("AlDark", (0.035, 0.04, 0.045), metallic=0.1, roughness=0.65),
            "metal": material("AlMetal", (0.45, 0.46, 0.48), metallic=0.85, roughness=0.42),
            "tire": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
            "glass": material("AlGlass", (0.02, 0.06, 0.12), metallic=0.2, roughness=0.1,
                              emission=(0.05, 0.15, 0.3), emission_strength=0.6),
            "skin": material("Skin", (0.45, 0.27, 0.17), roughness=0.7),
            "cloth": material("AlCloth", (0.17, 0.16, 0.12), roughness=0.85),
            "team": team_material(),
        }
    if faction == "rebels":
        return {
            "body": material("RbBody", (0.17, 0.13, 0.075), metallic=0.05, roughness=0.75),
            "dark": material("RbDark", (0.04, 0.035, 0.03), metallic=0.1, roughness=0.75),
            "metal": material("RbMetal", (0.3, 0.2, 0.13), metallic=0.7, roughness=0.6),
            "tire": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
            "glass": material("RbGlass", (0.06, 0.07, 0.07), metallic=0.2, roughness=0.2),
            "skin": material("Skin", (0.45, 0.27, 0.17), roughness=0.7),
            "cloth": material("RbCloth", (0.16, 0.14, 0.1), roughness=0.9),
            "rust": material("RbRust", (0.17, 0.06, 0.02), metallic=0.3, roughness=0.8),
            "team": team_material(),
        }
    return {
        "body": material("FdBody", (0.075, 0.09, 0.035), metallic=0.05, roughness=0.7),
        "dark": material("FdDark", (0.03, 0.028, 0.022), metallic=0.1, roughness=0.72),
        "metal": material("FdMetal", (0.36, 0.27, 0.19), metallic=0.75, roughness=0.55),
        "tire": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "glass": material("FdGlass", (0.05, 0.05, 0.03), metallic=0.2, roughness=0.15,
                          emission=(0.25, 0.15, 0.02), emission_strength=0.4),
        "skin": material("Skin", (0.45, 0.27, 0.17), roughness=0.7),
        "cloth": material("FdCloth", (0.06, 0.07, 0.03), roughness=0.85),
        "team": team_material(),
    }


def building_palette(faction):
    if faction == "alliance":
        return {
            "wall": material("AlWall", (0.22, 0.22, 0.21), roughness=0.8),
            "roof": material("AlRoof", (0.11, 0.12, 0.13), metallic=0.05, roughness=0.65),
            "slab": material("AlSlab", (0.09, 0.09, 0.085), roughness=0.95),
            "metal": material("AlBMetal", (0.5, 0.52, 0.54), metallic=0.85, roughness=0.42),
            "dark": material("AlBDark", (0.03, 0.035, 0.04), roughness=0.7),
            "glass": material("AlBGlass", (0.03, 0.1, 0.22), metallic=0.2, roughness=0.1,
                              emission=(0.1, 0.35, 0.8), emission_strength=0.8),
            "light": material("AlLight", (0.6, 0.85, 1.0), emission=(0.5, 0.8, 1.0), emission_strength=4.0),
            "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
            "team": team_material(),
        }
    if faction == "rebels":
        return {
            "wall": material("RbWall", (0.2, 0.14, 0.085), roughness=0.95),       # mud brick
            "roof": material("RbRoof", (0.1, 0.095, 0.09), metallic=0.4, roughness=0.7),  # corrugated sheet
            "slab": material("RbSlab", (0.11, 0.085, 0.06), roughness=1.0),
            "metal": material("RbBMetal", (0.3, 0.2, 0.13), metallic=0.7, roughness=0.6),
            "dark": material("RbBDark", (0.03, 0.025, 0.02), roughness=0.8),
            "glass": material("RbBGlass", (0.2, 0.12, 0.04), roughness=0.3,
                              emission=(0.9, 0.5, 0.15), emission_strength=0.6),
            "light": material("RbLight", (1.0, 0.7, 0.3), emission=(1.0, 0.6, 0.2), emission_strength=3.0),
            "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
            "cloth": material("RbTarp", (0.18, 0.15, 0.1), roughness=0.95),
            "team": team_material(),
        }
    return {
        "wall": material("FdWall", (0.12, 0.095, 0.06), roughness=0.9),
        "roof": material("FdRoof", (0.1, 0.045, 0.025), metallic=0.05, roughness=0.7),
        "slab": material("FdSlab", (0.06, 0.05, 0.04), roughness=0.95),
        "metal": material("FdBMetal", (0.38, 0.28, 0.2), metallic=0.75, roughness=0.55),
        "dark": material("FdBDark", (0.025, 0.022, 0.018), roughness=0.75),
        "glass": material("FdBGlass", (0.15, 0.09, 0.02), metallic=0.2, roughness=0.2,
                          emission=(0.8, 0.45, 0.08), emission_strength=0.7),
        "light": material("FdLight", (1.0, 0.6, 0.2), emission=(1.0, 0.5, 0.1), emission_strength=4.0),
        "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
        "team": team_material(),
    }


# --------------------------------------------------------------------------- basic shapes

def empty(name, location, parent_obj=None):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.3
    obj.location = location
    bpy.context.scene.collection.objects.link(obj)
    if parent_obj:
        bpy.context.view_layer.update()
        parent(obj, parent_obj)
    return obj


def bevel(obj, width=0.06, segments=1):
    mod = obj.modifiers.new("Bevel", "BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier="Bevel")
    return obj


def wedge(name, location, size, mat, front=0.0, back=0.0, top_narrow=0.0, bevel_w=0.05):
    """Box whose top edges are pulled in: `front`/`back` metres along Y, `top_narrow` metres on X each side."""
    obj = box(name, location, size, mat)
    for v in obj.data.vertices:
        if v.co.z > 0:
            if v.co.y < 0:
                v.co.y += front
            else:
                v.co.y -= back
            v.co.x -= math.copysign(top_narrow, v.co.x)
    if bevel_w:
        bevel(obj, bevel_w)
    return obj


def join(objs, name):
    """Join meshes into the first one (keeps its origin). Returns the joined object."""
    objs = [o for o in objs if o and o.type == "MESH"]
    if not objs:
        return None
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    result = bpy.context.view_layer.objects.active
    result.name = name
    return result


def _span():
    lo, hi = [1e9] * 2, [-1e9] * 2
    for o in bpy.data.objects:
        if o.type == "MESH":
            for c in o.bound_box:
                w = o.matrix_world @ Vector(c)
                lo = [min(lo[0], w.x), min(lo[1], w.y)]
                hi = [max(hi[0], w.x), max(hi[1], w.y)]
    return max(hi[0] - lo[0], hi[1] - lo[1])


# thin, tall clutter of the detailed (hq_*) models: kept out of the meshes the game measures (height, length)
DETAIL_NAME = re.compile(r"^(Ant|CabAntenna|TowerAntenna|Mast|Flare|ChimneyGlow|FlagPole|FlagFinial|WindSensor|LightPole|LightHead|LightLens)")


def _split_detail(keep):
    """Join DETAIL_NAME meshes into 'Detail' meshes: one static mesh, plus one 'Detail<Part>' child per moving part
    they ride on. Returns the static one (as a list) so finalize keeps it apart from Body."""
    groups = {}
    for o in [o for o in bpy.data.objects if o.type == "MESH" and DETAIL_NAME.match(o.name) and not o.children]:
        root = o
        while root.parent:
            root = root.parent
        moving = root is not o and (root.name in keep or MOVER_NAME.match(root.name))
        groups.setdefault(root.name if moving else None, []).append(o)
    out = []
    for root_name, objs in groups.items():
        for o in objs:
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
        name = "Detail" if root_name is None else "Detail" + root_name
        anchor = box(name, (0, 0, 0), (0.001, 0.001, 0.001), None)
        d = join([anchor] + objs, name)
        if root_name is None:
            out.append(d)
        else:
            parent(d, bpy.data.objects[root_name])
    return out


def finalize(keep=()):
    """Join each kept part with its mesh children, and everything else static into one 'Body' mesh.
    Moving parts (MOVERS names without a parent) are always kept. Empties (Muzzle, Exit, Dock...) stay as they are."""
    bpy.context.view_layer.update()
    detail = []
    if CONTEXT and CONTEXT.get("dress", True):
        import dress
        if CONTEXT["kind"] == "building":
            detail = dress.dress_building(CONTEXT["faction"], small=_span() < 5.0)
        else:
            detail = dress.dress_vehicle(CONTEXT["faction"], aircraft="Rotor" in bpy.data.objects)
        bpy.context.view_layer.update()
        # details on the turret turn with it (joined below); the rest become one static "Detail" mesh, kept
        # apart from Body so the game's measurements of the model (hull length, height) stay as they were
        detail = [o for o in detail if o.parent is None]
        if detail:
            anchor = box("Detail", (0, 0, 0), (0.001, 0.001, 0.001), None)
            detail = [join([anchor] + detail, "Detail")]
    if CONTEXT and not CONTEXT.get("dress", True):
        detail += _split_detail(keep)
    kept = [bpy.data.objects[n] for n in keep if n in bpy.data.objects] + detail
    kept += [o for o in bpy.data.objects if o.type == "MESH" and o.parent is None and MOVER_NAME.match(o.name)
             and o not in kept]

    def descendants(o):
        out = []
        for c in o.children:
            out.append(c)
            out.extend(descendants(c))
        return out

    owned = set()
    for k in kept:
        meshes = [d for d in descendants(k) if d.type == "MESH" and d not in kept and not d.name.startswith("Detail")]
        for d in meshes:
            # move nested empties up so they survive the join
            for c in list(d.children):
                if c.type == "EMPTY":
                    mw = c.matrix_world.copy()
                    c.parent = k
                    c.matrix_world = mw
        owned.update(meshes)
        owned.update(descendants(k))
        join([k] + meshes, k.name)
    static = [o for o in bpy.data.objects if o.type == "MESH" and o not in kept and o not in owned]
    if static:
        # body origin at ground centre so the model's pivot stays at (0, 0, 0)
        anchor = box("Body", (0, 0, 0), (0.001, 0.001, 0.001), None)
        join([anchor] + static, "Body")


# --------------------------------------------------------------------------- vehicle parts

def wheel(name, location, radius, width, pal):
    w = cylinder(name, location, radius, width, pal["tire"], vertices=14, rotation=(0, HALF_PI, 0))
    hub = cylinder(name + "Hub", (location[0] + math.copysign(width / 2, location[0]), location[1], location[2]),
                   radius * 0.5, 0.04, pal["metal"], vertices=10, rotation=(0, HALF_PI, 0))
    # a spoke so the turning shows
    spoke = box(name + "Spoke", (location[0] + math.copysign(width / 2 + 0.02, location[0]), location[1], location[2]),
                (0.03, radius * 1.5, radius * 0.25), pal["metal"])
    parent(hub, w)
    parent(spoke, w)
    return w


def wheel_set(xs, ys, radius, width, pal):
    for i, y in enumerate(ys):
        for x in xs:
            wheel(f"Wheel{i}{'L' if x < 0 else 'R'}", (x, y, radius), radius, width, pal)


def tracks(x, length, width, height, pal, wheels=5):
    side = 1 if x > 0 else -1
    tread = material("Tread", (0.02, 0.02, 0.02), roughness=0.9)
    t = box(f"Track{'R' if side > 0 else 'L'}", (x, 0, height / 2), (width, length, height), tread)
    bevel(t, height * 0.3, 2)
    r = height * 0.32
    for i in range(wheels):
        y = -length / 2 + r + 0.15 + i * (length - 2 * r - 0.3) / max(wheels - 1, 1)
        cylinder(f"Road{side}{i}", (x + side * (width / 2 + 0.01), y, height * 0.42), r, 0.06,
                 pal["metal"], vertices=12, rotation=(0, HALF_PI, 0))
    # track guard
    box(f"Guard{side}", (x, 0, height + 0.04), (width + 0.1, length + 0.1, 0.08), pal["body"])


def turret(location, size, pal, barrel_len, barrel_r, barrels=1, barrel_spacing=0.3, barrel_z=0.0,
           front=0.4, back=0.1, top_narrow=0.15, mat=None, elevation=0.0):
    """Turret with barrel(s) pointing to the front (-Y). Returns the turret object."""
    x, y, z = location
    t = wedge("Turret", location, size, mat or pal["body"], front=front, back=back, top_narrow=top_narrow)
    root_y = y - size[1] / 2 + 0.15
    tip_y = root_y - barrel_len * math.cos(elevation)
    tip_z = z + barrel_z + barrel_len * math.sin(elevation)
    for i in range(barrels):
        bx = x + (i - (barrels - 1) / 2) * barrel_spacing
        b = cylinder(f"Barrel{i}", (bx, (root_y + tip_y) / 2, (z + barrel_z + tip_z) / 2), barrel_r,
                     barrel_len, pal["metal"], vertices=10, rotation=(HALF_PI - elevation, 0, 0))
        parent(b, t)
        brake = cylinder(f"Brake{i}", (bx, tip_y + 0.12, tip_z), barrel_r * 1.45, 0.3, pal["dark"],
                         vertices=10, rotation=(HALF_PI - elevation, 0, 0))
        parent(brake, t)
    empty("Muzzle", (x, tip_y, tip_z), t)
    return t


def team_stripe(location, size, pal):
    return box("TeamStripe", location, size, pal["team"])


# --------------------------------------------------------------------------- infantry

# infantry is rigged and animated: see infantry_rig.py (re-exported here for the model scripts)
from infantry_rig import infantry  # noqa: E402,F401


# --------------------------------------------------------------------------- building parts

def slab(footprint, pal, height=0.3):
    s = box("Slab", (0, 0, height / 2), (footprint[0], footprint[1], height), pal["slab"])
    bevel(s, 0.1)
    return height


def windows(x_range, y, z, count, size, pal, facing=-1):
    """Row of glass windows on the wall at `y` (facing -Y by default)."""
    x0, x1 = x_range
    for i in range(count):
        x = x0 + (i + 0.5) * (x1 - x0) / count
        box(f"Window{i}", (x, y + facing * 0.03, z), (size[0], 0.08, size[1]), pal["glass"])


def door(x, y, z_base, width, height, pal):
    """A roll-up door (moving part 'Door') in a frame, with a dark opening behind it."""
    box("DoorFrame", (x, y - 0.03, z_base + height / 2 + 0.1), (width + 0.4, 0.08, height + 0.2), pal["metal"])
    box("DoorOpening", (x, y - 0.06, z_base + height / 2), (width, 0.06, height), pal["dark"])
    d = box("Door", (x, y - 0.11, z_base + height / 2), (width, 0.06, height), pal["roof"])
    for i in range(3):
        slat = box(f"DoorRib{i}", (x, y - 0.15, z_base + height * (i + 1) / 4), (width * 0.96, 0.03, 0.06), pal["metal"])
        parent(slat, d)
    return d


def pivot(obj, point):
    """Move an object's origin to `point` (world) without moving its geometry: moving parts turn around it."""
    bpy.context.view_layer.update()
    offset = obj.matrix_world.inverted() @ Vector(point)
    for v in obj.data.vertices:
        v.co -= offset
    obj.location = point
    return obj


def fan(name, location, radius, pal_mat, blades=4, hub_mat=None):
    """A horizontal fan/rotor (moving part spinning around Z): hub with flat blades, pivot at the hub."""
    hub = cylinder(name, location, radius * 0.18, 0.12, hub_mat or pal_mat, vertices=10)
    for i in range(blades):
        b = box(f"{name}Blade{i}", (location[0], location[1], location[2]), (radius * 1.9, radius * 0.22, 0.04), pal_mat)
        b.rotation_euler.z = i * math.pi / blades
        b.rotation_euler.x = 0.25
        parent(b, hub)
    return hub


def searchlight(name, location, pal):
    """A lamp on a post that sweeps left and right (moving part 'Scan'), pivot on the post."""
    lamp = box(name, location, (0.35, 0.5, 0.3), pal["metal"])
    lens = box(name + "Lens", (location[0], location[1] - 0.27, location[2]), (0.28, 0.04, 0.22), pal["light"])
    parent(lens, lamp)
    return lamp


def sandbags(start, end, pal_mat, height=0.6):
    import math as m
    dx, dy = end[0] - start[0], end[1] - start[1]
    length = m.hypot(dx, dy)
    n = max(int(length / 0.7), 1)
    for i in range(n):
        t = (i + 0.5) / n
        b = sphere(f"Bag{i}", (start[0] + dx * t, start[1] + dy * t, height * 0.4), 0.35, pal_mat,
                   segments=8, scale=(1.0, 0.7, 0.55))
        b.rotation_euler.z = m.atan2(dy, dx)


def flagpole(location, pal, height=5.0):
    x, y, z = location
    cylinder("FlagPole", (x, y, z + height / 2), 0.05, height, pal["metal"], vertices=8)
    flag = box("Flag", (x, y - 0.5, z + height - 0.35), (0.04, 1.0, 0.6), pal["team"])
    pivot(flag, (x, y, z + height - 0.35))   # waves around the pole
