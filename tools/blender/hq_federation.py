"""Detailed Federation models (Module 33): heavy Eastern-bloc style armour in olive drab, and brutalist
concrete-and-rusted-steel buildings. Same conventions and naming contract as hq_alliance.py (kit.py names:
Turret, Muzzle, Wheel<n><L/R>, Door, Flag, Fan<n>, Scan<n>, Piston<n>, Radar, Exit, Dock; Tread material).
"""
import math
import bmesh
from mathutils import Vector, Euler
from common import box, cylinder, cone, sphere, parent, material, team_material
from kit import empty, finalize, pivot
from hq_kit import (truck_wheel, loft, dish, railing, ladder, stairs, jersey, window_band, ac_unit,
                    turn, side_prism, top_prism, plate, tube, bolts, grille, loop_band, road_wheel, sprocket, finish,
                    _link, HALF_PI)
from hq_alliance import (_slab, _fan, _concrete_block, _parapet, _roll_door, _flag, _cladding, _cladding_side)


def _unit_mats():
    return {
        "paint": material("FdOlive", (0.11, 0.13, 0.065), metallic=0.0, roughness=0.75),
        "paint_dark": material("FdOliveDark", (0.065, 0.075, 0.04), metallic=0.0, roughness=0.78),
        "steel": material("FdSteel", (0.17, 0.16, 0.14), metallic=0.75, roughness=0.55),
        "steel_dark": material("FdGunmetal", (0.045, 0.045, 0.04), metallic=0.7, roughness=0.5),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "shadow": material("FdShadow", (0.01, 0.01, 0.01), roughness=1.0),
        "glass": material("FdOptic", (0.03, 0.05, 0.04), metallic=0.3, roughness=0.05,
                          emission=(0.03, 0.07, 0.05), emission_strength=0.3),
        "canvas": material("FdCanvas", (0.14, 0.13, 0.08), roughness=0.95),
        "wood": material("FdLog", (0.16, 0.1, 0.05), roughness=0.95),
        "rust": material("FdRust", (0.2, 0.08, 0.03), metallic=0.2, roughness=0.85),
        "lamp": material("Headlight", (0.8, 0.78, 0.7), emission=(1.0, 0.9, 0.7), emission_strength=0.5),
        "ir": material("FdIRLamp", (0.15, 0.02, 0.02), metallic=0.4, roughness=0.15,
                       emission=(0.4, 0.02, 0.02), emission_strength=0.4),
        "tail": material("TailLight", (0.5, 0.03, 0.02), emission=(0.9, 0.05, 0.02), emission_strength=0.6),
        "rim": material("FdRim", (0.09, 0.11, 0.05), metallic=0.3, roughness=0.6),
        "frame": material("FdGunmetal", (0.045, 0.045, 0.04), metallic=0.7, roughness=0.5),
        "amber": material("Beacon", (0.9, 0.45, 0.02), emission=(1.0, 0.5, 0.05), emission_strength=1.5),
        "red": material("WarnRed", (0.5, 0.04, 0.03), roughness=0.6),
        "white": material("FdStencil", (0.6, 0.6, 0.55), roughness=0.7),
        "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
        "stripe_dark": material("StripeDark", (0.02, 0.02, 0.02), roughness=0.6),
        "team": team_material(),
    }


def _bld_mats():
    return {
        "concrete": material("FdConcrete", (0.29, 0.28, 0.26), roughness=0.95),
        "concrete_dark": material("FdConcreteDark", (0.17, 0.165, 0.155), roughness=0.97),
        "cladding": material("FdRustSteel", (0.22, 0.13, 0.08), metallic=0.35, roughness=0.75),
        "cladding_dark": material("FdGreenSteel", (0.08, 0.1, 0.07), metallic=0.4, roughness=0.65),
        "steel": material("FdSteel", (0.17, 0.16, 0.14), metallic=0.75, roughness=0.55),
        "steel_dark": material("FdGunmetal", (0.045, 0.045, 0.04), metallic=0.7, roughness=0.5),
        "frame": material("FdFrame", (0.07, 0.08, 0.06), metallic=0.6, roughness=0.55),
        "asphalt": material("FdAsphalt", (0.045, 0.045, 0.042), roughness=0.95),
        "glass": material("FdBGlass", (0.025, 0.035, 0.04), metallic=0.4, roughness=0.06,
                          emission=(0.3, 0.24, 0.12), emission_strength=0.08),
        "skylight": material("FdSkylight", (0.06, 0.07, 0.06), metallic=0.4, roughness=0.1),
        "light": material("FdLight", (0.9, 0.85, 0.7), emission=(1.0, 0.85, 0.6), emission_strength=3.0),
        "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
        "stripe_dark": material("StripeDark", (0.02, 0.02, 0.02), roughness=0.6),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "door": material("FdDoorSteel", (0.1, 0.12, 0.08), metallic=0.5, roughness=0.55),
        "team": team_material(),
        "red": material("WarnRed", (0.5, 0.04, 0.03), roughness=0.6),
        "sand": material("Sandbag", (0.25, 0.22, 0.14), roughness=1.0),
        "sand_dark": material("SandbagDark", (0.18, 0.16, 0.1), roughness=1.0),
        "white": material("PaintWhite", (0.62, 0.6, 0.55), roughness=0.75),
        "lamp": material("Headlight", (0.8, 0.78, 0.7), emission=(1.0, 0.9, 0.7), emission_strength=0.5),
        "amber": material("Beacon", (0.9, 0.45, 0.02), emission=(1.0, 0.5, 0.05), emission_strength=1.5),
        "insulator": material("Insulator", (0.35, 0.2, 0.12), roughness=0.3),
        "olive": material("FdOlive", (0.11, 0.13, 0.065), metallic=0.0, roughness=0.75),
    }


# =========================================================================== shared parts

def lathe(name, profile, center, mat, segs=24, smooth=True):
    """Surface of revolution around a vertical axis through `center` (x, y): profile [(r, z), ...] bottom to top."""
    cx, cy = center
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new((cx + r * math.cos(2 * math.pi * i / segs), cy + r * math.sin(2 * math.pi * i / segs), z))
                      for i in range(segs)])
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(segs):
            j = (i + 1) % segs
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _link(name, bm, mat)
    for p in o.data.polygons:
        p.use_smooth = smooth
    return o


def _tracks(m, side, x, width, road_ys, wr, wz, spr, idl, roller_z, roller_ys, horn_from, horn_to):
    """Tracked running gear on one side: static road wheels, rear sprocket Wheel0 and front idler Wheel1
    (moving parts), return rollers, the track belt (Tread material) with guide horns, and suspension arms."""
    s = "L" if side < 0 else "R"
    for i, y in enumerate(road_ys):
        road_wheel(f"RoadWheel{i}{s}", (x, y, wz), wr, width * 0.72, m)
        tube(f"Arm{s}{i}", (x - side * 0.36, y + 0.3, wz + 0.25), (x - side * 0.36, y, wz), 0.06, m["steel"], vertices=8)
    sprocket(f"Wheel0{s}", (x, spr[0], spr[1]), spr[2], width * 0.7, m)
    road_wheel(f"Wheel1{s}", (x, idl[0], idl[1]), idl[2], width * 0.6, m)
    for k, y in enumerate(roller_ys):
        cylinder(f"Roller{s}{k}", (x - side * 0.1, y, roller_z), 0.09, 0.22, m["steel"], vertices=10, rotation=(0, HALF_PI, 0))
    tread = material("Tread", (0.035, 0.033, 0.03), roughness=0.9)
    circles = [(road_ys[0], wz, wr), (road_ys[-1], wz, wr), spr, idl]
    loop_band(f"Track{s}", circles, x - width / 2, x + width / 2, 0.075, tread)
    n = int((horn_to - horn_from) / 0.19)
    for k in range(n):
        box(f"Horn{s}{k}", (x, horn_from + k * 0.19, wz - wr + 0.04), (0.06, 0.05, 0.08), m["steel_dark"])


def _era(prefix, origin, along, across, rows, cols, size, tilt, mat, gap=0.03):
    """A grid of explosive reactive armour blocks on a plate tilted `tilt` (radians around X) at `origin`."""
    out = []
    ox, oy, oz = origin
    for r in range(rows):
        for c in range(cols):
            dx = (c - (cols - 1) / 2) * (size[0] + gap)
            dy = r * (size[1] + gap)
            p = Vector((dx, dy, 0))
            p.rotate(Euler((tilt, 0, 0)))
            b = plate(f"{prefix}{r}{c}", (ox + p.x, oy + p.y, oz + p.z), (size[0], size[1], size[2]), mat, 0.012)
            turn(b, (tilt, 0, 0))
            out.append(b)
    return out


def _truck_cab(m, y_front, y_back, z0, z1, half_w, bonnet_len=1.2, bonnet_h=None):
    """Bonneted (engine in front) truck cab: long bonnet with grille and big round fenders, flat windscreen."""
    yf, yb = y_front, y_back
    bh = bonnet_h if bonnet_h else z0 + (z1 - z0) * 0.5
    yw = yf + bonnet_len
    side_prism("Bonnet", [(yf, z0), (yw + 0.1, z0), (yw + 0.1, bh), (yf + 0.12, bh), (yf, bh - 0.12)], -half_w * 0.62,
               half_w * 0.62, m["paint"], 0.04)
    side_prism("Cab", [(yw, z0), (yb, z0), (yb, z1), (yw + 0.12, z1), (yw, bh + 0.05)], -half_w, half_w, m["paint"], 0.04)
    for k, sx in enumerate((-1, 1)):
        g = box(f"Windscreen{k}", (sx * half_w * 0.47, yw + 0.04, (bh + z1) / 2 + 0.06), (half_w * 0.82, 0.04, (z1 - bh) * 0.62),
                m["glass"])
        turn(g, (-0.1, 0, 0))
        x = sx * (half_w + 0.01)
        box(f"SideWindow{sx}", (x, (yw + yb) / 2 + 0.05, (bh + z1) / 2 + 0.08), (0.03, (yb - yw) * 0.55, (z1 - bh) * 0.6), m["glass"])
        box(f"DoorLine{sx}", (x, (yw + yb) / 2, (z0 + z1) / 2), (0.02, (yb - yw) * 0.8, z1 - z0 - 0.15), m["frame"])
        box(f"DoorMark{sx}", (x + sx * 0.012, (yw + yb) / 2, z0 + (z1 - z0) * 0.3), (0.01, (yb - yw) * 0.5, 0.12), m["team"])
        tube(f"MirrorArm{sx}", (x, yw + 0.1, z1 - 0.2), (x + sx * 0.3, yw, z1 - 0.2), 0.018, m["frame"], vertices=5)
        plate(f"Mirror{sx}", (x + sx * 0.32, yw, z1 - 0.3), (0.05, 0.14, 0.26), m["frame"], 0.01)
        # round front fenders over the front wheels
        loft(f"FrontFender{sx}", [(yf + 0.05, bh - 0.18, 0.28, 0.08), (yf + 0.4, bh - 0.06, 0.3, 0.1),
                                   (yw - 0.1, bh - 0.06, 0.3, 0.1), (yw + 0.1, bh - 0.3, 0.28, 0.06)],
             m["paint"], ring=10, power=3.0)
        for v in bpy_obj(f"FrontFender{sx}").data.vertices:
            v.co.x += sx * (half_w - 0.25)
        box(f"Headlight{sx}", (sx * (half_w - 0.25), yf + 0.15, bh - 0.12), (0.18, 0.05, 0.12), m["lamp"])
        plate(f"Step{sx}", (sx * (half_w + 0.05), (yw + yb) / 2, z0 - 0.15), (0.25, 0.5, 0.04), m["steel"], 0.005)
    box("WindscreenPost", (0, yw + 0.03, (bh + z1) / 2 + 0.06), (0.08, 0.05, (z1 - bh) * 0.64), m["frame"])
    for k in range(8):
        box(f"Grille{k}", (0, yf - 0.01, z0 + 0.12 + k * (bh - z0 - 0.25) / 8), (half_w * 0.95, 0.03, 0.03), m["frame"])
    plate("Bumper", (0, yf - 0.1, z0 - 0.05), (half_w * 2 + 0.15, 0.18, 0.22), m["steel_dark"], 0.02)
    for sx in (-1, 1):
        cylinder(f"TowHook{sx}", (sx * 0.55, yf - 0.22, z0 - 0.05), 0.06, 0.12, m["red"], vertices=8, rotation=(HALF_PI, 0, 0))
    plate("RoofHatch", (0, (yw + yb) / 2 + 0.1, z1 + 0.03), (0.6, 0.6, 0.05), m["paint_dark"], 0.01)
    tube("CabAntenna", (-half_w * 0.7, yb - 0.15, z1), (-half_w * 0.7, yb - 0.1, z1 + 1.3), 0.008, m["frame"], vertices=4)


def _truck_chassis(m, y0, y1, axles, r=0.55, w=0.42, xw=1.05, z=0.9):
    for sx in (-1, 1):
        plate(f"Rail{sx}", (sx * 0.5, (y0 + y1) / 2, z), (0.16, y1 - y0, 0.3), m["steel_dark"], 0.01)
    for i, y in enumerate(axles):
        for x in (-xw, xw):
            truck_wheel(f"Wheel{i}{'L' if x < 0 else 'R'}", (x, y, r), r, w, m)
        tube(f"Axle{i}", (-xw + 0.2, y, r), (xw - 0.2, y, r), 0.08, m["steel_dark"], vertices=8)
        cylinder(f"Diff{i}", (0, y, r), 0.2, 0.3, m["steel_dark"], vertices=10, rotation=(HALF_PI, 0, 0))


def bpy_obj(name):
    import bpy
    return bpy.data.objects[name]


# =========================================================================== vehicles

def heavy_tank():
    """Main battle tank: low hull, cast dome turret with reactive armour, 125 mm gun, fuel drums at the back."""
    m = _unit_mats()
    TX, TW, WR, WZ = 1.42, 0.6, 0.37, 0.4
    road = [-2.35 + i * 0.92 for i in range(6)]
    for side in (-1, 1):
        _tracks(m, side, side * TX, TW, road, WR, WZ, (3.05, 0.64, 0.32), (-3.05, 0.6, 0.3), 1.0, (-1.4, 0.0, 1.4),
                -2.5, 2.6)
    HT = 1.38
    side_prism("Hull", [(-3.3, 0.45), (3.25, 0.45), (3.45, 0.75), (3.45, 1.18), (3.32, HT), (-2.15, HT), (-3.5, 0.84),
                        (-3.45, 0.62)], -1.05, 1.05, m["paint"], 0.03)
    for sx in (-1, 1):
        plate(f"Fender{sx}", (sx * 1.43, 0.0, HT - 0.06), (0.78, 6.6, 0.05), m["paint"], 0.01)
        plate(f"FenderFront{sx}", (sx * 1.43, -3.42, HT - 0.22), (0.78, 0.45, 0.04), m["paint"], 0.01,
              rotation=(0.6, 0, 0))
        # thin rubber side skirts (front sections)
        for k in range(3):
            plate(f"SkirtFlap{sx}{k}", (sx * 1.82, -2.6 + k * 0.72, HT - 0.32), (0.03, 0.68, 0.5), m["rubber"], 0.008)
        # fender stowage: fuel cells on the right, tool boxes on the left
        for k in range(3):
            if sx > 0:
                plate(f"FuelCell{k}", (1.43, 0.6 + k * 0.85, HT + 0.22), (0.66, 0.78, 0.46), m["paint"], 0.03)
                cylinder(f"FuelCap{k}", (1.43, 0.6 + k * 0.85, HT + 0.47), 0.05, 0.05, m["steel"], vertices=8)
            else:
                plate(f"ToolBox{k}", (-1.43, 0.4 + k * 0.95, HT + 0.16), (0.62, 0.86, 0.34), m["paint"], 0.03)
                box(f"ToolLatch{k}", (-1.75, 0.4 + k * 0.95, HT + 0.2), (0.02, 0.14, 0.06), m["steel_dark"])
        box(f"Headlight{sx}", (sx * 1.25, -3.12, HT + 0.08), (0.2, 0.12, 0.16), m["steel_dark"])
        box(f"HeadLens{sx}", (sx * 1.25, -3.19, HT + 0.08), (0.16, 0.02, 0.12), m["lamp"])
        box(f"TailLight{sx}", (sx * 1.6, 3.35, HT - 0.1), (0.12, 0.04, 0.08), m["tail"])
    # glacis: V splash board and a field of reactive armour bricks
    tilt = math.atan2(HT - 0.84, 3.5 - 2.15)
    _era("ERAGlacis", (0, -3.38, 0.94), None, None, 3, 6, (0.32, 0.36, 0.09), tilt, m["paint"])
    for sx in (-1, 1):
        b = plate(f"Splash{sx}", (sx * 0.45, -2.25, HT + 0.06), (0.9, 0.06, 0.12), m["paint"], 0.01)
        turn(b, (0, 0, sx * 0.45))
    cylinder("DriverHatch", (0.0, -1.9, HT + 0.03), 0.28, 0.06, m["paint"], vertices=16)
    box("DriverScope", (0.0, -2.15, HT + 0.06), (0.22, 0.08, 0.08), m["glass"])
    # engine deck: grilles, rear plate with exhaust on the left fender, unditching log and two fuel drums
    grille("DeckGrille", (0, 2.3, HT + 0.01), (1.8, 1.3), 9, m["steel_dark"], m["paint"])
    plate("EngineDoor", (0, 1.15, HT + 0.02), (1.9, 0.75, 0.04), m["paint"], 0.01)
    plate("Exhaust", (-1.5, 2.65, HT - 0.2), (0.4, 0.6, 0.3), m["rust"], 0.02)
    for k in range(4):
        box(f"ExhaustSlot{k}", (-1.71, 2.45 + k * 0.13, HT - 0.2), (0.02, 0.06, 0.2), m["shadow"])
    tube("Log", (-1.45, 3.62, HT + 0.05), (1.45, 3.62, HT + 0.05), 0.15, m["wood"], vertices=10, cap_bevel=0.03)
    for sx in (-1, 1):
        tube(f"Drum{sx}", (sx * 0.22, 3.58, HT - 0.42), (sx * 1.15, 3.58, HT - 0.42), 0.27, m["paint_dark"], vertices=14,
             cap_bevel=0.03)
        for f in (0.3, 0.7):
            xx = sx * (0.22 + 0.93 * f)
            tube(f"DrumRib{sx}{f}", (xx - 0.02, 3.58, HT - 0.42), (xx + 0.02, 3.58, HT - 0.42), 0.285, m["paint"], vertices=14)
    tube("TowCable", (-1.2, 3.38, 0.75), (1.2, 3.38, 0.75), 0.03, m["steel_dark"], vertices=6)

    # turret: low cast dome with Kontakt-style reactive armour wedges on the front
    TY, TZ = 0.15, HT
    cylinder("TurretRing", (0, TY, HT + 0.02), 1.05, 0.06, m["steel_dark"], vertices=32)
    t = loft("Turret", [(TY - 1.55, TZ, 0.0, 0.0), (TY - 1.5, TZ, 0.55, 0.32), (TY - 1.15, TZ, 1.1, 0.6),
                        (TY - 0.45, TZ, 1.3, 0.72), (TY + 0.35, TZ, 1.28, 0.7), (TY + 1.05, TZ, 1.08, 0.58),
                        (TY + 1.45, TZ, 0.75, 0.42), (TY + 1.55, TZ, 0.0, 0.0)], m["paint"], ring=26, power=2.6)
    pivot(t, (0, TY, TZ))
    tz1 = TZ + 0.7
    parts = []
    for sx in (-1, 1):
        for k in range(3):
            w = plate(f"TurretERA{sx}{k}", (sx * (0.55 + k * 0.28), TY - 1.25 + k * 0.08, TZ + 0.5), (0.26, 0.5, 0.18),
                      m["paint"], 0.012)
            turn(w, (0.35, 0, sx * 0.55))
            parts.append(w)
        for k in range(2):
            parts.append(plate(f"RoofERA{sx}{k}", (sx * (0.45 + k * 0.32), TY - 0.55, tz1 - 0.02), (0.28, 0.5, 0.08),
                               m["paint"], 0.012))
        # smoke grenade launchers, four per side
        for k in range(4):
            a = sx * (0.5 + k * 0.15)
            base = (sx * (1.0 + k * 0.05), TY - 0.35 + k * 0.14, TZ + 0.55)
            tipp = (base[0] + math.sin(a) * 0.22, base[1] - math.cos(a) * 0.22, base[2] + 0.1)
            parts.append(tube(f"Smoke{sx}{k}", base, tipp, 0.045, m["steel_dark"], vertices=8))
        # stowage bins around the rear, team number plate on the sides
        parts.append(plate(f"Bin{sx}", (sx * 1.05, TY + 1.0, TZ + 0.35), (0.3, 0.9, 0.36), m["paint"], 0.02))
        parts.append(box(f"TeamMark{sx}", (sx * 1.31, TY + 0.15, TZ + 0.38), (0.02, 0.5, 0.18), m["team"]))
    # gun: mantlet, 125 mm with thermal sleeve and fume extractor
    gz = TZ + 0.38
    root = TY - 1.5
    tip = -4.55
    parts.append(plate("Mantlet", (0, root + 0.1, gz), (0.55, 0.3, 0.42), m["paint"], 0.03))
    parts.append(tube("GunRoot", (0, root, gz), (0, root - 0.5, gz), 0.13, m["paint_dark"], vertices=14))
    parts.append(tube("Sleeve1", (0, root - 0.5, gz), (0, root - 1.3, gz), 0.105, m["paint"], vertices=14))
    parts.append(tube("Fume", (0, root - 1.3, gz), (0, root - 1.8, gz), 0.14, m["paint"], vertices=14, cap_bevel=0.03))
    parts.append(tube("Sleeve2", (0, root - 1.8, gz), (0, tip + 0.1, gz), 0.095, m["paint"], vertices=14))
    for k, f in enumerate((0.3, 0.65)):
        yy = root - 1.8 + (tip - root + 1.8) * f
        parts.append(tube(f"Clamp{k}", (0, yy, gz), (0, yy - 0.05, gz), 0.105, m["steel_dark"], vertices=14))
    parts.append(tube("MuzzleEnd", (0, tip + 0.1, gz), (0, tip, gz), 0.085, m["steel_dark"], vertices=14))
    # IR searchlight left of the gun, gunner's sight, commander's cupola with a heavy machine gun, snorkel
    parts.append(plate("IRBox", (-0.62, root + 0.35, gz + 0.38), (0.3, 0.3, 0.3), m["paint"], 0.02))
    parts.append(cylinder("IRLens", (-0.62, root + 0.19, gz + 0.38), 0.12, 0.03, m["ir"], vertices=14, rotation=(HALF_PI, 0, 0)))
    parts.append(plate("Sight", (-0.5, TY - 0.6, tz1 + 0.1), (0.3, 0.42, 0.24), m["paint"], 0.02))
    parts.append(box("SightGlass", (-0.5, TY - 0.82, tz1 + 0.12), (0.24, 0.02, 0.12), m["glass"]))
    cx, cy = 0.5, TY + 0.15
    parts.append(cylinder("Cupola", (cx, cy, tz1 + 0.02), 0.36, 0.2, m["paint"], vertices=18))
    parts.append(cylinder("CupolaHatch", (cx, cy, tz1 + 0.14), 0.28, 0.05, m["paint"], vertices=18))
    for k in range(6):
        a = math.pi + k * 0.45
        g = box(f"Vision{k}", (cx + math.cos(a) * 0.35, cy + math.sin(a) * 0.35, tz1 + 0.04), (0.03, 0.11, 0.06), m["glass"])
        turn(g, (0, 0, a))
        parts.append(g)
    parts.append(plate("MGCradle", (cx + 0.05, cy - 0.3, tz1 + 0.24), (0.14, 0.4, 0.14), m["steel_dark"], 0.01))
    parts.append(tube("HMG", (cx + 0.05, cy - 0.3, tz1 + 0.3), (cx + 0.05, cy - 1.25, tz1 + 0.3), 0.025, m["steel_dark"],
                      vertices=8))
    parts.append(plate("HMGAmmo", (cx + 0.22, cy - 0.35, tz1 + 0.25), (0.12, 0.2, 0.14), m["paint_dark"], 0.01))
    parts.append(cylinder("LoaderHatch", (-0.45, TY + 0.25, tz1 + 0.01), 0.26, 0.05, m["paint"], vertices=16))
    parts.append(tube("Snorkel", (-0.85, TY + 1.25, TZ + 0.5), (0.3, TY + 1.25, TZ + 0.5), 0.09, m["paint_dark"],
                      vertices=10, cap_bevel=0.02))
    for sx, h in ((-1, 2.0), (1, 1.7)):
        parts.append(tube(f"Antenna{sx}", (sx * 0.75, TY + 0.85, tz1 - 0.1), (sx * 0.75, TY + 0.95, tz1 - 0.1 + h), 0.008,
                          m["steel_dark"], vertices=4))
    for p in parts:
        parent(p, t)
    empty("Muzzle", (0, tip - 0.05, gz), t)
    finalize(keep=("Turret",))


def siege_tank():
    """Self-propelled howitzer: tracked chassis with a big slab-sided turret and a long 152 mm gun."""
    m = _unit_mats()
    TX, TW, WR, WZ = 1.42, 0.6, 0.36, 0.4
    road = [-2.3 + i * 0.9 for i in range(6)]
    for side in (-1, 1):
        _tracks(m, side, side * TX, TW, road, WR, WZ, (-3.0, 0.64, 0.32), (2.95, 0.62, 0.3), 1.0, (-1.3, 0.1, 1.5),
                -2.45, 2.5)
    HT = 1.32
    side_prism("Hull", [(-3.2, 0.45), (3.2, 0.45), (3.4, 0.7), (3.4, HT), (-2.4, HT), (-3.45, 0.95), (-3.4, 0.62)],
               -1.05, 1.05, m["paint"], 0.03)
    for sx in (-1, 1):
        plate(f"Fender{sx}", (sx * 1.43, 0.0, HT - 0.06), (0.78, 6.5, 0.05), m["paint"], 0.01)
        for k in range(4):
            plate(f"SkirtFlap{sx}{k}", (sx * 1.82, -2.55 + k * 0.72, HT - 0.32), (0.03, 0.68, 0.5), m["rubber"], 0.008)
        box(f"Headlight{sx}", (sx * 1.2, -3.15, HT + 0.06), (0.2, 0.12, 0.14), m["steel_dark"])
        box(f"HeadLens{sx}", (sx * 1.2, -3.22, HT + 0.06), (0.16, 0.02, 0.1), m["lamp"])
        box(f"TailLight{sx}", (sx * 1.6, 3.4, HT - 0.1), (0.12, 0.04, 0.08), m["tail"])
        # rear recoil spades, raised for travel
        plate(f"Spade{sx}", (sx * 0.75, 3.5, 0.85), (0.6, 0.12, 0.7), m["steel"], 0.02)
        tube(f"SpadeRam{sx}", (sx * 0.75, 3.3, 1.15), (sx * 0.75, 3.48, 0.9), 0.04, m["steel"], vertices=6)
    plate("DriverPlate", (-0.6, -2.4, HT + 0.03), (0.9, 0.9, 0.05), m["paint"], 0.01)
    cylinder("DriverHatch", (-0.6, -2.5, HT + 0.07), 0.26, 0.05, m["paint"], vertices=16)
    for k in range(3):
        box(f"DriverScope{k}", (-0.85 + k * 0.25, -2.88, HT + 0.08), (0.16, 0.06, 0.07), m["glass"])
    grille("DeckGrille", (0, -1.8, HT + 0.01), (1.2, 0.5), 5, m["steel_dark"], m["paint"])
    tube("Log", (-1.4, 3.55, HT + 0.05), (1.4, 3.55, HT + 0.05), 0.14, m["wood"], vertices=10, cap_bevel=0.03)

    # turret: a big welded box with a sloped front, set back on the hull
    TY, TZ = 0.75, HT
    cylinder("TurretRing", (0, TY, HT + 0.02), 1.15, 0.06, m["steel_dark"], vertices=28)
    t = side_prism("Turret", [(TY - 1.75, TZ + 0.02), (TY + 2.45, TZ + 0.02), (TY + 2.45, TZ + 1.4), (TY - 1.05, TZ + 1.4),
                              (TY - 1.75, TZ + 0.95)], -1.5, 1.5, m["paint"], 0.04)
    pivot(t, (0, TY, TZ))
    tz1 = TZ + 1.4
    parts = []
    for sx in (-1, 1):
        for k in range(3):
            parts.append(box(f"Weld{sx}{k}", (sx * 1.505, TY - 0.6 + k * 1.0, TZ + 0.72), (0.012, 0.02, 1.3), m["paint_dark"]))
        parts.append(plate(f"SideHatch{sx}", (sx * 1.52, TY + 0.6, TZ + 0.75), (0.04, 0.7, 0.8), m["paint"], 0.01))
        parts.append(box(f"TeamMark{sx}", (sx * 1.535, TY - 0.55, TZ + 1.05), (0.02, 0.9, 0.22), m["team"]))
        parts.append(box(f"Number{sx}", (sx * 1.535, TY + 1.6, TZ + 1.05), (0.02, 0.6, 0.22), m["white"]))
        for k in range(5):
            parts.append(tube(f"Smoke{sx}{k}", (sx * 1.35, TY - 1.5 + k * 0.12, TZ + 1.0), (sx * 1.55, TY - 1.62 + k * 0.12,
                                                                                         TZ + 1.12), 0.045, m["steel_dark"], vertices=8))
        parts.append(plate(f"Locker{sx}", (sx * 1.25, TY + 2.65, TZ + 0.7), (0.6, 0.4, 0.6), m["paint"], 0.02))
    # long gun elevated 12 degrees with a cradle, recuperator and a double-baffle muzzle brake
    elev = math.radians(12)
    gp = (0, TY - 1.7, TZ + 0.78)
    gun = []
    gun.append(plate("GunMantlet", (0, TY - 1.8, TZ + 0.78), (0.9, 0.3, 0.75), m["paint"], 0.03))
    gun.append(tube("Recuperator", (0, TY - 1.9, TZ + 1.08), (0, TY - 2.9, TZ + 1.08), 0.11, m["paint"], vertices=12))
    gun.append(tube("Cradle", (0, TY - 1.9, TZ + 0.78), (0, TY - 3.0, TZ + 0.78), 0.2, m["paint"], vertices=14))
    tip_y = -4.6
    gun.append(tube("Barrel", (0, TY - 3.0, TZ + 0.78), (0, tip_y + 0.5, TZ + 0.78), 0.11, m["paint"], vertices=14))
    gun.append(tube("BarrelFume", (0, TY - 3.6, TZ + 0.78), (0, TY - 4.0, TZ + 0.78), 0.15, m["paint"], vertices=14))
    gun.append(tube("Brake", (0, tip_y + 0.5, TZ + 0.78), (0, tip_y, TZ + 0.78), 0.17, m["steel_dark"], vertices=8))
    for sx in (-1, 1):
        gun.append(box(f"BrakePort{sx}", (sx * 0.17, tip_y + 0.27, TZ + 0.78), (0.03, 0.22, 0.18), m["shadow"]))
    for o in gun:
        turn(o, (elev, 0, 0), gp)
    parts += gun
    # roof: commander's cupola with machine gun, hatches, vents, antenna
    parts.append(cylinder("Cupola", (0.75, TY - 0.2, tz1 + 0.1), 0.38, 0.2, m["paint"], vertices=18))
    parts.append(cylinder("CupolaHatch", (0.75, TY - 0.2, tz1 + 0.22), 0.3, 0.05, m["paint"], vertices=18))
    parts.append(tube("RoofMG", (0.75, TY - 0.55, tz1 + 0.35), (0.75, TY - 1.35, tz1 + 0.35), 0.025, m["steel_dark"], vertices=8))
    parts.append(plate("RoofMGBox", (0.75, TY - 0.5, tz1 + 0.3), (0.16, 0.3, 0.16), m["steel_dark"], 0.01))
    parts.append(cylinder("LoaderHatch", (-0.7, TY + 0.3, tz1 + 0.03), 0.3, 0.05, m["paint"], vertices=16))
    for k in range(2):
        parts.append(cylinder(f"Vent{k}", (-0.6 + k * 1.2, TY + 1.6, tz1 + 0.08), 0.2, 0.16, m["paint_dark"], vertices=14))
    parts.append(plate("Sight", (-0.7, TY - 0.8, tz1 + 0.12), (0.34, 0.4, 0.24), m["paint"], 0.02))
    parts.append(box("SightGlass", (-0.7, TY - 1.01, tz1 + 0.14), (0.26, 0.02, 0.12), m["glass"]))
    parts.append(tube("Antenna", (1.2, TY + 2.0, tz1), (1.2, TY + 2.1, tz1 + 1.8), 0.008, m["steel_dark"], vertices=4))
    for p in parts:
        parent(p, t)
    mz = Vector((0, tip_y - 0.05, TZ + 0.78)) - Vector(gp)
    mz.rotate(Euler((elev, 0, 0)))
    mz += Vector(gp)
    empty("Muzzle", tuple(mz), t)
    finalize(keep=("Turret",))


def builder():
    """Combat engineering vehicle: tracked chassis, armoured crew cab, V dozer blade and a folded crane with a grab."""
    m = _unit_mats()
    TX, TW, WR, WZ = 1.18, 0.55, 0.32, 0.35
    road = [-1.85 + i * 0.86 for i in range(5)]
    for side in (-1, 1):
        _tracks(m, side, side * TX, TW, road, WR, WZ, (2.45, 0.58, 0.28), (-2.5, 0.55, 0.26), 0.9, (-0.9, 0.9), -2.0, 2.1)
    HT = 1.25
    side_prism("Hull", [(-2.6, 0.42), (2.6, 0.42), (2.8, 0.7), (2.8, HT), (-2.2, HT), (-2.85, 0.9), (-2.8, 0.6)],
               -0.95, 0.95, m["paint"], 0.03)
    for sx in (-1, 1):
        plate(f"Fender{sx}", (sx * 1.18, 0.0, HT - 0.06), (0.7, 5.4, 0.05), m["paint"], 0.01)
        box(f"TailLight{sx}", (sx * 1.35, 2.82, HT - 0.1), (0.12, 0.04, 0.08), m["tail"])
    # armoured crew cab with vision blocks (front left)
    side_prism("Cab", [(-2.2, HT), (-0.6, HT), (-0.6, HT + 1.05), (-1.75, HT + 1.05), (-2.2, HT + 0.55)], -1.15, 0.15,
               m["paint"], 0.035)
    for k in range(3):
        g = box(f"CabFront{k}", (-0.95 + k * 0.35, -2.0, HT + 0.82), (0.24, 0.05, 0.1), m["glass"])
        turn(g, (-0.8, 0, 0))
    for sx in (-1.15, 0.15):
        box(f"CabSideGlass{sx}", (sx + (0.01 if sx > 0 else -0.01), -1.2, HT + 0.75), (0.02, 0.4, 0.14), m["glass"])
    cylinder("CabHatch", (-0.5, -1.2, HT + 1.08), 0.25, 0.05, m["paint"], vertices=16)
    box("CabMark", (-1.16, -1.2, HT + 0.4), (0.02, 0.8, 0.18), m["team"])
    cylinder("Beacon", (-0.9, -0.85, HT + 1.15), 0.08, 0.14, m["amber"], vertices=10)
    # V blade on push arms
    for sx in (-1, 1):
        b = side_prism(f"Blade{sx}", [(-3.2, 0.12), (-3.02, 0.12), (-2.92, 0.5), (-2.98, 0.9), (-3.12, 1.05), (-3.22, 1.05),
                                       (-3.1, 0.85), (-3.06, 0.5)], min(0.0, sx * 1.35), max(0.0, sx * 1.35), m["paint"], 0.02)
        turn(b, (0, 0, -sx * 0.22), (0, -3.1, 0.6))
        tube(f"PushArm{sx}", (sx * 0.7, -2.95, 0.45), (sx * 0.85, -2.0, 0.6), 0.07, m["steel_dark"], vertices=8)
        tube(f"Ram{sx}", (sx * 0.5, -2.92, 0.85), (sx * 0.5, -2.2, 1.25), 0.05, m["steel"], vertices=8)
    plate("BladeEdge", (0, -3.15, 0.12), (0.5, 0.14, 0.08), m["steel"], 0.01)
    # crane on a turntable at the back right, boom folded forward along the right side, with a grab
    cylinder("CraneBase", (0.5, 1.7, HT + 0.12), 0.5, 0.24, m["steel_dark"], vertices=18)
    plate("CraneHouse", (0.5, 1.7, HT + 0.55), (0.8, 0.9, 0.65), m["paint"], 0.03)
    boom = plate("Boom", (0.55, 0.3, HT + 1.05), (0.32, 2.9, 0.3), m["stripe"], 0.02)
    turn(boom, (-0.12, 0, 0))
    tube("BoomRam", (0.55, 1.4, HT + 0.85), (0.55, 0.7, HT + 1.15), 0.07, m["steel"], vertices=8)
    plate("Grab", (0.55, -1.25, HT + 0.65), (0.5, 0.35, 0.5), m["steel_dark"], 0.02)
    for k in range(5):
        box(f"BoomHazard{k}", (0.715, 1.1 - k * 0.5, HT + 1.12 - k * 0.06), (0.01, 0.22, 0.28), m["stripe_dark"])
    # stowage: logs, tool boxes, jerry cans, exhaust
    for k in range(2):
        tube(f"Logs{k}", (-1.0, 0.5 + k * 0.32, HT + 0.15), (-0.2, 0.5 + k * 0.32, HT + 0.15), 0.14, m["wood"], vertices=8)
    for k in range(2):
        plate(f"ToolBox{k}", (-0.7, 1.6 + k * 0.6, HT + 0.18), (0.8, 0.5, 0.34), m["paint"], 0.02)
    plate("Jerry", (-1.05, 2.55, HT + 0.2), (0.14, 0.26, 0.38), m["paint_dark"], 0.015)
    plate("Exhaust", (-1.35, 1.9, HT - 0.18), (0.3, 0.55, 0.26), m["rust"], 0.02)
    grille("DeckGrille", (0.0, 2.45, HT + 0.01), (1.3, 0.5), 5, m["steel_dark"], m["paint"])
    finalize()


def oil_truck():
    """6x6 bonneted tanker truck."""
    m = _unit_mats()
    _truck_chassis(m, -3.0, 3.4, (-2.1, 1.0, 2.35))
    _truck_cab(m, -3.55, -1.25, 0.95, 2.6, 1.15, bonnet_len=1.2, bonnet_h=1.7)
    plate("SpareWheel", (0, -1.0, 1.6), (1.6, 0.35, 1.0), m["paint_dark"], 0.03)
    tube("Spare", (0, -0.95, 1.8), (0, -0.75, 1.8), 0.5, m["rubber"], vertices=16, cap_bevel=0.04)
    # rear fenders over the bogie
    for sx in (-1, 1):
        plate(f"RearFender{sx}", (sx * 1.05, 1.68, 1.18), (0.5, 2.6, 0.05), m["paint"], 0.012)
        box(f"Flap{sx}", (sx * 1.05, 3.0, 0.8), (0.48, 0.03, 0.6), m["rubber"])
    # the tank
    secs = [(-0.7, 1.95, 0.0, 0.0), (-0.68, 1.95, 0.55, 0.48), (-0.6, 1.95, 0.9, 0.8), (-0.48, 1.95, 1.0, 0.88),
            (3.25, 1.95, 1.0, 0.88), (3.37, 1.95, 0.9, 0.8), (3.45, 1.95, 0.55, 0.48), (3.47, 1.95, 0.0, 0.0)]
    loft("Tank", secs, m["paint"], ring=22, power=2.2)
    for k, y in enumerate((-0.3, 0.9, 2.1, 3.1)):
        loft(f"TankRing{k}", [(y - 0.05, 1.95, 1.02, 0.9), (y + 0.05, 1.95, 1.02, 0.9)], m["paint_dark"], ring=22, power=2.2)
    loft("TankBand", [(1.35, 1.95, 1.01, 0.89), (1.65, 1.95, 1.01, 0.89)], m["team"], ring=22, power=2.2, cap=False)
    for sx in (-1, 1):
        box(f"Placard{sx}", (sx * 1.0, 2.55, 1.8), (0.02, 0.4, 0.3), m["red"])
        box(f"Stencil{sx}", (sx * 1.0, 0.3, 1.85), (0.02, 0.8, 0.12), m["white"])
        for k in range(3):
            plate(f"Saddle{sx}{k}", (sx * 0.62, -0.1 + k * 1.55, 1.16), (0.2, 0.25, 0.3), m["steel_dark"], 0.01)
    plate("Walkway", (0, 1.4, 2.86), (0.55, 3.0, 0.05), m["steel"], 0.005)
    for k, y in enumerate((0.3, 1.4, 2.5)):
        cylinder(f"Manhole{k}", (0, y, 2.9), 0.24, 0.08, m["steel"], vertices=14)
    for sx in (-1, 1):
        railing(f"TopRail{sx}", [(sx * 0.3, 0.0, 2.88), (sx * 0.3, 2.8, 2.88)], 0.5, m["steel"], post_every=0.95)
        tube(f"Outlet{sx}", (sx * 0.45, 3.35, 1.15), (sx * 0.45, 3.65, 1.15), 0.07, m["steel"], vertices=8)
        cylinder(f"Valve{sx}", (sx * 0.45, 3.65, 1.3), 0.09, 0.05, m["red"], vertices=10)
        box(f"TailLight{sx}", (sx * 1.0, 3.55, 0.9), (0.18, 0.03, 0.1), m["tail"])
        tube(f"Hose{sx}", (sx * 1.05, -0.4, 1.2), (sx * 1.05, 0.8, 1.2), 0.09, m["rubber"], vertices=8)
    ladder("Ladder", (0.7, 3.47, 0.8), 2.05, m["steel"], facing="y")
    tube("Exhaust", (1.0, -1.3, 1.5), (1.0, -1.3, 2.9), 0.06, m["rust"], vertices=8)
    finalize()


def flak_truck():
    """6x6 truck carrying a twin 23 mm anti-aircraft gun mount with a small tracking radar."""
    m = _unit_mats()
    _truck_chassis(m, -3.0, 3.2, (-2.1, 0.9, 2.2))
    _truck_cab(m, -3.55, -1.25, 0.95, 2.6, 1.15, bonnet_len=1.2, bonnet_h=1.7)
    # flatbed with drop sides
    plate("Bed", (0, 1.0, 1.15), (2.3, 4.3, 0.12), m["paint"], 0.01)
    for sx in (-1, 1):
        plate(f"BedSide{sx}", (sx * 1.13, 1.0, 1.45), (0.05, 4.3, 0.5), m["paint"], 0.008)
        for k in range(4):
            box(f"BedRib{sx}{k}", (sx * 1.16, -0.8 + k * 1.2, 1.45), (0.02, 0.06, 0.5), m["paint_dark"])
        plate(f"AmmoCrate{sx}", (sx * 0.8, 2.8, 1.38), (0.45, 0.7, 0.35), m["paint_dark"], 0.02)
        box(f"TailLight{sx}", (sx * 1.0, 3.17, 0.9), (0.18, 0.03, 0.1), m["tail"])
    plate("BedBack", (0, 3.13, 1.45), (2.3, 0.05, 0.5), m["paint"], 0.008)
    box("BedMark", (0, 3.16, 1.45), (1.0, 0.02, 0.2), m["team"])
    plate("BedFront", (0, -1.1, 1.6), (2.3, 0.1, 0.8), m["paint"], 0.01)
    # gun mount on a ring (moving part 'Turret')
    TY = 0.9
    cylinder("MountRing", (0, TY, 1.3), 0.95, 0.1, m["steel_dark"], vertices=24)
    t = cylinder("Turret", (0, TY, 1.42), 0.85, 0.15, m["paint"], vertices=24)
    parts = []
    parts.append(plate("Carriage", (0, TY + 0.1, 1.7), (1.1, 1.2, 0.4), m["paint"], 0.03))
    for sx in (-1, 1):
        parts.append(plate(f"Seat{sx}", (sx * 0.65, TY + 0.6, 1.95), (0.35, 0.35, 0.08), m["canvas"], 0.02))
        parts.append(plate(f"SeatBack{sx}", (sx * 0.65, TY + 0.8, 2.15), (0.35, 0.06, 0.35), m["canvas"], 0.02))
        parts.append(plate(f"Shield{sx}", (sx * 0.62, TY - 0.45, 2.1), (0.05, 0.8, 0.75), m["paint"], 0.01))
        parts.append(box(f"ShieldMark{sx}", (sx * 0.65, TY - 0.45, 2.2), (0.02, 0.5, 0.16), m["team"]))
    elev = math.radians(35)
    gp = (0, TY - 0.1, 2.05)
    gun = [plate("Cradle", (0, TY - 0.1, 2.05), (0.62, 0.9, 0.35), m["paint_dark"], 0.02)]
    for sx in (-1, 1):
        x = sx * 0.2
        gun.append(plate(f"Receiver{sx}", (x, TY - 0.3, 2.12), (0.16, 0.9, 0.2), m["steel_dark"], 0.01))
        gun.append(tube(f"Barrel{sx}", (x, TY - 0.75, 2.12), (x, TY - 2.45, 2.12), 0.035, m["steel_dark"], vertices=8))
        gun.append(tube(f"Jacket{sx}", (x, TY - 0.75, 2.12), (x, TY - 1.3, 2.12), 0.06, m["paint_dark"], vertices=10))
        gun.append(tube(f"FlashHider{sx}", (x, TY - 2.45, 2.12), (x, TY - 2.65, 2.12), 0.05, m["steel_dark"], vertices=8))
        gun.append(plate(f"Mag{sx}", (x + sx * 0.18, TY - 0.15, 2.12), (0.2, 0.4, 0.3), m["paint"], 0.015))
    for o in gun:
        turn(o, (elev, 0, 0), gp)
    parts += gun
    # small tracking radar on a mast behind the guns
    parts.append(tube("RadarMast", (0, TY + 0.7, 1.75), (0, TY + 0.7, 2.6), 0.05, m["steel"], vertices=8))
    parts.append(dish("RadarDish", (0, TY + 0.65, 2.75), 0.38, 0.12, m["paint"], tilt=(-1.1, 0, 0)))
    parts.append(tube("RadarFeed", (0, TY + 0.6, 2.75), (0, TY + 0.35, 2.85), 0.015, m["steel"], vertices=5))
    for p in parts:
        parent(p, t)
    mz = Vector((0, TY - 2.7, 2.12)) - Vector(gp)
    mz.rotate(Euler((elev, 0, 0)))
    mz += Vector(gp)
    empty("Muzzle", tuple(mz), t)
    finalize(keep=("Turret",))


# =========================================================================== buildings

def _sandbags(prefix, a, b, m, layers=3, bag=(0.55, 0.32, 0.17)):
    """A low wall of sandbags from a to b (x, y), staggered courses."""
    ax, ay = a
    bx, by = b
    length = math.hypot(bx - ax, by - ay)
    ang = math.atan2(by - ay, bx - ax)
    n = max(int(length / bag[0]), 1)
    out = []
    for l in range(layers):
        off = 0.5 if l % 2 else 0.0
        for i in range(n - (1 if off else 0)):
            t = (i + 0.5 + off) / n
            o = plate(f"{prefix}{l}_{i}", (ax + (bx - ax) * t, ay + (by - ay) * t, bag[2] * (l + 0.5)),
                      (bag[0] * 0.96, bag[1], bag[2]), m["sand"] if (i + l) % 3 else m["sand_dark"], 0.05)
            turn(o, (0, 0, ang))
            out.append(o)
    return out


def _fins(prefix, x0, x1, y, z0, z1, every, m, depth=0.35, width=0.3):
    """Vertical concrete fins in front of a facade facing -Y: the brutalist rhythm."""
    n = int(round((x1 - x0) / every))
    for i in range(n + 1):
        x = x0 + i * (x1 - x0) / n
        plate(f"{prefix}{i}", (x, y - depth / 2, (z0 + z1) / 2), (width, depth, z1 - z0), m["concrete"], 0.02)


def _vault(name, half_w, y0, y1, z0, rise, mat, segs=16):
    """Arched roof: a circular segment of width 2*half_w and height `rise` over z0, extruded from y0 to y1."""
    r = (half_w ** 2 + rise ** 2) / (2 * rise)
    a0 = math.asin(half_w / r)
    prof = [(-half_w, z0)]
    for i in range(segs + 1):
        a = -a0 + 2 * a0 * i / segs
        prof.append((r * math.sin(a), z0 + rise - r + r * math.cos(a)))
    prof.append((half_w, z0))
    prof = list(dict.fromkeys(prof))
    o = side_prism(name, prof, y0, y1, mat, 0.0)
    turn(o, (0, 0, -HALF_PI), (0, 0, 0))
    return o


def _floodlight(prefix, x, y, z, m, h=6.0):
    tube(f"LightPole{prefix}", (x, y, z), (x, y, z + h), 0.07, m["steel"], vertices=8)
    plate(f"LightHead{prefix}", (x, y - 0.2, z + h), (0.6, 0.3, 0.16), m["steel_dark"], 0.01)
    box(f"LightLens{prefix}", (x, y - 0.2, z + h - 0.08), (0.5, 0.24, 0.02), m["light"])


def _water_tower(prefix, x, y, z, m, h=2.2, r=0.6):
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        tube(f"{prefix}Leg{k}", (x + math.cos(a) * r * 0.9, y + math.sin(a) * r * 0.9, z), (x + math.cos(a) * r * 0.75,
             y + math.sin(a) * r * 0.75, z + h), 0.04, m["steel"], vertices=6)
    cylinder(f"{prefix}Tank", (x, y, z + h + 0.5), r, 1.0, m["cladding"], vertices=16)
    cone(f"{prefix}Roof", (x, y, z + h + 1.1), r + 0.05, 0.08, 0.25, m["cladding_dark"], vertices=16)


def _searchlight(name, x, y, z, m):
    """Searchlight on a short post (moving part 'Scan<n>' sweeps around Z)."""
    cylinder(name + "Post", (x, y, z + 0.25), 0.06, 0.5, m["steel"], vertices=8)
    lamp = cylinder(name, (x, y, z + 0.6), 0.2, 0.36, m["steel_dark"], vertices=12, rotation=(HALF_PI, 0, 0))
    lens = cylinder(name + "Lens", (x, y - 0.19, z + 0.6), 0.16, 0.03, m["light"], vertices=12, rotation=(HALF_PI, 0, 0))
    parent(lens, lamp)
    return lamp


def hq():
    """Command headquarters: brutalist stepped concrete block with fins, a portico and a radar on the tower."""
    m = _bld_mats()
    z = _slab(12, 12, m)
    # podium (two floors) with fins and recessed ribbon windows
    _concrete_block("Podium", -5.4, 5.4, -4.2, 5.0, z, z + 3.6, m)
    window_band("PodWinL", -5.0, -1.9, -4.2, z + 2.6, 0.8, m, 4)
    window_band("PodWinR", 1.9, 5.0, -4.2, z + 2.6, 0.8, m, 4)
    window_band("PodWinSL", -3.6, 4.4, -5.4, z + 2.6, 0.8, m, 8, axis="y")
    window_band("PodWinSR", -3.6, 4.4, 5.4, z + 2.6, 0.8, m, 8, facing=1, axis="y")
    _fins("PodFin", -5.2, 5.2, -4.2, z + 1.9, z + 3.5, 1.3, m, depth=0.3, width=0.22)
    plate("PodCornice", (0, 0.4, z + 3.65), (11.0, 9.4, 0.25), m["concrete_dark"], 0.02)
    # upper block set back, deep window slots between heavy fins
    _concrete_block("Upper", -3.9, 3.9, -2.4, 4.2, z + 3.6, z + 6.8, m)
    window_band("UpWin", -3.5, 3.5, -2.4, z + 5.2, 1.6, m, 8)
    _fins("UpFin", -3.9, 3.9, -2.4, z + 3.7, z + 6.7, 0.98, m, depth=0.45, width=0.26)
    plate("UpCornice", (0, 0.9, z + 6.9), (8.2, 7.0, 0.25), m["concrete_dark"], 0.02)
    # command tower with a glazed observation band
    _concrete_block("Tower", -1.6, 1.6, 0.4, 3.6, z + 6.8, z + 9.4, m)
    plate("TowerGlass", (0, 2.0, z + 8.6), (3.25, 3.25, 0.8), m["glass"], 0.0)
    plate("TowerRoof", (0, 2.0, z + 9.5), (3.7, 3.7, 0.2), m["concrete_dark"], 0.02)
    # rotating radar (moving part 'Radar'): lattice array on a pedestal
    zr = z + 9.6
    cylinder("RadarPedestal", (0, 2.0, zr + 0.3), 0.25, 0.6, m["steel"], vertices=12)
    radar = cylinder("Radar", (0, 2.0, zr + 0.7), 0.35, 0.2, m["steel_dark"], vertices=12)
    rparts = [plate("RadarBeam", (0, 2.0, zr + 0.85), (0.25, 0.25, 0.3), m["steel"], 0.01)]
    for i in range(3):
        rparts.append(plate(f"RadarBar{i}", (0, 1.9, zr + 1.0 + i * 0.3), (4.0, 0.1, 0.1), m["steel"], 0.01))
    for k in range(9):
        rparts.append(box(f"RadarRung{k}", (-1.9 + k * 0.475, 1.9, zr + 1.3), (0.04, 0.06, 0.62), m["steel"]))
    for p in rparts:
        parent(p, radar)
    # entrance: portico on square columns over a vehicle door, red banners
    _roll_door(0, -4.2, z, 2.8, 2.6, m)
    plate("Portico", (0, -5.0, z + 3.2), (5.0, 1.8, 0.35), m["concrete"], 0.02)
    for sx in (-1, 1):
        plate(f"PorticoCol{sx}", (sx * 2.2, -5.6, z + 1.6), (0.45, 0.45, 3.2), m["concrete"], 0.02)
        plate(f"Banner{sx}", (sx * 3.6, -4.26, z + 2.0), (1.0, 0.06, 2.6), m["team"], 0.005)
        box(f"BannerRod{sx}", (sx * 3.6, -4.3, z + 3.32), (1.2, 0.04, 0.04), m["steel"])
    plate("Emblem", (0, -5.92, z + 3.2), (1.6, 0.05, 0.25), m["team"], 0.01)
    # roof plant: water tank, vents, antennas, AC units
    _water_tower("WaterTower", -4.2, 3.6, z + 3.8, m, h=1.2, r=0.55)
    for k, x in enumerate((-2.6, 2.6)):
        plate(f"RoofVent{k}", (x, 4.3, z + 4.05), (0.9, 0.6, 0.6), m["cladding_dark"], 0.02)
        ac_unit(f"AC{k}", (x, 4.2, z + 5.4), m, facing=1)
    tube("Spire", (-1.2, 3.3, z + 9.6), (-1.2, 3.3, z + 12.0), 0.04, m["steel"], vertices=6)
    sphere("SpireLight", (-1.2, 3.3, z + 12.05), 0.1, m["amber"], segments=8)
    for sx in (-1, 1):
        cylinder(f"Loudspeaker{sx}", (sx * 3.5, -2.4, z + 7.0), 0.15, 0.3, m["steel_dark"], vertices=10, rotation=(HALF_PI, 0, 0))
    # perimeter: sandbag emplacement, jersey barriers, floodlights, flag
    _sandbags("BagsL", (-5.8, -5.0), (-3.2, -5.8), m)
    _sandbags("BagsR", (3.2, -5.8), (5.2, -5.2), m)
    jersey("BarrierL", (-5.8, -3.6), (-5.8, 1.0), m["concrete"])
    _floodlight("L", -5.6, 5.6, z, m)
    _floodlight("R", 5.6, 5.6, z, m)
    _flag(5.4, -4.6, z, m)
    empty("Exit", (0, -6.6, 0))
    finalize(keep=("Radar",))


def power_plant():
    """Thermal power plant: hyperbolic cooling tower with a fan (Fan0), turbine hall, stacks and a switchyard."""
    m = _bld_mats()
    z = _slab(8, 8, m)
    cx, cy = -1.65, 1.65
    prof = [(2.15, z + 0.9), (1.95, z + 2.2), (1.62, z + 3.8), (1.5, z + 4.8), (1.55, z + 5.6), (1.68, z + 6.4)]
    lathe("CoolingTower", prof, (cx, cy), m["concrete"], segs=28)
    lathe("CoolingInner", [(r - 0.12, zz) for r, zz in reversed(prof)], (cx, cy), m["concrete_dark"], segs=28)
    lathe("CoolingLip", [(1.68, z + 6.4), (1.72, z + 6.5), (1.56, z + 6.5), (1.56, z + 6.4)], (cx, cy), m["concrete"], segs=28,
          smooth=False)
    lathe("CoolingBand", [(1.59, z + 5.0), (1.62, z + 5.0), (1.66, z + 5.6), (1.63, z + 5.6)], (cx, cy), m["team"], segs=28)
    # diagonal support columns under the shell
    for k in range(14):
        a = 2 * math.pi * k / 14
        a2 = a + 2 * math.pi / 28
        tube(f"Column{k}", (cx + math.cos(a) * 2.2, cy + math.sin(a) * 2.2, z), (cx + math.cos(a2) * 2.12, cy + math.sin(a2) * 2.12,
                                                                                  z + 0.95), 0.07, m["concrete"], vertices=6)
    cylinder("CoolingBasin", (cx, cy, z + 0.15), 2.0, 0.3, m["concrete_dark"], vertices=28)
    cylinder("Fill", (cx, cy, z + 5.9), 1.45, 0.08, m["steel_dark"], vertices=24)
    _fan("Fan0", (cx, cy, z + 6.05), 1.2, m, blades=6)
    # turbine hall
    X0, X1, Y0, Y1 = 0.3, 3.9, -3.8, 0.4
    plate("HallPlinth", ((X0 + X1) / 2, (Y0 + Y1) / 2, z + 0.5), (X1 - X0, Y1 - Y0, 1.0), m["concrete"], 0.02)
    _cladding("HallF", X0, X1, Y0, z + 1.0, z + 3.4, m)
    _cladding("HallB", X0, X1, Y1, z + 1.0, z + 3.4, m, facing=1)
    _cladding_side("HallL", Y0, Y1, X0, z + 1.0, z + 3.4, m, facing=-1)
    _cladding_side("HallR", Y0, Y1, X1, z + 1.0, z + 3.4, m, facing=1)
    side_prism("HallRoof", [(Y0 - 0.15, z + 3.4), (Y1 + 0.15, z + 3.4), (Y1 + 0.15, z + 3.55), ((Y0 + Y1) / 2, z + 3.95),
                            (Y0 - 0.15, z + 3.55)], X0 - 0.15, X1 + 0.15, m["cladding_dark"], 0.02)
    _roll_door(2.1, Y0, z, 1.6, 2.4, m)
    window_band("HallWin", X0 + 0.3, X1 - 0.3, Y0 - 0.06, z + 3.0, 0.4, m, 4)
    plate("HallMark", (0.9, Y0 - 0.08, z + 2.0), (0.8, 0.04, 0.8), m["team"], 0.005)
    # two brick-red and concrete smoke stacks with ladders
    for k, (x, y) in enumerate(((3.3, 1.4), (3.3, 2.9))):
        lathe(f"Stack{k}", [(0.42, z), (0.36, z + 3.0), (0.3, z + 6.2), (0.3, z + 6.3)], (x, y), m["concrete"], segs=14)
        lathe(f"StackBand{k}", [(0.335, z + 5.4), (0.32, z + 5.9)], (x, y), m["red"], segs=14)
        cylinder(f"StackTop{k}", (x, y, z + 6.32), 0.3, 0.06, m["steel_dark"], vertices=14)
    ladder("StackLadder", (3.3, 1.02, z + 0.1), 5.6, m["steel"], cage=False)
    # switchyard: transformers and insulators behind a fence
    for k, x in enumerate((-3.2, -1.9)):
        plate(f"Transformer{k}", (x, -2.6, z + 0.6), (1.0, 0.8, 1.2), m["cladding_dark"], 0.02)
        for j in range(3):
            for i in range(3):
                cylinder(f"Insulator{k}{j}{i}", (x - 0.3 + j * 0.3, -2.6, z + 1.3 + i * 0.1), 0.07 - (i % 2) * 0.02, 0.06,
                         m["insulator"], vertices=8)
        for f in range(6):
            box(f"Radiator{k}{f}", (x + 0.52, -2.95 + f * 0.14, z + 0.6), (0.05, 0.06, 0.9), m["frame"])
    for k in range(3):
        tube(f"Gantry{k}", (-3.7 + k * 1.3, -3.5, z), (-3.7 + k * 1.3, -3.5, z + 2.6), 0.05, m["steel"], vertices=6)
    tube("GantryBeam", (-3.7, -3.5, z + 2.6), (-1.1, -3.5, z + 2.6), 0.05, m["steel"], vertices=6)
    railing("Fence", [(-3.9, -1.6, z), (-0.2, -1.6, z), (-0.2, -3.9, z)], 1.4, m["steel"], post_every=1.2)
    tube("SteamPipe", (cx + 1.6, cy - 0.6, z + 1.4), (X0, -0.6, z + 1.4), 0.18, m["steel"], vertices=10)
    tube("SteamPipe2", (X0 + 0.6, 0.4, z + 2.2), (X0 + 0.6, 1.4, z + 2.2), 0.15, m["steel"], vertices=10)
    finalize()


def barracks():
    """Barracks: two-storey concrete block with a guard tower, sandbagged front and a parade flag."""
    m = _bld_mats()
    z = _slab(10, 8, m)
    X0, X1, Y0, Y1 = -4.6, 2.2, -2.0, 3.6
    _concrete_block("Block", X0, X1, Y0, Y1, z, z + 5.4, m)
    plate("FloorBand", ((X0 + X1) / 2, (Y0 + Y1) / 2, z + 2.7), (X1 - X0 + 0.1, Y1 - Y0 + 0.1, 0.18), m["concrete_dark"], 0.01)
    for f in range(2):
        zz = z + f * 2.7 + 1.65
        window_band(f"WinF{f}a", X0 + 0.4, -2.8, Y0, zz, 0.9, m, 2)
        window_band(f"WinF{f}b", -0.8 if f == 0 else -2.4, X1 - 0.4, Y0, zz, 0.9, m, 3 if f == 0 else 4)
        window_band(f"WinS{f}", Y0 + 0.5, Y1 - 0.5, X0, zz, 0.9, m, 4, axis="y")
        window_band(f"WinB{f}", X0 + 0.4, X1 - 0.4, Y1, zz, 0.9, m, 5, facing=1)
    _parapet("Parapet", X0, X1, Y0, Y1, z + 5.4, m, h=0.35)
    _roll_door(-1.8, Y0, z, 1.8, 2.3, m)
    plate("Porch", (-1.8, Y0 - 0.6, z + 2.6), (2.6, 1.2, 0.15), m["concrete"], 0.01)
    for sx in (-1, 1):
        plate(f"PorchWall{sx}", (-1.8 + sx * 1.25, Y0 - 0.6, z + 1.3), (0.15, 1.2, 2.6), m["concrete"], 0.01)
    plate("Banner", (0.8, Y0 - 0.04, z + 3.9), (2.2, 0.05, 1.6), m["team"], 0.005)
    plate("Stencil", (-1.8, Y0 - 1.22, z + 2.5), (1.6, 0.04, 0.12), m["white"], 0.005)
    # roof: water tanks, vents, antenna
    _water_tower("Tank", -3.6, 2.6, z + 5.4, m, h=0.6, r=0.5)
    for k, x in enumerate((-1.6, 0.6)):
        plate(f"RoofVent{k}", (x, 2.4, z + 5.8), (0.8, 0.6, 0.8), m["cladding_dark"], 0.02)
    tube("Antenna", (1.6, 3.0, z + 5.4), (1.6, 3.0, z + 8.0), 0.03, m["steel"], vertices=5)
    for k, y in enumerate((-0.6, 1.8)):
        ac_unit(f"AC{k}", (-3.4 + k * 2.4, Y1, z + 4.2), m, facing=1)
    # guard tower (front right): steel legs, braced, a sandbagged hut with a searchlight
    tx, ty = 3.6, -2.4
    for sx in (-1, 1):
        for sy in (-1, 1):
            tube(f"TowerLeg{sx}{sy}", (tx + sx * 0.75, ty + sy * 0.75, z), (tx + sx * 0.6, ty + sy * 0.6, z + 4.2), 0.07,
                 m["steel"], vertices=6)
    for h in (1.4, 2.8):
        for k, (a, b) in enumerate((((-1, -1), (1, -1)), ((1, -1), (1, 1)), ((1, 1), (-1, 1)), ((-1, 1), (-1, -1)))):
            f = 0.75 - 0.15 * h / 4.2
            tube(f"Brace{h}{k}", (tx + a[0] * f, ty + a[1] * f, z + h), (tx + b[0] * f, ty + b[1] * f, z + h), 0.035, m["steel"],
                 vertices=5)
    plate("TowerFloor", (tx, ty, z + 4.25), (1.8, 1.8, 0.12), m["frame"], 0.01)
    for k, (dx, dy, w, d) in enumerate(((0, -0.85, 1.8, 0.12), (0, 0.85, 1.8, 0.12), (-0.85, 0, 0.12, 1.8), (0.85, 0, 0.12, 1.8))):
        plate(f"TowerWall{k}", (tx + dx, ty + dy, z + 4.75), (w, d, 0.9), m["cladding_dark"], 0.01)
    for k in range(4):
        plate(f"TowerPost{k}", (tx + (k % 2 - 0.5) * 1.7, ty + (k // 2 - 0.5) * 1.7, z + 5.5), (0.1, 0.1, 0.8), m["steel"], 0.0)
    side_prism("TowerRoof", [(ty - 1.1, z + 5.9), (ty + 1.1, z + 5.9), (ty + 1.1, z + 6.0), (ty, z + 6.4), (ty - 1.1, z + 6.0)],
               tx - 1.1, tx + 1.1, m["cladding"], 0.02)
    ladder("TowerLadder", (tx, ty + 0.95, z), 4.25, m["steel"])
    lamp = box("TowerLamp", (tx + 0.7, ty - 0.95, z + 5.4), (0.3, 0.3, 0.25), m["steel_dark"])
    box("TowerLampLens", (tx + 0.7, ty - 1.11, z + 5.4), (0.24, 0.02, 0.18), m["light"])
    # sandbagged front, flag
    _sandbags("BagsL", (-4.8, -3.4), (-3.0, -3.4), m)
    _sandbags("BagsR", (-0.6, -3.4), (2.4, -3.4), m)
    _flag(-4.6, 3.6, z, m, 6.0)
    empty("Exit", (-1.8, -4.6, 0))
    finalize()


def refinery():
    """Oil refinery: horizontal storage tanks on cradles, a distillation column, control block and truck dock."""
    m = _bld_mats()
    z = _slab(12, 10, m)
    for i, y in enumerate((-2.4, 1.6)):
        loft(f"OilTank{i}", [(-5.6, z + 1.9, 0.0, 0.0), (-5.55, z + 1.9, 1.0, 1.0), (-5.4, z + 1.9, 1.38, 1.38),
                             (-5.2, z + 1.9, 1.48, 1.48), (-1.2, z + 1.9, 1.48, 1.48), (-1.0, z + 1.9, 1.38, 1.38),
                             (-0.85, z + 1.9, 1.0, 1.0), (-0.8, z + 1.9, 0.0, 0.0)], m["white"], ring=24, power=2.0)
        o = bpy_obj(f"OilTank{i}")
        for v in o.data.vertices:       # loft runs along Y: swap so the tank lies along X at row y
            v.co.x, v.co.y = v.co.y, v.co.x + y
        for x in (-4.8, -1.6):
            plate(f"Cradle{i}{x}", (x, y, z + 0.4), (0.5, 2.6, 0.8), m["concrete"], 0.02)
        tube(f"TankTeam{i}", (-3.45, y, z + 1.9), (-2.95, y, z + 1.9), 1.5, m["team"], vertices=24)
        for k, x in enumerate((-4.4, -2.0)):
            tube(f"TankWeld{i}{k}", (x - 0.03, y, z + 1.9), (x + 0.03, y, z + 1.9), 1.495, m["concrete_dark"], vertices=24)
        plate(f"TankWalk{i}", (-3.2, y, z + 3.42), (4.0, 0.5, 0.05), m["frame"], 0.005)
        railing(f"TankRail{i}", [(-5.2, y - 0.25, z + 3.45), (-1.2, y - 0.25, z + 3.45)], 0.8, m["stripe"], post_every=1.0)
        cylinder(f"Manhole{i}", (-2.4, y, z + 3.45), 0.25, 0.1, m["steel"], vertices=12)
        tube(f"TankPipe{i}", (-0.8, y, z + 0.9), (0.4, y, z + 0.9), 0.14, m["steel"], vertices=10)
        cylinder(f"TankValve{i}", (-0.3, y, z + 0.9), 0.2, 0.08, m["red"], vertices=12, rotation=(0, HALF_PI, 0))
    ladder("TankLadder", (-3.2, -0.6, z), 3.4, m["steel"], facing="x")
    # distillation column with platforms, and the flare stack
    cx, cy = 4.2, 3.4
    lathe("Column", [(0.7, z), (0.7, z + 8.4), (0.55, z + 8.8), (0.2, z + 9.0)], (cx, cy), m["steel"], segs=18)
    for k, h in enumerate((2.6, 5.2, 7.6)):
        cylinder(f"Platform{k}", (cx, cy, z + h), 1.1, 0.08, m["frame"], vertices=18)
        pts = [(cx + 1.1 * math.cos(a), cy + 1.1 * math.sin(a), z + h) for a in [j * 2 * math.pi / 12 for j in range(13)]]
        railing(f"PlatRail{k}", pts, 0.8, m["stripe"], post_every=1.0)
    ladder("ColLadder", (cx - 0.85, cy, z), 7.6, m["steel"], facing="x")
    tube("Flare", (5.4, 1.4, z), (5.4, 1.4, z + 9.2), 0.15, m["steel_dark"], vertices=8)
    cylinder("ChimneyGlow", (5.4, 1.4, z + 9.3), 0.2, 0.2, m["light"], vertices=8)
    # control block and pipe rack
    _concrete_block("Control", 0.2, 2.8, 1.6, 4.6, z, z + 3.0, m)
    window_band("CtrlWin", 0.5, 2.5, 1.6, z + 2.0, 0.7, m, 3)
    plate("CtrlRoof", (1.5, 3.1, z + 3.05), (2.8, 3.2, 0.12), m["concrete_dark"], 0.01)
    ac_unit("CtrlAC", (1.5, 4.6, z + 1.8), m, facing=1)
    for k, x in enumerate((-0.4, 1.4, 3.2)):
        for y in (0.4, 1.2):
            tube(f"RackLeg{k}{y}", (x, y, z), (x, y, z + 2.6), 0.06, m["frame"], vertices=6)
        tube(f"RackBeam{k}", (x, 0.4, z + 2.6), (x, 1.2, z + 2.6), 0.06, m["frame"], vertices=6)
    for k in range(3):
        tube(f"RackPipe{k}", (-0.8, 0.55 + k * 0.25, z + 2.75), (cx - 0.5, 0.55 + k * 0.25, z + 2.75), 0.09 - k * 0.015,
             m["steel"] if k != 1 else m["cladding"], vertices=10)
    # truck dock with hopper and two pump pistons (moving parts)
    box("DockPad", (2.6, -2.6, z + 0.005), (5.0, 4.0, 0.01), m["asphalt"])
    for sx in (-1, 1):
        box(f"DockLine{sx}", (2.6 + sx * 2.3, -2.6, z + 0.012), (0.15, 4.0, 0.005), m["stripe"])
    plate("Hopper", (2.6, -0.4, z + 1.1), (2.8, 1.0, 1.6), m["cladding"], 0.03)
    for k in range(5):
        box(f"HopperRib{k}", (1.4 + k * 0.6, -0.92, z + 1.1), (0.06, 0.04, 1.55), m["cladding_dark"])
    for i, x in enumerate((1.9, 3.3)):
        cylinder(f"PistonSleeve{i}", (x, -0.4, z + 2.2), 0.24, 0.5, m["steel_dark"], vertices=12)
        cylinder(f"Piston{i}", (x, -0.4, z + 2.6), 0.14, 0.9, m["steel"], vertices=12)
    box("DockMark", (2.6, -0.92, z + 1.7), (2.6, 0.02, 0.2), m["team"])
    _sandbags("DockBags", (-0.4, -4.6), (-0.4, -1.4), m, layers=2)
    empty("Dock", (2.6, -2.6, 0))
    empty("Exit", (2.6, -5.8, 0))
    finalize()


def war_factory():
    """Vehicle plant: barrel-vaulted assembly hall in concrete and rusted steel, heavy door between buttresses."""
    m = _bld_mats()
    z = _slab(14, 12, m)
    X0, X1, Y0, Y1 = -6.3, 6.3, -4.6, 5.4
    WH = 4.6
    _concrete_block("HallWalls", X0, X1, Y0, Y1, z, z + WH, m)
    # vault: an arched roof along Y (a circular segment), with ribs and a skylight strip on the crown
    _vault("Vault", (X1 - X0) / 2 + 0.15, Y0 - 0.15, Y1 + 0.15, z + WH, 2.0, m["cladding_dark"])
    for k in range(6):
        y = Y0 + 0.2 + k * (Y1 - Y0 - 0.4) / 5
        _vault(f"VaultRib{k}", (X1 - X0) / 2 + 0.25, y - 0.1, y + 0.1, z + WH - 0.05, 2.1, m["concrete"])
    plate("Skylight", (0, (Y0 + Y1) / 2, z + WH + 2.0), (1.6, Y1 - Y0 - 0.6, 0.12), m["skylight"], 0.01)
    for k in range(2):
        cylinder(f"VentBase{k}", (0, -1.5 + k * 4.0, z + WH + 2.1), 0.45, 0.3, m["steel_dark"], vertices=16)
        _fan(f"Fan{k}", (0, -1.5 + k * 4.0, z + WH + 2.3), 0.4, m)
    # front: heavy sliding door between buttresses, banners, a hazard-striped apron
    _roll_door(0, Y0, z, 6.6, 4.2, m)
    for sx in (-1, 1):
        plate(f"Buttress{sx}", (sx * 3.9, Y0 - 0.45, z + 2.6), (0.9, 0.9, 5.2), m["concrete"], 0.03)
        side_prism(f"ButtressCap{sx}", [(Y0 - 0.9, z + 5.2), (Y0, z + 5.2), (Y0, z + 5.8)], sx * 3.9 - 0.45, sx * 3.9 + 0.45,
                   m["concrete"], 0.02)
        plate(f"Banner{sx}", (sx * 5.3, Y0 - 0.04, z + 2.8), (1.1, 0.05, 2.8), m["team"], 0.005)
        box(f"Hazard{sx}", (sx * 3.6, Y0 - 0.85, z + 0.006), (0.35, 1.2, 0.01), m["stripe"])
        _floodlight(f"F{sx}", sx * 4.6, Y0 - 1.0, z, m, h=5.0)
    plate("DoorSign", (0, Y0 - 0.08, z + 4.6), (4.0, 0.05, 0.4), m["team"], 0.005)
    # side annex (offices) on the right, with windows and a stair
    window_band("SideWinL", Y0 + 0.6, Y1 - 0.6, X0, z + 3.4, 0.6, m, 8, axis="y")
    window_band("SideWinR", Y0 + 0.6, Y1 - 0.6, X1, z + 3.4, 0.6, m, 8, facing=1, axis="y")
    # back: chimney, fuel tank, crates
    lathe("Chimney", [(0.5, z), (0.42, z + 5.0), (0.36, z + 8.6), (0.36, z + 8.7)], (5.0, 5.0), m["concrete"], segs=14)
    lathe("ChimneyBand", [(0.375, z + 7.6), (0.365, z + 8.1)], (5.0, 5.0), m["red"], segs=14)
    tube("FuelTank", (-5.6, 5.75, z + 0.6), (-3.4, 5.75, z + 0.6), 0.45, m["cladding_dark"], vertices=16, cap_bevel=0.1)
    for k, x in enumerate((-5.2, -3.8)):
        plate(f"FuelCradle{k}", (x, 5.75, z + 0.25), (0.25, 0.8, 0.5), m["concrete"], 0.01)
    for k in range(3):
        plate(f"Crate{k}", (2.6 + k * 0.9, -5.4, z + 0.35), (0.8, 0.8, 0.7), m["cladding_dark"], 0.02)
    _sandbags("Bags", (-6.6, -5.0), (-4.8, -5.8), m, layers=2)
    empty("Exit", (0, -7.5, 0))
    finalize()


def bunker():
    """Octagonal concrete pillbox with a gun slit, earth-and-sandbag roof and a sweeping searchlight (Scan0)."""
    m = _bld_mats()
    z = 0.3
    plate("Pad", (0, 0, z / 2), (4.8, 4.8, z), m["concrete"], 0.04)
    oct8 = [(math.cos(math.pi / 8 + k * math.pi / 4) * 2.05, math.sin(math.pi / 8 + k * math.pi / 4) * 2.05) for k in range(8)]
    top_prism("Pillbox", oct8, z, z + 1.75, m["concrete"], 0.05, inset=0.2)
    top_prism("Roof", [(x * 0.92, y * 0.92) for x, y in oct8], z + 1.75, z + 2.05, m["concrete_dark"], 0.04, inset=0.1)
    lathe("EarthCap", [(1.55, z + 2.05), (1.3, z + 2.35), (0.6, z + 2.55), (0.0, z + 2.6)], (0, 0.1), m["sand_dark"], segs=16)
    box("Slit", (0, -1.88, z + 1.3), (1.8, 0.3, 0.26), m["steel_dark"])
    plate("SlitHood", (0, -2.0, z + 1.5), (2.0, 0.35, 0.1), m["concrete"], 0.01)
    tube("Gun", (0, -1.7, z + 1.3), (0, -2.55, z + 1.3), 0.05, m["steel_dark"], vertices=8)
    tube("GunJacket", (0, -1.7, z + 1.3), (0, -2.1, z + 1.3), 0.08, m["steel_dark"], vertices=8)
    empty("Muzzle", (0, -2.6, z + 1.3))
    for k in range(3):
        a = math.pi * (0.75 + k * 0.25)
        plate(f"Loophole{k}", (math.cos(a) * 1.82, math.sin(a) * 1.82, z + 1.3), (0.35, 0.22, 0.15), m["steel_dark"], 0.0)
        turn(bpy_obj(f"Loophole{k}"), (0, 0, a + HALF_PI))
    plate("RearDoor", (0, 1.95, z + 0.9), (0.9, 0.12, 1.6), m["door"], 0.01)
    box("TeamBand", (0, -1.86, z + 0.5), (1.6, 0.02, 0.2), m["team"])
    cylinder("Periscope", (0.6, 0.6, z + 2.6), 0.07, 0.35, m["steel_dark"], vertices=8)
    _searchlight("Scan0", -0.4, 0.4, z + 2.5, m)
    for a in range(5):
        ang = math.radians(200 + a * 30)
        _sandbags(f"Bags{a}", (math.cos(ang) * 2.35, math.sin(ang) * 2.35), (math.cos(ang + 0.45) * 2.35,
                                                                             math.sin(ang + 0.45) * 2.35), m, layers=2)
    finalize()


def missile_silo():
    """Superweapon: hardened silo with sliding blast doors, a service gantry, control bunker and searchlight."""
    m = _bld_mats()
    z = _slab(10, 10, m)
    sx0, sy0 = 0.8, -0.4
    top_prism("SiloBlock", [(sx0 - 3.4, sy0 - 3.4), (sx0 + 3.4, sy0 - 3.4), (sx0 + 3.4, sy0 + 3.4), (sx0 - 3.4, sy0 + 3.4)],
              z, z + 1.5, m["concrete"], 0.05, inset=0.4)
    cylinder("SiloRim", (sx0, sy0, z + 1.55), 2.5, 0.12, m["concrete_dark"], vertices=28)
    for s in (-1, 1):
        plate(f"BlastDoor{s}", (sx0 + s * 1.25, sy0, z + 1.72), (2.45, 4.6, 0.3), m["olive"], 0.03)
        for k in range(4):
            box(f"DoorRib{s}{k}", (sx0 + s * 1.25, sy0 - 1.7 + k * 1.15, z + 1.88), (2.3, 0.12, 0.06), m["steel_dark"])
        box(f"Hazard{s}", (sx0 + s * 1.25, sy0 - 2.35, z + 1.88), (2.4, 0.2, 0.02), m["stripe"])
        plate(f"DoorRail{s}", (sx0 + s * 2.8, sy0, z + 1.56), (0.25, 5.2, 0.1), m["steel_dark"], 0.01)
    box("DoorSeam", (sx0, sy0, z + 1.88), (0.04, 4.6, 0.02), m["stripe_dark"])
    plate("SiloMark", (sx0, sy0 - 3.25, z + 1.0), (3.0, 0.05, 0.35), m["team"], 0.005)
    # service gantry: lattice tower with platforms and an arm over the doors
    gx, gy = -3.0, 2.6
    for k in range(4):
        tube(f"GantryLeg{k}", (gx + (k % 2 - 0.5) * 1.0, gy + (k // 2 - 0.5) * 1.0, z),
             (gx + (k % 2 - 0.5) * 1.0, gy + (k // 2 - 0.5) * 1.0, z + 6.0), 0.06, m["red"], vertices=6)
    for h in (1.5, 3.0, 4.5, 6.0):
        plate(f"GantryDeck{h}", (gx, gy, z + h), (1.2, 1.2, 0.06), m["frame"], 0.005)
        for k in range(4):
            a, b = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)][k], [(0.5, -0.5), (0.5, 0.5), (-0.5, 0.5), (-0.5, -0.5)][k]
            tube(f"GBrace{h}{k}", (gx + a[0], gy + a[1], z + h - 1.5), (gx + b[0], gy + b[1], z + h), 0.025, m["steel"], vertices=4)
    plate("GantryArm", (gx + 2.3, gy, z + 5.6), (3.6, 0.5, 0.35), m["red"], 0.02)
    plate("GantryCab", (gx, gy, z + 6.5), (1.1, 1.1, 0.9), m["cladding_dark"], 0.02)
    box("GantryGlass", (gx, gy - 0.56, z + 6.6), (0.9, 0.02, 0.4), m["glass"])
    ladder("GantryLadder", (gx, gy - 0.55, z), 6.0, m["steel"])
    # control bunker with windows and dishes
    _concrete_block("Bunker", -4.6, -1.4, -4.7, -2.2, z, z + 1.9, m)
    side_prism("BunkerBerm", [(-2.2, z), (-1.2, z), (-2.2, z + 1.6)], -4.6, -1.4, m["sand_dark"], 0.02)
    window_band("BunkerWin", -4.2, -1.8, -4.7, z + 1.3, 0.4, m, 3)
    plate("BunkerDoor", (-3.0, -4.74, z + 0.8), (0.9, 0.06, 1.5), m["door"], 0.01)
    for k, x in enumerate((-4.0, -2.2)):
        cylinder(f"DishPost{k}", (x, -3.4, z + 2.2), 0.06, 0.6, m["steel"], vertices=8)
        dish(f"Dish{k}", (x, -3.4, z + 2.6), 0.45, 0.14, m["white"], tilt=(0.9, 0, 0.6 - k * 1.2))
    _searchlight("Scan0", 4.3, 4.3, z, m)
    railing("Fence", [(-4.8, 4.8, z), (4.8, 4.8, z), (4.8, -4.8, z)], 1.6, m["steel"], post_every=1.6)
    for k in range(4):
        cylinder(f"Bollard{k}", (-1.0 + k * 1.4, -4.4, z + 0.5), 0.12, 1.0, m["stripe"], vertices=8)
    _flag(-4.5, 4.2, z, m, 5.0)
    empty("Exit", (-3.0, -5.2, 0))
    finalize()
