# Iron Front

A modern-warfare real-time strategy game built in **Godot 4.5**, with every 3D model generated
by Python scripts in **Blender**. See [PLAN.md](PLAN.md) for the build plan and progress.

## Folder layout

| Folder | What's in it |
|--------|--------------|
| `scenes/` | Godot scenes (`main.tscn` is the entry point, maps in `scenes/maps/`, dev tools in `scenes/dev/`) |
| `scripts/` | GDScript game code (`scripts/core/` = entry point and map base) |
| `models/` | `.glb` models exported from Blender. **Generated — rebuild, don't hand-edit** |
| `tools/` | Tool scripts; `tools/blender/` holds the Blender model scripts |
| `data/` | All game stats as JSON: `rules.json` (economy, power, damage chart), `weapons.json`, `factions/*.json` (units and buildings) |
| `ui/` | HUD and menu scenes (Module 11) |
| `tests/` | Automated tests, run headless |
| `docs/` | Screenshots and notes |

## Commands (Linux)

```bash
tools/setup.sh          # install Godot 4.5 + Blender (bpy) into .tools/
tools/build_models.sh   # rebuild all models from tools/blender/ and import them
tools/run_tests.sh      # run all tests headless (non-zero exit on failure)
tools/screenshot.sh     # render frames to .screenshots/ under a virtual display (RENDERER=vulkan for Forward+)
tools/stats_report.sh   # regenerate docs/STATS.md from the data files
tools/gallery.sh units  # render a model gallery (units | buildings | props, optional :alliance / :federation)
.tools/godot/Godot_v4.5-stable_linux.x86_64 --headless --path . --script res://tools/setup_input.gd  # rewrite the input map
```

To play or edit, open the folder in the Godot 4.5 editor (or run `.tools/godot/Godot_v4.5-stable_linux.x86_64 --path .`).

## Graphics
Desktop builds use the **Forward+** renderer (Vulkan) and switch to **Compatibility** (OpenGL) by themselves
when Vulkan isn't available (old GPUs, some virtual machines, WSL). The web build always uses Compatibility
(WebGL 2). The `Graphics` autoload (`scripts/core/graphics.gd`) owns the lighting look and four quality
presets — **Low / Medium / High / Ultra** (shadows, anti-aliasing, glow, effect amount; ambient occlusion and
indirect light on Forward+ only). Forward+ starts on High, Compatibility on Medium (the version 1 cost).
Change it under **Graphics** in the main menu or the pause menu (saved in `user://settings.cfg`), or for one
run with `-- quality=low|medium|high|ultra`. F3 shows the renderer and preset in use.

## Builds
`tools/export.sh` builds release versions for Linux, Windows and the web into `export/` and zips them into
`export/dist/` (needs the Godot 4.5 export templates in `~/.local/share/godot/export_templates/4.5.stable`).
- Linux: unzip and run `IronFront.x86_64`.
- Windows: unzip and run `IronFront.exe` (not code-signed, so Windows may warn the first time).
- Web: unzip and serve the folder with any web server (opening `index.html` from disk doesn't work in
  browsers), e.g. `python3 -m http.server`, then open `http://localhost:8000`. Click once to enable sound.

## Game data
Every number in the game lives in `data/` — nothing is hard-coded. The `GameData` autoload
(`scripts/core/game_db.gd`) loads it, fills in defaults and checks it (unknown ids, wrong types,
missing fields, unreachable tech, incomplete damage chart). Errors are printed with the file and entry.

- Damage dealt = weapon damage × `damage_chart[weapon type][armor type]` %.
- Edit a JSON file, then press **F5** in the running game to reload it, and run `tools/stats_report.sh`
  to see the new stats and 1v1 matchups in `docs/STATS.md`.
- Add a faction by adding a file in `data/factions/`. Ids use a faction prefix (`al_`, `fd_`).

## Maps
A map is a JSON file in `data/maps/` plus a tiny scene in `scenes/maps/` that points to it. At load time
`GameMap` (`scripts/core/map.gd`) builds the terrain with `TerrainBuilder`: noise, hills (walkable), ridges
(steep, impassable), a border rim, flattened bases and oil fields, and roads. It then places oil fields, start
flags, props and seeded scatter (trees/rocks, drawn with MultiMesh), and bakes a navigation mesh.
Move a ridge or an oil field in the JSON and the terrain, collision and pathfinding all follow.

Debug views: run with `-- overview` (top-down camera) and `-- showpaths` (draw routes from base 1).
Camera start options: `-- cam_zoom=0.5 cam_yaw=45 cam_focus=0,0`.
Order testing: `-- sandbox` spawns mixed squads for both sides between the bases (`select_all` starts with yours selected and moving, `army` triples your squad to 33 units, `battle` starts both squads near the middle fighting each other).

Playing: run the project to get the main menu → Skirmish → pick your faction, color and the computer's difficulty → Start game. You win when the enemy has no buildings and no Builders left. Running the game scene with options (below) skips the menu.

Opponent: by default the Federation is played by the computer on Normal; `-- ai=easy` / `-- ai=hard` changes it and `-- noai` leaves the enemy idle.

Base testing: `-- base` starts with a built Alliance base, a Helipad going up and the Builder placing a Missile Turret.

## Model conventions (Blender)
- 1 unit = 1 metre, models stand on the ground and face **-Y** in Blender (becomes +Z in Godot).
- Colors are linear values. A material named **`TeamColor`** is recolored per player in-game.
- Parts that move on their own are separate, named objects: `Turret`, `Rotor`, `TailRotor`, `Radar`, `PumpArm`.
- Empties mark attachment points: `Muzzle` (weapon tip, child of `Turret` if any), `Exit` (where produced
  units appear), `Dock` (where oil trucks unload).
- All other geometry is joined into one `Body` mesh per model, to keep draw calls low.
- Model files live at `models/<faction>/<id without prefix>.glb` (e.g. `al_marine` → `models/alliance/marine.glb`),
  props in `models/props/`. Shared parts (wheels, tracks, turrets, infantry, building pieces) are in
  `tools/blender/kit.py`. `ModelUtils` (`scripts/core/model_utils.gd`) recolors team parts and finds named parts.

## Default controls
| Action | Keys |
|--------|------|
| Pan camera | WASD / arrow keys / mouse at the screen edge |
| Rotate camera | Q / E, middle mouse drag |
| Zoom | Mouse wheel, Page Up / Page Down |
| Jump to base | H |
| Select | Left click, drag a box; Shift adds/removes; double-click selects that type on screen |
| Order | Right click: enemy = attack, oil field = harvest (oil trucks), own construction site / damaged building = build / repair (builders), ground = move |
| Build | Select a Builder, pick a building in the bottom panel (or press its letter, shown in brackets), click to place (green = OK, red = blocked), R rotates, Shift keeps placing, right click cancels |
| Train units | Select a Barracks / War Factory / Helipad / HQ / Refinery: left click a unit (or its letter) to queue it, right click to cancel; right click the ground to set the rally point |
| Sell | Select an own building, press Sell (half the cost back; construction sites give everything back) |
| Attack-move / stop / guard | F / X / G |
| Control groups | Ctrl+1–9 assign, 1–9 recall (twice = centre camera) |
| Cancel | Esc: leave attack-move mode, then clear the selection |
| Minimap | Left click / drag: move the camera there; right click: send the selection there |
| Last alert | Space: jump to where the last alert happened (e.g. "Our base is under attack") |
| Pause menu | P or F10 (or the Menu button): resume, restart, main menu, quit |
| Debug overlay / reload data | F3 / F5 (not needed to play) |
