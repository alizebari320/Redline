# REDLINE: Midnight Rush

An offline, single-player arcade racer for Linux. Take the Kairo S1 from Sunset Bay into downtown Port Azure, follow the switchbacks of Azure Ridge, or see how long you can keep a lead over the patrols. The roads, city, vehicles, and sound effects are generated in Godot.

![Street race on the coast of Port Azure](docs/race.png)

## Play on Linux

Get a build from [Releases](https://github.com/alizebari320/Redline/releases/latest). All packages include the game engine. You need an x86-64 Linux desktop with glibc 2.34 or later and OpenGL 3.3 support.

- **Portable archive:** extract the `.tar.gz`, open the extracted folder, and run `./redline`. Run `./install.sh` there to add a Games menu shortcut and, if available, the `redline` command in `~/.local/bin`. The installer works for your account without administrator privileges.
- **AppImage:** mark the file executable and launch it. If FUSE is unavailable, append `--appimage-extract-and-run` to the command.
- **Debian or Ubuntu:** open the `.deb` in your package manager. The package name is `redline-midnight-rush`.

To verify downloads, put the release's `SHA256SUMS` in the same folder as the packages and run `sha256sum --ignore-missing -c SHA256SUMS` there.

## Your first drive

Press **Enter** at the title screen to drive. Press **M**, select **North pass**, and follow the cyan route for a climb to Skyline Bridge. Click a road on the map to choose a custom destination. Select **Return to harbor** from the pause menu to start again at Sunset Bay.

Use **WASD** or the **arrow keys** to steer, accelerate and brake. Hold the brake after stopping to reverse. The six-speed gearbox shifts automatically. Accelerate with **Shift** for nitro. Release Shift to recharge, or drift to refill faster. Rain reduces traction, and damage gradually repairs itself after a few seconds without a collision.

- **Space:** handbrake. Tap while steering to start a slide, then release and straighten the car.
- **C** cycles chase, cockpit, hood and bumper cameras. Hold **V** to look back. **L** switches between automatic, off and on for the headlights.
- **R** looks for an open lane. During a timed event it returns you to the course facing forward, before the next gate. Cross gates in the direction of the route. **H** hides the instruments. **F11** switches fullscreen. **Esc** pauses or goes back.
- **P** enters photo mode. Drag or use the arrow keys to orbit, scroll to zoom, and press **Enter** or **F12** to save a clean PNG. Press **P** again to return.
- **Gamepad:** use the left stick, RT and LT to drive. **A** drifts, **X** boosts, **Y** changes cameras, **LB** looks back, **RB** resets, **View** opens GPS, and **Start** pauses. In menus use the D-pad, A and B. The Steering response setting changes how quickly the wheels turn while retaining full steering lock. Choose Photo mode from Pause, orbit with the left stick, zoom with the triggers, hide the overlay with Y, and save with A.

![Cockpit camera at Sunset Bay](docs/cockpit.png)

## Race and earn credits

**Events** lets you try any discipline. **Career** runs the five contracts in order. Win the first four for an extra 3,500 CR each; the finale pays an extra 12,500 CR. Personal bests record your fastest successful times. Every 500 m driven earns another 400 CR.

1. **Drag race:** win an 800 m straight against three opponents. Try boosting as soon as the countdown ends.
2. **Street race:** take eight gates in order and beat the other three cars. Brake before tight turns, then accelerate out of the corner.
3. **Drift challenge:** earn 4,000 points in 60 seconds. Chain slides above 28 km/h. Start a slide shortly after a bonus gate for 300 extra points.
4. **Time trial:** cross Azure Ridge through 20 gates in 115 seconds. Save nitro for the bridge.
5. **Police pursuit:** make distance, use corners to break sight, and keep the escape bar filling. Avoid being pinned at low speed. Patrols also respond to sustained speeding and serious collisions in Free drive.

The four timed courses use closed roads. Free drive and Police pursuit use the traffic density selected in Settings. In the **Garage**, use **Q/E** to browse the five cars, then choose **Buy** or **Equip car**. Change paint, wheels, and the rear wing, or buy up to three stages of engine, tire, and nitro upgrades per car.

![Garage customization and performance upgrades](docs/upgrades.png)

## Saves, performance and removal

Progress lives in `${XDG_DATA_HOME:-$HOME/.local/share}/redline-midnight-rush/`. The game saves periodically while driving, when pausing, after purchases and events, and on normal exit. It restores your free-drive position, GPS destination, credits, garage, settings and records. Unfinished events start over. `driver.json.bak` stores the previous profile. If both profiles are unreadable, the game preserves them and keeps new progress in memory for that session. Photos are in `photos/`.

Medium is the default graphics preset. First launch and the first switch to higher quality can pause while the graphics driver compiles shaders. Low reduces resolution and disables particles. High and Ultra add shadows and multisample anti-aliasing. Enable the FPS counter in Settings to check your system. If a window cannot open, try `--display-driver x11` or `--display-driver wayland` where supported.

For a per-user install, run `"${XDG_DATA_HOME:-$HOME/.local/share}/io.redline.MidnightRush/uninstall.sh"`. Remove a Debian install through your package manager, or delete the AppImage. Saves and photos remain separate.

![Daytime drive across Skyline Bridge](docs/bridge.png)

## Run from source and test

Use the official **Godot 4.8 stable** Linux editor (`4.8.stable.official.6b1d9928d`). From the repository root:

```bash
godot --headless --import
godot --path .
```

Run the headless suites with `./tests/run.sh`. To run selected suites, pass their names, for example `./tests/run.sh profile drive events main`. Tests use a temporary copy and isolated save data.

```bash
python3 scripts/check-render.py /tmp/redline-frames wayland
python3 scripts/benchmark.py
python3 scripts/build-linux.py
python3 scripts/check-packages.py
```

The render and benchmark scripts need Mutter, D-Bus, and working OpenGL. The render check captures gameplay at a fixed simulation rate; the benchmark measures elapsed wall time. For native keyboard input testing, use `python3 scripts/check-desktop.py /absolute/path/to/redline wayland` or select `x11`. This test needs PyGObject, GNU `stdbuf`, and a private Mutter session with remote desktop input support.

The build script verifies and caches the pinned Godot export template and AppImage tools in `.cache/linux/` on the first build. Set `GODOT` to override the editor path. Install `dpkg-deb` to include the Debian package. Outputs and checksums go to `dist/`. The offline package check requires all three packages and Python 3.11.4 or later. It checks the binaries and license notices, runs headless launches, then exercises installation, updates, conflict handling and removal with a temporary home directory.

## Credits and notices

REDLINE uses [Godot Engine](https://godotengine.org/license/) and the Barlow family by the Barlow Project Authors. Font notices are included for [Barlow](fonts/barlow/OFL.txt) and [Barlow Condensed](fonts/barlowcondensed/OFL.txt). Packaged builds include the engine and third-party notices in `copyright`; the AppImage also includes its [runtime notices](linux/AppImage-LICENSE).
