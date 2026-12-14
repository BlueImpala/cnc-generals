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
from hq_kit import (turn, side_prism, top_prism, plate, tube, bolts, grille, loop_band, road_wheel, sprocket, finish,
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
        road_wheel(f"Wheel{i}{s}", (x, y, WHEEL_Z), WHEEL_R, TRACK_W * 0.72, m)
    sprocket(f"Wheel6{s}", (x, SPROCKET[0], SPROCKET[1]), SPROCKET[2], TRACK_W * 0.7, m)
    road_wheel(f"Wheel7{s}", (x, IDLER[0], IDLER[1]), IDLER[2], TRACK_W * 0.6, m, bolts_n=6)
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
    tip = root - 4.4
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
    cylinder("FlagPole", (-6.6, -5.6, z + 3.5), 0.05, 7.0, m["steel"], vertices=8)
    flag = box("Flag", (-6.6, -6.05, z + 6.6), (0.03, 0.9, 0.55), m["team"])
    pivot(flag, (-6.6, -5.6, z + 6.6))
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
