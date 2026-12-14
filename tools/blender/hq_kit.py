"""Building blocks for the detailed ("HQ") models: profile extrusions, chamfered plates, bolts, grilles and
shading clean-up. Same conventions as kit.py (X right, -Y front, Z up, metres; moving-part names).

The detailed models are built from many precise parts instead of a few boxes: armour plates are extruded
from real side or top profiles, every hard edge gets a small bevel so it catches the light, and flat faces
keep flat shading while the bevels shade smoothly (harden normals).
"""
import math
import bmesh
import bpy
from mathutils import Vector, Matrix, Euler
from common import material, box, cylinder, parent

HALF_PI = math.pi / 2


def _link(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
    return obj


def finish(obj, bevel=0.02, segments=2, angle=35.0):
    """Bevel hard edges and harden normals: flat faces stay flat, edges get a soft highlight."""
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(angle)
        mod.harden_normals = True
        mod.miter_outer = "MITER_ARC"
        for p in obj.data.polygons:
            p.use_smooth = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier="Bevel")
    return obj


def side_prism(name, profile, x0, x1, mat, bevel=0.03, center=None):
    """Extrude a closed side profile [(y, z), ...] (counter-clockwise seen from +X) from x0 to x1."""
    bm = bmesh.new()
    left = [bm.verts.new((x0, y, z)) for y, z in profile]
    right = [bm.verts.new((x1, y, z)) for y, z in profile]
    n = len(profile)
    bm.faces.new(list(reversed(left)))
    bm.faces.new(right)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((left[i], left[j], right[j], right[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(_link(name, bm, mat), bevel)


def top_prism(name, outline, z0, z1, mat, bevel=0.03, inset=0.0, top_scale=None):
    """Extrude a closed top outline [(x, y), ...] from z0 to z1. `inset` pulls the top edge in (sloped sides)."""
    bm = bmesh.new()
    cx = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)
    bottom = [bm.verts.new((x, y, z0)) for x, y in outline]
    top = []
    for x, y in outline:
        dx, dy = x - cx, y - cy
        d = math.hypot(dx, dy) or 1.0
        if top_scale:
            top.append(bm.verts.new((cx + dx * top_scale, cy + dy * top_scale, z1)))
        else:
            top.append(bm.verts.new((x - dx / d * inset, y - dy / d * inset, z1)))
    n = len(outline)
    bm.faces.new(list(reversed(bottom)))
    bm.faces.new(top)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bottom[i], bottom[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return finish(_link(name, bm, mat), bevel)


def turn(obj, rotation, pivot=None):
    """Rotate an object's mesh by Euler angles around `pivot` (default: its own bounding-box centre).
    (common.box() bakes the position into the mesh, so setting rotation_euler would turn around the origin.)"""
    if pivot is None:
        vs = [v.co for v in obj.data.vertices]
        pivot = (Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs))) +
                 Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))) / 2
    pivot = Vector(pivot)
    m = Matrix.Translation(pivot) @ Euler(rotation).to_matrix().to_4x4() @ Matrix.Translation(-pivot)
    obj.data.transform(m)
    obj.data.update()
    return obj


def plate(name, location, size, mat, bevel=0.015, rotation=(0, 0, 0)):
    o = box(name, location, size, mat)
    if any(rotation):
        turn(o, rotation)
    return finish(o, bevel)


def tube(name, a, b, radius, mat, vertices=12, cap_bevel=0.0):
    """Cylinder from point a to point b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    o = cylinder(name, (a + b) / 2, radius, d.length, mat, vertices=vertices)
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.transform_apply(rotation=True)
    if cap_bevel:
        finish(o, cap_bevel, 1, 50)
    return o


def bolts(prefix, points, radius, depth, mat, axis="x", vertices=6):
    out = []
    rot = {"x": (0, HALF_PI, 0), "y": (HALF_PI, 0, 0), "z": (0, 0, 0)}[axis]
    for i, p in enumerate(points):
        out.append(cylinder(f"{prefix}{i}", p, radius, depth, mat, vertices=vertices, rotation=rot, smooth=False))
    return out


def grille(prefix, center, size, slats, mat, frame_mat, along="y"):
    """A flat louvred grille on a horizontal surface: frame plus `slats` angled bars."""
    cx, cy, cz = center
    sx, sy = size
    parts = [plate(prefix + "Frame", (cx, cy, cz), (sx, sy, 0.04), frame_mat, 0.008)]
    for i in range(slats):
        t = (i + 0.5) / slats - 0.5
        if along == "y":
            parts.append(plate(f"{prefix}Slat{i}", (cx, cy + t * sy * 0.92, cz + 0.035), (sx * 0.92, sy / slats * 0.55, 0.03),
                               mat, 0.004, rotation=(0.5, 0, 0)))
        else:
            parts.append(plate(f"{prefix}Slat{i}", (cx + t * sx * 0.92, cy, cz + 0.035), (sx / slats * 0.55, sy * 0.92, 0.03),
                               mat, 0.004, rotation=(0, 0.5, 0)))
    return parts


def loop_band(name, circles, x0, x1, thickness, mat, steps=10):
    """A closed belt (tank track) around circles [(y, z, r), ...] given in order around the loop
    (counter-clockwise seen from +X). Built as the outer hull of the circles, thickness outward."""
    pts_in = []
    n = len(circles)
    # tangent points between consecutive circles (outer tangents) plus arcs around each circle
    def tangent(c1, c2):
        (y1, z1, r1), (y2, z2, r2) = c1, c2
        dy, dz = y2 - y1, z2 - z1
        d = math.hypot(dy, dz)
        a = math.atan2(dz, dy)
        b = math.acos(max(-1.0, min(1.0, (r1 - r2) / d)))
        ang = a - b   # outer tangent on the right-hand side when walking counter-clockwise... (see below)
        return ang
    angles = []
    for i in range(n):
        angles.append(tangent(circles[i], circles[(i + 1) % n]))
    for i in range(n):
        y, z, r = circles[i]
        a0 = angles[i - 1]
        a1 = angles[i]
        while a1 < a0:
            a1 += 2 * math.pi
        k = max(2, int((a1 - a0) / (math.pi / steps)) + 1)
        for s in range(k + 1):
            a = a0 + (a1 - a0) * s / k
            pts_in.append((y + r * math.cos(a), z + r * math.sin(a), a))
    bm = bmesh.new()
    rings = []
    for y, z, a in pts_in:
        oy, oz = math.cos(a) * thickness, math.sin(a) * thickness
        rings.append([bm.verts.new((x0, y, z)), bm.verts.new((x1, y, z)),
                      bm.verts.new((x1, y + oy, z + oz)), bm.verts.new((x0, y + oy, z + oz))])
    m = len(rings)
    for i in range(m):
        a, b = rings[i], rings[(i + 1) % m]
        for k in range(4):
            k2 = (k + 1) % 4
            try:
                bm.faces.new((a[k], a[k2], b[k2], b[k]))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _link(name, bm, mat)
    for p in o.data.polygons:
        p.use_smooth = False
    return o


def road_wheel(name, location, radius, width, mats, bolts_n=8, dual=True):
    """Road wheel: rubber rim, steel disc with a dished hub and bolt circle. Origin at the hub (spins around X)."""
    x, y, z = location
    side = 1 if x > 0 else -1
    w = cylinder(name, location, radius, width, mats["rubber"], vertices=20, rotation=(0, HALF_PI, 0))
    parts = []
    discs = (-1, 1) if dual else (1,)
    for d in discs:
        dx = x + d * width * 0.5
        disc = cylinder(name + f"Disc{d}", (dx + d * 0.012, y, z), radius * 0.82, 0.03, mats["steel"], vertices=20,
                        rotation=(0, HALF_PI, 0))
        hub = cylinder(name + f"Hub{d}", (dx + d * 0.04, y, z), radius * 0.36, 0.06, mats["steel_dark"], vertices=12,
                       rotation=(0, HALF_PI, 0))
        parts += [disc, hub]
        for i in range(bolts_n):
            a = 2 * math.pi * i / bolts_n
            parts.append(cylinder(name + f"Bolt{d}{i}", (dx + d * 0.075, y + math.cos(a) * radius * 0.25,
                                                        z + math.sin(a) * radius * 0.25), 0.018, 0.03,
                                  mats["steel_dark"], vertices=6, rotation=(0, HALF_PI, 0), smooth=False))
        # lightening holes on the disc so the spin reads from afar
        for i in range(5):
            a = 2 * math.pi * i / 5 + 0.3
            parts.append(cylinder(name + f"Hole{d}{i}", (dx + d * 0.03, y + math.cos(a) * radius * 0.58,
                                                        z + math.sin(a) * radius * 0.58), radius * 0.13, 0.012,
                                  mats["shadow"], vertices=10, rotation=(0, HALF_PI, 0)))
    for p in parts:
        parent(p, w)
    return w


def sprocket(name, location, radius, width, mats, teeth=11):
    x, y, z = location
    w = cylinder(name, location, radius * 0.8, width, mats["steel"], vertices=22, rotation=(0, HALF_PI, 0))
    parts = []
    for d in (-1, 1):
        ring = cylinder(name + f"Ring{d}", (x + d * width * 0.35, y, z), radius * 0.93, 0.05, mats["steel_dark"],
                        vertices=22, rotation=(0, HALF_PI, 0))
        parts.append(ring)
        for i in range(teeth):
            a = 2 * math.pi * i / teeth
            t = box(name + f"Tooth{d}{i}", (x + d * width * 0.35, y + math.cos(a) * radius, z + math.sin(a) * radius),
                    (0.05, 0.07, 0.08), mats["steel_dark"])
            turn(t, (a, 0, 0))
            parts.append(t)
    hub = cylinder(name + "Hub", (x + (1 if x > 0 else -1) * width * 0.55, y, z), radius * 0.4, 0.08,
                   mats["steel_dark"], vertices=12, rotation=(0, HALF_PI, 0))
    parts.append(hub)
    for p in parts:
        parent(p, w)
    return w


def harden_all(objs):
    for o in objs:
        if o and o.type == "MESH":
            for p in o.data.polygons:
                p.use_smooth = True
