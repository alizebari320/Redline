# Progress

## Done and verified

**Phase 0: foundation**
- Baseline reproduced, architecture audited, documents created.
- `VehicleSim`: deterministic, serialisable, shared by any car. The player drives it.
- Save format 2 with migration, preserved original, four slots.
- Input map with rebinding, setting registry with categories, mixer buses.
- Contracts for game modes, modules and menu pages, each with tests.
- Parallel test runner, Xvfb render checks, benchmark for either renderer and GPU.

**Phase 1: driving**
- `AiDriver` drives any car with the player's physics. Race and drag rivals use it.
- Results are identical at 30, 60 and 144 updates per second. Braking, slopes, rain, collisions and driver aids are tested for all original cars.

**Phase 8 and 10, first parts**
- 20 modes run on the current map, with career chapters, cups, levels, reputation, achievements and daily challenges in code. The new menus for them are not built yet.
- Replay recorder, viewer, saved replays and ghost laps.

**Merged since, each with its own test suite**
- Visible damage in stages, wear per car, fuel, stations, repair shops, roadside help; signals, high beams, horn, wipers.
- New lighting model, weather states, quality presets with overrides, wet roads, lens effects.
- Rebuilt menus: event browser, career, slots, statistics, achievements, dialogs.
- Police: five heat levels with real physics, roadblocks, spikes, air unit, offences.
- 60 km of new roads with bridges and a tunnel, streamed around the player.
- Network core: authoritative room, prediction, LAN discovery.

- Cockpits for every car, race HUD, online pages, dedicated server, police suite, synthesised audio and four radio stations.
- Property: five garages with parking spaces, three businesses with working perks, 14 sights, 16 districts and 36 hidden tags.

- 18 cars with their own bodies, interiors, handling and sound; paint, liveries, body parts, tuning, dealership, test drives.
- Districts with their own buildings: Linden Park, Eastgate, harbour, beach, airfield, farms, mountains.
- Route guidance, speed-limit sign, colour-blind palettes, dynamic resolution, screen modes that revert by themselves.
- Installation, controls, multiplayer, server, performance and troubleshooting guides. Tests on GitHub Actions.

## In progress on agent branches, not merged

Traffic, pedestrians and activity on the new roads; map and GPS options; weather and effects polish, the Forward+ check; final camera and interior work; long stress run and packages.

## Known gaps

- Traffic keeps to the original city streets. There are no pedestrians yet.
- No voice navigation, trains, aircraft, speed cameras or roadworks yet.
- Online play has been tested on one machine only.
- Frame rates on a real graphics card are unknown.

See `DEVELOPMENT_PLAN.md` for the phases and `BUG_TRACKER.md` for known problems.
