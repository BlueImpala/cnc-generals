"""Detailed Rebel models (Module 33): improvised insurgent kit. Sun-faded civilian pickups and old cab-over trucks
with welded scrap armour, rust and mismatched panels; mud-brick, corrugated tin, timber and canvas buildings.
Same conventions and naming contract as hq_alliance.py (kit.py names: Turret, Muzzle, Wheel<n><L/R>, Flag, Scan<n>,
Piston<n>, Rocker<n>, Sway<n>, Radar, Exit, Dock).
"""
import math
from mathutils import Vector, Euler, Matrix
from common import box, cylinder, cone, sphere, parent, material, team_material
from kit import empty, finalize, pivot as _kit_pivot
from hq_kit import (truck_wheel, loft, dish, ladder, turn, side_prism, top_prism, plate, tube, grille, HALF_PI)
from hq_alliance import _slab, _flag
from hq_federation import _sandbags as _fd_sandbags, _searchlight


def _pivot(obj, point):
    """kit.pivot() that keeps already-parented children where they are (it moves the object's location)."""
    import bpy
    bpy.context.view_layer.update()
    kids = [(c, c.matrix_world.copy()) for c in obj.children]
    _kit_pivot(obj, point)
    bpy.context.view_layer.update()
    for c, mw in kids:
        c.matrix_world = mw
    return obj


def _sandbags(prefix, a, b, m, layers=3, z=0.3):
    """Federation sandbag wall, but standing on the slab instead of half sunk into it."""
    out = _fd_sandbags(prefix, a, b, m, layers)
    for o in out:
        o.data.transform(Matrix.Translation((0, 0, z)))
    return out


def _unit_mats():
    return {
        "paint": material("RbPaintSand", (0.42, 0.36, 0.25), metallic=0.1, roughness=0.8),
        "paint2": material("RbPaintTeal", (0.1, 0.19, 0.18), metallic=0.1, roughness=0.8),
        "paint_dark": material("RbPaintDark", (0.2, 0.17, 0.12), metallic=0.1, roughness=0.85),
        "primer": material("RbPrimer", (0.19, 0.19, 0.18), roughness=0.9),
        "rust": material("RbRust", (0.24, 0.09, 0.03), metallic=0.2, roughness=0.9),
        "scrap": material("RbScrapSteel", (0.16, 0.14, 0.12), metallic=0.6, roughness=0.7),
        "steel": material("RbSteel", (0.2, 0.19, 0.17), metallic=0.75, roughness=0.55),
        "steel_dark": material("RbGunmetal", (0.04, 0.04, 0.038), metallic=0.7, roughness=0.5),
        "chrome": material("RbChrome", (0.5, 0.5, 0.48), metallic=0.9, roughness=0.3),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "rim": material("RbRim", (0.3, 0.29, 0.27), metallic=0.5, roughness=0.6),
        "frame": material("RbFrame", (0.035, 0.035, 0.032), roughness=0.7),
        "glass": material("RbGlass", (0.05, 0.06, 0.06), metallic=0.3, roughness=0.15,
                          emission=(0.08, 0.07, 0.05), emission_strength=0.2),
        "canvas": material("RbCanvas", (0.27, 0.22, 0.13), roughness=0.95),
        "wood": material("RbWood", (0.2, 0.12, 0.06), roughness=0.95),
        "lamp": material("Headlight", (0.8, 0.78, 0.7), emission=(1.0, 0.9, 0.7), emission_strength=0.5),
        "tail": material("TailLight", (0.5, 0.03, 0.02), emission=(0.9, 0.05, 0.02), emission_strength=0.6),
        "red": material("WarnRed", (0.5, 0.04, 0.03), roughness=0.6),
        "white": material("RbStencil", (0.6, 0.58, 0.52), roughness=0.7),
        "olive": material("RbOliveDrum", (0.12, 0.13, 0.07), metallic=0.2, roughness=0.8),
        "team": team_material(),
    }


def _bld_mats():
    return {
        # _slab() and other shared helpers read "concrete"/"concrete_dark": packed earth here
        "concrete": material("RbGround", (0.33, 0.27, 0.19), roughness=1.0),
        "concrete_dark": material("RbGroundDark", (0.22, 0.18, 0.12), roughness=1.0),
        "adobe": material("RbMudBrick", (0.45, 0.33, 0.21), roughness=0.98),
        "adobe_dark": material("RbMudBrickDark", (0.3, 0.21, 0.13), roughness=1.0),
        "plaster": material("RbPlaster", (0.56, 0.5, 0.39), roughness=0.95),
        "tin": material("RbRustTin", (0.26, 0.12, 0.06), metallic=0.4, roughness=0.8),
        "tin_grey": material("RbGalvTin", (0.3, 0.3, 0.28), metallic=0.6, roughness=0.6),
        "wood": material("RbWood", (0.2, 0.12, 0.06), roughness=0.95),
        "wood_light": material("RbPlank", (0.36, 0.25, 0.14), roughness=0.95),
        "canvas": material("RbCanvas", (0.27, 0.22, 0.13), roughness=0.95),
        "tarp": material("RbTarpGreen", (0.1, 0.14, 0.09), roughness=0.9),
        "carpet": material("RbCarpet", (0.32, 0.05, 0.04), roughness=1.0),
        "steel": material("RbSteel", (0.2, 0.19, 0.17), metallic=0.75, roughness=0.55),
        "steel_dark": material("RbGunmetal", (0.04, 0.04, 0.038), metallic=0.7, roughness=0.5),
        "rust": material("RbRust", (0.24, 0.09, 0.03), metallic=0.2, roughness=0.9),
        "frame": material("RbFrame", (0.035, 0.035, 0.032), roughness=0.7),
        "glass": material("RbWindow", (0.02, 0.025, 0.025), metallic=0.3, roughness=0.1,
                          emission=(0.3, 0.2, 0.08), emission_strength=0.1),
        "shadow": material("RbShadow", (0.012, 0.01, 0.008), roughness=1.0),
        "door": material("RbDoorBlue", (0.05, 0.14, 0.2), roughness=0.8),
        "light": material("RbLight", (0.9, 0.8, 0.6), emission=(1.0, 0.75, 0.45), emission_strength=3.0),
        "fire": material("RbFire", (1.0, 0.45, 0.1), emission=(1.0, 0.45, 0.08), emission_strength=4.0),
        "sand": material("Sandbag", (0.25, 0.22, 0.14), roughness=1.0),
        "sand_dark": material("SandbagDark", (0.18, 0.16, 0.1), roughness=1.0),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "olive": material("RbOliveDrum", (0.12, 0.13, 0.07), metallic=0.2, roughness=0.8),
        "white": material("RbStencil", (0.6, 0.58, 0.52), roughness=0.7),
        "red": material("WarnRed", (0.5, 0.04, 0.03), roughness=0.6),
        "team": team_material(),
    }


# =========================================================================== vehicle parts

def _arch(prefix, x, y, z, r, m, mat="frame"):
    """Black plastic wheel-arch flare: three bent plate segments over a wheel."""
    for k, a in enumerate((-0.75, 0.0, 0.75)):
        p = plate(f"{prefix}{k}", (x, y + math.sin(a) * r, z + math.cos(a) * r), (0.16, r * 0.82, 0.05), m[mat], 0.01)
        turn(p, (-a, 0, 0))


def _pickup(m, door_patch=True, bullbar=True):
    """Sun-faded single-cab pickup, lifted, on four wheels (Wheel0L/R front, Wheel1L/R rear).
    Returns the bed floor height. Front at -Y, length about 4.9 m."""
    Z0, ZH, ZR = 0.8, 1.32, 1.98   # sill, bonnet, roof
    W = 0.9
    for i, y in enumerate((-1.5, 1.45)):
        for sx in (-1, 1):
            truck_wheel(f"Wheel{i}{'L' if sx < 0 else 'R'}", (sx * 0.8, y, 0.42), 0.42, 0.3, m)
            _arch(f"Arch{i}{sx}", sx * 0.92, y, 0.42, 0.5, m)
        tube(f"Axle{i}", (-0.65, y, 0.42), (0.65, y, 0.42), 0.06, m["steel_dark"], vertices=8)
    for sx in (-1, 1):
        plate(f"ChassisRail{sx}", (sx * 0.45, 0.0, Z0 - 0.1), (0.12, 4.6, 0.2), m["steel_dark"], 0.01)
        tube(f"Spring{sx}", (sx * 0.45, 0.9, 0.55), (sx * 0.45, 2.0, 0.6), 0.05, m["steel_dark"], vertices=6)
    # cab and bonnet as one extruded side profile
    side_prism("Cab", [(-2.42, Z0), (0.1, Z0), (0.1, ZR), (-0.68, ZR), (-1.25, ZH + 0.06), (-2.32, ZH), (-2.47, ZH - 0.18)],
               -W, W, m["paint"], 0.05)
    side_prism("Roof", [(-0.7, ZR - 0.01), (0.1, ZR - 0.01), (0.1, ZR + 0.03), (-0.66, ZR + 0.03)], -W + 0.05, W - 0.05,
               m["paint"], 0.02)
    ang = math.atan2(1.25 - 0.68, ZR - ZH - 0.06)
    g = box("Windscreen", (0, (-1.25 - 0.68) / 2 - 0.03, (ZH + 0.06 + ZR) / 2), (1.55, 0.04, 0.6), m["glass"])
    turn(g, (-ang, 0, 0))
    for sx in (-1, 1):
        x = sx * (W + 0.01)
        box(f"SideWindow{sx}", (x, -0.42, (ZH + ZR) / 2 + 0.04), (0.03, 0.62, 0.42), m["glass"])
        box(f"DoorLine{sx}", (x, -0.42, (Z0 + ZR) / 2 - 0.05), (0.02, 1.02, ZR - Z0 - 0.12), m["frame"])
        box(f"DoorHandle{sx}", (x + sx * 0.02, -0.05, ZH - 0.02), (0.03, 0.12, 0.04), m["chrome"])
        box(f"BonnetLine{sx}", (sx * 0.62, -1.75, ZH + 0.005), (0.02, 1.0, 0.01), m["frame"])
        tube(f"MirrorArm{sx}", (x, -0.95, ZH + 0.12), (x + sx * 0.22, -0.98, ZH + 0.15), 0.015, m["frame"], vertices=5)
        plate(f"Mirror{sx}", (x + sx * 0.25, -0.98, ZH + 0.15), (0.05, 0.14, 0.2), m["frame"], 0.01)
        box(f"Headlight{sx}", (sx * 0.62, -2.46, ZH - 0.12), (0.3, 0.04, 0.14), m["lamp"])
        box(f"Indicator{sx}", (sx * 0.83, -2.43, ZH - 0.12), (0.08, 0.04, 0.1), m["tail"])
        box(f"Sill{sx}", (sx * (W - 0.02), -0.4, Z0 - 0.03), (0.1, 1.2, 0.08), m["frame"])
        tube(f"Step{sx}", (sx * 0.98, -1.0, Z0 - 0.15), (sx * 0.98, 0.2, Z0 - 0.15), 0.04, m["steel_dark"], vertices=6)
        # rust streaks and dents
        box(f"RustA{sx}", (x + sx * 0.005, -1.9, Z0 + 0.12), (0.01, 0.5, 0.12), m["rust"])
        box(f"RustB{sx}", (x + sx * 0.005, 0.0, Z0 + 0.08), (0.01, 0.18, 0.2), m["rust"])
    if door_patch:
        # a replacement door from another truck, never repainted
        box("PatchDoor", (-(W + 0.015), -0.42, Z0 + 0.3), (0.015, 0.95, 0.5), m["paint2"])
    box("RearWindow", (0, 0.115, (ZH + ZR) / 2 + 0.06), (1.2, 0.03, 0.36), m["glass"])
    # grille, bumper, bull bar
    plate("Grille", (0, -2.46, ZH - 0.28), (1.0, 0.04, 0.26), m["frame"], 0.01)
    for k in range(4):
        box(f"GrilleBar{k}", (0, -2.485, ZH - 0.38 + k * 0.065), (0.96, 0.02, 0.02), m["chrome"])
    plate("Bumper", (0, -2.5, Z0 - 0.02), (1.9, 0.14, 0.18), m["chrome"], 0.02)
    if bullbar:
        for sx in (-1, 1):
            tube(f"BarPost{sx}", (sx * 0.5, -2.62, Z0 - 0.1), (sx * 0.5, -2.62, ZH + 0.05), 0.035, m["steel_dark"], vertices=8)
        tube("BarTop", (-0.55, -2.62, ZH + 0.05), (0.55, -2.62, ZH + 0.05), 0.035, m["steel_dark"], vertices=8)
        tube("BarMid", (-0.5, -2.62, ZH - 0.25), (0.5, -2.62, ZH - 0.25), 0.03, m["steel_dark"], vertices=8)
    # team colour: a painted band across the bonnet and the roof (recognition marking)
    box("BonnetMark", (0, -1.8, ZH + 0.012), (1.3, 0.35, 0.01), m["team"])
    box("RoofMark", (0, -0.28, ZR + 0.04), (1.2, 0.45, 0.01), m["team"])
    tube("CabAntenna", (0.75, 0.0, ZR - 0.1), (0.8, 0.05, ZR + 1.2), 0.008, m["frame"], vertices=4)
    # the bed
    BZ = Z0 + 0.12
    plate("BedFloor", (0, 1.22, BZ), (1.78, 2.2, 0.1), m["paint_dark"], 0.01)
    for sx in (-1, 1):
        plate(f"BedSide{sx}", (sx * 0.87, 1.22, BZ + 0.28), (0.06, 2.2, 0.5), m["paint"], 0.012)
        plate(f"BedCap{sx}", (sx * 0.87, 1.22, BZ + 0.54), (0.1, 2.2, 0.04), m["paint"], 0.008)
        box(f"TailLight{sx}", (sx * 0.86, 2.34, BZ + 0.3), (0.1, 0.03, 0.24), m["tail"])
        box(f"BedRust{sx}", (sx * 0.905, 1.9, BZ + 0.12), (0.01, 0.5, 0.14), m["rust"])
    plate("Tailgate", (0, 2.3, BZ + 0.28), (1.7, 0.06, 0.5), m["paint"], 0.012)
    box("TailgateMark", (0, 2.335, BZ + 0.3), (0.9, 0.01, 0.16), m["team"])
    plate("RearBumper", (0, 2.42, Z0 - 0.02), (1.7, 0.14, 0.14), m["steel_dark"], 0.01)
    plate("Plate", (0, 2.495, Z0 + 0.06), (0.4, 0.01, 0.12), m["white"], 0.0)
    return BZ + 0.05


def _cab_over(m, yf, yb, z0, z1, half_w, mat="paint"):
    """Old cab-over-engine truck cab: flat face with rounded upper edge, big windscreen, round headlights."""
    side_prism("Cab", [(yf + 0.05, z0), (yb, z0), (yb, z1), (yf + 0.3, z1), (yf + 0.08, z1 - 0.12), (yf, z1 - 0.4),
                       (yf, z0 + 0.15)], -half_w, half_w, m[mat], 0.05)
    for k, sx in enumerate((-1, 1)):
        g = box(f"Windscreen{k}", (sx * half_w * 0.47, yf - 0.01, z1 - 0.62), (half_w * 0.84, 0.04, 0.6), m["glass"])
        turn(g, (-0.06, 0, 0))
        x = sx * (half_w + 0.01)
        box(f"SideWindow{sx}", (x, yf + 0.65, z1 - 0.55), (0.03, 0.7, 0.5), m["glass"])
        box(f"DoorLine{sx}", (x, yf + 0.7, (z0 + z1) / 2 - 0.1), (0.02, 1.0, z1 - z0 - 0.3), m["frame"])
        box(f"DoorMark{sx}", (x + sx * 0.012, yf + 0.7, z0 + 0.45), (0.01, 0.7, 0.18), m["team"])
        cylinder(f"Headlight{sx}", (sx * (half_w - 0.3), yf - 0.02, z0 + 0.35), 0.12, 0.05, m["lamp"], vertices=12,
                 rotation=(HALF_PI, 0, 0))
        cylinder(f"HeadRim{sx}", (sx * (half_w - 0.3), yf - 0.005, z0 + 0.35), 0.15, 0.04, m["chrome"], vertices=12,
                 rotation=(HALF_PI, 0, 0))
        tube(f"MirrorArm{sx}", (x, yf + 0.15, z1 - 0.3), (x + sx * 0.32, yf + 0.05, z1 - 0.3), 0.018, m["frame"], vertices=5)
        plate(f"Mirror{sx}", (x + sx * 0.34, yf + 0.05, z1 - 0.45), (0.05, 0.14, 0.32), m["frame"], 0.01)
        plate(f"CabStep{sx}", (sx * (half_w - 0.1), yf + 0.75, z0 - 0.12), (0.3, 0.45, 0.04), m["steel_dark"], 0.005)
        box(f"CabRust{sx}", (x + sx * 0.005, yf + 0.3, z0 + 0.15), (0.01, 0.45, 0.2), m["rust"])
    box("WindscreenPost", (0, yf - 0.02, z1 - 0.62), (0.08, 0.05, 0.62), m["paint"])
    for k in range(5):
        box(f"Grille{k}", (0, yf - 0.02, z0 + 0.22 + k * 0.08), (half_w * 0.9, 0.03, 0.03), m["frame"])
    plate("Bumper", (0, yf - 0.1, z0 - 0.05), (half_w * 2 + 0.1, 0.16, 0.2), m["steel_dark"], 0.02)
    box("FaceMark", (0, yf - 0.025, z1 - 0.2), (half_w * 1.3, 0.01, 0.14), m["team"])
    plate("RoofRack", (0, (yf + yb) / 2 + 0.1, z1 + 0.06), (half_w * 1.6, (yb - yf) * 0.7, 0.04), m["steel_dark"], 0.005)
    plate("RoofBundle", (0.2, (yf + yb) / 2 + 0.15, z1 + 0.2), (0.8, 0.6, 0.25), m["canvas"], 0.06)
    tube("CabAntenna", (-half_w * 0.75, yb - 0.15, z1), (-half_w * 0.75, yb - 0.1, z1 + 1.3), 0.008, m["frame"], vertices=4)


def _truck_chassis(m, y0, y1, axles, r=0.5, w=0.36, xw=0.95, z=0.85):
    for sx in (-1, 1):
        plate(f"Rail{sx}", (sx * 0.48, (y0 + y1) / 2, z), (0.14, y1 - y0, 0.26), m["steel_dark"], 0.01)
    for i, y in enumerate(axles):
        for x in (-xw, xw):
            truck_wheel(f"Wheel{i}{'L' if x < 0 else 'R'}", (x, y, r), r, w, m)
            plate(f"Mudguard{i}{x}", (x, y, r * 2 + 0.1), (w + 0.14, r * 2.1, 0.04), m["paint_dark"], 0.01)
        tube(f"Axle{i}", (-xw + 0.2, y, r), (xw - 0.2, y, r), 0.07, m["steel_dark"], vertices=8)
        cylinder(f"Diff{i}", (0, y, r), 0.18, 0.28, m["steel_dark"], vertices=10, rotation=(HALF_PI, 0, 0))


def _drum(name, loc, m, mat, r=0.3, h=0.9, axis="z"):
    x, y, z = loc
    rot = {"z": (0, 0, 0), "x": (0, HALF_PI, 0), "y": (HALF_PI, 0, 0)}[axis]
    d = cylinder(name, loc, r, h, m[mat], vertices=14, rotation=rot)
    for k, f in enumerate((-0.3, 0.3)):
        off = {"z": (0, 0, f * h), "x": (f * h, 0, 0), "y": (0, f * h, 0)}[axis]
        cylinder(f"{name}Hoop{k}", (x + off[0], y + off[1], z + off[2]), r + 0.012, 0.035, m[mat], vertices=14, rotation=rot)
    return d


def _jerry(name, loc, m, mat="olive", yaw=0.0):
    x, y, z = loc
    j = plate(name, (x, y, z + 0.24), (0.17, 0.36, 0.48), m[mat], 0.02)
    h = box(name + "Cap", (x, y - 0.1, z + 0.51), (0.06, 0.06, 0.06), m[mat])
    if yaw:
        turn(j, (0, 0, yaw), (x, y, z))
        turn(h, (0, 0, yaw), (x, y, z))
    return j


# =========================================================================== vehicles

def technical():
    """The technical: a pickup with a heavy machine gun on a pedestal in the bed behind a welded gun shield."""
    m = _unit_mats()
    bz = _pickup(m)
    # welded steel plates bolted to the bed sides
    for sx in (-1, 1):
        p = plate(f"BedArmour{sx}", (sx * 0.93, 1.25, bz + 0.25), (0.04, 1.8, 0.62), m["scrap"], 0.01)
        turn(p, (0, sx * 0.08, 0))
        box(f"WeldSeam{sx}", (sx * 0.96, 1.25, bz + 0.52), (0.02, 1.8, 0.03), m["rust"])
    # ammo cans, jerry cans and a spare tyre in the bed
    for k in range(3):
        plate(f"AmmoCan{k}", (0.55, 1.85 - k * 0.32, bz + 0.13), (0.22, 0.3, 0.24), m["olive"], 0.015)
    _jerry("JerryL", (-0.6, 2.0, bz), m)
    _jerry("JerryL2", (-0.6, 1.75, bz), m, "red")
    tube("SpareTyre", (-0.45, 0.45, bz + 0.12), (-0.45, 0.45, bz + 0.38), 0.38, m["rubber"], vertices=14, cap_bevel=0.04)
    # pedestal (static) and the gun (moving part 'Turret')
    PY, PZ = 1.15, bz + 1.0
    tube("Pedestal", (0, PY, bz), (0, PY, PZ - 0.1), 0.07, m["steel_dark"], vertices=10)
    for k in range(3):
        a = k * 2 * math.pi / 3
        tube(f"PedestalLeg{k}", (0, PY, bz + 0.35), (math.cos(a) * 0.45, PY + math.sin(a) * 0.45, bz), 0.035, m["steel_dark"],
             vertices=6)
    t = cylinder("Turret", (0, PY, PZ), 0.11, 0.14, m["steel_dark"], vertices=12)
    _pivot(t, (0, PY, PZ))
    parts = []
    gz = PZ + 0.18
    parts.append(plate("Cradle", (0, PY - 0.05, PZ + 0.1), (0.18, 0.4, 0.12), m["steel_dark"], 0.01))
    parts.append(plate("Receiver", (0, PY + 0.05, gz), (0.16, 0.75, 0.17), m["steel_dark"], 0.01))
    parts.append(tube("Barrel", (0, PY - 0.3, gz), (0, PY - 1.55, gz), 0.03, m["steel_dark"], vertices=8))
    for k in range(5):
        parts.append(cylinder(f"Fin{k}", (0, PY - 0.42 - k * 0.07, gz), 0.055, 0.035, m["steel_dark"], vertices=10,
                              rotation=(HALF_PI, 0, 0)))
    parts.append(tube("MuzzleBrake", (0, PY - 1.55, gz), (0, PY - 1.7, gz), 0.045, m["steel_dark"], vertices=8))
    parts.append(plate("AmmoBox", (0.15, PY + 0.05, gz - 0.06), (0.14, 0.3, 0.22), m["olive"], 0.01))
    parts.append(tube("Belt", (0.08, PY + 0.0, gz + 0.02), (0.15, PY + 0.0, gz - 0.04), 0.02, m["chrome"], vertices=4))
    for sx in (-1, 1):
        parts.append(tube(f"Handle{sx}", (sx * 0.08, PY + 0.45, gz - 0.02), (sx * 0.12, PY + 0.55, gz - 0.06), 0.015,
                          m["steel_dark"], vertices=5))
    # gun shield: welded plate, team-painted, with a sight slot
    parts.append(plate("GunShield", (0, PY - 0.28, gz + 0.05), (0.9, 0.04, 0.6), m["scrap"], 0.01))
    for sx in (-1, 1):
        w = plate(f"ShieldWing{sx}", (sx * 0.52, PY - 0.2, gz + 0.05), (0.2, 0.04, 0.55), m["scrap"], 0.01)
        turn(w, (0, 0, -sx * 0.6))
        parts.append(w)
    parts.append(box("ShieldMark", (0, PY - 0.305, gz + 0.22), (0.7, 0.01, 0.16), m["team"]))
    parts.append(box("ShieldRust", (0.25, PY - 0.305, gz - 0.12), (0.2, 0.01, 0.15), m["rust"]))
    for p in parts:
        parent(p, t)
    empty("Muzzle", (0, PY - 1.72, gz), t)
    finalize(keep=("Turret",))


def builder():
    """Worker pickup: welding gear, cement bags and planks in the bed, a pipe A-frame hoist with a chain block."""
    m = _unit_mats()
    bz = _pickup(m, door_patch=False)
    # load
    for k in range(4):
        plate(f"Plank{k}", (-0.35 + (k % 2) * 0.1, 1.3, bz + 0.05 + k * 0.07), (0.25, 3.0, 0.06), m["canvas"] if k % 2 else m["wood"], 0.005)
    for k in range(5):
        plate(f"CementBag{k}", (0.45, 0.6 + (k % 3) * 0.42, bz + 0.08 + (k // 3) * 0.15), (0.45, 0.38, 0.15), m["white"], 0.05)
    tube("GasBottle", (0.55, 2.05, bz), (0.55, 2.05, bz + 0.75), 0.11, m["red"], vertices=10)
    tube("GasBottle2", (0.3, 2.05, bz), (0.3, 2.05, bz + 0.75), 0.11, m["olive"], vertices=10)
    plate("Toolbox", (-0.5, 0.55, bz + 0.15), (0.6, 0.3, 0.3), m["red"], 0.02)
    plate("Generator", (-0.45, 2.0, bz + 0.2), (0.5, 0.4, 0.4), m["paint2"], 0.03)
    # pipe A-frame hoist over the tailgate
    for sx in (-1, 1):
        tube(f"Hoist{sx}", (sx * 0.8, 1.6, bz + 0.5), (sx * 0.35, 2.45, bz + 1.6), 0.045, m["primer"], vertices=8)
    tube("HoistTop", (-0.38, 2.45, bz + 1.6), (0.38, 2.45, bz + 1.6), 0.05, m["primer"], vertices=8)
    tube("Chain", (0, 2.45, bz + 1.58), (0, 2.45, bz + 0.95), 0.012, m["steel"], vertices=4)
    plate("ChainBlock", (0, 2.45, bz + 1.4), (0.15, 0.12, 0.2), m["red"], 0.01)
    plate("Hook", (0, 2.45, bz + 0.9), (0.06, 0.04, 0.12), m["steel_dark"], 0.005)
    # roof rack with a ladder and a work light
    for sx in (-1, 1):
        tube(f"RackRail{sx}", (sx * 0.72, -0.6, 2.08), (sx * 0.72, 2.2, 2.08), 0.025, m["steel_dark"], vertices=6)
        tube(f"RackPost{sx}", (sx * 0.72, 2.2, 2.08), (sx * 0.85, 2.2, bz + 0.55), 0.025, m["steel_dark"], vertices=6)
    for sx in (-1, 1):
        tube(f"LadderSide{sx}", (sx * 0.22, -0.5, 2.13), (sx * 0.22, 2.1, 2.13), 0.02, m["wood"], vertices=5)
    for k in range(7):
        tube(f"LadderRung{k}", (-0.22, -0.35 + k * 0.36, 2.13), (0.22, -0.35 + k * 0.36, 2.13), 0.014, m["wood"], vertices=4)
    cylinder("Beacon", (0.0, -0.55, 2.1), 0.08, 0.12, material("Beacon", (0.9, 0.45, 0.02), emission=(1.0, 0.5, 0.05),
                                                                 emission_strength=1.5), vertices=10)
    finalize()


def oil_truck():
    """Old cab-over truck carrying a rusty welded tank and spare drums, with a hand pump and hoses."""
    m = _unit_mats()
    _truck_chassis(m, -2.6, 3.0, (-1.9, 1.95))
    _cab_over(m, -3.05, -1.4, 0.95, 2.6, 1.1)
    plate("BedFloor", (0, 0.85, 1.15), (2.2, 4.3, 0.12), m["wood"], 0.01)
    for sx in (-1, 1):
        for k in range(4):
            tube(f"Stake{sx}{k}", (sx * 1.08, -1.1 + k * 1.3, 1.15), (sx * 1.08, -1.1 + k * 1.3, 1.9), 0.035, m["wood"],
                 vertices=6)
        tube(f"StakeRail{sx}", (sx * 1.08, -1.2, 1.85), (sx * 1.08, 2.95, 1.85), 0.03, m["wood"], vertices=6)
        box(f"TailLight{sx}", (sx * 0.95, 3.05, 0.9), (0.16, 0.03, 0.1), m["tail"])
    # tank: patched horizontal cylinder in saddles
    secs = [(-1.05, 1.95, 0.0, 0.0), (-1.03, 1.95, 0.5, 0.5), (-0.95, 1.95, 0.78, 0.74), (-0.85, 1.95, 0.84, 0.8),
            (2.05, 1.95, 0.84, 0.8), (2.15, 1.95, 0.78, 0.74), (2.23, 1.95, 0.5, 0.5), (2.25, 1.95, 0.0, 0.0)]
    loft("Tank", secs, m["rust"], ring=20, power=2.0)
    for k, y in enumerate((-0.3, 0.6, 1.5)):
        loft(f"TankSeam{k}", [(y - 0.03, 1.95, 0.855, 0.815), (y + 0.03, 1.95, 0.855, 0.815)], m["scrap"], ring=20, power=2.0)
    loft("TankBand", [(0.95, 1.95, 0.85, 0.81), (1.2, 1.95, 0.85, 0.81)], m["team"], ring=20, power=2.0, cap=False)
    for sx in (-1, 1):
        box(f"Patch{sx}", (sx * 0.84, 0.2, 1.75), (0.02, 0.4, 0.3), m["primer"])
        for k in range(2):
            plate(f"Saddle{sx}{k}", (sx * 0.5, -0.4 + k * 1.9, 1.3), (0.2, 0.22, 0.3), m["steel_dark"], 0.01)
    plate("StrapA", (0, -0.6, 1.95), (1.72, 0.06, 1.65), m["steel_dark"], 0.0)
    cylinder("Manhole", (0, 0.6, 2.77), 0.22, 0.1, m["scrap"], vertices=12)
    tube("Pipe", (0.3, 2.22, 1.6), (0.3, 2.55, 1.6), 0.05, m["steel"], vertices=8)
    cylinder("Tap", (0.3, 2.55, 1.6), 0.07, 0.1, m["red"], vertices=8, rotation=(HALF_PI, 0, 0))
    # hand pump and coiled hose, drums at the tail
    tube("PumpPipe", (-0.55, 2.45, 1.2), (-0.55, 2.45, 1.9), 0.04, m["steel"], vertices=6)
    tube("PumpHandle", (-0.55, 2.45, 1.9), (-0.25, 2.65, 2.0), 0.02, m["red"], vertices=5)
    tube("Hose", (-0.55, 2.5, 1.3), (-0.95, 2.8, 1.3), 0.05, m["rubber"], vertices=6)
    for k, x in enumerate((-0.6, 0.0, 0.6)):
        _drum(f"Drum{k}", (x, 2.65, 1.62), m, ["olive", "paint2", "rust"][k], r=0.27, h=0.85)
    tube("Exhaust", (1.0, -1.35, 1.0), (1.0, -1.35, 2.85), 0.06, m["rust"], vertices=8)
    finalize()


def quad_cannon():
    """Cab-over truck with scrap armour welded on, carrying a quadruple 23 mm anti-aircraft gun mount."""
    m = _unit_mats()
    _truck_chassis(m, -2.6, 3.1, (-1.9, 1.95), xw=1.0)
    _cab_over(m, -3.05, -1.4, 0.95, 2.6, 1.12, mat="paint2")
    # scrap armour on the cab: grille guard and door plates
    plate("GrilleArmour", (0, -3.18, 1.25), (1.9, 0.05, 0.5), m["scrap"], 0.01)
    for k in range(3):
        box(f"Slot{k}", (-0.5 + k * 0.5, -3.21, 1.3), (0.3, 0.01, 0.06), m["frame"])
    for sx in (-1, 1):
        p = plate(f"DoorArmour{sx}", (sx * 1.16, -2.35, 1.55), (0.04, 1.1, 0.7), m["scrap"], 0.01)
        turn(p, (0, 0, sx * 0.03))
        box(f"DoorArmourRust{sx}", (sx * 1.185, -2.2, 1.4), (0.01, 0.4, 0.25), m["rust"])
    # flat deck with welded steel sides
    plate("Deck", (0, 0.9, 1.15), (2.3, 4.2, 0.14), m["paint_dark"], 0.01)
    for sx in (-1, 1):
        plate(f"DeckSide{sx}", (sx * 1.13, 0.9, 1.5), (0.05, 4.2, 0.6), m["scrap"], 0.01)
        for k in range(5):
            box(f"DeckRib{sx}{k}", (sx * 1.165, -0.9 + k * 0.9, 1.5), (0.02, 0.06, 0.6), m["rust"] if k % 2 else m["primer"])
        box(f"TailLight{sx}", (sx * 0.95, 3.05, 0.9), (0.16, 0.03, 0.1), m["tail"])
        box(f"DeckMark{sx}", (sx * 1.18, 2.2, 1.6), (0.01, 0.7, 0.2), m["team"])
    plate("DeckBack", (0, 3.0, 1.5), (2.3, 0.05, 0.6), m["scrap"], 0.01)
    for k in range(2):
        plate(f"AmmoCrate{k}", (-0.6 + k * 1.2, 2.55, 1.38), (0.5, 0.5, 0.32), m["olive"], 0.02)
    # quad mount on a ring (moving part 'Turret')
    TY, TZ = 0.75, 1.35
    cylinder("MountRing", (0, TY, TZ - 0.05), 0.95, 0.1, m["steel_dark"], vertices=20)
    t = cylinder("Turret", (0, TY, TZ + 0.06), 0.85, 0.12, m["olive"], vertices=20)
    _pivot(t, (0, TY, TZ))
    parts = []
    parts.append(plate("Carriage", (0, TY + 0.15, TZ + 0.35), (1.0, 1.2, 0.45), m["olive"], 0.03))
    for sx in (-1, 1):
        parts.append(plate(f"Seat{sx}", (sx * 0.55, TY + 0.7, TZ + 0.55), (0.32, 0.3, 0.07), m["canvas"], 0.02))
        parts.append(plate(f"SeatBack{sx}", (sx * 0.55, TY + 0.86, TZ + 0.75), (0.32, 0.05, 0.32), m["canvas"], 0.02))
        parts.append(plate(f"Shield{sx}", (sx * 0.6, TY - 0.35, TZ + 0.75), (0.05, 0.9, 0.75), m["scrap"], 0.01))
        parts.append(box(f"ShieldMark{sx}", (sx * 0.63, TY - 0.35, TZ + 0.85), (0.02, 0.6, 0.18), m["team"]))
    elev = math.radians(30)
    gp = (0, TY - 0.05, TZ + 0.75)
    gun = [plate("Cradle", gp, (0.75, 1.0, 0.36), m["olive"], 0.02)]
    for k, (x, dz) in enumerate(((-0.22, 0.1), (0.22, 0.1), (-0.22, -0.12), (0.22, -0.12))):
        z = gp[2] + dz
        gun.append(plate(f"Receiver{k}", (x, TY - 0.2, z), (0.14, 0.85, 0.16), m["steel_dark"], 0.01))
        gun.append(tube(f"Barrel{k}", (x, TY - 0.6, z), (x, TY - 2.3, z), 0.032, m["steel_dark"], vertices=8))
        gun.append(tube(f"Jacket{k}", (x, TY - 0.6, z), (x, TY - 1.1, z), 0.055, m["olive"], vertices=10))
        gun.append(tube(f"FlashHider{k}", (x, TY - 2.3, z), (x, TY - 2.48, z), 0.045, m["steel_dark"], vertices=8))
    for sx in (-1, 1):
        gun.append(plate(f"Mag{sx}", (sx * 0.47, TY - 0.15, gp[2]), (0.18, 0.45, 0.38), m["olive"], 0.015))
    for o in gun:
        turn(o, (-elev, 0, 0), gp)
    parts += gun
    parts.append(tube("SightPost", (0.35, TY + 0.2, TZ + 0.55), (0.35, TY + 0.2, TZ + 1.25), 0.03, m["steel_dark"], vertices=6))
    parts.append(plate("Sight", (0.35, TY + 0.1, TZ + 1.3), (0.12, 0.3, 0.14), m["steel_dark"], 0.01))
    for p in parts:
        parent(p, t)
    mz = Vector((0, TY - 2.5, gp[2] - 0.01)) - Vector(gp)
    mz.rotate(Euler((-elev, 0, 0)))
    mz += Vector(gp)
    empty("Muzzle", tuple(mz), t)
    tube("Exhaust", (1.05, -1.35, 1.0), (1.05, -1.35, 2.85), 0.06, m["rust"], vertices=8)
    finalize(keep=("Turret",))


# =========================================================================== building parts

def _mud_block(name, x0, x1, y0, y1, z0, z1, m, mat="adobe"):
    """Mud-brick (or plastered) block with a darker splash plinth and a soft rounded parapet."""
    top_prism(name, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, m[mat], 0.1)
    top_prism(name + "Plinth", [(x0 - 0.04, y0 - 0.04), (x1 + 0.04, y0 - 0.04), (x1 + 0.04, y1 + 0.04), (x0 - 0.04, y1 + 0.04)],
              z0, z0 + 0.45, m["adobe_dark"], 0.06)
    t = 0.25
    for k, (a, b, c, d) in enumerate(((x0, x1, y0, y0 + t), (x0, x1, y1 - t, y1), (x0, x0 + t, y0, y1), (x1 - t, x1, y0, y1))):
        plate(f"{name}Parapet{k}", ((a + b) / 2, (c + d) / 2, z1 + 0.22), (b - a, d - c, 0.45), m[mat], 0.09)
    plate(name + "RoofMud", ((x0 + x1) / 2, (y0 + y1) / 2, z1 + 0.02), (x1 - x0 - 0.2, y1 - y0 - 0.2, 0.04), m["adobe_dark"], 0.0)


def _beams(prefix, x0, x1, y, z, n, m, facing=-1, axis="x"):
    """Ends of the timber roof beams poking out of a mud wall."""
    for i in range(n):
        t = x0 + (i + 0.5) * (x1 - x0) / n
        if axis == "x":
            tube(f"{prefix}{i}", (t, y, z), (t, y + facing * 0.35, z), 0.09, m["wood"], vertices=6)
        else:
            tube(f"{prefix}{i}", (y, t, z), (y + facing * 0.35, t, z), 0.09, m["wood"], vertices=6)


def _win(prefix, x, y, z, m, w=0.7, h=0.8, facing=-1, axis="x", shutters=True):
    """Small deep window in a mud wall: dark recess, timber frame and lintel, open shutters."""
    f = facing
    if axis == "x":
        box(prefix, (x, y + f * 0.02, z), (w, 0.06, h), m["glass"])
        plate(prefix + "Lintel", (x, y + f * 0.06, z + h / 2 + 0.08), (w + 0.35, 0.14, 0.14), m["wood"], 0.01)
        plate(prefix + "Sill", (x, y + f * 0.06, z - h / 2 - 0.05), (w + 0.1, 0.14, 0.08), m["wood"], 0.01)
        box(prefix + "Bar", (x, y + f * 0.05, z), (0.04, 0.04, h), m["frame"])
        if shutters:
            for s in (-1, 1):
                sh = plate(f"{prefix}Shutter{s}", (x + s * (w / 2 + w / 4 + 0.03), y + f * 0.1, z), (w / 2, 0.04, h), m["door"], 0.005)
                turn(sh, (0, 0, s * f * 0.5), (x + s * (w / 2 + 0.02), y + f * 0.05, z))
    else:
        box(prefix, (y + f * 0.02, x, z), (0.06, w, h), m["glass"])
        plate(prefix + "Lintel", (y + f * 0.06, x, z + h / 2 + 0.08), (0.14, w + 0.35, 0.14), m["wood"], 0.01)
        plate(prefix + "Sill", (y + f * 0.06, x, z - h / 2 - 0.05), (0.14, w + 0.1, 0.08), m["wood"], 0.01)
        box(prefix + "Bar", (y + f * 0.05, x, z), (0.04, 0.04, h), m["frame"])


def _arch_door(prefix, x, y, z, w, h, m, facing=-1, leaf=True):
    """Arched doorway in a mud wall facing -Y: dark opening with a round head, timber frame, painted door leaf."""
    f = facing
    box(prefix + "Opening", (x, y + f * 0.02, z + (h - w / 2) / 2), (w, 0.06, h - w / 2), m["shadow"])
    cylinder(prefix + "Head", (x, y + f * 0.02, z + h - w / 2), w / 2, 0.06, m["shadow"], vertices=14, rotation=(HALF_PI, 0, 0))
    for s in (-1, 1):
        plate(f"{prefix}Jamb{s}", (x + s * (w / 2 + 0.06), y + f * 0.05, z + (h - w / 2) / 2), (0.12, 0.1, h - w / 2), m["wood"], 0.01)
    if leaf:
        d = plate(prefix + "Leaf", (x - w / 4, y + f * 0.07, z + (h - w / 2) / 2), (w / 2 - 0.04, 0.05, h - w / 2 - 0.05),
                  m["door"], 0.005)
        for k in range(3):
            box(f"{prefix}Strap{k}", (x - w / 4, y + f * 0.1, z + 0.3 + k * (h - w / 2 - 0.5) / 2), (w / 2 - 0.1, 0.02, 0.05),
                m["frame"])
        return d


def _tin_roof(name, x0, x1, y0, y1, z0, z1, m, mat="tin", ribs=True, axis="y"):
    """Corrugated sheet roof sloping from z0 at y0 to z1 at y1 (axis y), with ribs running down the slope."""
    d = (y1 - y0) if axis == "y" else (x1 - x0)
    L = math.hypot(d, z1 - z0)
    ang = math.copysign(math.atan2(z1 - z0, abs(d)), d)
    cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    if axis == "y":
        r = plate(name, (cx, cy, cz), (abs(x1 - x0), L, 0.04), m[mat], 0.0)
        turn(r, (ang, 0, 0), (cx, cy, cz))
        if ribs:
            n = int(abs(x1 - x0) / 0.3)
            for i in range(n):
                rb = box(f"{name}Rib{i}", (x0 + (i + 0.5) * (x1 - x0) / n, cy, cz + 0.03), (0.05, L, 0.03), m[mat])
                turn(rb, (ang, 0, 0), (cx, cy, cz))
    else:
        r = plate(name, (cx, cy, cz), (L, abs(y1 - y0), 0.04), m[mat], 0.0)
        turn(r, (0, -ang, 0), (cx, cy, cz))
        if ribs:
            n = int(abs(y1 - y0) / 0.3)
            for i in range(n):
                rb = box(f"{name}Rib{i}", (cx, y0 + (i + 0.5) * (y1 - y0) / n, cz + 0.03), (L, 0.05, 0.03), m[mat])
                turn(rb, (0, -ang, 0), (cx, cy, cz))
    return r


def _tin_wall(prefix, x0, x1, y, z0, z1, m, facing=-1, axis="x", mats=("tin", "tin_grey")):
    """Patchwork corrugated wall: sheets of mismatched rusty and galvanised tin with vertical ribs."""
    L = x1 - x0
    n = max(1, int(L / 1.1))
    for s in range(n):
        a = x0 + s * L / n
        b = a + L / n
        mat = m[mats[(s * 7 + 3) % 5 % 2]]
        top = z1 - (0.12 if s % 3 == 1 else 0.0)
        if axis == "x":
            plate(f"{prefix}Sheet{s}", ((a + b) / 2, y, (z0 + top) / 2), (b - a + 0.04, 0.04, top - z0), mat, 0.0)
        else:
            plate(f"{prefix}Sheet{s}", (y, (a + b) / 2, (z0 + top) / 2), (0.04, b - a + 0.04, top - z0), mat, 0.0)
        for i in range(3):
            t = a + (i + 0.5) * (b - a) / 3
            if axis == "x":
                box(f"{prefix}Rib{s}_{i}", (t, y + facing * 0.03, (z0 + top) / 2), (0.05, 0.03, top - z0), mat)
            else:
                box(f"{prefix}Rib{s}_{i}", (y + facing * 0.03, t, (z0 + top) / 2), (0.03, 0.05, top - z0), mat)


def _crate(name, loc, size, m, mat="wood_light", yaw=0.0):
    x, y, z = loc
    c = plate(name, (x, y, z + size[2] / 2), size, m[mat], 0.02)
    b = box(name + "Band", (x, y, z + size[2] / 2), (size[0] + 0.02, 0.06, size[2] + 0.02), m["wood"])
    if yaw:
        turn(c, (0, 0, yaw), (x, y, z))
        turn(b, (0, 0, yaw), (x, y, z))
    return c


def _tyres(prefix, x, y, z, n, m, r=0.38):
    for k in range(n):
        tube(f"{prefix}{k}", (x + (k % 2) * 0.05, y, z + k * 0.24), (x + (k % 2) * 0.05, y, z + k * 0.24 + 0.22), r, m["rubber"],
             vertices=14, cap_bevel=0.04)


def _poly_tank(name, x, y, z, m, r=0.55, h=1.1):
    """Black plastic rooftop water tank."""
    cylinder(name, (x, y, z + h / 2), r, h, m["frame"], vertices=16)
    cylinder(name + "Lid", (x, y, z + h + 0.04), r * 0.4, 0.08, m["frame"], vertices=12)
    for k in range(3):
        cylinder(f"{name}Rib{k}", (x, y, z + 0.2 + k * h * 0.33), r + 0.015, 0.05, m["frame"], vertices=16)


def _post(name, x, y, z0, z1, m):
    return tube(name, (x, y, z0), (x, y, z1), 0.07, m["wood"], vertices=6)


def _rag_wall(prefix, a, b, m, h=1.4):
    """Timber posts with a canvas screen between them."""
    ax, ay = a
    bx, by = b
    L = math.hypot(bx - ax, by - ay)
    n = max(1, int(L / 1.6))
    ang = math.atan2(by - ay, bx - ax)
    for i in range(n + 1):
        t = i / n
        _post(f"{prefix}Post{i}", ax + (bx - ax) * t, ay + (by - ay) * t, 0.2, h + 0.15, m)
    s = plate(prefix + "Cloth", ((ax + bx) / 2, (ay + by) / 2, 0.3 + h / 2), (L, 0.03, h - 0.2), m["canvas"], 0.0)
    turn(s, (0, 0, ang))


# =========================================================================== buildings

def hq():
    """Command compound: two-storey mud-brick house with timber beams, a walled courtyard with a steel gate,
    rooftop water tanks, a generator, sandbagged firing posts and a radio mast with a turning dish."""
    m = _bld_mats()
    z = _slab(12, 12, m)
    # main house (back), upper storey (back left)
    X0, X1, Y0, Y1 = -4.6, 4.6, 0.4, 5.2
    _mud_block("House", X0, X1, Y0, Y1, z, z + 3.4, m)
    _beams("BeamF", X0 + 0.3, X1 - 0.3, Y0, z + 3.15, 9, m)
    UX0, UX1, UY0, UY1 = -4.3, 0.6, 1.6, 4.9
    _mud_block("Upper", UX0, UX1, UY0, UY1, z + 3.4, z + 6.2, m, mat="plaster")
    _beams("BeamU", UX0 + 0.3, UX1 - 0.3, UY0, z + 5.95, 5, m)
    for k, x in enumerate((-3.2, -1.9, 1.6, 3.4)):
        _win(f"WinG{k}", x, Y0, z + 1.6, m)
    for k, x in enumerate((-3.0, -0.8)):
        _win(f"WinU{k}", x, UY0, z + 4.7, m)
    _arch_door("Door", -0.2, Y0, z, 1.4, 2.6, m)
    # first-floor terrace: timber canopy over the right roof, reached by an outside stair
    for k, (x, y) in enumerate(((1.2, 1.0), (4.2, 1.0), (1.2, 4.6), (4.2, 4.6))):
        _post(f"TerracePost{k}", x, y, z + 3.4, z + 5.6, m)
    plate("TerraceShade", (2.7, 2.8, z + 5.65), (3.4, 4.0, 0.06), m["tarp"], 0.0)
    for k in range(5):
        tube(f"ShadeBeam{k}", (1.0, 1.0 + k * 0.9, z + 5.6), (4.4, 1.0 + k * 0.9, z + 5.6), 0.05, m["wood"], vertices=5)
    for k in range(9):
        hh = 0.38 + k * 0.36
        plate(f"Stair{k}", (X1 + 0.45, Y0 + 0.5 + k * 0.42, z + hh / 2), (0.8, 0.42, hh), m["adobe"], 0.03)
    # rooftop clutter
    _poly_tank("WaterTank", -3.4, 4.0, z + 6.2, m)
    _poly_tank("WaterTank2", 3.6, 4.4, z + 3.4, m, r=0.45, h=0.9)
    dish("SatDish", (-0.4, 4.3, z + 6.75), 0.45, 0.12, m["white"], tilt=(-0.9, 0, 0.4))
    tube("SatDishPost", (-0.4, 4.45, z + 6.2), (-0.4, 4.4, z + 6.7), 0.03, m["steel"], vertices=5)
    tube("Chimney", (-1.0, 4.6, z + 6.2), (-1.0, 4.6, z + 7.0), 0.1, m["rust"], vertices=8)
    # banner hanging off the upper storey and carpets drying on the parapet
    plate("Banner", (-2.0, UY0 - 0.06, z + 4.4), (1.6, 0.04, 2.6), m["team"], 0.005)
    plate("BannerRod", (-2.0, UY0 - 0.12, z + 5.7), (1.8, 0.05, 0.05), m["wood"], 0.0)
    for k, (x, mat) in enumerate(((2.0, "carpet"), (3.6, "team"))):
        plate(f"Carpet{k}", (x, Y0 - 0.08, z + 3.2), (1.2, 0.03, 1.0), m[mat], 0.0)
    # courtyard wall with a steel gate (front)
    WY = -5.4
    for k, (a, b) in enumerate(((-5.8, -1.6), (1.6, 5.8))):
        plate(f"Wall{k}", ((a + b) / 2, WY, z + 1.1), (b - a, 0.4, 2.2), m["adobe"], 0.08)
        plate(f"WallCap{k}", ((a + b) / 2, WY, z + 2.25), (b - a + 0.05, 0.46, 0.1), m["adobe_dark"], 0.03)
    for sx in (-1, 1):
        plate(f"WallSide{sx}", (sx * 5.8, (WY + 0.4) / 2 - 0.2, z + 1.1), (0.4, abs(WY) + 0.4, 2.2), m["adobe"], 0.08)
        plate(f"GatePier{sx}", (sx * 1.75, WY, z + 1.4), (0.55, 0.6, 2.8), m["plaster"], 0.06)
        cone(f"PierCap{sx}", (sx * 1.75, WY, z + 2.95), 0.38, 0.05, 0.3, m["adobe_dark"], vertices=4,
             rotation=(0, 0, math.pi / 4))
        g = plate(f"Gate{sx}", (sx * 0.75, WY - 0.25, z + 1.1), (1.4, 0.05, 2.0), m["door"], 0.005)
        turn(g, (0, 0, sx * 0.35), (sx * 1.45, WY - 0.25, z + 1.1))
        rb = box(f"GateRib{sx}", (sx * 0.75, WY - 0.29, z + 1.1), (1.3, 0.03, 0.08), m["frame"])
        turn(rb, (0, 0, sx * 0.35), (sx * 1.45, WY - 0.25, z + 1.1))
    plate("GateMark", (0, WY - 0.33, z + 2.6), (2.6, 0.04, 0.35), m["team"], 0.0)
    tube("GateBeam", (-1.75, WY - 0.3, z + 2.45), (1.75, WY - 0.3, z + 2.45), 0.08, m["wood"], vertices=6)
    # sandbagged positions at the wall corners, generator and fuel in the yard
    for k, (cx, cy) in enumerate(((-4.6, -4.4), (4.6, -4.4))):
        for a in range(4):
            ang = a * math.pi / 2 + math.pi / 4
            _sandbags(f"Pos{k}{a}", (cx + math.cos(ang) * 0.7, cy + math.sin(ang) * 0.7),
                      (cx + math.cos(ang + HALF_PI) * 0.7, cy + math.sin(ang + HALF_PI) * 0.7), m, layers=2)
    plate("Generator", (-3.6, -1.2, z + 0.45), (1.4, 0.8, 0.9), m["olive"], 0.04)
    tube("GenExhaust", (-3.0, -1.2, z + 0.9), (-3.0, -1.2, z + 1.8), 0.05, m["rust"], vertices=6)
    for k in range(3):
        _drum(f"Fuel{k}", (-4.9 + (k % 2) * 0.62, -2.6 + (k // 2) * 0.62, z + 0.45), m, ["rust", "olive", "team"][k])
    _crate("Crate0", (3.4, -1.4, z), (1.0, 0.7, 0.6), m)
    _crate("Crate1", (3.5, -1.3, z + 0.6), (0.8, 0.6, 0.5), m, "olive", yaw=0.3)
    # radio mast with a turning dish (moving part 'Radar')
    mx, my = 3.0, 3.4
    tube("Mast", (mx, my, z + 3.4), (mx, my, z + 9.4), 0.08, m["steel"], vertices=6)
    for k in range(3):
        a = k * 2 * math.pi / 3
        tube(f"MastGuy{k}", (mx, my, z + 8.0), (mx + math.cos(a) * 1.4, my + math.sin(a) * 1.4, z + 3.5), 0.01, m["steel"],
             vertices=4)
    radar = cylinder("Radar", (mx, my, z + 8.6), 0.07, 0.25, m["steel_dark"], vertices=8)
    _pivot(radar, (mx, my, z + 8.6))
    rd = dish("RadarDish", (mx, my - 0.35, z + 8.75), 0.6, 0.18, m["white"], tilt=(-1.25, 0, 0))
    parent(rd, radar)
    rf = tube("RadarFeed", (mx, my - 0.4, z + 8.75), (mx, my - 0.85, z + 8.9), 0.015, m["steel"], vertices=4)
    parent(rf, radar)
    _flag(-5.2, -4.4, z + 2.2, m, 4.0)
    empty("Exit", (0, -6.6, 0))
    finalize(keep=("Radar",))


def barracks():
    """Militia camp: canvas ridge tents, a mud-brick guard hut with a tin roof, a shooting range and a fire barrel."""
    m = _bld_mats()
    z = _slab(10, 8, m)
    # two ridge tents
    for i, x in enumerate((-2.9, 0.3)):
        y0, y1, w, h = -0.6, 3.6, 2.8, 2.3
        side = [(x - w / 2, z), (x + w / 2, z), (x + w / 2, z + 0.5), (x, z + h), (x - w / 2, z + 0.5)]
        # tent body extruded along Y: build the end profile in (x, z) and turn it
        o = side_prism(f"Tent{i}", [(px - x, pz) for px, pz in side], y0, y1, m["canvas"] if i == 0 else m["tarp"], 0.02)
        turn(o, (0, 0, HALF_PI), (0, 0, 0))
        o.data.transform(Matrix.Translation((x, 0, 0)))
        box(f"TentDoor{i}", (x, y0 - 0.01, z + 0.8), (0.9, 0.02, 1.4), m["shadow"])
        f = plate(f"TentFlap{i}", (x - 0.55, y0 - 0.25, z + 0.8), (0.5, 0.03, 1.5), m["canvas"], 0.0)
        turn(f, (0, 0, 0.9), (x - 0.45, y0, z))
        tube(f"Ridge{i}", (x, y0 - 0.2, z + h + 0.02), (x, y1 + 0.2, z + h + 0.02), 0.04, m["wood"], vertices=5)
        for y in (y0 - 0.2, y1 + 0.2):
            _post(f"TentPole{i}{y}", x, y, z, z + h + 0.1, m)
        for sx in (-1, 1):
            for k, y in enumerate((y0 + 0.5, y1 - 0.5)):
                tube(f"GuyRope{i}{sx}{k}", (x + sx * w / 2, y, z + 0.5), (x + sx * (w / 2 + 0.6), y, z), 0.01, m["wood"], vertices=3)
    for i, x in enumerate((-2.9, 0.3)):
        mk = plate(f"TentPatch{i}", (x + 0.72, 1.5, z + 1.43), (0.7, 1.4, 0.03), m["team"], 0.0)
        turn(mk, (0, 0.91, 0))
    # guard hut (right) with a lean-to tin roof
    _mud_block("Hut", 2.4, 4.7, -0.2, 3.6, z, z + 2.5, m)
    _tin_roof("HutRoof", 2.2, 4.9, -0.5, 3.8, z + 2.75, z + 3.1, m, axis="y")
    _arch_door("HutDoor", 3.55, -0.2, z, 0.9, 2.0, m)
    _win("HutWin", 1.8, 4.7, z + 1.5, m, w=0.6, h=0.6, facing=1, axis="y", shutters=False)
    plate("HutMark", (3.55, -0.26, z + 2.25), (2.0, 0.04, 0.3), m["team"], 0.0)
    _sandbags("HutBags", (2.2, -1.0), (4.9, -1.0), m, layers=3)
    # shooting range: targets on posts and a sandbag berm
    for i in range(3):
        x = -4.0 + i * 1.4
        _post(f"TargetPost{i}", x, -3.3, z, z + 1.3, m)
        plate(f"Target{i}", (x, -3.35, z + 1.1), (0.6, 0.04, 0.8), m["white"], 0.0)
        cylinder(f"Bull{i}", (x, -3.38, z + 1.15), 0.12, 0.02, m["red"], vertices=12, rotation=(HALF_PI, 0, 0))
    _sandbags("Berm", (-4.8, -3.75), (-0.8, -3.75), m, layers=2)
    # fire barrel, benches, crates of ammunition, rifles on a rack
    _drum("FireBarrel", (1.4, -2.2, z + 0.45), m, "rust")
    sphere("FireGlow", (1.4, -2.2, z + 0.92), 0.22, m["fire"], segments=8, scale=(1, 1, 0.5))
    for k, (x, y) in enumerate(((0.4, -2.3), (2.4, -2.1))):
        plate(f"Bench{k}", (x, y, z + 0.4), (0.35, 1.2, 0.08), m["wood_light"], 0.01)
        for s in (-1, 1):
            plate(f"BenchLeg{k}{s}", (x, y + s * 0.5, z + 0.2), (0.3, 0.06, 0.4), m["wood"], 0.0)
    for k in range(3):
        _crate(f"Ammo{k}", (3.9 + (k % 2) * 0.1, -2.6 + (k % 2) * 0.75, z + (k // 2) * 0.5), (0.8, 0.5, 0.5), m, "olive")
    plate("RifleRack", (-4.4, 1.0, z + 0.9), (0.12, 1.6, 0.08), m["wood"], 0.0)
    for k in range(5):
        r = tube(f"Rifle{k}", (-4.35, 0.4 + k * 0.3, z + 0.2), (-4.25, 0.45 + k * 0.3, z + 1.25), 0.025, m["steel_dark"], vertices=4)
    _flag(-4.6, 3.5, z, m, 5.0)
    _rag_wall("Screen", (-4.8, 3.9), (-1.2, 3.9), m)
    empty("Exit", (-0.5, -4.6, 0))
    finalize()


def refinery():
    """Improvised oil field: a pump jack over the well, crude-still drums over fire pits, rusty storage tanks,
    a burning flare stack, a mud-brick pump house and a loading dock for oil trucks."""
    m = _bld_mats()
    z = _slab(12, 10, m)
    # pump jack (moving part 'Rocker0' pivots at the samson post top)
    PX, PY, PZ = 0.0, -0.2, z + 2.3
    box("WellPad", (PX, PY, z + 0.05), (1.2, 4.4, 0.1), m["concrete_dark"])
    for sx in (-1, 1):
        tube(f"SamsonLeg{sx}F", (PX + sx * 0.45, PY - 0.6, z), (PX + sx * 0.08, PY, PZ - 0.05), 0.07, m["steel_dark"], vertices=6)
        tube(f"SamsonLeg{sx}B", (PX + sx * 0.45, PY + 0.6, z), (PX + sx * 0.08, PY, PZ - 0.05), 0.07, m["steel_dark"], vertices=6)
    plate("GearBox", (PX, PY + 1.55, z + 0.5), (0.7, 0.8, 0.8), m["olive"], 0.03)
    for sx in (-1, 1):
        cylinder(f"Crank{sx}", (PX + sx * 0.42, PY + 1.55, z + 0.6), 0.35, 0.08, m["rust"], vertices=14, rotation=(0, HALF_PI, 0))
    plate("Motor", (PX, PY + 2.15, z + 0.3), (0.5, 0.5, 0.45), m["tin_grey"], 0.02)
    tube("WellHead", (PX, PY - 1.85, z), (PX, PY - 1.85, z + 0.8), 0.1, m["steel"], vertices=8)
    cylinder("WellValve", (PX, PY - 1.85, z + 0.55), 0.16, 0.1, m["red"], vertices=8)
    beam = plate("Rocker0", (PX, PY - 0.1, PZ + 0.12), (0.24, 3.3, 0.28), m["rust"], 0.01)
    parts = [plate("HorseHead", (PX, PY - 1.85, PZ - 0.05), (0.3, 0.35, 0.85), m["rust"], 0.02)]
    parts.append(tube("Bridle", (PX, PY - 2.02, PZ - 0.4), (PX, PY - 1.85, z + 0.85), 0.012, m["steel"], vertices=4))
    parts.append(tube("Pitman", (PX + 0.15, PY + 1.4, PZ), (PX + 0.42, PY + 1.55, z + 0.8), 0.04, m["steel_dark"], vertices=5))
    parts.append(plate("BeamMark", (PX, PY - 0.6, PZ + 0.27), (0.25, 1.0, 0.02), m["team"], 0.0))
    for p in parts:
        parent(p, beam)
    _pivot(beam, (PX, PY, PZ))
    # storage tanks (left), patched and rusty, with a team band
    for i, y in enumerate((-1.6, 1.4)):
        x = -3.9
        cylinder(f"Tank{i}", (x, y, z + 1.4), 1.25, 2.8, m["rust"] if i else m["tin_grey"], vertices=18)
        cone(f"TankRoof{i}", (x, y, z + 2.95), 1.27, 0.2, 0.3, m["rust"], vertices=18)
        cylinder(f"TankBand{i}", (x, y, z + 2.0), 1.27, 0.35, m["team"], vertices=18)
        box(f"TankPatch{i}", (x + 1.25, y - 0.3, z + 0.9), (0.03, 0.6, 0.5), m["tin"] if i == 0 else m["tin_grey"])
        tube(f"TankPipe{i}", (x + 1.0, y, z + 0.3), (-1.0, y, z + 0.3), 0.08, m["steel"], vertices=8)
        ladder(f"TankLadder{i}", (x, y - 1.3, z), 2.85, m["steel"])
    tube("Manifold", (-1.0, -1.7, z + 0.3), (-1.0, 2.75, z + 0.3), 0.09, m["steel"], vertices=8)
    for k, y in enumerate((-1.6, 1.4)):
        cylinder(f"ManValve{k}", (-1.0, y, z + 0.5), 0.13, 0.08, m["red"], vertices=8)
    # crude stills: drums lying over fire pits (back right)
    for k in range(3):
        x = 0.9 + k * 1.1
        _drum(f"Still{k}", (x, 3.6, z + 0.85), m, "rust", r=0.4, h=1.1, axis="y")
        for s in (-1, 1):
            plate(f"StillStand{k}{s}", (x + s * 0.32, 3.6, z + 0.25), (0.08, 0.8, 0.5), m["steel_dark"], 0.0)
        sphere(f"Embers{k}", (x, 3.6, z + 0.25), 0.25, m["fire"], segments=8, scale=(1, 1.4, 0.4))
        tube(f"StillPipe{k}", (x, 3.25, z + 1.25), (x, 2.4, z + 1.6), 0.04, m["steel"], vertices=5)
    tube("StillManifold", (0.8, 2.4, z + 1.6), (3.3, 2.4, z + 1.6), 0.05, m["steel"], vertices=6)
    # flare stack
    tube("FlareStack", (5.3, 4.3, z), (5.3, 4.3, z + 5.2), 0.12, m["rust"], vertices=8)
    for k in range(3):
        a = k * 2 * math.pi / 3 + 0.4
        tube(f"FlareGuy{k}", (5.3, 4.3, z + 4.0), (5.3 + math.cos(a) * 0.9, 4.3 + math.sin(a) * 0.6, z), 0.01, m["steel"],
             vertices=3)
    cone("FlareFlame", (5.3, 4.3, z + 5.6), 0.22, 0.02, 0.8, m["fire"], vertices=8)
    # pump house (right) with a tin roof
    _mud_block("PumpHouse", 4.0, 5.8, -0.2, 2.8, z, z + 2.4, m, mat="plaster")
    _tin_roof("PumpRoof", 3.8, 6.0, -0.4, 3.0, z + 2.9, z + 2.6, m, axis="y")
    _arch_door("PumpDoor", 4.9, -0.2, z, 0.9, 2.0, m)
    tube("PumpPipe", (4.0, 2.7, z + 0.3), (-1.0, 2.7, z + 0.3), 0.07, m["steel"], vertices=8)
    # loading dock: gantry with a hose over the truck bay
    box("DockPad", (2.6, -2.4, z + 0.03), (3.6, 4.0, 0.06), m["concrete_dark"])
    for sx in (-1, 1):
        tube(f"Gantry{sx}", (2.6 + sx * 1.6, -0.6, z), (2.6 + sx * 1.6, -0.6, z + 3.4), 0.08, m["steel_dark"], vertices=6)
    tube("GantryTop", (1.0, -0.6, z + 3.4), (4.2, -0.6, z + 3.4), 0.08, m["steel_dark"], vertices=6)
    tube("FillArm", (2.6, -0.6, z + 3.4), (2.6, -2.2, z + 2.9), 0.06, m["steel"], vertices=6)
    tube("FillHose", (2.6, -2.2, z + 2.9), (2.6, -2.3, z + 2.0), 0.05, m["rubber"], vertices=6)
    plate("DockMark", (2.6, -0.65, z + 3.15), (2.4, 0.04, 0.3), m["team"], 0.0)
    for k in range(4):
        _drum(f"Barrel{k}", (5.4 - (k % 2) * 0.62, -3.4 + (k // 2) * 0.62, z + 0.45), m, ["olive", "rust", "team", "rust"][k])
    _sandbags("Bags", (-5.8, -4.7), (-1.8, -4.7), m, layers=2)
    empty("Dock", (2.6, -2.4, 0))
    empty("Exit", (2.6, -5.8, 0))
    finalize()


def bpy_obj(name):
    import bpy
    return bpy.data.objects[name]


def war_factory():
    """Scrapyard workshop: steel-framed shed of patchwork corrugated tin with an open front, a car on a lift,
    a chain hoist rail, welding gear, scrap and tyre piles."""
    m = _bld_mats()
    z = _slab(14, 12, m)
    X0, X1, Y0, Y1 = -5.8, 5.8, -3.6, 5.4
    H = 4.6
    # frame: posts and trusses
    for k in range(5):
        y = Y0 + k * (Y1 - Y0) / 4
        for sx in (-1, 1):
            plate(f"Post{k}{sx}", (sx * X1, y, z + H / 2), (0.22, 0.22, H), m["steel_dark"], 0.01)
        tube(f"TrussL{k}", (X0, y, z + H), (0, y, z + H + 1.4), 0.07, m["steel_dark"], vertices=6)
        tube(f"TrussR{k}", (0, y, z + H + 1.4), (X1, y, z + H), 0.07, m["steel_dark"], vertices=6)
        tube(f"TrussTie{k}", (X0, y, z + H), (X1, y, z + H), 0.05, m["steel_dark"], vertices=5)
    # walls: patchwork tin on the sides and back, mud-brick lower course
    for sx in (-1, 1):
        plate(f"Plinth{sx}", (sx * (X1 + 0.05), (Y0 + Y1) / 2, z + 0.6), (0.4, Y1 - Y0, 1.2), m["adobe"], 0.05)
        _tin_wall(f"Side{sx}", Y0, Y1, sx * (X1 + 0.08), z + 1.2, z + H, m, facing=sx, axis="y")
    plate("BackPlinth", (0, Y1 + 0.05, z + 0.6), (X1 - X0, 0.4, 1.2), m["adobe"], 0.05)
    _tin_wall("Back", X0, X1, Y1 + 0.08, z + 1.2, z + H, m, facing=1)
    _tin_roof("RoofL", X0 - 0.3, 0.05, Y0 - 0.5, Y1 + 0.3, z + H - 0.1, z + H + 1.5, m, axis="x")
    _tin_roof("RoofR", X1 + 0.3, -0.05, Y0 - 0.5, Y1 + 0.3, z + H - 0.1, z + H + 1.5, m, mat="tin_grey", axis="x")
    for k in range(3):
        px = -3.5 + k * 3.2
        rp = box(f"RoofPatch{k}", (px, 0.5 + k, z + H - 0.1 + 1.6 * (6.1 - abs(px)) / 6.15 + 0.07), (1.0, 1.2, 0.02),
                 m["tin_grey"] if k != 1 else m["tin"])
        turn(rp, (0, math.copysign(math.atan2(1.6, 6.15), px), 0))
    plate("Floor", (0, (Y0 + Y1) / 2, z + 0.04), (X1 - X0, Y1 - Y0, 0.08), m["concrete_dark"], 0.0)
    plate("Sign", (0, Y0 - 0.15, z + H + 0.5), (5.0, 0.06, 0.9), m["team"], 0.01)
    plate("SignFrame", (0, Y0 - 0.12, z + H + 0.5), (5.2, 0.04, 1.05), m["wood"], 0.0)
    # car lift with a stripped car body (moving part 'Piston0')
    LX, LY = -2.5, 2.0
    for sx in (-1, 1):
        plate(f"LiftPost{sx}", (LX + sx * 1.25, LY, z + 1.6), (0.25, 0.3, 3.2), m["red"], 0.01)
    car = plate("Piston0", (LX, LY, z + 0.85), (1.5, 3.4, 0.12), m["steel_dark"], 0.01)
    cparts = [side_prism("CarBody", [(LY - 1.7, z + 0.95), (LY + 1.6, z + 0.95), (LY + 1.6, z + 1.45), (LY + 0.6, z + 1.5),
                                     (LY + 0.3, z + 2.0), (LY - 0.6, z + 2.0), (LY - 0.9, z + 1.5), (LY - 1.7, z + 1.4)],
                         LX - 0.8, LX + 0.8, m["olive"], 0.04)]
    cparts.append(box("CarGlass", (LX, LY - 0.78, z + 1.75), (1.4, 0.03, 0.4), m["glass"]))
    cparts.append(box("CarRust", (LX - 0.81, LY + 0.9, z + 1.2), (0.01, 0.8, 0.3), m["rust"]))
    for sy in (-1, 1):
        for sx in (-1, 1):
            cparts.append(cylinder(f"CarHub{sy}{sx}", (LX + sx * 0.72, LY + sy * 1.05, z + 0.95), 0.18, 0.12, m["steel_dark"],
                                   vertices=10, rotation=(0, HALF_PI, 0)))
    for p in cparts:
        parent(p, car)
    # hoist rail and chain block over the right bay with an engine hanging
    tube("HoistRail", (2.5, Y0 + 0.3, z + H - 0.2), (2.5, Y1 - 0.3, z + H - 0.2), 0.08, m["steel_dark"], vertices=6)
    plate("Trolley", (2.5, 0.6, z + H - 0.35), (0.3, 0.4, 0.2), m["red"], 0.01)
    tube("HoistChain", (2.5, 0.6, z + H - 0.4), (2.5, 0.6, z + 1.6), 0.015, m["steel"], vertices=4)
    plate("Engine", (2.5, 0.6, z + 1.3), (0.7, 0.9, 0.6), m["steel_dark"], 0.04)
    # workbench, welding, oxy bottles, scrap and tyres
    plate("Bench", (5.0, 3.2, z + 0.9), (0.9, 2.6, 0.08), m["wood"], 0.01)
    for sy in (-1, 1):
        plate(f"BenchLeg{sy}", (5.0, 3.2 + sy * 1.2, z + 0.45), (0.8, 0.08, 0.9), m["steel_dark"], 0.0)
    plate("Vice", (5.0, 2.4, z + 1.05), (0.2, 0.3, 0.2), m["olive"], 0.01)
    for k in range(3):
        tube(f"Bottle{k}", (5.3, 0.9 + k * 0.32, z), (5.3, 0.9 + k * 0.32, z + 1.3), 0.13, m["red"] if k != 1 else m["olive"],
             vertices=10)
    plate("Welder", (4.9, -0.4, z + 0.35), (0.6, 0.45, 0.7), m["door"], 0.02)
    _tyres("Tyres", -5.0, -2.6, z, 5, m)
    _tyres("Tyres2", -4.2, -2.9, z, 3, m)
    for k in range(6):
        s = plate(f"Scrap{k}", (-4.6 + (k % 3) * 0.5, 4.5 - (k // 3) * 0.6, z + 0.25 + (k % 2) * 0.2), (0.9, 0.5, 0.06),
                  m["tin"] if k % 2 else m["tin_grey"], 0.0)
        turn(s, (0.4 * (k % 3 - 1), 0.3 * (k % 2), 0.5 * k))
    _drum("Oil0", (3.8, 4.6, z + 0.45), m, "olive")
    _drum("Oil1", (4.45, 4.7, z + 0.45), m, "team")
    # outside: half a bus used as a store, sandbags either side of the bay
    side_prism("Hulk", [(-1.4, z + 0.5), (1.4, z + 0.5), (1.4, z + 2.4), (-1.3, z + 2.4), (-1.4, z + 2.2)], 5.95, 6.85,
               m["rust"], 0.04)
    for k in range(3):
        box(f"HulkWin{k}", (6.86, -1.0 + k * 0.8, z + 1.8), (0.02, 0.55, 0.45), m["shadow"])
    _sandbags("BagsL", (-6.6, -4.9), (-4.0, -4.9), m, layers=3)
    _sandbags("BagsR", (4.0, -4.9), (6.6, -4.9), m, layers=3)
    for sx in (-1, 1):
        plate(f"Banner{sx}", (sx * (X1 + 0.18), -1.5, z + 3.0), (0.04, 1.2, 1.8), m["team"], 0.005)
    tube("Floodlight", (X0 + 0.3, Y0, z + H), (X0 - 0.2, Y0 - 0.5, z + H + 0.3), 0.04, m["steel"], vertices=5)
    box("LightLensA", (X0 - 0.2, Y0 - 0.55, z + H + 0.3), (0.35, 0.05, 0.25), m["light"])
    empty("Exit", (0, -7.5, 0))
    finalize()


def tunnel():
    """Tunnel entrance: a timber-framed adit dug into a sandbagged earth mound, with a tin lean-to and a searchlight."""
    m = _bld_mats()
    z = _slab(7, 7, m, 0.2)
    from hq_federation import lathe
    lathe("Mound", [(3.2, z - 0.05), (3.1, z + 0.3), (2.6, z + 0.9), (1.8, z + 1.5), (0.9, z + 1.85), (0.0, z + 1.95)],
          (0, 0.5), m["adobe_dark"], segs=20)
    # cutting into the mound: dark mouth, timber frame, steps down
    box("Mouth", (0, -1.3, z + 0.75), (1.6, 1.4, 1.5), m["shadow"])
    for sx in (-1, 1):
        plate(f"Prop{sx}", (sx * 0.9, -2.0, z + 0.85), (0.2, 0.2, 1.7), m["wood"], 0.01)
        plate(f"CutWall{sx}", (sx * 1.25, -2.4, z + 0.45), (0.55, 1.4, 0.9), m["adobe_dark"], 0.1)
    plate("Lintel", (0, -2.0, z + 1.75), (2.2, 0.25, 0.22), m["wood"], 0.01)
    for k in range(4):
        plate(f"Plank{k}", (-0.75 + k * 0.5, -1.6, z + 1.92), (0.45, 1.0, 0.06), m["wood_light"], 0.005)
    for k in range(3):
        plate(f"Step{k}", (0, -2.3 + k * 0.35, z + 0.08 - k * 0.0), (1.4, 0.32, 0.12), m["wood"], 0.005)
    # tin lean-to over the entrance
    for sx in (-1, 1):
        _post(f"LeanPost{sx}", sx * 1.2, -2.9, z, z + 2.0, m)
    _tin_roof("LeanTo", -1.5, 1.5, -3.2, -1.2, z + 2.0, z + 2.35, m, axis="y")
    plate("LeanMark", (0, -3.22, z + 1.92), (2.6, 0.04, 0.24), m["team"], 0.0)
    # vents and camouflage
    tube("Vent", (1.2, 1.4, z + 1.4), (1.2, 1.4, z + 2.4), 0.12, m["rust"], vertices=8)
    cone("VentCap", (1.2, 1.4, z + 2.5), 0.2, 0.05, 0.15, m["rust"], vertices=8)
    for k in range(4):
        s = plate(f"Brush{k}", (-1.6 + k * 0.9, 1.0 + (k % 2) * 0.8, z + 1.5 - abs(k - 1.5) * 0.25), (0.8, 0.6, 0.05), m["tarp"], 0.0)
        turn(s, (0.3, 0.2 * k, 0.7 * k))
    _sandbags("BagsL", (-3.0, -2.6), (-1.5, -2.9), m, layers=3)
    _sandbags("BagsR", (1.5, -2.9), (3.0, -2.6), m, layers=3)
    _crate("Crate", (-2.4, -1.6, z), (0.7, 0.5, 0.45), m, "olive", yaw=0.4)
    _drum("Drum", (2.4, -1.5, z + 0.45), m, "rust")
    _searchlight("Scan0", 1.2, -2.9, z + 2.3, m)
    empty("Exit", (0, -4.4, 0))
    finalize()


def rocket_nest():
    """Sandbagged rocket position: a six-tube launcher on a field pedestal (moving part 'Turret')."""
    m = _bld_mats()
    z = _slab(5, 5, m, 0.25)
    for a in range(6):
        ang = math.radians(a * 60 + 15)
        _sandbags(f"Ring{a}", (math.cos(ang) * 2.1, math.sin(ang) * 2.1), (math.cos(ang + 0.9) * 2.1, math.sin(ang + 0.9) * 2.1),
                  m, layers=3)
    cylinder("Base", (0, 0, z + 0.35), 0.6, 0.7, m["olive"], vertices=12)
    for k in range(3):
        a = k * 2 * math.pi / 3
        tube(f"Leg{k}", (0, 0, z + 0.5), (math.cos(a) * 1.2, math.sin(a) * 1.2, z), 0.06, m["olive"], vertices=6)
    for k in range(3):
        _crate(f"Rockets{k}", (1.2 - (k % 2) * 0.1, 0.9 + (k // 2) * 0.1, z + (k // 2) * 0.32), (0.4, 1.0, 0.3), m, "olive",
               yaw=0.8 + k * 0.05)
    tube("Rocket", (-1.3, 0.8, z + 0.15), (-0.9, 1.6, z + 0.15), 0.06, m["olive"], vertices=8)
    TZ = z + 0.8
    t = cylinder("Turret", (0, 0, TZ), 0.45, 0.14, m["olive"], vertices=14)
    _pivot(t, (0, 0, TZ))
    parts = [plate("Yoke", (0, 0.05, TZ + 0.35), (0.9, 0.4, 0.55), m["olive"], 0.02)]
    elev = math.radians(18)
    gp = (0, 0.0, TZ + 0.75)
    pod = [plate("Pod", (0, 0.0, gp[2]), (1.0, 1.6, 0.62), m["olive"], 0.03)]
    for r in range(2):
        for c in range(3):
            x = -0.3 + c * 0.3
            zz = gp[2] - 0.14 + r * 0.28
            pod.append(cylinder(f"Tube{r}{c}", (x, -0.81, zz), 0.11, 0.04, m["steel_dark"], vertices=10, rotation=(HALF_PI, 0, 0)))
            pod.append(cone(f"Warhead{r}{c}", (x, -0.85, zz), 0.07, 0.0, 0.12, m["red"], vertices=8, rotation=(HALF_PI, 0, 0)))
    pod.append(box("PodMark", (0, 0.0, gp[2] + 0.315), (0.8, 0.9, 0.01), m["team"]))
    for sx in (-1, 1):
        pod.append(box(f"PodSide{sx}", (sx * 0.505, 0.2, gp[2]), (0.01, 0.8, 0.3), m["team"]))
    pod.append(plate("Sight", (0.62, -0.3, gp[2] + 0.2), (0.12, 0.35, 0.16), m["steel_dark"], 0.01))
    for o in pod:
        turn(o, (-elev, 0, 0), gp)
    parts += pod
    parts.append(plate("Shield", (0, -0.25, TZ + 0.3), (1.2, 0.05, 0.45), m["tin_grey"], 0.01))
    for p in parts:
        parent(p, t)
    mz = Vector((0, -0.95, gp[2])) - Vector(gp)
    mz.rotate(Euler((-elev, 0, 0)))
    mz += Vector(gp)
    empty("Muzzle", tuple(mz), t)
    finalize(keep=("Turret",))


def black_market():
    """Bazaar: a plastered storehouse with a roll shutter, market stalls under tarps (the team-coloured middle
    one flaps: moving part 'Sway0'), crates, carpets, drums and a parked handcart."""
    m = _bld_mats()
    z = _slab(10, 8, m)
    X0, X1, Y0, Y1 = -4.4, 4.4, 0.0, 3.6
    _mud_block("Store", X0, X1, Y0, Y1, z, z + 3.2, m, mat="plaster")
    _beams("Beam", X0 + 0.3, X1 - 0.3, Y0, z + 2.95, 8, m)
    for k, x in enumerate((-3.0, 3.0)):
        _win(f"Win{k}", x, Y0, z + 2.25, m, w=0.8, h=0.55)
    # roll shutter shop front in the middle, half open
    box("ShopBay", (0, Y0 + 0.2, z + 1.0), (2.4, 0.44, 2.0), m["shadow"])
    plate("Shutter", (0, Y0 - 0.03, z + 1.6), (2.5, 0.05, 0.9), m["tin_grey"], 0.0)
    for k in range(4):
        box(f"ShutterRib{k}", (0, Y0 - 0.06, z + 1.25 + k * 0.22), (2.45, 0.02, 0.03), m["steel_dark"])
    plate("ShopSign", (0, Y0 - 0.06, z + 2.4), (3.0, 0.05, 0.5), m["team"], 0.005)
    # goods in the shop mouth
    for k in range(3):
        _crate(f"ShopCrate{k}", (-0.8 + k * 0.8, Y0 + 0.1, z), (0.6, 0.5, 0.5 + 0.1 * k), m, "olive" if k == 1 else "wood_light")
    # three stalls under tarps, counters with goods
    for i, x in enumerate((-3.0, 0.0, 3.0)):
        for sx in (-1, 1):
            _post(f"Pole{i}{sx}", x + sx * 1.2, -2.7, z, z + 2.3, m)
            _post(f"PoleB{i}{sx}", x + sx * 1.2, -0.4, z, z + 2.45, m)
        if i == 1:
            tarp = plate("Sway0", (x, -1.6, z + 2.33), (2.7, 2.5, 0.05), m["team"], 0.0)
            turn(tarp, (-0.06, 0, 0), (x, -0.4, z + 2.45))
            _pivot(tarp, (x, -0.4, z + 2.45))
            edge = plate("TarpEdge", (x, -2.85, z + 2.18), (2.7, 0.04, 0.25), m["team"], 0.0)
            parent(edge, tarp)
        else:
            t = plate(f"Tarp{i}", (x, -1.6, z + 2.33), (2.7, 2.5, 0.05), m["canvas"] if i == 0 else m["tarp"], 0.0)
            turn(t, (-0.06, 0, 0), (x, -0.4, z + 2.45))
            plate(f"TarpEdge{i}", (x, -2.85, z + 2.18), (2.7, 0.04, 0.25), m["canvas"] if i == 0 else m["tarp"], 0.0)
        plate(f"Counter{i}", (x, -2.0, z + 0.45), (2.2, 0.7, 0.9), m["wood_light"], 0.02)
        plate(f"CounterTop{i}", (x, -2.0, z + 0.92), (2.3, 0.8, 0.05), m["wood"], 0.005)
    # wares: weapons, ammo tins, carpets, crates of fruit, radios
    for k in range(4):
        r = tube(f"Rifle{k}", (-3.8 + k * 0.4, -2.2, z + 0.97), (-3.6 + k * 0.4, -1.75, z + 0.97), 0.03, m["steel_dark"], vertices=4)
    for k in range(4):
        plate(f"AmmoTin{k}", (-0.8 + k * 0.5, -2.0, z + 1.07), (0.25, 0.4, 0.22), m["olive"], 0.01)
    for k in range(3):
        plate(f"Rug{k}", (2.3 + k * 0.6, -2.0, z + 0.98 + k * 0.04), (0.55, 0.7, 0.04), m["carpet"] if k != 1 else m["door"], 0.0)
    plate("HangingRug", (4.25, -1.6, z + 1.4), (0.03, 1.0, 1.6), m["carpet"], 0.0)
    for k in range(5):
        _drum(f"Barrel{k}", (-4.0 + k * 0.65, 3.95, z + 0.45), m, ["olive", "rust", "team", "rust", "olive"][k])
    for k in range(3):
        _crate(f"Crate{k}", (4.85, 2.6 - k * 0.8, z), (0.7, 0.7, 0.6), m, "olive" if k % 2 else "wood_light")
    _crate("CrateTop", (4.85, 2.2, z + 0.6), (0.6, 0.6, 0.5), m, yaw=0.3)
    # handcart
    plate("Cart", (-1.8, -3.5, z + 0.55), (0.9, 1.3, 0.1), m["wood_light"], 0.01)
    for sx in (-1, 1):
        cylinder(f"CartWheel{sx}", (-1.8 + sx * 0.52, -3.4, z + 0.35), 0.33, 0.06, m["wood"], vertices=12, rotation=(0, HALF_PI, 0))
        tube(f"CartHandle{sx}", (-1.8 + sx * 0.3, -2.85, z + 0.6), (-1.8 + sx * 0.3, -2.2, z + 0.5), 0.025, m["wood"], vertices=5)
    _poly_tank("Tank", -3.5, 2.6, z + 3.2, m, r=0.5, h=1.0)
    tube("Antenna", (2.5, 2.8, z + 3.2), (2.5, 2.8, z + 6.0), 0.03, m["steel"], vertices=5)
    finalize()


def scud_battery():
    """Superweapon (Module 28): a battered launcher truck with a big rocket on its erector rail, under a camouflage
    net on poles (moving part 'Sway'), with sandbags, fuel drums and a crew tent."""
    m = _bld_mats()
    u = _unit_mats()
    z = _slab(10, 10, m)
    # launcher truck (8 wheels)
    for i, y in enumerate((-2.5, -1.3, 1.3, 2.5)):
        for sx in (-1, 1):
            truck_wheel(f"TruckWheel{i}{'L' if sx < 0 else 'R'}", (sx * 1.15, y, z + 0.55), 0.55, 0.42, u)
    for sx in (-1, 1):
        plate(f"TruckRail{sx}", (sx * 0.55, 0.2, z + 1.05), (0.2, 6.4, 0.35), u["steel_dark"], 0.01)
        plate(f"Fender{sx}", (sx * 1.15, 0.0, z + 1.28), (0.5, 6.0, 0.05), u["olive"], 0.01)
    _cab_over(u, -3.95, -2.2, z + 1.05, z + 2.75, 1.2, mat="olive")
    plate("Deck", (0, 0.6, z + 1.35), (2.2, 5.0, 0.18), u["olive"], 0.01)
    for sx in (-1, 1):
        plate(f"Box{sx}", (sx * 0.85, -1.2, z + 1.75), (0.5, 1.4, 0.6), u["olive"], 0.02)
        tube(f"Jack{sx}", (sx * 1.05, 2.9, z + 1.2), (sx * 1.05, 2.9, z + 0.1), 0.08, u["steel"], vertices=8)
        plate(f"JackPad{sx}", (sx * 1.05, 2.9, z + 0.05), (0.4, 0.4, 0.08), u["steel_dark"], 0.01)
    # erector rail and rocket, raised 18 degrees
    tilt = math.radians(18)
    piv = (0, 3.2, z + 1.6)
    erect = [plate("Erector", (0, 0.6, z + 1.65), (0.6, 5.6, 0.22), u["steel_dark"], 0.01)]
    erect.append(tube("Rocket", (0, -2.2, z + 2.25), (0, 3.2, z + 2.25), 0.45, u["white"], vertices=16))
    erect.append(cone("RocketNose", (0, -2.9, z + 2.25), 0.45, 0.02, 1.4, m["team"], vertices=16, rotation=(-HALF_PI, 0, 0)))
    erect.append(tube("RocketBand", (0, -0.4, z + 2.25), (0, -0.1, z + 2.25), 0.46, u["olive"], vertices=16))
    erect.append(tube("RocketBand2", (0, 1.8, z + 2.25), (0, 2.0, z + 2.25), 0.46, u["olive"], vertices=16))
    for k in range(4):
        a = k * HALF_PI + math.pi / 4
        f = plate(f"Fin{k}", (math.cos(a) * 0.62, 2.9, z + 2.25 + math.sin(a) * 0.62), (0.5, 0.7, 0.05), u["olive"], 0.005)
        turn(f, (0, -a, 0), (0, 2.9, z + 2.25))
        erect.append(f)
    for k in range(3):
        erect.append(plate(f"Clamp{k}", (0, -1.0 + k * 1.6, z + 1.85), (0.75, 0.2, 0.3), u["steel_dark"], 0.01))
    for o in erect:
        turn(o, (-tilt, 0, 0), piv)
    tube("ErectRam", (0, 1.2, z + 1.45), (0, -0.6, z + 2.0 + 1.2), 0.1, u["steel"], vertices=8)
    # camouflage net pulled back over the rear half on poles, the rocket nose left clear (moving part 'Sway')
    poles = ((-3.9, -0.4), (3.9, -0.4), (-3.9, 4.0), (3.9, 4.0))
    for x, y in poles:
        _post(f"NetPole{x}{y}", x, y, z, z + 4.5, m)
    net = plate("Sway", (0, 1.8, z + 4.55), (8.2, 4.8, 0.05), m["tarp"], 0.0)
    for k in range(7):
        patch = box(f"NetScrim{k}", (-3.4 + (k * 2.3) % 6.8, 0.0 + (k * 1.7) % 3.6, z + 4.5), (1.2, 0.9, 0.04),
                    m["canvas"] if k % 2 else m["sand_dark"])
        turn(patch, (0, 0, 0.5 * k))
        parent(patch, net)
    fold = plate("NetFold", (0, -0.55, z + 4.45), (8.2, 0.4, 0.25), m["tarp"], 0.02)
    parent(fold, net)
    for k, (x, y) in enumerate(poles[2:] + ((-3.9, 1.8), (3.9, 1.8))):
        d = plate(f"NetDrape{k}", (x * 1.0, y, z + 3.9), (0.04 if abs(y - 1.8) < 0.1 else 1.2, 1.2 if abs(y - 1.8) < 0.1 else 0.04,
                                                          1.2), m["tarp"], 0.0)
        parent(d, net)
    _pivot(net, (0, 4.2, z + 4.55))
    # sandbags, drums and a crew tent
    _sandbags("BagsF", (-4.6, -4.7), (-1.2, -4.7), m, layers=3)
    _sandbags("BagsF2", (1.2, -4.7), (4.6, -4.7), m, layers=3)
    for k in range(4):
        _drum(f"Drum{k}", (3.3 + (k % 2) * 0.62, 0.5 + (k // 2) * 0.62, z + 0.45), m, ["olive", "rust", "team", "olive"][k])
    _crate("Crate", (-3.3, 2.6, z), (1.0, 0.7, 0.6), m, "olive", yaw=0.2)
    _rag_wall("Screen", (-4.4, 0.0), (-4.4, 3.5), m)
    empty("Exit", (-3.0, -5.6, 0))
    finalize()
