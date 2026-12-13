"""Neutral map props: oil field, rocks, trees, ruined building."""
import math
import random
from common import reset_scene, export_glb, material, box, cylinder, cone, sphere, parent
from kit import bevel, empty, finalize, join, HALF_PI


def _jitter(obj, amount, seed, flat=False):
    rnd = random.Random(seed)
    for v in obj.data.vertices:
        v.co.x += rnd.uniform(-amount, amount)
        v.co.y += rnd.uniform(-amount, amount)
        if not flat:
            v.co.z += rnd.uniform(-amount, amount) * 0.6


def _rest_on_ground(obj):
    """Move an object up/down so its lowest vertex touches z = 0."""
    import bpy
    bpy.context.view_layer.update()
    obj.location.z -= min((obj.matrix_world @ v.co).z for v in obj.data.vertices)


def oil_field():
    """~8 m oil field: glossy black pool, pump jack with a moving arm, barrels."""
    oil = material("Oil", (0.005, 0.005, 0.006), metallic=0.3, roughness=0.05)
    dirt = material("OilDirt", (0.03, 0.025, 0.018), roughness=1.0)
    metal = material("PumpMetal", (0.25, 0.2, 0.05), metallic=0.15, roughness=0.5)
    dark = material("PumpDark", (0.03, 0.03, 0.03), metallic=0.15, roughness=0.65)
    barrel = material("Barrel", (0.25, 0.05, 0.02), metallic=0.1, roughness=0.55)
    stain = cylinder("Stain", (0, 0, 0.02), 4.0, 0.04, dirt, vertices=20)
    _jitter(stain, 0.25, 1, flat=True)
    pool = cylinder("Pool", (-0.6, 0.4, 0.05), 2.6, 0.06, oil, vertices=20)
    _jitter(pool, 0.2, 2, flat=True)
    for i in range(5):
        a = i * 1.3 + 0.4
        cylinder(f"Puddle{i}", (math.cos(a) * 3.0, math.sin(a) * 3.0, 0.045), 0.5 + (i % 2) * 0.3, 0.05, oil, vertices=10)
    # pump jack (front right)
    box("PumpBase", (1.8, -1.6, 0.2), (1.2, 3.0, 0.4), dark)
    for s in (-1, 1):
        box(f"PumpLeg{s}", (1.8 + s * 0.35, -1.4, 1.2), (0.12, 0.6, 2.0), metal)
    arm = box("PumpArm", (1.8, -1.4, 2.25), (0.25, 0.25, 0.25), metal)
    beam = box("PumpBeam", (1.8, -1.4, 2.25), (0.22, 3.4, 0.3), metal)
    parent(beam, arm)
    head = box("PumpHead", (1.8, -3.05, 2.0), (0.35, 0.4, 0.9), metal)
    parent(head, arm)
    weight = box("PumpWeight", (1.8, 0.2, 2.0), (0.6, 0.5, 0.6), dark)
    parent(weight, arm)
    cylinder("WellHead", (1.8, -3.05, 0.5), 0.18, 1.0, dark, vertices=10)
    for i, (x, y) in enumerate(((-3.0, -2.2), (-2.5, -2.8), (-3.4, -2.9))):
        cylinder(f"Barrel{i}", (x, y, 0.45), 0.3, 0.9, barrel, vertices=12)
    finalize(keep=("PumpArm",))


def rock(name, seed, size):
    stone = material("Stone", (0.05, 0.047, 0.042), roughness=0.95)
    rnd = random.Random(seed)
    parts = []
    for i in range(3):
        r = size * rnd.uniform(0.5, 0.8)
        bpy_rock = sphere(f"Rock{i}", (rnd.uniform(-0.5, 0.5) * size, rnd.uniform(-0.5, 0.5) * size, r * 0.45), r,
                          stone, segments=7, scale=(1.0, rnd.uniform(0.7, 1.1), 0.75))
        _jitter(bpy_rock, r * 0.18, seed + i)
        parts.append(bpy_rock)
    for o in parts:
        for poly in o.data.polygons:
            poly.use_smooth = False
    # rest everything on the ground
    import bpy
    bpy.context.view_layer.update()
    min_z = min(min((o.matrix_world @ v.co).z for v in o.data.vertices) for o in parts)
    for o in parts:
        o.location.z -= min_z
    finalize()


def tree_pine():
    bark = material("Bark", (0.07, 0.035, 0.015), roughness=0.9)
    leaf = material("PineLeaf", (0.02, 0.08, 0.03), roughness=0.8)
    cylinder("Trunk", (0, 0, 1.0), 0.22, 2.0, bark, vertices=8)
    for i, (r, z) in enumerate(((2.0, 2.2), (1.6, 3.4), (1.15, 4.5), (0.7, 5.5))):
        cone(f"Needles{i}", (0, 0, z), r, 0.0, 1.8, leaf, vertices=9)
    finalize()


def tree_broad():
    bark = material("Bark", (0.07, 0.035, 0.015), roughness=0.9)
    leaf = material("BroadLeaf", (0.05, 0.13, 0.025), roughness=0.8)
    cylinder("Trunk", (0, 0, 1.4), 0.28, 2.8, bark, vertices=8)
    rnd = random.Random(5)
    for i in range(5):
        c = sphere(f"Crown{i}", (rnd.uniform(-0.9, 0.9), rnd.uniform(-0.9, 0.9), 3.6 + rnd.uniform(-0.3, 0.8)),
                   rnd.uniform(1.2, 1.6), leaf, segments=8)
        _jitter(c, 0.15, i)
        for poly in c.data.polygons:
            poly.use_smooth = False
    finalize()


def ruined_building():
    """~10 x 8 m shell of a bombed building: broken walls, rubble."""
    wall = material("RuinWall", (0.09, 0.08, 0.065), roughness=0.95)
    brick = material("RuinBrick", (0.08, 0.03, 0.015), roughness=0.95)
    dark = material("RuinDark", (0.02, 0.02, 0.02), roughness=1.0)
    box("Floor", (0, 0, 0.1), (10, 8, 0.2), wall)
    # walls of uneven height (stepped tops look broken)
    heights_back = [5.0, 4.4, 3.1, 4.8, 2.2]
    for i, h in enumerate(heights_back):
        box(f"BackWall{i}", (-4 + i * 2, 3.8, h / 2), (2.0, 0.4, h), wall)
    heights_left = [4.6, 3.0, 1.2, 0.6]
    for i, h in enumerate(heights_left):
        box(f"LeftWall{i}", (-4.8, 2.8 - i * 2, h / 2), (0.4, 2.0, h), wall)
    box("FrontWall0", (-3.5, -3.8, 1.4), (3.0, 0.4, 2.8), wall)
    box("FrontWall1", (2.8, -3.8, 0.6), (2.0, 0.4, 1.2), wall)
    for i in range(3):
        box(f"WindowHole{i}", (-4 + i * 2, 3.57, 3.0), (0.9, 0.1, 1.0), dark)
    box("FloorBeam", (-1.0, 1.0, 3.3), (6.0, 0.3, 0.3), dark).rotation_euler.y = math.radians(12)
    rnd = random.Random(11)
    for i in range(14):
        r = rnd.uniform(0.3, 0.8)
        chunk = box(f"Rubble{i}", (rnd.uniform(-4, 4.5), rnd.uniform(-3.4, 3.0), r * 0.3),
                    (r * 1.4, r, r * 0.7), brick if i % 2 else wall)
        chunk.rotation_euler = (rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(0, 3.1))
        _rest_on_ground(chunk)
    finalize()


def build():
    for name, fn in (("oil_field", oil_field), ("tree_pine", tree_pine), ("tree_broad", tree_broad),
                     ("ruined_building", ruined_building)):
        reset_scene()
        fn()
        export_glb(name, "props")
    for name, seed, size in (("rock_a", 3, 1.6), ("rock_b", 8, 2.6)):
        reset_scene()
        rock(name, seed, size)
        export_glb(name, "props")
