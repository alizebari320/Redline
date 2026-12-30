# REDLINE: Midnight Rush

**Open-world 3D arcade racing for Android and Linux.**

Explore Port Azure, race rivals, drift through mountain roads, customize cars and evade patrols. Play solo or host multiplayer races with friends. Built with Godot.

**[Download REDLINE 2.0.0 for Linux](https://github.com/alizebari320/Redline/releases/tag/v2.0.0)** · [Android builds](#play-on-android) · [What's new](CHANGELOG.md)

**Current source build (unreleased):** All 18 cars are available from the start. Nitro is unlimited, and you can repair your car on the road. These changes came after the published downloads below.

Swipe or drag to browse the cars. In the Garage, tap or click a picture to equip and save the car immediately. In the Dealership, tap a picture to preview the car and choose **Drive this car** to switch. Press **Engine**, **V** or the right stick to hear it.

## Screenshots

### Version 2.0 — Garage and audio settings

| Horizontal car selection | Live audio mixer |
|---|---|
| ![The Garage with six car pictures visible](docs/picker-garage.png) | ![Settings with seven audio sliders](docs/picker-audio.png) |

### Linux — original desktop gameplay

| Street racing | Cockpit view |
|---|---|
| ![Street race on the coast of Port Azure](docs/race.png) | ![Cockpit camera at Sunset Bay](docs/cockpit.png) |
| **Garage and upgrades** | **Skyline Bridge** |
| ![Garage customization and performance upgrades](docs/upgrades.png) | ![Daytime drive across Skyline Bridge](docs/bridge.png) |

### Android — ARM64 emulator gameplay (v1.10.0)

| Touch controls at Sunset Bay | Driving with touch controls |
|---|---|
| ![Android emulator at the start of a drive](docs/android-first-drive.jpg) | ![Android emulator driving at 53 km/h](docs/android-driving.jpg) |

## Download REDLINE

**Version 2.0.0 — Linux x86-64**

| Platform | Download |
|---|---|
| Any supported Linux desktop | [AppImage](https://github.com/alizebari320/Redline/releases/download/v2.0.0/redline-midnight-rush-2.0.0-linux-x86_64.AppImage) · [Portable archive](https://github.com/alizebari320/Redline/releases/download/v2.0.0/redline-midnight-rush-2.0.0-linux-x86_64.tar.gz) |
| Fedora | [RPM package](https://github.com/alizebari320/Redline/releases/download/v2.0.0/redline-midnight-rush-2.0.0-1.x86_64.rpm) |
| Debian and Ubuntu | [Debian package](https://github.com/alizebari320/Redline/releases/download/v2.0.0/redline-midnight-rush_2.0.0_amd64.deb) |
| Dedicated server | [Server archive](https://github.com/alizebari320/Redline/releases/download/v2.0.0/redline-server-2.0.0-linux-x86_64.tar.gz) |
| Checksums | [SHA256SUMS](https://github.com/alizebari320/Redline/releases/download/v2.0.0/SHA256SUMS) |

[Release notes and previous versions](https://github.com/alizebari320/Redline/releases). No GitHub account is needed to download the game.

## Play on Android

The [Android build instructions](ANDROID.md#build) use the same source as Linux. The most recent published APK is the **1.10.0 prerelease**. It predates the new Garage, audio and driving controls.

1. [Download the Android 1.10.0 APK](https://github.com/alizebari320/Redline/releases/download/v1.10.0/redline-midnight-rush-1.10.0-android-arm64.apk) on an ARM64 phone running Android 7 or newer.
2. Open the downloaded file and, if Android asks, allow app installation from the browser or file manager you used.
3. Launch REDLINE. Use the on-screen steering, gas, brake, drift and nitro controls. Touch buttons can be moved and resized, and tilt steering is optional.

See the [Android guide](ANDROID.md) for installation, controls and testing.

## Play on Linux

Make the AppImage executable and run it, or extract the portable archive and run `./redline` from the extracted directory. The desktop version supports keyboard and gamepad. You need an x86-64 Linux desktop with glibc 2.34 or later and OpenGL 3.3 or Vulkan. See the [installation guide](INSTALL.md) for other build formats and system setup.

To verify packages, save SHA256SUMS alongside the downloaded files and run `sha256sum --ignore-missing -c SHA256SUMS`.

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

## Your first drive from the current source

Press **Enter** at the title screen to drive. Click or tap the round minimap, or press **M**, to open the map. Select **North pass** for a climb to Skyline Bridge or pick a road to set a custom destination. Use the **X** in the top right to close the map. Select **Return to harbor** from the pause menu to start again at Sunset Bay.

Use **WASD** or the **arrow keys** to steer, accelerate and brake. To reverse after stopping, hold the brake in automatic or downshift in manual. **Space** starts a slide, **Shift** gives nitro, **C** changes the camera, **R** puts you back on the road, **P** opens photo mode and **Esc** pauses. With a gamepad, use the left stick, RT and LT, A to drift and X for nitro. See [Controls](CONTROLS.md) for the full list.

Hold nitro while accelerating forward for continuous boost. Press **G** or tap the **wrench** to repair damage immediately, even while moving. The gearbox shifts automatically unless you choose otherwise. Rain reduces grip. Patrols respond to speeding and collisions in Free drive.

## What to do

- **Events** has 19 disciplines: street and circuit races, elimination, downhill, duels, endurance, drag, time trials, checkpoint sprints, speed traps, ghost races, drifting, highway traffic, parking, street challenges, pursuits, taxi shifts and deliveries. Most have bronze, silver and gold targets.
- **Career** links them into eight chapters with rivals, cups, levels and reputation.
- **Garage** lets you choose any car, tune it and change paint, wheels and body parts for free.
- **Garage → Garages and property** lists garages and businesses you can claim for free. Start a drive at a garage you own and track the sights, districts and red tags you have found.
- **Replays** keeps the last five minutes of driving, with six cameras, slow motion and files you can save.
- **Online** opens free roam, races, time trials, drag races and drift battles for 2 to 16 players. No account is needed.

## Saves

On Linux, progress lives in `${XDG_DATA_HOME:-$HOME/.local/share}/redline-midnight-rush/`. The game saves while driving, when pausing, after garage changes and events, and on exit. Updating or removing the game leaves saves, replays and photos alone.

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
