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


def bolts(prefix, points, radius, depth, mat, axis="x", vertices=4):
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
                               mat, 0.0, rotation=(0.5, 0, 0)))
        else:
            parts.append(plate(f"{prefix}Slat{i}", (cx + t * sx * 0.92, cy, cz + 0.035), (sx / slats * 0.55, sy * 0.92, 0.03),
                               mat, 0.0, rotation=(0, 0.5, 0)))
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


def road_wheel(name, location, radius, width, mats, bolts_n=0, dual=True):
    """Road wheel: rubber rim, steel disc with a hub, dark lightening holes (two materials: one draw call each).
    Origin at the hub (spins around X)."""
    x, y, z = location
    side = 1 if x > 0 else -1
    w = cylinder(name, location, radius, width, mats["rubber"], vertices=14, rotation=(0, HALF_PI, 0))
    parts = []
    discs = (-1, 1) if dual else (1,)
    for d in discs:
        dx = x + d * width * 0.5
        disc = cylinder(name + f"Disc{d}", (dx + d * 0.012, y, z), radius * 0.82, 0.03, mats["steel"], vertices=14,
                        rotation=(0, HALF_PI, 0))
        hub = cylinder(name + f"Hub{d}", (dx + d * 0.04, y, z), radius * 0.36, 0.06, mats["steel"], vertices=12,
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
                                  mats["rubber"], vertices=6, rotation=(0, HALF_PI, 0)))
    for p in parts:
        parent(p, w)
    return w


def sprocket(name, location, radius, width, mats, teeth=9):
    x, y, z = location
    w = cylinder(name, location, radius * 0.8, width, mats["steel_dark"], vertices=16, rotation=(0, HALF_PI, 0))
    parts = []
    for d in (-1, 1):
        ring = cylinder(name + f"Ring{d}", (x + d * width * 0.35, y, z), radius * 0.93, 0.05, mats["steel_dark"],
                        vertices=16, rotation=(0, HALF_PI, 0))
        parts.append(ring)
        for i in range(teeth):
            a = 2 * math.pi * i / teeth
            t = box(name + f"Tooth{d}{i}", (x + d * width * 0.35, y + math.cos(a) * radius, z + math.sin(a) * radius),
                    (0.05, 0.07, 0.08), mats["steel_dark"])
            turn(t, (a, 0, 0))
            parts.append(t)
    hub = cylinder(name + "Hub", (x + (1 if x > 0 else -1) * width * 0.55, y, z), radius * 0.4, 0.08,
                   mats["steel_dark"], vertices=8, rotation=(0, HALF_PI, 0))
    parts.append(hub)
    for p in parts:
        parent(p, w)
    return w


def harden_all(objs):
    for o in objs:
        if o and o.type == "MESH":
            for p in o.data.polygons:
                p.use_smooth = True


# --------------------------------------------------------------------------- more parts (vehicles)

def truck_wheel(name, location, radius, width, mats, nuts=5):
    """Truck wheel: bevelled tyre with tread blocks, steel rim and hub with wheel nuts. Origin at the hub."""
    x, y, z = location
    side = 1 if x > 0 else -1
    w = cylinder(name, location, radius, width, mats["rubber"], vertices=16, rotation=(0, HALF_PI, 0))
    finish(w, 0.05, 2, 30)
    parts = []
    for i in range(10):
        a = 2 * math.pi * i / 10
        t = box(f"{name}Tread{i}", (x, y + math.cos(a) * (radius + 0.005), z + math.sin(a) * (radius + 0.005)),
                (width * 0.8, 0.09, 0.04), mats["rubber"])
        turn(t, (a + HALF_PI, 0, 0))
        parts.append(t)
    rim = cylinder(f"{name}Rim", (x + side * width * 0.42, y, z), radius * 0.6, 0.06, mats["rim"], vertices=12,
                   rotation=(0, HALF_PI, 0))
    hub = cylinder(f"{name}Hub", (x + side * width * 0.5, y, z), radius * 0.25, 0.08, mats["rim"], vertices=10,
                   rotation=(0, HALF_PI, 0))
    parts += [rim, hub]
    for i in range(nuts):
        a = 2 * math.pi * i / nuts
        parts.append(cylinder(f"{name}Nut{i}", (x + side * width * 0.5, y + math.cos(a) * radius * 0.38,
                                               z + math.sin(a) * radius * 0.38), 0.025, 0.06, mats["rim"],
                              vertices=6, rotation=(0, HALF_PI, 0), smooth=False))
    for p in parts:
        parent(p, w)
    return w


def loft(name, sections, mat, ring=18, power=2.4, cap=True):
    """Smooth body through cross-sections [(y, z_centre, half_width, half_height), ...] ordered along Y.
    Each section is a superellipse (power 2 = ellipse, higher = boxier)."""
    bm = bmesh.new()
    rings = []
    for y, zc, hw, hh in sections:
        r = []
        for i in range(ring):
            a = 2 * math.pi * i / ring
            c, s = math.cos(a), math.sin(a)
            px = hw * math.copysign(abs(c) ** (2 / power), c)
            pz = hh * math.copysign(abs(s) ** (2 / power), s)
            r.append(bm.verts.new((px, y, zc + pz)))
        rings.append(r)
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(ring):
            j = (i + 1) % ring
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if cap:
        for r, sec in ((rings[0], sections[0]), (rings[-1], sections[-1])):
            if sec[2] > 0.01:
                bm.faces.new(r)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _link(name, bm, mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def dish(name, center, radius, depth, mat, back_mat=None, rings=6, segs=28, tilt=(0, 0, 0)):
    """Parabolic dish facing +Z (then turned by `tilt` around its centre): front surface, back shell, rim."""
    cx, cy, cz = center
    bm = bmesh.new()
    def surf(offset, flip):
        verts = [[bm.verts.new((cx, cy, cz + offset))]]
        for k in range(1, rings + 1):
            r = radius * k / rings
            z = cz + offset + depth * (r / radius) ** 2
            verts.append([bm.verts.new((cx + r * math.cos(2 * math.pi * i / segs), cy + r * math.sin(2 * math.pi * i / segs), z))
                          for i in range(segs)])
        for i in range(segs):
            j = (i + 1) % segs
            f = (verts[0][0], verts[1][i], verts[1][j])
            bm.faces.new(f[::-1] if flip else f)
        for k in range(1, rings):
            for i in range(segs):
                j = (i + 1) % segs
                f = (verts[k][i], verts[k + 1][i], verts[k + 1][j], verts[k][j])
                bm.faces.new(f[::-1] if flip else f)
        return verts[-1]
    front = surf(0.0, False)
    back = surf(-0.08, True)
    for i in range(segs):
        j = (i + 1) % segs
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _link(name, bm, mat)
    for p in o.data.polygons:
        p.use_smooth = True
    if any(tilt):
        turn(o, tilt, center)
    return o


def railing(prefix, points, height, mat, post_every=1.2, r=0.022):
    """Handrail along a polyline [(x, y, z), ...]: posts, top rail and mid rail."""
    out = []
    for k in range(len(points) - 1):
        a, b = Vector(points[k]), Vector(points[k + 1])
        n = max(1, int((b - a).length / post_every))
        for i in range(n + (1 if k == len(points) - 2 else 0)):
            p = a + (b - a) * (i / n)
            out.append(tube(f"{prefix}Post{k}_{i}", p, p + Vector((0, 0, height)), r, mat, vertices=5))
        for h in (height, height * 0.5):
            out.append(tube(f"{prefix}Rail{k}_{h}", a + Vector((0, 0, h)), b + Vector((0, 0, h)), r, mat, vertices=5))
    return out


def ladder(prefix, base, height, mat, facing="y", width=0.45, cage=False):
    x, y, z = base
    out = []
    off = (width / 2, 0, 0) if facing == "y" else (0, width / 2, 0)
    for s in (-1, 1):
        p = Vector((x + s * off[0], y + s * off[1], z))
        out.append(tube(f"{prefix}Side{s}", p, p + Vector((0, 0, height)), 0.022, mat, vertices=5))
    for k in range(int(height / 0.3)):
        h = z + 0.3 + k * 0.3
        out.append(tube(f"{prefix}Rung{k}", (x - off[0], y - off[1], h), (x + off[0], y + off[1], h), 0.014, mat, vertices=4))
    return out


def stairs(prefix, start, end, width, mat, rail_mat):
    """A straight steel stair from start (bottom, x y z) to end (top)."""
    a, b = Vector(start), Vector(end)
    d = b - a
    steps = max(3, int(d.z / 0.2))
    side = Vector((-d.y, d.x, 0)).normalized() * (width / 2)
    out = []
    for s in (-1, 1):
        out.append(tube(f"{prefix}Stringer{s}", a + side * s, b + side * s, 0.04, rail_mat, vertices=4))
        out.append(tube(f"{prefix}Hand{s}", a + side * s + Vector((0, 0, 0.9)), b + side * s + Vector((0, 0, 0.9)),
                        0.02, rail_mat, vertices=5))
        out.append(tube(f"{prefix}HandPost{s}", a + side * s, a + side * s + Vector((0, 0, 0.9)), 0.02, rail_mat, vertices=5))
        out.append(tube(f"{prefix}HandTop{s}", b + side * s, b + side * s + Vector((0, 0, 0.9)), 0.02, rail_mat, vertices=5))
    for k in range(steps):
        p = a + d * ((k + 0.5) / steps)
        st = box(f"{prefix}Step{k}", p, (width if abs(d.x) < abs(d.y) else 0.25, 0.25 if abs(d.x) < abs(d.y) else width, 0.04), mat)
        out.append(st)
    return out


def jersey(prefix, a, b, mat, height=0.8):
    """Concrete jersey barriers in a row from a to b (x, y)."""
    a, b = Vector((*a, 0)), Vector((*b, 0))
    d = b - a
    n = max(1, int(d.length / 2.0))
    ang = math.atan2(d.y, d.x)
    out = []
    for i in range(n):
        c = a + d * ((i + 0.5) / n)
        o = side_prism(f"{prefix}{i}", [(-0.3, 0.0), (0.3, 0.0), (0.12, 0.25), (0.08, height), (-0.08, height), (-0.12, 0.25)],
                       -d.length / n / 2 + 0.03, d.length / n / 2 - 0.03, mat, 0.02)
        turn(o, (0, 0, ang), (0, 0, 0))
        o.data.transform(Matrix.Translation(c))
        out.append(o)
    return out


def hesco(prefix, a, b, mats, height=1.4, size=1.0):
    """Wire-mesh gabion barrier (sand-filled baskets) from a to b (x, y)."""
    a, b = Vector((*a, 0)), Vector((*b, 0))
    d = b - a
    n = max(1, int(d.length / size))
    ang = math.atan2(d.y, d.x)
    out = []
    for i in range(n):
        c = a + d * ((i + 0.5) / n)
        o = box(f"{prefix}{i}", (c.x, c.y, height / 2), (size * 0.97, size * 0.97, height), mats["sand"])
        turn(o, (0, 0, ang))
        finish(o, 0.05, 1)
        out.append(o)
        top = box(f"{prefix}Top{i}", (c.x, c.y, height + 0.02), (size * 0.9, size * 0.9, 0.04), mats["sand_dark"])
        turn(top, (0, 0, ang))
        out.append(top)
    return out


def window_band(prefix, x0, x1, y, z, h, mats, panes, facing=-1, axis="x"):
    """A strip of framed windows on a wall at `y` (axis x) or at x=`y` (axis y)."""
    out = []
    L = x1 - x0
    if axis == "x":
        out.append(box(prefix + "Glass", ((x0 + x1) / 2, y + facing * 0.02, z), (L, 0.04, h), mats["glass"]))
        for i in range(panes + 1):
            out.append(box(f"{prefix}Mul{i}", (x0 + L * i / panes, y + facing * 0.05, z), (0.06, 0.05, h + 0.06), mats["frame"]))
        out.append(box(prefix + "Sill", ((x0 + x1) / 2, y + facing * 0.08, z - h / 2 - 0.04), (L + 0.1, 0.12, 0.06), mats["frame"]))
        out.append(box(prefix + "Head", ((x0 + x1) / 2, y + facing * 0.05, z + h / 2 + 0.03), (L + 0.06, 0.06, 0.06), mats["frame"]))
    else:
        out.append(box(prefix + "Glass", (y + facing * 0.02, (x0 + x1) / 2, z), (0.04, L, h), mats["glass"]))
        for i in range(panes + 1):
            out.append(box(f"{prefix}Mul{i}", (y + facing * 0.05, x0 + L * i / panes, z), (0.05, 0.06, h + 0.06), mats["frame"]))
        out.append(box(prefix + "Sill", (y + facing * 0.08, (x0 + x1) / 2, z - h / 2 - 0.04), (0.12, L + 0.1, 0.06), mats["frame"]))
    return out


def ac_unit(prefix, location, mats, facing=-1):
    """Wall-mounted air conditioner box with a fan grille."""
    x, y, z = location
    out = [plate(prefix, (x, y + facing * 0.25, z), (0.9, 0.5, 0.6), mats["cladding"], 0.02)]
    out.append(cylinder(prefix + "Grille", (x + 0.1, y + facing * 0.51, z), 0.22, 0.02, mats["steel_dark"], vertices=14,
                        rotation=(HALF_PI, 0, 0)))
    out.append(tube(prefix + "Pipe", (x - 0.35, y + facing * 0.1, z - 0.3), (x - 0.35, y + facing * 0.1, z - 1.6), 0.025,
                    mats["steel"], vertices=5))
    return out
