# Portager

Ski down the hills, jet over the ridges and bring the other team's flag home. You can fly a gunship to cover the runner or go in on foot and knock out the enemy generator.

Play Capture the Flag, Capture and Hold or Haul on Android, Linux, Windows, macOS or in a browser. Play up to 8v8 locally or 16v16 on a dedicated server. Bots fill the empty slots, drive and fly vehicles, repair the base and take orders.

Let me know what works and what doesn't [on my Discord](https://discord.gg/9Wun47jGC6), or open an issue here.

Enjoy,<br>
Dan

---

## Gameplay

![Skiing and jetting along ski lines on White Signal, a flag run on Greenfall Terraces, a Needlewing taking off on Gannet Reach and a pod carry on Glass Ravine](docs/images/gameplay.gif)

## Screenshots

<table>
  <tr>
    <td align="center" colspan="2"><img src="docs/images/title-trail-map.png" width="806" alt="The title screen, a trail map with a numbered stop for each menu item" /><br>Title screen</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/ski-jet.png" width="400" alt="A Lime soldier skis and jets down a slope beside ski lines worn into the snow" /><br>Skiing on White Signal</td>
    <td align="center"><img src="docs/images/flag-jet-escape.png" width="400" alt="A Blue runner carries the Lime flag away from a blast as a teammate follows" /><br>Flag escape on Greenfall Terraces</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/haul-pod-carry.png" width="400" alt="A Blue soldier carries the pod along the ravine floor with a teammate beside them" /><br>Haul on Glass Ravine</td>
    <td align="center"><img src="docs/images/skiff-high-tide.png" width="400" alt="A Lime Shoal Skiff crosses the flooded flats at high tide as a shot flies past" /><br>Shoal Skiff at high tide on Gannet Reach</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/dray-dune.png" width="400" alt="A Lime Cairn Dray drives over the crest of a dune at dusk" /><br>Cairn Dray on Beacon Wreck</td>
    <td align="center"><img src="docs/images/bomber-strike.png" width="400" alt="A Blue Cinder Kite flies low over the field as its bomb bursts among Lime soldiers near the pod" /><br>Bombing run on Gannet Reach</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/dust-storm.png" width="400" alt="A Blue Needlewing flies through a dust storm as a shot bursts beside it" /><br>Dust storm on Ochre Fold</td>
    <td align="center"><img src="docs/images/tank-ambush.png" width="400" alt="A Blue Basalt Crawler crests a dune as a disc bursts beside it" /><br>Crawler under fire on Ochre Fold</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/turret-defence.png" width="400" alt="A Blue turret guards the flag stand as a Lime raider reaches the inventory station" /><br>Turret defence on Copper Steps</td>
    <td align="center"><img src="docs/images/touch-controls.png" width="400" alt="A first-person fight with the touch controls showing, a Blue soldier firing at a Lime one" /><br>Touch controls on Greenfall Terraces</td>
  </tr>
</table>

---

## Install

Portager is available for Android, Linux, Raspberry Pi OS, Windows and macOS. You can also play in a browser.

[F-Droid](https://hunke.ws/fdroid/) · [apt repo](https://hunke.ws/apt/) · [Play in browser](https://play.hunke.ws/portager/) · [GitHub releases](https://github.com/roge-rm/Portager/releases)

- Android 7.0 and up, on 32-bit or 64-bit ARM. Add my F-Droid repo and install Portager, or open the APK.
- Debian 13 on 64-bit x86 and Raspberry Pi OS Trixie on 64-bit ARM. Add my apt repo and run `sudo apt install portager`, or download the matching Debian package and open it with your package installer. The x86 build needs OpenGL 3.3 and the Pi build uses OpenGL ES 3.0.
- Steam Deck and other x86-64 Linux PCs. Download the AppImage, make it executable and open it. On Steam Deck, add it as a non-Steam game in Desktop Mode to launch it from Gaming Mode.
- Windows on 64-bit x86. Unzip the download and open the game.
- macOS on Intel or Apple Silicon. Unzip the download and open the app. The app is ad-hoc signed and may need approval in Privacy & Security.

Android supports touch, gyro aim and gamepads. Linux supports a mouse and keyboard or a gamepad.

Choose Xbox or Nintendo under Gamepad layout in Settings. On the Retroid Pocket Duo, the bottom screen shows a different splash image on each launch, the live team map during a match and the results at the end of the round.

## Playing

The title screen is a trail map with a stop for each menu: `Quick`, `Play`, `Training`, `Records`, `Online`, `Settings` and `How to play`.

`Quick` starts a 5v5 Capture the flag match against Normal bots on a small or medium arena you haven't played lately, with your last loadout. Haul and Capture and hold join the pick once you've played them.

Open `Play` to set up a local match. Pick one of ten arenas and a mode: Capture the flag, Capture and hold or Haul. Pick Lime or Blue. Set the number of bots and their skill for each side. Set the time and capture limits, 12 minutes and 3 captures to start with. Local matches go up to 8v8.

Each match starts with a 3 second countdown. You can look round and change your loadout, but you can't move or fire until it ends. When time runs out in Capture the flag or Haul with the scores level, the match goes to overtime: the next capture or haul wins, and after 3 more minutes it's a draw. Turn off `Overtime` in `Match setup` if you don't want it. At the end, `Next map` plays the same setup on the next arena.

The first time something comes up, like a flag grab, a storm or a jump pad, a line in the feed says what to do. Turn off `Show hints` in `Settings`, or press `Reset hints` to see them again.

Open `Training` to learn the game.

- `Ski practice` is a downhill course. Hold jump on the way down a hill. Jet over the next rise. Let go of jet to refill your energy. You can reset the run. The game saves your best time.
- `Drills` are short challenges: Air shots, Flag run, Restore power, Jet landing, Cargo run, Pass and catch and Tow pickup. Jet landing shows your landing speed.
- `Bot ladder` is four rounds against bots: Ski practice, Capture the flag, Capture and hold and a Haul round on Ochre Fold. Each round you win opens the next.

`How to play` lists the controls for touch, keyboard and gamepad, and the rules.

Let go of ski to brake and turn on the ground. Save some jet energy to slow down before a hard landing. Skis wear lines into the ground, and skiing along a worn line is quicker.

Give bots orders to go for the flag, cover you or help at the base. Turn on `Commander mode` in `Settings` to assign roles. Bots can drive and fly vehicles and repair the base.

### Capture the flag

Touch the enemy flag to take it. Bring it back to your stand when your own flag is home. Touch your dropped flag to return it. It returns on its own after 30 seconds.

The flag weighs 40 kg. Carrying it slows jetting and climbing and gives you a little extra pull going downhill. Light armour feels it most and heavy armour least. Turn on `Classic flag` in `Match setup` to carry it with no weight.

Press Pass to throw the flag where you aim for a teammate to catch, or to hand it to a teammate right in front of you. If the flag is captured within 20 seconds, the passer gets an assist. Bots answer "Pass to me" and call "I'm open".

A Tern Sled, Morrow Ferry or Shoal Skiff hooks a dropped enemy flag it drives over and tows it on a line. 30 damage to the flag or the line knocks it loose. A flag on a hook can't score until a soldier takes it off. The driver lets it go with Pass.

Ski close behind a fast teammate to draft. You get up to 40% less drag, and the HUD shows DRAFT.

### Haul

Choose any arena in `Match setup` and set `Mode` to `Haul`.

One cargo pod waits in midfield, and either team can take it. Carry it to the other team's drop to score. Each drop sits partway between its base and the middle. After a haul, the pod comes back to midfield in 10 seconds. A dropped pod goes back after 30 seconds. The first team to the haul limit wins, or the team with the most hauls when time runs out.

The pod has weight, and you can pass it and tow it like a flag. A Basalt Crawler can hook it too, and a Cairn Dray carries it in its bed. Haul adds a Tern Sled beside the pod that either team can take.

### Capture and hold

Choose any arena in `Match setup` and set `Mode` to `Capture and hold`.

Stay inside a control point for three seconds with no enemies inside to take it. Your team gets a point for every five seconds it holds. Enemies in the area stop the points. The team with the most points when time runs out wins.

On Nightline Foundry and Gannet Reach, turn on `Midfield ammo` to add an ammo pad. In Capture and Hold on Nightline Foundry, your team needs to hold B and keep enemies out of it to use the pad. Wait 12 seconds after a refill, then step back on to use it again.

### Team map and results

Open the team map with M, the right stick button or `Map` on touch. Pick a teammate and a spot on the map, then press `Send waypoint`. Waypoints, team calls and control points show as icons on the HUD and the map. The map also marks friendly deployed devices and dims repairable wrecks.

Hold Tab or the controller's Back button for the live scoreboard, or tap `Scores` on touch. Both teams fit side by side, with player stats and online ping in milliseconds.

When you die, the view turns to whoever killed you for 2 seconds, with their name, weapon and health left at the bottom.

A callout shows for a midair disc kill, a kill from over 150 metres, a return near the enemy stand, a capture or haul at a new top speed, catching an enemy pass and a double kill. Your team sees yours in the feed. The end card hands out up to four awards: Top runner, Fastest skier, Sharpshooter, Anchor, Mechanic and Playmaker. Bots earn them too.

`Records` keeps your matches, wins, captures, hauls, kills, passes, midairs and hours played, plus your best top speed, fastest capture, longest pass, longest kill and most captures in a match. Local and online matches count, drills don't. A new record shows on the end card.

Open `Match results` after the match. An assist counts if you hurt an enemy in the eight seconds before a teammate kills them. An escort counts if you're within 35 metres of a teammate when they capture the flag. A repair counts when you bring a destroyed piece of equipment back online. A pass counts when a teammate catches your pass or you hand them the flag.

### Loadouts and base equipment

Light armour carries up to two weapons, medium carries three and heavy carries four. Armour determines which weapons you can take and how many grenades and mines you can carry. Change your loadout while dead or at a friendly inventory station. You can save loadouts.

The scattergun is for close range. The burst carbine fires in three-round bursts. Medium and heavy armour can carry the flak launcher, whose shells burst near airborne enemies. Heavy armour can carry the hull lance. Hold Fire to charge its anti-vehicle shot. The impulse launcher shoves enemies off their line, and the smoke projector obscures sight for both teams.

At your base, the diamond marks the inventory pad. Change your kit there, then step onto the refill pad marked with a cross to restock ammo, grenades, mines and deployable packs. Stay on the refill pad to heal. Knock out the enemy generator to cut power to their turrets, sensors, base pads and vehicle pads. Use a repair pack to bring it back online. Field equipment has its own power.

- Cargo harness makes it easier to ski and jet uphill while carrying a flag or pod.
- Hold your pack control in the air to slow down with the Airbrake pack. It uses jet energy.
- The Team supply pack sets down a cache with three ammo refills. Walk up to a friendly cache to top up your weapons.
- The Jump pad pack places a pad facing the way you look. Step onto a friendly pad to launch in that direction.
- The Barricade pack sets down cover that blocks shots and blasts. Either team can break it.

Loadout shows the selected device's count and team limit, and the HUD shows it for the pack you carry. A readout of 3/4 means your team has deployed three and can place one more. Repairable wrecks count toward the limit. Deployment limits use your team's roster, including bots. At eight players per side, each team can place two turrets, sensors, caches and jump pads, three barricades and one inventory station. Smaller teams get a rounded-up share of those limits. A 16-player team gets twice as many.

### Vehicles

| Vehicle | Seats | What it does |
|---|---|---|
| Tern Sled | 1 | A fast grav bike for getting across the map. It can tow a flag or the Haul pod. |
| Basalt Crawler | 2 | A tank with a cannon. The passenger fires their own weapon. In Haul it can tow the pod. |
| Needlewing | 2 | A gunship. The second seat takes over the gun. |
| Cinder Kite | 2 | A bomber. The pilot drops bombs where the mark shows, and the tail gunner fires their own weapon. |
| Morrow Ferry | 4 | A flying troop transport. Passengers fire their own weapons. It can tow a flag or the pod, but can't climb far while it tows. |
| Shoal Skiff | 2 | A hover craft that crosses tide water and drifts in the wind. It can tow, and the rear seat fires its own weapon and catches passes. |
| Cairn Dray | 2 | A slow cart. Parked, it unfolds into an inventory station and a respawn point. It carries the Haul pod in its bed. |

Each team has a Tern Sled by its flag stand. The Crawler, Needlewing, Kite and Ferry wait on the vehicle pads. On arenas with a tide or wind, a Skiff takes the Crawler's place. Large arenas add a Cairn Dray and a forward Sled. Each vehicle has its own respawn time, from 12 seconds for a Sled to 45 for a Dray.

Walk up to a stopped or slow-moving friendly vehicle with a free seat. Press `Board`. Use the move controls to drive. Look where you want to turn. In an aircraft, press jet to climb and jump to descend. On touch those buttons read UP and DOWN. Keep your generator running so the pads can replace lost vehicles.

From the driver's seat, open Orders and choose `Board my vehicle`. Wait for the bot to get in before driving off. Give the order again to fill another seat.

Park a Dray on level ground and press your pack button to unfold it. While you're dead, pick your base or an open Dray to respawn at.

Fast hull impacts can hurt enemy soldiers. Hard crashes into terrain, buildings or other vehicles damage the hull.

## Arenas

| Arena | Size | Routes and landmarks |
|---|---|---|
| Ochre Fold | Large | Long ski runs across sand ridges between hilltop bases, a canyon road for towing and the odd dust storm. |
| Saltwake Flats | Medium | A salt pan running down from steep terrace rims, a drainage cut for towing and a wind berm, in a crosswind. |
| Nightline Foundry | Medium | A low casting yard split by furnaces, a slag bank up to each base, a haul road for towing and a raised slag road. The flags are under covered loading bays, with the reactors in sheds to the side. |
| Copper Steps | Medium | Three cliff steps up to clifftop bases, with ramp roads for towing through cuts in the steps, in a light wind. |
| Caldera Relay | Large | A large crater with a plug in the middle, a road down through the rim past a relay mast, and high routes round both rims. |
| Gannet Reach | Medium | Cross by the cliff path, the raised causeway or the tidal flats, which flood at high tide. A sand spit leads to the island point. |
| White Signal | Medium | A tunnel through the snow, an open snowfield for towing and a high cornice, with a storm that cuts your view now and then. |
| Glass Ravine | Medium | A ravine floor ending at steep headwalls, a shelf road for towing, and a high span and broken bridges between the ledges, in a crosswind. |
| Greenfall Terraces | Medium | Terrace steps down to a green valley, a spillway that switches banks under sluice beams for towing, and high banks either side, with rain squalls now and then. |
| Beacon Wreck | Large | A large dune sea with a wreck lying in its furrow, a scarp up to each base, a dune valley for towing and open dunes, in a crosswind. |

Wind pushes jetting soldiers, slow shots and aircraft. Choose `Test map` in `Match setup` for a smaller arena.

## Online play

Open `Online`, then `Browse servers` to see public servers and, outside the browser, servers on your LAN. The list shows the map, mode, players and ping. Public servers come from the directory at `https://play.hunke.ws/portager/servers`, and you can enter a different directory URL there. To join a server directly, enter its address and UDP port and press `Join`. In a browser, enter a `ws://` or `wss://` address. A browser page on HTTPS only lists servers with a `wss://` address.

Upgrade the game and the server together, since the list only shows servers running the same network version. See the [dedicated server guide](server/README.md) to run your own.

## Controls

| | Keyboard and mouse | Gamepad | Touch |
|---|---|---|---|
| Move and look | WASD and mouse | Left and right sticks | Stick on the left and drag anywhere else |
| Fire | Left click | Right trigger | FIRE, or drag from FIRE to aim while shooting |
| Jump and ski | Space, hold to ski | A or LB, hold to ski | JUMP, hold to ski |
| Jet | Shift or right click | Left trigger | JET |
| Change weapon | 1 to 4, Q or wheel | Y or RB | Tap the weapon name |
| Use pack or place equipment | E, or G to place | X | PACK or PLACE |
| Grenade and mine | F and C | D-pad left and right | GREN and MINE |
| Pass the flag or let go of a tow | X | D-pad down | PASS or RELEASE |
| Loadout | I or B | Left stick button | LOADOUT |
| Board or exit | R | B | BOARD or EXIT |
| Unfold or fold a Dray, pick a respawn | E or G, and E while dead | X | DEPLOY or FOLD, and SPAWN |
| Team map | M | Right stick button | MAP |
| Orders and pause | V then a number, Esc to pause | D-pad up and Start | ORDERS and the pause button |

### Touch controls

Choose how the touch controls work under `Touch scheme` in `Settings`.

- `Jet button`, the default. The stick moves you, and JUMP, JET and FIRE sit together on the right. One thumb can slide between them.
- `Stick and button`. The same, and you can also jet by double-tapping and holding the stick or pushing it past its ring.
- `Two thumbs`. The stick does all your moving. Push it past its ring to jet and flick it up to jump, and you ski by yourself. Hold your right thumb still for a moment to fire while you aim, except with the sniper rifle and plasma gun. With the disc, grenade launcher, mortar, flak launcher or smoke projector, FIRE shoots when you let go. Swipe along the strip above FIRE to change weapon.

The stick starts where your thumb lands in the left 30% of the screen, or the right 30% when the layout is swapped. A touch anywhere else that misses the buttons aims, so either thumb can aim.

The buttons sit at thumb height, about halfway up the sides. Turn on `Low buttons` to put them down in the corners. Set `Touch layout` to `Swapped` to put the stick on the right and the buttons on the left. `Touch controls size` and `Touch button opacity` set how big and how see-through the buttons are.

`Aim assist` slows your aim over an enemy and turns it gently toward them on touch and gamepad. Choose Off, Low, Medium or High. `Auto fire` fires the chaingun and blaster on touch while your aim is on an enemy you have a clear shot at. `Auto ski` skis for you in the air, while jetting and while you push to move faster than a run. On phones and tablets, turn on `Gyro aim` to aim by turning the device.

Open `Settings` to change look speed for each input. Set the field of view, from 60 to 110, there too. `Speed effects` widens the view and adds streaks and wind as you speed up. Set the view distance, render scale, outlines, ski lines and wind streaks there too. There are separate volume controls for effects, voices and music.

## What's new

New in 0.21.0

- Matches start with a 3 second countdown. A tied Capture the flag or Haul match goes to overtime, where the next score wins.
- Matches default to 12 minutes and 3 captures, the same as dedicated servers. Your saved limits are reset to these once.
- `Next map` on the end card plays the same setup on the next arena.
- `Quick` on the title starts a 5v5 match against bots in one tap.
- `Records` keeps your lifetime stats and personal bests.
- First-time hints in the feed. Turn them off or reset them in `Settings`.
- `Field of view` and `Speed effects` in `Settings`. The view widens and wind picks up as you go faster.
- When you die, the view turns to your killer.
- Callouts for midairs, long kills and other big plays, and awards on the end card.
- Bot Haul carriers deliver more often, and the drops sit closer to the middle.
- Online play requires matching 0.21.0 clients and dedicated servers.

New in 0.20.0

- Six new weapons. The scattergun and burst carbine cover close and medium range, the flak launcher and hull lance take on aircraft and vehicles, and the impulse launcher and smoke projector help your team get through.
- Five new packs. Carry a flag or pod uphill with a Cargo harness, slow a landing with the Airbrake, or put down a team supply cache, jump pad or barricade.
- Deployment limits scale with team size. Loadout and the HUD show how many devices are out, and the team map marks friendly gear and repairable wrecks.
- The diamond pad changes your loadout. The cross pad restocks and heals you. If Loadout is open when your respawn comes due, you come back when you close it.
- The live scoreboard shows both teams side by side, with all 32 players visible in 16v16. On a controller, hold Back for Scores and click the left stick for Loadout.
- The Needlewing camera follows the seat smoothly when you turn or climb.
- Online play requires matching 0.20.0 clients and dedicated servers.

New in 0.19.1

- Hold Tab or the controller's Back button for the live scoreboard, or tap Scores on touch. The scoreboard shows team scores, player stats and ping.
- Online, the sound and recoil of your gun respond as soon as you fire.
- Stand on your base's powered inventory pad to heal. Hard landings do less damage.
- Use Board my vehicle in Orders to ask a bot teammate to take a free seat.
- Bot defenders carry a repair pack and bring the generator back online before fixing other equipment.

New in 0.19.0

- Haul is a new mode. One cargo pod waits in midfield, and either team can take it to the other team's drop.
- The flag has weight. It slows jetting and climbing and speeds up downhill skiing. Turn on Classic flag to carry it with no weight.
- Press Pass to throw the flag to a teammate. Tern Sleds, Morrow Ferries and Shoal Skiffs can hook a dropped flag and tow it on a line.
- Ski close behind a fast teammate to draft. Skis wear lines into the ground, and worn lines are quicker.
- Two new vehicles. The Shoal Skiff crosses tide water and its rear seat catches passes. The Cairn Dray unfolds into a station and respawn point on large arenas. Each arena gets vehicles to suit its size, and the Cinder Kite has a tail gunner.
- Every arena was remade. Gannet Reach has a tide, Ochre Fold, White Signal and Greenfall Terraces have storms, and four arenas have wind.
- Skis have less friction and air drag starts at a higher speed, so speed builds more easily.
- The title screen is a trail map. Open Training for ski practice, the drills and a bot ladder that ends in a Haul round. New drills: Cargo run, Pass and catch and Tow pickup.
- Waypoints and team calls show as icons.
- Touch scheme sets Jet button, Stick and button or Two thumbs. Buttons sit at thumb height, with Low buttons for the old layout. You can set button opacity, swap the layout, and turn on auto fire or Medium aim assist. The stick only starts in the left 30% of the screen, so either thumb can aim.
- `Browse servers` lists public servers from play.hunke.ws. The browser build is now at [play.hunke.ws/portager](https://play.hunke.ws/portager/).
- Recorded jingles and stings made in Acidulous.

## Building

Use the Godot 4.7.2 Linux editor at `tools/godot/Godot_v4.7.2-stable_linux.x86_64`. Put an empty `._sc_` file beside the editor to keep its settings local. Install the matching export templates to build packages. For Android, set the Android SDK and Java 21 paths in the editor settings. For Debian packaging, install `dpkg-deb`.

- `tools/run.sh` runs the game from source. Add `-- --map test` to open the test map.
- `tools/build-linux.sh --release` exports a standalone 64-bit Linux executable.
- `tools/package-deb.sh` builds the Debian amd64 package. Add `--arch arm64` for the Raspberry Pi package and install the matching Linux arm64 export template.
- `tools/package-appimage.sh` builds the x86-64 Linux AppImage.
- The [Desktop builds workflow](.github/workflows/desktop-builds.yml) builds the AppImage and the Raspberry Pi, Windows and macOS packages from release tags and checks that each one starts. To build an existing release from the Actions tab, enter its tag in the manual run.
- `tools/build-android.sh` builds a debug APK for ARM. Add `--emulator` for x86-64.
- Run `tools/prepare-android.sh` before exporting a release with the Android preset. It installs the Gradle template and adds the native Duo panel.
- `tools/build-web.sh` exports the browser build to `build/web`.
- `tools/run-tests.sh` runs the headless tests. Pass names such as `arena_map_test` or `ski_practice_test` to run selected tests.
- `tools/bot-match.sh --map nightline_foundry --bots 8 --seed 1 --minutes 5` runs a bot match and writes the report to `build/bot-reports/`.

## Licence

GPLv3 or later. See [LICENSE](LICENSE). Big Shoulders Display and IBM Plex Serif are under the SIL Open Font License 1.1. Their licence files are in [art/fonts](art/fonts).

The downtempo industrial soundtrack and the jingles and stings in `art/sfx` were made in Acidulous. `tools/make-music.py` renders the prototype soundtrack.
