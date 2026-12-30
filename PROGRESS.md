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
- 60 km of new roads with bridges and a tunnel, streamed around the player. Districts have basic scenery only.
- Network core: authoritative room, prediction, LAN discovery.

- Cockpits for every car, race HUD, online pages, dedicated server, police suite, synthesised audio and four radio stations.
- Property: five garages with parking spaces, three businesses with working perks, 14 sights, 16 districts and 36 hidden tags.

## In progress on agent branches, not merged

Cockpits and cameras, new cars and customisation, district scenery, traffic and pedestrians on the new roads, HUD, audio, online menus, server, packaging.

## Partial

- Phase 1: police do not use the simulation yet. Surfaces other than wet or dry asphalt are supported by the simulation but the map defines none.
- Phase 2: gearbox, clutch, damage zones, tyres, engine temperature and fuel are simulated and tested. There are no fuel stations, visible damage or repairs, and no clutch or fuel gauge on the HUD.
- Phase 9: the settings, bindings and controls pages are done. Slot selection has no menu.

See `DEVELOPMENT_PLAN.md` for phases not started and `BUG_TRACKER.md` for known problems.
