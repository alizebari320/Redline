# Progress

## Done and verified

**Phase 0: foundation**
- Baseline reproduced, architecture audited, documents created.
- `VehicleSim`: deterministic, serialisable, shared by any car. The player drives it.
- Save format 2 with migration, preserved original, four slots.
- Input map with rebinding, setting registry with categories, mixer buses.
- Contracts for game modes, modules and menu pages, each with tests.
- Parallel test runner, Xvfb render checks, benchmark for either renderer and GPU.

## Partial

- Phase 1: rivals and police do not use the simulation yet. Surfaces other than wet or dry asphalt are supported by the simulation but the map defines none.
- Phase 2: gearbox, clutch, damage zones, tyres, engine temperature and fuel are simulated and tested. There are no fuel stations, visible damage or repairs, and no clutch or fuel gauge on the HUD.
- Phase 9: the settings, bindings and controls pages are done. Slot selection has no menu.

See `DEVELOPMENT_PLAN.md` for phases not started and `BUG_TRACKER.md` for known problems.
