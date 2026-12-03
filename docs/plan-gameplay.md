# Gameplay plan

This plan builds every idea in `docs/gameplay-review.md` and remakes the maps to suit them. It's split into five releases, so each one can be played before the next starts.

Each milestone runs in a fresh `builder` agent briefed with this file and that milestone. A builder runs only the checks listed for its milestone: `tools/run-tests.sh` with the named tests, plus any new test it adds. Full suites, `bot-match.sh` runs, device checks and the reviewer wait for the release step at the end of each part.

Milestones marked (Opus) touch determinism, netcode or map design and stay on Opus. The rest can use Sonnet.

Rules for every milestone:
- The sim stays deterministic. New state goes in `get_state`/`set_state` and the snapshot, and nothing reads wall-clock time or an unseeded random number.
- Bump the protocol version in `scripts/net/match_protocol.gd` whenever the snapshot or commands change.
- New controls get a keyboard, gamepad and touch binding, and touch must fit the Android layout.
- Bots learn every new mechanic in the same milestone, or the next one says so.
- No text over waypoints or objects, in the world or on the HUD. A waypoint is its icon only, and it changes shape, fill or pulse to show state.

## Part 1: Foundations and Portage (0.19)

### M1 Map kit (Opus)
The maps are now one hand-written script each (`scripts/world/ochre_fold.gd` and the others), all built on `game_map.gd` and `terrain.gd`. M1 makes a shared map kit, so the remakes and the daily and Expedition maps all come from the same code.
- Add `scripts/world/map_spec.gd`, a map described as data: size, seed, height layers (ridges, mesas, basins, cliffs, channels), base sites, lanes, flag and pod sites, hold points, vehicle pads, prop sets, palette and world features (see M2).
- Add `scripts/world/map_builder.gd`, which turns a spec into terrain, the route graph and base layout through the existing `GameMap` interface (`height_at`, `spawn_point`, `flag_rest`, `add_base_power` and the rest).
- Bake routes for a spec at load when there's no `.routes` file, fast enough for a phone, with a time budget test.
- Add a check, `map_spec_test.gd`, that any spec yields reachable flags and bases from both spawns, no spawns or pads inside a blocker, and lanes the route graph can follow.
- Rebuild Ochre Fold as a spec to prove the kit. Its layout can change.
- Checks: `map_spec_test`, `map_test`, `terrain_test`, `ochre_fold_test`, `route_test`.

### M2 World state (Opus)
One synced channel for things that change during a match.
- Add `scripts/sim/world_state.gd`, owned by `Match`. It holds a tide level, a wind vector, a visibility distance and a low-resolution wear grid (for M8). Each one is driven by a seeded timeline in the map spec.
- Send it in the snapshot as a small delta, and the wear grid as changed cells only.
- Soldiers, projectiles and vehicles can read wind and water level. Nothing uses them yet.
- Checks: a new `world_state_test.gd` (the same seed gives the same timeline, and a snapshot round trip matches), plus `online_match_test`.

### M3 Cargo weight
- `flag.gd` gets a mass. While someone is carrying it, `soldier.gd` adds that mass to the carrier. Downhill ski speed goes up a little, while jet thrust and uphill speed go down. Heavy armour feels it least. Put the numbers in `movement_tuning.gd`.
- Cargo weight is on in CTF and Haul. A Match setting, "Classic flag", turns it off for a plain Tribes-style CTF.
- HUD: a weight marker while carrying.
- Bots: `team_commander.gd` picks a runner by armour and route, and `route_planner.gd` scores routes by height for a loaded carrier, preferring downhill hauls.
- Checks: `flag_test`, `ski_test`, `jetpack_test`, `commander_test`, plus new cases for the speed changes.

### M4 Handoffs (Opus)
- Throw the flag: a short lob, with a catch radius and window. Teammates catch it, while the enemy can knock it down or catch it to take it. A dropped throw follows the normal drop rules.
- Swap at a touch: walk into a teammate and press Use to pass it.
- Controls: a "Pass" action on keyboard, gamepad and touch.
- Bots: an "I'm open" call, a "Pass to me" order, relays planned by the commander along a lane, and escorts that line up to catch.
- Score: a Pass column in `match_results.gd`, and a capture credits the passer with an assist.
- Checks: `flag_test`, `throw_test`, `orders_test`, `control_test`, `control_online_test`.

### M5 Tow line (Opus)
- A Tern Sled or Morrow Ferry hooks a dropped or carried flag on a cable, a spring joint with a length limit simulated in the sim.
- The cargo swings and drags on the ground. A hit on the cable or the cargo knocks it loose. A towed flag can't be captured until a soldier takes it off the hook at the stand.
- Bots: a ferry or sled crew picks up the runner or the cargo when the commander calls a tow.
- Checks: `vehicle_test`, `vehicle_bots_test`, `flag_test`, plus a new `tow_test.gd`.

### M6 Haul mode
- A new mode in `match_settings.gd`: one neutral cargo pod spawns in midfield. Deliver it to the enemy drop to score, after which it respawns after a delay. It uses cargo weight, passing and towing.
- Add it to `hold_point.gd` style map sites (pod spawn and two drops), server rotation, the dashboard, the menus and the bot commander's roles.
- Checks: a new `haul_test.gd`, plus `menu_test` and `commander_test`.

### M7 Drafting
- A soldier skiing within a cone behind a teammate gets less drag, scaled by distance and speed. The tuning goes in `movement_tuning.gd`.
- A faint trail effect shows behind a skier you can draft.
- Bots: escorts ski in the draft spot when they can.
- Checks: `ski_test`, `bot_move_test`.

### M8 Worn ski lines (Opus)
- Skiing on snow or sand wears the grid from M2. Worn cells have a lower ski friction, up to a cap, and fade slowly.
- Draw it as a decal or vertex tint that's cheap on Mali GPUs. Add a Low setting that draws it but keeps the friction.
- Bots: `route_planner.gd` gives worn cells a small bonus.
- Keep the wear in a snapshot small. M2 measured up to 4.3 KB with 32 skiers, which splits into several UDP fragments. Send fewer or coarser cells so a snapshot fits in about 1.2 KB.
- Checks: `ski_test`, `world_state_test`, `terrain_test`, plus a frame-time check on the test map.

### M9 Map features
These use M2.
- Tide: a water plane rises and falls on a timer. Deep water slows soldiers and stops ski speed, and vehicles can't drive through it. Bot routes block water cells while they're flooded.
- Storm: the fog and visibility distance close in, so sensors and the jammer matter more. The HUD shows when one is coming.
- Wind: a vector pushes jets, slow projectiles (mortar, grenades, plasma) and aircraft, shown by a windsock on each base and particle streaks.
- Checks: `world_state_test`, `vehicle_test`, `weapon_test`, `route_test`.

### M9a Vehicle lineup (Opus)
- Ferry tow: while towing, the Ferry is held to about one cable length above the ground, and flying hulls feel the flag's weight more than ground ones.
- Lineup per map: MapSpec lists its pads (kind, team or neutral, position, facing) in place of the fixed five-pad row. Defaults by size: small maps get Sled, Needlewing and Crawler; medium get all five; large get all five plus a forward Sled pad at the relay point. Non-kit maps keep today's row until they're remade.
- Respawn per vehicle: Sled 12 s, Needlewing and Ferry 25 s, Kite and Crawler 40 s.
- Crawler: hooks the Haul pod (not the flag) with almost no slowdown.
- Kite: a second seat as tail gunner with their own weapon, and a ground marker where bombs will land. In Haul, bots send it at pod carriers and tow cables.
- Haul: a neutral Sled pad near the pod, unpowered, either team can take it.
- Pad rules for the map check (`spec_problems()`): the Sled pad within 60 m of the stand, aircraft pads on open ground with a clear climb, ground pads above the high-water line, and no pad close enough to board straight off the flag stand.
- Checks: `vehicle_test`, `vehicle_bots_test`, `tow_test`, `haul_test`, `map_spec_test`.

### M9b Shoal Skiff
- A 2-seat hover skiff: the driver, and a rear seat with its own weapon that can catch passes. It's the only ground hull that rides over tide water. Wind pushes it, it tows, and skiers behind it get a draft.
- Offered on tide and wind maps in place of the Crawler. It uses the existing driving controls and touch layout.
- Model in the style of `vehicle_look.gd`. Bots drive it like the Sled, and crew it.
- Screenshots of the model and of it on water.
- Checks: `vehicle_test`, `vehicle_bots_test`, `tow_test`, plus a new Skiff case for water.

### M9c Cairn Dray (Opus)
- A slow ground cart: 2 seats and 600 HP. Parked, it unfolds into a forward inventory station and a team respawn point, and it folds up again to move. Deploy sits on PACK's place on touch.
- It can carry the Haul pod in its bed, where a shot can knock it out.
- Large maps only, one pad per team.
- Bots: the commander sends a crew to park it at a forward spot on a lane, defends it, and uses it to carry the pod in Haul.
- Screenshots folded and unfolded.
- Checks: `vehicle_test`, `vehicle_bots_test`, `station_test`, `haul_test`, plus a new `dray_test.gd`.

### M10 to M12 Map remakes (Opus)
Remake every map on the kit, designed for cargo weight, passing, towing, drafting and Haul. Each map gets:
- at least one long downhill haul and a hard uphill return
- a natural relay point
- a tow lane for the Sled and Ferry
- pod and drop sites for Haul and hold points for Capture and Hold
- one world feature where it fits
- its vehicle pads placed by the M9a rules, with the Skiff on tide and wind maps and the Dray on large maps (the tide on Gannet Reach, a storm on White Signal, wind on Glass Ravine or Copper Steps)

Do them in three batches, each with its own drills updated, routes baked and screenshots in `/srv/downloads/temp/debug/portager/maps/`:
- M10: Ochre Fold, Saltwake Flats, Gannet Reach.
- M11: White Signal, Glass Ravine, Copper Steps, Caldera Relay.
- M12: Nightline Foundry, Greenfall Terraces, Beacon Wreck. Also remake the practice and drill maps on the kit and replace the old map scripts.

Keep every map name and saved-setting key as it is, so saved choices still work.
- Checks per batch: `map_spec_test`, `map_test`, `arena_map_test`, `route_test`, plus the per-map tests.

### M13 Training and the ladder
- New drills: Cargo run (a downhill haul with weight), Pass and catch, and Tow pickup.
- The bot ladder gets a Haul round.
- "How to play" covers the new controls.
- Checks: `training_drill_test`, `bot_ladder_test`, `menu_test`.

### 0.19 release step
Full `run-tests.sh`, `check-online.sh`, bot matches on every map and mode, the reviewer on the whole Part 1 diff, and the "before the next release" list in HANDOFF.md, on hardware and in a human match.

## Playability (0.21)

Before Part 2, `docs/plan-playability.md` (P1 to P10) works on bot scoring, match flow, feel, records and getting started. Parts 2 to 4 each move back one release, and P9 reorders Part 2 to start with the daily map.

## Part 2: Ghosts and daily maps (0.20)

Part 2 runs M18 Daily map, then M16 Ghosts and time trials, then M14 Match recording, M15 Replay viewer and M17 Ghost raids. The daily map and time trial come first since a ghost is a position track and needs no recording.

### M18 Daily map (Opus)
- The date seeds a map spec through a spec generator (`scripts/world/map_generator.gd`) that picks a layout, height layers, sites, palette and one world feature, all within the M1 checks. A seed that fails them moves to the next one.
- A Daily menu entry offers a quick CTF or Haul match with bots on that day's map, and its time trial once M16 is in.
- It needs no server: every copy builds the same map from the date. Your best daily times are saved locally.
- Share code: a short text code holding the date and your time, plus, once M16 is in, a ghost file you can export and send. A friend imports it to race you. Nothing goes online.
- Checks: a new `map_generator_test.gd` (300 seeds all pass `map_spec_test` and bake within budget), plus `time_trial_test` once M16 has added it.

### M16 Ghosts and time trials
- A flag-run time trial on any map, and on M18's daily map: grab, carry and capture alone, timed.
- Save your best run as a ghost (a position track, not a full sim) and show it as a see-through runner. Ski practice gets ghosts too.
- Checks: `ski_practice_test`, plus a new `time_trial_test.gd`.

### M14 Match recording (Opus)
- Record a match as its start settings and seed plus the command stream, using the existing command replay. Save it to the user-data folder, keeping the last 20 matches.
- A version check means a recording from another build is listed but won't play.
- Checks: a new `recording_test.gd` (record a bot match, play it back and get the same final state hash).

### M15 Replay viewer
- Replays menu: play, pause, speed control, skip to the next capture, and a camera that follows any player or flies free.
- Touch and gamepad controls for the viewer.
- Checks: `recording_test`, `menu_test`.

### M17 Ghost raids
- Bots can follow a recorded human route in place of their own planning. "Ghost raid" practice sends your best capture route, or one from a replay, at your defence.
- Checks: `bot_move_test`, `route_test`.

### 0.20 release step
As for 0.19, plus a check that recordings play on Android and in the browser.

## Part 3: Commander (0.21)

### M19 Commander map
- An interactive team map: drag a lane for a bot or squad, set a raid target and drop pings. It works with touch, mouse and gamepad.
- It's also on a full-screen hold or toggle in the normal game.
- Checks: `orders_test`, `tactical_test`, `commander_test`.

### M20 Duo lower screen
- The commander map from M19 runs on the Duo's lower display (`duo_panel.gd` and the plug-in), so you can give orders with your thumb while you play.
- Checks: `main_scene_test`. Testing on the Duo itself waits for the release.

### M21 Commander seat (Opus)
- A dedicated server offers one commander seat per team: a client with no soldier that sees the team's sensor picture and uses the commander map. A phone or browser can join as one.
- Protocol: a commander join type and order commands from it. The server checks the orders the same way it checks players' orders.
- Checks: `online_match_test`, `control_online_test`, plus a new `commander_seat_test.gd`.

### 0.21 release step
As for 0.19, plus a human match with a commander on a phone.

## Part 4: Expedition (0.22)

### M22 Your tribe
- A saved squad of named bots (6 to 10). Each one has an armour, a favourite role and traits that change `bot_brain.gd` and `bot_combat.gd` settings: aim, nerve, route choice, vehicle skill.
- They gain experience from what they do in a match and may pick up or lose a trait. A badly hurt bot sits out the next match.
- Checks: a new `tribe_test.gd`, plus `bot_fight_test`.

### M23 Expedition run
- A world map of 8 to 12 matches on spec-generated maps, with branching paths. Each one is a mode and an enemy tribe with its own traits.
- You earn salvage to spend between matches on gear, vehicle pads, healing or recruits. Losing a match costs supplies, and running out ends the run.
- It saves between matches, and a run takes about an hour.
- Checks: a new `expedition_test.gd` (a seeded run can be generated, saved and loaded, and the rewards are applied).

### M24 Expedition content and tuning
- Events between matches, a hard final map, enemy tribe styles (raiders, turtlers, haulers) and difficulty settings.
- The bot ladder moves inside Expedition, or stays as the short version.
- Checks: `expedition_test`, plus seeded headless Expedition runs with bots playing your side, to check the balance.

### 0.22 release step
As for 0.19, plus a full Expedition run on Android.

## Decided
- Map names and setting keys stay the same.
- No always-online services: daily maps, ghosts and boards work offline, with share codes and files for comparing with friends.
- Cargo weight is on in CTF by default, with a Classic flag setting to turn it off.

## Maybe one day
- Online board for daily maps and time trials, as a small service on the VPS that stores names and times only.
- Server hardening: run the container as a normal user with a read-only filesystem except `/state`, `cap_drop: [ALL]`, `no-new-privileges` and memory and CPU limits. Make `compose.bridge.yml` the default, put TLS in front of the WebSocket, and limit connections per IP, packet rate and idle clients. Keep the dashboard on `127.0.0.1` behind an SSH tunnel or WireGuard.
