# REDLINE: Midnight Rush

An arcade racer for Linux and Android, for one player or for friends on a network. Take the Kairo S1 from Sunset Bay into downtown Port Azure, follow the switchbacks of Azure Ridge, or see how long you can keep a lead over the patrols. The roads, city, vehicles, and sound effects are generated in Godot.

![Street race on the coast of Port Azure](docs/race.png)

## Play on Linux

Get a build from [Releases](https://github.com/alizebari320/Redline/releases/latest): `.rpm` for Fedora, `.deb` for Debian and Ubuntu, an AppImage or a portable archive for everything else. You need an x86-64 Linux desktop with glibc 2.34 or later and OpenGL 3.3 or Vulkan.

## Play on Android

The same releases hold an `.apk` for 64-bit ARM phones with Android 7 or newer. Everything works by touch, with buttons you can move and resize, or by tilting the phone. See [Android](ANDROID.md).

## Guides

| Guide | |
|---|---|
| [Installation](INSTALL.md) | Every format, NVIDIA hybrid laptops, Wayland and X11, updates, removal, building |
| [Android](ANDROID.md) | Installation, building, automatic checks |
| [Controls](CONTROLS.md) | Keyboard, gamepad, photo mode, replays |
| [Multiplayer](MULTIPLAYER.md) | Hosting, joining, modes |
| [Dedicated server](SERVER.md) | Options, firewall, systemd |
| [Performance](PERFORMANCE.md) | Settings that matter, benchmark |
| [Troubleshooting](TROUBLESHOOTING.md) | When something does not work |

## Your first drive

Press **Enter** at the title screen to drive. Press **M**, select **North pass**, and follow the cyan route for a climb to Skyline Bridge. Click a road on the map to choose a custom destination. Select **Return to harbor** from the pause menu to start again at Sunset Bay.

Use **WASD** or the **arrow keys** to steer, accelerate and brake. Hold the brake after stopping to reverse. **Space** starts a slide, **Shift** gives nitro, **C** changes the camera, **R** puts you back on the road, **P** opens photo mode and **Esc** pauses. With a gamepad, use the left stick, RT and LT, A to drift and X for nitro. [Controls](CONTROLS.md) lists everything, and all of it can be changed in the settings.

The gearbox shifts automatically unless you choose otherwise. Release nitro to recharge it, or drift to refill faster. Rain reduces grip. Patrols respond to speeding and collisions in Free drive.

![Cockpit camera at Sunset Bay](docs/cockpit.png)

## What to do

- **Events** has 19 disciplines: street and circuit races, elimination, downhill, duels, endurance, drag, time trials, checkpoint sprints, speed traps, ghost races, drifting, highway traffic, parking, street challenges, pursuits, taxi shifts and deliveries. Most have bronze, silver and gold targets.
- **Career** links them into eight chapters with rivals, cups, levels and reputation.
- **Garage** is where you buy cars, tune them and change paint, wheels and body parts.
- **Property** (from the garage) lists garages with parking spaces, businesses that make fuel and repairs cheaper, and what you have found: sights, districts and red tags hidden above the roads.
- **Replays** keeps the last five minutes of driving, with six cameras, slow motion and files you can save.
- **Online** opens free roam, races, time trials, drag races and drift battles for 2 to 16 players. No account is needed.

![Garage customization and performance upgrades](docs/upgrades.png)

## Saves

Progress lives in `${XDG_DATA_HOME:-$HOME/.local/share}/redline-midnight-rush/`. The game saves while driving, when pausing, after purchases and events, and on exit. Updating or removing the game leaves saves, replays and photos alone.

![Daytime drive across Skyline Bridge](docs/bridge.png)

## Run from source and test

Use the official **Godot 4.8 stable** Linux editor (`4.8.stable.official.6b1d9928d`). From the repository root:

```bash
godot --headless --import
godot --path .
```

| Command | What it does |
|---|---|
| `./tests/run.sh` | All headless suites, or only those you name, in a temporary copy with private saves |
| `python3 scripts/check-render.py FOLDER --backend xvfb` | Draws scenes to PNG files and checks for errors and leaks |
| `python3 scripts/check-server.py` | Dedicated server and players as separate processes |
| `python3 scripts/stress.py --minutes 30` | Unattended play in accelerated time, watching memory |
| `python3 scripts/benchmark.py --csv results.csv` | Frame rates and times, see [Performance](PERFORMANCE.md) |
| `python3 scripts/build-linux.py` | All packages and checksums in `dist/` |
| `python3 scripts/check-packages.py --xvfb` | Starts, installs, updates and removes them in a temporary home |
| `python3 scripts/check-desktop.py /path/to/redline wayland` | Real key presses in a private desktop session (needs Mutter and PyGObject) |

`GODOT` selects another path to the editor. GitHub Actions runs the suites, the server check and a short stress run for every pull request; the workflow "Long run and packages" is started by hand or with the label `long-run`; it tests the packages and throws them away. [ARCHITECTURE.md](ARCHITECTURE.md) explains the code.

## Credits and notices

REDLINE uses [Godot Engine](https://godotengine.org/license/) and the Barlow family by the Barlow Project Authors. Font notices are included for [Barlow](fonts/barlow/OFL.txt) and [Barlow Condensed](fonts/barlowcondensed/OFL.txt). Packaged builds include the engine and third-party notices in `copyright`; the AppImage also includes its [runtime notices](linux/AppImage-LICENSE).
