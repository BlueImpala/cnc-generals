#!/usr/bin/env python3
"""Write the campaign missions (Module 30): data/missions/<faction>_<n>.json and data/campaigns/<faction>.json.

Each faction's campaign is six missions built from six shapes (recon raid, hold the line, foothold, rescue,
counter-offensive, final battle), filled in with that faction's units, its enemies, a map and its own story.
The JSON files are what the game reads; edit them by hand or change this script and run it again:
    python3 tools/campaign/make_missions.py
Areas are [x, z] points on the map. tests/test_campaign.gd checks that every area is on walkable ground.
"""
import json
import os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
MAPS = {}
for name in ("desert_crossing", "canyon_pass", "four_corners", "frozen_valley"):
    with open(os.path.join(ROOT, "data", "maps", name + ".json")) as f:
        MAPS[name] = json.load(f)

ROLES = {
    "alliance": {"inf": "al_marine", "at": "al_missile_trooper", "tank": "al_hunter_tank", "arty": "al_rocket_artillery",
                 "fast": "al_hunter_tank", "hq": "al_hq", "power": "al_power_plant", "barracks": "al_barracks",
                 "refinery": "al_refinery", "factory": "al_war_factory", "defense": "al_missile_turret",
                 "builder": "al_builder", "truck": "al_oil_truck", "air": "al_attack_helicopter", "helipad": "al_helipad"},
    "federation": {"inf": "fd_conscript", "at": "fd_flame_trooper", "tank": "fd_heavy_tank", "arty": "fd_siege_tank",
                   "fast": "fd_flak_truck", "hq": "fd_hq", "power": "fd_power_plant", "barracks": "fd_barracks",
                   "refinery": "fd_refinery", "factory": "fd_war_factory", "defense": "fd_bunker",
                   "builder": "fd_builder", "truck": "fd_oil_truck"},
    "rebels": {"inf": "rb_militia", "at": "rb_rpg_team", "tank": "rb_quad_cannon", "arty": "rb_quad_cannon",
               "fast": "rb_technical", "hq": "rb_hq", "power": None, "barracks": "rb_barracks",
               "refinery": "rb_refinery", "factory": "rb_war_factory", "defense": "rb_rocket_nest",
                "builder": "rb_builder", "truck": "rb_oil_truck"},
}
# Rebel units are cheaper and weaker one for one, so Rebel forces in the missions without a base are bigger.
SCALE = {"alliance": 1.0, "federation": 1.0, "rebels": 1.5}
NAMES = {"alliance": "Alliance", "federation": "Federation", "rebels": "Rebels"}
COLORS = {"alliance": "Blue", "federation": "Red", "rebels": "Yellow"}


with open(os.path.join(os.path.dirname(__file__), "walkable.json")) as f:
    WALK = json.load(f)        # written by dump_walkable.gd


def _walkable(grid, x, z):
    i = round((x - grid["origin"][0]) / grid["step"])
    j = round((z - grid["origin"][1]) / grid["step"])
    rows = grid["rows"]
    return 0 <= j < len(rows) and 0 <= i < len(rows[j]) and rows[j][i] == "1"


def snap(map_id, p, clear):
    """The nearest point to p with open ground all around it (clear metres)."""
    grid = WALK[map_id]
    st = grid["step"]
    o = grid["origin"]
    p = [o[0] + round((p[0] - o[0]) / st) * st, o[1] + round((p[1] - o[1]) / st) * st]   # onto the grid
    def ok(x, z):
        r = int(clear / st)
        return all(_walkable(grid, x + i * st, z + j * st) for i in range(-r, r + 1) for j in range(-r, r + 1)
                   if i * i + j * j <= r * r)
    for ring in range(0, 40):
        best = None
        for i in range(-ring, ring + 1):
            for j in range(-ring, ring + 1):
                if max(abs(i), abs(j)) != ring:
                    continue
                x, z = p[0] + i * st, p[1] + j * st
                if ok(x, z) and (best is None or i * i + j * j < best[0]):
                    best = (i * i + j * j, [round(x), round(z)])
        if best:
            return best[1]
    raise SystemExit("no open ground near %s on %s" % (p, map_id))


def scale_forces(d, f):
    """Give player 0's starting units and reinforcements its faction's SCALE (Rebels also bring RPG teams)."""
    k = SCALE[f]
    if k == 1.0:
        return
    first = next(e for e in d["start"]["units"] if e["player"] == 0)
    d["start"]["units"].insert(1, {"player": 0, "id": ROLES[f]["at"], "at": first["at"], "count": 3,
                                   **({"tag": first["tag"]} if "tag" in first else {})})
    for e in d["start"].get("units", []):
        if e["player"] == 0:
            e["count"] = round(e.get("count", 1) * k)
    for t in d["triggers"]:
        for a in t.get("do", []):
            sp = a.get("spawn")
            if sp and sp["player"] == 0 and len(sp["units"]) > 1:
                sp["units"] = sp["units"] + sp["units"][: round(len(sp["units"]) * (k - 1))]


def settle(d):
    """Move every area and every starting position onto open ground."""
    for a in d["areas"].values():
        a["center"] = snap(d["map"], a["center"], 6)
    for kind, clear in (("buildings", 7), ("units", 4)):
        for e in d["start"].get(kind, []):
            if isinstance(e["at"], list):
                e["at"] = snap(d["map"], e["at"], clear)


def lerp(a, b, t):
    return [round(a[0] + (b[0] - a[0]) * t), round(a[1] + (b[1] - a[1]) * t)]


def side(a, b, t, off):
    """A point t of the way from a to b, moved `off` metres to the side."""
    p = lerp(a, b, t)
    dx, dz = b[0] - a[0], b[1] - a[1]
    n = (dx * dx + dz * dz) ** 0.5
    return [round(p[0] - dz / n * off), round(p[1] + dx / n * off)]


def player(faction, kind, team, start, money=0, **extra):
    d = {"name": NAMES[faction], "faction": faction, "team": team, "kind": kind, "start": start, "money": money,
         "color": COLORS[faction]}
    d.update(extra)
    return d


def say(speaker, text, seconds=6):
    return {"say": {"speaker": speaker, "text": text, "seconds": seconds}}


def obj(i, state="active"):
    return {"objective": {"id": i, "state": state}}


def tech_list(f, keys):
    return [ROLES[f][k] for k in keys if ROLES[f].get(k)]


# ------------------------------------------------------------------ the six mission shapes

def recon(s):
    """No base: reach a lookout, reinforcements land, destroy the enemy outpost while a counter-attack comes."""
    me, foe = ROLES[s["f"]], ROLES[s["e"]]
    m = MAPS[s["map"]]
    a, b = m["start_positions"][0], m["start_positions"][1]
    return {
        "map": s["map"],
        "players": [player(s["f"], "human", 0, 0), player(s["e"], "scripted", 1, 1)],
        "areas": {"landing": {"center": lerp(a, b, 0.0), "radius": 12}, "ridge": {"center": lerp(a, b, 0.42), "radius": 14},
                  "drop": {"center": lerp(a, b, 0.08), "radius": 8}, "outpost": {"center": lerp(a, b, 0.86), "radius": 22},
                  "north": {"center": side(a, b, 0.95, 18), "radius": 8}},
        "start": {"units": [
            {"player": 0, "id": me["inf"], "at": "landing", "count": 5, "tag": "party"},
            {"player": 0, "id": me["tank"], "at": lerp(a, b, 0.04), "count": 2, "tag": "tanks"},
            {"player": 1, "id": foe["inf"], "at": lerp(a, b, 0.78), "count": 4, "tag": "guards"},
            {"player": 1, "id": foe["at"], "at": lerp(a, b, 0.8), "count": 2, "tag": "guards"}],
            "buildings": [{"player": 1, "id": foe["barracks"], "at": lerp(a, b, 0.92), "yaw": 45, "tag": "target"},
                          {"player": 1, "id": foe["defense"], "at": side(a, b, 0.84, 8), "yaw": 225, "tag": "outpost"}]},
        "objectives": [{"id": "ridge", "text": s["t_ridge"], "auto": {"move": "ridge", "tag": "party"}},
                       {"id": "target", "text": s["t_target"], "auto": {"attack": "target"}},
                       {"id": "tanks", "text": "Keep both tanks alive", "primary": False}],
        "triggers": [
            {"id": "intro", "when": {"time": 1}, "do": [say(s["boss"], s["l_intro"]), obj("ridge"), obj("tanks")]},
            {"id": "at_ridge", "when": {"all": [{"fired": "intro"}, {"in_area": {"player": 0, "area": "ridge"}}]},
             "do": [obj("ridge", "done"),
                    {"spawn": {"player": 0, "units": [me["tank"], me["tank"], me["at"], me["at"], me["inf"], me["inf"]], "at": "drop", "tag": "reinforcements"}},
                    say(s["boss"], s["l_reinforce"]), obj("target")]},
            {"id": "counter", "when": {"after": ["at_ridge", 25]},
             "do": [{"spawn": {"player": 1, "units": [foe["inf"], foe["inf"], foe["inf"], foe["tank"]], "at": "north", "tag": "counter"}},
                    {"order": {"player": 1, "tag": "counter", "type": "attack_move", "to": "ridge"}},
                    say(s["scout"], s["l_counter"])]},
            {"id": "tank_lost", "when": {"lost": ["tanks", 1]}, "do": [obj("tanks", "failed")]},
            {"id": "won", "when": {"destroyed": "target"},
             "do": [obj("target", "done"), {"objective": {"id": "tanks", "state": "done"}}, say(s["boss"], s["l_won"]), {"victory": {}}]},
            {"id": "lost", "when": {"all": [{"fired": "intro"}, {"units": {"player": 0, "at_most": 0}}]},
             "do": [say(s["boss"], s["l_lost"]), {"defeat": {}}]},
        ],
    }


def hold(s):
    """No base: guard a depot for four minutes against waves from the enemy's side of the map."""
    me, foe = ROLES[s["f"]], ROLES[s["e"]]
    m = MAPS[s["map"]]
    a, b = m["start_positions"][0], m["start_positions"][1]
    depot = lerp(a, b, 0.3)
    waves = [[foe["inf"]] * 4 + [foe["at"]] * 2,
             [foe["inf"]] * 4 + [foe["tank"]],
             [foe["tank"], foe["tank"], foe["at"], foe["at"], foe["inf"], foe["inf"]],
             [foe["arty"], foe["tank"], foe["tank"], foe["inf"], foe["inf"], foe["inf"], foe["inf"]]]
    triggers = [{"id": "intro", "when": {"time": 1}, "do": [say(s["boss"], s["l_intro"]), obj("depot"), obj("guns")]}]
    for i, w in enumerate(waves):
        entry = "east" if i % 2 == 0 else "west"
        triggers.append({"id": "wave%d" % i, "when": {"time": 30 + i * 55},
                         "do": [{"spawn": {"player": 1, "units": w, "at": entry, "tag": "wave%d" % i}},
                                {"order": {"player": 1, "tag": "wave%d" % i, "type": "attack_move", "to": "depot"}}]
                         + ([say(s["scout"], s["l_wave"])] if i in (0, 2) else [])})
    triggers += [
        {"id": "help", "when": {"time": 120},
         "do": [{"spawn": {"player": 0, "units": [me["tank"], me["tank"], me["at"], me["at"]], "at": "rear", "tag": "help"}},
                say(s["boss"], s["l_help"])]},
        {"id": "guns_lost", "when": {"lost": ["guns", 2]}, "do": [obj("guns", "failed")]},
        {"id": "won", "when": {"all": [{"time": 270}, {"not": {"destroyed": "depot"}}]},
         "do": [obj("depot", "done"), {"objective": {"id": "guns", "state": "done"}}, say(s["boss"], s["l_won"]), {"victory": {}}]},
        {"id": "lost", "when": {"destroyed": "depot"}, "do": [obj("depot", "failed"), say(s["boss"], s["l_lost"]), {"defeat": {}}]},
    ]
    depot_building = me["refinery"]
    return {
        "map": s["map"],
        "players": [player(s["f"], "human", 0, 0), player(s["e"], "scripted", 1, 1)],
        "areas": {"depot": {"center": depot, "radius": 18}, "rear": {"center": lerp(a, b, 0.05), "radius": 8},
                  "east": {"center": side(a, b, 0.9, 25), "radius": 8}, "west": {"center": side(a, b, 0.9, -25), "radius": 8}},
        "start": {"units": [
            {"player": 0, "id": me["inf"], "at": side(a, b, 0.36, 6), "count": 6, "tag": "garrison"},
            {"player": 0, "id": me["at"], "at": side(a, b, 0.36, -6), "count": 4, "tag": "garrison"},
            {"player": 0, "id": me["tank"], "at": lerp(a, b, 0.24), "count": 3, "tag": "garrison"}],
            "buildings": [{"player": 0, "id": depot_building, "at": depot, "yaw": 45, "tag": "depot"},
                          {"player": 0, "id": me["defense"], "at": side(a, b, 0.42, 12), "yaw": 45, "tag": "guns"},
                          {"player": 0, "id": me["defense"], "at": side(a, b, 0.42, -12), "yaw": 45, "tag": "guns"}]
            + ([{"player": 0, "id": me["power"], "at": lerp(a, b, 0.18), "yaw": 45}] if me["power"] else [])},
        "objectives": [{"id": "depot", "text": s["t_depot"], "auto": {"hold": "depot"}},
                       {"id": "guns", "text": "Don't lose both defences", "primary": False}],
        "triggers": triggers,
    }


def foothold(s):
    """A base with only the early buildings: build a barracks, then wipe out the enemy outpost and its raiders."""
    me, foe = ROLES[s["f"]], ROLES[s["e"]]
    m = MAPS[s["map"]]
    a, b = m["start_positions"][0], m["start_positions"][1]
    tech = tech_list(s["f"], ["hq", "power", "barracks", "refinery", "defense", "builder", "truck", "inf", "at"])
    return {
        "map": s["map"],
        "players": [player(s["f"], "human", 0, 0, 6000, base=True, tech=tech), player(s["e"], "scripted", 1, 1, 0)],
        "areas": {"camp": {"center": lerp(a, b, 0.85), "radius": 24}, "base": {"center": a, "radius": 30},
                  "raid": {"center": side(a, b, 0.75, 20), "radius": 8}},
        "start": {"units": [
            {"player": 0, "id": me["inf"], "at": lerp(a, b, 0.12), "count": 4},
            {"player": 1, "id": foe["inf"], "at": lerp(a, b, 0.8), "count": 6, "tag": "camp_guard"},
            {"player": 1, "id": foe["at"], "at": side(a, b, 0.84, 8), "count": 3, "tag": "camp_guard"}],
            "buildings": [{"player": 1, "id": foe["barracks"], "at": lerp(a, b, 0.92), "yaw": 225, "tag": "camp"},
                          {"player": 1, "id": foe["defense"], "at": side(a, b, 0.82, -9), "yaw": 225, "tag": "camp"},
                          {"player": 1, "id": foe["defense"], "at": side(a, b, 0.82, 9), "yaw": 225, "tag": "camp"}]},
        "objectives": [{"id": "barracks", "text": s["t_barracks"]},
                       {"id": "camp", "text": s["t_camp"], "auto": {"attack": "camp"}},
                       {"id": "hq", "text": "Don't lose the HQ", "primary": False}],
        "triggers": [
            {"id": "intro", "when": {"time": 1}, "do": [say(s["boss"], s["l_intro"], 8), obj("barracks"), obj("hq")]},
            {"id": "has_barracks", "when": {"built": {"player": 0, "id": me["barracks"]}},
             "do": [obj("barracks", "done"), say(s["boss"], s["l_built"]), obj("camp")]},
            {"id": "raid1", "when": {"time": 150},
             "do": [{"spawn": {"player": 1, "units": [foe["inf"]] * 4, "at": "raid", "tag": "raid1"}},
                    {"order": {"player": 1, "tag": "raid1", "type": "attack_move", "to": "base"}}, say(s["scout"], s["l_raid"])]},
            {"id": "raid2", "when": {"time": 300},
             "do": [{"spawn": {"player": 1, "units": [foe["inf"]] * 4 + [foe["at"]] * 2, "at": "raid", "tag": "raid2"}},
                    {"order": {"player": 1, "tag": "raid2", "type": "attack_move", "to": "base"}}, say(s["scout"], s["l_raid"])]},
            {"id": "hq_lost", "when": {"all": [{"fired": "intro"}, {"not": {"built": {"player": 0, "id": me["hq"]}}}]}, "do": [obj("hq", "failed")]},
            {"id": "won", "when": {"destroyed": "camp"},
             "do": [obj("camp", "done"), {"objective": {"id": "hq", "state": "done"}}, say(s["boss"], s["l_won"]), {"victory": {}}]},
            {"id": "lost", "when": {"all": [{"units": {"player": 0, "at_most": 0}}, {"buildings": {"player": 0, "at_most": 0}}]},
             "do": [say(s["boss"], s["l_lost"]), {"defeat": {}}]},
        ],
    }


def rescue(s):
    """No base: break into a camp, free the prisoners and bring them back to the pick-up point."""
    me, foe = ROLES[s["f"]], ROLES[s["e"]]
    m = MAPS[s["map"]]
    a, b = m["start_positions"][0], m["start_positions"][1]
    camp = side(a, b, 0.72, 20)
    return {
        "map": s["map"],
        "players": [player(s["f"], "human", 0, 0), player(s["e"], "scripted", 1, 1)],
        "areas": {"pickup": {"center": lerp(a, b, 0.0), "radius": 14}, "camp": {"center": camp, "radius": 14},
                  "patrol_a": {"center": lerp(a, b, 0.5), "radius": 10}, "patrol_b": {"center": side(a, b, 0.6, -25), "radius": 10},
                  "gate": {"center": lerp(a, b, 0.95), "radius": 8}},
        "start": {"units": [
            {"player": 0, "id": me["inf"], "at": "pickup", "count": 6, "tag": "team"},
            {"player": 0, "id": me["at"], "at": lerp(a, b, 0.06), "count": 3, "tag": "team"},
            {"player": 0, "id": me["fast"], "at": lerp(a, b, 0.1), "count": 2, "tag": "team"},
            {"player": 1, "id": foe["inf"], "at": side(a, b, 0.5, 6), "count": 4, "tag": "patrol"},
            {"player": 1, "id": foe["inf"], "at": camp, "count": 4, "tag": "jailers"},
            {"player": 1, "id": foe["at"], "at": side(a, b, 0.68, 14), "count": 2, "tag": "jailers"}],
            "buildings": [{"player": 1, "id": foe["defense"], "at": side(a, b, 0.66, 28), "yaw": 225, "tag": "camp_gun"}]},
        "objectives": [{"id": "camp", "text": s["t_camp"], "auto": {"move": "camp"}},
                       {"id": "out", "text": s["t_out"], "auto": {"move": "pickup"}},
                       {"id": "all", "text": "Bring every prisoner home", "primary": False}],
        "triggers": [
            {"id": "intro", "when": {"time": 1}, "do": [say(s["boss"], s["l_intro"], 8), obj("camp"), obj("all")]},
            {"id": "patrol", "when": {"time": 40}, "repeat": False,
             "do": [{"order": {"player": 1, "tag": "patrol", "type": "attack_move", "to": "patrol_b"}}]},
            {"id": "freed", "when": {"all": [{"in_area": {"player": 0, "area": "camp", "count": 3}},
                                             {"not": {"in_area": {"player": 1, "area": "camp", "count": 2}}}]},
             "do": [obj("camp", "done"),
                    {"spawn": {"player": 0, "units": [me["inf"]] * 4, "at": "camp", "tag": "prisoners", "spacing": 3}},
                    say(s["prisoner"], s["l_freed"]), obj("out")]},
            {"id": "chase", "when": {"after": ["freed", 15]},
             "do": [{"spawn": {"player": 1, "units": [foe["inf"]] * 4 + [foe["tank"]], "at": "gate", "tag": "chasers"}},
                    {"order": {"player": 1, "tag": "chasers", "type": "attack_move", "to": "pickup"}},
                    say(s["scout"], s["l_chase"])]},
            {"id": "one_lost", "when": {"lost": ["prisoners", 1]}, "do": [obj("all", "failed")]},
            {"id": "won", "when": {"all": [{"fired": "freed"}, {"in_area": {"player": 0, "area": "pickup", "tag": "prisoners", "count": 2}}]},
             "do": [obj("out", "done"), {"objective": {"id": "all", "state": "done"}}, say(s["boss"], s["l_won"]), {"victory": {}}]},
            {"id": "lost", "when": {"any": [{"lost": ["prisoners", 3]},
                                            {"all": [{"fired": "intro"}, {"units": {"player": 0, "at_most": 0}}]}]},
             "do": [say(s["boss"], s["l_lost"]), {"defeat": {}}]},
        ],
    }


def offensive(s):
    """Full bases: the enemy is a computer player. Destroy every enemy building."""
    me = ROLES[s["f"]]
    return {
        "map": s["map"],
        "players": [player(s["f"], "human", 0, 0, 8000, base=True), player(s["e"], "ai", 1, 1, 4000, base=True, difficulty=s.get("ai", "easy"))],
        "areas": {"home": {"center": MAPS[s["map"]]["start_positions"][0], "radius": 30}},
        "start": {"units": [{"player": 0, "id": me["tank"], "at": lerp(MAPS[s["map"]]["start_positions"][0], [0, 0], 0.2), "count": 2},
                            {"player": 0, "id": me["inf"], "at": lerp(MAPS[s["map"]]["start_positions"][0], [0, 0], 0.15), "count": 4}]},
        "objectives": [{"id": "base", "text": s["t_base"], "auto": {"attack": "base_1"}},
                       {"id": "fast", "text": "Win within 20 minutes", "primary": False}],
        "triggers": [
            {"id": "intro", "when": {"time": 1}, "do": [say(s["boss"], s["l_intro"], 8), obj("base"), obj("fast")]},
            {"id": "help", "when": {"time": 360},
             "do": [{"spawn": {"player": 0, "units": [me["tank"]] * 3 + [me["at"]] * 2, "at": "home", "tag": "help"}},
                    {"money": {"player": 0, "amount": 2000}}, say(s["boss"], s["l_help"])]},
            {"id": "slow", "when": {"time": 1200}, "do": [obj("fast", "failed")]},
            {"id": "won", "when": {"all": [{"fired": "intro"}, {"buildings": {"player": 1, "at_most": 0}}]},
             "do": [obj("base", "done"), {"objective": {"id": "fast", "state": "done"}}, say(s["boss"], s["l_won"]), {"victory": {}}]},
            {"id": "lost", "when": {"all": [{"fired": "intro"}, {"buildings": {"player": 0, "at_most": 0}}]},
             "do": [say(s["boss"], s["l_lost"]), {"defeat": {}}]},
        ],
    }


def final(s):
    """Four corners: you and an allied computer player against both other factions."""
    me = ROLES[s["f"]]
    e1, e2 = s["e"], s["e2"]
    starts = MAPS[s["map"]]["start_positions"]
    return {
        "map": s["map"],
        "players": [player(s["f"], "human", 0, 0, 10000, base=True),
                    dict(player(s["f"], "ai", 0, 1, 10000, base=True, difficulty="normal"), name=s["ally"], color="Green"),
                    player(e1, "ai", 1, 2, 6000, base=True, difficulty="normal"),
                    player(e2, "ai", 1, 3, 6000, base=True, difficulty="easy")],     # (3 is your neighbour)
        "areas": {"home": {"center": starts[0], "radius": 30}, "ally": {"center": starts[1], "radius": 30}},
        "start": {"units": [{"player": 0, "id": me["tank"], "at": lerp(starts[0], [0, 0], 0.2), "count": 3},
                            {"player": 0, "id": me["at"], "at": lerp(starts[0], [0, 0], 0.15), "count": 4}]},
        "objectives": [{"id": "e1", "text": s["t_e1"], "auto": {"attack": "base_2"}},
                       {"id": "e2", "text": s["t_e2"], "auto": {"attack": "base_3"}},
                       {"id": "ally", "text": "Keep %s in the fight" % s["ally"], "primary": False}],
        "triggers": [
            {"id": "intro", "when": {"time": 1}, "do": [say(s["boss"], s["l_intro"], 8), obj("e1"), obj("e2"), obj("ally")]},
            {"id": "ally_says", "when": {"time": 20}, "do": [say(s["ally"], s["l_ally"])]},
            # a supply convoy for your side every 3 minutes, so a long war of attrition still ends
            {"id": "supply", "repeat": True,
             "when": {"any": [{"all": [{"time": 180}, {"not": {"fired": "supply"}}]}, {"after": ["supply", 180]}]},
             "do": [{"money": {"player": 0, "amount": 2000}}, {"money": {"player": 1, "amount": 2000}}]},
            {"id": "supply_says", "when": {"fired": "supply"}, "do": [say(s["boss"], "Supply convoy in: $2000 every three minutes.")]},
            {"id": "e1_down", "when": {"all": [{"fired": "intro"}, {"buildings": {"player": 2, "at_most": 0}}]},
             "do": [obj("e1", "done"), say(s["boss"], s["l_e1"])]},
            {"id": "e2_down", "when": {"all": [{"fired": "intro"}, {"buildings": {"player": 3, "at_most": 0}}]},
             "do": [obj("e2", "done"), say(s["boss"], s["l_e2"])]},
            {"id": "ally_lost", "when": {"all": [{"fired": "intro"}, {"buildings": {"player": 1, "at_most": 0}}]},
             "do": [obj("ally", "failed")]},
            {"id": "won", "when": {"all": [{"fired": "e1_down"}, {"fired": "e2_down"}]},
             "do": [{"objective": {"id": "ally", "state": "done"}}, say(s["boss"], s["l_won"], 8), {"victory": {}}]},
            {"id": "lost", "when": {"all": [{"fired": "intro"}, {"buildings": {"player": 0, "at_most": 0}}]},
             "do": [say(s["boss"], s["l_lost"]), {"defeat": {}}]},
        ],
    }


SHAPES = [recon, hold, foothold, rescue, offensive, final]

# ------------------------------------------------------------------ the three campaigns

CAMPAIGNS = {
    "alliance": {
        "name": "Operation Iron Dawn",
        "description": "The Alliance lands to stop a Federation build-up in the desert, and finds the Rebels waiting too.",
        "boss": "Colonel Reyes", "scout": "Scout", "prisoner": "Lieutenant Park", "ally": "Task Force Echo",
        "missions": [
            {"name": "Landfall", "map": "canyon_pass", "e": "federation",
             "briefing": "Commander, we have landed at the mouth of Canyon Pass. A Federation outpost watches the road. Take the scouting party to the lookout, call in the armour and wipe out the outpost.",
             "t_ridge": "Reach the lookout halfway up the pass", "t_target": "Destroy the Federation barracks",
             "l_intro": "Move out. The lookout is up the pass.", "l_reinforce": "Armour is landing behind you. Hit that barracks.",
             "l_counter": "Federation column coming down the road!", "l_won": "The pass is ours. Well done.", "l_lost": "We've lost the whole party. Pull back."},
            {"name": "Hold the Depot", "map": "desert_crossing", "e": "federation",
             "briefing": "Our fuel depot on the desert road keeps the whole landing going. The Federation knows it. Hold it for four and a half minutes until the convoy is through.",
             "t_depot": "Keep the fuel depot standing for 4½ minutes",
             "l_intro": "Dig in. They'll come from both sides of the road.", "l_wave": "Enemy wave inbound!",
             "l_help": "Two more tanks coming up behind you.", "l_won": "The convoy is through. Good work.", "l_lost": "The depot is gone. Fall back."},
            {"name": "Foothold", "map": "canyon_pass", "e": "federation",
             "briefing": "Time to build a proper base. Only the basics have made it ashore: put up a barracks, train infantry and clear the Federation camp at the far end of the pass.",
             "t_barracks": "Build a barracks", "t_camp": "Destroy the Federation camp",
             "l_intro": "Builders first, Commander. Power, then a barracks.", "l_built": "Barracks up. Now clear that camp.",
             "l_raid": "Raiders heading for the base!", "l_won": "The camp is cleared. We have our foothold.", "l_lost": "The base is lost."},
            {"name": "No One Left Behind", "map": "desert_crossing", "e": "federation",
             "briefing": "A recon team was captured near the dunes. They're held in a camp east of the road. Get in, free them and bring them back to the landing zone.",
             "t_camp": "Free the prisoners in the camp", "t_out": "Bring the prisoners back to the landing zone",
             "l_intro": "Quietly. There's a patrol on the road.", "l_freed": "About time! Get us out of here.",
             "l_chase": "Trucks at the gate. They're coming after you!", "l_won": "Everyone's home. Outstanding.", "l_lost": "We've lost them. Abort."},
            {"name": "Desert Storm Front", "map": "desert_crossing", "e": "federation", "ai": "easy",
             "briefing": "The Federation has built a full base across the desert. We have ours. Destroy every building they have.",
             "t_base": "Destroy every Federation building",
             "l_intro": "Build up, then go. They won't wait for us.", "l_help": "Reinforcements and funds have arrived.",
             "l_won": "The Federation is out of the desert.", "l_lost": "Our base has fallen."},
            {"name": "Four Corners", "map": "four_corners", "e": "federation", "e2": "rebels",
             "briefing": "The Federation and the Rebels have joined forces. Task Force Echo holds the north-east corner with us. Destroy both enemy bases.",
             "t_e1": "Destroy the Federation base", "t_e2": "Destroy the Rebel base",
             "l_intro": "This is it. Two bases, two enemies.", "l_ally": "Echo here. We'll cover your flank.",
             "l_e1": "The Federation base is down!", "l_e2": "The Rebel base is down!",
             "l_won": "Both bases destroyed. The war in the desert is over. Well done, Commander.", "l_lost": "We've been overrun."},
        ],
    },
    "federation": {
        "name": "The Red Line",
        "description": "The Federation pushes into the frozen north to crush the Rebel cells, then turns on the Alliance.",
        "boss": "General Orlov", "scout": "Lookout", "prisoner": "Captain Ilyin", "ally": "Northern Army",
        "missions": [
            {"name": "Cold Start", "map": "frozen_valley", "e": "rebels",
             "briefing": "Rebel fighters hold the valley road. March to the ridge, wait for the tanks and burn out their barracks.",
             "t_ridge": "Reach the ridge in the valley", "t_target": "Destroy the Rebel barracks",
             "l_intro": "Forward, comrades. To the ridge.", "l_reinforce": "Tanks are here. Burn the barracks.",
             "l_counter": "Rebel fighters on the road!", "l_won": "The road is clear.", "l_lost": "The whole squad is lost."},
            {"name": "The Refinery", "map": "canyon_pass", "e": "rebels",
             "briefing": "The canyon refinery feeds our army. Rebel bands will try to burn it. Hold for four and a half minutes until the garrison arrives.",
             "t_depot": "Keep the refinery standing for 4½ minutes",
             "l_intro": "No one gets near the refinery.", "l_wave": "Rebels coming in!",
             "l_help": "Tanks sent to you.", "l_won": "The garrison is here. Well held.", "l_lost": "The refinery burns. Retreat."},
            {"name": "Iron Roots", "map": "frozen_valley", "e": "rebels",
             "briefing": "Build a base in the valley. Only the early buildings can be brought up the road. Build a barracks and destroy the Rebel camp.",
             "t_barracks": "Build a barracks", "t_camp": "Destroy the Rebel camp",
             "l_intro": "Power, then a barracks, Commander.", "l_built": "The barracks is ready. Destroy the camp.",
             "l_raid": "Rebel raiders near the base!", "l_won": "The camp is gone.", "l_lost": "The base is lost."},
            {"name": "Behind the Lines", "map": "canyon_pass", "e": "alliance",
             "briefing": "The Alliance has landed and captured one of our officers. Get to their camp, free him and bring him home.",
             "t_camp": "Free the prisoners in the Alliance camp", "t_out": "Bring the prisoners back to our lines",
             "l_intro": "Stay off the road. Alliance patrols.", "l_freed": "Comrades! Let's go home.",
             "l_chase": "Alliance tanks behind you!", "l_won": "Captain Ilyin is home. Good.", "l_lost": "The rescue has failed."},
            {"name": "Hammer", "map": "desert_crossing", "e": "alliance", "ai": "easy",
             "briefing": "The Alliance has a base in the desert. Destroy every building they have.",
             "t_base": "Destroy every Alliance building",
             "l_intro": "Build your army and crush them.", "l_help": "More tanks and money for you.",
             "l_won": "The Alliance base is ash.", "l_lost": "We have lost the base."},
            {"name": "The Red Line", "map": "four_corners", "e": "alliance", "e2": "rebels",
             "briefing": "The Alliance and the Rebels hold two corners. The Northern Army fights at our side. Destroy both bases.",
             "t_e1": "Destroy the Alliance base", "t_e2": "Destroy the Rebel base",
             "l_intro": "Here we draw the red line.", "l_ally": "Northern Army ready. Forward!",
             "l_e1": "The Alliance base is destroyed!", "l_e2": "The Rebel base is destroyed!",
             "l_won": "Both enemies are broken. The Federation stands.", "l_lost": "We are beaten."},
        ],
    },
    "rebels": {
        "name": "Sand and Fire",
        "description": "Rebel cells rise against the Alliance occupation, and then against the Federation that wants their oil.",
        "boss": "Zara", "scout": "Lookout", "prisoner": "Old Karim", "ally": "The Hill Cell",
        "missions": [
            {"name": "First Shots", "map": "desert_crossing", "e": "alliance",
             "briefing": "The Alliance has put an outpost on our road. Gather at the dunes, wait for the trucks and burn it.",
             "t_ridge": "Gather at the dunes", "t_target": "Destroy the Alliance barracks",
             "l_intro": "To the dunes. Quiet.", "l_reinforce": "The trucks are here. Burn it!",
             "l_counter": "Alliance soldiers on the road!", "l_won": "They will remember this.", "l_lost": "Everyone is gone..."},
            {"name": "The Well", "map": "canyon_pass", "e": "alliance",
             "briefing": "Our oil well keeps the cells alive. The Alliance is coming for it. Hold for four and a half minutes until our fighters arrive.",
             "t_depot": "Keep the refinery standing for 4½ minutes",
             "l_intro": "Hold them at the well.", "l_wave": "Here they come!",
             "l_help": "More fighters from the hills!", "l_won": "The well is ours.", "l_lost": "The well is burning."},
            {"name": "A Base in the Sand", "map": "desert_crossing", "e": "alliance",
             "briefing": "We need a real base. Build a barracks with what we have and destroy the Alliance camp to the east.",
             "t_barracks": "Build a barracks", "t_camp": "Destroy the Alliance camp",
             "l_intro": "Build, then fight.", "l_built": "The barracks is up. Go!",
             "l_raid": "Alliance raid on the base!", "l_won": "The camp is ours.", "l_lost": "The base is lost."},
            {"name": "Free Karim", "map": "frozen_valley", "e": "federation",
             "briefing": "The Federation has taken Old Karim. He is held in a camp in the valley. Free him and bring him home.",
             "t_camp": "Free the prisoners in the Federation camp", "t_out": "Bring them back to the start",
             "l_intro": "Move fast. They have patrols.", "l_freed": "You came for me! Let's go.",
             "l_chase": "Federation tanks behind you!", "l_won": "Karim is home.", "l_lost": "We lost them."},
            {"name": "Oil and Blood", "map": "canyon_pass", "e": "federation", "ai": "easy",
             "briefing": "The Federation has a base in the canyon to take our oil. Destroy every building.",
             "t_base": "Destroy every Federation building",
             "l_intro": "Take everything they have.", "l_help": "The cells sent fighters and money.",
             "l_won": "The canyon is free.", "l_lost": "Our base is lost."},
            {"name": "Sand and Fire", "map": "four_corners", "e": "alliance", "e2": "federation",
             "briefing": "The Alliance and the Federation both want the land. With the Hill Cell, we finish it. Destroy both bases.",
             "t_e1": "Destroy the Alliance base", "t_e2": "Destroy the Federation base",
             "l_intro": "This is our land.", "l_ally": "Hill Cell here. We fight with you.",
             "l_e1": "The Alliance base burns!", "l_e2": "The Federation base burns!",
             "l_won": "The land is ours again.", "l_lost": "We are beaten... for now."},
        ],
    },
}


def main():
    mdir = os.path.join(ROOT, "data", "missions")
    cdir = os.path.join(ROOT, "data", "campaigns")
    os.makedirs(mdir, exist_ok=True)
    os.makedirs(cdir, exist_ok=True)
    for f, c in CAMPAIGNS.items():
        ids = []
        for i, spec in enumerate(c["missions"]):
            s = dict(spec, f=f, boss=c["boss"], scout=c["scout"], prisoner=c["prisoner"], ally=c["ally"])
            d = SHAPES[i](s)
            if i < 4:
                scale_forces(d, f)
            settle(d)
            mid = "%s_%d" % (f, i + 1)
            out = {"_about": "Made by tools/campaign/make_missions.py (Module 30).", "name": spec["name"],
                   "briefing": spec["briefing"]}
            out.update(d)
            with open(os.path.join(mdir, mid + ".json"), "w") as fh:
                json.dump(out, fh, indent="\t")
                fh.write("\n")
            ids.append(mid)
        with open(os.path.join(cdir, f + ".json"), "w") as fh:
            json.dump({"faction": f, "name": c["name"], "description": c["description"], "missions": ids}, fh, indent="\t")
            fh.write("\n")
    print("wrote %d campaigns" % len(CAMPAIGNS))


if __name__ == "__main__":
    main()
