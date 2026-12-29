# Continue here

- **Branch:** `development/redline-next-generation` (from `8347aa5`, the head of the unmerged PR #1)
- **Latest verified commit:** the newest commit whose message starts with `feat`; run `git log --oneline -5`. `TEST_RESULTS.md` says what was run on it.
- **Phase:** 1 (vehicle physics), foundation complete
- **Dependencies:** Godot 4.8 stable only. Xvfb and Mesa for render checks. No addons.

## Next steps, in order

1. Rivals and police drive `vehicles/vehicle_sim.gd` through a shared AI driver.
2. Timestep comparison at 30, 60 and 144 Hz, slope, wet and collision checks for all cars.
3. Fuel stations, repairs, visible damage, interiors, lights and signals, full camera set.
4. Renderer, materials, eight weather states, day cycle.
5. Road segments with height, then streaming and new districts.

## Instructions for the next session

1. Read `ARCHITECTURE.md` (rules), `PROGRESS.md`, `BUG_TRACKER.md`.
2. Run `./tests/run.sh`. It must pass before you change anything.
3. Check visuals with `python3 scripts/check-render.py /tmp/shots --backend xvfb --shots day night rain menus`.
4. Do not merge to `main`, force-push, delete branches or publish a release without the owner's approval.
5. Never run the game against the real profile; the scripts above isolate it.
6. After each milestone: test, commit, push, update these documents.

## Not tested

Real GPU performance, Fedora, physical controllers and audible sound. See the end of `TEST_RESULTS.md`.
