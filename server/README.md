# Dedicated server

The dedicated server runs a match with bots on both teams. Players join from the Android, desktop and browser builds, take over a bot's slot, and the bot takes it back when they leave. Upgrade the server and the games together, since a game only joins and lists servers on its own network version.

## Run it with Docker Compose

From the project root, copy `server/.env.example` to `.env` and set the server name, arena, mode, round length and team size there. Then run:

```sh
docker compose up --build -d
```

This builds two containers. `game` downloads Godot 4.7.2, exports the game and runs `scenes/server.tscn` headless. `web` runs the dashboard. Open [the dashboard](http://localhost:27303) to see the score, clock and roster. Use `docker compose logs -f game` for the game logs and `docker compose down` to stop the server.

The default Compose file runs on x86-64 and uses Linux host networking so LAN broadcasts reach the server. For Docker Desktop or explicit port mappings, run `docker compose -f compose.yml -f compose.bridge.yml up --build -d`. That setup turns off LAN discovery, so players use the directory or enter the address and port.

## Run it without Docker

The server takes no command line flags. It reads everything from `PORTAGER_` environment variables. From the project root:

```sh
PORTAGER_NAME="My server" PORTAGER_MODE=haul PORTAGER_STATUS_DIR=/path/to/state \
  tools/godot/Godot_v4.7.2-stable_linux.x86_64 --headless --path . res://scenes/server.tscn
```

To run the dashboard beside it, point it at the same state folder:

```sh
PORTAGER_STATUS_DIR=/path/to/state PORTAGER_PLAY_DIR=build/web python3 server/web/admin.py
```

Leave `PORTAGER_STATUS_DIR` out if you don't need the dashboard.

## Settings

In `.env` the names have no prefix. When running the server or dashboard directly, add `PORTAGER_` in front, except `SERVER_NAME`, which becomes `PORTAGER_NAME`.

| `.env` | Default | What it does |
|---|---|---|
| `SERVER_NAME` | Portager | The name in the server list, up to 48 characters. |
| `MAP` | `ochre_fold` | The first arena. |
| `MODE` | `ctf` | `ctf`, `hold` or `haul`. |
| `ROTATION` | blank | The arena order. Blank runs through every regular arena, `off` stays on `MAP`. |
| `TEAM_SIZE` | 8 | Players and bots per team, from 1 to 16. |
| `MINUTES` | 20 | Round length, from 1 to 60. |
| `CAPTURES` | 5 | Captures or hauls to win, from 1 to 20. |
| `MIDFIELD_RESUPPLY` | 0 | Set to 1 for the ammo pad on Nightline Foundry and Gannet Reach. |
| `CLASSIC_FLAG` | 0 | Set to 1 so a carried flag or pod adds no weight. |
| `OVERTIME` | 1 | Set to 0 so a level CTF or Haul match ends in a draw at time. |
| `GAME_PORT` | 27300 | UDP game port. |
| `DISCOVERY_PORT` | 27301 | UDP LAN discovery port. |
| `WS_PORT` | 27302 | TCP WebSocket port. |
| `WEB_PORT` | 27303 | Dashboard port. |
| `WEB_BIND` | 127.0.0.1 | Dashboard address. |
| `ADMIN_PASSWORD` | blank | Turns on the dashboard's Match setup form. |
| `PUBLIC_WS` | blank | The public WebSocket address, if a reverse proxy changes it. |
| `DIRECTORY_URL` | blank | The server directory to list this server on. |
| `DIRECTORY_TOKEN` | blank | The directory's shared token. |
| `PUBLIC_HOST` | blank | The public host name or IP address for the directory. |

The server also reads `PORTAGER_DISCOVERY=0`, which turns off LAN discovery, `PORTAGER_STATUS_DIR` for the dashboard's state folder and `PORTAGER_PUBLIC_GAME_PORT` for the UDP port sent to the directory. The dashboard reads `PORTAGER_PLAY_DIR` for the browser build and `PORTAGER_PUBLIC_GAME_PORT` and `PORTAGER_PUBLIC_WS_PORT` for the ports it shows. With Compose, set `PLAY_DIR` in `.env` to serve a browser build from somewhere other than `build/web`.

## Modes and rotation

Set `TEAM_SIZE=16` for a 16v16 match with up to 32 players and bots combined. Phones and tablets can join a 16v16 server. Local matches on any device go up to 8v8.

After the results, the server moves to the next arena. By default it starts on `MAP` and runs through the regular arenas in `MODE`. Set `ROTATION=copper_steps:ctf,nightline_foundry:hold,white_signal:haul` to choose an order and mix modes. Leave a mode out to use `MODE`. Set `ROTATION=off` to stay on one arena. With `ADMIN_PASSWORD` set, the dashboard's Match setup form can start a new round on another arena at once.

Set `MODE=hold` for Capture and Hold. The round runs for `MINUTES`, and the team with the most points wins. With `MIDFIELD_RESUPPLY=1`, in Capture and Hold on Nightline Foundry, the team holding B can use the pad when the point is clear of enemies.

Set `MODE=haul` for Haul. One cargo pod waits in midfield, and either team can take it. Bring it to the other team's drop to score. The pod comes back to midfield 10 seconds after a haul, and a dropped pod goes back after 30 seconds. `CAPTURES` sets the hauls to win. On the test map, which has no pod and drop sites, the pod starts in the middle and the drops are at the flag stands.

Carrying a flag or the pod adds weight, which slows jetting and climbing and speeds up downhill skiing, most for light armour. Set `CLASSIC_FLAG=1` to turn that off.

Each round starts with a 3 second countdown, when players can look round and change loadout but can't move or fire. When time runs out in CTF or Haul with the scores level, the round goes to overtime: the next capture or haul wins, and after 3 more minutes it's a draw. Capture and hold has no overtime.

## Ports

| Default | Use |
|---|---|
| 27300 UDP | Android and desktop game connections |
| 27301 UDP | LAN discovery |
| 27302 TCP | WebSocket game connections, for browsers |
| 27303 TCP | Dashboard, bound to loopback by default |

Open the game port, and the WebSocket port if browser players will join, in your firewall. LAN discovery only needs to reach your own network.

## How players connect

- From the server list. Players open `Online`, then `Browse servers`. The list shows servers on the directory and, outside the browser, servers that answer on the LAN, with the map, mode, players and ping.
- On the LAN. Discovery finds the server on its own while `DISCOVERY_PORT` is open and discovery is on.
- By address. Players enter the server's host name or IP address and the UDP game port under `Online` and press `Join`. Browser players enter a `ws://` or `wss://` address instead.

## Get listed on the public directory

Builds ship with the public directory at `https://play.hunke.ws/portager/servers` as the default list (`portager/directory/url` in Project Settings). To list your server on it, ask Dan for the directory token, then set these in `.env`:

```sh
DIRECTORY_URL=https://play.hunke.ws/portager/servers
DIRECTORY_TOKEN=<the token from Dan>
PUBLIC_HOST=game.example.org
PUBLIC_WS=wss://game.example.org/match
```

`PUBLIC_HOST` is the name or address native games connect to on the game port. `PUBLIC_WS` is the address browsers connect to. Set at least one of them. The browser build on play.hunke.ws is served over HTTPS, so it only lists servers with a `wss://` address.

The server sends a heartbeat every 30 seconds. The directory drops a server after 100 seconds without one. If the URL, token or address is missing, the server logs a warning and doesn't list itself. Keep the token private. Anyone with it can add servers to the list.

### Run your own directory

Run `PORTAGER_DIRECTORY_TOKEN=<token> python3 server/directory.py` and publish its `/servers` endpoint through a TLS reverse proxy. It listens on `127.0.0.1:27304` by default, or set `PORTAGER_DIRECTORY_BIND` and `PORTAGER_DIRECTORY_PORT`. It holds up to 32 servers. Keep it running with your service manager. Game servers need an `https://` directory URL, or `http://` on localhost.

Players can enter your directory URL under `Browse servers` and press `Refresh`.

## Play in a browser

Install the Godot 4.7.2 Web export template and run `tools/build-web.sh` from the repo. It exports to `build/web`, which the dashboard serves at `/play/`. The dashboard shows `Play in browser` when the export is there. The Web preset runs without WebAssembly threads, so it doesn't need cross-origin isolation headers.

A standalone export opens the main menu. A dashboard link with `?server=...` opens Online with the server address filled in. The public build is at [play.hunke.ws/portager](https://play.hunke.ws/portager/).

Browsers need HTTPS for play over the network. Localhost works over HTTP. Put a TLS reverse proxy in front of the dashboard and proxy `/match` to the game's WebSocket port with WebSocket upgrades turned on. Set `PUBLIC_WS` if the public WebSocket address is different from the one the dashboard works out.

Run `tools/check-online.sh` to check LAN discovery, native and WebSocket joins, movement, round changes and bot takeovers against a local test server.
