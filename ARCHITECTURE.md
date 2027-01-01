# Architecture

A diagram of who owns what while driving is in [docs/overhaul-3.0.md](docs/overhaul-3.0.md#ownership-at-run-time).

Godot 4.8, typed GDScript. `main.tscn` holds one node; `main.gd` builds everything in code.
There are no physics bodies: cars run a custom simulation against the road network.

## Folders

| Path | Owns |
|---|---|
| `main.gd` | State machine, input dispatch, 60 Hz step order, saving. Keep feature code out of it |
| `core/` | `input_actions` (named rebindable controls), `audio_buses`, `settings` (registry), `module` + `modules` (plug-in systems) |
| `vehicles/` | `catalog` (data per car), `vehicle_spec`, `vehicle_sim` (the simulation), `performance` (measured ratings) |
| `persistence/`, `profile.gd` | Save format, migration, four slots, atomic writes with backup |
| `missions/` | `mode` (contract), `registry` (every selectable mode). `events.gd` runs the four original routes |
| `ui/`, `interface.gd`, `hud.gd` | Menus (`ui/pages/*` plug in through `ui/pages.gd`) and the driving overlay |
| `drive.gd` | The player's car node: wraps `VehicleSim`, places it in the world |
| `roads.gd`, `road_grid.gd`, `road_ridge.gd`, `road_mesh.gd` | Network queries (`closest`, `confine`, `altitude`, `route`) and geometry |
| `city.gd`, `climate.gd`, `effects.gd`, `fx_audio.gd`, `cars.gd`, `car_*.gd` | Scenery, sky and weather, particles, synthesised sound, car meshes |
| `world/` | The map outside the original city as data (`plan`), road network (`network`), streamed squares (`streamer`, `chunk`), buildings, traffic lanes and manners |
| `traffic.gd`, `traffic_lanes.gd` | Civilian traffic. `police/` holds patrols, heat, roadblocks, helicopter, offences and radio |
| `rendering/` | Quality presets, renderer choice, shaders, paint, street lamps, wet reflections |
| `vehicles/bodies/`, `customization`, `tuning`, `dealership`, `showroom` | The 13 newer bodies, body parts, liveries, set-up, previews and car selection |
| `audio/` | Engine voices, soundscape and the composer behind the radio stations |
| `replay/` | Recorder, viewer, ghosts, photo studio |
| `net/`, `server/` | Optional online play: `room` decides everything, `client` predicts, `server.tscn` runs it headless |
| `mobile/` | Phones: `platform` (which kind of device, cutouts), `touch` + `layout` (buttons), `tilt`, `device` (background, battery, heat, frame rate), `governor` (when to settle for a steady 30), `budget` (first settings), `blackbox` (crash record) |
| `scripts/`, `tests/`, `linux/` | Development tools, checks, packaging. Never shipped in the PCK |

Badinan Coast grows on top of the older map and never renumbers it. `world/plan.gd` appends `COAST_ROADS`, which
`network` lays after everything else has its index; `coast_land` shapes the hills, river, lake and dam inside its own
area; `coast` lists the plots, boards and rows that `lots` plans last, with a seed of their own; `bazaar`, `oldtown` and
`shorefront` build them from `stone`, and `arches` the stone bridge. Every text on a sign is in `world/signs.gd`, with its
meaning. They are drawn into `signs.res` by `scripts/bake-signs.py` (run it after a change; a test compares the two) and
shown as instances of one quad, so a square of the map needs one draw call for all its signs.

Positions are `Vector2(x, z)` in metres. Yaw 0 faces -Z. Speeds are km/h in the public API and m/s inside the simulation.

All catalog cars are available on creation and restore. Save format 2 preserves `credits` solely for older builds. Collection achievements use per-car kilometres. `VehicleSim.STATE` keeps the old nitro fields in their original positions for snapshots, with the reservoir always full. Online Repair travels in bit 36 of the five-byte input and is cleared alongside gear shifts when an input repeats.

## Rules

1. **Vehicle simulation is deterministic.** `vehicle_sim.gd` has no nodes, no randomness and a fixed
   1/120 s step with an accumulator. `snapshot()`/`restore()` hold the complete state. Network
   prediction and the server depend on this: append new variables to `STATE`, and bump `VERSION` in
   `net/protocol.gd` when the same controls drive differently. Replays and ghosts store positions.
   Measure every car before and after a handling change:
   `godot --headless --path . --script res://tests/handling.gd -- after.json --base before.json --laps`.
2. **New systems are modules.** Extend `core/module.gd`, add one line to `core/modules.gd`. Do not add branches to `main.gd`.
3. **New modes extend `missions/mode.gd`** and are listed in `missions/registry.gd`.
4. **New menu screens extend `ui/page.gd`** and are listed in `ui/pages.gd`.
5. **Settings** are one line in `core/settings.gd`. Never change what a stored index means; append.
6. **Cars** are appended to `vehicles/catalog.gd`. Never reorder or rename an id: saves use it. The model
   behind an id may change, the id may not. Every playable car is an artist's model with its own cabin in
   `vehicles/models/<id>/`; record its source in `docs/assets.json`, `ASSET_CREDITS.md` and `docs/fleet.md`.
7. **Saves:** bump `CURRENT` in `persistence/migrations.gd` and add a step and a fixture. New per-feature
   data goes in `profile.record("<feature>")`, which needs no migration.
8. Sound goes to a bus from `core/audio_buses.gd`, never to Master.
   Repeating sounds are made by `Synth.endless()` only: a loop that ends behind its data closes the app on Android.
9. Scripts are loaded by path (`preload`), without `class_name`, so parallel work cannot collide on global names.

## Step order while driving (60 Hz)

input → `player.step` (two 120 Hz substeps) → traffic → active mode → modules → progress, rewards, saving.
Rendering, camera, HUD and `module.frame` run once per drawn frame.
