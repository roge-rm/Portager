# Portager next to the Tribes games, and where it could go

## What the others did

| Game | Year | What stood out | What hurt it |
|---|---|---|---|
| Starsiege: Tribes | 1998 | Button skiing, disc jumping, three armours, generators and stations, deployables, open-ended roles, a big mod scene | No tutorial, hard to get into |
| Tribes 2 | 2001 | Bigger maps, more vehicles (tank, bomber, transport), Siege, voice binds, commander map, more deployables | Buggy launch, heavy on PCs of the time |
| Tribes: Vengeance | 2004 | Grapple, a story campaign, Ball mode with passing | Slower and floatier, short online life |
| Tribes: Ascend | 2012 | Fixed classes, Arena, fast kills, free to play | Unlock grind, fewer team roles, the studio dropped it |
| Midair | 2017 | Movement and shooting only, light and quick | Little to do besides fighting, small player base. Midair 2 is still in playtest |
| Tribes 3: Rivals | 2024 | Modern engine, a new mode built on gathering and spending | Peaked under 900 players, now a handful |

What they share: they're all PC-only, online-only and need full servers of people. Each new one has died from lack of players, not lack of skiing. None of them gives you much to do alone, and the commander tools in Tribes 2 went mostly unused.

## Where Portager already stands apart

- Bots that fill a match properly: a team commander, roles, vehicle crews, repairs, orders and waypoints. No other Tribes game has bots this good, so Portager works with nobody online.
- It runs on phones, handhelds, a Pi and in a browser, with touch, gyro and gamepad controls and the Duo's second screen.
- The sim is deterministic and replays from commands.
- Maps are built from seeds with named lanes.
- It has drills and a short bot ladder.

So far that's Tribes 2's game, made easier to get to. What it plays like is still close to the classic games. The ideas below build on the four strengths above, so no other Tribes game could copy them easily.

## Ideas

### 1. Portage: the flag is cargo (recommended first)
Live up to the name. The flag has weight and changes how you move.
- Carrying it adds mass. Downhill you go faster on skis, uphill and on jets you're slower, and heavy armour hardly notices. Choosing who runs the flag becomes a routing problem, not just a speed race.
- Handing off: throw the flag to a teammate (a short lob with a catch window) or swap at a touch. Relay runs across the map, with bots joining in on an "Escort me" order.
- Tow line: a Tern Sled or Morrow Ferry can hook the flag on a cable. Long hauls get quicker, but the cargo swings and can be shot loose.
- A new Haul mode: one cargo pod in the middle of the map that both teams fight to take to the other side's drop. It's like Ball, with skiing and vehicles.

Nothing else in the genre makes the objective change your movement. It mostly builds on the existing soldier physics and flag code.

### 2. Expedition: a campaign with your own tribe of bots
A single-player run across a chain of seeded maps on a world map, like a short roguelite.
- Your squad are named bots that carry over from match to match. They pick up traits ("runs the east lane", "good with the Crawler", "panics under mortar fire") and get better with use. One can be out for the next match if it took a beating.
- Between matches you spend salvage on gear, a vehicle pad or a recruit.
- Each map is a new seed, so a run never repeats.
- It's well suited to phones and the Duo, and needs no servers.

Vengeance had a fixed story. This gives the bot AI and map generation something to show off, and it keeps people playing when the servers are empty.

### 3. Ghosts and daily seeds
This uses the deterministic sim.
- Each day brings a new map seed with a flag-run time trial. You race the ghost of your best run, or of a shared top run if there's an online board.
- Your best ski-practice and flag-run lines can be saved as ghosts.
- Ghost raids: bots replay a recorded capture route, so you practise stopping a real line.
- Match replays you can watch from any player.

Fixed maps can't offer this. Small daily runs also suit phones.

### 4. Drafting and worn ski lines
- Skiing close behind a teammate cuts your drag, so escorts and relay runs pay off and bots escorting you mean something.
- Snow and sand wear in where people ski often in a match, and those lines get faster as the match goes on. The map changes with play, and that's easy to read at a glance.

Drafting is cheap to try. Wear marks are harder because they're terrain state and have to stay in sync online.

### 5. A commander on a second screen
- The Duo's lower screen, or a phone or browser joined to a match, becomes a live tactical map. You drag lanes for bots, set raids and drop pings while you play, or while someone else plays.
- On a dedicated server, one spot per team for a commander with no avatar.

Tribes 2's commander went unused because it took you out of the fight. A second screen means you don't have to stop playing.

### 6. Maps that change during a match
- Gannet Reach's tide comes in and out and floods the flats lane.
- A storm front shortens how far you can see, so sensors and the jammer matter more.
- Wind on the high maps pushes jets and slow shots.

These are smaller and need care on phones, so they're best tried one map at a time.

## Recommended order

1. Cargo flag weight and handoffs, as a CTF option first. It's the biggest change to how matches play for the least code, and it suits the name.
2. Drafting, since it's cheap and works well with the escort bots.
3. Ghost runs and daily seeds, built on the replay code.
4. Expedition, the biggest job, once 1 to 3 have shown what's fun.

Commander on a second screen and changing maps can come in later releases.

Sources: [Tribes 3: Rivals on Wikipedia](https://en.wikipedia.org/wiki/Tribes_3:_Rivals), [SteamDB charts for Tribes 3](https://steamdb.info/app/2687970/charts), [PC Gamer on Tribes 3](https://www.pcgamer.com/games/fps/the-latest-attempt-to-revive-tribes-looks-cooked-after-three-months), [Midair 2 on Steam](https://store.steampowered.com/app/1231210).
