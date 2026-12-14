"""Alliance models: sleek, angular, sand-grey vehicles; clean concrete-and-glass buildings."""
import math
from common import reset_scene, export_glb, box, cylinder, cone, sphere, parent
import kit
from kit import (unit_palette, building_palette, wedge, bevel, wheel_set, tracks, turret, team_stripe,
                 infantry, empty, finalize, join, slab, windows, door, sandbags, flagpole, fan, searchlight, pivot, HALF_PI)

F = "alliance"


# =========================================================================== units

def builder():
    p = unit_palette(F)
    wheel_set((-1.05, 1.05), (-1.5, 0.2, 1.5), 0.45, 0.4, p)
    wedge("Chassis", (0, 0.1, 0.75), (2.3, 4.4, 0.5), p["dark"], bevel_w=0.04)
    wedge("Cab", (0, -1.2, 1.55), (2.1, 1.5, 1.1), p["body"], front=0.35, top_narrow=0.1)
    box("Windshield", (0, -1.93, 1.7), (1.7, 0.08, 0.5), p["glass"])
    wedge("Bed", (0, 0.9, 1.25), (2.2, 2.4, 0.5), p["body"], bevel_w=0.04)
    team_stripe((0, -1.2, 2.13), (1.6, 1.0, 0.06), p)
    # crane arm with hook
    cylinder("CraneBase", (0, 0.9, 1.65), 0.35, 0.3, p["metal"], vertices=12)
    arm = box("CraneArm", (0, 0.4, 2.35), (0.25, 0.25, 1.6), p["team"])
    arm.rotation_euler.x = math.radians(-35)
    box("CraneTip", (0, -0.05, 2.95), (0.3, 0.6, 0.2), p["metal"])
    # dozer blade
    box("Blade", (0, -2.35, 0.55), (2.5, 0.2, 0.75), p["metal"])
    for s in (-1, 1):
        box(f"BladeArm{s}", (s * 0.8, -2.0, 0.6), (0.12, 0.6, 0.12), p["dark"])
        box(f"Light{s}", (s * 0.8, -1.97, 1.95), (0.25, 0.06, 0.12), p["glass"])
    finalize()


def oil_truck():
    p = unit_palette(F)
    wheel_set((-1.05, 1.05), (-1.8, 0.7, 1.9), 0.48, 0.42, p)
    box("Chassis", (0, 0, 0.75), (2.2, 5.2, 0.4), p["dark"])
    wedge("Cab", (0, -1.85, 1.5), (2.1, 1.4, 1.1), p["body"], front=0.3, top_narrow=0.1)
    box("Windshield", (0, -2.53, 1.65), (1.7, 0.08, 0.5), p["glass"])
    team_stripe((0, -1.85, 2.08), (1.5, 0.9, 0.06), p)
    tank = cylinder("Tank", (0, 0.75, 1.75), 1.0, 3.2, p["body"], vertices=20, rotation=(HALF_PI, 0, 0))
    for y in (-0.8, 2.3):
        cylinder(f"TankRing{y}", (0, y, 1.75), 1.04, 0.12, p["team"], vertices=20, rotation=(HALF_PI, 0, 0))
    cylinder("Hatch", (0, 0.4, 2.8), 0.3, 0.15, p["metal"], vertices=12)
    box("Ladder", (0.95, 2.4, 1.6), (0.08, 0.1, 1.4), p["metal"])
    finalize()


def marine():
    infantry(unit_palette(F), F, "rifle")


def missile_trooper():
    infantry(unit_palette(F), F, "launcher")


def hunter_tank():
    p = unit_palette(F)
    for x in (-1.3, 1.3):
        tracks(x, 5.8, 0.75, 0.9, p, wheels=6)
    wedge("Hull", (0, 0, 1.15), (2.2, 5.6, 0.7), p["body"], front=1.0, back=0.4, top_narrow=0.1)
    box("HullTop", (0, 0.35, 1.53), (1.9, 3.0, 0.1), p["dark"])
    team_stripe((0, -1.6, 1.42), (1.8, 0.3, 0.05), p)
    t = turret((0, 0.3, 1.95), (1.8, 2.4, 0.6), p, barrel_len=2.8, barrel_r=0.09, front=0.6, back=0.3, top_narrow=0.25)
    for s in (-1, 1):
        part = box(f"TurretSide{s}", (s * 0.85, 0.5, 1.95), (0.12, 1.2, 0.35), p["team"])
        parent(part, t)
    sensor = box("Sensor", (0.55, 0.9, 2.35), (0.35, 0.35, 0.25), p["dark"])
    parent(sensor, t)
    lens = box("SensorLens", (0.55, 0.72, 2.35), (0.25, 0.05, 0.15), p["glass"])
    parent(lens, t)
    finalize(keep=("Turret",))


def rocket_artillery():
    p = unit_palette(F)
    wheel_set((-1.1, 1.1), (-1.9, -0.6, 1.3, 2.3), 0.5, 0.42, p)
    box("Chassis", (0, 0, 0.8), (2.3, 5.6, 0.45), p["dark"])
    wedge("Cab", (0, -2.0, 1.55), (2.2, 1.4, 1.1), p["body"], front=0.4, top_narrow=0.12)
    box("Windshield", (0, -2.68, 1.62), (1.8, 0.08, 0.45), p["glass"])
    box("Deck", (0, 0.9, 1.2), (2.3, 3.6, 0.35), p["body"])
    team_stripe((0, -2.0, 2.13), (1.6, 0.9, 0.06), p)
    # rocket pod turret: pod is angled up, rockets point forward-up
    t = wedge("Turret", (0, 1.1, 1.65), (1.4, 1.4, 0.5), p["metal"])
    elev = math.radians(30)
    pod = box("Pod", (0, 0.9, 2.45), (2.0, 2.6, 0.9), p["body"])
    pod.rotation_euler.x = -elev
    parent(pod, t)
    face = box("PodFace", (0, -0.25, 3.12), (2.02, 0.1, 0.92), p["team"])
    face.rotation_euler.x = -elev
    parent(face, t)
    for i in range(6):
        x = -0.6 + (i % 3) * 0.6
        z = 2.95 + (i // 3) * 0.38
        hole = cylinder(f"Tube{i}", (x, -0.32, z + 0.17), 0.13, 0.1, p["dark"], vertices=10,
                        rotation=(HALF_PI - elev, 0, 0))
        parent(hole, t)
    empty("Muzzle", (0, -0.45, 3.35), t)
    finalize(keep=("Turret",))


def attack_helicopter():
    p = unit_palette(F)
    # skids
    for s in (-1, 1):
        box(f"Skid{s}", (s * 0.9, -0.2, 0.08), (0.12, 4.0, 0.12), p["dark"])
        for y in (-1.0, 0.8):
            box(f"SkidStrut{s}{y}", (s * 0.75, y, 0.4), (0.08, 0.1, 0.65), p["dark"])
    body = sphere("Fuselage", (0, -0.2, 1.45), 1.0, p["body"], segments=20, scale=(0.85, 2.3, 0.85))
    canopy = sphere("Canopy", (0, -1.4, 1.9), 0.6, p["glass"], segments=16, scale=(0.75, 1.5, 0.75))
    boom = cone("TailBoom", (0, 2.9, 1.65), 0.42, 0.18, 3.6, p["body"], vertices=12, rotation=(-HALF_PI, 0, 0))
    box("TailFin", (0, 4.6, 2.25), (0.1, 0.8, 1.3), p["team"])
    box("Stabilizer", (0, 4.3, 1.7), (1.6, 0.45, 0.08), p["body"])
    team_stripe((0, -0.2, 2.25), (0.9, 1.6, 0.08), p)
    # stub wings with missile pods
    box("Wings", (0, 0.0, 1.35), (3.4, 0.9, 0.12), p["dark"])
    for s in (-1, 1):
        cylinder(f"Pod{s}", (s * 1.5, -0.2, 1.1), 0.18, 1.3, p["metal"], vertices=10, rotation=(HALF_PI, 0, 0))
        cone(f"PodNose{s}", (s * 1.5, -0.95, 1.1), 0.18, 0.02, 0.3, p["team"], vertices=10, rotation=(HALF_PI, 0, 0))
    box("ChinGun", (0, -2.2, 0.85), (0.25, 0.6, 0.25), p["dark"])
    cylinder("Mast", (0, 0.0, 2.45), 0.15, 0.5, p["metal"], vertices=10)
    empty("Muzzle", (0, -2.6, 1.0))
    # main rotor (spins around Z)
    hub = cylinder("Rotor", (0, 0.0, 2.75), 0.25, 0.2, p["dark"], vertices=12)
    blades = []
    for i in range(4):
        a = i * HALF_PI
        bl = box(f"Blade{i}", (math.cos(a) * 2.25, math.sin(a) * 2.25, 2.75), (4.3, 0.28, 0.05), p["dark"])
        bl.rotation_euler.z = a
        blades.append(bl)
    for bl in blades:
        parent(bl, hub)
    tail = cylinder("TailRotor", (0.2, 4.65, 2.3), 0.1, 0.1, p["dark"], vertices=8, rotation=(0, HALF_PI, 0))
    for i in range(2):
        tb = box(f"TailBlade{i}", (0.25, 4.65, 2.3), (0.04, 0.12, 1.3), p["dark"])
        tb.rotation_euler.x = i * HALF_PI
        parent(tb, tail)
    finalize(keep=("Rotor", "TailRotor"))


# =========================================================================== buildings

def hq():
    p = building_palette(F)
    z = slab((12, 12), p)
    bevel(box("Main", (0, 0.5, z + 2.0), (9.5, 9, 4.0), p["wall"]), 0.15)
    box("MainRoof", (0, 0.5, z + 4.1), (9.8, 9.3, 0.25), p["roof"])
    bevel(box("Tower", (1.5, 1.5, z + 5.6), (5, 5, 3.0), p["wall"]), 0.12)
    box("TowerRoof", (1.5, 1.5, z + 7.15), (5.3, 5.3, 0.2), p["roof"])
    windows((-4.2, 4.2), -4.0, z + 2.6, 6, (1.0, 1.0), p)
    windows((-0.8, 3.8), -1.0, z + 5.8, 3, (1.1, 1.4), p)
    box("GlassBand", (1.5, 1.5, z + 6.6), (5.1, 5.1, 0.35), p["glass"])
    door(-2.8, -4.0, z, 2.6, 2.4, p)
    team_stripe((0, -4.03, z + 3.75), (9.5, 0.1, 0.35), p)
    box("RoofStripe", (-3.0, 0.5, z + 4.3), (2.5, 8.5, 0.12), p["team"])
    # spinning radar on the tower roof
    cylinder("RadarMast", (2.8, 2.8, z + 7.8), 0.15, 1.2, p["metal"], vertices=8)
    radar = box("Radar", (2.8, 2.8, z + 8.4), (0.3, 0.3, 0.3), p["metal"])
    dish = box("RadarDish", (2.8, 2.6, z + 8.6), (2.4, 0.15, 0.9), p["metal"])
    dish.rotation_euler.x = math.radians(-15)
    parent(dish, radar)
    cylinder("Antenna", (-0.2, 3.2, z + 8.5), 0.05, 2.5, p["metal"], vertices=6)
    sphere("AntennaLight", (-0.2, 3.2, z + 9.8), 0.12, p["light"], segments=8)
    flagpole((-5.3, -5.3, z), p)
    for s in (-1, 1):
        sandbags((s * 1.4, -5.6), (s * 4.5, -5.6), p["slab"])
    empty("Exit", (-2.8, -6.5, 0))
    finalize(keep=("Radar",))


def power_plant():
    p = building_palette(F)
    z = slab((8, 8), p)
    bevel(box("Generator", (0, 1.2, z + 1.5), (6.8, 4.0, 3.0), p["wall"]), 0.12)
    box("GenRoof", (0, 1.2, z + 3.08), (7.0, 4.2, 0.18), p["roof"])
    for i, x in enumerate((-2.0, 0.0, 2.0)):
        cylinder(f"Turbine{i}", (x, -1.8, z + 1.3), 0.85, 2.6, p["metal"], vertices=16)
        cylinder(f"TurbineGlow{i}", (x, -1.8, z + 2.65), 0.7, 0.12, p["light"], vertices=16)
        cylinder(f"TurbineTop{i}", (x, -1.8, z + 2.75), 0.9, 0.1, p["roof"], vertices=16)
        fan(f"Fan{i}", (x, -1.8, z + 2.95), 0.75, p["metal"], hub_mat=p["team"])
        cylinder(f"Pipe{i}", (x, -0.4, z + 1.8), 0.15, 1.2, p["metal"], vertices=8, rotation=(HALF_PI, 0, 0))
    windows((-3.0, 3.0), -0.8, z + 2.2, 4, (0.9, 0.6), p)
    team_stripe((0, -0.83, z + 2.85), (6.8, 0.1, 0.3), p)
    for s in (-1, 1):
        cylinder(f"Stack{s}", (s * 2.6, 2.3, z + 4.2), 0.35, 2.4, p["metal"], vertices=10)
        cylinder(f"StackBand{s}", (s * 2.6, 2.3, z + 5.1), 0.38, 0.3, p["team"], vertices=10)
    box("Warning", (0, -3.7, z + 0.02), (6.5, 0.4, 0.04), p["stripe"])
    finalize()


def barracks():
    p = building_palette(F)
    z = slab((10, 8), p)
    bevel(box("Hall", (0, 0.4, z + 1.5), (8.5, 6.0, 3.0), p["wall"]), 0.1)
    roof = cylinder("Roof", (0, 0.4, z + 3.0), 3.2, 8.7, p["roof"], vertices=16, rotation=(0, HALF_PI, 0))
    roof.scale = (0.45, 1.0, 1.0)   # local X is world height after the 90-degree Y rotation
    door(0, -2.6, z, 2.2, 2.3, p)
    windows((-4.0, -1.6), -2.6, z + 1.9, 2, (0.9, 0.7), p)
    windows((1.6, 4.0), -2.6, z + 1.9, 2, (0.9, 0.7), p)
    team_stripe((0, -2.63, z + 2.75), (8.4, 0.1, 0.3), p)
    box("Sign", (0, -2.7, z + 3.3), (2.4, 0.1, 0.6), p["team"])
    sandbags((-4.6, -3.4), (-1.6, -3.4), p["slab"])
    sandbags((1.6, -3.4), (4.6, -3.4), p["slab"])
    flagpole((4.3, 3.3, z), p, 4.5)
    empty("Exit", (0, -4.6, 0))
    finalize()


def refinery():
    p = building_palette(F)
    z = slab((12, 10), p)
    # storage tanks (left)
    for i, y in enumerate((-2.2, 2.2)):
        cylinder(f"OilTank{i}", (-3.6, y, z + 2.0), 1.9, 4.0, p["wall"], vertices=20)
        cylinder(f"OilTankTop{i}", (-3.6, y, z + 4.05), 1.95, 0.15, p["roof"], vertices=20)
        cylinder(f"OilTankBand{i}", (-3.6, y, z + 3.2), 1.93, 0.4, p["team"], vertices=20)
    # processing block and chimney (back right)
    bevel(box("Process", (2.6, 2.4, z + 2.0), (5.5, 4.5, 4.0), p["wall"]), 0.12)
    box("ProcessRoof", (2.6, 2.4, z + 4.08), (5.7, 4.7, 0.16), p["roof"])
    windows((0.3, 4.9), 0.15, z + 2.6, 3, (1.0, 0.8), p)
    cylinder("Chimney", (4.3, 3.6, z + 5.6), 0.45, 3.4, p["metal"], vertices=12)
    cylinder("ChimneyGlow", (4.3, 3.6, z + 7.35), 0.38, 0.1, p["light"], vertices=12)
    for i in range(3):
        cylinder(f"PipeRun{i}", (-0.6, -1.5 + i * 1.5, z + 1.0 + i * 0.4), 0.18, 3.0, p["metal"],
                 vertices=8, rotation=(0, HALF_PI, 0))
    # truck unloading dock (front right)
    box("DockPad", (2.6, -2.6, z + 0.03), (5.0, 4.0, 0.06), p["dark"])
    for s in (-1, 1):
        box(f"DockLine{s}", (2.6 + s * 2.3, -2.6, z + 0.07), (0.25, 4.0, 0.04), p["stripe"])
    box("Hopper", (2.6, -0.6, z + 1.3), (2.6, 1.0, 1.6), p["metal"])
    for i, x in enumerate((1.9, 3.3)):    # pump pistons on the hopper
        cylinder(f"PistonSleeve{i}", (x, -0.6, z + 2.35), 0.24, 0.5, p["dark"], vertices=10)
        cylinder(f"Piston{i}", (x, -0.6, z + 2.8), 0.15, 0.9, p["metal"], vertices=10)
    team_stripe((2.6, -1.12, z + 1.9), (2.6, 0.05, 0.25), p)
    empty("Dock", (2.6, -2.6, 0))
    empty("Exit", (2.6, -5.8, 0))
    finalize()


def war_factory():
    p = building_palette(F)
    z = slab((14, 12), p)
    bevel(box("Hangar", (0, 0.6, z + 2.8), (12.5, 10.0, 5.6), p["wall"]), 0.15)
    roof = cylinder("HangarRoof", (0, 0.6, z + 5.5), 6.3, 10.2, p["roof"], vertices=20, rotation=(HALF_PI, 0, 0))
    roof.scale = (1.0, 0.3, 1.0)
    box("DoorRecess", (0, -4.42, z + 2.1), (7.0, 0.2, 4.2), p["dark"])
    door_panel = box("Door", (0, -4.56, z + 2.1), (6.8, 0.06, 4.2), p["roof"])
    for i in range(6):
        slat = box(f"DoorSlat{i}", (0, -4.6, z + 0.5 + i * 0.7), (6.8, 0.06, 0.08), p["metal"])
        parent(slat, door_panel)
    for s in (-1, 1):
        box(f"DoorPillar{s}", (s * 3.75, -4.5, z + 2.3), (0.5, 0.4, 4.6), p["team"])
        box(f"Hazard{s}", (s * 3.75, -5.2, z + 0.03), (0.4, 1.4, 0.04), p["stripe"])
    team_stripe((0, -4.43, z + 4.9), (12.4, 0.1, 0.4), p)
    windows((-6.0, -4.2), -4.42, z + 3.6, 1, (1.0, 0.9), p)
    windows((4.2, 6.0), -4.42, z + 3.6, 1, (1.0, 0.9), p)
    # side crane and vents
    box("CraneRail", (5.8, 0.6, z + 6.5), (0.3, 10.0, 0.3), p["metal"])
    trolley = box("Crane", (5.8, 0.6, z + 6.2), (0.7, 1.2, 0.45), p["team"])
    hook = box("CraneHook", (5.8, 0.6, z + 5.75), (0.12, 0.12, 0.5), p["dark"])
    parent(hook, trolley)
    for i in range(3):
        cylinder(f"Vent{i}", (-3.5 + i * 3.5, 3.5, z + 6.3), 0.5, 0.8, p["metal"], vertices=10)
    empty("Exit", (0, -7.5, 0))
    finalize()


def helipad():
    p = building_palette(F)
    z = slab((10, 10), p)
    pad = cylinder("Pad", (-0.6, -0.6, z + 0.12), 4.0, 0.24, p["roof"], vertices=32)
    cylinder("PadRing", (-0.6, -0.6, z + 0.25), 3.6, 0.04, p["team"], vertices=32)
    cylinder("PadInner", (-0.6, -0.6, z + 0.26), 3.3, 0.05, p["roof"], vertices=32)
    for s in (-1, 1):
        box(f"H{s}", (-0.6 + s * 0.9, -0.6, z + 0.3), (0.4, 2.6, 0.04), p["stripe"])
    box("HBar", (-0.6, -0.6, z + 0.3), (1.8, 0.4, 0.04), p["stripe"])
    for i in range(8):
        a = i * math.pi / 4
        sphere(f"PadLight{i}", (-0.6 + math.cos(a) * 3.9, -0.6 + math.sin(a) * 3.9, z + 0.3), 0.12, p["light"], segments=8)
    # control tower in the back-right corner
    bevel(box("Tower", (3.6, 3.6, z + 2.0), (2.2, 2.2, 4.0), p["wall"]), 0.08)
    box("TowerCab", (3.6, 3.6, z + 4.5), (2.6, 2.6, 1.0), p["glass"])
    box("TowerRoof", (3.6, 3.6, z + 5.1), (2.9, 2.9, 0.2), p["roof"])
    team_stripe((3.6, 3.6, z + 3.8), (2.25, 2.25, 0.3), p)
    cylinder("Windsock", (-4.3, 4.3, z + 2.0), 0.05, 4.0, p["metal"], vertices=6)
    sock = cone("Sway0", (-4.3, 3.7, z + 3.8), 0.2, 0.1, 1.0, p["team"], vertices=8, rotation=(HALF_PI, 0, 0))
    pivot(sock, (-4.3, 4.3, z + 3.8))
    searchlight("Scan0", (3.6, 3.6, z + 5.4), p)
    empty("Exit", (-0.6, -0.6, z + 0.3))
    finalize()


def missile_turret():
    p = building_palette(F)
    z = slab((4, 4), p, 0.4)
    bevel(box("Base", (0, 0, z + 0.6), (3.0, 3.0, 1.2), p["wall"]), 0.15)
    team_stripe((0, 0, z + 1.0), (3.05, 3.05, 0.2), p)
    cylinder("Pedestal", (0, 0, z + 1.6), 0.6, 0.8, p["metal"], vertices=14)
    t = wedge("Turret", (0, 0, z + 2.3), (1.4, 1.6, 0.7), p["roof"], front=0.3)
    for s in (-1, 1):
        pod = box(f"MissileBox{s}", (s * 1.0, -0.2, z + 2.5), (0.6, 1.8, 0.7), p["wall"])
        parent(pod, t)
        face = box(f"MissileFace{s}", (s * 1.0, -1.12, z + 2.5), (0.62, 0.06, 0.72), p["team"])
        parent(face, t)
        for j in range(2):
            tube = cylinder(f"Tube{s}{j}", (s * 1.0 + (j - 0.5) * 0.28, -1.16, z + 2.5), 0.1, 0.05, p["dark"],
                            vertices=8, rotation=(HALF_PI, 0, 0))
            parent(tube, t)
    lens = box("Sensor", (0, -0.85, z + 2.6), (0.4, 0.1, 0.25), p["glass"])
    parent(lens, t)
    empty("Muzzle", (0, -1.3, z + 2.5), t)
    finalize(keep=("Turret",))


def orbital_uplink():
    """Superweapon (Module 28): a control block with a big dish aimed at the sky."""
    p = building_palette(F)
    z = slab((10, 10), p)
    bevel(box("Control", (-2.6, 2.2, z + 1.5), (4.0, 4.6, 3.0), p["wall"]), 0.1)
    box("ControlRoof", (-2.6, 2.2, z + 3.1), (4.2, 4.8, 0.2), p["roof"])
    windows((-4.1, -1.1), -0.1, z + 1.9, 3, (0.8, 0.8), p)
    team_stripe((-2.6, -0.13, z + 2.7), (4.0, 0.1, 0.3), p)
    door(-2.6, -0.1, z, 1.6, 2.2, p)
    # the dish: on a rotating base so it turns like the HQ radar
    cylinder("DishBase", (1.4, -0.6, z + 0.6), 2.4, 1.2, p["metal"], vertices=20)
    cylinder("DishPillar", (1.4, -0.6, z + 2.2), 0.6, 2.2, p["wall"], vertices=12)
    radar = box("Radar", (1.4, -0.6, z + 3.4), (0.6, 0.6, 0.4), p["metal"])
    dish = cone("RadarDish", (1.4, -0.9, z + 4.6), 3.2, 0.5, 1.0, p["roof"], vertices=24)
    dish.rotation_euler.x = math.radians(-35)
    parent(dish, radar)
    feed = cylinder("RadarFeed", (1.4, -1.5, z + 6.0), 0.08, 2.2, p["metal"], vertices=6)
    feed.rotation_euler.x = math.radians(-35)
    parent(feed, radar)
    tip = sphere("RadarTip", (1.4, -2.1, z + 6.9), 0.25, p["light"], segments=8)
    parent(tip, radar)
    cylinder("Mast", (-3.8, 3.8, z + 4.5), 0.1, 3.5, p["metal"], vertices=6)
    sphere("MastLight", (-3.8, 3.8, z + 6.3), 0.14, p["light"], segments=8)
    empty("Exit", (-2.6, -1.5, 0))
    finalize(keep=("Radar",))

UNITS = {
    "builder": builder, "oil_truck": oil_truck, "marine": marine, "missile_trooper": missile_trooper,
    "hunter_tank": hunter_tank, "rocket_artillery": rocket_artillery, "attack_helicopter": attack_helicopter,
}
BUILDINGS = {
    "hq": hq, "power_plant": power_plant, "barracks": barracks, "refinery": refinery,
    "war_factory": war_factory, "helipad": helipad, "missile_turret": missile_turret, "orbital_uplink": orbital_uplink,
}


def build():
    import hq_alliance
    import hq_infantry
    for name, fn in {**UNITS, **BUILDINGS}.items():
        reset_scene()
        kit.CONTEXT = {"faction": F, "kind": "building" if name in BUILDINGS else "unit"}
        detailed = getattr(hq_alliance, name, None)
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
