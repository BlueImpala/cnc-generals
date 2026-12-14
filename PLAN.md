# Iron Front — Build Plan

A modern-warfare RTS in the style of classic base-building strategy games, with its own factions,
units and weapons. 3D models are made in **Blender** (Python scripts, plus free CC0 models for infantry where
scripts can't match them), the game is built in **Godot 4.5**.

- **Version 1 (done):** a playable 1v1 skirmish on one map against the computer. See [Version 1](#version-1-done) below.
- **Version 2 (in progress):** a game that looks like a real RTS, with online multiplayer, a campaign, more maps,
  ranks and commander powers, a third faction and superweapons.

# Version 2

**Goal:** detailed, animated models and textured terrain; online multiplayer for up to 4 players (desktop and web
together); a story campaign; new maps with teams; veterancy and commander powers; the Rebels faction;
superweapons. Fog of war comes last, at the user's request.

**Rules for every module**
- **Web first:** everything must work in the web build (Compatibility renderer, WebGL 2). Desktop-only extras
  (Forward+ effects) are allowed, but only as bonuses on top.
- **Multiplayer and campaign safe:** from Module 19 on, game state only changes through **commands** issued to
  the session (see the design below). UI, AI, network and mission scripts all use the same commands. Nothing
  outside the simulation (camera, effects, animation, sound) may change game state.
- **Visuals never decide gameplay:** animations, effects and model detail are presentation only. Hit, range and
  timing stay in the simulation, so better graphics can't change balance or cause desyncs.

## Design for multiplayer and campaign (decided up front)

- **Simulation and view are split.** The simulation runs on a fixed tick (30 ticks per second, chosen in Module 19 so unit movement keeps the
  feel tuned in version 1),
  independent of the frame rate. Models, effects and animation interpolate between ticks.
- **Commands.** Every player action (move, attack, build, train, sell, rally, powers...) becomes a small
  serializable command: `{tick, player, type, unit ids, target}`. The local UI, the AI, network peers and
  campaign scripts all submit commands; nothing else changes the game.
- **Multiplayer model: host-authoritative.** One player's game (the host) runs the simulation. Other players send
  commands and receive compact state updates (only changed values), with the view interpolating between them.
  - Chosen over lockstep because desktop and web builds don't produce bit-identical floating-point results
    (different compilers and math libraries), and the navigation server isn't guaranteed deterministic, so
    lockstep across platforms would desync. The host model doesn't need identical results.
  - It also lets the host send each player only what they can see once fog of war exists, so map hacks can't work.
  - Connection: WebSocket through a small relay/lobby server (works in browsers and through home routers; a
    browser can't accept incoming connections itself). Direct LAN/IP play for desktop as well.
- **Stable ids and serialization.** Every entity has a numeric id that never changes; the full game state can be
  written to and read from a dictionary. This one feature gives network state updates, save/load, replays
  (commands + periodic snapshots) and campaign checkpoints.
- **Seeded randomness.** All random numbers in the simulation come from one seeded generator owned by the session.
- **Campaign hooks.** Missions are data (JSON) plus a small trigger system: conditions (time, area entered, unit
  killed, building built, objective done) → actions (spawn units, give money, show dialogue, set objectives, win,
  lose). Triggers issue the same commands as players. Co-op campaign missions come almost for free with the
  multiplayer design.

## Progress

| # | Module | Phase | Status |
|---|--------|-------|--------|
| 15 | Renderer and graphics settings | A: Look | ✅ Done |
| 16 | Terrain textures and ground marks | A: Look | ✅ Done |
| 17 | Animated infantry | A: Look | ✅ Done |
| 18 | Vehicle and building animation | A: Look | ⏸ Later (after Phase B) |
| 19 | Command-driven simulation (fixed tick, ids, save state) | B: Foundation | ✅ Done |
| 20 | Online multiplayer | B: Foundation | ✅ Done |
| 21 | New maps, 2–4 players, teams | B: Foundation | ✅ Done |
| 22 | Detailed, textured models | C: Look 2 | ⏸ Later (graphics) |
| 23 | Effects overhaul | C: Look 2 | ⏸ Later (graphics) |
| 24 | Settings menu, save/load, replays | D: Polish | ⬜ Next |
| 25 | Real audio and unit voices | D: Polish | ✅ Done |
| 26 | Veterancy and commander powers | E: Depth | ✅ Done |
| 27 | Third faction: Rebels | E: Depth | ✅ Done |
| 28 | Superweapons | E: Depth | ⬜ |
| 29 | Mission scripting | F: Campaign | ⬜ |
| 30 | Campaign | F: Campaign | ⬜ |
| 31 | Fog of war | G: Last | ⬜ |
| 32 | Testing, balance and export | G: Last | ⬜ |

Legend: ⬜ Not started · 🔄 In progress · ✅ Done · ⏸ Postponed

**Order change (user request):** graphics work is kept short for now. After Module 16 the foundation (Phase B) and the
other non-graphics modules come first; Modules 17, 18, 22 and 23 and fine-tuning of the look follow later.

## Modules

### Phase A: Look

#### Module 15: Renderer and graphics settings — ✅ Done
- [x] Desktop builds use the Forward+ renderer; the web build keeps the Compatibility renderer; desktop falls back
      to Compatibility automatically when Vulkan isn't available (old GPUs, some VMs/WSL)
- [x] `Graphics` autoload with quality presets (Low / Medium / High / Ultra): shadows, ambient occlusion,
      indirect light, anti-aliasing, glow, effect density
- [x] Preset picked automatically per renderer (Forward+ → High, Compatibility → Medium), changeable in the main
      menu and pause menu and with `-- quality=`, saved between runs (`user://settings.cfg`)
- [x] Better lighting on every renderer: sun, sky, tonemapping, color grading tuned for the desert map
- [x] Before/after screenshots for both renderers
- **Done when:** the desktop builds look clearly better, and the web build runs no slower than it does now ✔

#### Module 16: Terrain textures and ground marks — ✅ Done
- [x] Terrain shader blends sand, compacted dirt, road, rock, gravel and dry scrub by weight and height map; rock is
      projected from the sides on cliffs; a second rotated scale and macro noise hide tiling (textures generated by
      `tools/textures/terrain_textures.py`; CC0 photo textures need ambientcg.com, which this environment blocks)
- [x] Ground marks: craters, scorch marks, tank tracks, tire marks and wreck stains, fading over time (web-compatible
      mark map, not Decals)
- **Done when:** the map no longer looks like flat colors, in both the web and desktop builds ✔

#### Module 17: Animated infantry ✅
- [x] Rigged infantry (one shared skeleton) with idle, walk, run, aim, fire, throw and 3 death animations —
      Blender-scripted rigs, or free CC0 models/animations where scripts can't match them (licence noted in
      `docs/CREDITS.md`) — all scripted, no outside assets needed
- [x] Animation state follows the unit's state; animation is presentation only
- **Done when:** a squad walks, stops, shoots and dies with matching animations, and 100 units still run smoothly

#### Module 18: Vehicle and building animation ✅
- [x] Vehicles: moving tracks/wheels, firing recoil, suspension bounce, exhaust smoke and dust
- [x] Buildings: scaffolding while building, 3 damage stages, moving parts (doors, radars, refinery, helipad)
- **Done when:** every unit and building has at least one moving part, and damage is visible at a glance ✔

### Phase B: Foundation for multiplayer and campaign

#### Module 19: Command-driven simulation
- [x] Fixed simulation tick, view interpolation; stable entity ids; seeded random generator
- [x] All player, AI and debug actions go through commands; the command log is recorded
- [x] Full game state serializes to a dictionary and loads back
- **Done when:** a game saved mid-fight and loaded again plays on the same, all tests pass, and nothing outside
  the simulation changes game state

#### Module 20: Online multiplayer
- [x] Relay/lobby server (small, headless), host-authoritative sessions for up to 4 players, desktop and web mixed
- [x] Lobby: create/join, players, factions, colors, teams, computer players, ready check, chat
- [x] State updates with only changed values, interpolation, latency hiding for order feedback, reconnect
- **Done when:** a desktop host and a web client play a full game over the internet, smooth at 150 ms latency

#### Module 21: New maps, 2–4 players, teams
- [x] Three new maps: small 1v1, 4-player free-for-all, 2v2 with a different setting (snow or ruined city)
- [x] Skirmish and lobby setup for up to 4 players (human or computer) in teams; AI teammates cooperate
- **Done when:** a 2v2 computer game plays to a winner on each new map, and online on one of them

### Phase C: Look, part 2

#### Module 22: Detailed, textured models ✅
- [x] All models get more shape detail, panel lines and baked textures (wear, dirt, markings, ambient occlusion
      so the web build keeps some depth); each faction gets its own design style
- **Done when:** every model clearly beats the old one side by side, and the download grows by no more than ~40% ✔
  (`docs/screenshots/module22_*.jpg`; model data in the game 1044 KB → ~1475 KB, +41%)

#### Module 23: Effects overhaul ✅
- [x] Bigger explosions with debris and shockwaves, light from muzzle flashes, tracers, heat haze (desktop only)
- **Done when:** the sandbox battle looks good and still runs smoothly on the web ✔
  (`docs/screenshots/module23_battle_web.png`, `module23_battle_desktop.png`; draw calls in a 40-unit battle
  ~2450 → ~2500 at the peak)

### Phase D: Polish

#### Module 24: Settings menu, save/load, replays ✅
- [x] Settings: graphics (Module 15 presets plus single options), volume, key bindings, camera speed
- [x] Save/load skirmishes (built on Module 19's serialization); replays of finished games
- **Done when:** settings stick between runs, a saved game loads exactly, and a replay plays a whole game ✔

#### Module 25: Real audio and unit voices
- [x] CC0 sound effects replace the generated placeholders; unit acknowledgements; calm/battle music
- **Done when:** none of the placeholder sounds are left

### Phase E: Depth

#### Module 26: Veterancy and commander powers ✅
- [x] 3 unit ranks from kills (stronger, with a badge); command points earned in-game for powers such as
      airstrike, recon sweep, supply drop, field repair; the AI uses them
- **Done when:** veterans clearly beat new units of the same type, and the AI uses its powers

#### Module 27: Third faction: Rebels ✅
- [x] Cheap, fast ambush faction: technicals, RPG teams, a hijacker, tunnels; 7 units and 6–7 buildings
- **Done when:** each faction wins at least 40% of computer-vs-computer games against each other faction

#### Module 28: Superweapons ✅
- [x] One late-game superweapon per faction, with a countdown everyone sees and alerts
- **Done when:** firing one changes the game but doesn't instantly decide it ✔

### Phase F: Campaign

#### Module 29: Mission scripting ✅
- [x] Mission files (JSON): map, starting forces, objectives, triggers (conditions → actions), dialogue, briefing
- [x] Mission scripts act through commands, so missions can be played co-op online
- **Done when:** a test mission with objectives, scripted reinforcements and a win/lose condition plays through

#### Module 30: Campaign ✅
- [x] Campaign menu, mission briefings, progress saved; first campaign: 6–8 missions per side
- **Done when:** a campaign can be played from the first mission to the last

### Phase G: Last

#### Module 31: Fog of war ✅
- [x] Sight ranges, unexplored/explored/visible areas, last-seen buildings, minimap follows the same rules
- [x] The AI only knows what it can see; the multiplayer host only sends each player what they can see
- **Done when:** you can't see the enemy until you scout, and the AI still beats an idle player

#### Module 32: Testing, balance and export
- [ ] All tests, three-faction balance, performance on desktop and web, multiplayer soak test, new builds
- [x] Pathing: waypoints count as passed once a unit is beyond them, progress is measured on the remaining path
  (no giving up on long detours), units remember their spot in a formation and return to it when shoved off
- [x] Three-faction balance pass (48 games, fog of war on, Normal vs Normal, four maps, two seeds):
  Alliance-Federation 8-8, Federation-Rebels 8-8, Rebels-Alliance 12-4. Changes: the AI remembers the last 40
  enemy unit types it saw and counters them (anti-air only when aircraft are about; dual-purpose weapons such
  as RPGs are no longer held back), Federation Bunker gets a 100 mm gun and a twin AA gun, Federation rifle 7->8,
  Heavy Tank $850, fire 130% vs infantry, Technical 380 health, Alliance Missile Turret gets a machine gun,
  Marine rifle 9->10. `tools/balance.sh` now also reports units built and lost per type
- [x] Test fixes: saves keep each team's exact visible fog (loads no longer reveal extra cells), navigation
  `merge_rasterizer_cell_scale` 0.01 so bases on Four Corners are no longer cut off from the navmesh; full suite 211/211
- **Done when:** downloadable, playable builds exist for Windows, Linux and the web

#### Module 33: Detailed models (requested after playtesting: the models looked like toys)
- [x] Detailed Alliance vehicles and buildings (`tools/blender/hq_kit.py`, `hq_alliance.py`): real proportions,
  bevelled armour, running gear, hatches, grilles, railings, ladders, windows, plant; realistic materials and a
  smaller team-colour area. Same part names, so animation, effects and the game's measurements keep working
- [x] Kept fast: automatic LODs and shadow meshes for these models, light wheels, static road wheels on the tank
  (`tools/render_bench.gd` measures triangles, draw calls and frame time)
- [x] Detailed Federation vehicles and buildings (`hq_federation.py`): reactive-armoured tank with a cast dome
  turret, self-propelled howitzer, engineering vehicle, bonneted 6x6 trucks, brutalist concrete buildings, a
  hyperbolic cooling tower and an arched assembly hall
- [x] Detailed Rebel vehicles and buildings (`hq_rebels.py`): sun-faded pickups (heavy-machine-gun technical,
  worker truck with a hoist), old cab-over trucks with welded scrap armour (quad 23 mm gun, rusty tanker), a
  mud-brick walled compound, militia tent camp, improvised oil field with a pump jack, patchwork tin workshop,
  tunnel adit, bazaar and a scud launcher under a camouflage net. `rebels` sandbox option for screenshots
- [x] Rendering pass: detailed map props (`hq_props.py`: layered pines, broadleaf trees, a new desert palm used
  on Desert Crossing, sculpted rocks with strata and dust, a bombed concrete-and-brick ruin, a rebuilt oil well),
  trees sway in the wind (`scripts/core/foliage.gdshader`), and a new grade: lower, warmer sun with longer
  shadows, less flat ambient light, more aerial haze, finer ambient occlusion, slightly muted colours
- [x] Fewer rocks (scatter halved); trees no longer block movement or the navigation mesh: vehicles drive through and knock them down (animated fall, no wind once down), buildings placed over trees flatten them
- [x] Realistic infantry: all seven soldiers rebuilt in Blender (tools/blender/hq_infantry.py) on the Module 17 skeleton and clips: shaped limbs and torso, faces, Alliance high-cut helmets with NVGs, plate carriers and packs, Federation steel helmets, vests and bedrolls, Rebel shemaghs, chest rigs and civilian clothes; M4- and AK-pattern rifles, Javelin- and RPG-style launchers, flamethrower with back tanks. Team colour on armbands, helmet bands and ID patches. 2.6k-3.9k triangles with generated LODs; 100 soldiers animate in under 1 ms a frame
- **Done when:** every vehicle and building is a detailed model, the game still runs well with 100 units, and
  before/after screenshots are in `docs/screenshots/`

## Version 2 change log
- **Plan written.** Multiplayer and campaign designed in from the start (host-authoritative, command-driven
  simulation). Fog of war moved to the end. CC0 models allowed for infantry.
- **Module 15 done.** Desktop builds now run on Forward+ (Vulkan) with an automatic switch to Compatibility
  (OpenGL) when Vulkan is missing — checked by running the Linux export with no Vulkan driver. The web build
  stays on Compatibility (checked in headless Chromium: menu and a skirmish run with no errors). New
  `Graphics` autoload: Low / Medium / High / Ultra presets (shadow map size, splits and distance, soft shadows,
  MSAA/FXAA, glow, SSAO and SSIL on Forward+, particle amount), picked per renderer, in the main and pause
  menus, saved, `-- quality=` override, shown in the F3 overlay. New lighting look for both renderers: deeper
  sky, lower warmer sun, Filmic (Forward+) / AgX (Compatibility) tonemapping, contrast and saturation
  grading, aerial fog; ambient occlusion on Forward+ grounds units and buildings. ACES was tried and dropped
  because it washes out health bars and the placement ghost. Model fix: painted surfaces (vehicle bodies,
  roofs, team color, pump, barrels) were set 20–40% metallic, which made them render nearly black on Forward+;
  they're now non-metallic and the real metal parts are brighter steel (all models rebuilt). The web renderer
  costs the same as before (3.4 fps vs 3.4 fps on the same software-rendered battle). 6 new tests (112 total,
  all passing). Screenshots: `docs/screenshots/module15_*.png` (`module15_compare_battle.png`: v1 vs
  Compatibility vs Forward+). `tools/screenshot.sh` takes `RENDERER=vulkan`.
- **Module 16 done.** Six tileable 512 px ground textures generated by script (sand with wind ripples, compacted
  dirt with dry cracks, road grit, layered sandstone, gravel, dry scrub), each with height, normal, roughness and
  occlusion, imported as two texture arrays (`textures/terrain/`). `TerrainBuilder.layer_weights()` places them
  (rock on slopes, roads, compacted dirt in bases and on oil fields, gravel at the foot of slopes and in patches,
  scrub patches, sand elsewhere) and the new terrain shader blends them by height, with side projection for rock
  on cliffs and a second scale against tiling. `GroundMarks` paints craters, soot, wreck stains and track/tire
  marks into a top-down mark map (a never-cleared SubViewport; additive stamps, a subtractive fade tick per
  second); explosions, flame hits, destroyed vehicles and buildings, and moving vehicles feed it. Low preset
  turns off the second scale, side projection and crater relief (global shader parameter `terrain_detail`).
  Found and fixed two renderer problems: texture lookups inside per-pixel branches picked wrong mip levels (black
  specks; fixed with explicit derivatives), and the Compatibility renderer doesn't sRGB-decode compressed texture
  arrays (washed-out web colors; the shader now decodes itself on every renderer). Cost: on the software renderer
  the battle view runs at 1.8 fps on Medium vs 3.3 before (Low: 5.2 fps); real GPUs should see a much smaller
  gap, not measured here. Known: sound players still playing when the game quits mid-battle are reported as
  leaked at exit (existing Sfx code). 9 new tests (121 total, all passing). Screenshots:
  `docs/screenshots/module16_*.png`.

- **Module 19 done.** The simulation now runs on a fixed 30 Hz tick (physics ticks match it), and units,
  buildings and shots are drawn interpolated between ticks; the camera, cursors and effects are not.
  Every entity gets a stable id from the session (commands, saves and later the network refer to these).
  Unit timers and bobbing are seeded from the id instead of the engine's instance id. New `Command`
  builders (order, rally, train, cancel, place, sell); the UI, selection, build placer, AI and the main
  scene's scenario setup all go through `GameSession.issue()`, which checks ownership and records every
  command with its tick. Full save/load: `save_state()` gives the whole match as plain values (players,
  oil, every entity including wrecks still on screen, weapons mid-burst, harvesters, orders and paths, shots
  in flight, computer players, timers, the random generator). References become ids (`SaveCodec`).
  `load_state()` restores it into a fresh session on the same map and waits for the navigation mesh. Two
  sources of drift were found and fixed on the way. (1) Godot keeps a node's rotation and scale next to its transform, and
  which one is current depends on what was written last; reading angles back from a basis isn't exact. Saving
  now re-sets every entity's transform, so the original and the loaded copy read angles the same way from
  then on. (Writing `position` instead of `global_position` also fixed it, but it changed results of the
  long computer-vs-computer and 36-unit tests. Those games turn out to be chaotic: a change of 1e-7 can decide
  them, and a builder sometimes gets stuck on the way. So the simulation code was kept as it was. To look into
  in a later module.) (2) A helicopter's hover bob used the wall clock; it now uses
  game time. New tests: a two-AI fight with armies is saved at tick 121 (9 units moving, 6 shots in flight),
  played on for 450 ticks, then loaded on a fresh map and played on again; every one of the 450 states
  matches exactly. Also tested: references and ids survive a load, the save survives conversion to bytes,
  and a source scan checks that UI, input and AI code never change game state directly. The test runner
  now fails a test file that doesn't load (it used to report 0 tests). 124 tests, all passing. Note for multiplayer: a navigation
  rebuild reaches the navigation server a frame or more after the step that starts it, so that timing isn't
  bit-exact between machines. The host-authoritative design doesn't need it to be.

- **Module 20 done.** Online play, host-authoritative. `RelayServer` (`scripts/net/relay_server.gd`, run with
  `tools/relay_server.sh`) is a small headless WebSocket server. It handles rooms with 5-letter codes, up to
  4 players, the creator hosting, relayed messages, reconnect tokens with 60 s grace, optional TLS (cert/key)
  and an artificial delay for testing. `NetClient` (autoload `Net`) connects from desktop or web, compresses big
  messages and reconnects by itself. `Lobby` belongs to the host: one slot per start position, with faction,
  color (no duplicates), team, computer players with difficulty, ready check and chat; starting sends
  everyone the same game setup (`Game.game_setup`, which a skirmish now also uses to make its players).
  `NetSync` runs the game. The host simulates, accepts commands only for the sender's own side, and sends each
  player the full game when they have loaded (or come back after a drop). Then 10 times a second it sends only
  the values that changed, plus events (shots, alerts, defeats). A client's `GameSession` is a replica: it
  draws units between reports, flies shots and plays effects itself, and checks its commands locally so the
  interface answers at once. A player who leaves is replaced by a computer player. Menus: Multiplayer page
  (server, game list, join by code, lobby table, chat); online games don't pause and can't be restarted.
  Checked: 7 new tests over real WebSockets on localhost (rooms and messages, lobby rules, menu flow,
  orders crossing with 150 ms delay each way, a client dropping and catching up, a leaver replaced, and a
  full computer-vs-computer game with the client's side played through the network). Also, as separate
  programs: a desktop host and desktop client played a full game through the relay at 150 ms (both saw the
  same 9:04 win and stats). And the web build in headless Chromium (WebGL 2 on a software renderer, 2 fps)
  joined a desktop host and played a full game the same way: both saw the 8:36 win and the same stats, and
  the web client stayed within a few ticks of the host. A client receives about 8 KB/s. Not tested over the
  real internet: there is no public server yet (see README, Online). Testing options: `nethost=`, `netjoin=`,
  `netai`, `netlog`, `quit_on_end`.
  Fixed on the way: FXAA was requested on the Compatibility renderer, which doesn't have it (an error on the
  web); online clients' cameras now start at their own base; the host sends the result the moment the game
  ends (the end screen used to pause it before the last report went out). 131 tests, all passing.

- **Module 21 done.** Three new maps, each a JSON file in `data/maps/` plus a scene: Canyon Pass (160 m, 1v1:
  a centre lane and two flank routes split by rock walls), Four Corners (240 m, 4 players, free-for-all by
  default: walls between neighbours with passes by the edge and in the middle, 13 oil fields) and Frozen
  Valley (260 × 200 m, 2v2 in snow: each team's bases side by side, two walls making three lanes). New
  optional map keys: `default_teams`, and `look`, which recolors each ground layer in the terrain shader and
  sets sky, fog and sun colors (how the snow is made; no new textures). `Game.MAPS` lists the maps;
  `Game.assign_starts()` puts teammates side by side and each new team at the free start farthest from the
  others. Skirmish setup: map, your faction, color and team, and for every other start position a computer
  (faction, color, team, difficulty) or nobody; it won't start with only one team. The online lobby's host can
  change the map (refused if more players than starts). Computer teammates: attack what an allied wave is
  attacking, join an ally's attack early with a smaller wave, and send their home army to a teammate's base
  under attack; in 1v1 the AI behaves exactly as before. In games of 3+ players a message says who was
  knocked out, and that your team plays on if it was you. Options: `map=NAME`, `watch`, and `netmap=NAME`
  for online testing. Checked: every base reaches every other base and every oil field, and every open spot
  sampled is reachable, on all three maps; full computer games end with a winner on each (Canyon Pass 1v1 in
  9:01, Frozen Valley 2v2 in 9:08, Four Corners 2v2 in 10:36), with allies joining waves and helping defend.
  Online: a desktop host and desktop client (each side with a computer teammate) played a 2v2 on Frozen Valley
  through the relay at 150 ms; both saw team 0 win at 11:24 with the same stats for all four players.
  Test fix: map tests now wait for the old map's navigation to be dropped before loading the next map.
  9 new tests (140 total, all passing).

- **Module 25 done** (done before Module 24, at the user's request). Every synthesized placeholder sound is
  gone.
  - **Effects:** CC0 recordings from two public GitHub collections, pinned to a commit: Warfork's weapons and
    explosions, a CC0 cannon and gunshot pack, Superpowers (Sparklin Labs), and Kenney's interface, impact
    and jingle packs. Each library lists the license of every pack it holds. There are 35 effect files for
    17 sounds. New sounds: infantry deaths, building collapses, a heavy thud when a building is placed, an
    error buzz, a radio beep before announcements, and victory and defeat jingles.
  - **Music:** five CC0 tracks by fvi from Warfork, sorted calm and battle by measured loudness and tempo,
    leveled to the same loudness. It crossfades to battle music while fighting goes on within 50 m of your
    forces and back to calm 25 s after it stops.
  - **Voices:** generated with the Kokoro text-to-speech model (Apache-2.0), because no CC0 recordings fit an
    RTS. 14 unit types × 3 events (select, move, attack) × 3 lines each, with a radio filter: Alliance voices
    American, Federation voices British. One announcer per faction covers every alert plus "Building",
    "Training", "Insufficient funds", "A player has been defeated", "Mission accomplished" and "Mission
    failed". Lines don't overlap: unit lines wait for each other and announcements queue, with no repeat
    within 4 s. Only a newly selected unit answers.
  - **Volume buses:** `SFX`, `Voice` and `Music`, ready for the Module 24 settings.
  - **Build tool:** `tools/build_sounds.sh` (`tools/audio/sounds.json` and `voices.json`) fetches the sources,
    trims, fades, levels and encodes everything to Ogg Vorbis. It writes `sounds/manifest.json` and
    `sounds/CREDITS.md` (source and author of every file). `sounds/` is 15 MB, 12 MB of it music; the web
    download grows by about that much.
  - **Checked:** 7 new tests. They cover: every effect is an Ogg recording with variety; the sound code
    synthesizes nothing; every file is credited; every unit and every alert has a voice for both factions;
    music tracks are full length; the buses exist; and a fight plays weapons, deaths and battle music, then
    returns to calm. Only your own alerts are announced, and victory is announced. Not listened to by a
    person: lines and effects were checked by length and level only.
  - **Known, harmless:** quitting while sounds are still playing makes Godot report them at exit in the
    console.
  7 new tests (146 total, all passing).

- **Module 26 done.** Veterancy and commander powers.
  - **Ranks:** a unit that destroys an enemy earns xp equal to the victim's cost. At 1×, 2.5× and 5× its own
    cost (at least $300) it becomes Veteran, Elite, Heroic. Per rank: damage ×1.2 / 1.4 / 1.6, reload
    ×0.95 / 0.9 / 0.8, damage taken ×0.85 / 0.7 / 0.55; Elite and Heroic heal 0.5% / 1% of their health a
    second. Gold chevrons over the unit (one per rank), "Unit promoted" alert, rank and xp in the info panel.
    All numbers in `rules.json` → `veterancy`.
  - **Command points:** one every 150 s while you have a Headquarters, plus one per $2500 of enemies
    destroyed, up to 10 (`rules.json` → `commander`). "Command point available" alert.
  - **Powers** (`data/powers.json`, new `power` command, so they work online, in saves and in replays):
    Recon Sweep (1 point: enemies in 25 m take 25% more damage for 20 s), Field Repair (1: own units and
    buildings in 15 m get half their health back), Supply Drop (2: $2000), Airstrike (3: 4 s later 12 bombs
    over a 10 m circle, enemies only; the caster hears "Airstrike inbound", enemies nearby "Enemy airstrike
    incoming"). Each has a cooldown. A Commander panel on the left shows the points, progress to the next
    one, and a button per power (cost, countdown, reason when it can't be used). Aimed powers show a ring under
    the mouse; left click uses, right click or Esc cancels. An expanding ring marks where a power was used.
  - **AI:** saves its points for an airstrike and drops it where the most enemy value is (at least $1800 of
    it); while the airstrike cools down it repairs groups of hurt units, calls a supply drop when broke, and
    sweeps the target of its attack.
  - **Voices:** four new announcer lines. The voice build now remakes only changed lines
    (`tools/audio/voices.lock.json`) instead of rewriting every file.
  - **Checked:** veterans beat recruits of the same type in every test fight, both ways round: Veteran Hunter
    Tanks and Heavy Tanks (2 v 2, none lost), Marines and Conscripts (4 v 4), and Heroic tanks and Marines. In an
    AI-vs-AI game both computers used powers by 7:30 (airstrikes, recon sweep, supply drop). Saving with an
    airstrike on its way and loading again lands the same bombs. New `veterans` sandbox option (ranked squads,
    5 points, an HQ) for screenshots.
  8 new tests (154 total, all passing).
- **Control fixes (after playtesting).** Hold the right mouse button and drag to move the map (a quick right
  click still gives orders, now on release). While placing a building, hold the left button and drag to turn
  it toward the mouse (15° steps), let go to place; R still turns it 90°. A hint lists the placement controls.
  1 new test (155 total).
- **Module 27 done.** Third faction: the **Rebels** (`data/factions/rebels.json`, prefix `rb_`): Worker Truck,
  Scavenger Truck, Militia, RPG Team, Hijacker, Technical, Quad Cannon; Hideout, Training Camp, Oil Pit, Arms
  Dealer, Tunnel Network, Rocket Nest, Black Market. Models in `tools/blender/models_rebels.py` (pickups, mud
  brick, tin roofs, head-wrapped infantry); 86 new voice lines (7 units, a Rebel announcer, 2 new alerts).
  - **No power:** no Rebel building uses power; the HUD hides the power bar for them.
  - **Hijacker:** right click an enemy ground vehicle; it takes it over with its health and rank (new
    `hijack` order; "Vehicle hijacked" / "Vehicle stolen" alerts; counts as a kill and a loss).
  - **Tunnel Network:** right click an own Tunnel to go in (new `enter` order); up to 10 units in the whole
    network, healing 5%/s; Unload [U] on any Tunnel brings everyone out there (new `unload` command, so it works
    online, in saves and replays). Losing the last Tunnel loses everyone inside.
  - **Black Market:** $5 a second (new building field `income`).
  - **AI:** plays the Rebels (no power checks without Power Plants, builds the Black Market and Tunnels, keeps
    Hijackers that go after enemy vehicles near them; it doesn't use tunnels to move troops yet). For all
    factions it now favours units that hurt the enemy's army most (by the damage chart), and factions with
    cheap units attack in bigger waves (scaled by average unit cost).
  - **Bug found and fixed:** rockets fly to a point and only hurt through splash, so a rocket weapon without
    splash never did damage. The RPG and Rocket Nest now fire missiles, and the data checker refuses rockets and
    artillery shells without splash.
  - **Balance:** new `tools/balance.sh` plays Normal-vs-Normal computer games for every pairing on all four
    maps, both sides, several seeds. Changes on the way: RPG 40 damage / 3 s, Black Market $5/s, Marine rifle
    9→10 damage, Hunter Tank $850→800, the computer keeps 1 Hijacker on Normal. Final run, 32 games per
    pairing: Alliance 19–13 Federation, Rebels 17–15 Alliance, Rebels 19–13 Federation; every faction wins at
    least 40% (lowest 40.6%). 8 of the 96 games hit the 40-minute limit and were scored on kills. The results
    swing several games between runs, so this needs another look after playtesting.
  5 new tests (160 total, all passing); the balance test now plays all three pairings.
- **Module 17 done.** Animated infantry. All 7 soldier models are now skinned on one shared 11-bone skeleton
  (`tools/blender/infantry_rig.py`, all scripted, no outside assets) with 9 clips: idle, walk, run, aim, fire,
  throw and three deaths (fall back, crumple forward, spin onto the side). New `InfantryAnimator` picks the clip
  from the unit's state: walk or run while moving (playback follows the real speed), aim with a target in range,
  a recoil kick on every shot (host and online clients), a death clip picked from the unit id, then the body
  sinks as before. Animation is presentation only: shots leave from a fixed `Muzzle`, and a squad fight ends
  in exactly the same state with animation on or off (tested). 100 animated soldiers cost ~0.5 ms of CPU a
  frame. New optional weapon field `"animation"` (`fire` / `throw`); no current weapon throws, the clip is ready
  for grenadiers. Soldier files grew from ~27 KB to ~115 KB each (about +0.6 MB in all). `tools/gallery.sh
  poses` renders every soldier in every clip (`docs/screenshots/module17_poses_*.png`, `module17_battle.png`).
  7 new tests (167 total, all passing).
- **Module 18: vehicle and building animation.** Models gained named moving parts (wheels with spokes,
  roll-up doors, flags, turbine fans, searchlights, refinery pistons, the rebel pump-jack, a crane trolley in
  the war factory, a windsock, swaying tarps); tank tracks use a `Tread` material. New `PartAnimator` turns
  wheels by the ground covered (left and right differ when turning), scrolls treads with a shader, opens the
  factory/barracks door as a unit comes out, spins fans while powered (slowly without power), sweeps
  searchlights and runs the crane while producing. New `VehicleMotion` gives ground vehicles spring suspension
  (pitch on speeding up and braking, roll in turns, bumps), turret recoil on every shot, exhaust smoke and dust
  behind fast vehicles. New `DamageLook`: soot overlay plus a smoke column below 2/3 health, heavier soot,
  embers, black smoke and fire below 1/3, on units and buildings. Buildings under construction stand in
  scaffolding. All presentation only: shots leave from an analytic muzzle point, saves leave out sway and
  recoil, and the same tank fight ends identically with vehicle motion on and off (tested). New start option
  `damaged` (with `base`) shows the three damage stages (`docs/screenshots/module18_damage.png`,
  `module18_battle.png`). 7 new tests (174 total, all passing).
- **Module 22: detailed, textured models.** Every model now gets one baked texture of its own
  (`tools/blender/bake.py`, run by every export): a fresh UV unwrap, ambient occlusion traced from every texel
  against the model and the ground (there is no Cycles in the bpy module, so it is ray-cast in Python with a BVH),
  plus weathering: dust low down and on top faces, rain streaks, grime, and rust on Rebel and some Federation
  metal. The texture multiplies the materials' own colours, so team colours still work. A tiling detail
  texture per faction (`tools/blender/models_detail.py`: clean large Alliance panels; Federation plates with
  rivet rows and chipped paint; Rebel patchwork of scrap plates with welds and scratches) is laid over vehicles
  and buildings in the game by `ModelUtils` as a projected detail layer. Faction-styled shape detail is added
  automatically by casting rays at each finished model (`tools/blender/dress.py`): headlights, tail lights,
  antennas, faction emblems (Alliance star, Federation red star, Rebel claw), toolboxes and exhaust stacks,
  spare tyres, jerrycans and welded plates on vehicles; roof units, wall lamps, ladders, bollards, crates,
  barrels and tyre stacks on buildings. To pay for the textures, Godot's automatic LODs and shadow meshes are
  turned off for these low-poly models. The models in the game grew from 1044 KB to ~1475 KB (+41%); vehicles and buildings keep their measured
  sizes (the added detail is a separate `Detail` mesh the game leaves out of its measurements);
  `tools/model_size.py` measures it. `tools/gallery.sh` takes `only=` and `zoom=` for close-ups. Before/after:
  `docs/screenshots/module22_*.jpg`. 4 new tests (178 total, all passing).
- **Module 23: effects overhaul.** Explosions now have a flash and light, a bright core plus a billowing
  fireball, a shockwave ring racing over the ground, a dust ring in the map's dust colour, debris chunks thrown
  up, embers, a lingering smoke cloud and the crater. Every muzzle flash lights its surroundings (cannons add a
  star-shaped flash); effect lights are capped by a new per-preset budget (Low 4, Medium 8, High 12, Ultra 16;
  at most 6 on Compatibility/web). Bullets are longer glowing tracers, shells and rocket motors glow brighter
  than white so they bloom on desktop, and shells leave a streak. Heat haze (a screen-distortion shader) over
  big blasts and burning wrecks on desktop Forward+, High and Ultra only. Checked in the 40-unit sandbox
  battle on Compatibility: draw calls barely change (~2450 → ~2500 at the peak), live particles ~2.5×. New
  start option `perflog`. 4 new tests (182 total, all passing).
- **Module 24: settings, saved games and replays.**
  - **Settings** screen in the main and pause menus with Graphics (preset plus 8 single options), Sound (4
    volumes) and Controls (camera pan/rotate speed, edge panning, 11 rebindable keys) pages. Everything is
    saved to `user://settings.cfg` at once and loaded at start (new `Prefs` autoload; the pause key is now
    the bindable `pause` action).
  - **Save/load:** *Save game* in the pause menu (offline), *Load game* in both menus, with a list showing map,
    game time, date and players. A save holds the match setup, the whole state, the camera and the replay so
    far, so a loaded game still ends up with a full replay.
  - **Replays:** every finished game keeps one (newest 20): the start state plus the command log, where
    commands issued by computer players inside a step are marked so the playback applies them at the same
    point. Playback runs without computer players, refuses other commands, has a bar with time, progress,
    pause and 1–8× speed, and checks a checksum every 5 s (a replay that drifts says where). End screen:
    *Watch replay*; in a replay, *Watch again*.
  - **Exact navigation timing:** the simulation now waits for the navigation server to take a rebaked navmesh
    before the next step (measured 2–3 ticks; at most 3 s before it goes on regardless), which is what made
    runs repeatable in tests and now makes replays exact in the real game.
  - Screenshots: `docs/screenshots/module24_settings.png`, `module24_controls.png`, `module24_replay.png`.
  - **Checked:** 5 new tests (187 total, all passing): settings and graphics options survive a "restart";
    rebinding moves keys and unbinds clashes; camera speed follows the setting; a whole AI game (0:47 to
    victory) replays to the same tick, winner, final checksum and every command; a tampered replay is flagged
    at the first check; a game saved in the real game scene loads to the identical state with its computer
    player, camera and replay.
- **Module 28: superweapons.** Alliance Orbital Uplink (Orbital Strike), Federation Missile Silo (Tactical
  Missile) and Rebel Scud Battery (Scud Storm): $3500–4000, unique, late in the tech tree, new models. Each
  charges 5½–6 min (paused while low on power), then fires at any point through a new `superweapon`
  command, from the Commander panel (aimed like a power). The strike lands 6–8 s later through the airstrike
  code (now taking a spec, with vertical and steep-arc drops) under a blinking target ring every player
  sees. Everyone sees every superweapon's countdown (top right) and gets alerts: detected, ready, enemy
  ready, launched (new announcer lines, Kokoro TTS as in Module 25). The charge is saved and sent to network
  clients; the save version is now 2. Computer players build one at the end of their build order and fire
  it at the richest enemy group. Checked on a Rebel base (the weakest HQ): each strike kills 6–7 of 10 units
  under it and wipes out 46–55% of the base's value there, and the HQ is left at 40–70%, so the game goes
  on. `-- sandbox superweapon` for screenshots (`docs/screenshots/module28_strike.png`,
  `module28_buildings.png`). 5 new tests (192 total, all passing).

---

# Version 1 (done)

**First version goal:** a playable 1v1 skirmish on one map — you (**Alliance**) vs. an AI (**Federation**).
Harvest oil, build a base, train units, fight. A side loses when all its buildings are destroyed.

**Not in v1** (moved to Version 2): Rebels faction, rank & commander powers, superweapons, fog of war, multiplayer, campaign.

### Progress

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

### Modules

#### Module 1: Project setup — ✅ Done
- [x] Godot project with folders: `models/`, `tools/`, `scenes/`, `scripts/`, `data/`, `ui/`, `tests/`
- [x] Input map (camera, selection, orders, control groups, hotkeys) stored in `project.godot`
- [x] Test map scene (ground, light, sky, fixed camera)
- [x] Script to install the tools (Godot + Blender `bpy`): `tools/setup.sh`
- [x] Script to rebuild the models: `tools/build_models.sh` (pipeline proven with a test model)
- [x] Script to run the tests: `tools/run_tests.sh` (headless test runner + smoke test)
- [x] Script to render screenshots: `tools/screenshot.sh`
- **Done when:** an empty map opens and runs without errors ✔

#### Module 2: Data and stats — ✅ Done
- [x] Unit, building and weapon stats in data files (`data/rules.json`, `data/weapons.json`, `data/factions/*.json`), not hard-coded
- [x] Armor types: Infantry, Light, Heavy, Building, Air
- [x] Weapon types: Bullet, Explosive, Fire, Anti-Air, with a damage chart against every armor type
- [x] `GameData` autoload: loads, fills defaults, validates, combat math (damage, DPS, time-to-kill), F5 reload in game
- [x] Stats sheet generated from the data: `docs/STATS.md` (`tools/stats_report.sh`)
- **Done when:** changing a number in the data changes the game without touching code ✔ (covered by tests)

#### Module 3: 3D models (Blender) — ✅ Done
- [x] One script per faction exports `.glb` files with team-color parts (`tools/blender/models_*.py`, shared parts in `kit.py`)
- [x] **Alliance:** Builder, Oil Truck, Marine, Missile Trooper, Hunter Tank, Rocket Artillery, Attack Helicopter
- [x] **Federation:** Builder, Oil Truck, Conscript, Flame Trooper, Heavy Tank, Siege Tank, Flak Truck
- [x] **Buildings (per side):** HQ, Power Plant, Barracks, War Factory, Refinery, defense (Missile Turret / Bunker), Alliance Helipad
- [x] **Map props:** Oil Field (with pump arm), 2 rocks, 2 trees, ruined building
- [x] Tank turrets are separate parts so they can rotate on their own (also rotors, radars, pump arm)
- [x] Named attachment points: `Muzzle` (weapon tip), `Exit` (unit spawn), `Dock` (truck unload)
- [x] `ModelUtils` (team recolor, part lookup, bounds) and a model gallery (`tools/gallery.sh`)
- **Done when:** every model loads in Godot at the right size and facing the right way ✔ (covered by tests)

#### Module 4: Map and terrain — ✅ Done
- [x] One 2-player map, **Desert Crossing** (200 × 200 m, point-symmetric): hills, rocky ridges, rim, roads,
      ruins, ~150 scattered trees and rocks. Defined in `data/maps/desert_crossing.json`, built at load time
- [x] Start positions, 2 oil fields near each base, 3 contested fields (centre and two flank corners)
- [x] Navigation mesh baked at load (~70 ms); ridges, rim and obstacles block movement
- [x] `GameMap` API: `height_at`, `ground`, `find_path`, `closest_walkable`, `get_bounds`, start/oil positions
- **Done when:** a test unit can reach any open spot on the map ✔ (grid of 800 open spots, all reachable)

#### Module 5: RTS camera and controls — ✅ Done
- [x] Angled top-down camera (`RTSCamera`); WASD / arrows / screen-edge pan, mouse-wheel / Page Up-Down zoom
      (view gets steeper as you zoom out), Q/E and middle-mouse-drag rotation, H jumps home; all smoothed
- [x] Camera stays inside the map edges and above the terrain
- [x] `screen_to_ground()` turns a screen position into a map point (used for clicks in Module 6)
- **Done when:** the whole map is easy to reach and look around ✔ (all corners reachable, map crossed in < 5 s)

#### Module 6: Selection and orders — ✅ Done
- [x] Click select, drag box-select, Shift to add, double-click selects all of a type
- [x] Control groups (Ctrl+1–9; press the number twice to centre the camera)
- [x] Right-click orders: move / attack / harvest / repair depending on target
- [x] Attack-move, stop, guard; selection circle and health bar on each unit
- [x] Players, game session, units with orders and a simple path-following mover (replaced in Module 7)
- **Done when:** a group of units can be selected and given orders smoothly

#### Module 7: Units: movement and behavior — ✅ Done
- [x] Pathfinding, separation so units don't overlap, rotating tank turrets
- [x] Unit states: idle, moving, attacking, guarding, dead
- [x] Helicopters fly above the ground and ignore obstacles
- [x] Vehicles turn before driving, accelerate and brake, lean with slopes; stuck units repath or settle
- [x] Death animation (infantry fall, vehicles tip and sink, helicopters crash), then removal
- **Done when:** 30+ units move together without getting stuck

#### Module 8: Combat and weapons — ✅ Done
- [x] Auto-targeting in range, fire rates (reload, bursts), idle units fight back, guard and attack-move engage
- [x] Projectiles: bullets, rockets, artillery shells, flame, anti-air missiles (homing vs. ballistic arcs, splash)
- [x] Damage uses the damage chart from Module 2; minimum range; air/ground targeting
- [x] Effects: muzzle flash, explosions, smoke, burning wrecks, death effects
- **Done when:** each unit wins and loses its expected matchups

#### Module 9: Economy
- [x] Oil Fields hold a fixed amount of oil
- [x] Oil Trucks loop between field and Refinery automatically
- [x] Money counter and build costs
- [x] Power: buildings use or produce power; low power slows production (the slowdown is applied by the production queues in Module 10)
- **Done when:** money goes up from harvesting and spending works

#### Module 10: Buildings and construction
- [x] Builder places buildings from a menu with a red/green ghost preview
- [x] Construction progress; Builder can repair damaged buildings
- [x] Production queues in Barracks, War Factory and Helipad, with rally points
- [x] Tech requirements (e.g. War Factory needs Barracks)
- **Done when:** a full base can be built from just an HQ

#### Module 11: HUD and interface
- [x] Top bar: money and power
- [x] Bottom panel: selected unit/building, build buttons, queue
- [x] Minimap (click to move the camera)
- [x] Alerts ("Base under attack", "Low power") and hotkeys
- **Done when:** a full game can be played with mouse and hotkeys, no debug keys needed

#### Module 12: AI opponent
- [x] Set build order, keeps trucks harvesting, keeps power positive
- [x] Trains a balanced army and attacks in waves
- [x] Defends its base and rebuilds lost buildings
- [x] Easy / Normal / Hard (speed and income)
- **Done when:** the AI plays a full game against an idle player and wins

#### Module 13: Game flow
- [x] Main menu → skirmish setup (faction, AI difficulty, color) → game
- [x] Pause menu, win/lose screens, end-of-game stats
- [x] Basic sound effects and music placeholders
- **Done when:** several games can be played in a row from the menu

#### Module 14: Testing, balance and export
- [x] Automated tests: economy, combat matchups, AI game outcomes
- [x] Performance check with 100 units on screen
- [x] Balance passes on costs, health and damage
- [x] Export builds for Windows, Linux and web (if supported)
- **Done when:** downloadable, playable builds exist

---

### Build order
1. **Foundation:** Modules 1 → 2 → 3 → 4 → 5 (map and camera working)
2. **Units fight:** Modules 6 → 7 → 8 (first combat sandbox)
3. **Economy and bases:** Modules 9 → 10 → 11 (playable against a target that doesn't fight back)
4. **Full game:** Modules 12 → 13 → 14 (AI, menus, polish)

### Change log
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
- **Module 29: mission scripting.** Missions are JSON files (`data/missions/`) holding the map, players
  (human, computer, or scripted), areas, tagged starting forces, objectives (primary or optional), a
  briefing and triggers (condition → actions). `Mission.check()` validates a file. The mission's brain
  checks triggers twice a second inside the fixed step, on the host only, and acts through a new `mission`
  command, so actions are logged: a replay without the brain plays the test mission to the same winning
  tick, and online clients get objectives, dialogue and the end as events (checked with a replica session).
  Mission state is saved. In the game: a briefing (the game waits behind it), an objectives box and
  subtitles; `-- mission=ID [nobriefing]`. Test mission "Outpost Zero": scout the ridge, which calls in
  reinforcements, then destroy the Federation outpost while a counter-attack comes; it plays through in
  about 45 s of game time, and it can be lost. Screenshots `docs/screenshots/module29_briefing.png`,
  `module29_objectives.png`. 5 new tests (197 total).
- **Module 30: campaign.** Three campaigns of six missions — Alliance *Operation Iron Dawn*, Federation *The
  Red Line*, Rebels *Sand and Fire* — built from six mission kinds: a raid with a small force, holding a depot
  against waves, a first base limited to the early buildings, a rescue, a full base against a computer
  player, and a four-player final with an allied computer player (and a supply convoy every 3 minutes so a
  war of attrition still ends). Rebel forces in the no-base missions are 1.5× bigger and bring RPG teams,
  since their units are weaker one for one. New mission features: `"base": true`, `"tech"` limits (respected
  by the build menu, production and computer players), the `built` condition, and the mission brain now
  waits until the starting forces are placed (found from a screenshot: a base mission ended in defeat at
  0:00). Main menu → Campaign (missions open in order, best time and optional objectives kept in
  `user://campaign.cfg`), and the victory screen offers Next mission. Missions are generated by
  `tools/campaign/make_missions.py`, which keeps every area on open ground. `MissionAutopilot` plays a
  mission in the player's seat (a hard computer player runs the base where there is one); with it
  `tools/campaign_check.sh` won all 18 missions (raids 0:37–1:09, holds 4:30, first bases 3:56–4:48,
  rescues 0:38–1:20, counter-offensives 5:20–10:22, finals 7:19–9:40 of game time). Screenshots
  `docs/screenshots/module30_campaign_menu.png`, `module30_foothold.png`. 5 new tests (202 total).
- **Module 31: fog of war.** `FogOfWar` keeps per-team visible/explored grids (4 m cells, every 0.25 s) and
  remembers enemy buildings where they were last seen. Terrain shader dims explored ground and blackens
  unexplored ground; hidden enemies are not drawn, selectable or targetable; the minimap draws the same fog.
  Computer players only see what their team sees and scout toward enemy starts when they know of no target;
  with fog on, a hard AI still beat an idle player (7:43 of game time). Online, the host sends each team its
  own filtered deltas and full state. Fog is saved; on by default, off in the sandbox or with `nofog`.
  Bug found while testing: a client updated its fog before creating new entities, so they stayed hidden for a
  tick. The superweapon test now waits for the navigation rebake before placing units (a slow rebake had
  moved them out of the blast once in the full run). Screenshot `docs/screenshots/module31_fog.png`. 7 new
  tests (209 total).
