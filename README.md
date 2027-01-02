<p align="center"><img src="docs/brand/logo.png" alt="Alpha Go: the A7 logo above a black and orange supercar" width="360"></p>

<h1 align="center">Alpha Go</h1>

<p align="center">
  <strong>Open-world arcade racing for Linux and Android</strong><br>
  <a href="#downloads">Android APK</a> ·
  <a href="https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.AppImage">Linux AppImage 2.2.0</a> ·
  <a href="#downloads">All downloads</a> ·
  <a href="#run-from-source">Run from source</a> ·
  <a href="#your-first-drive">First drive</a> ·
  <a href="CONTROLS.md">Controls</a> ·
  <a href="MULTIPLAYER.md">Multiplayer</a>
</p>

Seven lamps span Skyline Bridge. Each crew in Port Azure holds a key. Win all seven and the city races by your rules for a year.

Start **Career** with an 800-metre drag race at Sunset Bay, take the mountain pass in **Free drive**, or host a drift battle for up to **16 players**. You can play solo offline. Multiplayer needs no account.

## What is new in 3.0.1

- **Every car drives its own way.** Driven wheels, weight, height, gears and engine now fit each body, and slides can be caught. [Handling table](docs/fleet.md#handling-data)
- **Better rivals and traffic.** Rivals avoid stopped cars and make human mistakes. Traffic drives round you when you park and crashes less.
- **A clear view on phones.** The speedometer and messages no longer cover your car, and the race overlay needs less work.
- **Better Badini.** 166 texts and three signs were corrected in a second reading.
- **Installs over 3.0.0** and keeps your progress.

## What was new in 3.0.0

- **15 new cars made by an artist.** Every car drawn by code has been replaced. With the BMW M4, BMW M3 E30 and Tesla Model 3 there are 18 different cars. [Fleet table](docs/fleet.md)
- **Real cockpits.** You sit in each car's own cabin, with its own steering wheel, dashboard and mirrors, and see the road through the windscreen. Seat height can be changed.
- **Less stutter.** Saving no longer blocks a drive, shop signs are not rebuilt as you pass, and touch reaches the car in the same step. You can [measure your own phone](ANDROID.md#performance-test).
- **A new loop on Badinan Coast.** A denser shopping district (Nizarke), a quiet quarter with gardens (Malta) and a mountain road over Gara, joined to the existing streets, with a new race.
- **A new name and logo.** The game is now called Alpha Go. Older releases keep the name REDLINE: Midnight Rush.

[Full changelog](CHANGELOG.md)

![Cockpit of the BMW M4](docs/3.0/m4-cockpit.jpg)

![The eastern loop of Badinan Coast](docs/3.0/eastern-loop.jpg)

[All 18 cars](docs/3.0/cars.jpg) · [All 18 cockpits](docs/3.0/cockpits.jpg)

## Badinan Coast

Choose **کوردی (بادینی)** in the main menu or change **Settings → Accessibility → Language**. Choose **Badinan Coast** (**کەنارێ بەھدینان**) for a direct start at the bazaar. The coast has its own events and landmarks and joins the original world through the airport road. Version 2.2.0 had 18.8 km of road there; 3.0.0 adds the eastern loop with 4.9 km of road and 19 junctions. Every text is translated; [notes for a native reviewer](docs/badini-review.md) list the words that need a second look.

On Android, lower graphics presets load a smaller area around the car. Run `bash tests/run.sh badini coast touch_ui world_stream` to check the language, the coast, the touch screen and streaming.

The public project includes the updated garage. Owners of the private Tourbillon starter can run `python3 scripts/tourbillon.py STARTER.zip ../private-preview` with NumPy and Godot 4.8. This creates a separate local project with a custom cockpit, estimated handling, four exterior detail levels and separate saves. Keep the generated project and builds private. The Arabic-script font is Noto Sans Arabic Bold, distributed under the [SIL Open Font License](fonts/badini/OFL.txt).

## Run from source

All 18 cars are available on new and existing profiles. Upgrades, paint, body parts, services and property claims are free. Nitro is unlimited, and you can repair a moving car.

On Linux, install the [Godot 4.8 stable editor](https://godotengine.org/download/archive/4.8-stable/) as `godot`. Extract the [source ZIP](https://github.com/alizebari320/alpha-go/archive/refs/heads/main.zip) and run these commands in the folder containing `project.godot`:

```bash
godot --headless --import
godot --path .
```

To try touch controls on desktop, launch with `godot --path . -- --touch`. To make an installable build, follow the [Linux packaging guide](INSTALL.md#build-the-packages) or [Android APK guide](ANDROID.md#build).

## Downloads

### Preview: Alpha Go 3.0.1

- **Android ARM64:** [Download the 3.0.1 APK](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/alpha-go-3.0.1-android-arm64.apk)
- **Linux x86-64:** [AppImage](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush-3.0.1-linux-x86_64.AppImage) · [Portable archive](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush-3.0.1-linux-x86_64.tar.gz) · [Fedora RPM](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush-3.0.1-1.x86_64.rpm) · [Debian / Ubuntu](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush_3.0.1_amd64.deb) · [Dedicated server](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-server-3.0.1-linux-x86_64.tar.gz)
- [SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/SHA256SUMS) · [All files of 3.0.1](https://github.com/alizebari320/alpha-go/tree/downloads/3.0.1)

It is a **preview** because its speed has not been measured on a real phone and no native speaker has reviewed the Badini texts yet. **If you have 3.0.0, install it over the old app and your progress stays.** Version 2.3.0 and older have another signing key: [read this before you remove one of them](ANDROID.md#moving-from-an-older-version).

The [files of 3.0.0](https://github.com/alizebari320/alpha-go/tree/downloads/3.0.0) stay available.

### Stable: 2.3.0 for Android, 2.2.0 for Linux

**[Linux: REDLINE: Midnight Rush 2.2.0](https://github.com/alizebari320/alpha-go/tree/downloads/2.2.0)**: better races and handling, a larger Badinan Coast, new car models and the whole game in Badini. All packages include the engine.

- **Linux x86-64 (2.2.0):** [AppImage](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.AppImage) · [Portable archive](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.tar.gz) · [Fedora RPM](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-1.x86_64.rpm) · [Debian / Ubuntu](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush_2.2.0_amd64.deb)
- **Android ARM64 (2.3.0):** [Download the 2.3.0 APK](https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/redline-midnight-rush-2.3.0-android-arm64.apk). It has a different signing key from 3.0.1 and from 2.2.0. · [Android SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/SHA256SUMS)
- **Server and verification:** [Linux dedicated server](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-server-2.2.0-linux-x86_64.tar.gz) · [Linux SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/SHA256SUMS) · [Previous releases](https://github.com/alizebari320/alpha-go/releases)

**Linux x86-64** requires glibc 2.34 or newer. Extract the portable archive and run `./redline` inside it, or mark the AppImage executable and open it. If FUSE is unavailable, launch the AppImage with `--appimage-extract-and-run`. [Linux installation guide](INSTALL.md)

**Android** requires Android 7 or newer, an ARM64 processor and OpenGL ES 3.0. Open the APK on your device and allow installation from that browser or file manager when prompted. [Android installation guide](ANDROID.md#install)

To verify a Linux download, put its release’s `SHA256SUMS` beside it and run `sha256sum --ignore-missing -c SHA256SUMS` in that folder.

## Your first drive

<p align="center">
  <a href="docs/picker-garage.png"><img src="docs/picker-garage.png" width="49%" alt="Garage with the Kairo S1 equipped and six of the 18 car pictures visible"></a>
  <a href="docs/touch-drive.png"><img src="docs/touch-drive.png" width="49%" alt="Free drive with the touch steering, repair, brake, gas and unlimited nitro controls"></a>
</p>

*The Garage and touch controls in version 2.2.0, before the new cars, captured in Godot on Linux.*

1. **Pick a car.** In the Garage, swipe or drag to browse. Tap or click a picture once to equip the car and save your choice. To compare cars first, use the Dealership. Press **Engine** to listen, then **Drive this car** to switch.
2. **Find the bridge.** Choose **Free drive**. Click or tap the round minimap, or press `M`. Select **North pass**, close the map with the **×** in the top right, and follow the route up Azure Ridge to Skyline Bridge.
3. **Try the descent.** Change cameras with `C`. Hold nitro while accelerating forward. If you hit a barrier, press `G` or tap the wrench to repair in place. `R` puts you back on the road.

### Driving controls

- **Keyboard:** `WASD` or arrow keys to drive, `Space` to drift, `Shift` for nitro, `P` for photo mode and `Esc` to pause.
- **Gamepad:** steer with the left stick, accelerate with `RT`, brake with `LT`, drift with `A`, boost with `X` and open the map with `View`. Assign repair in **Settings → Input → Change controls**.
- **Touch:** hold **Nitro** to accelerate and boost with one finger. Pinch the map to zoom and drag to pan. You can move and resize the buttons or steer by tilting the device.

[All controls, including manual gears, photo mode and replays](CONTROLS.md)

## Around Port Azure

- **Career:** race through the events of eight chapters. Earn XP, medals and reputation, then challenge each crew for its key.
- **Events:** pick from more than 20 events. Chase your best lap in a ghost race, escape a police roadblock, or try to deliver four fragile parcels before closing time.
- **Free drive:** find hidden tags, claim a garage as a starting point and explore Redrock Canyon. Save the last five minutes of a drive in **Replays** or frame a shot in **Photo mode**.
- **Online:** [host or join a game](MULTIPLAYER.md) for 2–16 players. Choose free roam, street races, time trials, drag races or drift battles. Use matching game and [server](SERVER.md) builds.

## Saves and support

Linux stores profiles, replays, ghosts and photos in `${XDG_DATA_HOME:-$HOME/.local/share}/redline-midnight-rush/`. Copy that folder to back up your progress. On Android, updates signed with the same key install over the existing app and keep your progress. Uninstalling deletes its saves.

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

[Architecture](ARCHITECTURE.md) · [3.0 ledger](docs/overhaul-3.0.md) · [Open-source review](docs/open-source-review.md) · [Test results](TEST_RESULTS.md) · [Build requirements](INSTALL.md#from-source)

</details>

## Credits

Alpha Go runs on [Godot Engine](https://godotengine.org/license/) and uses [Barlow](fonts/barlow/OFL.txt), [Barlow Condensed](fonts/barlowcondensed/OFL.txt) and [Noto Sans Arabic](fonts/badini/OFL.txt). Packages include engine and third-party notices in `copyright`. The AppImage also includes its [runtime notices](linux/AppImage-LICENSE).

Fifteen cars are by **Daniel Zhabotinsky**. The BMW M4 is by SRT Performance, the BMW M3 E30 by Martin Trafas and the Tesla Model 3 by Ameer Studio. All are licensed under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and were adapted for this game. The A7 logo was supplied by the project owner. [All asset credits](ASSET_CREDITS.md)

The game is independent. Car makers have not endorsed it, and their names and marks belong to them.
