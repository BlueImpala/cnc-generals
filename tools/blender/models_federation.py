"""Federation models: heavy, boxy olive-drab vehicles; brutalist concrete-and-rust buildings."""
import math
from common import reset_scene, export_glb, box, cylinder, cone, sphere, parent
import kit
from kit import (unit_palette, building_palette, wedge, bevel, wheel_set, tracks, turret, team_stripe,
                 infantry, empty, finalize, slab, windows, door, sandbags, flagpole, fan, searchlight, pivot, HALF_PI)

F = "federation"


# =========================================================================== units

def builder():
    p = unit_palette(F)
    for x in (-1.15, 1.15):
        tracks(x, 4.2, 0.65, 0.8, p, wheels=4)
    bevel(box("Chassis", (0, 0.4, 1.15), (1.8, 3.2, 0.7), p["body"]), 0.06)
    bevel(box("Cab", (0, -0.4, 2.0), (1.6, 1.5, 1.1), p["body"]), 0.06)
    for s in (-1, 1):
        box(f"SideWindow{s}", (s * 0.81, -0.4, 2.1), (0.06, 1.0, 0.5), p["glass"])
    box("FrontWindow", (0, -1.16, 2.1), (1.3, 0.06, 0.5), p["glass"])
    team_stripe((0, -0.4, 2.58), (1.4, 1.3, 0.06), p)
    cylinder("Exhaust", (0.6, 1.3, 2.2), 0.1, 1.4, p["metal"], vertices=8)
    # big curved dozer blade
    blade = box("Blade", (0, -2.65, 0.75), (2.9, 0.25, 1.1), p["metal"])
    bevel(blade, 0.05)
    box("BladeEdge", (0, -2.8, 0.25), (2.9, 0.15, 0.12), p["dark"])
    for s in (-1, 1):
        box(f"BladeArm{s}", (s * 1.0, -2.0, 0.8), (0.2, 1.2, 0.2), p["dark"])
    box("Ripper", (0, 2.3, 0.6), (0.3, 0.4, 0.9), p["dark"])
    finalize()


def oil_truck():
    p = unit_palette(F)
    wheel_set((-1.1, 1.1), (-1.9, 0.9, 1.9), 0.5, 0.45, p)
    box("Chassis", (0, 0, 0.8), (2.3, 5.4, 0.4), p["dark"])
    bevel(box("Cab", (0, -1.95, 1.6), (2.2, 1.4, 1.2), p["body"]), 0.08)
    box("Windshield", (0, -2.66, 1.75), (1.8, 0.06, 0.45), p["glass"])
    box("Grille", (0, -2.67, 1.15), (1.4, 0.06, 0.4), p["metal"])
    team_stripe((0, -1.95, 2.23), (1.8, 1.0, 0.06), p)
    tank = box("Tank", (0, 0.85, 1.8), (2.2, 3.2, 1.6), p["body"])
    bevel(tank, 0.4, 3)
    box("TankBand", (0, 0.85, 1.8), (2.26, 0.35, 1.62), p["team"])
    cylinder("Hatch", (0, 0.2, 2.67), 0.3, 0.15, p["metal"], vertices=10)
    cylinder("Valve", (0, 2.5, 1.2), 0.15, 0.3, p["metal"], vertices=8, rotation=(HALF_PI, 0, 0))
    finalize()


def conscript():
    infantry(unit_palette(F), F, "rifle")


def flame_trooper():
    infantry(unit_palette(F), F, "flamer")


def heavy_tank():
    p = unit_palette(F)
    for x in (-1.5, 1.5):
        tracks(x, 6.4, 0.95, 1.0, p, wheels=6)
    wedge("Hull", (0, 0, 1.3), (2.4, 6.2, 0.8), p["body"], front=0.9, back=0.3, top_narrow=0.05)
    for s in (-1, 1):
        box(f"Skirt{s}", (s * 1.5, 0, 1.08), (1.05, 6.2, 0.12), p["body"])
        box(f"Fuel{s}", (s * 0.8, 2.75, 1.85), (0.5, 0.6, 0.5), p["dark"])
    team_stripe((0, -2.0, 1.55), (2.0, 0.35, 0.05), p)
    t = turret((0, 0.4, 2.15), (2.4, 2.8, 0.8), p, barrel_len=3.9, barrel_r=0.13, front=0.5, back=0.25,
               top_narrow=0.35)
    for s in (-1, 1):
        armor = box(f"TurretPlate{s}", (s * 1.22, 0.3, 2.1), (0.12, 1.6, 0.5), p["team"])
        parent(armor, t)
    hatch = cylinder("Cupola", (0.5, 0.9, 2.65), 0.35, 0.3, p["body"], vertices=10)
    parent(hatch, t)
    mg = box("RoofMG", (0.5, 0.45, 2.85), (0.08, 0.8, 0.08), p["dark"])
    parent(mg, t)
    finalize(keep=("Turret",))


def siege_tank():
    p = unit_palette(F)
    for x in (-1.45, 1.45):
        tracks(x, 6.2, 0.9, 0.95, p, wheels=6)
    wedge("Hull", (0, 0.2, 1.25), (2.3, 5.8, 0.7), p["body"], front=0.6, back=0.2)
    team_stripe((0, -1.8, 1.53), (1.9, 0.35, 0.05), p)
    t = turret((0, 0.9, 2.25), (2.6, 3.4, 1.3), p, barrel_len=3.6, barrel_r=0.16, front=0.4, back=0.1,
               top_narrow=0.2, elevation=math.radians(12), barrel_z=-0.1)
    for s in (-1, 1):
        side = box(f"CasemateStripe{s}", (s * 1.31, 0.9, 2.4), (0.06, 2.6, 0.35), p["team"])
        parent(side, t)
    rack = box("ShellRack", (0, 2.55, 2.1), (2.0, 0.4, 0.8), p["dark"])
    parent(rack, t)
    for s in (-1, 1):
        box(f"Spade{s}", (s * 0.9, 3.25, 0.5), (0.6, 0.15, 0.7), p["metal"])
    finalize(keep=("Turret",))


def flak_truck():
    p = unit_palette(F)
    wheel_set((-1.1, 1.1), (-1.8, 0.6, 1.8), 0.5, 0.45, p)
    box("Chassis", (0, 0, 0.8), (2.3, 5.2, 0.4), p["dark"])
    bevel(box("Cab", (0, -1.85, 1.6), (2.2, 1.4, 1.2), p["body"]), 0.08)
    box("Windshield", (0, -2.56, 1.75), (1.8, 0.06, 0.45), p["glass"])
    box("Deck", (0, 0.8, 1.2), (2.3, 3.4, 0.4), p["body"])
    team_stripe((0, -1.85, 2.23), (1.8, 1.0, 0.06), p)
    cylinder("Ring", (0, 0.9, 1.5), 0.9, 0.2, p["metal"], vertices=16)
    t = turret((0, 0.9, 2.0), (1.5, 1.6, 0.8), p, barrel_len=2.4, barrel_r=0.07, barrels=2, barrel_spacing=0.5,
               front=0.3, top_narrow=0.15, elevation=math.radians(35), barrel_z=0.1)
    for s in (-1, 1):
        shield = box(f"Shield{s}", (s * 0.8, 0.6, 2.05), (0.08, 1.4, 0.9), p["team"])
        parent(shield, t)
    dish = cylinder("RadarDish", (0, 1.55, 2.7), 0.45, 0.08, p["metal"], vertices=12, rotation=(math.radians(60), 0, 0))
    parent(dish, t)
    finalize(keep=("Turret",))


# =========================================================================== buildings

def hq():
    p = building_palette(F)
    z = slab((12, 12), p)
    bevel(box("Level1", (0, 0.3, z + 1.6), (10.5, 10.0, 3.2), p["wall"]), 0.1)
    bevel(box("Level2", (0, 0.8, z + 4.3), (7.5, 7.0, 2.2), p["wall"]), 0.1)
    bevel(box("Tower", (0, 1.5, z + 7.0), (3.2, 3.2, 3.2), p["wall"]), 0.08)
    for zz, w, d, y in ((z + 3.25, 10.7, 10.2, 0.3), (z + 5.45, 7.7, 7.2, 0.8), (z + 8.65, 3.4, 3.4, 1.5)):
        box(f"Cornice{zz:.0f}", (0, y, zz), (w, d, 0.2), p["roof"])
    windows((-4.6, 4.6), -4.7, z + 2.1, 7, (0.8, 1.2), p)
    windows((-3.2, 3.2), -2.7, z + 4.4, 4, (0.9, 0.9), p)
    for s in (-1, 1):
        box(f"Column{s}", (s * 1.6, -5.1, z + 1.6), (0.6, 0.6, 3.2), p["wall"])
        box(f"Banner{s}", (s * 3.4, -4.75, z + 2.0), (1.0, 0.08, 2.2), p["team"])
    box("Portico", (0, -5.0, z + 3.3), (4.2, 1.2, 0.3), p["roof"])
    door(0, -4.7, z, 2.2, 2.4, p)
    team_stripe((0, -2.73, z + 5.2), (7.4, 0.1, 0.3), p)
    # rotating radar array on the tower
    cylinder("RadarMast", (0, 1.5, z + 9.3), 0.2, 1.1, p["metal"], vertices=8)
    radar = box("Radar", (0, 1.5, z + 9.9), (0.4, 0.4, 0.3), p["metal"])
    for i in range(3):
        bar = box(f"RadarBar{i}", (0, 1.5, z + 10.1 + i * 0.3), (3.4, 0.12, 0.12), p["metal"])
        parent(bar, radar)
    cylinder("Spire", (-1.2, 2.6, z + 9.8), 0.06, 2.2, p["metal"], vertices=6)
    sphere("SpireLight", (-1.2, 2.6, z + 10.95), 0.13, p["light"], segments=8)
    flagpole((5.2, -5.2, z), p)
    empty("Exit", (0, -6.6, 0))
    finalize(keep=("Radar",))


def power_plant():
    p = building_palette(F)
    z = slab((8, 8), p)
    # cooling tower (back left)
    cone("CoolingTower", (-1.6, 1.6, z + 3.0), 2.4, 1.6, 6.0, p["wall"], vertices=24)
    cylinder("TowerLip", (-1.6, 1.6, z + 6.05), 1.65, 0.2, p["roof"], vertices=24)
    cylinder("TowerHole", (-1.6, 1.6, z + 6.1), 1.4, 0.12, p["dark"], vertices=24)
    fan("Fan0", (-1.6, 1.6, z + 6.2), 1.25, p["metal"], blades=3, hub_mat=p["team"])
    cylinder("TowerBand", (-1.6, 1.6, z + 4.6), 1.98, 0.4, p["team"], vertices=24)
    # generator hall (front right)
    bevel(box("Hall", (1.6, -1.4, z + 1.4), (4.4, 4.6, 2.8), p["wall"]), 0.1)
    box("HallRoof", (1.6, -1.4, z + 2.88), (4.6, 4.8, 0.16), p["roof"])
    for i in range(3):
        box(f"Vent{i}", (0.6 + i * 1.0, -3.72, z + 1.6), (0.6, 0.08, 1.4), p["light"])
    team_stripe((1.6, -3.72, z + 2.55), (4.3, 0.06, 0.3), p)
    for s in (0, 1):
        cylinder(f"Stack{s}", (3.0, 1.2 + s * 1.6, z + 2.6), 0.32, 5.2, p["metal"], vertices=10)
    cylinder("Pipe", (0.0, 0.2, z + 1.5), 0.25, 3.0, p["metal"], vertices=10, rotation=(0, HALF_PI, 0))
    finalize()


def barracks():
    p = building_palette(F)
    z = slab((10, 8), p)
    bevel(box("Hall", (0, 0.6, z + 1.6), (8.8, 5.6, 3.2), p["wall"]), 0.08)
    box("Roof", (0, 0.6, z + 3.3), (9.1, 5.9, 0.25), p["roof"])
    door(-1.8, -2.2, z, 2.0, 2.3, p)
    windows((0.2, 4.2), -2.2, z + 2.0, 3, (0.9, 0.5), p)
    team_stripe((0, -2.23, z + 2.9), (8.7, 0.1, 0.3), p)
    # guard tower (front right corner)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(f"TowerLeg{sx}{sy}", (3.6 + sx * 0.6, -2.9 + sy * 0.6, z + 2.0), (0.15, 0.15, 4.0), p["metal"])
    box("TowerHut", (3.6, -2.9, z + 4.4), (1.8, 1.8, 1.0), p["wall"])
    box("TowerRoof", (3.6, -2.9, z + 5.0), (2.1, 2.1, 0.15), p["roof"])
    box("TowerSlit", (3.6, -3.82, z + 4.5), (1.4, 0.05, 0.3), p["glass"])
    sandbags((-4.6, -3.4), (0.6, -3.4), p["slab"])
    flagpole((-4.4, 3.4, z), p, 4.5)
    empty("Exit", (-1.8, -4.6, 0))
    finalize()


def refinery():
    p = building_palette(F)
    z = slab((12, 10), p)
    # horizontal tanks on cradles (left)
    for i, y in enumerate((-2.4, 1.6)):
        tank = cylinder(f"Tank{i}", (-3.2, y, z + 1.9), 1.5, 5.0, p["wall"], vertices=18, rotation=(0, HALF_PI, 0))
        for x in (-4.8, -1.6):
            box(f"Cradle{i}{x}", (x, y, z + 0.5), (0.4, 2.4, 1.0), p["metal"])
        cylinder(f"TankBand{i}", (-3.2, y, z + 1.9), 1.53, 0.5, p["team"], vertices=18, rotation=(0, HALF_PI, 0))
    # distillation column + control block (back right)
    cylinder("Column", (4.2, 3.2, z + 4.5), 0.8, 9.0, p["metal"], vertices=14)
    for k in range(3):
        cylinder(f"ColumnRing{k}", (4.2, 3.2, z + 2.0 + k * 2.6), 0.9, 0.2, p["roof"], vertices=14)
    cylinder("Flare", (4.2, 3.2, z + 9.1), 0.3, 0.2, p["light"], vertices=10)
    bevel(box("Control", (1.4, 3.0, z + 1.5), (3.6, 3.4, 3.0), p["wall"]), 0.08)
    box("ControlRoof", (1.4, 3.0, z + 3.08), (3.8, 3.6, 0.16), p["roof"])
    windows((0.0, 2.8), 1.27, z + 2.0, 2, (0.9, 0.6), p)
    cylinder("PipeBridge", (0.6, 0.0, z + 3.2), 0.2, 6.5, p["metal"], vertices=8, rotation=(0, HALF_PI, 0))
    # truck unloading dock (front right)
    box("DockPad", (2.6, -2.6, z + 0.03), (5.0, 4.0, 0.06), p["dark"])
    for s in (-1, 1):
        box(f"DockLine{s}", (2.6 + s * 2.3, -2.6, z + 0.07), (0.25, 4.0, 0.04), p["stripe"])
    box("Hopper", (2.6, -0.4, z + 1.3), (2.8, 1.0, 1.6), p["metal"])
    for i, x in enumerate((1.8, 3.4)):    # pump pistons on the hopper
        cylinder(f"PistonSleeve{i}", (x, -0.4, z + 2.35), 0.26, 0.5, p["dark"], vertices=10)
        cylinder(f"Piston{i}", (x, -0.4, z + 2.8), 0.16, 0.9, p["metal"], vertices=10)
    team_stripe((2.6, -0.92, z + 1.9), (2.8, 0.05, 0.25), p)
    empty("Dock", (2.6, -2.6, 0))
    empty("Exit", (2.6, -5.8, 0))
    finalize()


def war_factory():
    p = building_palette(F)
    z = slab((14, 12), p)
    bevel(box("Hangar", (0, 0.6, z + 2.7), (13.0, 10.0, 5.4), p["wall"]), 0.1)
    # sawtooth roof
    for i in range(4):
        y = -4.4 + i * 2.5   # back edge of tooth i is at y + 2.5; the vertical (glazed) face is there
        wedge(f"Tooth{i}", (0, y + 1.25, z + 6.0), (13.0, 2.5, 1.2), p["roof"], front=2.3, bevel_w=0.02)
        box(f"ToothGlass{i}", (0, y + 2.42, z + 6.0), (12.6, 0.06, 1.0), p["glass"])
    box("DoorRecess", (0, -4.42, z + 2.0), (7.4, 0.2, 4.0), p["dark"])
    door_panel = box("Door", (0, -4.56, z + 2.0), (7.2, 0.06, 4.0), p["roof"])
    for i in range(5):
        slat = box(f"DoorSlat{i}", (0, -4.6, z + 0.6 + i * 0.8), (7.2, 0.06, 0.1), p["metal"])
        parent(slat, door_panel)
    for s in (-1, 1):
        box(f"Buttress{s}", (s * 4.2, -4.6, z + 2.6), (0.8, 0.8, 5.2), p["wall"])
        box(f"Banner{s}", (s * 5.6, -4.45, z + 3.0), (1.0, 0.08, 2.6), p["team"])
        box(f"Hazard{s}", (s * 3.7, -5.2, z + 0.03), (0.4, 1.4, 0.04), p["stripe"])
    team_stripe((0, -4.43, z + 4.7), (12.9, 0.1, 0.4), p)
    cylinder("Smokestack", (5.5, 4.0, z + 7.0), 0.4, 3.0, p["metal"], vertices=10)
    empty("Exit", (0, -7.5, 0))
    finalize()


def bunker():
    p = building_palette(F)
    z = slab((5, 5), p, 0.3)
    cylinder("Pillbox", (0, 0, z + 0.85), 2.1, 1.7, p["wall"], vertices=8)
    cylinder("Lid", (0, 0, z + 1.8), 2.25, 0.25, p["roof"], vertices=8)
    cylinder("LidTop", (0, 0, z + 2.0), 1.6, 0.2, p["wall"], vertices=8)
    box("Slit", (0, -1.95, z + 1.3), (2.2, 0.2, 0.3), p["dark"])
    cylinder("TeamBand", (0, 0, z + 0.45), 2.13, 0.25, p["team"], vertices=8)
    cylinder("Gun", (0, -2.3, z + 1.3), 0.08, 1.0, p["metal"], vertices=8, rotation=(HALF_PI, 0, 0))
    empty("Muzzle", (0, -2.8, z + 1.3))
    cylinder("LampPost", (0.0, 0.3, z + 2.35), 0.06, 0.5, p["metal"], vertices=6)
    searchlight("Scan0", (0.0, 0.3, z + 2.7), p)
    for a in range(5):
        ang = math.radians(200 + a * 35)
        sandbags((math.cos(ang) * 2.35, math.sin(ang) * 2.35),
                 (math.cos(ang + 0.5) * 2.35, math.sin(ang + 0.5) * 2.35), p["slab"], 0.5)
    finalize()


def missile_silo():
    """Superweapon (Module 28): a concrete silo with blast doors, a gantry and a control bunker."""
    p = building_palette(F)
    z = slab((10, 10), p)
    bevel(box("SiloBlock", (0.8, -0.4, z + 0.8), (7.0, 7.0, 1.6), p["wall"]), 0.2)
    cylinder("SiloRim", (0.8, -0.4, z + 1.7), 2.8, 0.3, p["slab"], vertices=28)
    for s in (-1, 1):
        box(f"BlastDoor{s}", (0.8 + s * 1.3, -0.4, z + 1.9), (2.5, 5.0, 0.25), p["metal"])
        box(f"Hazard{s}", (0.8 + s * 1.3, -2.8, z + 2.05), (2.5, 0.3, 0.05), p["stripe"])
    team_stripe((0.8, -3.92, z + 1.2), (7.0, 0.1, 0.3), p)
    # gantry beside the silo
    for x in (-3.4, -2.2):
        box(f"GantryLeg{x}", (x, 2.6, z + 3.0), (0.3, 0.3, 6.0), p["metal"])
    box("GantryTop", (-1.4, 2.6, z + 6.1), (4.4, 0.6, 0.4), p["metal"])
    box("GantryCab", (0.4, 2.6, z + 5.6), (0.9, 0.9, 0.7), p["glass"])
    bevel(box("Bunker", (-3.0, -3.4, z + 0.9), (3.2, 2.6, 1.8), p["wall"]), 0.15)
    windows((-4.0, -2.0), -4.72, z + 1.1, 2, (0.7, 0.35), p)
    searchlight("Scan0", (3.8, 3.8, z + 0.5), p)
    flagpole((-4.4, 4.2, z), p, 4.0)
    empty("Exit", (-3.0, -5.2, 0))
    finalize()

UNITS = {
    "builder": builder, "oil_truck": oil_truck, "conscript": conscript, "flame_trooper": flame_trooper,
    "heavy_tank": heavy_tank, "siege_tank": siege_tank, "flak_truck": flak_truck,
}
BUILDINGS = {
    "hq": hq, "power_plant": power_plant, "barracks": barracks, "refinery": refinery,
    "war_factory": war_factory, "bunker": bunker, "missile_silo": missile_silo,
}


def build():
    import hq_federation
    import hq_infantry
    for name, fn in {**UNITS, **BUILDINGS}.items():
        reset_scene()
        kit.CONTEXT = {"faction": F, "kind": "building" if name in BUILDINGS else "unit"}
        detailed = getattr(hq_federation, name, None)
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
