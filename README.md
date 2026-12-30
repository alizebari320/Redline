# REDLINE: Midnight Rush

**Open-world 3D arcade racing for Android and Linux.**

Explore Port Azure, race rivals, drift through mountain roads, customize cars and evade patrols. Play solo or host multiplayer races with friends. Built with Godot.

## Screenshots

### Linux — desktop gameplay

| Street racing | Cockpit view |
|---|---|
| ![Street race on the coast of Port Azure](docs/race.png) | ![Cockpit camera at Sunset Bay](docs/cockpit.png) |
| **Garage and upgrades** | **Skyline Bridge** |
| ![Garage customization and performance upgrades](docs/upgrades.png) | ![Daytime drive across Skyline Bridge](docs/bridge.png) |

### Android — ARM64 emulator gameplay (v1.10.0)

| Touch controls at Sunset Bay | Driving with touch controls |
|---|---|
| ![Android emulator at the start of a drive](docs/android-first-drive.jpg) | ![Android emulator driving at 53 km/h](docs/android-driving.jpg) |

*Desktop screenshots are from the original Linux version; Android screenshots are genuine captures from the ARM64 first-drive emulator test.*

## Download REDLINE

**Version 1.10.0 — pre-release (Android and Linux)**

| Platform | Download |
|---|---|
| Android (ARM64) | [Download APK](https://github.com/alizebari320/Redline/releases/download/v1.10.0/redline-midnight-rush-1.10.0-android-arm64.apk) |
| Linux (x86-64) | [Download portable game (.tar.gz)](https://github.com/alizebari320/Redline/releases/download/v1.10.0/redline-midnight-rush-1.10.0-linux-x86_64.tar.gz) |
| Linux dedicated server (x86-64) | [Download server (.tar.gz)](https://github.com/alizebari320/Redline/releases/download/v1.10.0/redline-server-1.10.0-linux-x86_64.tar.gz) |
| Checksums | [SHA256SUMS](https://github.com/alizebari320/Redline/releases/download/v1.10.0/SHA256SUMS) |

[Release notes and all available files](https://github.com/alizebari320/Redline/releases/tag/v1.10.0) · [Stable Linux v1.0.0](https://github.com/alizebari320/Redline/releases/tag/v1.0.0)

This is a private repository: sign in to GitHub with repository access to download. Version 1.10.0 is a pre-release; Android has passed an ARM64 emulator launch and first-drive smoke test, but complete testing on physical phones is still pending. The portable Linux archive is the currently published v1.10.0 desktop package.

## Play on Android

1. Download the APK above on an ARM64 phone running Android 7 or newer.
2. Open the downloaded file and, if Android asks, allow app installation from the browser or file manager you used.
3. Launch REDLINE. Use the on-screen steering, gas, brake, drift and nitro controls. Touch buttons can be moved and resized, and tilt steering is optional.

See the [Android guide](https://github.com/alizebari320/Redline/blob/v1.10.0/ANDROID.md) for installation, controls and testing.

## Play on Linux

Download the portable archive, extract it, open the extracted directory and run `./redline`. The desktop version supports keyboard and gamepad. You need an x86-64 Linux desktop with glibc 2.34 or later and OpenGL 3.3 or Vulkan. See the [installation guide](https://github.com/alizebari320/Redline/blob/v1.10.0/INSTALL.md) for other build formats and system setup.

To verify packages, save SHA256SUMS alongside the downloaded files and run `sha256sum --ignore-missing -c SHA256SUMS`.

## Source code and version status

The default branch contains the stable Linux v1.0.0 source. The Android and expanded Linux game in v1.10.0 is available in the [versioned source](https://github.com/alizebari320/Redline/tree/v1.10.0) and [development branch](https://github.com/alizebari320/Redline/tree/development/redline-next-generation). The following game features and guides describe v1.10.0; see the [original v1.0.0 README](https://github.com/alizebari320/Redline/blob/e10d20e956e215877f121955ca28b55abddadf5d/README.md) for the stable source instructions.

## Guides

| Guide | |
|---|---|
| [Installation](https://github.com/alizebari320/Redline/blob/v1.10.0/INSTALL.md) | Every format, NVIDIA hybrid laptops, Wayland and X11, updates, removal, building |
| [Android](https://github.com/alizebari320/Redline/blob/v1.10.0/ANDROID.md) | Installation, building, automatic checks |
| [Controls](https://github.com/alizebari320/Redline/blob/v1.10.0/CONTROLS.md) | Keyboard, gamepad, photo mode, replays |
| [Multiplayer](https://github.com/alizebari320/Redline/blob/v1.10.0/MULTIPLAYER.md) | Hosting, joining, modes |
| [Dedicated server](https://github.com/alizebari320/Redline/blob/v1.10.0/SERVER.md) | Options, firewall, systemd |
| [Performance](https://github.com/alizebari320/Redline/blob/v1.10.0/PERFORMANCE.md) | Settings that matter, benchmark |
| [Troubleshooting](https://github.com/alizebari320/Redline/blob/v1.10.0/TROUBLESHOOTING.md) | When something does not work |

## Your first drive

Press **Enter** at the title screen to drive. Press **M**, select **North pass**, and follow the cyan route for a climb to Skyline Bridge. Click a road on the map to choose a custom destination. Select **Return to harbor** from the pause menu to start again at Sunset Bay.

Use **WASD** or the **arrow keys** to steer, accelerate and brake. Hold the brake after stopping to reverse. **Space** starts a slide, **Shift** gives nitro, **C** changes the camera, **R** puts you back on the road, **P** opens photo mode and **Esc** pauses. With a gamepad, use the left stick, RT and LT, A to drift and X for nitro. [Controls](https://github.com/alizebari320/Redline/blob/v1.10.0/CONTROLS.md) lists everything, and all of it can be changed in the settings.

The gearbox shifts automatically unless you choose otherwise. Release nitro to recharge it, or drift to refill faster. Rain reduces grip. Patrols respond to speeding and collisions in Free drive.

## What to do

- **Events** has 19 disciplines: street and circuit races, elimination, downhill, duels, endurance, drag, time trials, checkpoint sprints, speed traps, ghost races, drifting, highway traffic, parking, street challenges, pursuits, taxi shifts and deliveries. Most have bronze, silver and gold targets.
- **Career** links them into eight chapters with rivals, cups, levels and reputation.
- **Garage** is where you buy cars, tune them and change paint, wheels and body parts.
- **Property** (from the garage) lists garages with parking spaces, businesses that make fuel and repairs cheaper, and what you have found: sights, districts and red tags hidden above the roads.
- **Replays** keeps the last five minutes of driving, with six cameras, slow motion and files you can save.
- **Online** opens free roam, races, time trials, drag races and drift battles for 2 to 16 players. No account is needed.

## Saves

On Linux, progress lives in `${XDG_DATA_HOME:-$HOME/.local/share}/redline-midnight-rush/`. The game saves while driving, when pausing, after purchases and events, and on exit. Updating or removing the game leaves saves, replays and photos alone.

## Run from source and test

Use the official **Godot 4.8 stable** Linux editor (`4.8.stable.official.6b1d9928d`). From the **v1.10.0 source** repository root:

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
| `python3 scripts/benchmark.py --csv results.csv` | Frame rates and times, see [Performance](https://github.com/alizebari320/Redline/blob/v1.10.0/PERFORMANCE.md) |
| `python3 scripts/build-linux.py` | All packages and checksums in `dist/` |
| `python3 scripts/check-packages.py --xvfb` | Starts, installs, updates and removes them in a temporary home |
| `python3 scripts/check-desktop.py /path/to/redline wayland` | Real key presses in a private desktop session (needs Mutter and PyGObject) |

`GODOT` selects another path to the editor. GitHub Actions runs the suites, the server check and a short stress run for every pull request; the workflow "Long run and packages" is started by hand or with the label `long-run`; it tests the packages and throws them away. [ARCHITECTURE.md](https://github.com/alizebari320/Redline/blob/v1.10.0/ARCHITECTURE.md) explains the code.

## Credits and notices

REDLINE uses [Godot Engine](https://godotengine.org/license/) and the Barlow family by the Barlow Project Authors. Font notices are included for [Barlow](fonts/barlow/OFL.txt) and [Barlow Condensed](fonts/barlowcondensed/OFL.txt). Packaged builds include the engine and third-party notices in `copyright`; the AppImage also includes its [runtime notices](linux/AppImage-LICENSE).
