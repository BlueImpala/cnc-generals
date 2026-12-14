"""Detailed infantry (Module 33): properly proportioned soldiers with gear and real-looking weapons.

Built on the Module 17 rig (infantry_rig.py): same skeleton, same clips, same rest (aiming) pose and the same
rule that every part follows exactly one bone. Only the parts are new: shaped limbs and torso instead of
blocks, helmets / head wraps, plate carriers or chest rigs with pouches, packs, gloves, boots, and weapons
modelled after their real-world types. Team colour is kept to armbands, a helmet band and an ID patch on the
chest and back, so the soldier reads as a soldier rather than a coloured block, while sides stay easy to tell.

Coordinates: Blender, metres, the soldier faces -Y, Z up. Bone pivots (see infantry_rig.BONES): hips 0.92,
shoulders 1.4 (x +-0.27), neck 1.55, hips joints x +-0.12 at 0.9, knees 0.48.
"""
import math
import bmesh
import bpy
from mathutils import Vector
from common import box, material, team_material
import hq_kit
import infantry_rig

HALF_PI = math.pi / 2

# model name -> weapon, per faction: the soldiers built here instead of the Module 17 ones
SOLDIERS = {
    "alliance": {"marine": "rifle", "missile_trooper": "launcher"},
    "federation": {"conscript": "rifle", "flame_trooper": "flamer"},
    "rebels": {"militia": "rifle", "rpg_team": "launcher", "hijacker": "none"},
}
TEXTURE = 256    # bake texture size for a soldier


# --------------------------------------------------------------------------- mesh helpers

def _link(name, bm, mat, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    if mat:
        o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = smooth
    return o


def _frame(t):
    """Two unit vectors across direction t (the first as close to world X as possible)."""
    t = t.normalized()
    ref = Vector((1, 0, 0)) if abs(t.x) < 0.9 else Vector((0, 1, 0))
    side = (ref - t * ref.dot(t)).normalized()
    return side, t.cross(side).normalized()


def seg(name, pts, radii, mat, ring=8, cap=True):
    """Smooth tube along a polyline. radii: one per point, a float or (r_side, r_other) for an ellipse
    (r_side is the axis nearest world X)."""
    pts = [Vector(p) for p in pts]
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
        side, other = _frame(t)
        r = radii[i]
        rx, ry = (r, r) if isinstance(r, (int, float)) else r
        rings.append([bm.verts.new(p + side * (rx * math.cos(a)) + other * (ry * math.sin(a)))
                      for a in (2 * math.pi * k / ring for k in range(ring))])
    for a, b in zip(rings, rings[1:]):
        for k in range(ring):
            j = (k + 1) % ring
            bm.faces.new((a[k], a[j], b[j], b[k]))
    if cap:
        for r in (rings[0], rings[-1]):
            c = bm.verts.new(sum((v.co for v in r), Vector()) / ring)
            for k in range(ring):
                bm.faces.new((r[k], r[(k + 1) % ring], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _link(name, bm, mat)


def blob(name, c, r, mat, segs=12, rings=8, z_min=-1.0, z_max=1.0, close=True):
    """Ellipsoid around c with radii r=(rx, ry, rz), optionally cut to the band z_min..z_max (in units of rz)
    and closed with a flat cap there."""
    c = Vector(c)
    bm = bmesh.new()
    lo, hi = math.asin(max(-1.0, z_min)), math.asin(min(1.0, z_max))
    rows = []
    for i in range(rings + 1):
        lat = lo + (hi - lo) * i / rings
        if abs(abs(lat) - HALF_PI) < 1e-6:
            rows.append([bm.verts.new(c + Vector((0, 0, r[2] * math.sin(lat))))])
            continue
        rows.append([bm.verts.new(c + Vector((r[0] * math.cos(lat) * math.cos(a), r[1] * math.cos(lat) * math.sin(a),
                                              r[2] * math.sin(lat))))
                     for a in (2 * math.pi * k / segs for k in range(segs))])
    for a, b in zip(rows, rows[1:]):
        if len(a) == 1:
            for k in range(segs):
                bm.faces.new((a[0], b[(k + 1) % segs], b[k]))
        elif len(b) == 1:
            for k in range(segs):
                bm.faces.new((a[k], a[(k + 1) % segs], b[0]))
        else:
            for k in range(segs):
                j = (k + 1) % segs
                bm.faces.new((a[k], a[j], b[j], b[k]))
    if close:
        for row in (rows[0], rows[-1]):
            if len(row) > 2:
                bm.faces.new(row)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _link(name, bm, mat)


def vloft(name, sections, mat, ring=12, power=2.6, cap=True):
    """Smooth vertical body through [(z, x_centre, y_centre, half_width, half_depth), ...] ordered by z."""
    bm = bmesh.new()
    rows = []
    for z, xc, yc, hw, hd in sections:
        row = []
        for k in range(ring):
            a = 2 * math.pi * k / ring
            cx, sy = math.cos(a), math.sin(a)
            row.append(bm.verts.new((xc + hw * math.copysign(abs(cx) ** (2 / power), cx),
                                     yc + hd * math.copysign(abs(sy) ** (2 / power), sy), z)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for k in range(ring):
            j = (k + 1) % ring
            bm.faces.new((a[k], a[j], b[j], b[k]))
    if cap:
        bm.faces.new(rows[0])
        bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _link(name, bm, mat)


def blk(name, c, size, mat, bevel=0.008, rot=None, pivot=None):
    """Box with softly bevelled edges, optionally turned by Euler `rot` around `pivot` (default: its centre)."""
    o = box(name, c, size, mat)
    hq_kit.finish(o, bevel, 1, 40) if bevel else None
    if rot:
        hq_kit.turn(o, rot, pivot if pivot is not None else c)
    return o


def tube(name, a, b, r, mat, vertices=8):
    """Cylinder from a to b with its position applied to the mesh (vertex coordinates are world coordinates)."""
    o = hq_kit.tube(name, a, b, r, mat, vertices=vertices)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return o


# --------------------------------------------------------------------------- palettes

def palette(faction, variant=""):
    """Materials for one soldier. Linear colours (Blender)."""
    skin_tone = {"alliance": (0.42, 0.26, 0.17), "federation": (0.5, 0.33, 0.24), "rebels": (0.3, 0.17, 0.1)}
    p = {
        "skin": material("InfSkin" + faction[:2], skin_tone[faction], roughness=0.65),
        "team": team_material(),
        "gun": material("InfGun", (0.025, 0.025, 0.027), metallic=0.6, roughness=0.45),
        "steel": material("InfSteel", (0.3, 0.3, 0.31), metallic=0.9, roughness=0.35),
        "lens": material("InfLens", (0.01, 0.02, 0.03), metallic=0.5, roughness=0.08),
        "black": material("InfBlack", (0.02, 0.02, 0.02), roughness=0.7),
        "wood": material("InfWood", (0.16, 0.06, 0.02), roughness=0.55),
        "hair": material("InfHair", (0.02, 0.015, 0.01), roughness=0.8),
    }
    if faction == "alliance":
        p.update({
            "shirt": material("AlInfShirt", (0.2, 0.19, 0.13), roughness=0.9),        # multicam-ish tan-green
            "pants": material("AlInfPants", (0.19, 0.17, 0.12), roughness=0.9),
            "gear": material("AlInfGear", (0.25, 0.18, 0.1), roughness=0.85),         # coyote brown
            "gear2": material("AlInfGear2", (0.15, 0.13, 0.08), roughness=0.85),      # ranger green
            "helmet": material("AlInfHelmet", (0.22, 0.18, 0.12), roughness=0.75),
            "boot": material("AlInfBoot", (0.2, 0.14, 0.08), roughness=0.8),
            "glove": material("AlInfGlove", (0.09, 0.08, 0.06), roughness=0.8),
            "furniture": material("AlInfFurniture", (0.05, 0.045, 0.035), roughness=0.6),
            "launcher": material("AlInfLauncher", (0.13, 0.14, 0.09), roughness=0.6),
        })
    elif faction == "federation":
        p.update({
            "shirt": material("FdInfShirt", (0.085, 0.095, 0.045), roughness=0.9),    # olive
            "pants": material("FdInfPants", (0.075, 0.085, 0.04), roughness=0.9),
            "gear": material("FdInfGear", (0.06, 0.07, 0.035), roughness=0.85),
            "gear2": material("FdInfGear2", (0.12, 0.1, 0.06), roughness=0.9),        # canvas and the rolled coat
            "helmet": material("FdInfHelmet", (0.065, 0.08, 0.04), metallic=0.2, roughness=0.6),
            "boot": material("FdInfBoot", (0.018, 0.016, 0.014), roughness=0.5),
            "glove": material("FdInfGlove", (0.03, 0.03, 0.025), roughness=0.8),
            "furniture": p["wood"],
            "launcher": material("FdInfTank", (0.1, 0.12, 0.06), metallic=0.4, roughness=0.5),
        })
    else:
        shirts = {"rifle": (0.3, 0.23, 0.14), "launcher": (0.1, 0.11, 0.09), "none": (0.05, 0.05, 0.06)}
        wraps = {"rifle": (0.22, 0.07, 0.05), "launcher": (0.05, 0.05, 0.05), "none": (0.2, 0.17, 0.12)}
        pants = {"rifle": (0.06, 0.07, 0.11), "launcher": (0.2, 0.17, 0.11), "none": (0.05, 0.06, 0.1)}
        p.update({
            "shirt": material("RbInfShirt" + variant, shirts.get(variant, shirts["rifle"]), roughness=0.92),
            "pants": material("RbInfPants" + variant, pants.get(variant, pants["rifle"]), roughness=0.92),
            "gear": material("RbInfGear", (0.14, 0.12, 0.07), roughness=0.9),        # chest rig canvas
            "gear2": material("RbInfWrap" + variant, wraps.get(variant, wraps["rifle"]), roughness=0.95),  # shemagh
            "helmet": material("RbInfWrap" + variant, wraps.get(variant, wraps["rifle"]), roughness=0.95),
            "boot": material("RbInfShoe", (0.05, 0.045, 0.04), roughness=0.8),
            "glove": p["skin"],
            "furniture": p["wood"],
            "launcher": material("RbInfRpg", (0.09, 0.1, 0.06), metallic=0.3, roughness=0.6),
        })
    return p


# --------------------------------------------------------------------------- body

def _legs(add, p, faction):
    for s, side in ((-1, "L"), (1, "R")):
        hip = Vector((s * 0.105, 0.0, 0.93))
        knee = Vector((s * 0.115, -0.015, 0.5))
        ankle = Vector((s * 0.12, 0.01, 0.12))
        add(seg(f"Thigh{side}", [hip, hip.lerp(knee, 0.5), knee + Vector((0, 0, 0.02))],
                [(0.095, 0.1), (0.083, 0.088), (0.064, 0.068)], p["pants"]), "Thigh" + side)
        # baggy cargo pocket on the outside of the thigh
        add(blk(f"Cargo{side}", (s * 0.18, -0.01, 0.66), (0.04, 0.12, 0.15), p["pants"], 0.012), "Thigh" + side)
        add(seg(f"Shin{side}", [knee + Vector((0, 0, 0.03)), knee.lerp(ankle, 0.45), ankle + Vector((0, 0, -0.03))],
                [(0.066, 0.07), (0.062, 0.07), (0.05, 0.053)], p["pants"]), "Shin" + side)
        if faction == "alliance":
            add(blob(f"KneePad{side}", knee + Vector((0, -0.055, 0.0)), (0.055, 0.03, 0.065), p["gear"], 8, 5),
                "Shin" + side)
        # boot: an upper around the ankle and a sole running forward to the toe
        shoe = p["boot"]
        upper_h = 0.06 if faction == "rebels" else 0.2
        add(seg(f"BootUpper{side}", [(s * 0.12, 0.012, 0.04), (s * 0.12, 0.01, 0.04 + upper_h)],
                [(0.052, 0.06), (0.05, 0.056)], shoe), "Shin" + side)
        add(vloft(f"Boot{side}", [(0.0, s * 0.12, -0.04, 0.055, 0.135), (0.05, s * 0.12, -0.045, 0.053, 0.13),
                                  (0.1, s * 0.12, 0.0, 0.05, 0.08)], shoe, ring=10, power=2.2), "Shin" + side)
        add(blk(f"Sole{side}", (s * 0.12, -0.04, 0.012), (0.1, 0.27, 0.024), p["black"], 0.006), "Shin" + side)


def _torso(add, p, faction, weapon):
    # pelvis and belt
    add(vloft("Pelvis", [(0.82, 0, 0.0, 0.16, 0.1), (0.9, 0, 0.0, 0.17, 0.11), (1.0, 0, 0.0, 0.16, 0.105)],
              p["pants"], ring=12), "Hips")
    add(vloft("Belt", [(0.94, 0, 0, 0.172, 0.114), (0.99, 0, 0, 0.168, 0.112)], p["gear"] if faction != "rebels"
              else p["black"], ring=12, power=3), "Hips")
    add(blk("Buckle", (0, -0.114, 0.965), (0.05, 0.012, 0.04), p["steel"], 0.004), "Hips")
    # chest: narrow waist, broad shoulders, the back a little rounder than the front
    add(vloft("Torso", [(0.98, 0, 0.0, 0.155, 0.1), (1.12, 0, 0.0, 0.165, 0.105), (1.28, 0, 0.005, 0.19, 0.115),
                        (1.40, 0, 0.01, 0.2, 0.11), (1.46, 0, 0.01, 0.16, 0.095), (1.5, 0, 0.01, 0.08, 0.07)],
              p["shirt"], ring=14, power=2.4), "Spine")
    add(seg("Neck", [(0, 0.0, 1.47), (0, 0.0, 1.6)], [(0.052, 0.055), (0.048, 0.05)], p["skin"]), "Spine")

    if faction in ("alliance", "federation"):
        # plate carrier (Alliance) or body armour vest (Federation)
        boxy = 4.0 if faction == "alliance" else 3.0
        add(vloft("Carrier", [(1.06, 0, -0.005, 0.175, 0.13), (1.2, 0, -0.005, 0.19, 0.135),
                              (1.38, 0, 0.0, 0.19, 0.13), (1.43, 0, 0.0, 0.15, 0.115)],
                  p["gear"], ring=14, power=boxy), "Spine")
        for s in (-1, 1):
            add(blk(f"Strap{s}", (s * 0.1, 0.0, 1.46), (0.06, 0.24, 0.04), p["gear"], 0.008), "Spine")
        # magazine pouches across the front, an admin pouch above
        n = 3
        for i in range(n):
            x = (i - (n - 1) / 2) * 0.095
            add(blk(f"MagPouch{i}", (x, -0.145, 1.14), (0.085, 0.05, 0.13), p["gear2"] if faction == "alliance"
                    else p["gear"], 0.01), "Spine")
            add(blk(f"MagFlap{i}", (x, -0.17, 1.2), (0.086, 0.012, 0.035), p["gear2"], 0.004), "Spine")
        add(blk("Admin", (0, -0.14, 1.3), (0.2, 0.03, 0.09), p["gear"], 0.008), "Spine")
        add(blk("IdPatch", (-0.06, -0.157, 1.33), (0.07, 0.006, 0.045), p["team"], 0.0), "Spine")
        # side pouches: radio on the left, medical on the right
        add(blk("Radio", (-0.2, 0.02, 1.16), (0.05, 0.08, 0.17), p["gear2"], 0.01), "Spine")
        add(tube("Antenna", (-0.21, 0.04, 1.25), (-0.22, 0.07, 1.6), 0.005, p["black"], 4), "Spine")
        add(blk("Ifak", (0.2, 0.03, 1.12), (0.05, 0.1, 0.1), p["gear"], 0.01), "Spine")
        # pack on the back
        if faction == "alliance":
            add(vloft("Pack", [(1.06, 0, 0.21, 0.15, 0.07), (1.2, 0, 0.23, 0.16, 0.085), (1.38, 0, 0.22, 0.15, 0.075),
                               (1.42, 0, 0.21, 0.13, 0.06)], p["gear"], ring=12, power=3.4), "Spine")
            add(blk("PackPocket", (0, 0.305, 1.16), (0.2, 0.04, 0.13), p["gear2"], 0.01), "Spine")
            add(blk("BackPatch", (0, 0.31, 1.3), (0.09, 0.006, 0.06), p["team"], 0.0), "Spine")
        else:
            add(vloft("Pack", [(1.1, 0, 0.19, 0.13, 0.06), (1.25, 0, 0.2, 0.14, 0.07), (1.36, 0, 0.19, 0.12, 0.055)],
                      p["gear2"], ring=12, power=2.8), "Spine")
            # rolled greatcoat over the pack, the Federation look
            add(tube("Bedroll", (-0.2, 0.18, 1.43), (0.2, 0.18, 1.43), 0.055, p["gear2"], 10), "Spine")
            for s in (-1, 1):
                add(tube(f"Tie{s}", (s * 0.12, 0.18, 1.37), (s * 0.12, 0.18, 1.49), 0.06, p["black"], 8), "Spine")
            add(blk("BackPatch", (0, 0.26, 1.25), (0.09, 0.006, 0.06), p["team"], 0.0), "Spine")
        # canteen and dump pouch on the belt
        add(seg("Canteen", [(0.16, 0.1, 0.86), (0.16, 0.1, 1.0)], [(0.04, 0.05), (0.04, 0.05)], p["gear2"]), "Hips")
        add(blk("Holster", (0.19, -0.03, 0.88), (0.04, 0.08, 0.15), p["black"] if faction == "alliance" else p["gear"],
                0.01), "Hips")
    else:
        # Rebels: an open chest rig over a loose shirt; a pouch or bag on the hip
        add(vloft("ShirtHem", [(0.9, 0, 0.0, 0.17, 0.112), (0.99, 0, 0.0, 0.162, 0.108)], p["shirt"], ring=12),
            "Hips")
        add(vloft("ChestRig", [(1.08, 0, -0.06, 0.17, 0.065), (1.2, 0, -0.07, 0.175, 0.06)], p["gear"], ring=12,
                  power=4), "Spine")
        for i in range(3):
            x = (i - 1) * 0.1
            add(blk(f"MagPouch{i}", (x, -0.135, 1.16), (0.085, 0.05, 0.13), p["gear"], 0.012), "Spine")
        for s in (-1, 1):
            add(tube(f"RigStrap{s}", (s * 0.12, -0.12, 1.22), (s * 0.1, 0.0, 1.47), 0.014, p["gear"], 6), "Spine")
            add(tube(f"RigBack{s}", (s * 0.1, 0.0, 1.47), (s * 0.03, 0.12, 1.15), 0.014, p["gear"], 6), "Spine")
        if weapon == "none":
            add(blk("Bag", (0.2, 0.04, 0.92), (0.07, 0.2, 0.18), p["gear2"], 0.02), "Hips")
            add(tube("BagStrap", (0.17, -0.05, 1.0), (-0.15, -0.09, 1.45), 0.012, p["gear2"], 5), "Spine")
        else:
            add(blk("HipPouch", (-0.19, -0.02, 0.92), (0.05, 0.1, 0.1), p["gear"], 0.01), "Hips")


def _head(add, p, faction, weapon):
    hc = Vector((0, -0.01, 1.67))
    add(blob("Head", hc, (0.088, 0.1, 0.115), p["skin"], 12, 8), "Head")
    add(blob("Jaw", hc + Vector((0, -0.035, -0.06)), (0.072, 0.07, 0.06), p["skin"], 10, 6), "Head")
    add(blk("Nose", hc + Vector((0, -0.1, 0.0)), (0.026, 0.035, 0.045), p["skin"], 0.008), "Head")
    for s in (-1, 1):
        add(blob(f"Ear{s}", hc + Vector((s * 0.088, 0.01, 0.0)), (0.014, 0.025, 0.035), p["skin"], 6, 4), "Head")
    if faction == "alliance":
        # high-cut helmet with a cover, rails, a night-vision mount and a team band
        add(blob("Helmet", hc + Vector((0, 0.005, 0.03)), (0.122, 0.135, 0.12), p["helmet"], 14, 6, z_min=0.0),
            "Head")
        add(vloft("HelmetBand", [(1.70, 0, -0.005, 0.124, 0.137), (1.725, 0, -0.005, 0.123, 0.136)], p["team"],
                  ring=14, cap=False), "Head")
        for s in (-1, 1):
            add(blk(f"Rail{s}", (s * 0.122, 0.0, 1.69), (0.014, 0.11, 0.03), p["black"], 0.004), "Head")
        add(blk("NvgMount", (0, -0.135, 1.72), (0.05, 0.02, 0.04), p["black"], 0.004), "Head")
        add(blk("NvgArm", (0, -0.15, 1.765), (0.03, 0.03, 0.05), p["black"], 0.004), "Head")
        for s in (-1, 1):
            add(tube(f"Nvg{s}", (s * 0.03, -0.14, 1.8), (s * 0.03, -0.09, 1.83), 0.018, p["black"], 8), "Head")
        add(blk("Counterweight", (0, 0.13, 1.7), (0.07, 0.03, 0.05), p["gear"], 0.006), "Head")
        add(blk("Glasses", hc + Vector((0, -0.098, 0.02)), (0.15, 0.012, 0.035), p["lens"], 0.006), "Head")
        add(tube("ChinStrap", hc + Vector((-0.08, -0.02, -0.02)), hc + Vector((0.08, -0.02, -0.02)), 0.006,
                 p["black"], 4), "Head")
    elif faction == "federation":
        # deep round steel helmet with a flared rim and a team band
        add(blob("Helmet", hc + Vector((0, 0.005, 0.02)), (0.13, 0.142, 0.13), p["helmet"], 14, 6, z_min=-0.05),
            "Head")
        add(vloft("Rim", [(1.675, 0, 0.005, 0.142, 0.154), (1.685, 0, 0.005, 0.133, 0.145)], p["helmet"], ring=14),
            "Head")
        add(vloft("HelmetBand", [(1.71, 0, 0.004, 0.13, 0.142), (1.735, 0, 0.004, 0.128, 0.14)], p["team"],
                  ring=14, cap=False), "Head")
        add(tube("ChinStrap", hc + Vector((-0.085, 0.0, -0.01)), hc + Vector((0.085, 0.0, -0.01)), 0.006,
                 p["black"], 4), "Head")
    else:
        # shemagh wrapped over the head, the face covered below the eyes, a tail hanging behind
        add(blob("Wrap", hc + Vector((0, 0.01, 0.025)), (0.105, 0.118, 0.115), p["gear2"], 12, 6, z_min=-0.2), "Head")
        add(blob("Veil", hc + Vector((0, -0.03, -0.055)), (0.092, 0.09, 0.07), p["gear2"], 10, 5), "Head")
        add(blk("Tail", hc + Vector((0.0, 0.1, -0.08)), (0.09, 0.03, 0.18), p["gear2"], 0.01, rot=(0.25, 0, 0)), "Head")
        add(vloft("Scarf", [(1.44, 0, 0.0, 0.15, 0.1), (1.5, 0, 0.0, 0.11, 0.085)], p["team"], ring=12, power=2.2),
            "Spine")
        for s in (-1, 1):
            add(blk(f"Eye{s}", hc + Vector((s * 0.033, -0.092, 0.012)), (0.026, 0.01, 0.014), p["hair"], 0.0), "Head")


def _arm(add, p, side, shoulder, elbow, hand, faction):
    """An arm on its Arm bone: upper arm, armband, forearm and a gloved hand pointing along the forearm."""
    bone = "Arm" + side
    shoulder, elbow, hand = Vector(shoulder), Vector(elbow), Vector(hand)
    add(blob(f"Deltoid{side}", shoulder, (0.07, 0.075, 0.07), p["shirt"], 10, 6), bone)
    add(seg(f"UpperArm{side}", [shoulder, shoulder.lerp(elbow, 0.5), elbow], [0.06, 0.055, 0.047], p["shirt"]), bone)
    band = shoulder.lerp(elbow, 0.3)
    d = (elbow - shoulder).normalized()
    add(seg(f"Armband{side}", [band - d * 0.035, band + d * 0.035], [0.063, 0.06], p["team"], cap=False), bone)
    if faction == "alliance":
        add(blob(f"ElbowPad{side}", elbow, (0.045, 0.045, 0.045), p["gear"], 8, 5), bone)
    wrist = hand - (hand - elbow).normalized() * 0.05
    sleeve = p["skin"] if faction == "rebels" and side == "L" else p["shirt"]      # a rolled-up sleeve
    add(seg(f"Forearm{side}", [elbow, elbow.lerp(wrist, 0.55), wrist], [0.047, 0.042, 0.033], sleeve), bone)
    f = (hand - wrist).normalized()
    add(seg(f"Hand{side}", [wrist, hand, hand + f * 0.05], [(0.035, 0.022), (0.042, 0.022), (0.03, 0.018)],
            p["glove"], ring=6), bone)


# --------------------------------------------------------------------------- weapons

def _rifle(add, p, faction):
    """Carbine at shoulder height pointing -Y. Returns the muzzle point and the two hand positions."""
    z, x = 1.33, 0.1
    g = p["gun"]
    if faction == "alliance":
        # M4-style carbine: flat-top receiver, rail handguard, collapsible stock, optic
        add(blk("Receiver", (x, -0.25, z), (0.05, 0.26, 0.065), g, 0.006), "Weapon")
        add(blk("Handguard", (x, -0.52, z + 0.005), (0.058, 0.3, 0.06), g, 0.01), "Weapon")
        add(tube("Barrel", (x, -0.67, z + 0.005), (x, -0.84, z + 0.005), 0.011, g), "Weapon")
        add(tube("Flash", (x, -0.84, z + 0.005), (x, -0.9, z + 0.005), 0.016, g), "Weapon")
        add(tube("Buffer", (x, -0.12, z + 0.01), (x, 0.06, z + 0.01), 0.018, g), "Weapon")
        add(blk("Stock", (x, 0.04, z - 0.01), (0.045, 0.12, 0.085), p["furniture"], 0.01), "Weapon")
        add(blk("Grip", (x, -0.2, z - 0.07), (0.035, 0.045, 0.1), p["furniture"], 0.008, rot=(-0.3, 0, 0)), "Weapon")
        add(blk("Mag", (x, -0.33, z - 0.11), (0.03, 0.07, 0.16), p["furniture"], 0.006, rot=(0.2, 0, 0)), "Weapon")
        add(blk("Optic", (x, -0.3, z + 0.065), (0.045, 0.1, 0.05), g, 0.008), "Weapon")
        add(tube("OpticLens", (x, -0.355, z + 0.07), (x, -0.36, z + 0.07), 0.018, p["lens"]), "Weapon")
        add(blk("Light", (x + 0.035, -0.6, z), (0.022, 0.08, 0.025), g, 0.005), "Weapon")
        add(blk("VertGrip", (x, -0.52, z - 0.06), (0.03, 0.03, 0.07), p["furniture"], 0.006), "Weapon")
        muzzle = (x, -0.9, z + 0.005)
        left = (x - 0.02, -0.52, z - 0.06)
    else:
        # AK-pattern rifle: wooden furniture, curved magazine, gas tube over the barrel
        add(blk("Receiver", (x, -0.22, z), (0.048, 0.25, 0.06), g, 0.005), "Weapon")
        add(blk("Cover", (x, -0.2, z + 0.035), (0.042, 0.22, 0.02), g, 0.008), "Weapon")
        add(blk("Handguard", (x, -0.46, z), (0.055, 0.2, 0.055), p["furniture"], 0.012), "Weapon")
        add(tube("GasTube", (x, -0.36, z + 0.035), (x, -0.58, z + 0.035), 0.012, g), "Weapon")
        add(tube("Barrel", (x, -0.56, z), (x, -0.82, z), 0.011, g), "Weapon")
        add(blk("FrontSight", (x, -0.78, z + 0.03), (0.016, 0.02, 0.045), g, 0.003), "Weapon")
        add(tube("Brake", (x, -0.82, z), (x, -0.86, z), 0.015, g), "Weapon")
        add(blk("Stock", (x, 0.0, z - 0.035), (0.04, 0.22, 0.07), p["furniture"], 0.015, rot=(0.12, 0, 0)), "Weapon")
        add(blk("Grip", (x, -0.17, z - 0.07), (0.032, 0.04, 0.09), p["furniture"], 0.008, rot=(-0.3, 0, 0)), "Weapon")
        # curved magazine from three short pieces
        for i, (dy, dz, a) in enumerate(((-0.29, -0.06, 0.1), (-0.305, -0.12, 0.3), (-0.33, -0.17, 0.55))):
            add(blk(f"Mag{i}", (x, dy, z + dz), (0.03, 0.065, 0.065), g, 0.004, rot=(a, 0, 0)), "Weapon")
        muzzle = (x, -0.86, z)
        left = (x - 0.01, -0.47, z - 0.045)
    right = (x + 0.01, -0.19, z - 0.07)
    return muzzle, right, left


def _launcher(add, p, faction):
    """Shoulder-fired launcher on the right shoulder. Returns the muzzle point and the hand positions."""
    x, z = 0.2, 1.5
    if faction == "rebels":
        # RPG-7: thin tube, wooden heat guards, a big conical warhead in front
        add(tube("Tube", (x, 0.38, z), (x, -0.5, z), 0.03, p["launcher"], 10), "Weapon")
        add(tube("Venturi", (x, 0.38, z), (x, 0.5, z), 0.045, p["launcher"], 10), "Weapon")
        add(tube("HeatGuard", (x, -0.05, z), (x, 0.2, z), 0.04, p["wood"], 10), "Weapon")
        add(tube("Warhead", (x, -0.5, z), (x, -0.62, z), 0.045, p["launcher"], 10), "Weapon")
        cone_obj = add(tube("Cone", (x, -0.62, z), (x, -0.82, z), 0.045, p["launcher"], 10), "Weapon")
        # pinch the cone to a point
        for v in cone_obj.data.vertices:
            if v.co.y < -0.72:
                v.co.x, v.co.z = x + (v.co.x - x) * 0.25, z + (v.co.z - z) * 0.25
        add(blk("RpgGrip", (x, -0.18, z - 0.07), (0.03, 0.04, 0.1), p["wood"], 0.006, rot=(-0.2, 0, 0)), "Weapon")
        add(blk("RpgSight", (x - 0.045, -0.2, z + 0.04), (0.02, 0.05, 0.05), p["gun"], 0.004), "Weapon")
        muzzle = (x, -0.82, z)
    else:
        # Javelin-style: a fat launch tube with a sight unit on the left side
        add(tube("Tube", (x, 0.45, z), (x, -0.65, z), 0.075, p["launcher"], 12), "Weapon")
        for yy in (0.4, -0.6):
            add(tube(f"Ring{yy}", (x, yy + 0.04, z), (x, yy - 0.04, z), 0.085, p["black"], 12), "Weapon")
        add(blk("Clu", (x - 0.12, -0.18, z + 0.01), (0.13, 0.17, 0.12), p["gear2"] if "gear2" in p else p["gun"],
                0.015), "Weapon")
        add(tube("CluLens", (x - 0.12, -0.27, z + 0.01), (x - 0.12, -0.28, z + 0.01), 0.035, p["lens"]), "Weapon")
        add(blk("Grip", (x - 0.06, -0.17, z - 0.09), (0.03, 0.04, 0.09), p["black"], 0.006), "Weapon")
        add(blk("Strap", (x + 0.07, 0.0, z), (0.01, 0.5, 0.03), p["black"], 0.0), "Weapon")
        add(blk("TubeBand", (x, -0.3, z), (0.155, 0.04, 0.155), p["team"], 0.01), "Weapon")
        muzzle = (x, -0.68, z)
    right = (x - 0.05, -0.17, z - 0.1)
    left = (x - 0.08, -0.42, z - 0.08)
    return muzzle, right, left


def _flamer(add, p):
    """Flamethrower wand at the hip with fuel tanks on the back. Returns muzzle and hands."""
    x, z = 0.12, 1.2
    for s in (-1, 1):
        add(seg(f"Tank{s}", [(s * 0.1, 0.24, 0.98), (s * 0.1, 0.24, 1.42)], [0.085, 0.085], p["launcher"],
                ring=12), "Spine")
        add(blob(f"TankTop{s}", (s * 0.1, 0.24, 1.42), (0.085, 0.085, 0.05), p["launcher"], 12, 4, z_min=0.0),
            "Spine")
        add(blob(f"TankBottom{s}", (s * 0.1, 0.24, 0.98), (0.085, 0.085, 0.05), p["launcher"], 12, 4, z_max=0.0),
            "Spine")
    add(seg("PressureTank", [(0, 0.25, 1.05), (0, 0.25, 1.32)], [0.05, 0.05], p["steel"], ring=10), "Spine")
    add(blk("Frame", (0, 0.17, 1.2), (0.32, 0.03, 0.5), p["black"], 0.01), "Spine")
    add(tube("Valve", (-0.1, 0.24, 1.48), (0.1, 0.24, 1.48), 0.015, p["steel"]), "Spine")
    # hose from the tanks round the right hip, then the wand
    add(seg("Hose", [(0.1, 0.25, 0.97), (0.2, 0.15, 0.9), (0.22, -0.05, 0.98), (x + 0.02, -0.12, 1.12)],
            [0.022] * 4, p["black"], ring=6), "Weapon")
    add(tube("Wand", (x, -0.1, z), (x, -0.72, z), 0.022, p["steel"]), "Weapon")
    add(blk("WandBody", (x, -0.28, z - 0.01), (0.05, 0.22, 0.06), p["gun"], 0.008), "Weapon")
    add(blk("WandGrip", (x, -0.22, z - 0.07), (0.032, 0.04, 0.09), p["gun"], 0.006, rot=(-0.3, 0, 0)), "Weapon")
    add(blk("FrontGrip", (x, -0.5, z - 0.06), (0.032, 0.035, 0.08), p["gun"], 0.006), "Weapon")
    add(tube("Shroud", (x, -0.66, z), (x, -0.78, z), 0.03, p["steel"]), "Weapon")
    add(tube("Igniter", (x, -0.7, z - 0.04), (x, -0.76, z - 0.04), 0.01, p["gun"]), "Weapon")
    return (x, -0.8, z), (x + 0.01, -0.22, z - 0.07), (x - 0.01, -0.5, z - 0.06)


def _pistol(add, p):
    """Two-handed pistol grip. Returns muzzle and hands."""
    x, z = 0.08, 1.32
    add(blk("Slide", (x, -0.45, z), (0.03, 0.18, 0.04), p["gun"], 0.005), "Weapon")
    add(blk("Frame", (x, -0.43, z - 0.06), (0.028, 0.05, 0.1), p["gun"], 0.005, rot=(-0.25, 0, 0)), "Weapon")
    return (x, -0.55, z), (x + 0.02, -0.42, z - 0.07), (x - 0.03, -0.41, z - 0.06)


# --------------------------------------------------------------------------- the soldier

def soldier(faction, weapon="rifle"):
    """Detailed ~1.85 m soldier facing -Y with the shared skeleton and clips (see infantry_rig)."""
    p = palette(faction, weapon)
    parts = []

    def add(obj, bone):
        parts.append((obj, bone))
        return obj

    _legs(add, p, faction)
    _torso(add, p, faction, weapon)
    _head(add, p, faction, weapon)
    if weapon == "rifle":
        muzzle, right, left = _rifle(add, p, faction)
    elif weapon == "launcher":
        muzzle, right, left = _launcher(add, p, faction)
    elif weapon == "flamer":
        muzzle, right, left = _flamer(add, p)
    elif weapon == "none":
        muzzle, right, left = _pistol(add, p)
    else:
        raise ValueError("unknown infantry weapon: " + weapon)
    # arms reach from the shoulders to the hands on the weapon, elbows out and down
    r, l = Vector(right), Vector(left)
    _arm(add, p, "R", (0.215, 0.015, 1.41), (0.25, -0.05, 1.2) if weapon != "launcher" else (0.32, -0.08, 1.3),
         r, faction)
    l_elbow = (-0.13, -0.27, 1.17) if weapon != "launcher" else (-0.05, -0.25, 1.28)
    _arm(add, p, "L", (-0.215, 0.015, 1.41), l_elbow, l, faction)

    rig = infantry_rig._armature()
    body = infantry_rig._skin(parts, rig)
    infantry_rig._muzzle(muzzle)
    infantry_rig._clips(rig, weapon)
    return rig, body
