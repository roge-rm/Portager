# Portager

Ski down the hills, jet over the ridges and bring the other team's flag home. You can fly a gunship to cover the runner or go in on foot and knock out the enemy generator.

Play Capture the Flag or Capture and Hold on Android, Linux, Windows, macOS or in a browser. Play up to 8v8 locally or 16v16 on a dedicated server. Bots fill the empty slots, drive and fly vehicles, repair the base and take orders.

Let me know what works and what doesn't [on my Discord](https://discord.gg/9Wun47jGC6), or open an issue here.

Enjoy,<br>
Dan

---

## Gameplay

![Skiing for the flag, flying a Needlewing over Ochre Fold and fighting on Greenfall Terraces](docs/images/gameplay.gif)

## Screenshots

<table>
  <tr>
    <td align="center"><img src="docs/images/ski-jet.png" width="400" alt="A Lime soldier uses their jetpack on the downhill ski course" /><br>Ski Practice</td>
    <td align="center"><img src="docs/images/flag-jet-escape.png" width="400" alt="A Lime soldier carries the Blue flag above a passing blaster bolt" /><br>White Signal flag escape</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/tank-ambush.png" width="400" alt="A Basalt Crawler takes a disc hit as a Blue soldier fires from across the flats" /><br>Tank ambush on Saltwake Flats</td>
    <td align="center"><img src="docs/images/bomber-strike.png" width="400" alt="A Cinder Kite drops a bomb over the slope below the volcanic cone" /><br>Bombing run on Caldera Relay</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/hold-point-contest.png" width="400" alt="A first-person fight over point B with a Blue defender beside the beacon" /><br>Contesting B on Gannet Reach</td>
    <td align="center"><img src="docs/images/turret-defence.png" width="400" alt="A deployed Lime turret aims up as a jetting Blue soldier fires back" /><br>Turret defence on Beacon Wreck</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/copper-flag-drop.png" width="400" alt="A soldier drops the Lime flag in a firefight beside the Copper Steps exit ramp" /><br>Flag stop on Copper Steps</td>
    <td align="center"><img src="docs/images/grenade-throw.png" width="400" alt="A grenade flies from a Lime heavy toward a retreating Blue soldier" /><br>Grenade throw on Glass Ravine</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/foundry-flag-grab.png" width="400" alt="A Lime runner takes the Blue flag inside the covered Nightline Foundry stand" /><br>Flag grab on Nightline Foundry</td>
    <td align="center"><img src="docs/images/gunship-run.png" width="400" alt="From the gunship pilot’s view, a shot travels ahead toward the valley" /><br>Needlewing attack on Ochre Fold</td>
  </tr>
</table>

---

## Install

Portager is available for Android, Linux, Raspberry Pi OS, Windows and macOS. You can also play in a browser.

[F-Droid](https://hunke.ws/fdroid/) · [apt repo](https://hunke.ws/apt/) · [Play in browser](https://hunke.ws/fdroid/play/portager/) · [GitHub releases](https://github.com/roge-rm/Portager/releases)

- Android 7.0 and up, on 32-bit or 64-bit ARM. Add my F-Droid repo and install Portager, or open the APK.
- Debian 13 on 64-bit x86 and Raspberry Pi OS Trixie on 64-bit ARM. Add my apt repo and run `sudo apt install portager`, or download the matching Debian package and open it with your package installer. The x86 build needs OpenGL 3.3 and the Pi build uses OpenGL ES 3.0.
- Steam Deck and other x86-64 Linux PCs. Download the AppImage, make it executable and open it. On Steam Deck, add it as a non-Steam game in Desktop Mode to launch it from Gaming Mode.
- Windows on 64-bit x86. Unzip the download and open the game.
- macOS on Intel or Apple Silicon. Unzip the download and open the app. The app is ad-hoc signed and may need approval in Privacy & Security.

Android supports touch, gyro aim and gamepads. Linux supports a mouse and keyboard or a gamepad.

Choose Xbox or Nintendo under Gamepad layout in Settings. On the Retroid Pocket Duo, the bottom screen shows a different splash image on each launch, the live team map during a match and the results at the end of the round.

## Playing

Open `Online` to find a game on your LAN or enter a server address. See the [dedicated server guide](server/README.md) for Docker Compose, the dashboard and browser play.

Open `How to play` and choose `Ski practice`. Hold jump on the way down a hill. Jet over the next rise. Let go of jet to refill your energy. You can reset the run. The game saves your best time.

Let go of ski to brake and turn on the ground. Save some jet energy to slow down before a hard landing.

Open `How to play → Drills → Jet landing` to practise braking before touchdown. The results card shows your landing speed.

Open `Play` to set up a local match. Pick one of ten arenas. Pick Lime or Blue. Set the number of bots and their skill for each side. Set the time and capture limits. Local matches go up to 8v8.

Touch the enemy flag to take it. Bring it back to your stand when your own flag is home. Touch your dropped flag to return it. It returns on its own after 30 seconds.

Give bots orders to go for the flag, cover you or help at the base. Turn on `Commander mode` in `Settings` to assign roles. Bots can drive and fly vehicles and repair the base.

### Capture and hold

Choose any map in `Match setup` and set `Mode` to `Capture and hold`.

Stay inside a control point for three seconds with no enemies inside to take it. Your team gets a point for every five seconds it holds. Enemies in the area stop the points. The team with the most points when time runs out wins.

On Nightline Foundry and Gannet Reach, turn on `Midfield ammo` to add a resupply pad. In Capture and Hold on Nightline Foundry, your team needs to hold B and keep enemies out of it to use the pad. Wait 12 seconds after a refill. Step back onto the pad to use it again. Use a base station to change your loadout or replace grenades, mines and deployables.

### Team map and results

Open the team map with M, the right stick button or `Map` on touch. Pick a teammate and a spot on the map, then press `Send waypoint`.

Open `Match results` after the match. An assist counts if you hurt an enemy in the eight seconds before a teammate kills them. An escort counts if you're within 35 metres of a teammate when they capture the flag. A repair counts when you bring a destroyed piece of equipment back online.

### Loadouts and base equipment

Light armour carries up to two weapons, medium carries three and heavy carries four. Armour determines which weapons you can take and how many grenades and mines you can carry. There are seven weapons, including the disc launcher, chaingun, sniper rifle and mortar. Change your loadout while dead or at a friendly inventory station. You can save loadouts.

Knock out the enemy generator to cut power to their base. The generator powers the turrets, sensors, inventory station and vehicle pads. Use a repair pack to bring it back online. Use a deployable pack to put a field turret, sensor or inventory station on clear ground. Field equipment has its own power.

### Vehicles

| Vehicle | What it does |
|---|---|
| Tern Sled | A fast grav bike for getting across the map. |
| Basalt Crawler | A tank with a cannon. Passengers can fire their own weapons. |
| Needlewing | A gunship with a second seat for the gunner. |
| Cinder Kite | A bomber that drops shells on targets below. |
| Morrow Ferry | A troop transport. Passengers can fire their own weapons. |

Walk up to a stopped or slow-moving friendly vehicle with a free seat. Press `Board`. Use the move controls to drive. Look where you want to turn. In an aircraft, press jet to climb and jump to descend. On touch those buttons read UP and DOWN. Keep your generator running so the pads can replace lost vehicles.

Fast hull impacts can hurt enemy soldiers. Hard crashes into terrain, buildings or other vehicles damage the hull.

## Arenas

| Arena | Routes and landmarks |
|---|---|
| Ochre Fold | Long ski runs across sand ridges between hilltop bases, a canyon road to tow up and the odd dust storm. |
| Saltwake Flats | A salt pan running down from steep terrace rims, a drainage cut to tow up and a wind berm, in a crosswind. |
| Nightline Foundry | A low casting yard split by furnaces, a slag bank up to each base, a haul road to tow up and a raised slag road. The flags are under covered loading bays, with the reactors in sheds to the side. |
| Copper Steps | Three cliff steps up to clifftop bases, with ramp roads to tow up through cuts in the steps, in a light wind. |
| Caldera Relay | A large crater with a plug in the middle, a road down through the rim past a relay mast, and high routes round both rims. |
| Gannet Reach | Cross by the cliff path, the raised causeway or the tidal flats, which flood at high tide. A sand spit leads to the island point. |
| White Signal | A tunnel through the snow, an open snowfield to tow up and a high cornice, with a storm now and then. |
| Glass Ravine | A ravine floor ending at steep headwalls, a shelf road to tow up, and a high span and broken bridges between the ledges, in a crosswind. |
| Greenfall Terraces | Terrace steps down to a green valley, a spillway that switches banks under sluice beams to tow up, and high banks either side, with rain squalls now and then. |
| Beacon Wreck | A large dune sea with a wreck lying in its furrow, a scarp up to each base, a dune valley to tow up and open dunes, in a crosswind. |

Choose `Test map` in `Match setup` for a smaller arena.

## Controls

| | Keyboard and mouse | Gamepad | Touch |
|---|---|---|---|
| Move and look | WASD and mouse | Left and right sticks | Left stick and drag on the right |
| Fire | Left click | Right trigger | FIRE, or drag from FIRE to aim while shooting |
| Jump and ski | Space, hold to ski | A or LB, hold to ski | JUMP, hold to ski |
| Jet | Shift or right click | Left trigger | JET |
| Change weapon | 1 to 4, Q or wheel | Y or RB | Tap the weapon name |
| Use pack or place equipment | E, or G to place | X | PACK or PLACE |
| Grenade and mine | F and C | D-pad left and right | GREN and MINE |
| Pass the flag | X | D-pad down | PASS |
| Loadout | I or B | Back | LOADOUT |
| Board or exit | R | B | BOARD or EXIT |
| Orders and pause | V then a number, Esc to pause | D-pad up and Start | ORDERS and the pause button |

Open `Settings` to change look speed for each input, touch button size, gyro aim, aim assist or auto ski. Set the view distance, render scale and outlines there too. There are separate volume controls for effects, voices and music.

## What's new

New in 0.18.0

- Let go of Ski to brake and turn more quickly. Skis slow down faster on level ground than on slopes.
- Hard landings hurt and make a distinct thud. Save some jet energy to slow down before you touch down.
- Fast vehicles can hurt enemy soldiers. Hard crashes damage the hull, jolt the driver's camera and show how much hull health was lost.
- Open `How to play → Drills → Jet landing` to practise braking into a marked lane. The result shows your landing speed.

## Building

Use the Godot 4.7.2 Linux editor at `tools/godot/Godot_v4.7.2-stable_linux.x86_64`. Put an empty `._sc_` file beside the editor to keep its settings local. Install the matching export templates to build packages. For Android, set the Android SDK and Java 21 paths in the editor settings. For Debian packaging, install `dpkg-deb`.

- `tools/run.sh` runs the game from source. Add `-- --map test` to open the test map.
- `tools/build-linux.sh --release` exports a standalone 64-bit Linux executable.
- `tools/package-deb.sh` builds the Debian amd64 package. Add `--arch arm64` for the Raspberry Pi package and install the matching Linux arm64 export template.
- `tools/package-appimage.sh` builds the x86-64 Linux AppImage.
- The [Desktop builds workflow](.github/workflows/desktop-builds.yml) builds the AppImage and the Raspberry Pi, Windows and macOS packages from release tags and checks that each one starts. To build an existing release from the Actions tab, enter its tag in the manual run.
- `tools/build-android.sh` builds a debug APK for ARM. Add `--emulator` for x86-64.
- Run `tools/prepare-android.sh` before exporting a release with the Android preset. It installs the Gradle template and adds the native Duo panel.
- `tools/run-tests.sh` runs the headless tests. Pass names such as `arena_map_test` or `ski_practice_test` to run selected tests.
- `tools/bot-match.sh --map nightline_foundry --bots 8 --seed 1 --minutes 5` runs a bot match and writes the report to `build/bot-reports/`.

## Licence

GPLv3 or later. See [LICENSE](LICENSE). Big Shoulders Display and IBM Plex Serif are under the SIL Open Font License 1.1. Their licence files are in [art/fonts](art/fonts).

The downtempo industrial soundtrack and the jingles and stings in `art/sfx` were made in Acidulous. `tools/make-music.py` renders the prototype soundtrack.
