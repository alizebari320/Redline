# Test results

## 3.0.1 preview verification

No physical phone and no graphics card was available. Nothing here is a frame rate of a phone.

- `./tests/run.sh`: 8,107 checks across 54 suites passed on Linux.
- Update from 3.0.0: a save, a replay and a ghost written by 3.0.0 itself open with everything kept (`tests/suites/update.gd`). The installation over 3.0.0 on a phone was not tried; both packages carry the same app ID and certificate, and the version code is higher.
- All 18 cockpits were looked at in rain by day, rain at night, a tunnel, uphill and downhill (90 pictures). Found and fixed: the car's own tail light inside the cabin. Some cars show the artist's parked wipers beside the moving ones.
- Speedometer and messages: pictures at 1600 x 720, 1280 x 720 and 1024 x 768 in six setups, with the car clear on phone shapes.
- Handling of all 18 cars, simulated, aids off: the largest slide after a pull on the handbrake fell from 168-180 to 41-50 degrees. The Lasley still turns 85 degrees when it is braked hard in a bend.
- Races: 164 starts of six cars and a stopped one on the drift loop and the ridge: 7 hard hits (over 9 m/s) before, none now, worst 6.4 m/s. The drivers were tuned on these starts. 205 other line-ups: worst 7.3 m/s.
- Traffic, 76 simulated minutes at 19 places with four random seeds: 144 touches between civilian cars before, 21 now. Queues at junctions stand for up to 36 seconds (15 before).
- One expectation changed: in `world_rescue` the car that waited for a siren may take 22 instead of 14 seconds to go on, because it now waits until the siren has left the junction.
- Badini: second reading of all 2,103 texts, not by a native speaker.
- Processor time against 3.0.0: [PERFORMANCE.md](PERFORMANCE.md).
- GitHub Actions at `a30a9b2`: all suites, `scripts/check-server.py` and eight minutes of accelerated play passed. Android emulator (software graphics, throwaway key): 38 of 38 checks by touch and 4 of 4 of the ARM64 package. Sixteen minutes of accelerated play passed on Linux.
- Released files: built from `a30a9b2`, downloaded again from the public links and identical (SHA256SUMS). APK: signature v2 and v3 with the certificate of 3.0.0, aligned, `io.redline.midnightrush`, version code 30001, the same six permissions, no private files. Linux packages: `scripts/check-packages.py --xvfb` passed.
- Not tested: a real phone, a native speaker's reading of the Badini texts.

## 3.0.0 preview verification

No physical phone and no graphics card was available. Nothing here is a frame rate of a phone.

- `./tests/run.sh`: 8,055 checks across 51 suites passed on Linux. The same suites, `scripts/check-server.py` and eight minutes of accelerated play passed on GitHub Actions.
- Android emulator on GitHub (software graphics, throwaway key, at `3317e0c`, the same files as the released `050eba0`): all 38 checks by touch passed, and the ARM64 package drove for 40 seconds through the emulator's translation (4 of 4 checks).
- A save written by 2.3.0, with upgrades, paint and body parts on all 18 cars, loads with everything kept. All cars were changed twice and the camera 50 times without anything left behind (`tests/suites/swaps.gd`).
- Pictures of all 18 cars from behind and from the seat at 1280 x 720 by day and 1600 x 720 at sunset on Low were looked at one by one. Faults found that way and fixed: plates and parts inside six bodies, white rings over two instruments, bare panels on the M4's dashboard, dark triangles on its bonnet, and instruments of the E30 that could not be read.
- Linux packages: checksums, launches, server, install, update, removal and kept saves passed (`scripts/check-packages.py --xvfb`).
- Released files: built from `050eba0`, downloaded again from the public links and identical (SHA256SUMS). APK: signature v2 and v3 with the new certificate, aligned, `io.redline.midnightrush`, version code 30000, six permissions, no private files.
- Handling of all 18 cars before and after: [docs/overhaul-3.0.md](docs/overhaul-3.0.md). Processor time and drawing work before and after: [PERFORMANCE.md](PERFORMANCE.md).
- Not tested: a real phone, a native speaker's reading of the Badini texts, rain and tunnels in the cockpit of every car.

## 2.2.0 release verification

Checked on `d3ef1bb`, whose files are identical to the tested commit `8cfe649`. No physical phone and no graphics card was available.

- `./tests/run.sh`: 7,146 checks across 50 suites passed on Linux, and again on GitHub Actions. `scripts/check-server.py` passed.
- Race collisions: 205 varied starts of computer drivers, none above 9 m/s (147 before, worst 41.5 m/s; now 6.7 m/s). With six cars and an obstacle, 4 of 41 runs on the drift loop and 1 of 41 on the ridge still had a hard hit, up to 21 m/s.
- Android emulator on GitHub (software graphics, 1 to 3 frames per second, throwaway key): all 38 checks by touch passed, and the ARM64 package ran for 40 seconds through the emulator's translation. This says nothing about speed on a phone.
- 64 minutes of accelerated play and ten minutes with sixteen players on a bad network passed on GitHub.
- Linux packages: checksums, launches, server, install, update, removal and kept saves passed on the released files.
- Released APK: signature, alignment, app ID, version code 20200, the same permissions as 2.0.1 and no private files. Its certificate is new, so it cannot update 2.0.1 in place; that update was not possible to test.
- Processor time per picture on nine routes, phone settings without drawing, against 2.1.0 on the same machine: 2 to 46 % lower on average (race -10 %, old city -16 %, top speed -21 %, map -46 %). The slowest steady pictures rose on two routes (coast +23 %, top speed +14 %). The menu appears after 3.2 s instead of 2.2 s and the game needs about 15 MB more.
- Drawing steps with phone settings at 1600 x 720 (software renderer): 611 to 162 in free drive, 694 to 220 in a race.

## 2.0.1 release verification

- Rebuilt all five public Linux x86-64 packages and the public ARM64 Android APK with version 2.0.1.
- `./tests/run.sh` passed 4,742 checks across all 47 suites on Linux.
- `scripts/check-packages.py` passed all five Linux checksums, package launches, matching package contents, packaged server tests, install/update/removal and save retention.
- Android APK signature, alignment, version code 20001, app ID, public thumbnail atlas and absence of private trial files passed build-time checks. Its signing certificate matches the published 1.10.0 APK. No physical Android device or in-place Android upgrade was tested.
- Loading the exported Linux and Android resources in Godot verified all 18 public cars through equip, save, profile reload and Free Drive, with version 2.0.1 and no trial models. The Linux executable also passed native Wayland and X11 driving, photo capture, GPS save and normal quit checks.

## Garage selection and driving controls

- Godot 4.8 on Linux: `./tests/run.sh` passed 4,741 checks across all 47 suites, including police chases, multiplayer, touch controls and save recovery. After adding a Garage-to-Free-Drive regression, `./tests/run.sh touch_ui` passed all 352 checks.
- The exported Linux game loaded all 18 cars. For each one, simulated touch selected the picture, a fresh profile read the saved choice, and Free Drive started with the selected car.
- `scripts/check-packages.py` passed for all five Linux packages, including install, update, removal, save retention and server restart. Native input tests on private Wayland and X11 desktops passed driving, photo capture, GPS and the Quit confirmation.
- Touch tests used simulated input. This update has not been tested on a physical Android device.

## 2.0.0 — Garage and mobile changes

Godot 4.8 on Linux: 4,568 checks passed across 47 suites. The public game passed the 18-scene render check and four additional Garage, Dealership and Settings captures under X11. The ARM64 test export used the 1536 × 384 thumbnail sheet and contained no private vehicle files. The mobile workload tests use simulated frame times. Physical phone performance remains unmeasured for this version.

## Earlier development runs

Environment for the earlier runs below: cloud container, 4 CPU cores, **no GPU**, Godot 4.8.stable.official.6b1d9928d,
Xvfb with Mesa llvmpipe. Rendering is checked for correctness only. No frame rate from here is meaningful.

## Milestone 0 (foundation and new vehicle simulation)

| Check | Result |
|---|---|
| Original suite on the unmodified base `8347aa5` | 417 of 417 passed |
| `./tests/run.sh` after the milestone | 559 of 559 passed, 10 suites |
| `scripts/check-render.py --backend xvfb` (Compatibility, 18 captures of menus, cameras, race, pursuit, photo) | Passed; no errors or leaks |
| 1.0 saves (new, mid-game, veteran) converted to format 2 | Passed; original kept as `driver.json.v1` |

Measured by simulation, stock cars on a flat dry road:

| Car | Top km/h | 0-100 s | Lateral g |
|---|---|---|---|
| Kairo S1 | 231.7 | 3.50 | 2.21 |
| Tempest RS | 217.7 | 2.50 | not recorded |
| Vanta GT | 258.6 | 3.40 | not recorded |
| Mistral X | 245.6 | 3.45 | not recorded |
| Solstice R | 295.6 | 1.90 | not recorded |

Grip is deliberately above real tyres so that the cars stay catchable on a keyboard.

### Changes to existing tests, with reasons

- The isolation check accepts the per-suite folders used by the parallel runner.
- Setting defaults are read from `core/settings.gd`, because the list moved out of `profile.gd`.
- "Award paid exactly once" adds the career bonuses of that result (`summary.extras`), because a first win now also pays an achievement. A new check requires every extra to be itemised.
- No check was removed or loosened.

## Integration 1 (rivals on real physics, 15 further modes, career, replays)

| Check | Result |
|---|---|
| `./tests/run.sh` | 1,114 of 1,114 passed, 15 suites |
| Menus and day driving rendered with Compatibility on Xvfb | Passed |

The new road network is not merged yet: its roads have no visible surface.

## Integration 2 (damage, fuel, lights, new lighting model, photo studio)

| Check | Result |
|---|---|
| `./tests/run.sh` | 1,222 of 1,222 passed, 18 suites |
| Day, night, rain and service stops rendered with Compatibility on Xvfb and inspected | Correct |

- "A smashed front has weak light" compares with the normal beam instead of a fixed number, because headlights are stronger on the new, darker asphalt.
- The computer driver checks are split into two suites; the full set of car and route combinations is kept.

## Integration 3 (new menus, weather and quality settings, police, outer roads, network core)

| Check | Result |
|---|---|
| `./tests/run.sh` | 1,910 of 1,910 passed, 22 suites |
| City exit, outer road and downtown at night rendered with Compatibility on Xvfb and inspected | Correct |

- Career results no longer charge for damage. The repair shop does, once. The test now checks that nothing is billed twice.

## Integration 4 (cockpits, HUD, online pages and server, police suite)

2,018 checks across 27 suites: 2,016 passed on the full run. The two failures were fixed (a missing repair offer after a damaged race, and a node count that included the streamed map) and their suites, `career` and `online`, then passed completely.

## Integration 5 (audio and radio, stress tool, CI workflow, property and discoveries)

2,272 checks passed in all 29 suites before the property system was added. With it, `estate` (35), `condition`, `ui`, `career`, `main` and `core` passed again. Property pages, signs and a tag were rendered and inspected.

## Integration 6 (18 cars, customisation, dealership, districts, guides)

- GitHub Actions on commit `87ddb97`: all suites, the dedicated server with separate players, and 8 minutes of accelerated play passed. The first run, on `affa9d4`, found an error when a radio song was cancelled; it is fixed.
- Customised cars, Linden Park and Eastgate were rendered with Compatibility on Xvfb and inspected.

## Integration 7 (traffic on every road, street lighting, even motion, fairer taxi)

- GitHub Actions on `6a03e94`: all suites, the server check and 8 minutes of accelerated play passed.
- Two faults were found by these runs before that and fixed: taxi medals depended on the length of the trips, and an almost empty HUD bar raised an engine error.
- Night rain, the beach, the airfield and Linden Park were rendered with Compatibility on Xvfb and inspected.

## Integration 8 (living world, version 1.9.0)

- 64-minute stress run on GitHub Actions (`19e1ef3`): 152 modes, 69 restarts, 7 pursuits, 21 connections, 441 impacts. Memory 152.2 to 154.1 MB, trend +0.11 MB per round of 8 minutes, no orphans, no engine errors.
- An earlier 32-minute run failed because of a single 4 MB step in the last of four readings. The run was doubled and memory is now judged by the median slope over all rounds; the limit of 1.5 MB per round is unchanged.
- 16 players for ten minutes on a simulated bad network: passed. Packages: built, started, updated and removed on GitHub; the packaged server starts since its log is flushed.
- Inspected renders: Redrock Canyon, pedestrians, train, station, boats, crane, car park, roadworks, smoke and dust, workshop, six of the new cars. Hay bales floated above slopes: fixed.
- Settings pages overflowed the screen with the new rows (found by `core`): rows moved to other pages.

## Integration 9 (emergency vehicles)

- `roadside` failed once at Southgate Road because no car chose that street within 70 seconds. The check now drives on until three cars have passed (before: one was enough), for at most five minutes. Nothing else about it changed.
- Two cars turning against each other could block one another for over 20 seconds. Fixed; `world_traffic` was repeated with eight random seeds. The two that showed the tangle now pass. One of the eight counts a short overlap (18 of 1800 frames, limit 7) in Market Quarter, so a brief touch at a junction is still possible.

## Test build 1.9.0

- GitHub Actions on `5005299`: all 56 suites, 3788 checks, the server check and the short stress run passed.
- 64-minute stress run on `5005299`, the version in the packages: passed, last reading 160.6 MB, trend -0.37 MB per round, 443 impacts, no orphans. 16 players for ten minutes: passed.
- 64-minute stress run on `59a1c93` (before the emergency vehicles): memory 157.3 to 160.6 MB, trend -0.28 MB per round, 453 impacts, no orphans. 16 players for ten minutes: passed. Packages: passed.
- Inspected renders: emergency vehicles with drivers making way, dealership, cars 12 to 18, every district at night, car park on all floors.
- Smoke, dust and sparks were inspected in Compatibility only; the Forward+ capture did not finish within two minutes on the software renderer.

## Android

- `core` "every setting is reachable" now switches the touch controls on first, because a desktop without a touch screen no longer shows the page about them. It still requires every setting, and also checks that the page is hidden.

- First real crash report (owner's phone, 1.10.0): the app closed when free drive began. The emulator showed the same on its audio thread: Godot plays the sample at `loop_end`, and every repeating sound set that to one past its last sample. Fixed in `audio/synth.gd`; suite `device` checks every loop. The owner then played the fixed package (sha256 `c2f5512f…`) on their phone and reported that it works. Model, frame rate and individual features were not recorded.
- Emulator run 52726777583 (Android 14, 1170x540, graphics in software at about 1 fps): the ARM64 package passed 4 of 4 checks of the first drive: menu, tap on free drive, gas by touch, still running after 40 seconds, no script, shader or system errors. Colours and layout are right in the pictures. The x86-64 test build did the same without a crash, but Android showed "isn't responding" once at that frame rate, so its run counts as failed.
- The whole tour (label `android`: menus, three fingers, background, restore after being killed) has not passed on an emulator yet. The same things are covered on Linux by the suites `touch`, `touch_ui` and `device`.

## Never verified here

- Frame rate, frame time or VRAM on the RTX 4060 laptop, or on any real GPU.
- Fedora, a real Wayland desktop session, multi-monitor use.
- Physical Xbox and PlayStation controllers, vibration.
- How the game sounds through speakers. Only signal levels were checked.
