"""Reusable military parts for the model scripts: wheels, tracks, hulls, turrets, infantry, building pieces.

All functions build in Blender coordinates: X = right, -Y = FRONT, Z = up, metres.
`pal` is a palette dict of materials with keys: body, dark, metal, tire, glass, team (+ optional extras).

Node naming contract used by the game (see tests/test_models.gd):
  Turret     - rotates around Z (Godot Y). Barrels and its Muzzle are its children.
  Muzzle     - empty at the weapon tip (projectiles spawn here).
  Rotor / TailRotor / Radar / PumpArm - parts that spin or move.
  Exit       - empty where produced units appear (production buildings, HQ).
  Dock       - empty where oil trucks unload (refinery).
  Body       - all static geometry, joined into one mesh by finalize().
"""
import math
import bpy
from common import box, cylinder, cone, sphere, parent, material, team_material

HALF_PI = math.pi / 2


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


def finalize(keep=()):
    """Join each kept part with its mesh children, and everything else static into one 'Body' mesh.
    Empties (Muzzle, Exit, Dock...) are kept as they are."""
    bpy.context.view_layer.update()
    kept = [bpy.data.objects[n] for n in keep if n in bpy.data.objects]

    def descendants(o):
        out = []
        for c in o.children:
            out.append(c)
            out.extend(descendants(c))
        return out

    owned = set()
    for k in kept:
        meshes = [d for d in descendants(k) if d.type == "MESH" and d not in kept]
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
    cylinder(name + "Hub", (location[0] + math.copysign(width / 2, location[0]), location[1], location[2]),
             radius * 0.5, 0.04, pal["metal"], vertices=10, rotation=(0, HALF_PI, 0))
    return w


def wheel_set(xs, ys, radius, width, pal):
    for i, y in enumerate(ys):
        for x in xs:
            wheel(f"Wheel{i}{'L' if x < 0 else 'R'}", (x, y, radius), radius, width, pal)


def tracks(x, length, width, height, pal, wheels=5):
    side = 1 if x > 0 else -1
    t = box(f"Track{'R' if side > 0 else 'L'}", (x, 0, height / 2), (width, length, height), pal["tire"])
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

def infantry(pal, faction, weapon="rifle"):
    """~2 m soldier facing -Y. weapon: rifle | launcher | flamer. Vest is team-coloured."""
    for s in (-1, 1):
        box(f"Leg{s}", (s * 0.12, 0, 0.45), (0.19, 0.22, 0.9), pal["cloth"])
        box(f"Boot{s}", (s * 0.12, -0.04, 0.07), (0.2, 0.3, 0.14), pal["dark"])
    box("Torso", (0, 0, 1.2), (0.5, 0.28, 0.62), pal["cloth"])
    bevel(box("Vest", (0, 0, 1.25), (0.54, 0.33, 0.42), pal["team"]), 0.04)
    box("Belt", (0, 0, 0.94), (0.52, 0.3, 0.08), pal["dark"])
    sphere("Head", (0, 0, 1.68), 0.14, pal["skin"], segments=12)
    if faction == "rebels":
        # head wrap with a team-coloured scarf
        sphere("Wrap", (0, 0.01, 1.73), 0.165, pal["cloth"], segments=12, scale=(1, 1.05, 0.8))
        box("Scarf", (0, -0.06, 1.5), (0.32, 0.26, 0.12), pal["team"])
        box("Tail", (0, 0.17, 1.62), (0.1, 0.06, 0.28), pal["cloth"])
    elif faction == "alliance":
        sphere("Helmet", (0, 0.01, 1.74), 0.17, pal["body"], segments=12, scale=(1, 1.08, 0.72))
        box("Goggles", (0, -0.14, 1.72), (0.22, 0.04, 0.06), pal["glass"])
    else:
        cylinder("Cap", (0, 0, 1.76), 0.165, 0.16, pal["cloth"], vertices=12)
        box("Brim", (0, -0.13, 1.7), (0.3, 0.14, 0.03), pal["cloth"])
        box("CapBadge", (0, -0.165, 1.77), (0.06, 0.02, 0.06), pal["team"])
    # arms reaching forward to the weapon
    for s in (-1, 1):
        box(f"Arm{s}", (s * 0.27, -0.14, 1.22), (0.13, 0.4, 0.13), pal["cloth"])
    if weapon == "rifle":
        box("Rifle", (0.08, -0.42, 1.24), (0.07, 0.85, 0.11), pal["dark"])
        box("Mag", (0.08, -0.36, 1.13), (0.05, 0.08, 0.16), pal["dark"])
        empty("Muzzle", (0.08, -0.86, 1.25))
    elif weapon == "launcher":
        cylinder("Launcher", (0.24, -0.15, 1.52), 0.1, 1.2, pal["body"], vertices=12, rotation=(HALF_PI, 0, 0))
        cylinder("LauncherEnd", (0.24, -0.76, 1.52), 0.12, 0.08, pal["team"], vertices=12, rotation=(HALF_PI, 0, 0))
        box("Sight", (0.13, -0.3, 1.6), (0.06, 0.12, 0.08), pal["dark"])
        empty("Muzzle", (0.24, -0.8, 1.52))
    elif weapon == "none":
        box("Pistol", (0.27, -0.36, 1.2), (0.06, 0.22, 0.1), pal["dark"])
        box("Pack", (0, 0.22, 1.25), (0.4, 0.18, 0.45), pal["cloth"])
        empty("Muzzle", (0.27, -0.5, 1.22))
    elif weapon == "flamer":
        for s in (-1, 1):
            cylinder(f"Tank{s}", (s * 0.12, 0.26, 1.2), 0.11, 0.6, pal["metal"], vertices=12)
            sphere(f"TankTop{s}", (s * 0.12, 0.26, 1.5), 0.11, pal["metal"], segments=10)
        cylinder("Hose", (0.2, 0.0, 1.05), 0.03, 0.6, pal["dark"], vertices=6, rotation=(HALF_PI, 0, 0))
        box("Flamer", (0.12, -0.45, 1.2), (0.09, 0.7, 0.12), pal["dark"])
        box("Nozzle", (0.12, -0.82, 1.21), (0.12, 0.1, 0.12), pal["metal"])
        empty("Muzzle", (0.12, -0.88, 1.21))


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
    box("DoorFrame", (x, y - 0.04, z_base + height / 2 + 0.1), (width + 0.4, 0.1, height + 0.2), pal["metal"])
    box("Door", (x, y - 0.08, z_base + height / 2), (width, 0.1, height), pal["dark"])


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
    box("BuildingFlag", (x, y - 0.5, z + height - 0.35), (0.04, 1.0, 0.6), pal["team"])
