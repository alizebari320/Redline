# Alpha Go 3.0 ledger

Short working record. No secrets here. Newest facts win over older documents.

## Baseline

- Start commit `e3d5a5a` (`main`, version 2.3.0, code 20300, `io.redline.midnightrush`). That commit is the rollback point.
- Godot 4.8 stable `6b1d9928d`. 4 cores, 15 GB, no graphics card, no phone, no `/dev/kvm` (so no Android emulator on this machine; GitHub Actions has one).
- Before any change the suites `vehicles cockpit graphics budgets badini touch_ui world_stream` passed 2209 checks **while the BMW cockpit was visibly wrong**. Geometry checks do not replace looking at frames.
- At the owner's request nothing was tested part by part: all parts are finished first, then the whole game is tested once.

## Ownership at run time

There is one authoritative state for a car: `vehicles/vehicle_sim.gd`. Everything else reads it.

```
 INPUT                      SIMULATION (60 Hz step, car 2 x 120 Hz)             PICTURE AND SOUND (each frame)

 core/input_actions ─┐
 mobile/touch       ─┼─► main.gd ─► drive.gd ─► vehicles/vehicle_sim.gd ─────► drive.gd: interpolated pose, one per frame
 gamepad, tilt      ─┘      │       (player)    position, speed, rpm, gear,         ├─► cars.gd, vehicles/bodies/ (body, wheels)
                            │                   tyres; deterministic                ├─► vehicles/cockpit.gd (cabin, wheel, gauges,
                            │                                                       │     mirrors) with the same pose
                            │                                                       └─► camera_rig.gd (chase, cockpit, bonnet)
                            ├─► traffic.gd, traffic_lanes.gd, police/, vehicles/ai_driver.gd     (other drivers)
                            ├─► missions/ (rules of each mode)
                            └─► modules (core/modules.gd)
                                  world/streamer.gd   workers build, main thread uploads within a budget
                                  rendering/graphics  preset; mobile/governor.gd lowers it on slow phones
                                  audio/              engine, tyres, radio, through buses
                                  net/                the room decides, clients predict and correct
                                  mobile/trial.gd     performance test on the phone

 SAVES   profile.gd, persistence/: main thread takes a copy, a worker writes it; a pause waits for the disk
 TEXT    hud.gd, interface.gd, ui/, core/badini*.gd: read only, never change the simulation
 DATA    vehicles/catalog.gd (cars), world/plan.gd (roads) ─► world/network.gd ─► world/lots.gd ─► builders in world/
```

Work on the files of a car, outside the game:

```
 artist's GLB ─► scripts/import-real-cars.py, scripts/import-series.py ─► .godot/cars/ ─► scripts/pack-cars.gd ─► vehicles/models/<id>/
 finished body ─► scripts/dump-cars.gd ─► scripts/bake-cabins.py (BMW, Tesla) ─────────────┘     body-0..3, body-far, wheel-0..3,
 docs/assets.json + scripts/check-assets.py: source, licence and hash of every file              cabin, nose, rim, info
```

## Work

| Part | Files | Done by | Commits |
|---|---|---|---|
| Ledger and cockpit pictures | `scripts/shots.gd`, `scripts/contact-sheet.py` | main session | `110f8d7` |
| BMW M4, BMW E30, Tesla cockpits | `vehicles/cockpit.gd`, `vehicles/cabin.gd`, `camera_rig.gd`, `scripts/bake-cabins.py`, models | main session | `e456e4a` |
| Stutter, input delay, on-phone test | `profile.gd`, `world/streamer.gd`, `mobile/`, `rendering/` | main session | `a3d79cf` |
| Name | visible texts, packaging scripts | main session | `6422e82` |
| Eastern loop of the coast | `world/plan.gd`, `world/newtown.gd`, `world/coast*.gd`, signs | main session | `09859d6` |
| BMW data, protocol 3 | `vehicles/catalog.gd`, `net/protocol.gd` | main session | `cdbfe9f` |
| A7 logo | `scripts/make-icon.py`, `mobile/icons/`, `ui/brand/` | main session | `1944252` |
| Conversion of the 15 cars | `scripts/import-series.py`, `vehicles/models/` | main session | `d0ca0a8`, `0e3b81b`, `c6bcff6` |
| Wiring of the 15 cars into the game | catalog, bodies, garage | helper agent | `07a0c1a` |
| Remaining gameplay parts of the brief | gameplay files | helper agent | `0ad39cc` |
| Signing and release tools | `scripts/build-android.py` and release scripts; no access to the real key | helper agent | `8ac8ad7` |
| Guides and records | this file, `README.md`, `ANDROID.md`, `docs/` | helper agent | `c6459f5` |
| Full test and fixes | tests, all files | main session | `a25a8c6`, `5f2da4e`, `c57609f` |
| Independent review | read only | two helper agents | `1848bdb`, `52bf7fd`, `bf23f43`, `0e3b81b` |

Four helper agents did later parts and two more reviewed the changes. The real signing key is only handled by the main session.

## Decisions

- The car simulation, traffic and audio are kept. They are tested, deterministic and shared by online play and replays. See [open-source-review.md](open-source-review.md).
- New cars take the place of old ones and keep their IDs, so saves, drivers and online play go on working.
- The app ID, save folder, command names and log markers keep the word `redline`.
- No Alpha 7 logo was in the repository. The owner supplied the A7 logo during the work; it replaced a temporary drawing.

## Results

- Eastern loop: 4.9 km of road and 19 junctions (18.8 to 23.7 km on the coast).
- Handling: compared with `tests/handling.gd` for all 18 cars, before and after. Top speed is the same for all. Braking and turning circle are within 3 %. The van changed most, because its new body has other measurements: 0 to 100 km/h in 4.7 s instead of 5.8 s, and it takes longer to settle on dirt (0.4 s instead of 0.2 s). The tuning itself was kept because it was already good and replays and races depend on it; no new assists were added.
- Speed: see `PERFORMANCE.md`. Not measured on a phone.

## Commands

See "For developers" in `PERFORMANCE.md`; cockpit frames: `SHOT_CARS=0,7,12 python3 scripts/check-render.py DEST --backend xvfb --size 1280x720 --shots fpp`.
