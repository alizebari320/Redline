<p align="center"><img src="docs/brand/logo.png" alt="Alpha Go: the A7 logo above a black and orange supercar" width="360"></p>

<h1 align="center">Alpha Go</h1>

<p align="center">
  <strong>Open-world arcade racing for Linux and Android</strong><br>
  <a href="https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/redline-midnight-rush-2.3.0-android-arm64.apk">Android APK 2.3.0</a> ·
  <a href="https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.AppImage">Linux AppImage 2.2.0</a> ·
  <a href="#downloads">All downloads</a> ·
  <a href="#run-from-source">Run from source</a> ·
  <a href="#your-first-drive">First drive</a> ·
  <a href="CONTROLS.md">Controls</a> ·
  <a href="MULTIPLAYER.md">Multiplayer</a>
</p>

Seven lamps span Skyline Bridge. Each crew in Port Azure holds a key. Win all seven and the city races by your rules for a year.

Start **Career** with an 800-metre drag race at Sunset Bay, take the mountain pass in **Free drive**, or host a drift battle for up to **16 players**. You can play solo offline. Multiplayer needs no account.

## Badinan Coast

Choose **کوردی (بادینی)** in the main menu or change **Settings → Accessibility → Language**. Choose **Badinan Coast** (**کەنارێ بەھدینان**) for a direct start at the bazaar. The coast has 18.8 km of road, its own events and landmarks, and joins the original world through the airport road. Every text is translated; [notes for a native reviewer](docs/badini-review.md) list the words that need a second look.

On Android, lower graphics presets load a smaller area around the car. Run `bash tests/run.sh badini coast touch_ui world_stream` to check the language, the coast, the touch screen and streaming.

The public project includes the updated garage. Owners of the private Tourbillon starter can run `python3 scripts/tourbillon.py STARTER.zip ../private-preview` with NumPy and Godot 4.8. This creates a separate local project with a custom cockpit, estimated handling, four exterior detail levels and separate saves. Keep the generated project and builds private. The Arabic-script font is Noto Sans Arabic Bold, distributed under the [SIL Open Font License](fonts/badini/OFL.txt).

## Run from source

**Version 2.3.0 is available for Android and from source; Linux downloads remain at 2.2.0.** Three downloadable real-car meshes replace older garage models: BMW M4 Competition, BMW M3 E30 and Tesla Model 3, with mobile detail levels and updated garage pictures. The M4 and Model 3 include imported cabin geometry. The E30 keeps an approximate cockpit. All 18 cars are available on new and existing profiles. Upgrades, paint, body parts, services and property claims are free. Nitro is unlimited, and you can repair a moving car. [Download the game](#downloads) or run the same project from source below.

On Linux, install the [Godot 4.8 stable editor](https://godotengine.org/download/archive/4.8-stable/) as `godot`. Extract the [source ZIP](https://github.com/alizebari320/alpha-go/archive/refs/heads/main.zip) and run these commands in the folder containing `project.godot`:

```bash
godot --headless --import
godot --path .
```

To try touch controls on desktop, launch with `godot --path . -- --touch`. To make an installable build, follow the [Linux packaging guide](INSTALL.md#build-the-packages) or [Android APK guide](ANDROID.md#build).

## Downloads

**[Linux: REDLINE: Midnight Rush 2.2.0](https://github.com/alizebari320/alpha-go/tree/downloads/2.2.0)**: better races and handling, a larger Badinan Coast, new car models and the whole game in Badini. All packages include the engine.

- **Linux x86-64 (2.2.0):** [AppImage](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.AppImage) · [Portable archive](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.tar.gz) · [Fedora RPM](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-1.x86_64.rpm) · [Debian / Ubuntu](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush_2.2.0_amd64.deb)
- **Android ARM64 (2.3.0):** [Download the 2.3.0 APK](https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/redline-midnight-rush-2.3.0-android-arm64.apk). **Fresh installation required** (new signing key); [read this before uninstalling 2.2.0 or an older version](ANDROID.md#moving-from-220-or-earlier). · [Android SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/SHA256SUMS)
- **Server and verification:** [Linux dedicated server](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-server-2.2.0-linux-x86_64.tar.gz) · [Linux SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/SHA256SUMS) · [Previous releases](https://github.com/alizebari320/alpha-go/releases)

**Linux x86-64** requires glibc 2.34 or newer. Extract the portable archive and run `./redline` inside it, or mark the AppImage executable and open it. If FUSE is unavailable, launch the AppImage with `--appimage-extract-and-run`. [Linux installation guide](INSTALL.md)

**Android** requires Android 7 or newer, an ARM64 processor and OpenGL ES 3.0. Open the APK on your device and allow installation from that browser or file manager when prompted. [Android installation guide](ANDROID.md#install)

To verify a Linux download, put its release’s `SHA256SUMS` beside it and run `sha256sum --ignore-missing -c SHA256SUMS` in that folder.

## Your first drive

<p align="center">
  <a href="docs/picker-garage.png"><img src="docs/picker-garage.png" width="49%" alt="Garage with the Kairo S1 equipped and six of the 18 car pictures visible"></a>
  <a href="docs/touch-drive.png"><img src="docs/touch-drive.png" width="49%" alt="Free drive with the touch steering, repair, brake, gas and unlimited nitro controls"></a>
</p>

*The Garage and touch controls in version 2.2.0, captured in Godot on Linux.*

1. **Pick a car.** In the Garage, swipe or drag to browse. Tap or click a picture once to equip the car and save your choice. To compare cars first, use the Dealership. Press **Engine** to listen, then **Drive this car** to switch.
2. **Find the bridge.** Choose **Free drive**. Click or tap the round minimap, or press `M`. Select **North pass**, close the map with the **×** in the top right, and follow the route up Azure Ridge to Skyline Bridge.
3. **Try the descent.** Change cameras with `C`. Hold nitro while accelerating forward. If you hit a barrier, press `G` or tap the wrench to repair in place. `R` puts you back on the road.

### Driving controls

- **Keyboard:** `WASD` or arrow keys to drive, `Space` to drift, `Shift` for nitro, `P` for photo mode and `Esc` to pause.
- **Gamepad:** steer with the left stick, accelerate with `RT`, brake with `LT`, drift with `A`, boost with `X` and open the map with `View`. Assign repair in **Settings → Input → Change controls**.
- **Touch:** hold **Nitro** to accelerate and boost with one finger. Pinch the map to zoom and drag to pan. You can move and resize the buttons or steer by tilting the device.

[All controls, including manual gears, photo mode and replays](CONTROLS.md)

## Around Port Azure

- **Career:** race through 49 events in eight chapters. Earn XP, medals and reputation, then challenge each crew for its key.
- **Events:** pick from 24 events. Chase your best lap in a ghost race, escape a police roadblock, or try to deliver four fragile parcels before closing time.
- **Free drive:** find hidden tags, claim a garage as a starting point and explore Redrock Canyon. Save the last five minutes of a drive in **Replays** or frame a shot in **Photo mode**.
- **Online:** [host or join a game](MULTIPLAYER.md) for 2–16 players. Choose free roam, street races, time trials, drag races or drift battles. Use matching game and [server](SERVER.md) builds.

## Saves and support

Linux stores profiles, replays, ghosts and photos in `${XDG_DATA_HOME:-$HOME/.local/share}/redline-midnight-rush/`. Copy that folder to back up your progress. On Android, install updates signed with the same key over the existing app. Uninstalling deletes its saves.

[Troubleshooting](TROUBLESHOOTING.md) · [Performance](PERFORMANCE.md) · [Changelog](CHANGELOG.md) · [All releases](https://github.com/alizebari320/alpha-go/releases)

<details>
<summary><strong>Development and testing</strong></summary>

Use the official Godot `4.8.stable.official.6b1d9928d` Linux editor. Set `GODOT` if the scripts need a different path to the executable. Run commands from the project root.

```bash
./tests/run.sh                         # All suites with isolated saves
./tests/run.sh touch_ui                # Garage, map and driving gestures
python3 scripts/check-server.py        # Dedicated server and clients
python3 scripts/stress.py --minutes 30 # Accelerated play and memory checks
python3 scripts/benchmark.py --csv results.csv
```

To capture the two interface screenshots with Mutter and D-Bus, run `python3 scripts/check-render.py out --backend wayland --shots picker touch`. For Xvfb, use `--backend xvfb`.

`python3 scripts/build-linux.py` writes packages and checksums to `dist/`. Run `python3 scripts/check-packages.py --xvfb` to test installation, updates and removal in a temporary home.

[Architecture](ARCHITECTURE.md) · [Test results](TEST_RESULTS.md) · [Build requirements](INSTALL.md#from-source)

</details>

## Credits

REDLINE: Midnight Rush runs on [Godot Engine](https://godotengine.org/license/) and uses [Barlow](fonts/barlow/OFL.txt), [Barlow Condensed](fonts/barlowcondensed/OFL.txt) and [Noto Sans Arabic](fonts/badini/OFL.txt). Packages include engine and third-party notices in `copyright`. The AppImage also includes its [runtime notices](linux/AppImage-LICENSE).

The retired Kairo S1 was based on **Car Concept** by Eric Chadwick, (c) 2024 Darmstadt Graphics Group GmbH. The Solstice R, Auriga Nocturne and Terrax Bastion are based on **Collect Cars** by drcollect. Both are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and were reshaped, simplified and repainted for this game. The three new real-car meshes are credited to SRT Performance (BMW M4), Martin Trafas (BMW M3 E30), and Ameer Studio (Tesla Model 3) under CC BY 4.0. [All asset credits](ASSET_CREDITS.md)
