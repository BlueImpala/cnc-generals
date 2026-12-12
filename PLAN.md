# Iron Front — First Version Build Plan

A modern-warfare RTS in the style of classic base-building strategy games, with its own factions,
units and weapons. All 3D models are made in **Blender** (Python scripts), the game is built in **Godot 4.5**.

**First version goal:** a playable 1v1 skirmish on one map — you (**Alliance**) vs. an AI (**Federation**).
Harvest oil, build a base, train units, fight. A side loses when all its buildings are destroyed.

**Not in v1** (later): Rebels faction, rank & commander powers, superweapons, fog of war, multiplayer, campaign.

## Progress

| # | Module | Status |
|---|--------|--------|
| 1 | Project setup | ✅ Done |
| 2 | Data and stats | ✅ Done |
| 3 | 3D models (Blender) | ✅ Done |
| 4 | Map and terrain | ✅ Done |
| 5 | RTS camera and controls | ✅ Done |
| 6 | Selection and orders | ✅ Done |
| 7 | Units: movement and behavior | ✅ Done |
| 8 | Combat and weapons | ✅ Done |
| 9 | Economy | ✅ Done |
| 10 | Buildings and construction | ✅ Done |
| 11 | HUD and interface | ✅ Done |
| 12 | AI opponent | ✅ Done |
| 13 | Game flow | ✅ Done |
| 14 | Testing, balance and export | ✅ Done |

Legend: ⬜ Not started · 🔄 In progress · ✅ Done

---

## Modules

### Module 1: Project setup — ✅ Done
- [x] Godot project with folders: `models/`, `tools/`, `scenes/`, `scripts/`, `data/`, `ui/`, `tests/`
- [x] Input map (camera, selection, orders, control groups, hotkeys) stored in `project.godot`
- [x] Test map scene (ground, light, sky, fixed camera)
- [x] Script to install the tools (Godot + Blender `bpy`): `tools/setup.sh`
- [x] Script to rebuild the models: `tools/build_models.sh` (pipeline proven with a test model)
- [x] Script to run the tests: `tools/run_tests.sh` (headless test runner + smoke test)
- [x] Script to render screenshots: `tools/screenshot.sh`
- **Done when:** an empty map opens and runs without errors ✔

### Module 2: Data and stats — ✅ Done
- [x] Unit, building and weapon stats in data files (`data/rules.json`, `data/weapons.json`, `data/factions/*.json`), not hard-coded
- [x] Armor types: Infantry, Light, Heavy, Building, Air
- [x] Weapon types: Bullet, Explosive, Fire, Anti-Air, with a damage chart against every armor type
- [x] `GameData` autoload: loads, fills defaults, validates, combat math (damage, DPS, time-to-kill), F5 reload in game
- [x] Stats sheet generated from the data: `docs/STATS.md` (`tools/stats_report.sh`)
- **Done when:** changing a number in the data changes the game without touching code ✔ (covered by tests)

### Module 3: 3D models (Blender) — ✅ Done
- [x] One script per faction exports `.glb` files with team-color parts (`tools/blender/models_*.py`, shared parts in `kit.py`)
- [x] **Alliance:** Builder, Oil Truck, Marine, Missile Trooper, Hunter Tank, Rocket Artillery, Attack Helicopter
- [x] **Federation:** Builder, Oil Truck, Conscript, Flame Trooper, Heavy Tank, Siege Tank, Flak Truck
- [x] **Buildings (per side):** HQ, Power Plant, Barracks, War Factory, Refinery, defense (Missile Turret / Bunker), Alliance Helipad
- [x] **Map props:** Oil Field (with pump arm), 2 rocks, 2 trees, ruined building
- [x] Tank turrets are separate parts so they can rotate on their own (also rotors, radars, pump arm)
- [x] Named attachment points: `Muzzle` (weapon tip), `Exit` (unit spawn), `Dock` (truck unload)
- [x] `ModelUtils` (team recolor, part lookup, bounds) and a model gallery (`tools/gallery.sh`)
- **Done when:** every model loads in Godot at the right size and facing the right way ✔ (covered by tests)

### Module 4: Map and terrain — ✅ Done
- [x] One 2-player map, **Desert Crossing** (200 × 200 m, point-symmetric): hills, rocky ridges, rim, roads,
      ruins, ~150 scattered trees and rocks. Defined in `data/maps/desert_crossing.json`, built at load time
- [x] Start positions, 2 oil fields near each base, 3 contested fields (centre and two flank corners)
- [x] Navigation mesh baked at load (~70 ms); ridges, rim and obstacles block movement
- [x] `GameMap` API: `height_at`, `ground`, `find_path`, `closest_walkable`, `get_bounds`, start/oil positions
- **Done when:** a test unit can reach any open spot on the map ✔ (grid of 800 open spots, all reachable)

### Module 5: RTS camera and controls — ✅ Done
- [x] Angled top-down camera (`RTSCamera`); WASD / arrows / screen-edge pan, mouse-wheel / Page Up-Down zoom
      (view gets steeper as you zoom out), Q/E and middle-mouse-drag rotation, H jumps home; all smoothed
- [x] Camera stays inside the map edges and above the terrain
- [x] `screen_to_ground()` turns a screen position into a map point (used for clicks in Module 6)
- **Done when:** the whole map is easy to reach and look around ✔ (all corners reachable, map crossed in < 5 s)

### Module 6: Selection and orders — ✅ Done
- [x] Click select, drag box-select, Shift to add, double-click selects all of a type
- [x] Control groups (Ctrl+1–9; press the number twice to centre the camera)
- [x] Right-click orders: move / attack / harvest / repair depending on target
- [x] Attack-move, stop, guard; selection circle and health bar on each unit
- [x] Players, game session, units with orders and a simple path-following mover (replaced in Module 7)
- **Done when:** a group of units can be selected and given orders smoothly

### Module 7: Units: movement and behavior — ✅ Done
- [x] Pathfinding, separation so units don't overlap, rotating tank turrets
- [x] Unit states: idle, moving, attacking, guarding, dead
- [x] Helicopters fly above the ground and ignore obstacles
- [x] Vehicles turn before driving, accelerate and brake, lean with slopes; stuck units repath or settle
- [x] Death animation (infantry fall, vehicles tip and sink, helicopters crash), then removal
- **Done when:** 30+ units move together without getting stuck

### Module 8: Combat and weapons — ✅ Done
- [x] Auto-targeting in range, fire rates (reload, bursts), idle units fight back, guard and attack-move engage
- [x] Projectiles: bullets, rockets, artillery shells, flame, anti-air missiles (homing vs. ballistic arcs, splash)
- [x] Damage uses the damage chart from Module 2; minimum range; air/ground targeting
- [x] Effects: muzzle flash, explosions, smoke, burning wrecks, death effects
- **Done when:** each unit wins and loses its expected matchups

### Module 9: Economy
- [x] Oil Fields hold a fixed amount of oil
- [x] Oil Trucks loop between field and Refinery automatically
- [x] Money counter and build costs
- [x] Power: buildings use or produce power; low power slows production (the slowdown is applied by the production queues in Module 10)
- **Done when:** money goes up from harvesting and spending works

### Module 10: Buildings and construction
- [x] Builder places buildings from a menu with a red/green ghost preview
- [x] Construction progress; Builder can repair damaged buildings
- [x] Production queues in Barracks, War Factory and Helipad, with rally points
- [x] Tech requirements (e.g. War Factory needs Barracks)
- **Done when:** a full base can be built from just an HQ

### Module 11: HUD and interface
- [x] Top bar: money and power
- [x] Bottom panel: selected unit/building, build buttons, queue
- [x] Minimap (click to move the camera)
- [x] Alerts ("Base under attack", "Low power") and hotkeys
- **Done when:** a full game can be played with mouse and hotkeys, no debug keys needed

### Module 12: AI opponent
- [x] Set build order, keeps trucks harvesting, keeps power positive
- [x] Trains a balanced army and attacks in waves
- [x] Defends its base and rebuilds lost buildings
- [x] Easy / Normal / Hard (speed and income)
- **Done when:** the AI plays a full game against an idle player and wins

### Module 13: Game flow
- [x] Main menu → skirmish setup (faction, AI difficulty, color) → game
- [x] Pause menu, win/lose screens, end-of-game stats
- [x] Basic sound effects and music placeholders
- **Done when:** several games can be played in a row from the menu

### Module 14: Testing, balance and export
- [x] Automated tests: economy, combat matchups, AI game outcomes
- [x] Performance check with 100 units on screen
- [x] Balance passes on costs, health and damage
- [x] Export builds for Windows, Linux and web (if supported)
- **Done when:** downloadable, playable builds exist

---

## Build order
1. **Foundation:** Modules 1 → 2 → 3 → 4 → 5 (map and camera working)
2. **Units fight:** Modules 6 → 7 → 8 (first combat sandbox)
3. **Economy and bases:** Modules 9 → 10 → 11 (playable against a target that doesn't fight back)
4. **Full game:** Modules 12 → 13 → 14 (AI, menus, polish)

## Change log
- **Module 1 done.** Project structure, input map, test map, tool scripts (setup, models, tests, screenshots),
  headless test runner (fails on any engine error) with 4 smoke tests, all passing.
  Screenshot: `docs/screenshots/module1_test_map.png`. See `README.md` for how to run everything.
- **Module 2 done.** All stats for 14 units, 13 buildings and 12 weapons in JSON; `GameData` autoload with
  validation and combat math; generated stats sheet `docs/STATS.md`; 8 new tests (12 total, all passing).
  Balance is first-pass only — tuning happens in Module 14.
- **Module 3 done.** 33 models made in Blender: 14 units, 13 buildings, 6 props, all low-poly with team-color
  parts. Tests check every model the data refers to: loads, size vs. radius/footprint, on the ground, facing
  forward, team color, and named parts (Turret, Muzzle, Rotor, Exit, Dock). 16 tests, all passing.
  Screenshots: `docs/screenshots/module3_*.png`.
- **Module 4 done.** Data-driven map builder (terrain heights, vertex-colored mesh, collision, props, scatter,
  navigation). Map loads in ~0.25 s. Tests: flat bases/oil, height matches collision, bases and all oil fields
  connected, ridges/rim block, every open spot reachable, deterministic. 23 tests, all passing.
  The temporary fixed camera is replaced in Module 5. Screenshots: `docs/screenshots/module4_*.png`.
  Note: one shared navigation mesh sized for 1 m-radius units; bigger vehicles rely on avoidance (Module 7).
- **Module 5 done.** RTS camera with pan/zoom/rotate/jump, bounds and terrain clearance, ground picking, and
  start options for screenshots (`cam_zoom=`, `cam_yaw=`, `cam_focus=`). 8 new tests (31 total, all passing).
  Screenshots: `docs/screenshots/module5_camera_*.png`.
- **Module 6 done.** Players and a game session that spawns units; `Entity`/`Unit` with team color,
  selection ring (green own / red enemy) and health bar (shown when selected, hovered or damaged);
  `SelectionManager` with click, box, Shift-add, double-click-by-type, control groups, context right-click
  (attack / harvest / repair / move in formation), attack-move, stop, guard, Esc; order markers and cursors.
  Units follow navmesh paths with a temporary mover (no unit-to-unit avoidance yet — Module 7).
  Start option `-- sandbox` (mixed squads for both sides, add `select_all`). 13 new tests (44 total, all passing).
  Screenshots: `docs/screenshots/module6_*.png`.
- **Module 7 done.** `GameSession.step()` runs the simulation: units steer along navmesh paths, then
  overlapping units are pushed apart on a spatial grid (heavy pushes light; standing units step sideways
  for units passing through; arriving units settle instead of bulldozing), then units are kept on
  walkable ground using a 0.5 m walkability grid rasterized from the navmesh (no per-unit server query).
  Unreachable formation slots are moved to the reachable end of the path. Tracks turn on the spot, all
  vehicles brake for corners and goals; helicopters fly straight at fly height with tilt/roll and spinning
  rotors; turrets track attack targets; guard units return to their post; states idle/moving/attacking/
  guarding/dead with signals. 36 mixed units cross to the map centre in ~23 s game time, ~1.2 ms per step.
  `-- sandbox army` spawns 33 Alliance units. 12 new tests (56 total, all passing).
  Screenshots: `docs/screenshots/module7_*.png`.
- **Module 8 done.** `Weapon` (reload, bursts, ranges), `Projectile` (homing bullets/shells/missiles/flame,
  ballistic rockets and artillery with arcs and scatter), splash with falloff that only hurts enemies,
  damage = weapon damage x damage chart. Targeting by order: attack (forced), attack-move and guard (within
  sight), idle (within range, fights back within a leash and walks back), move (turrets shoot on the way).
  Artillery backs off from inside its minimum range. CPU-particle effects: muzzle flashes, sparks,
  explosions, smoke trails, burning wrecks, crashing helicopters. 11 designed 1v1 matchups are fought out
  with real projectiles in the tests and all go the expected way (e.g. flame trooper beats marine,
  helicopter beats tank, flak beats helicopter). Fixed: separation grid cells were smaller than the widest
  unit pair. Vehicles are now capsules (hull length from the model) for separation, and units are never
  pushed off walkable ground (no more piles at edges). `-- sandbox battle` starts a fight in the middle.
  14 new tests (70 total, all passing).
  Screenshots: `docs/screenshots/module8_*.png`.
- **Module 9 done.** Buildings are now real entities with health, footprints and death (explode, burn,
  sink); their footprints are cut out of the navigation mesh at runtime (one quick rebuild per change), so units path
  around bases and the ground is freed when a building dies. Oil Fields hold a fixed amount and their pumps
  stop when empty. Oil Trucks loop field → Refinery dock on their own, move to the next field when one runs
  dry, and wait when there is no Refinery. Each Refinery comes with a free truck. Players have money
  (start 5000), `spend`/`earn`, and power (produced vs. used, low-power check). 7 new tests (77 total, all
  passing). Fixed: Godot syncs navigation asynchronously, so a rebuild now waits until queries answer from
  the new mesh before anything uses it.
- **Module 10 done.** Builders place buildings from a bottom-left build panel with a see-through ghost that
  is green where it fits and red where it doesn't (off the map, on props/cliffs, rough ground, on an oil
  field, or touching another building); R rotates. The cost is paid on placing; the site rises as the
  Builder works (any Builder can finish it) and gets its health with progress. Builders repair for 30% of
  the cost per full repair. Production buildings (and the HQ/Refinery for Builders/Trucks) have 9-slot queues
  paid when queued and refunded when cancelled, run at half speed on low power, and send units to a rally
  point (right click with the building selected). Tech requirements and the reasons something can't be
  built show on the buttons. Defenses (Missile Turret, Bunker) shoot and switch off on low power. Selling
  refunds half (all of it for a construction site). A spot finder (`find_building_spot`) for the AI.
  10 new tests (87 total, all passing), including building a full base from an HQ and a Builder and
  training every unit. Fixed: navigation rebuilds left waiting at shutdown leaked memory.
  Screenshot: `docs/screenshots/module10_base.png`.
- **Module 11 done.** HUD: top bar with a rolling money counter, power used/produced with a bar (red
  "LOW" when short) and the game clock; bottom bar with selection info (name, health bar, order, cargo,
  weapons; a group shows counts per type), the command panel (build/train buttons with letter hotkeys that
  avoid the camera/order keys, Attack-move/Stop/Guard and Sell buttons, the reason a button is greyed out)
  and a minimap (ground, oil, every unit/building in player colors, the camera's view, red pings where
  you're attacked; left click/drag moves the camera, right click sends the selection). Alerts from the
  session (base/units under attack, throttled; low power; construction complete; unit ready; building or
  unit lost) show under the top bar, and Space jumps to the last one. The debug overlay is now off by
  default. 5 new tests (92 total, all passing). Screenshot: `docs/screenshots/module11_hud.png`.
- **Module 12 done.** `AIPlayer` plays through the same session calls as the player's interface (no free
  money, no extra vision). It follows a build order (rebuilding anything lost and putting up a Power Plant
  before power would run short), keeps a Builder (trains a new one if it dies), repairs, keeps trucks
  harvesting, trains a mixed army (picks the unit the army is shortest of across all factories and saves
  up for it; more anti-air when the enemy has aircraft), gathers at a staging point and attacks in growing
  waves, and pulls units back to defend the base. Easy / Normal / Hard differ in reaction time, trucks,
  Builders, defenses, first-wave time and wave size. The game starts with a Normal AI (`ai=`/`noai`
  options). 7 new tests (99 total, all passing): a Normal AI destroys an idle player's base in about
  5.5 minutes of game time (both factions), builds a working base, attacks in waves, defends, rebuilds,
  and Hard is stronger than Easy.
- **Module 13 done.** The project now starts at a main menu → Skirmish setup (faction, color, computer
  difficulty) → game, through a `Game` autoload that keeps the settings and swaps scenes. Pause menu (P /
  F10 / Menu button: resume, restart, main menu, quit). A player is defeated with no buildings and no
  Builders left (their other units give up); the last team standing wins and a Victory/Defeat screen shows
  stats for both players (units and buildings built/lost/destroyed, oil income, money spent) with Play
  again / Main menu. Placeholder sound, all synthesized in code: gunfire, cannons, rockets, missiles, flame,
  explosions in 3D, interface beeps for alerts/construction/units ready, and a looping music pad.
  4 new tests (103 total, all passing), including playing three games in a row from the menu with pause,
  victory and restart. Screenshots: `docs/screenshots/module13_menu.png`, `module13_end_screen.png`.
- **Module 14 done. Version 1 complete.** Whole-game tests: computer vs computer to the end (Hard beats
  Easy with either faction, ~10–14 min), Normal vs Normal on both sides of the map (both games end after
  long fights where the loser fights back), plus the economy, matchup and AI tests from earlier modules.
  Performance: a 100-unit battle steps in ~5 ms on average (was ~9 ms; separation now skips pairs that are
  too far apart to touch). Fixed: Oil Trucks jammed one derrick when there were many (they now spread over
  fields and pump/unload when blocked close by), and the AI built its second Refinery at the same field.
  Balance pass (Alliance): Missile Trooper $300→250, Hunter Tank health 480→540 and $900→850, Rocket
  Artillery $1200→1000, Attack Helicopter $1400→1200, Missile Turret $800→650; Federation Conscript
  $100→120. **Known:** the Federation still wins both Normal-vs-Normal test games, so the factions
  need more balancing after playtesting. Exports for Linux, Windows and Web (`tools/export.sh`). The Linux
  build and the web build were run (the web build plays a full game in headless Chromium); the Windows
  build was not run here (no Windows or Wine available). 3 new tests (106 total, all passing).
