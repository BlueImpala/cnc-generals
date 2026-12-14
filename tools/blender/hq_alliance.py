"""Detailed Alliance models (graphics prototype): Hunter Tank and War Factory.

Built to read as real modern military hardware rather than toys: true-to-life proportions, armour plates
extruded from real profiles, bevelled edges, hundreds of small parts, realistic paint and metal, and team
colour kept to small markings. They keep the game's node naming contract (kit.py), so turret turning, gun
recoil, wheel spin, tread scroll, the roll-up door and the crane all still work.
"""
import math
from common import box, cylinder, cone, sphere, parent, material, team_material
import kit
from kit import empty, finalize, pivot
from hq_kit import (truck_wheel, loft, dish, railing, ladder, stairs, jersey, hesco, window_band, ac_unit,
                    turn, side_prism, top_prism, plate, tube, bolts, grille, loop_band, road_wheel, sprocket, finish,
                    HALF_PI)


def _unit_mats():
    return {
        "paint": material("AlTan", (0.36, 0.29, 0.17), metallic=0.0, roughness=0.72),
        "paint_dark": material("AlTanDark", (0.24, 0.19, 0.11), metallic=0.0, roughness=0.75),
        "steel": material("AlSteel", (0.2, 0.19, 0.17), metallic=0.75, roughness=0.5),
        "steel_dark": material("AlGunmetal", (0.05, 0.05, 0.05), metallic=0.7, roughness=0.45),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "shadow": material("AlShadow", (0.01, 0.01, 0.01), roughness=1.0),
        "glass": material("AlOptic", (0.02, 0.05, 0.06), metallic=0.3, roughness=0.05,
                          emission=(0.02, 0.06, 0.08), emission_strength=0.3),
        "canvas": material("AlCanvas", (0.18, 0.16, 0.09), roughness=0.95),
        "olive": material("AlOlive", (0.07, 0.08, 0.04), roughness=0.85),
        "lamp": material("Headlight", (0.8, 0.78, 0.7), emission=(1.0, 0.9, 0.7), emission_strength=0.5),
        "tail": material("TailLight", (0.5, 0.03, 0.02), emission=(0.9, 0.05, 0.02), emission_strength=0.6),
        "white": material("Emblem", (0.75, 0.75, 0.72), roughness=0.6),
        "rim": material("AlRim", (0.25, 0.22, 0.15), metallic=0.4, roughness=0.55),
        "frame": material("AlGunmetal", (0.05, 0.05, 0.05), metallic=0.7, roughness=0.45),
        "amber": material("Beacon", (0.9, 0.45, 0.02), emission=(1.0, 0.5, 0.05), emission_strength=1.5),
        "red": material("WarnRed", (0.5, 0.04, 0.03), roughness=0.6),
        "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
        "stripe_dark": material("StripeDark", (0.02, 0.02, 0.02), roughness=0.6),
        "team": team_material(),
    }


# =========================================================================== Hunter Tank

TRACK_X = 1.27          # track centre line
TRACK_W = 0.62
WHEEL_R = 0.33
WHEEL_Z = 0.37
ROAD_YS = [-2.05 + i * 0.82 for i in range(6)]
SPROCKET = (2.72, 0.66, 0.31)      # (y, z, r) rear drive sprocket
IDLER = (-2.78, 0.62, 0.29)        # front idler
HULL_TOP = 1.36
TURRET_Y = 0.25


def _running_gear(m, side):
    x = side * TRACK_X
    s = "L" if side < 0 else "R"
    for i, y in enumerate(ROAD_YS):
        # road wheels are static (the moving track shows the motion): fewer parts to draw
        road_wheel(f"RoadWheel{i}{s}", (x, y, WHEEL_Z), WHEEL_R, TRACK_W * 0.72, m)
    sprocket(f"Wheel0{s}", (x, SPROCKET[0], SPROCKET[1]), SPROCKET[2], TRACK_W * 0.7, m)
    road_wheel(f"Wheel1{s}", (x, IDLER[0], IDLER[1]), IDLER[2], TRACK_W * 0.6, m)
    # return rollers (static) on the inner side
    for k, y in enumerate((-1.2, 0.0, 1.2)):
        cylinder(f"Roller{s}{k}", (x - side * 0.12, y, 0.95), 0.085, 0.22, m["steel"], vertices=12,
                 rotation=(0, HALF_PI, 0))
    # the track: a belt around front road wheel, rear road wheel, sprocket and idler
    tread = material("Tread", (0.035, 0.033, 0.03), roughness=0.9)
    circles = [(ROAD_YS[0], WHEEL_Z, WHEEL_R), (ROAD_YS[-1], WHEEL_Z, WHEEL_R), SPROCKET, IDLER]
    loop_band(f"Track{s}", circles, x - TRACK_W / 2, x + TRACK_W / 2, 0.075, tread)
    # track guide horns along the centre of the belt (bottom and top runs)
    for k in range(26):
        y = -2.1 + k * 0.17
        box(f"Horn{s}{k}", (x, y, WHEEL_Z - WHEEL_R + 0.04), (0.06, 0.05, 0.08), m["steel_dark"])
    # suspension arms (torsion bar arms) inboard of each road wheel
    for i, y in enumerate(ROAD_YS):
        tube(f"Arm{s}{i}", (x - side * 0.36, y + 0.28, 0.62), (x - side * 0.36, y, WHEEL_Z), 0.06, m["steel"],
             vertices=8)


def _hull(m):
    # lower hull between the tracks
    side_prism("LowerHull", [(-2.6, 0.42), (2.75, 0.42), (2.95, 0.75), (2.95, 1.05), (-2.95, 1.05), (-2.95, 0.85)],
               -0.98, 0.98, m["paint"], 0.03)
    # upper hull over the tracks: long low glacis, flat deck, sloped rear
    side_prism("UpperHull", [(-3.12, 1.0), (-2.95, 0.94), (3.05, 0.94), (3.1, 1.08), (2.98, HULL_TOP),
                             (-1.6, HULL_TOP), (-3.05, 1.12)], -1.62, 1.62, m["paint"], 0.035)
    # glacis add-on armour plate with bolt rows
    plate("GlacisPlate", (0, -2.33, 1.27), (2.6, 1.3, 0.06), m["paint"], 0.02, rotation=(0.165, 0, 0))
    bolts("GlacisBolt", [(x * 0.42, -2.95 + 0.0, 1.13) for x in range(-3, 4)], 0.025, 0.03, m["steel"], axis="z")
    # driver's hatch and periscopes
    cylinder("DriverHatch", (-0.45, -1.95, HULL_TOP + 0.03), 0.3, 0.06, m["paint"], vertices=18)
    box("HatchHinge", (-0.45, -1.68, HULL_TOP + 0.06), (0.35, 0.06, 0.05), m["steel"])
    for k in range(3):
        a = -0.5 + k * 0.5
        p = box(f"Periscope{k}", (-0.45 + math.sin(a) * 0.38, -2.0 - math.cos(a) * 0.38, HULL_TOP + 0.06),
                (0.16, 0.08, 0.08), m["steel_dark"])
        turn(p, (0, 0, a))
        g = box(f"PeriscopeGlass{k}", (-0.45 + math.sin(a) * 0.42, -2.0 - math.cos(a) * 0.42, HULL_TOP + 0.065),
                (0.13, 0.02, 0.05), m["glass"])
        turn(g, (0, 0, a))
    # headlight clusters with brush guards
    for sx in (-1, 1):
        x = sx * 1.25
        box(f"LightBox{sx}", (x, -3.0, 1.12), (0.3, 0.14, 0.14), m["steel_dark"])
        box(f"Headlight{sx}", (x - 0.06, -3.075, 1.13), (0.1, 0.02, 0.08), m["lamp"])
        box(f"Blackout{sx}", (x + 0.07, -3.075, 1.13), (0.08, 0.02, 0.06), m["tail"])
        for k in (-1, 1):
            tube(f"Guard{sx}{k}", (x + k * 0.17, -3.0, 1.04), (x + k * 0.17, -3.14, 1.24), 0.012, m["steel"], vertices=6)
        tube(f"GuardTop{sx}", (x - 0.17, -3.14, 1.24), (x + 0.17, -3.14, 1.24), 0.012, m["steel"], vertices=6)
        # tow eyes
        for k in (-1, 1):
            cylinder(f"TowEye{sx}{k}", (sx * 0.65 + k * 0.08, -3.02, 0.82), 0.07, 0.04, m["steel"], vertices=10,
                     rotation=(0, HALF_PI, 0))
        # tail lights and rear tow hooks
        box(f"TailLight{sx}", (sx * 1.4, 3.1, 1.15), (0.14, 0.04, 0.08), m["tail"])
        box(f"TowHook{sx}", (sx * 0.7, 3.0, 0.75), (0.12, 0.16, 0.12), m["steel_dark"])
    # side skirts: armoured panels with a rubber flap, split in sections
    for sx in (-1, 1):
        x = sx * 1.63
        ys = [-3.0, -2.15, -1.25, -0.35, 0.55, 1.45, 2.35]
        for k in range(len(ys) - 1):
            y0, y1 = ys[k] + 0.02, ys[k + 1] - 0.02
            h = 0.62 if k > 0 else 0.5
            plate(f"Skirt{sx}{k}", (x, (y0 + y1) / 2, HULL_TOP - 0.06 - h / 2), (0.07, y1 - y0, h),
                  m["paint"], 0.015)
            for bz in (HULL_TOP - 0.14, HULL_TOP - 0.06 - h + 0.08):
                bolts(f"SkirtBolt{sx}{k}{int(bz * 100)}", [(x + sx * 0.04, y0 + 0.08, bz), (x + sx * 0.04, y1 - 0.08, bz)],
                      0.022, 0.03, m["steel"], axis="x")
        plate(f"SkirtFlap{sx}", (x, -0.2, HULL_TOP - 0.06 - 0.62 - 0.07), (0.04, 4.6, 0.14), m["rubber"], 0.01)
        # fender stowage boxes on the rear deck edges
        for k, y in enumerate((1.25, 2.2)):
            plate(f"Bin{sx}{k}", (sx * 1.42, y, HULL_TOP + 0.17), (0.36, 0.8, 0.34), m["paint"], 0.025)
            box(f"BinLatch{sx}{k}", (sx * 1.61, y, HULL_TOP + 0.2), (0.03, 0.12, 0.06), m["steel_dark"])
    # rear engine deck: two big grilles, access doors, exhaust louvres on the rear plate
    grille("DeckGrilleL", (-0.55, 2.15, HULL_TOP + 0.01), (0.95, 1.4), 9, m["steel_dark"], m["paint"])
    grille("DeckGrilleR", (0.55, 2.15, HULL_TOP + 0.01), (0.95, 1.4), 9, m["steel_dark"], m["paint"])
    plate("EngineDoor", (0, 1.05, HULL_TOP + 0.02), (2.0, 0.7, 0.04), m["paint"], 0.01)
    for k in range(2):
        box(f"DoorHandle{k}", (-0.5 + k, 1.0, HULL_TOP + 0.06), (0.18, 0.04, 0.03), m["steel"])
    for k in range(6):
        plate(f"Louvre{k}", (0, 3.06, 0.98 + k * 0.05), (1.5, 0.04, 0.03), m["steel_dark"], 0.004, rotation=(0.6, 0, 0))
    # tow cable along the rear deck
    tube("CableA", (-1.3, 2.9, HULL_TOP + 0.04), (1.3, 2.9, HULL_TOP + 0.04), 0.03, m["steel_dark"], vertices=6)
    # jerry cans on the rear plate
    for k in range(2):
        plate(f"Jerrycan{k}", (1.0 + k * 0.28 - 0.14, 3.13, 0.88), (0.24, 0.12, 0.34), m["olive"], 0.02)


def _turret(m):
    tz0 = HULL_TOP + 0.04
    tz1 = HULL_TOP + 0.66
    # turret ring
    cylinder("TurretRing", (0, TURRET_Y, HULL_TOP + 0.02), 1.0, 0.06, m["steel_dark"], vertices=32)
    # main turret body: arrowhead cheek armour either side of a recessed gun mantlet, long bustle
    y = TURRET_Y
    outline = [(-0.32, y - 1.2), (-0.62, y - 1.78), (-1.12, y - 0.9), (-1.2, y + 0.75), (-1.05, y + 1.55),
               (1.05, y + 1.55), (1.2, y + 0.75), (1.12, y - 0.9), (0.62, y - 1.78), (0.32, y - 1.2)]
    t = top_prism("Turret", outline, tz0, tz1, m["paint"], bevel=0.035, inset=0.07)
    # roof plates and armour joints
    plate("RoofPlate", (0, y + 0.15, tz1 + 0.012), (1.6, 1.9, 0.03), m["paint"], 0.01)
    for k in range(4):
        bolts(f"RoofBolt{k}", [(-0.7 + k * 0.47, y - 0.75, tz1 + 0.03), (-0.7 + k * 0.47, y + 1.05, tz1 + 0.03)],
              0.022, 0.025, m["steel"], axis="z")
    parts = []
    # gun mantlet and main gun (120 mm smoothbore with thermal sleeve and fume extractor)
    parts.append(plate("Mantlet", (0, y - 1.3, tz0 + 0.3), (0.62, 0.3, 0.46), m["paint"], 0.03))
    gz = tz0 + 0.3
    root = y - 1.42
    tip = root - 3.1
    parts.append(tube("GunShield", (0, root, gz), (0, root - 0.35, gz), 0.17, m["paint_dark"], vertices=16, cap_bevel=0.02))
    parts.append(tube("GunSleeve1", (0, root - 0.35, gz), (0, root - 1.5, gz), 0.115, m["paint"], vertices=16))
    parts.append(tube("Fume", (0, root - 1.5, gz), (0, root - 2.05, gz), 0.15, m["paint"], vertices=16, cap_bevel=0.03))
    parts.append(tube("GunSleeve2", (0, root - 2.05, gz), (0, tip + 0.12, gz), 0.1, m["paint"], vertices=16))
    for k, f in enumerate((0.25, 0.55, 0.8)):
        yy = root - 2.05 + (tip - root + 2.05) * f
        parts.append(tube(f"Clamp{k}", (0, yy, gz), (0, yy - 0.05, gz), 0.112, m["steel_dark"], vertices=16))
    parts.append(tube("MuzzleEnd", (0, tip + 0.12, gz), (0, tip, gz), 0.088, m["steel_dark"], vertices=16, cap_bevel=0.01))
    parts.append(box("MuzzleSensor", (0, tip + 0.3, gz + 0.13), (0.06, 0.12, 0.06), m["steel_dark"]))
    # coaxial machine gun port
    parts.append(tube("Coax", (0.24, root - 0.05, gz - 0.05), (0.24, root - 0.3, gz - 0.05), 0.022, m["steel_dark"], vertices=8))
    # gunner's primary sight (left front roof) and commander's panoramic sight (right)
    parts.append(plate("GunnerSight", (-0.55, y - 0.75, tz1 + 0.15), (0.34, 0.5, 0.28), m["paint"], 0.025))
    parts.append(plate("GunnerSightDoor", (-0.55, y - 1.0, tz1 + 0.17), (0.28, 0.03, 0.16), m["glass"], 0.005))
    parts.append(cylinder("PeriStalk", (0.42, y - 0.5, tz1 + 0.18), 0.07, 0.32, m["paint"], vertices=12))
    parts.append(cylinder("PeriHead", (0.42, y - 0.5, tz1 + 0.4), 0.16, 0.2, m["paint"], vertices=16))
    parts.append(box("PeriGlass", (0.42, y - 0.64, tz1 + 0.4), (0.18, 0.04, 0.11), m["glass"]))
    # commander's cupola with vision blocks and a remote weapon station
    cx, cy = 0.55, y + 0.4
    parts.append(cylinder("Cupola", (cx, cy, tz1 + 0.09), 0.34, 0.16, m["paint"], vertices=20))
    for k in range(8):
        a = 2 * math.pi * k / 8
        g = box(f"Vision{k}", (cx + math.cos(a) * 0.33, cy + math.sin(a) * 0.33, tz1 + 0.11), (0.03, 0.12, 0.06), m["glass"])
        turn(g, (0, 0, a))
        parts.append(g)
    parts.append(cylinder("CupolaHatch", (cx, cy, tz1 + 0.19), 0.27, 0.05, m["paint"], vertices=20))
    parts.append(plate("RWS", (cx - 0.05, cy - 0.15, tz1 + 0.38), (0.34, 0.42, 0.24), m["paint_dark"], 0.02))
    parts.append(box("RWSOptic", (cx + 0.1, cy - 0.37, tz1 + 0.42), (0.1, 0.03, 0.08), m["glass"]))
    parts.append(tube("RWSGun", (cx - 0.12, cy - 0.3, tz1 + 0.36), (cx - 0.12, cy - 1.05, tz1 + 0.36), 0.025,
                      m["steel_dark"], vertices=8))
    parts.append(plate("AmmoBox", (cx - 0.3, cy - 0.1, tz1 + 0.33), (0.14, 0.22, 0.16), m["olive"], 0.01))
    # loader's hatch
    parts.append(cylinder("LoaderHatch", (-0.5, y + 0.45, tz1 + 0.04), 0.3, 0.05, m["paint"], vertices=18))
    parts.append(box("LoaderHinge", (-0.5, y + 0.78, tz1 + 0.06), (0.3, 0.05, 0.05), m["steel"]))
    # smoke grenade launchers on the cheeks, angled outwards
    for sx in (-1, 1):
        for k in range(4):
            a = sx * (0.35 + k * 0.18)
            base = (sx * (0.95 + k * 0.03), y - 0.85 + k * 0.12, tz1 - 0.12)
            tip_p = (base[0] + math.sin(a) * 0.22, base[1] - math.cos(a) * 0.22, base[2] + 0.12)
            parts.append(tube(f"Smoke{sx}{k}", base, tip_p, 0.045, m["steel_dark"], vertices=10))
    # side stowage boxes with team-colour panels
    for sx in (-1, 1):
        parts.append(plate(f"TurretBox{sx}", (sx * 1.24, y + 0.35, tz0 + 0.33), (0.24, 1.0, 0.36), m["paint"], 0.02))
        parts.append(box(f"TeamMark{sx}", (sx * 1.365, y + 0.35, tz0 + 0.36), (0.015, 0.55, 0.12), m["team"]))
        for k in range(2):
            parts.append(box(f"TBLatch{sx}{k}", (sx * 1.365, y + 0.05 + k * 0.6, tz0 + 0.4), (0.02, 0.06, 0.08),
                             m["steel_dark"]))
    # bustle rack with stowage (bars, crates, rolled tarp)
    by0, by1 = y + 1.55, y + 2.05
    for sx in (-1, 1):
        parts.append(tube(f"RackSide{sx}", (sx * 1.0, by0, tz0 + 0.35), (sx * 1.0, by1, tz0 + 0.35), 0.022, m["steel"], vertices=6))
        parts.append(tube(f"RackPost{sx}", (sx * 1.0, by1, tz0 + 0.05), (sx * 1.0, by1, tz0 + 0.42), 0.022, m["steel"], vertices=6))
    parts.append(tube("RackBack", (-1.0, by1, tz0 + 0.42), (1.0, by1, tz0 + 0.42), 0.022, m["steel"], vertices=6))
    parts.append(tube("RackBack2", (-1.0, by1, tz0 + 0.2), (1.0, by1, tz0 + 0.2), 0.022, m["steel"], vertices=6))
    parts.append(plate("RackFloor", (0, (by0 + by1) / 2, tz0 + 0.05), (2.0, 0.5, 0.03), m["steel_dark"], 0.005))
    parts.append(plate("Crate1", (-0.55, by0 + 0.25, tz0 + 0.22), (0.7, 0.4, 0.3), m["olive"], 0.02))
    parts.append(plate("Crate2", (0.25, by0 + 0.22, tz0 + 0.19), (0.5, 0.36, 0.24), m["olive"], 0.02))
    parts.append(tube("Tarp", (0.55, by0 + 0.28, tz0 + 0.2), (0.95, by0 + 0.28, tz0 + 0.2), 0.14, m["canvas"], vertices=12,
                      cap_bevel=0.04))
    parts.append(tube("Tarp2", (-0.95, by0 + 0.25, tz0 + 0.44), (0.3, by0 + 0.25, tz0 + 0.44), 0.1, m["canvas"],
                      vertices=12, cap_bevel=0.03))
    # antennas and wind sensor
    for sx, h in ((-1, 2.3), (1, 1.9)):
        parts.append(cylinder(f"AntBase{sx}", (sx * 0.85, y + 1.3, tz1 + 0.06), 0.05, 0.12, m["steel_dark"], vertices=8))
        parts.append(tube(f"Antenna{sx}", (sx * 0.85, y + 1.3, tz1 + 0.1), (sx * 0.85, y + 1.42, tz1 + 0.1 + h), 0.008,
                          m["steel_dark"], vertices=5))
    parts.append(tube("WindSensor", (0.0, y + 1.25, tz1), (0.0, y + 1.25, tz1 + 0.4), 0.015, m["steel"], vertices=6))
    for p in parts:
        parent(p, t)
    empty("Muzzle", (0, tip - 0.05, gz), t)
    return t


def hunter_tank():
    m = _unit_mats()
    for side in (-1, 1):
        _running_gear(m, side)
    _hull(m)
    _turret(m)
    finalize(keep=("Turret",))


# =========================================================================== War Factory

def _bld_mats():
    return {
        "concrete": material("AlConcrete", (0.33, 0.32, 0.3), roughness=0.92),
        "concrete_dark": material("AlConcreteDark", (0.2, 0.195, 0.185), roughness=0.95),
        "cladding": material("AlCladding", (0.3, 0.31, 0.3), metallic=0.55, roughness=0.5),
        "cladding_dark": material("AlCladdingDark", (0.12, 0.13, 0.13), metallic=0.55, roughness=0.55),
        "steel": material("AlSteel", (0.2, 0.19, 0.17), metallic=0.75, roughness=0.5),
        "steel_dark": material("AlGunmetal", (0.05, 0.05, 0.05), metallic=0.7, roughness=0.45),
        "frame": material("AlFrame", (0.08, 0.09, 0.1), metallic=0.6, roughness=0.5),
        "asphalt": material("AlAsphalt", (0.045, 0.045, 0.045), roughness=0.95),
        "glass": material("AlBGlass", (0.03, 0.06, 0.09), metallic=0.3, roughness=0.05,
                          emission=(0.15, 0.3, 0.5), emission_strength=0.35),
        "skylight": material("AlSkylight", (0.05, 0.08, 0.1), metallic=0.4, roughness=0.08),
        "light": material("AlLight", (0.9, 0.9, 0.85), emission=(1.0, 0.95, 0.85), emission_strength=3.0),
        "stripe": material("Stripe", (0.6, 0.5, 0.05), roughness=0.6),
        "stripe_dark": material("StripeDark", (0.02, 0.02, 0.02), roughness=0.6),
        "rubber": material("Tire", (0.015, 0.015, 0.015), roughness=0.9),
        "door": material("AlDoorSteel", (0.22, 0.23, 0.23), metallic=0.6, roughness=0.45),
        "team": team_material(),
        "red": material("WarnRed", (0.5, 0.04, 0.03), roughness=0.6),
        "sand": material("HescoSand", (0.33, 0.27, 0.18), roughness=1.0),
        "sand_dark": material("HescoTop", (0.25, 0.2, 0.13), roughness=1.0),
        "white": material("PaintWhite", (0.7, 0.7, 0.68), roughness=0.7),
        "lamp": material("Headlight", (0.8, 0.78, 0.7), emission=(1.0, 0.9, 0.7), emission_strength=0.5),
        "amber": material("Beacon", (0.9, 0.45, 0.02), emission=(1.0, 0.5, 0.05), emission_strength=1.5),
        "insulator": material("Insulator", (0.35, 0.2, 0.12), roughness=0.3),
    }


def _cladding(prefix, x0, x1, y, z0, z1, m, facing=-1, rib=0.32):
    """A corrugated steel wall facing -Y (facing=-1) or +Y: backing panel plus vertical ribs."""
    plate(prefix + "Back", ((x0 + x1) / 2, y, (z0 + z1) / 2), (x1 - x0, 0.1, z1 - z0), m["cladding"], 0.0)
    n = int((x1 - x0) / rib)
    for i in range(n):
        x = x0 + (i + 0.5) * (x1 - x0) / n
        box(f"{prefix}Rib{i}", (x, y + facing * 0.06, (z0 + z1) / 2), (0.07, 0.04, z1 - z0 - 0.02), m["cladding"])


def _cladding_side(prefix, y0, y1, x, z0, z1, m, facing=1, rib=0.32):
    plate(prefix + "Back", (x, (y0 + y1) / 2, (z0 + z1) / 2), (0.1, y1 - y0, z1 - z0), m["cladding"], 0.0)
    n = int((y1 - y0) / rib)
    for i in range(n):
        y = y0 + (i + 0.5) * (y1 - y0) / n
        box(f"{prefix}Rib{i}", (x + facing * 0.06, y, (z0 + z1) / 2), (0.04, 0.07, z1 - z0 - 0.02), m["cladding"])


def war_factory():
    m = _bld_mats()
    # apron: concrete slab with expansion joints, kerbs and an asphalt drive-out lane with markings
    plate("Slab", (0, 0, 0.15), (14, 12, 0.3), m["concrete"], 0.06)
    for k in range(1, 5):
        box(f"JointX{k}", (-7 + k * 2.8, 0, 0.301), (0.04, 11.9, 0.004), m["concrete_dark"])
    for k in range(1, 4):
        box(f"JointY{k}", (0, -6 + k * 3.0, 0.301), (13.9, 0.04, 0.004), m["concrete_dark"])
    box("Lane", (0, -5.0, 0.305), (5.4, 2.0, 0.01), m["asphalt"])
    for k in range(5):
        p = box(f"Chevron{k}", (-2.2 + k * 1.1, -5.5, 0.312), (0.5, 0.12, 0.005), m["stripe"])
        turn(p, (0, 0, 0.6))
    for sx in (-1, 1):
        box(f"LaneLine{sx}", (sx * 2.65, -5.0, 0.312), (0.1, 2.0, 0.005), m["stripe"])
    z = 0.3
    H = 6.2        # eaves height
    X0, X1 = -6.3, 6.3
    Y0, Y1 = -3.9, 5.2
    # steel portal frame columns (I-beams) at the corners and between bays
    cols_x = [X0, -3.15, 0.0, 3.15, X1]
    for k, x in enumerate(cols_x):
        for y in (Y0, Y1):
            if y == Y0 and abs(x) < 3.5:
                continue        # the door opening
            plate(f"Col{k}{int(y)}", (x, y, z + H / 2), (0.36, 0.36, H), m["frame"], 0.01)
    for k, y in enumerate((-0.9, 2.15)):
        for x in (X0, X1):
            plate(f"ColS{k}{int(x)}", (x, y, z + H / 2), (0.36, 0.36, H), m["frame"], 0.01)
    # concrete plinth wall (1.2 m) around the base, cladding above
    plate("PlinthF", (0, Y0 + 0.05, z + 0.6), (X1 - X0, 0.3, 1.2), m["concrete"], 0.03)
    plate("PlinthB", (0, Y1 - 0.05, z + 0.6), (X1 - X0, 0.3, 1.2), m["concrete"], 0.03)
    plate("PlinthL", (X0 + 0.05, (Y0 + Y1) / 2, z + 0.6), (0.3, Y1 - Y0, 1.2), m["concrete"], 0.03)
    plate("PlinthR", (X1 - 0.05, (Y0 + Y1) / 2, z + 0.6), (0.3, Y1 - Y0, 1.2), m["concrete"], 0.03)
    door_w, door_h = 6.0, 4.6
    # front wall: cladding either side of and above the big door
    _cladding("FrontL", X0 + 0.2, -door_w / 2 - 0.35, Y0, z + 1.2, z + H, m)
    _cladding("FrontR", door_w / 2 + 0.35, X1 - 0.2, Y0, z + 1.2, z + H, m)
    _cladding("FrontTop", -door_w / 2 - 0.35, door_w / 2 + 0.35, Y0, z + door_h + 0.45, z + H, m)
    _cladding("Back", X0 + 0.2, X1 - 0.2, Y1, z + 1.2, z + H, m, facing=1)
    _cladding_side("SideL", Y0 + 0.2, Y1 - 0.2, X0, z + 1.2, z + H, m, facing=-1)
    _cladding_side("SideR", Y0 + 0.2, Y1 - 0.2, X1, z + 1.2, z + H, m, facing=1)
    # dark interior visible behind the door
    box("Interior", (0, Y0 + 0.6, z + door_h / 2), (door_w, 1.0, door_h), m["steel_dark"])
    # door frame (heavy steel jambs and header), with hazard-striped bump guards
    for sx in (-1, 1):
        plate(f"Jamb{sx}", (sx * (door_w / 2 + 0.17), Y0 - 0.08, z + door_h / 2 + 0.2), (0.34, 0.3, door_h + 0.4),
              m["frame"], 0.02)
        for k in range(6):
            box(f"Bump{sx}{k}", (sx * (door_w / 2 + 0.17), Y0 - 0.24, z + 0.15 + k * 0.2), (0.3, 0.02, 0.2),
                m["stripe"] if k % 2 == 0 else m["stripe_dark"])
    plate("Header", (0, Y0 - 0.08, z + door_h + 0.3), (door_w + 0.7, 0.3, 0.3), m["frame"], 0.02)
    # roll-up door (moving part): ribbed steel slats
    d = plate("Door", (0, Y0 - 0.02, z + door_h / 2), (door_w, 0.06, door_h), m["door"], 0.0)
    for k in range(int(door_h / 0.25)):
        r = box(f"DoorSlat{k}", (0, Y0 - 0.06, z + 0.12 + k * 0.25), (door_w - 0.04, 0.03, 0.05), m["steel"])
        parent(r, d)
    win = box("DoorWindows", (0, Y0 - 0.065, z + door_h * 0.62), (door_w * 0.8, 0.02, 0.22), m["glass"])
    parent(win, d)
    # personnel door and windows on the front-left
    plate("PDoorFrame", (-5.0, Y0 - 0.1, z + 1.15), (1.1, 0.12, 2.3), m["frame"], 0.01)
    plate("PDoor", (-5.0, Y0 - 0.16, z + 1.1), (0.9, 0.04, 2.1), m["door"], 0.005)
    box("PDoorHandle", (-4.7, Y0 - 0.2, z + 1.05), (0.12, 0.03, 0.03), m["steel"])
    plate("Canopy", (-5.0, Y0 - 0.5, z + 2.55), (1.5, 0.8, 0.08), m["frame"], 0.01)
    for k, x in enumerate((4.1, 5.3)):
        plate(f"WinFrame{k}", (x, Y0 - 0.1, z + 3.2), (1.0, 0.1, 1.2), m["frame"], 0.01)
        box(f"Window{k}", (x, Y0 - 0.15, z + 3.2), (0.86, 0.02, 1.06), m["glass"])
        box(f"WinMullion{k}", (x, Y0 - 0.17, z + 3.2), (0.04, 0.02, 1.06), m["frame"])
    # eaves: gutters and downpipes
    for y, s in ((Y0 - 0.15, -1), (Y1 + 0.15, 1)):
        plate(f"Gutter{s}", (0, y, z + H - 0.05), (X1 - X0 + 0.4, 0.22, 0.16), m["steel"], 0.01)
        for x in (X0 + 0.1, X1 - 0.1):
            tube(f"Downpipe{s}{int(x)}", (x, y, z + 0.1), (x, y, z + H - 0.1), 0.06, m["steel"], vertices=8)
    # sawtooth roof (north lights): four bays with glazed vertical faces facing back
    bays = 4
    bw = (Y1 - Y0) / bays
    for k in range(bays):
        y0 = Y0 + k * bw
        prof = [(y0, z + H), (y0 + bw, z + H), (y0 + bw, z + H + 1.4)]
        side_prism(f"Tooth{k}", prof, X0 - 0.15, X1 + 0.15, m["cladding_dark"], 0.03)
        box(f"Skylight{k}", (0, y0 + bw - 0.06, z + H + 0.68), (X1 - X0 - 0.6, 0.04, 1.15), m["skylight"])
        for i in range(12):
            x = X0 + 0.5 + i * (X1 - X0 - 1.0) / 11
            box(f"Mullion{k}{i}", (x, y0 + bw - 0.08, z + H + 0.68), (0.05, 0.03, 1.15), m["frame"])
        # roof sheet ribs on the sloped face
        for i in range(18):
            x = X0 + 0.2 + i * (X1 - X0 - 0.4) / 17
            r = box(f"RoofRib{k}{i}", (x, y0 + bw / 2, z + H + 0.72), (0.06, bw * 1.07, 0.04), m["cladding_dark"])
            turn(r, (math.atan2(1.4, bw), 0, 0))
    # roof plant: HVAC units with fans, ducts and a gantry crane rail over the yard side
    for k, x in enumerate((-4.0, 3.5)):
        plate(f"HVAC{k}", (x, Y0 + bw * 0.45, z + H + 0.75), (1.6, 1.0, 0.9), m["cladding"], 0.03)
        f = cylinder(f"Fan{k}", (x, Y0 + bw * 0.45, z + H + 1.23), 0.38, 0.05, m["steel_dark"], vertices=16)
        for b in range(4):
            bl = box(f"Fan{k}Blade{b}", (x, Y0 + bw * 0.45, z + H + 1.25), (0.7, 0.1, 0.02), m["steel"])
            turn(bl, (0.3, 0, 0))
            turn(bl, (0, 0, b * math.pi / 4))
            parent(bl, f)
        cylinder(f"FanRing{k}", (x, Y0 + bw * 0.45, z + H + 1.21), 0.44, 0.06, m["frame"], vertices=20)
    tube("Duct", (-4.0, Y0 + bw * 0.45 + 0.5, z + H + 0.6), (-4.0, Y1 - 0.4, z + H + 0.6), 0.22, m["steel"], vertices=12)
    # exhaust stacks at the back
    for k, x in enumerate((-5.4, -4.6)):
        tube(f"Stack{k}", (x, Y1 + 0.5, z), (x, Y1 + 0.5, z + H + 3.0), 0.22, m["steel"], vertices=14)
        tube(f"StackCap{k}", (x, Y1 + 0.5, z + H + 2.9), (x, Y1 + 0.5, z + H + 3.1), 0.27, m["steel_dark"], vertices=14)
        for h in (2.0, 4.0, 6.0):
            tube(f"StackBrace{k}{h}", (x, Y1 + 0.5, z + h), (x, Y1 + 0.05, z + h), 0.03, m["frame"], vertices=6)
    # external pipe rack on the left wall
    for k in range(3):
        tube(f"Pipe{k}", (X0 - 0.3 - k * 0.18, Y0 + 0.4, z + 3.6 + k * 0.05), (X0 - 0.3 - k * 0.18, Y1 - 0.4, z + 3.6 + k * 0.05),
             0.07 - k * 0.01, m["steel"] if k != 1 else m["red"], vertices=10)
    for k in range(5):
        y = Y0 + 0.6 + k * (Y1 - Y0 - 1.2) / 4
        plate(f"PipeBracket{k}", (X0 - 0.4, y, z + 3.52), (0.6, 0.08, 0.06), m["frame"], 0.005)
    # access ladder with safety cage on the right wall
    lx = X1 + 0.3
    for sy in (-1, 1):
        tube(f"LadderRail{sy}", (lx, 3.4 + sy * 0.22, z), (lx, 3.4 + sy * 0.22, z + H + 1.0), 0.025, m["steel"], vertices=6)
    for k in range(int((H + 1.0) / 0.3)):
        tube(f"Rung{k}", (lx, 3.18, z + 0.3 + k * 0.3), (lx, 3.62, z + 0.3 + k * 0.3), 0.015, m["steel"], vertices=5)
    for k in range(5):
        h = z + 2.5 + k * 0.9
        tube(f"Cage{k}", (lx + 0.35, 3.1, h), (lx + 0.35, 3.7, h), 0.02, m["steel"], vertices=5)
    # roof edge safety rail at the front
    for k in range(13):
        x = X0 + k * (X1 - X0) / 12
        tube(f"RailPost{k}", (x, Y0 - 0.05, z + H + 0.1), (x, Y0 - 0.05, z + H + 1.0), 0.02, m["steel"], vertices=5)
    tube("RailTop", (X0, Y0 - 0.05, z + H + 1.0), (X1, Y0 - 0.05, z + H + 1.0), 0.025, m["steel"], vertices=6)
    tube("RailMid", (X0, Y0 - 0.05, z + H + 0.55), (X1, Y0 - 0.05, z + H + 0.55), 0.02, m["steel"], vertices=6)
    # floodlights over the door and on the corners
    for x in (-2.5, 0.0, 2.5):
        box(f"FloodArm{int(x)}", (x, Y0 - 0.45, z + door_h + 0.75), (0.06, 0.6, 0.06), m["frame"])
        box(f"Flood{int(x)}", (x, Y0 - 0.75, z + door_h + 0.7), (0.4, 0.18, 0.22), m["steel_dark"])
        box(f"FloodLens{int(x)}", (x, Y0 - 0.76, z + door_h + 0.6), (0.34, 0.14, 0.02), m["light"])
    # team colour: a sign band above the door and a flag (moving part)
    plate("SignBoard", (0, Y0 - 0.2, z + H - 0.55), (4.0, 0.08, 0.7), m["frame"], 0.01)
    box("TeamBand", (0, Y0 - 0.25, z + H - 0.55), (3.8, 0.02, 0.5), m["team"])
    for k in range(3):
        box(f"SignStripe{k}", (-1.3 + k * 1.3, Y0 - 0.27, z + H - 0.55), (0.8, 0.01, 0.08), m["concrete"])
    cylinder("FlagPole", (-6.6, -5.0, z + 3.5), 0.05, 7.0, m["steel"], vertices=8)
    flag = box("Flag", (-6.6, -5.45, z + 6.6), (0.03, 0.9, 0.55), m["team"])
    pivot(flag, (-6.6, -5.0, z + 6.6))
    # gantry crane outside the back: rail on two legs with a trolley (moving part)
    for sx in (-1, 1):
        plate(f"GantryLeg{sx}", (sx * 4.5, Y1 + 0.55, z + 3.6), (0.3, 0.3, 7.2), m["stripe"], 0.01)
    plate("CraneRail", (0, Y1 + 0.55, z + 7.3), (9.4, 0.4, 0.4), m["stripe"], 0.01)
    trolley = plate("Crane", (1.0, Y1 + 0.55, z + 6.95), (0.9, 0.7, 0.4), m["frame"], 0.01)
    hook = tube("CraneCable", (1.0, Y1 + 0.55, z + 6.75), (1.0, Y1 + 0.55, z + 5.4), 0.02, m["steel_dark"], vertices=5)
    parent(hook, trolley)
    blk = box("CraneBlock", (1.0, Y1 + 0.55, z + 5.3), (0.25, 0.2, 0.3), m["stripe"])
    parent(blk, trolley)
    # yard clutter: bollards, barrier, pallets and a fuel tank
    for k, x in enumerate((-3.2, 3.2)):
        for j in range(2):
            cylinder(f"Bollard{k}{j}", (x + j * 0.0, -4.6 - j * 1.2, z + 0.5), 0.12, 1.0, m["stripe"], vertices=10)
            cylinder(f"BollardCap{k}{j}", (x, -4.6 - j * 1.2, z + 1.02), 0.13, 0.06, m["stripe_dark"], vertices=10)
    for k in range(2):
        plate(f"Pallet{k}", (5.6, -4.6 + k * 1.2, z + 0.08), (1.0, 1.0, 0.16), m["steel"], 0.01)
        plate(f"Load{k}", (5.6, -4.6 + k * 1.2, z + 0.5), (0.9, 0.9, 0.7), m["cladding_dark"], 0.02)
    empty("Exit", (0, -7.5, 0))
    finalize()


# =========================================================================== wheeled vehicles

def _wheels(m, xs, ys, r, w):
    for i, y in enumerate(ys):
        for x in xs:
            truck_wheel(f"Wheel{i}{'L' if x < 0 else 'R'}", (x, y, r), r, w, m)
            # fender with mud flap
            plate(f"Fender{i}{x}", (x, y, r * 2 + 0.12), (w + 0.16, r * 2.3, 0.05), m["paint"], 0.012)
            box(f"Flap{i}{x}", (x, y + r * 1.15, r * 1.25), (w + 0.1, 0.03, r * 1.1), m["rubber"])


def _armoured_cab(m, y_front, y_back, z0, z1, half_w, slope=0.55, team_doors=True):
    """MRAP-style armoured cab: sloped bonnet and windscreen, framed glass, mirrors, roof lights."""
    yf, yb = y_front, y_back
    side_prism("Cab", [(yf, z0), (yb, z0), (yb, z1), (yf + slope + 0.5, z1), (yf + 0.5, z0 + (z1 - z0) * 0.55),
                       (yf, z0 + (z1 - z0) * 0.45)], -half_w, half_w, m["paint"], 0.035)
    # windscreen panes on the slope with heavy frames
    wz0, wz1 = z0 + (z1 - z0) * 0.58, z1 - 0.08
    wy0, wy1 = yf + 0.52, yf + slope + 0.45
    ang = math.atan2(wy1 - wy0, wz1 - wz0)
    for k, sx in enumerate((-1, 1)):
        g = box(f"Windscreen{k}", (sx * half_w * 0.46, (wy0 + wy1) / 2 - 0.02, (wz0 + wz1) / 2),
                (half_w * 0.8, 0.04, math.hypot(wz1 - wz0, wy1 - wy0) * 0.92), m["glass"])
        turn(g, (-ang, 0, 0))
    bar = box("WindscreenPost", (0, (wy0 + wy1) / 2 - 0.04, (wz0 + wz1) / 2), (0.1, 0.06, math.hypot(wz1 - wz0, wy1 - wy0)),
              m["frame"])
    turn(bar, (-ang, 0, 0))
    # side windows, doors, mirrors
    for sx in (-1, 1):
        x = sx * (half_w + 0.01)
        box(f"SideWindow{sx}", (x, yf + slope + 0.75, z1 - 0.38), (0.03, 0.75, 0.42), m["glass"])
        box(f"DoorLine{sx}", (x, yf + slope + 0.75, (z0 + z1) / 2), (0.02, 1.05, z1 - z0 - 0.15), m["frame"])
        box(f"DoorHandle{sx}", (x + sx * 0.02, yf + slope + 0.45, z0 + (z1 - z0) * 0.45), (0.03, 0.14, 0.04), m["steel"])
        if team_doors:
            box(f"DoorMark{sx}", (x + sx * 0.012, yf + slope + 0.85, z0 + (z1 - z0) * 0.3), (0.01, 0.6, 0.12), m["team"])
        tube(f"MirrorArm{sx}", (x, yf + 0.7, z1 - 0.35), (x + sx * 0.3, yf + 0.6, z1 - 0.3), 0.018, m["frame"], vertices=5)
        plate(f"Mirror{sx}", (x + sx * 0.33, yf + 0.6, z1 - 0.3), (0.06, 0.16, 0.26), m["frame"], 0.01)
        box(f"Headlight{sx}", (sx * half_w * 0.7, yf - 0.01, z0 + 0.25), (0.26, 0.04, 0.12), m["lamp"])
    # roof: light bar with amber beacons and an antenna
    plate("LightBar", (0, yf + slope + 0.6, z1 + 0.06), (half_w * 1.4, 0.2, 0.08), m["frame"], 0.01)
    for sx in (-1, 1):
        cylinder(f"Beacon{sx}", (sx * half_w * 0.55, yf + slope + 0.6, z1 + 0.15), 0.08, 0.12, m["amber"], vertices=10)
    tube("CabAntenna", (-half_w * 0.7, yb - 0.2, z1), (-half_w * 0.7, yb - 0.1, z1 + 1.4), 0.008, m["frame"], vertices=4)
    # bumper and grille
    plate("Bumper", (0, yf - 0.08, z0 + 0.05), (half_w * 2 + 0.1, 0.16, 0.2), m["frame"], 0.02)
    for k in range(6):
        box(f"Grille{k}", (0, yf - 0.02, z0 + 0.32 + k * 0.06), (half_w * 0.9, 0.03, 0.025), m["frame"])


def builder():
    m = _unit_mats()
    _wheels(m, (-1.08, 1.08), (-1.5, 0.2, 1.5), 0.48, 0.42)
    side_prism("Chassis", [(-2.2, 0.5), (2.3, 0.5), (2.35, 0.95), (-2.25, 0.95)], -0.82, 0.82, m["steel_dark"], 0.02)
    side_prism("Deck", [(-0.4, 0.95), (2.35, 0.95), (2.35, 1.35), (-0.4, 1.35)], -1.25, 1.25, m["paint"], 0.03)
    _armoured_cab(m, -2.3, -0.3, 0.95, 2.45, 1.18)
    # dozer blade: curved mouldboard on push arms with hydraulic rams
    side_prism("Blade", [(-2.95, 0.12), (-2.75, 0.12), (-2.62, 0.45), (-2.66, 0.85), (-2.8, 1.12), (-2.95, 1.12),
                         (-2.82, 0.85), (-2.78, 0.45)], -1.35, 1.35, m["paint"], 0.02)
    plate("BladeEdge", (0, -2.87, 0.12), (2.7, 0.12, 0.08), m["steel"], 0.01)
    for sx in (-1, 1):
        tube(f"PushArm{sx}", (sx * 0.75, -2.7, 0.45), (sx * 0.75, -1.6, 0.6), 0.06, m["steel_dark"], vertices=8)
        tube(f"Ram{sx}", (sx * 0.45, -2.68, 0.85), (sx * 0.45, -2.05, 1.2), 0.05, m["steel"], vertices=8)
        tube(f"RamRod{sx}", (sx * 0.45, -2.68, 0.85), (sx * 0.45, -2.45, 0.98), 0.03, m["steel"], vertices=6)
    # loader crane on the rear deck, folded forward over the cab
    cylinder("CraneTurntable", (0, 1.4, 1.45), 0.45, 0.2, m["steel_dark"], vertices=18)
    plate("CraneColumn", (0, 1.4, 1.95), (0.45, 0.45, 0.85), m["stripe"], 0.03)
    boom = plate("CraneBoom", (0, 0.55, 2.55), (0.3, 2.2, 0.3), m["stripe"], 0.02)
    turn(boom, (0.3, 0, 0))
    plate("CraneBoom2", (0, -0.25, 2.7), (0.22, 1.6, 0.22), m["stripe"], 0.02)
    tube("CraneRam", (0, 1.2, 1.9), (0, 0.6, 2.4), 0.06, m["steel"], vertices=8)
    tube("HookCable", (0, -1.0, 2.65), (0, -1.0, 2.1), 0.012, m["steel_dark"], vertices=4)
    plate("HookBlock", (0, -1.0, 2.0), (0.16, 0.12, 0.2), m["stripe"], 0.01)
    for k in range(4):
        box(f"CraneHazard{k}", (0.235, 1.4, 1.65 + k * 0.2), (0.01, 0.46, 0.08), m["stripe_dark"])
    # stowage: tool boxes, jerry cans, spare wheel, ladder, exhaust stack
    for sx in (-1, 1):
        plate(f"ToolBox{sx}", (sx * 1.0, 0.95, 1.55), (0.45, 1.5, 0.4), m["paint"], 0.02)
        box(f"ToolLatch{sx}", (sx * 1.23, 0.95, 1.6), (0.02, 0.15, 0.06), m["steel_dark"])
        plate(f"Jerry{sx}", (sx * 0.95, 2.15, 1.55), (0.14, 0.26, 0.38), m["olive"], 0.015)
    tube("Spare", (0, 2.4, 1.0), (0, 2.6, 1.0), 0.42, m["rubber"], vertices=18, cap_bevel=0.04)
    tube("Exhaust", (1.05, -0.25, 1.4), (1.05, -0.25, 2.75), 0.06, m["steel_dark"], vertices=8)
    for sx in (-1, 1):
        box(f"TailLight{sx}", (sx * 1.1, 2.36, 1.2), (0.16, 0.03, 0.08), m["tail"])
    finalize()


def oil_truck():
    m = _unit_mats()
    _wheels(m, (-1.08, 1.08), (-1.8, 0.75, 1.95), 0.5, 0.42)
    for sx in (-1, 1):
        plate(f"Rail{sx}", (sx * 0.5, 0.0, 0.85), (0.16, 5.4, 0.3), m["steel_dark"], 0.01)
    # cab-over-engine cab
    side_prism("Cab", [(-2.85, 0.75), (-1.35, 0.75), (-1.35, 2.6), (-2.55, 2.6), (-2.85, 2.25)], -1.15, 1.15, m["paint"], 0.04)
    for k, sx in enumerate((-1, 1)):
        g = box(f"Windscreen{k}", (sx * 0.53, -2.72, 2.2), (0.98, 0.04, 0.6), m["glass"])
        turn(g, (-0.32, 0, 0))
        box(f"SideWindow{sx}", (sx * 1.16, -2.1, 2.15), (0.03, 0.8, 0.55), m["glass"])
        box(f"DoorLine{sx}", (sx * 1.16, -2.1, 1.7), (0.02, 1.1, 1.6), m["frame"])
        box(f"DoorMark{sx}", (sx * 1.17, -2.1, 1.25), (0.01, 0.8, 0.14), m["team"])
        tube(f"MirrorArm{sx}", (sx * 1.15, -2.7, 2.3), (sx * 1.45, -2.75, 2.25), 0.018, m["frame"], vertices=5)
        plate(f"Mirror{sx}", (sx * 1.48, -2.75, 2.15), (0.06, 0.16, 0.32), m["frame"], 0.01)
        box(f"Headlight{sx}", (sx * 0.8, -2.87, 1.05), (0.3, 0.04, 0.14), m["lamp"])
        plate(f"Step{sx}", (sx * 1.1, -2.0, 0.65), (0.25, 0.5, 0.04), m["steel"], 0.005)
    box("WindscreenPost", (0, -2.74, 2.2), (0.08, 0.05, 0.62), m["frame"])
    plate("SunVisor", (0, -2.7, 2.62), (2.1, 0.3, 0.05), m["frame"], 0.01)
    for k in range(7):
        box(f"Grille{k}", (0, -2.86, 1.2 + k * 0.07), (1.2, 0.03, 0.03), m["frame"])
    plate("Bumper", (0, -2.92, 0.82), (2.4, 0.18, 0.24), m["frame"], 0.02)
    for sx in (-1, 0, 1):
        cylinder(f"RoofLamp{sx}", (sx * 0.4, -2.3, 2.66), 0.06, 0.08, m["amber"], vertices=8)
    # pump cabinet between cab and tank
    plate("PumpBox", (0, -0.95, 1.5), (2.0, 0.55, 1.2), m["paint_dark"], 0.03)
    for k in range(4):
        box(f"PumpVent{k}", (0.6, -1.23, 1.3 + k * 0.12), (0.6, 0.02, 0.05), m["frame"])
    # the tank: a long elliptical barrel with domed ends and reinforcing rings
    secs = [(-0.75, 1.9, 0.0, 0.0), (-0.72, 1.9, 0.6, 0.5), (-0.62, 1.9, 0.95, 0.82), (-0.5, 1.9, 1.08, 0.9),
            (2.5, 1.9, 1.08, 0.9), (2.62, 1.9, 0.95, 0.82), (2.72, 1.9, 0.6, 0.5), (2.75, 1.9, 0.0, 0.0)]
    loft("Tank", secs, m["paint"], ring=24, power=2.3)
    for k, y in enumerate((-0.35, 0.65, 1.65, 2.4)):
        loft(f"TankRing{k}", [(y - 0.05, 1.9, 1.1, 0.92), (y + 0.05, 1.9, 1.1, 0.92)], m["paint_dark"], ring=24, power=2.3)
    loft("TankBand", [(0.5, 1.9, 1.09, 0.91), (0.8, 1.9, 1.09, 0.91)], m["team"], ring=24, power=2.3, cap=False)
    for sx in (-1, 1):
        for k, y in enumerate((-0.1, 1.9)):
            box(f"Placard{sx}{k}", (sx * 1.1, y, 1.7), (0.02, 0.35, 0.35), m["red"])
    # top walkway with hatches and folding rails
    plate("Walkway", (0, 1.0, 2.82), (0.6, 3.0, 0.05), m["steel"], 0.005)
    for k, y in enumerate((-0.1, 1.0, 2.1)):
        cylinder(f"Manhole{k}", (0, y, 2.86), 0.25, 0.08, m["steel"], vertices=16)
        cylinder(f"ManholeLid{k}", (0, y, 2.91), 0.2, 0.03, m["paint_dark"], vertices=16)
    for sx in (-1, 1):
        railing(f"TopRail{sx}", [(sx * 0.32, -0.3, 2.85), (sx * 0.32, 2.4, 2.85)], 0.55, m["stripe"], post_every=0.9)
    # hose reel, valves and pipes at the back, ladder, under-run guards
    tube("Reel", (-0.6, 2.95, 1.2), (0.6, 2.95, 1.2), 0.32, m["frame"], vertices=16, cap_bevel=0.02)
    tube("ReelHose", (-0.55, 2.95, 1.2), (0.55, 2.95, 1.2), 0.36, m["rubber"], vertices=16)
    for sx in (-1, 1):
        tube(f"Outlet{sx}", (sx * 0.5, 2.75, 1.05), (sx * 0.5, 3.1, 1.05), 0.07, m["steel"], vertices=8)
        cylinder(f"Valve{sx}", (sx * 0.5, 3.1, 1.2), 0.09, 0.05, m["red"], vertices=10)
        tube(f"SidePipe{sx}", (sx * 0.95, -0.6, 0.95), (sx * 0.95, 2.7, 0.95), 0.06, m["steel"], vertices=8)
        tube(f"Guard{sx}", (sx * 1.1, -1.25, 0.6), (sx * 1.1, 0.2, 0.6), 0.04, m["steel_dark"], vertices=6)
        box(f"TailLight{sx}", (sx * 1.05, 3.05, 0.85), (0.18, 0.03, 0.1), m["tail"])
    ladder("Ladder", (0.75, 2.9, 0.75), 2.1, m["steel"], facing="y")
    finalize()


def rocket_artillery():
    m = _unit_mats()
    _wheels(m, (-1.12, 1.12), (-1.95, -0.65, 1.25, 2.35), 0.5, 0.42)
    side_prism("Chassis", [(-2.3, 0.5), (2.85, 0.5), (2.9, 1.0), (-2.35, 1.0)], -0.85, 0.85, m["steel_dark"], 0.02)
    side_prism("Bed", [(-0.6, 1.0), (2.9, 1.0), (2.9, 1.38), (-0.6, 1.38)], -1.25, 1.25, m["paint"], 0.03)
    _armoured_cab(m, -2.85, -0.6, 0.95, 2.45, 1.2)
    # stowed stabiliser jacks and side lockers
    for sx in (-1, 1):
        for y in (0.3, 2.7):
            plate(f"Jack{sx}{y}", (sx * 1.3, y, 0.95), (0.2, 0.25, 0.6), m["stripe"], 0.01)
            plate(f"JackFoot{sx}{y}", (sx * 1.3, y, 0.62), (0.3, 0.35, 0.05), m["steel_dark"], 0.005)
        plate(f"Locker{sx}", (sx * 1.05, 1.5, 1.55), (0.3, 1.2, 0.34), m["paint"], 0.02)
    # launcher: turntable, cradle and a pod of 12 rocket tubes elevated 30 degrees
    t = cylinder("Turret", (0, 1.55, 1.5), 0.95, 0.25, m["steel_dark"], vertices=24)
    parts = []
    parts.append(plate("Cradle", (0, 1.55, 1.75), (1.6, 1.5, 0.3), m["paint"], 0.03))
    for sx in (-1, 1):
        parts.append(plate(f"Trunnion{sx}", (sx * 0.85, 2.0, 2.0), (0.15, 0.5, 0.6), m["paint"], 0.02))
    elev = math.radians(30)
    pivot_pt = (0, 2.3, 2.05)
    pod = []
    pod.append(plate("Pod", (0, 1.05, 2.5), (2.1, 2.6, 0.95), m["paint"], 0.04))
    pod.append(plate("PodFace", (0, -0.27, 2.5), (2.06, 0.06, 0.9), m["paint_dark"], 0.01))
    for k in range(12):
        col, row = k % 6, k // 6
        x = -0.85 + col * 0.34
        z = 2.27 + row * 0.42
        pod.append(cylinder(f"Tube{k}", (x, -0.3, z), 0.13, 0.06, m["shadow"], vertices=12, rotation=(HALF_PI, 0, 0)))
        pod.append(cylinder(f"TubeRim{k}", (x, -0.29, z), 0.155, 0.05, m["steel_dark"], vertices=12, rotation=(HALF_PI, 0, 0)))
    for k in range(4):
        pod.append(box(f"PodRib{k}", (0, 0.3 + k * 0.55, 2.98), (2.12, 0.06, 0.04), m["paint_dark"]))
    pod.append(box("PodMark", (1.06, 1.1, 2.55), (0.02, 0.9, 0.2), m["team"]))
    pod.append(box("PodMark2", (-1.06, 1.1, 2.55), (0.02, 0.9, 0.2), m["team"]))
    for o in pod:
        turn(o, (-elev, 0, 0), pivot_pt)
    parts += pod
    tube_ram = tube("ElevRam", (0, 1.2, 1.85), (0, 0.85, 2.35), 0.07, m["steel"], vertices=8)
    parts.append(tube_ram)
    for p in parts:
        parent(p, t)
    # muzzle: centre of the pod face after elevation
    from mathutils import Vector, Euler
    c = Vector((0, -0.35, 2.5)) - Vector(pivot_pt)
    c.rotate(Euler((-elev, 0, 0)))
    c += Vector(pivot_pt)
    empty("Muzzle", tuple(c), t)
    finalize(keep=("Turret",))


def attack_helicopter():
    m = _unit_mats()
    paint = m["paint"]
    # fuselage: narrow tandem gunship body tapering into the tail boom
    loft("Fuselage", [(-2.85, 1.15, 0.0, 0.0), (-2.75, 1.15, 0.22, 0.25), (-2.45, 1.18, 0.38, 0.45), (-1.8, 1.25, 0.46, 0.6),
                      (-0.8, 1.35, 0.5, 0.68), (0.4, 1.42, 0.52, 0.7), (1.2, 1.55, 0.4, 0.55), (1.9, 1.68, 0.22, 0.3),
                      (3.6, 1.8, 0.15, 0.2), (4.6, 1.85, 0.12, 0.17), (4.75, 1.85, 0.0, 0.0)], paint, ring=20, power=2.6)
    # stepped tandem canopy with frames
    loft("Canopy", [(-2.4, 1.6, 0.0, 0.0), (-2.3, 1.62, 0.22, 0.18), (-1.9, 1.75, 0.34, 0.32), (-1.45, 1.8, 0.36, 0.35),
                    (-1.2, 1.9, 0.36, 0.42), (-0.6, 1.98, 0.36, 0.42), (-0.35, 1.95, 0.3, 0.35), (-0.25, 1.9, 0.0, 0.0)],
         m["glass"], ring=16, power=2.8)
    for k, y in enumerate((-1.95, -1.3, -0.7)):
        loft(f"CanopyFrame{k}", [(y - 0.03, 1.85, 0.37, 0.42), (y + 0.03, 1.85, 0.37, 0.42)], m["frame"], ring=16,
             power=2.8, cap=False)
    # nose sensor turret (sighting system) and chin gun (the weapon)
    cylinder("SensorMount", (0, -2.75, 1.05), 0.2, 0.25, m["frame"], vertices=12)
    loft("SensorHead", [(-3.05, 0.95, 0.0, 0.0), (-3.0, 0.95, 0.24, 0.2), (-2.75, 0.95, 0.26, 0.22), (-2.7, 0.95, 0.0, 0.0)],
         m["frame"], ring=14)
    for sx in (-1, 1):
        box(f"SensorWindow{sx}", (sx * 0.12, -3.03, 0.95), (0.13, 0.02, 0.12), m["glass"])
    from hq_kit import tube as _tube
    sphere("GunTurret", (0, -2.05, 0.72), 0.2, m["frame"], segments=12)
    _tube("Gun", (0, -2.1, 0.68), (0, -3.0, 0.66), 0.035, m["steel_dark"], vertices=8)
    _tube("GunShroud", (0, -2.1, 0.68), (0, -2.5, 0.67), 0.06, m["frame"], vertices=8)
    empty("Muzzle", (0, -3.05, 0.66))
    # engine nacelles with exhausts and intakes
    for sx in (-1, 1):
        loft(f"Engine{sx}", [(-0.35, 2.0, 0.0, 0.0), (-0.3, 2.0, 0.22, 0.22), (0.9, 2.0, 0.25, 0.25), (1.35, 2.0, 0.16, 0.16),
                             (1.4, 2.0, 0.0, 0.0)], paint, ring=14)
        o = loft(f"EngineShift{sx}", [(-0.3, 2.0, 0.23, 0.23), (-0.2, 2.0, 0.23, 0.23)], m["shadow"], ring=14)
        for ob in (bpy_obj(f"Engine{sx}"), o):
            ob.data.transform(Matrix_T((sx * 0.62, 0, 0)))
        _tube(f"Exhaust{sx}", (sx * 0.72, 1.3, 2.0), (sx * 0.95, 1.75, 2.05), 0.13, m["steel_dark"], vertices=10)
        plate(f"Pylon{sx}", (sx * 0.4, 0.4, 1.9), (0.25, 1.0, 0.3), paint, 0.02)
    # stub wings with rocket pods (outer) and four missiles (inner)
    for sx in (-1, 1):
        w = plate(f"Wing{sx}", (sx * 1.15, 0.15, 1.45), (1.6, 0.75, 0.1), paint, 0.02)
        turn(w, (0, sx * -0.08, 0))
        for k, x in enumerate((0.85, 1.75)):
            plate(f"Hardpoint{sx}{k}", (sx * x, 0.15, 1.3), (0.1, 0.4, 0.2), m["frame"], 0.01)
        _tube(f"RocketPod{sx}", (sx * 1.75, -0.65, 1.12), (sx * 1.75, 0.85, 1.12), 0.22, m["olive"], vertices=14, cap_bevel=0.03)
        cylinder(f"PodFace{sx}", (sx * 1.75, -0.66, 1.12), 0.2, 0.02, m["shadow"], vertices=14, rotation=(HALF_PI, 0, 0))
        for k in range(4):
            dx, dz = (k % 2 - 0.5) * 0.18, (k // 2 - 0.5) * 0.18
            y0 = -0.6
            _tube(f"Missile{sx}{k}", (sx * 0.85 + dx, y0, 1.12 + dz), (sx * 0.85 + dx, y0 + 1.3, 1.12 + dz), 0.06,
                  m["paint_dark"], vertices=8)
            cone(f"MissileNose{sx}{k}", (sx * 0.85 + dx, y0 - 0.08, 1.12 + dz), 0.06, 0.01, 0.16, m["glass"], vertices=8,
                 rotation=(HALF_PI, 0, 0))
        plate(f"MissileRail{sx}", (sx * 0.85, 0.05, 1.27), (0.3, 1.2, 0.04), m["frame"], 0.005)
    # landing gear (fixed) and tail wheel
    for sx in (-1, 1):
        _tube(f"Strut{sx}", (sx * 0.4, -1.6, 0.95), (sx * 0.85, -1.55, 0.3), 0.05, m["frame"], vertices=8)
        _tube(f"GearWheel{sx}", (sx * 0.8, -1.55, 0.25), (sx * 0.95, -1.55, 0.25), 0.25, m["rubber"], vertices=14, cap_bevel=0.03)
    _tube("TailStrut", (0, 4.2, 1.7), (0, 4.3, 0.35), 0.04, m["frame"], vertices=6)
    _tube("TailWheel", (-0.07, 4.3, 0.15), (0.07, 4.3, 0.15), 0.15, m["rubber"], vertices=12, cap_bevel=0.02)
    # tail: swept fin with team colour, horizontal stabiliser
    side_prism("TailFin", [(4.0, 1.85), (4.75, 1.85), (5.05, 3.0), (4.7, 3.0)], -0.06, 0.06, paint, 0.02)
    box("FinMark", (0.07, 4.6, 2.45), (0.01, 0.45, 0.35), m["team"])
    box("FinMark2", (-0.07, 4.6, 2.45), (0.01, 0.45, 0.35), m["team"])
    plate("Stabilizer", (0, 4.35, 1.9), (1.7, 0.45, 0.06), paint, 0.015)
    # mast and mast-mounted radar dome
    cylinder("Mast", (0, 0.1, 2.55), 0.12, 0.6, m["frame"], vertices=12)
    sphere("RadarDome", (0, 0.1, 3.25), 0.38, paint, segments=16, scale=(1.0, 1.0, 0.55))
    # main rotor (spins around Z): hub with four drooping blades
    hub = cylinder("Rotor", (0, 0.1, 2.95), 0.28, 0.18, m["frame"], vertices=14)
    for i in range(4):
        a = i * HALF_PI + 0.4
        bl = box(f"Blade{i}", (2.35, 0.1, 2.97), (4.3, 0.32, 0.04), m["frame"])
        tip = box(f"BladeTip{i}", (4.45, 0.1, 2.97), (0.15, 0.32, 0.045), m["stripe"])
        for b in (bl, tip):
            turn(b, (0, 0.02, 0), (0, 0.1, 2.97))
            turn(b, (0, 0, a), (0, 0.1, 2.97))
            parent(b, hub)
        arm = box(f"Grip{i}", (0.38, 0.1, 2.97), (0.4, 0.14, 0.1), m["steel"])
        turn(arm, (0, 0, a), (0, 0.1, 2.97))
        parent(arm, hub)
    # tail rotor (spins around X), four blades
    tail = cylinder("TailRotor", (0.16, 4.85, 2.55), 0.1, 0.12, m["frame"], vertices=10, rotation=(0, HALF_PI, 0))
    for i in range(4):
        tb = box(f"TailBlade{i}", (0.2, 4.85, 2.55), (0.03, 0.14, 1.4), m["frame"])
        turn(tb, (i * HALF_PI / 2 * 2 / 2 + i * 0.785, 0, 0), (0.2, 4.85, 2.55))
        parent(tb, tail)
    finalize(keep=("Rotor", "TailRotor"))


def bpy_obj(name):
    import bpy
    return bpy.data.objects[name]


def Matrix_T(v):
    from mathutils import Matrix, Vector
    return Matrix.Translation(Vector(v))


# =========================================================================== more buildings

def _slab(w, d, m, h=0.3):
    plate("Slab", (0, 0, h / 2), (w, d, h), m["concrete"], 0.06)
    for k in range(1, int(w / 3)):
        box(f"JointX{k}", (-w / 2 + k * w / int(w / 3), 0, h + 0.001), (0.04, d - 0.1, 0.004), m["concrete_dark"])
    for k in range(1, int(d / 3)):
        box(f"JointY{k}", (0, -d / 2 + k * d / int(d / 3), h + 0.001), (w - 0.1, 0.04, 0.004), m["concrete_dark"])
    return h


def _fan(name, location, radius, m, blades=5):
    """Horizontal fan (moving part 'Fan', spins around Z) in a shroud ring: hub at the origin."""
    x, y, z = location
    hub = cylinder(name, location, radius * 0.2, 0.1, m["steel_dark"], vertices=12)
    for b in range(blades):
        bl = box(f"{name}Blade{b}", (x + radius * 0.5, y, z), (radius * 0.85, radius * 0.28, 0.02), m["steel"])
        turn(bl, (0.35, 0, 0))
        turn(bl, (0, 0, 2 * math.pi * b / blades), (x, y, z))
        parent(bl, hub)
    return hub


def _concrete_block(name, x0, x1, y0, y1, z0, z1, m, mat="concrete"):
    return top_prism(name, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], z0, z1, m[mat], 0.04)


def _parapet(prefix, x0, x1, y0, y1, z, m, h=0.45, t=0.22):
    plate(prefix + "F", ((x0 + x1) / 2, y0 + t / 2, z + h / 2), (x1 - x0, t, h), m["concrete"], 0.02)
    plate(prefix + "B", ((x0 + x1) / 2, y1 - t / 2, z + h / 2), (x1 - x0, t, h), m["concrete"], 0.02)
    plate(prefix + "L", (x0 + t / 2, (y0 + y1) / 2, z + h / 2), (t, y1 - y0, h), m["concrete"], 0.02)
    plate(prefix + "R", (x1 - t / 2, (y0 + y1) / 2, z + h / 2), (t, y1 - y0, h), m["concrete"], 0.02)
    plate(prefix + "Roof", ((x0 + x1) / 2, (y0 + y1) / 2, z + 0.02), (x1 - x0 - 0.1, y1 - y0 - 0.1, 0.04), m["cladding_dark"], 0.0)


def _roll_door(x, y, z, w, h, m):
    """Roll-up door (moving part 'Door') with frame and a dark bay behind it, on a wall facing -Y at y."""
    box("DoorBay", (x, y + 0.3, z + h / 2), (w, 0.6, h), m["steel_dark"])
    for sx in (-1, 1):
        plate(f"DoorJamb{sx}", (x + sx * (w / 2 + 0.12), y - 0.06, z + h / 2 + 0.1), (0.24, 0.2, h + 0.2), m["frame"], 0.01)
    plate("DoorHeader", (x, y - 0.06, z + h + 0.15), (w + 0.5, 0.2, 0.25), m["frame"], 0.01)
    d = plate("Door", (x, y - 0.02, z + h / 2), (w, 0.05, h), m["door"], 0.0)
    for k in range(int(h / 0.22)):
        r = box(f"DoorRib{k}", (x, y - 0.055, z + 0.11 + k * 0.22), (w - 0.04, 0.025, 0.04), m["steel"])
        parent(r, d)
    return d


def _flag(x, y, z, m, height=7.0):
    cylinder("FlagPole", (x, y, z + height / 2), 0.05, height, m["steel"], vertices=8)
    sphere("FlagFinial", (x, y, z + height + 0.05), 0.08, m["steel"], segments=8)
    flag = box("Flag", (x, y - 0.5, z + height - 0.4), (0.03, 0.95, 0.6), m["team"])
    pivot(flag, (x, y, z + height - 0.4))


def hq():
    m = _bld_mats()
    z = _slab(12, 12, m)
    X0, X1, Y0, Y1 = -4.9, 4.9, -3.6, 4.9
    H1 = 3.1
    # two-storey concrete command block with ribbon windows and floor bands
    _concrete_block("Main", X0, X1, Y0, Y1, z, z + 2 * H1, m)
    for k in range(1, 3):
        plate(f"FloorBand{k}", (0, (Y0 + Y1) / 2, z + k * H1 - 0.05), (X1 - X0 + 0.12, Y1 - Y0 + 0.12, 0.22), m["concrete_dark"], 0.02)
    for f in range(2):
        zz = z + f * H1 + 1.75
        window_band(f"WinF{f}a", X0 + 0.6, -1.6 if f == 0 else -0.4, Y0, zz, 1.0, m, 4)
        window_band(f"WinF{f}b", 0.2 if f == 0 else 0.4, X1 - 0.6, Y0, zz, 1.0, m, 5)
        window_band(f"WinL{f}", Y0 + 0.6, Y1 - 0.6, X0, zz, 1.0, m, 7, axis="y")
        window_band(f"WinR{f}", Y0 + 0.6, Y1 - 0.6, X1, zz, 1.0, m, 7, facing=1, axis="y")
    _parapet("Parapet", X0, X1, Y0, Y1, z + 2 * H1, m)
    # vehicle bay with roll-up door (builders come out here) and the main entrance with a canopy
    _roll_door(-2.8, Y0, z, 2.6, 2.5, m)
    plate("Canopy", (1.2, Y0 - 0.9, z + 2.7), (3.0, 1.8, 0.12), m["frame"], 0.01)
    for sx in (-1, 1):
        tube(f"CanopyPost{sx}", (1.2 + sx * 1.35, Y0 - 1.7, z), (1.2 + sx * 1.35, Y0 - 1.7, z + 2.65), 0.06, m["frame"], vertices=8)
    box("EntranceGlass", (1.2, Y0 - 0.02, z + 1.2), (2.0, 0.04, 2.3), m["glass"])
    box("EntranceMullion", (1.2, Y0 - 0.05, z + 1.2), (0.06, 0.05, 2.3), m["frame"])
    plate("Steps", (1.2, Y0 - 0.5, z + 0.08), (2.6, 1.0, 0.16), m["concrete"], 0.01)
    plate("SignBoard", (1.2, Y0 - 1.81, z + 2.95), (2.4, 0.06, 0.32), m["team"], 0.01)
    # operations tower with a wrap-around glass band, on the back right of the roof
    T0x, T1x, T0y, T1y = 0.6, 4.4, 0.9, 4.6
    zt = z + 2 * H1
    _concrete_block("Tower", T0x, T1x, T0y, T1y, zt, zt + 2.6, m)
    plate("TowerGlassBand", ((T0x + T1x) / 2, (T0y + T1y) / 2, zt + 1.55), (T1x - T0x + 0.05, T1y - T0y + 0.05, 1.0), m["glass"], 0.0)
    for k in range(7):
        x = T0x + k * (T1x - T0x) / 6
        box(f"TowerMul{k}", (x, T0y - 0.03, zt + 1.55), (0.07, 0.06, 1.05), m["frame"])
    plate("TowerRoof", ((T0x + T1x) / 2, (T0y + T1y) / 2, zt + 2.7), (T1x - T0x + 0.6, T1y - T0y + 0.6, 0.2), m["frame"], 0.02)
    # rotating radar on the tower roof (moving part 'Radar')
    zr = zt + 2.8
    cylinder("RadarPedestal", (3.4, 3.6, zr + 0.35), 0.22, 0.7, m["steel"], vertices=12)
    radar = cylinder("Radar", (3.4, 3.6, zr + 0.8), 0.3, 0.22, m["steel_dark"], vertices=12)
    arr = plate("RadarArray", (3.4, 3.45, zr + 1.35), (2.6, 0.18, 0.8), m["white"], 0.03)
    turn(arr, (-0.25, 0, 0))
    for p in (arr, tube("RadarStrut", (3.4, 3.6, zr + 0.85), (3.4, 3.5, zr + 1.2), 0.06, m["steel"], vertices=8)):
        parent(p, radar)
    # comms: lattice mast with antennas and two satellite dishes on the main roof
    mx, my = -3.6, 3.6
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        tube(f"MastLeg{k}", (mx + math.cos(a) * 0.45, my + math.sin(a) * 0.45, zt), (mx + math.cos(a) * 0.12, my + math.sin(a) * 0.12, zt + 6.0),
             0.03, m["stripe"] if k % 2 else m["white"], vertices=5)
    for h in range(1, 6):
        r = 0.45 - h * 0.055
        for k in range(4):
            a0, a1 = math.pi / 4 + k * math.pi / 2, math.pi / 4 + (k + 1) * math.pi / 2
            tube(f"MastBrace{h}{k}", (mx + math.cos(a0) * r, my + math.sin(a0) * r, zt + h), (mx + math.cos(a1) * r, my + math.sin(a1) * r, zt + h),
                 0.015, m["steel"], vertices=4)
    sphere("MastLight", (mx, my, zt + 6.15), 0.1, m["amber"], segments=8)
    for k, (x, y, rot) in enumerate(((-1.8, 3.2, 0.6), (-3.4, 0.2, -0.5))):
        cylinder(f"DishPost{k}", (x, y, zt + 0.5), 0.08, 1.0, m["steel"], vertices=8)
        dish(f"SatDish{k}", (x, y, zt + 1.2), 0.75, 0.22, m["white"], tilt=(0.9, 0, rot))
    for k, x in enumerate((-2.0, 0.0)):
        plate(f"HVAC{k}", (x, 0.0, zt + 0.5), (1.4, 1.0, 0.9), m["cladding"], 0.03)
        _fan(f"Fan{k}", (x, 0.0, zt + 1.0), 0.36, m)
    # perimeter: T-walls and HESCO, flag, floodlight poles
    jersey("Barrier", (-5.8, -5.6), (-4.5, -5.6), m["concrete"])
    jersey("Barrier2", (-1.2, -5.6), (3.8, -5.6), m["concrete"])
    hesco("HescoL", (-5.6, -2.5), (-5.6, 3.5), m)
    hesco("HescoR", (5.6, -2.5), (5.6, 1.5), m)
    _flag(5.1, -5.2, z, m)
    for k, (x, y) in enumerate(((-5.6, 5.5), (5.5, 5.5))):
        tube(f"LightPole{k}", (x, y, z), (x, y, z + 6.0), 0.07, m["steel"], vertices=8)
        plate(f"LightHead{k}", (x, y - 0.25, z + 6.0), (0.5, 0.3, 0.15), m["steel_dark"], 0.01)
        box(f"LightLens{k}", (x, y - 0.25, z + 5.92), (0.42, 0.24, 0.02), m["light"])
    empty("Exit", (-2.8, -6.5, 0))
    finalize(keep=("Radar",))


def power_plant():
    m = _bld_mats()
    z = _slab(8, 8, m)
    # generator hall
    _cladding("HallF", -3.4, 3.4, 0.0, z + 0.9, z + 3.6, m)
    _cladding("HallB", -3.4, 3.4, 3.5, z + 0.9, z + 3.6, m, facing=1)
    _cladding_side("HallL", 0.0, 3.5, -3.4, z + 0.9, z + 3.6, m, facing=-1)
    _cladding_side("HallR", 0.0, 3.5, 3.4, z + 0.9, z + 3.6, m, facing=1)
    plate("HallPlinth", (0, 1.75, z + 0.45), (6.9, 3.6, 0.9), m["concrete"], 0.03)
    side_prism("HallRoof", [(-0.2, z + 3.6), (3.7, z + 3.6), (3.7, z + 3.75), (1.75, z + 4.3), (-0.2, z + 3.75)], -3.55, 3.55,
               m["cladding_dark"], 0.03)
    _roll_door(-1.8, 0.0, z, 1.6, 2.2, m)
    window_band("HallWin", 0.0, 2.8, 0.0, z + 2.3, 0.7, m, 4)
    # three radiator/cooling units with big fans on top
    for i, x in enumerate((-2.3, 0.0, 2.3)):
        plate(f"Cooler{i}", (x, -2.0, z + 0.8), (2.0, 2.4, 1.6), m["cladding"], 0.03)
        for k in range(9):
            box(f"CoolerFin{i}{k}", (x, -3.22, z + 0.2 + k * 0.15), (1.8, 0.04, 0.06), m["frame"])
        cylinder(f"Shroud{i}", (x, -2.0, z + 1.7), 0.85, 0.2, m["steel_dark"], vertices=24)
        _fan(f"Fan{i}", (x, -2.0, z + 1.75), 0.75, m)
        tube(f"CoolPipe{i}", (x, -0.8, z + 1.2), (x, 0.0, z + 1.2), 0.12, m["steel"], vertices=10)
        box(f"CoolerMark{i}", (x + 1.01, -2.0, z + 1.3), (0.01, 1.0, 0.12), m["team"])
    # exhaust stacks with ladders and a transformer bay at the back
    for k, x in enumerate((-2.6, 2.6)):
        tube(f"Stack{k}", (x, 3.0, z + 3.6), (x, 3.0, z + 7.0), 0.33, m["steel"], vertices=16)
        tube(f"StackCap{k}", (x, 3.0, z + 6.9), (x, 3.0, z + 7.1), 0.38, m["steel_dark"], vertices=16)
        tube(f"StackBand{k}", (x, 3.0, z + 6.0), (x, 3.0, z + 6.25), 0.35, m["team"], vertices=16)
    ladder("StackLadder", (-2.6, 3.4, z + 3.6), 3.2, m["steel"])
    plate("Transformer", (2.3, 3.4 + 0.0, z + 0.7), (1.4, 0.9, 1.4), m["cladding_dark"], 0.02)
    for k in range(3):
        for j in range(4):
            cylinder(f"Insulator{k}{j}", (1.9 + k * 0.4, 3.4, z + 1.5 + j * 0.1), 0.08 - (j % 2) * 0.02, 0.06, m["insulator"], vertices=10)
    railing("WarnRail", [(-3.8, -3.6, z), (3.8, -3.6, z)], 0.9, m["stripe"], post_every=1.5)
    box("Warning", (0, -3.85, z + 0.01), (7.5, 0.3, 0.01), m["stripe"])
    finalize()


def barracks():
    m = _bld_mats()
    z = _slab(10, 8, m)
    X0, X1, Y0, Y1 = -4.4, 3.6, -1.9, 3.4
    # two-storey prefab block: concrete ground floor, clad upper floor, flat roof with parapet
    _concrete_block("Ground", X0, X1, Y0, Y1, z, z + 3.0, m)
    _cladding("UpperF", X0, X1, Y0, z + 3.0, z + 5.6, m)
    _cladding("UpperB", X0, X1, Y1, z + 3.0, z + 5.6, m, facing=1)
    _cladding_side("UpperL", Y0, Y1, X0, z + 3.0, z + 5.6, m, facing=-1)
    _cladding_side("UpperR", Y0, Y1, X1, z + 3.0, z + 5.6, m, facing=1)
    _parapet("Parapet", X0 - 0.05, X1 + 0.05, Y0 - 0.05, Y1 + 0.05, z + 5.6, m, h=0.35)
    # entrance door (moving part) under a canopy, ground and upper windows
    _roll_door(0, Y0, z, 2.2, 2.4, m)
    plate("Canopy", (0, Y0 - 0.7, z + 2.75), (3.2, 1.4, 0.1), m["frame"], 0.01)
    for sx in (-1, 1):
        window_band(f"WinG{sx}", 1.6 if sx > 0 else -4.0, 3.2 if sx > 0 else -1.6, Y0, z + 1.7, 0.9, m, 2 if sx > 0 else 3)
        window_band(f"WinU{sx}", 0.4 if sx > 0 else -4.0, 3.2 if sx > 0 else -0.6, Y0, z + 4.4, 0.9, m, 4)
    # balcony walkway along the front of the upper floor with an outside stair
    plate("Balcony", (0, Y0 - 0.7, z + 3.0), (X1 - X0, 1.4, 0.12), m["frame"], 0.01)
    railing("BalconyRail", [(X0, Y0 - 1.38, z + 3.06), (X1, Y0 - 1.38, z + 3.06)], 1.0, m["steel"], post_every=1.1)
    for k, x in enumerate((X0 + 0.2, -1.8, 1.8, X1 - 0.2)):
        tube(f"BalconyPost{k}", (x, Y0 - 1.3, z), (x, Y0 - 1.3, z + 3.0), 0.06, m["frame"], vertices=8)
    stairs("Stair", (X1 + 0.6, 1.9, z), (X1 + 0.6, Y0 - 0.4, z + 3.0), 1.0, m["steel"], m["steel"])
    plate("StairLanding", (X1 + 0.6, Y0 - 0.7, z + 3.0), (1.1, 1.4, 0.1), m["frame"], 0.01)
    # roof and wall plant, sign, HESCO, flag
    for k, x in enumerate((-3.0, -0.6, 1.8)):
        ac_unit(f"AC{k}", (x, Y1, z + 4.4), m, facing=1)
    for k, x in enumerate((-2.5, 2.2)):
        plate(f"RoofUnit{k}", (x, 1.8, z + 6.0), (1.3, 1.0, 0.7), m["cladding"], 0.02)
        _fan(f"Fan{k}", (x, 1.8, z + 6.38), 0.32, m)
    plate("Sign", (0, Y0 - 1.42, z + 3.55), (2.6, 0.05, 0.5), m["team"], 0.01)
    hesco("HescoL", (-4.8, -3.5), (-1.8, -3.5), m, height=1.2)
    hesco("HescoR", (1.8, -3.5), (3.8, -3.5), m, height=1.2)
    _flag(-4.6, 3.6, z, m, 6.0)
    empty("Exit", (0, -4.6, 0))
    finalize()


def refinery():
    m = _bld_mats()
    z = _slab(12, 10, m)
    # two storage tanks with domed roofs, stairs, top rails and pipe connections
    for i, y in enumerate((-2.2, 2.2)):
        cylinder(f"OilTank{i}", (-3.6, y, z + 2.0), 1.9, 4.0, m["white"], vertices=32)
        cone(f"OilTankRoof{i}", (-3.6, y, z + 4.25), 1.95, 0.3, 0.5, m["white"], vertices=32)
        for k in range(3):
            cylinder(f"TankWeld{i}{k}", (-3.6, y, z + 1.0 + k * 1.0), 1.915, 0.03, m["concrete_dark"], vertices=32)
        cylinder(f"TankBand{i}", (-3.6, y, z + 3.4), 1.92, 0.25, m["team"], vertices=32)
        pts = [(-3.6 + 2.0 * math.cos(a), y + 2.0 * math.sin(a), z + 4.05) for a in [k * 2 * math.pi / 16 for k in range(17)]]
        railing(f"TankRail{i}", pts, 0.8, m["stripe"], post_every=1.0)
        tube(f"TankPipe{i}", (-1.7, y, z + 0.5), (0.4, y, z + 0.5), 0.14, m["steel"], vertices=10)
        cylinder(f"TankValve{i}", (-1.2, y, z + 0.5), 0.2, 0.08, m["red"], vertices=12, rotation=(0, HALF_PI, 0))
    stairs("TankStair", (-1.55, -0.7, z), (-1.55, 1.6, z + 4.05), 0.8, m["steel"], m["steel"])
    # distillation column with platforms and a flare stack (glowing tip)
    cx, cy = 4.4, 3.4
    cylinder("Column", (cx, cy, z + 4.5), 0.6, 9.0, m["steel"], vertices=20)
    for k, h in enumerate((2.5, 5.0, 7.5)):
        cylinder(f"Platform{k}", (cx, cy, z + h), 1.0, 0.08, m["frame"], vertices=20)
        pts = [(cx + 1.0 * math.cos(a), cy + 1.0 * math.sin(a), z + h) for a in [j * 2 * math.pi / 12 for j in range(13)]]
        railing(f"PlatRail{k}", pts, 0.8, m["stripe"], post_every=0.9)
    ladder("ColLadder", (cx, cy - 0.72, z), 9.0, m["steel"])
    tube("Flare", (2.2, 4.4, z), (2.2, 4.4, z + 9.5), 0.18, m["steel_dark"], vertices=10)
    cylinder("ChimneyGlow", (2.2, 4.4, z + 9.6), 0.22, 0.2, m["light"], vertices=10)
    # process building and pipe rack
    _concrete_block("Process", 0.4, 3.6, 1.8, 4.6, z, z + 3.0, m)
    window_band("ProcWin", 0.8, 3.2, 1.8, z + 1.9, 0.8, m, 3)
    plate("ProcRoof", (2.0, 3.2, z + 3.05), (3.4, 3.0, 0.1), m["cladding_dark"], 0.01)
    for k, x in enumerate((-1.2, 0.8, 2.8, 4.8)):
        for y in (0.6, 1.4):
            tube(f"RackLeg{k}{y}", (x, y, z), (x, y, z + 2.4), 0.06, m["frame"], vertices=6)
        tube(f"RackBeam{k}", (x, 0.6, z + 2.4), (x, 1.4, z + 2.4), 0.06, m["frame"], vertices=6)
    for k in range(4):
        tube(f"RackPipe{k}", (-1.6, 0.7 + k * 0.22, z + 2.55), (5.2, 0.7 + k * 0.22, z + 2.55), 0.08 - k * 0.01,
             m["steel"] if k != 2 else m["stripe"], vertices=10)
    # truck unloading dock with hopper and two pump pistons (moving parts)
    box("DockPad", (2.6, -2.6, z + 0.005), (5.0, 4.0, 0.01), m["asphalt"])
    for sx in (-1, 1):
        box(f"DockLine{sx}", (2.6 + sx * 2.3, -2.6, z + 0.012), (0.15, 4.0, 0.005), m["stripe"])
    plate("Hopper", (2.6, -0.5, z + 1.1), (2.8, 1.2, 1.6), m["cladding"], 0.03)
    for k in range(5):
        box(f"HopperRib{k}", (1.4 + k * 0.6, -1.12, z + 1.1), (0.06, 0.04, 1.55), m["cladding_dark"])
    for i, x in enumerate((1.9, 3.3)):
        cylinder(f"PistonSleeve{i}", (x, -0.5, z + 2.2), 0.24, 0.5, m["steel_dark"], vertices=12)
        cylinder(f"Piston{i}", (x, -0.5, z + 2.6), 0.14, 0.9, m["steel"], vertices=12)
    box("DockMark", (2.6, -1.12, z + 1.75), (2.6, 0.02, 0.18), m["team"])
    jersey("DockBarrier", (-0.2, -4.6), (-0.2, -0.8), m["concrete"])
    empty("Dock", (2.6, -2.6, 0))
    empty("Exit", (2.6, -5.8, 0))
    finalize()


def helipad():
    m = _bld_mats()
    z = _slab(10, 10, m)
    cx, cy = -0.6, -0.6
    cylinder("Pad", (cx, cy, z + 0.1), 4.1, 0.2, m["asphalt"], vertices=40)
    cylinder("PadRing", (cx, cy, z + 0.205), 3.5, 0.01, m["stripe"], vertices=40)
    cylinder("PadRingIn", (cx, cy, z + 0.21), 3.25, 0.01, m["asphalt"], vertices=40)
    for sx in (-1, 1):
        box(f"H{sx}", (cx + sx * 0.8, cy, z + 0.215), (0.35, 2.4, 0.01), m["white"])
    box("HBar", (cx, cy, z + 0.215), (1.6, 0.35, 0.01), m["white"])
    for i in range(12):
        a = i * math.pi / 6
        cylinder(f"PadLight{i}", (cx + math.cos(a) * 3.95, cy + math.sin(a) * 3.95, z + 0.25), 0.08, 0.1, m["light"] if i % 2 else m["amber"], vertices=8)
    # control tower on steel legs with a glazed cab, roof searchlight (moving part 'Scan')
    tx, ty = 3.6, 3.6
    for k in range(4):
        dx, dy = (k % 2 - 0.5) * 1.6, (k // 2 - 0.5) * 1.6
        tube(f"TowerLeg{k}", (tx + dx, ty + dy, z), (tx + dx, ty + dy, z + 3.6), 0.08, m["frame"], vertices=8)
    for h in (1.2, 2.4):
        for k in range(4):
            a = [(-0.8, -0.8), (0.8, -0.8), (0.8, 0.8), (-0.8, 0.8)]
            p0, p1 = a[k], a[(k + 1) % 4]
            tube(f"TowerBrace{h}{k}", (tx + p0[0], ty + p0[1], z + h), (tx + p1[0], ty + p1[1], z + h), 0.04, m["frame"], vertices=5)
    stairs("TowerStair", (tx - 2.2, ty - 1.4, z), (tx - 1.0, ty - 1.4, z + 3.6), 0.7, m["steel"], m["steel"])
    plate("CabFloor", (tx, ty, z + 3.65), (2.4, 2.4, 0.15), m["frame"], 0.01)
    plate("CabBase", (tx, ty, z + 4.0), (2.3, 2.3, 0.6), m["cladding"], 0.02)
    plate("CabGlass", (tx, ty, z + 4.75), (2.3, 2.3, 0.9), m["glass"], 0.0)
    for k in range(4):
        dx, dy = (k % 2 - 0.5) * 2.3, (k // 2 - 0.5) * 2.3
        tube(f"CabPost{k}", (tx + dx, ty + dy, z + 4.3), (tx + dx, ty + dy, z + 5.2), 0.05, m["frame"], vertices=6)
    plate("CabRoof", (tx, ty, z + 5.3), (2.8, 2.8, 0.18), m["frame"], 0.02)
    box("CabMark", (tx, ty - 1.16, z + 4.0), (2.0, 0.02, 0.2), m["team"])
    cylinder("ScanPost", (tx, ty, z + 5.6), 0.06, 0.5, m["steel"], vertices=8)
    lamp = box("Scan0", (tx, ty, z + 5.95), (0.35, 0.5, 0.3), m["steel_dark"])
    lens = box("Scan0Lens", (tx, ty - 0.27, z + 5.95), (0.28, 0.04, 0.22), m["light"])
    parent(lens, lamp)
    tube("TowerAntenna", (tx + 1.2, ty + 1.2, z + 5.4), (tx + 1.2, ty + 1.2, z + 7.4), 0.015, m["steel"], vertices=4)
    # windsock (moving part 'Sway') on a pole
    cylinder("WindsockPole", (-4.3, 4.3, z + 2.0), 0.05, 4.0, m["steel"], vertices=6)
    sock = loft("Sway0", [(4.3, z + 3.85, 0.2, 0.2), (3.6, z + 3.8, 0.14, 0.14), (3.2, z + 3.75, 0.1, 0.1)], m["amber"], ring=10,
                cap=False)
    turn(sock, (0, 0, 0))
    for v in sock.data.vertices:
        v.co.x += -4.3
    pivot(sock, (-4.3, 4.3, z + 3.85))
    # fuel bladder and pump, fire point, barriers
    loft("FuelBladder", [(2.6, z + 0.05, 0.0, 0.0), (2.7, z + 0.3, 1.0, 0.3), (4.4, z + 0.3, 1.0, 0.3), (4.5, z + 0.05, 0.0, 0.0)],
         m["olive"] if "olive" in m else m["cladding_dark"], ring=14, power=3.0)
    for v in bpy_obj("FuelBladder").data.vertices:
        v.co.x -= 3.6
    plate("FuelPump", (-2.4, 3.6, z + 0.5), (0.8, 0.6, 1.0), m["red"], 0.02)
    jersey("PadBarrier", (-4.8, -4.8), (-4.8, 1.0), m["concrete"])
    empty("Exit", (cx, cy, z + 0.3))
    finalize()


def missile_turret():
    m = _bld_mats()
    z = 0.4
    top_prism("Base", [(-1.9, -1.0), (-1.0, -1.9), (1.0, -1.9), (1.9, -1.0), (1.9, 1.0), (1.0, 1.9), (-1.0, 1.9), (-1.9, 1.0)],
              0.0, z + 0.9, m["concrete"], 0.05, inset=0.15)
    for k in range(8):
        a = k * math.pi / 4 + math.pi / 8
        box(f"BaseBolt{k}", (math.cos(a) * 1.35, math.sin(a) * 1.35, z + 0.92), (0.12, 0.12, 0.04), m["steel_dark"])
    cylinder("Pedestal", (0, 0, z + 1.25), 0.65, 0.7, m["steel"], vertices=20)
    cylinder("Ring", (0, 0, z + 1.62), 0.85, 0.08, m["steel_dark"], vertices=24)
    # turret: armoured housing, two 2x2 missile boxes, a tilted radar panel on top
    t = top_prism("Turret", [(-0.7, -0.75), (0.7, -0.75), (0.85, -0.2), (0.75, 0.8), (-0.75, 0.8), (-0.85, -0.2)],
                  z + 1.66, z + 2.5, m["cladding"], 0.04, inset=0.08)
    parts = []
    for sx in (-1, 1):
        parts.append(plate(f"MissileBox{sx}", (sx * 1.2, -0.05, z + 2.2), (0.7, 1.7, 0.75), m["cladding"], 0.03))
        parts.append(plate(f"BoxFace{sx}", (sx * 1.2, -0.92, z + 2.2), (0.66, 0.05, 0.7), m["cladding_dark"], 0.01))
        for j in range(4):
            dx, dz = (j % 2 - 0.5) * 0.3, (j // 2 - 0.5) * 0.3
            parts.append(cylinder(f"Cell{sx}{j}", (sx * 1.2 + dx, -0.95, z + 2.2 + dz), 0.11, 0.04, m["steel_dark"], vertices=10,
                                  rotation=(HALF_PI, 0, 0)))
            parts.append(cone(f"Seeker{sx}{j}", (sx * 1.2 + dx, -0.97, z + 2.2 + dz), 0.08, 0.01, 0.1, m["white"], vertices=10,
                              rotation=(HALF_PI, 0, 0)))
        parts.append(box(f"BoxMark{sx}", (sx * 1.56, -0.05, z + 2.35), (0.01, 0.8, 0.14), m["team"]))
        parts.append(tube(f"Arm{sx}", (sx * 0.7, 0.0, z + 2.2), (sx * 0.85, 0.0, z + 2.2), 0.12, m["steel"], vertices=10))
    panel = plate("RadarPanel", (0, 0.2, z + 2.95), (0.9, 0.12, 0.7), m["white"], 0.02)
    turn(panel, (-0.35, 0, 0))
    parts.append(panel)
    parts.append(plate("Sensor", (0, -0.78, z + 2.25), (0.35, 0.08, 0.22), m["glass"], 0.01))
    for p in parts:
        parent(p, t)
    empty("Muzzle", (0, -1.05, z + 2.2), t)
    finalize(keep=("Turret",))


def orbital_uplink():
    m = _bld_mats()
    z = _slab(10, 10, m)
    # control bunker with a door and windows
    _concrete_block("Control", -4.6, -0.6, 0.0, 4.6, z, z + 3.2, m)
    _parapet("CtrlParapet", -4.6, -0.6, 0.0, 4.6, z + 3.2, m, h=0.3)
    window_band("CtrlWin", -4.2, -2.4, 0.0, z + 2.0, 0.8, m, 2)
    _roll_door(-1.5, 0.0, z, 1.4, 2.2, m)
    box("CtrlMark", (-2.6, -0.03, z + 2.85), (3.6, 0.02, 0.25), m["team"])
    for k in range(2):
        ac_unit(f"AC{k}", (-3.6 + k * 2.0, 4.6, z + 2.0), m, facing=1)
    # the big dish on an azimuth platform (moving part 'Radar', turns around Z)
    dx, dy = 1.8, -1.0
    cylinder("DishBase", (dx, dy, z + 0.5), 2.2, 1.0, m["concrete"], vertices=28)
    cylinder("DishBaseRing", (dx, dy, z + 1.05), 1.7, 0.1, m["steel_dark"], vertices=28)
    radar = cylinder("Radar", (dx, dy, z + 1.35), 1.4, 0.5, m["cladding"], vertices=24)
    parts = []
    for sx in (-1, 1):
        parts.append(plate(f"Yoke{sx}", (dx + sx * 1.0, dy, z + 2.6), (0.3, 0.7, 2.2), m["white"], 0.03))
    tilt = math.radians(35)
    c = (dx, dy, z + 3.6)
    parts.append(dish("RadarDish", c, 2.8, 0.8, m["white"], tilt=(tilt, 0, 0)))
    parts.append(tube("DishHub", (dx, dy, z + 3.2), (dx, dy - 0.3, z + 3.75), 0.45, m["steel"], vertices=16))
    # feed tripod and the glowing emitter at the focus
    from mathutils import Vector, Euler
    def tilted(p):
        v = Vector(p) - Vector(c)
        v.rotate(Euler((tilt, 0, 0)))
        return tuple(v + Vector(c))
    focus = tilted((dx, dy, z + 3.6 + 2.6))
    for k in range(3):
        a = k * 2 * math.pi / 3 + 0.5
        foot = tilted((dx + math.cos(a) * 2.4, dy + math.sin(a) * 2.4, z + 3.6 + 0.6))
        parts.append(tube(f"Feed{k}", foot, focus, 0.05, m["steel"], vertices=6))
    parts.append(sphere("RadarTip", focus, 0.3, m["light"], segments=12))
    for p in parts:
        parent(p, radar)
    # mast, cable trays, transformer, fence
    cylinder("Mast", (-3.8, -3.8, z + 4.0), 0.1, 8.0, m["steel"], vertices=6)
    sphere("MastLight", (-3.8, -3.8, z + 8.1), 0.14, m["amber"], segments=8)
    tube("CableTray", (-0.6, 1.0, z + 0.3), (dx - 1.6, dy + 0.6, z + 0.3), 0.12, m["steel_dark"], vertices=6)
    plate("Transformer", (-3.0, -2.5, z + 0.7), (1.4, 1.0, 1.4), m["cladding_dark"], 0.02)
    railing("Fence", [(-4.8, -4.8, z), (4.8, -4.8, z), (4.8, 4.8, z)], 1.6, m["steel"], post_every=1.6)
    empty("Exit", (-1.5, -1.2, 0))
    finalize(keep=("Radar",))
