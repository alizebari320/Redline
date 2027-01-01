# Running a dedicated server

The dedicated server runs the same authoritative room as a game hosted from the menu, without a window, sound or a graphics card. It keeps no accounts and stores nothing about players except a ban list, if you ask for one.

## Start it

From the server package (`redline-server-<version>-linux-x86_64.tar.gz`), extract and run:

```bash
./redline-server --config server.cfg
```

From a source checkout, with Godot 4.8 as `godot` or in `$GODOT`:

```bash
./server/redline-server --config server/server.cfg
```

Press **Ctrl+C** or send SIGTERM to stop. Players are told that the server is closing, the port is released and the log is completed. If the server crashes or is killed, players reconnect by themselves for up to 50 seconds.

The launcher keeps everything the engine writes in a temporary folder and removes it afterwards. It never touches a player's profile on the same machine.

## Options

Every option works as `--name value` on the command line and as `name = value` in a configuration file. The command line wins. The first mistake is reported and the server does not start. `--check` tests a configuration, `--help` lists all options, `--list` shows modes, courses and weather.

| Option | Default | Meaning |
|---|---|---|
| `bind` | `127.0.0.1` | Address to listen on. The default accepts only this computer; `*` accepts others |
| `port` | `27460` | UDP port |
| `public` | `no` | Accept players from outside private networks |
| `discovery` | `no` | Answer "Search the local network" on UDP 27461 to 27463 |
| `name` | `Alpha Go server` | Shown in the lobby |
| `password` | none | Needed to join |
| `admin_password` | none | `/admin PASSWORD` in the lobby chat lets a player manage the game |
| `player_control` | `yes` | The longest-connected player may change rules and start races |
| `max_players` | `8` | 2 to 16, spectators included |
| `mode` | `roam` | `roam`, `race`, `time`, `drag` or `drift` |
| `track`, `laps`, `minutes` | `0`, `2`, `3` | Course number from `--list`, laps on circuits, length of a drift battle |
| `weather`, `time` | `Clear`, `Sunset` | Name or number from `--list` |
| `contact` | `yes` | Cars can touch each other |
| `upgrades` | `no` | Allow tuned cars |
| `min_players` | `2` | Ready players needed before a race starts by itself |
| `tick_rate` | `20` | Updates sent to each player per second, 10 to 60. The simulation always runs at 60 |
| `log` | none | Log file, in addition to standard output |
| `bans` | none | File with one address per line; new bans are added |

The log is limited to five lines per second after a burst, and the file rotates at 1 MB with two older files kept. Every 15 minutes the server logs players, traffic, processor use and memory.

Upgrades are claimed by each player's own game and cannot be verified, which is why they are off by default. Everybody then drives the stock version of the chosen car.

## Reach it from other computers

1. Set `bind = *`.
2. Open the port. On Fedora this lasts until the next restart; repeat it with `--permanent` to keep it:

   ```bash
   sudo firewall-cmd --add-port=27460/udp
   sudo firewall-cmd --add-port=27461-27463/udp   # only for discovery
   ```
3. Players enter `address:port` under **Online** in the main menu.

For players outside your network, also set `public = yes`, set a `password`, and forward the UDP port in your router. Consider a VPN such as WireGuard instead: its addresses are private, so `public` can stay off and the port stays closed to strangers. Traffic is not encrypted. The password itself is never sent, only a proof made with a one-time value.

## Run it with systemd

`redline-server.service` in the package is a sample unit. It runs the server as a temporary user without privileges, with a read-only system, no access to homes or devices, and limits on memory and processes. Nothing in this project installs or starts it for you.

```bash
sudo cp -r redline-server-<version>-linux-x86_64 /opt/redline-server
sudo install -D -m 600 /opt/redline-server/server.cfg /etc/redline-server/server.cfg
sudo cp /opt/redline-server/redline-server.service /etc/systemd/system/
sudoedit /etc/redline-server/server.cfg
sudo systemctl daemon-reload
sudo systemctl enable --now redline-server
journalctl -u redline-server -f
```

The unit hands the configuration over as a systemd credential, so only root can read the passwords, and keeps bans in `/var/lib/redline-server/bans.txt`. After changing the configuration, run `sudo systemctl restart redline-server`. Two commented lines at its end limit it to private networks.

`systemd-analyze verify` accepts the unit, but it has not been run under systemd on a real machine yet.

To remove it: `sudo systemctl disable --now redline-server`, then delete the three places above and `/var/lib/redline-server`.

## What protects the server

- Clients send only inputs. Positions, collisions, gates, times, points and results are computed by the server, and a player who sends more inputs does not drive faster.
- Every message is checked for size, type, range and rate before it is used. Packets over 512 bytes, malformed messages and floods end the connection of the sender. No message is ever turned into an object or script.
- Unfinished connections are limited in number and time, and so are connection attempts per address.
- Online results leave career progress and solo records unchanged. The server applies unlimited boost and in-place repairs from driver inputs. Use matching client and server builds.

## Check it

```bash
python3 scripts/check-server.py                       # this checkout
python3 scripts/check-server.py --package FOLDER      # an extracted package
```

This starts the server and several players as separate processes on 127.0.0.1, kills and restarts the server, and stops it by signal.
