"""Rebel models (Module 27): patched-up pickups and old trucks; mud brick, sandbags and tin roofs."""
import math
from common import reset_scene, export_glb, box, cylinder, cone, sphere, parent
import kit
from kit import (unit_palette, building_palette, wedge, bevel, wheel_set, turret, team_stripe, infantry,
                 empty, finalize, slab, windows, door, sandbags, flagpole, fan, searchlight, pivot, HALF_PI)

F = "rebels"


# =========================================================================== units

def _pickup(p, length=4.6, cab_y=-0.9):
    """A pickup truck: cab at the front, open bed behind. Returns the bed's top height."""
    wheel_set((-0.95, 0.95), (-1.45, 1.35), 0.42, 0.38, p)
    box("Chassis", (0, 0, 0.7), (1.9, length, 0.35), p["dark"])
    bevel(box("Hood", (0, -1.85, 1.08), (1.8, 0.9, 0.42), p["body"]), 0.08)
    bevel(box("Cab", (0, cab_y, 1.45), (1.8, 1.2, 1.1), p["body"]), 0.08)
    box("Windshield", (0, cab_y - 0.61, 1.62), (1.5, 0.06, 0.45), p["glass"])
    box("Bumper", (0, -2.35, 0.8), (2.0, 0.15, 0.22), p["metal"])
    box("BedFloor", (0, 1.0, 1.0), (1.85, 2.3, 0.15), p["body"])
    for s in (-1, 1):
        box(f"BedSide{s}", (s * 0.9, 1.0, 1.3), (0.08, 2.3, 0.45), p["body"])
        box(f"Rust{s}", (s * 0.94, 0.6, 1.2), (0.03, 0.7, 0.25), p["rust"])
    box("Tailgate", (0, 2.12, 1.3), (1.85, 0.08, 0.45), p["body"])
    team_stripe((0, cab_y, 2.02), (1.5, 1.0, 0.05), p)
    return 1.1


def builder():
    p = unit_palette(F)
    _pickup(p)
    # tools and planks in the bed, a small crane
    box("Planks", (0, 1.0, 1.25), (1.4, 2.0, 0.3), p["cloth"])
    cylinder("CraneMast", (0.6, 1.6, 2.1), 0.08, 1.8, p["metal"], vertices=8)
    box("CraneArm", (0.6, 1.0, 2.95), (0.1, 1.4, 0.1), p["metal"])
    box("Hook", (0.6, 0.35, 2.6), (0.1, 0.1, 0.5), p["dark"])
    finalize()


def oil_truck():
    p = unit_palette(F)
    wheel_set((-1.0, 1.0), (-1.7, 0.6, 1.7), 0.46, 0.4, p)
    box("Chassis", (0, 0, 0.75), (2.0, 5.0, 0.35), p["dark"])
    bevel(box("Cab", (0, -1.8, 1.5), (2.0, 1.3, 1.1), p["body"]), 0.08)
    box("Windshield", (0, -2.46, 1.65), (1.6, 0.06, 0.4), p["glass"])
    team_stripe((0, -1.8, 2.07), (1.6, 0.9, 0.05), p)
    # mismatched drums strapped on the back
    for i, (x, y) in enumerate(((-0.5, 0.0), (0.5, 0.0), (-0.5, 1.2), (0.5, 1.2), (0.0, 2.1))):
        cylinder(f"Drum{i}", (x, y, 1.45), 0.42, 1.0, p["rust"] if i % 2 else p["metal"], vertices=12)
    box("Strap", (0, 0.6, 1.6), (1.9, 0.08, 0.06), p["dark"])
    finalize()


def militia():
    infantry(unit_palette(F), F, "rifle")


def rpg_team():
    infantry(unit_palette(F), F, "launcher")


def hijacker():
    infantry(unit_palette(F), F, "none")


def technical():
    p = unit_palette(F)
    _pickup(p)
    cylinder("Mount", (0, 1.0, 1.5), 0.1, 0.8, p["metal"], vertices=8)
    t = turret((0, 1.0, 2.0), (0.5, 0.7, 0.35), p, barrel_len=1.3, barrel_r=0.05, front=0.1, top_narrow=0.05)
    shield = box("GunShield", (0, 0.6, 2.15), (0.8, 0.06, 0.5), p["team"])
    parent(shield, t)
    box_ammo = box("AmmoBox", (0.3, 1.15, 1.95), (0.2, 0.3, 0.2), p["dark"])
    parent(box_ammo, t)
    finalize(keep=("Turret",))


def quad_cannon():
    p = unit_palette(F)
    wheel_set((-1.05, 1.05), (-1.7, 0.4, 1.7), 0.46, 0.4, p)
    box("Chassis", (0, 0, 0.75), (2.1, 5.0, 0.35), p["dark"])
    bevel(box("Cab", (0, -1.75, 1.5), (2.0, 1.3, 1.1), p["body"]), 0.08)
    box("Windshield", (0, -2.41, 1.65), (1.6, 0.06, 0.4), p["glass"])
    box("Deck", (0, 0.8, 1.1), (2.1, 3.2, 0.35), p["body"])
    team_stripe((0, -1.75, 2.07), (1.6, 0.9, 0.05), p)
    cylinder("Ring", (0, 0.9, 1.35), 0.8, 0.15, p["metal"], vertices=16)
    t = turret((0, 0.9, 1.85), (1.2, 1.2, 0.6), p, barrel_len=2.0, barrel_r=0.05, barrels=4, barrel_spacing=0.25,
               front=0.2, top_narrow=0.1, elevation=math.radians(30), barrel_z=0.1)
    for s in (-1, 1):
        plate = box(f"Plate{s}", (s * 0.65, 0.7, 1.9), (0.06, 1.0, 0.7), p["team"])
        parent(plate, t)
    finalize(keep=("Turret",))


# =========================================================================== buildings

def hq():
    p = building_palette(F)
    z = slab((12, 12), p)
    bevel(box("Compound", (0, 0.8, z + 1.8), (10.0, 8.5, 3.6), p["wall"]), 0.15)
    box("Roof", (0, 0.8, z + 3.7), (10.4, 8.9, 0.2), p["roof"])
    bevel(box("Upper", (-2.0, 1.8, z + 4.9), (4.5, 4.5, 2.2), p["wall"]), 0.12)
    box("UpperRoof", (-2.0, 1.8, z + 6.05), (4.8, 4.8, 0.15), p["roof"])
    windows((-4.0, 4.0), -3.5, z + 2.3, 5, (0.6, 0.6), p)
    door(0, -3.45, z, 2.4, 2.6, p)
    box("Awning", (0, -4.3, z + 2.9), (4.0, 1.8, 0.08), p["cloth"])
    for s in (-1, 1):
        box(f"AwningPole{s}", (s * 1.9, -5.1, z + 1.45), (0.1, 0.1, 2.9), p["metal"])
        box(f"Banner{s}", (s * 3.6, -3.32, z + 2.2), (1.0, 0.06, 2.0), p["team"])
    sandbags((-5.5, -5.4), (-1.8, -5.4), p["slab"])
    sandbags((1.8, -5.4), (5.5, -5.4), p["slab"])
    # radio mast with a turning dish
    cylinder("Mast", (3.0, 3.0, z + 6.0), 0.1, 5.0, p["metal"], vertices=6)
    radar = cylinder("Radar", (3.0, 3.0, z + 8.6), 0.7, 0.1, p["metal"], vertices=12, rotation=(math.radians(70), 0, 0))
    flagpole((-5.2, -2.0, z + 3.8), p, 3.5)
    empty("Exit", (0, -6.6, 0))
    finalize(keep=("Radar",))


def barracks():
    p = building_palette(F)
    z = slab((10, 8), p)
    # tents and a shack
    for i, x in enumerate((-2.8, 0.6)):
        wedge(f"Tent{i}", (x, 1.0, z + 1.2), (3.0, 4.5, 2.4), p["cloth"], top_narrow=0.48, bevel_w=0.02)
    bevel(box("Shack", (3.4, 1.2, z + 1.3), (2.6, 3.4, 2.6), p["wall"]), 0.1)
    box("ShackRoof", (3.4, 1.2, z + 2.68), (3.0, 3.8, 0.12), p["roof"])
    team_stripe((3.4, -0.52, z + 2.2), (2.5, 0.06, 0.3), p)
    # firing range targets and a crate pile
    for i in range(3):
        box(f"Target{i}", (-3.6 + i * 1.2, -3.2, z + 0.8), (0.7, 0.08, 1.0), p["stripe"])
    for i in range(3):
        box(f"Crate{i}", (3.0 + (i % 2) * 0.9, -2.5, z + 0.4 + (i // 2) * 0.8), (0.8, 0.8, 0.8), p["roof"])
    flagpole((-4.4, 3.4, z), p, 4.0)
    empty("Exit", (-0.5, -4.6, 0))
    finalize()


def refinery():
    p = building_palette(F)
    z = slab((12, 10), p)
    # open pit with a pump jack and tanks
    box("Pit", (-3.0, 1.0, z + 0.05), (4.5, 6.0, 0.1), p["dark"])
    for i, y in enumerate((-0.8, 2.6)):
        cylinder(f"Tank{i}", (-3.0, y, z + 1.6), 1.3, 3.2, p["metal"], vertices=14)
        cylinder(f"TankBand{i}", (-3.0, y, z + 2.2), 1.33, 0.4, p["team"], vertices=14)
    bevel(box("Shed", (2.6, 2.6, z + 1.3), (4.0, 3.6, 2.6), p["wall"]), 0.1)
    box("ShedRoof", (2.6, 2.6, z + 2.68), (4.4, 4.0, 0.12), p["roof"])
    cylinder("Burner", (5.0, 4.2, z + 2.5), 0.2, 5.0, p["metal"], vertices=8)
    sphere("Flame", (5.0, 4.2, z + 5.2), 0.3, p["light"], segments=8)
    box("DockPad", (2.6, -2.4, z + 0.03), (4.6, 4.0, 0.06), p["slab"])
    box("Hopper", (2.6, -0.2, z + 1.0), (2.4, 1.0, 1.4), p["metal"])
    # pump jack: an A-frame with a rocking beam
    for s in (-1, 1):
        leg = box(f"JackLeg{s}", (s * 0.3, -0.2, z + 1.1), (0.12, 0.12, 2.2), p["metal"])
        leg.rotation_euler.x = 0.0
    beam = box("Rocker0", (0.0, -0.2, z + 2.3), (0.22, 3.0, 0.25), p["rust"] if "rust" in p else p["roof"])
    head = box("JackHead", (0.0, -1.75, z + 2.1), (0.3, 0.3, 0.7), p["metal"])
    parent(head, beam)
    pivot(beam, (0.0, -0.2, z + 2.3))
    team_stripe((2.6, -0.72, z + 1.5), (2.4, 0.05, 0.25), p)
    empty("Dock", (2.6, -2.4, 0))
    empty("Exit", (2.6, -5.8, 0))
    finalize()


def war_factory():
    p = building_palette(F)
    z = slab((14, 12), p)
    # big tin-roofed workshop, open front
    for s in (-1, 1):
        box(f"Wall{s}", (s * 6.0, 0.8, z + 2.4), (0.8, 9.5, 4.8), p["wall"])
    box("BackWall", (0, 5.2, z + 2.4), (12.8, 0.8, 4.8), p["wall"])
    wedge("Roof", (0, 0.8, z + 5.3), (13.4, 10.0, 1.2), p["roof"], top_narrow=0.45, bevel_w=0.02)
    box("Floor", (0, 0.4, z + 0.05), (11.0, 8.5, 0.1), p["dark"])
    for s in (-1, 1):
        box(f"LiftPost{s}", (-2.5 + s * 1.2, 2.0, z + 1.5), (0.2, 0.2, 3.0), p["dark"])
    box("Piston0", (-2.5, 2.0, z + 1.3), (2.0, 3.6, 1.0), p["metal"])     # a car going up and down on the lift
    for i in range(3):
        box(f"Crate{i}", (3.5, 2.5 - i * 1.1, z + 0.5), (1.0, 1.0, 1.0), p["roof"])
    for s in (-1, 1):
        box(f"Banner{s}", (s * 6.42, -3.5, z + 3.0), (0.06, 1.2, 2.4), p["team"])
    team_stripe((0, -3.9, z + 4.7), (12.8, 0.1, 0.4), p)
    empty("Exit", (0, -7.5, 0))
    finalize()


def tunnel():
    p = building_palette(F)
    z = slab((7, 7), p, 0.2)
    # a sandbagged hole in the ground with a corrugated cover
    cone("Mound", (0, 0.3, z + 0.6), 3.2, 2.2, 1.2, p["slab"], vertices=16)
    box("Mouth", (0, -1.6, z + 0.7), (2.0, 1.2, 1.3), p["dark"])
    wedge("Cover", (0, -1.4, z + 1.55), (2.6, 2.0, 0.5), p["roof"], top_narrow=0.3, bevel_w=0.02)
    for s in (-1, 1):
        box(f"Post{s}", (s * 1.1, -2.2, z + 0.8), (0.15, 0.15, 1.6), p["metal"])
    team_stripe((0, -2.42, z + 1.45), (2.2, 0.05, 0.2), p)
    sandbags((-3.0, -2.6), (-1.4, -2.9), p["slab"], 0.5)
    sandbags((1.4, -2.9), (3.0, -2.6), p["slab"], 0.5)
    searchlight("Scan0", (1.1, -2.2, z + 1.8), p)
    empty("Exit", (0, -4.4, 0))
    finalize()


def rocket_nest():
    p = building_palette(F)
    z = slab((5, 5), p, 0.25)
    for a in range(6):
        ang = math.radians(a * 60)
        sandbags((math.cos(ang) * 2.2, math.sin(ang) * 2.2),
                 (math.cos(ang + 0.9) * 2.2, math.sin(ang + 0.9) * 2.2), p["slab"], 0.7)
    cylinder("Base", (0, 0, z + 0.4), 0.9, 0.8, p["metal"], vertices=10)
    up = {"body": p["roof"], "metal": p["metal"], "dark": p["dark"]}
    t = turret((0, 0, z + 1.2), (1.2, 1.4, 0.6), up, barrel_len=1.6, barrel_r=0.14, barrels=3, barrel_spacing=0.32,
               front=0.2, top_narrow=0.1, elevation=math.radians(15))
    plate = box("TeamPlate", (0, 0.72, z + 1.25), (1.1, 0.06, 0.4), p["team"])
    parent(plate, t)
    finalize(keep=("Turret",))


def black_market():
    p = building_palette(F)
    z = slab((10, 8), p)
    # market stalls under tarps around a storehouse
    bevel(box("Store", (0, 1.8, z + 1.6), (8.0, 3.6, 3.2), p["wall"]), 0.1)
    box("StoreRoof", (0, 1.8, z + 3.28), (8.4, 4.0, 0.15), p["roof"])
    for i, x in enumerate((-3.0, 0.0, 3.0)):
        tarp = box(f"Tarp{i}" if i != 1 else "Sway0", (x, -1.6, z + 2.3), (2.6, 2.4, 0.06), p["team"] if i == 1 else p["cloth"])
        if i == 1:
            pivot(tarp, (x, -0.4, z + 2.3))     # flaps around its back edge
        for sx in (-1, 1):
            box(f"Pole{i}{sx}", (x + sx * 1.2, -2.7, z + 1.15), (0.08, 0.08, 2.3), p["metal"])
        box(f"Counter{i}", (x, -1.4, z + 0.5), (2.2, 1.0, 1.0), p["roof"])
    for i in range(4):
        cylinder(f"Barrel{i}", (-3.6 + i * 0.7, 3.9, z + 0.5), 0.3, 1.0, p["metal"], vertices=10)
    windows((-3.0, 3.0), -0.03, z + 2.4, 3, (0.8, 0.5), p)
    team_stripe((0, -0.02, z + 3.0), (7.8, 0.06, 0.25), p)
    finalize()


def scud_battery():
    """Superweapon (Module 28): an old launcher truck with a big rocket on its rail, under a camouflage net."""
    p = building_palette(F)
    u = unit_palette(F)
    z = slab((10, 10), p)
    # the launcher truck
    for x in (-1.1, 1.1):
        for y in (-2.4, -0.6, 1.2, 2.6):
            cylinder(f"Wheel{x}{y}", (x, y, z + 0.5), 0.5, 0.4, u["dark"], vertices=12, rotation=(0, HALF_PI, 0))
    box("TruckBed", (0, 0.4, z + 1.05), (2.2, 6.4, 0.5), u["body"])
    bevel(box("TruckCab", (0, -3.3, z + 1.6), (2.1, 1.6, 1.5), u["body"]), 0.08)
    box("TruckGlass", (0, -4.12, z + 1.9), (1.7, 0.06, 0.5), u["glass"])
    box("Rail", (0, 0.8, z + 2.3), (0.5, 5.6, 0.25), u["metal"]).rotation_euler.x = math.radians(18)
    rocket = cylinder("Rocket", (0, 1.0, z + 2.85), 0.45, 5.4, u["metal"], vertices=14, rotation=(HALF_PI - math.radians(18), 0, 0))
    nose = cone("RocketNose", (0, -1.75, z + 1.95), 0.45, 0.0, 1.2, p["team"], vertices=14, rotation=(-HALF_PI - math.radians(18), 0, 0))
    for s in (-1, 1):
        box(f"Fin{s}", (s * 0.55, 3.5, z + 3.6), (0.5, 0.8, 0.08), u["dark"])
    team_stripe((0, -3.3, z + 2.38), (1.9, 1.3, 0.05), p)
    # camouflage net on poles, sandbags and fuel drums
    for x, y in ((-3.6, -3.6), (3.6, -3.6), (-3.6, 3.6), (3.6, 3.6)):
        cylinder(f"Pole{x}{y}", (x, y, z + 2.2), 0.08, 4.4, p["metal"], vertices=6)
    box("Sway", (0, 0, z + 4.45), (7.6, 7.6, 0.06), p["cloth"])
    sandbags((-4.5, -4.6), (4.5, -4.6), p["slab"])
    for i in range(3):
        cylinder(f"Drum{i}", (3.4, 1.0 + i * 0.75, z + 0.45), 0.32, 0.9, p["rust"] if "rust" in p else p["metal"], vertices=10)
    empty("Exit", (-3.0, -5.6, 0))
    finalize()

UNITS = {
    "builder": builder, "oil_truck": oil_truck, "militia": militia, "rpg_team": rpg_team, "hijacker": hijacker,
    "technical": technical, "quad_cannon": quad_cannon,
}
BUILDINGS = {
    "hq": hq, "barracks": barracks, "refinery": refinery, "war_factory": war_factory, "tunnel": tunnel,
    "rocket_nest": rocket_nest, "black_market": black_market, "scud_battery": scud_battery,
}


def build():
    import hq_rebels
    import hq_infantry
    for name, fn in {**UNITS, **BUILDINGS}.items():
        reset_scene()
        kit.CONTEXT = {"faction": F, "kind": "building" if name in BUILDINGS else "unit"}
        detailed = getattr(hq_rebels, name, None)
        if detailed:
            # detailed model (Module 33): hand-built detail instead of the generic dressing, bigger bake texture
            kit.CONTEXT.update({"dress": False, "tex": 1024 if name in BUILDINGS else 512})
            fn = detailed
        weapon = hq_infantry.SOLDIERS[F].get(name)
        if weapon:
            # detailed soldier (Module 33) on the shared Module 17 rig
            kit.CONTEXT.update({"dress": False, "tex": hq_infantry.TEXTURE})
            fn = lambda: hq_infantry.soldier(F, weapon)
        fn()
        export_glb(name, F)
    kit.CONTEXT = None
