# Playability plan

This plan makes matches play better before Part 2 of `docs/plan-gameplay.md` starts. It covers seven things found in a review after 0.20.0: bots rarely score, matches have no start or climax, speed doesn't feel fast, good plays go unnoticed, death shows nothing useful, nothing carries over between matches, and a new player gets everything at once.

It ships as 0.21. Parts 2 to 4 of the gameplay plan each move back one release, and Part 2 starts with the daily map (see P9).

The rules from `docs/plan-gameplay.md` apply here too: each milestone runs in a fresh `builder` agent, the sim stays deterministic, new state goes in `get_state`/`set_state` and the snapshot, the protocol version goes up when the snapshot or commands change, new controls get keyboard, gamepad and touch bindings, and there's no text over waypoints or objects. Milestones marked (Opus) touch bots, determinism or netcode and stay on Opus. The rest can use Sonnet.

## Bots that score

### P1 Bot match baseline and stuck fixes (Opus)
- Add a `--summary` option to `tools/bot-match.sh` that runs every map in CTF and Haul over seeds 1 to 8 and writes one table: captures or hauls, grabs, returns, longest stuck time and time to first capture, per map.
- Run it on HEAD and save the table in `/srv/downloads/temp/debug/portager/bots/playability/baseline/`. This is the number P2 and P3 have to move.
- Fix the stuck regressions from the 0.19 rerun: Glass Ravine Haul, Beacon Wreck CTF and Caldera Relay CTF. Try the old ski friction from before 2b936c2 first, as the handoff suggests. If the old friction fixes it, give bots their own friction ease or fix the routes, but keep the player's feel.
- Fix the zero-length floor normal in `Soldier._along_ground()` from the six-hour run.
- Checks: `bot_move_test`, `route_test`, `ski_test`, `bot-check.sh` seed 1 on the three maps.

### P2 CTF attack (Opus)
Target: two even Normal bot teams average a capture every 4 to 6 minutes on every map, and every map gets at least one capture across 8 seeds in 10 minutes.
- Offence waves: the commander holds raiders until there are 3 or more, then sends them together with the runner, so turrets and defenders split their fire.
- Generator raid: when the enemy stand has powered turrets, the commander can send a pair at the generator first and time the run for when power drops. Try this before a bigger turret group (the turret group result is in `bots/turret-group/`).
- If the target still isn't met, tune turrets down a step (range, or 20 every 1.2 s) and check with people at the release step that they still stop a lone attacker.
- Add a captures floor per map to `bot-check.sh` so later changes can't quietly bring back 0 to 0 matches.
- Checks: `commander_test`, `orders_test`, `tactical_test`, `bot_fight_test`, plus the P1 summary run compared to the baseline.

Result: tactics didn't reach the target and were dropped. Waves, generator raids and staging further out all gave 13 to 16 captures on Glass Ravine, Greenfall and Ochre Fold over 8 seeds, against 15 before. Carriers jetting out of the enemy base under fire landed (3f95f96) and gave 18. Runners grab at a median of 39 health and chasers kill most of them within 60 m of the stand. Turrets off gave 15 to 21, and Classic flag gave 15, so neither turrets nor cargo weight is the cause. The target is dropped for now: P4's shorter matches and overtime cover the long 0 to 0 match, and players do most of the scoring. Glass Ravine's low grab count is a map fix for later. Runs are in `/srv/downloads/temp/debug/portager/bots/playability/p2/` and `p2-classic/`.

### P3 Haul delivery (Opus)
Target: a haul every 4 to 6 minutes in even bot matches, on every map.
- Find out why carriers stop 5 to 45 m short of the drop: look at the carrier samples from `bot_match --out` near the drop, and fix what they show (route ends, drop radius, escorts pulling the carrier aside, the carrier turning to fight).
- Give a carrier near the drop priority to finish over fighting or handing off.
- Look into Glass Ravine Haul's matches with no grabs.
- Add the missing voice line for taking the pod.
- The ladder's Haul round can now be lost. Check its bots on Normal are a fair fight.
- Checks: `haul_test`, `commander_test`, `bot_ladder_test`, plus the P1 summary run.

Result: the target isn't met. The full Haul pass gave 44 hauls in 80 matches against 54 in the baseline, within match-to-match spread. Carriers live a median 10 s and gain a median 16 m toward a drop about 300 m away, and 63% die with no teammate within 30 m, mostly to chasers. The carrier stopped jetting 65 m out and walked the rest; now within 80 m it jets on to 10 m, doesn't pass and doesn't route round the drop's guards (7e7e7c0). That left the share of carriers within 80 m who deliver the same, 0.15 before and 0.16 after. Leaving a loose pod to a healthier teammate further away raised grab health but not hauls, and was dropped. Bots now say "I've got the pod". Glass Ravine had no matches without grabs; its pod is on the south ledge 40 m up, first reached at about 70 s against 20 to 30 s elsewhere, a map fix for later. The ladder round (5v5 Ochre Fold, 5 minutes) had a haul in 11 of 16 matches, 7 to 4 between the sides, so it can be lost. At 5v5 hauls come about every 4 minutes, so the crowd round the pod at 8v8 is most of the problem. For Dan: a larger `MapSpec.DROP_SHARE` (0.6 puts the drop about 80 m nearer the middle) would likely raise hauls several times over. Runs are in `/srv/downloads/temp/debug/portager/bots/playability/p3/`.

Drop share: moving the drops from 0.42 to 0.6 of the way to the middle took hauls from 44 to 130 over 80 bot matches (`p3-drop06/`). Nightline Foundry keeps 0.42, as its drop at 0.6 sits among the sheds and fails the map checks. Gannet Reach now gets nearly 5 hauls a match and Copper Steps still 0.25; check both with people.

## Match flow

### P4 Countdown, overtime and match length (Opus)
- Countdown: a match starts with 3 seconds where everyone has spawned and can look and change loadout but can't move or fire. The HUD shows 3, 2, 1 and plays `countdown.wav`, then `match-start.wav`. Online, the countdown is part of the snapshot, and a dedicated server runs it at the start of each round. Drills and ski practice have no countdown.
- Overtime: when time runs out with the scores level in CTF or Haul, the match goes on until the next capture or haul, up to 3 minutes, then it's a draw. The HUD shows OVERTIME in place of the clock, with a sting. Capture and Hold gets no overtime.
- Match setup gets an `Overtime` switch, on by default.
- Default match length: 12 minutes and 3 captures, the same as the dedicated server. Everyone moves to it once: a saved time and capture limit from before 0.21 is replaced on first load, and after that saved choices stick.
- End card: add `Next map`, which restarts with the same settings on the next arena in the list.
- Bump the protocol version.
- Checks: `flag_test`, `haul_test`, `online_match_test`, `menu_test`, `sound_test`, plus a new `match_flow_test.gd` (the countdown holds movement and fire for exactly its ticks, overtime ends on the next capture, a draw after 3 minutes, a state round trip during both).

Result (07c24bf): built as planned, protocol 14. The dedicated server's own default stays 20 minutes and 5 captures, set by its environment. A player who rejoins while a new server round loads may miss its countdown. Screenshots in `/srv/downloads/temp/debug/portager/p4/`.

## Feel

### P5 Speed and field of view
- Settings, `Field of view`: 60 to 110, default 75 on touch and 90 on desktop. It applies on foot. Vehicle cameras keep their own framing.
- Speed widening: above 30 m/s the view widens by up to 10 degrees at 70 m/s, eased in and out. A `Speed effects` setting turns it off along with the streaks.
- Speed streaks: faint lines at the screen edges above 45 m/s, cheap enough for Mali GPUs. None in menus or replays.
- Wind rush: a wind sound whose volume and pitch follow your speed, in `game_audio.gd`.

Result: built as planned. `Field of view` (60 to 110, default 90, 75 on mobile) and `Speed effects` are in Settings. The gun moves and scales with the field of view, vehicle chase cameras stay at 75. Widening is `SpeedFx.widening()`, streaks are one screen shader (`shaders/speed_streaks.gdshader`), and the wind loop is synthesised and fades in from 8 to 65 m/s at most -8 dB. New `speed_fx_test`. Ochre Fold at 60 m/s, effects on against off: render cpu 2.17 against 2.03 ms, gpu 1.63 against 1.66 ms on this desktop. `main_scene_test` fails "every bot but defence has set off" on the commit before P5 too. Screenshots in `/srv/downloads/temp/debug/portager/p5/`.
- Checks: `main_scene_test`, `menu_test`, `sound_test`, plus a frame-time check on a large map at speed. Screenshots at rest and at 60 m/s.

### P6 Death view
- When you die, the camera turns from your body to whoever killed you and holds on them for 2 seconds, then back to your body until you respawn. A turret, mine or vehicle gets the same treatment. Falls and self-kills stay on your body.
- A small line at the bottom: the killer's name, weapon and health left. If the killer is out of sight, the camera only turns toward them.
- Online, the killer's position comes from the replica.
- Checks: `combat_feedback_test`, `main_scene_test`, `online_match_test`.

Result: built as planned, no protocol change. The camera keeps its own copy of the killer from `killed` and reads positions from the match, so online it follows the replica's poses. Mines and vehicle kills credit a soldier, so they use the soldier, or the hull if they're aboard. Screenshots in `/srv/downloads/temp/debug/portager/p6/`.

### P7 Callouts and awards
- Callouts: a short banner and sound for you, plus a feed line for your team, on a midair disc kill, a kill from over 150 m, a return within 40 m of the enemy stand, a capture or haul above your top speed so far this match, a flag stop by a pass catch, and a double kill within 3 seconds. One banner at a time, with a 2-second gap between them.
- New match stats in `match_results.gd`: midairs, top speed, longest pass and fastest capture (grab to capture). They go in `get_state`/`set_state` and the snapshot, so bump the protocol version.
- Awards: the results board shows up to four of these, each going to one player: Top runner (captures and hauls), Fastest skier (top speed), Sharpshooter (midairs and long kills), Anchor (returns and stops), Mechanic (repairs) and Playmaker (passes and assists). A tie goes to the earliest.
- Bots earn callouts and awards too, so the board isn't only about you.
- Checks: `combat_feedback_test`, `flag_test`, `throw_test`, `online_match_test`, `menu_test`.

Result: built as planned, protocol 15. The match sends a `callout` signal that online clients get as a server event, and the new stats go in the snapshot only for soldiers whose stats changed in the last second. A midair is a splash weapon's direct hit on an airborne enemy, and a pass stop is touching an enemy pass in flight, or taking the pod from an enemy pass. A speed cap needs at least 20 m/s and your top speed so far. Awards rank by the winner's result against a mark per award (1 capture, 40 m/s, 2, 3, 3, 3). New `callouts_test`. Screenshots in `/srv/downloads/temp/debug/portager/p7/`.

## Coming back

### P8 Records
- A local profile in the user-data folder: lifetime matches, wins, captures, hauls, kills, passes, midairs and hours played, plus personal records for top speed, fastest capture, longest pass, longest kill and most captures in a match, each with its map and date.
- Only matches you play count, not replays or drills. Online matches count too.
- A `Records` stop on the title trail map. A new record gets a callout at the end of the match and is marked on the results board.
- Checks: `menu_test`, plus a new `records_test.gd` (a finished match updates the profile, a record only goes up, a corrupt file is reset rather than crashing).

Result: built as planned, no protocol change. The profile is `user://profile.cfg` (`Profile`), filled at match end by `MatchRecorder` in the main scene, so only local and online matches you play count, ladder rounds included. The longest kill is tracked on the UI side from the `killed` signal, any weapon but mines. Hauls count as captures for Most captures. A new record queues a NEW RECORD banner, drawn under the end card since the card covers the banner's usual place, and the results board gets a "Record" line under the awards. A headless run skips recording unless a test has set `Profile.path`. Records is stop 3 and the seven stops fit at 1280x720, 1024x768 and 800x360. New `records_test`. Screenshots in `/srv/downloads/temp/debug/portager/p8/`.

### P9 Reorder Part 2
- Update `docs/plan-gameplay.md`: Part 2 goes M18 Daily map, then M16 Ghosts and time trials, then M14 Match recording, M15 Replay viewer and M17 Ghost raids. The daily map and time trial don't need recording, since a ghost is a position track.
- No code. Do this with P8.

Result: Part 2 in `docs/plan-gameplay.md` now runs M18, M16, M14, M15, M17 with the one-line reason. M18's time trial, ghost file and `time_trial_test` now say "once M16 is in", and M16 also covers the daily map.

## Getting started

### P10 First-time hints and Quick match
- Hints: the first time something comes up, one feed line says what to do, in your own control scheme's words. Your first flag grab ("Carry it to your stand. Press Pass to throw it"), first time near a friendly vehicle, first low energy, first death (loadouts), first tide, storm and wind, first time near a cache, a jump pad or a station, and the first time you could draft. Each shows once and is saved. Settings, `Show hints`, on by default, with a button to show them again.
- The hints go in the feed, not over the world or under controls.
- Quick match: a `Quick match` stop at the top of the title trail map. One tap starts CTF on a small or medium map you haven't played lately, 5v5 against Normal bots, with your last loadout. Haul and Capture and Hold join the pick after you've played them once.
- Checks: `menu_test`, `main_scene_test`, plus a new `hints_test.gd` (each hint shows once, the saved flags survive a restart, hints follow the control scheme).

Result: built as planned, no protocol change. `Hints` (11 hints) is polled by the HUD every 0.25 s, one at a time with a 3 s gap, and shows in the feed for 12 s with a wider line; shown flags, `Show hints`, the last 3 maps and modes played are in the settings file, and `Reset hints` is a button in Settings. Drills and ski practice have no HUD so no hints; there's no online spectating yet. `QuickMatch` picks CTF on the seven small or medium arenas from the saved recent maps and modes, so it's deterministic. The stop is labelled Quick, stop 1, and the eight stops fit at 1280x720, 1024x768 and 800x360. The P8 NEW RECORD banner is now lines in the end card. New `hints_test`. Screenshots in `/srv/downloads/temp/debug/portager/p10/`.

## 0.21 release step
- Full `run-tests.sh`, `check-online.sh`, the P1 summary run on every map and mode against the baseline, and the reviewer on the whole diff.
- A human playtest: the "before the next release" list in HANDOFF.md plus the countdown and overtime online, the FOV range on a phone and a PC, the death view, the callouts not getting in the way, and Quick match on touch and gamepad.

## Decided
- Turrets stay at 20 every 1.0 s. P2 showed they aren't the cause.
- The new default match length applies to everyone once.
- Overtime ends on the next score, or in a draw after 3 minutes.
