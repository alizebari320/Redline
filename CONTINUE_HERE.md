# Continue here

- **Branch:** `main`, version 2.2.0.
- **Verified state:** the newest commit with a green "Tests" run on GitHub Actions. `TEST_RESULTS.md` records what else was checked.
- **Phase:** every phase has been built. What is left needs a real computer; see below and the table in `DEVELOPMENT_PLAN.md`.
- **Dependencies:** Godot 4.8 stable only. Xvfb and Mesa for render checks. No addons.

## Next steps, in order

1. The owner has played 1.10.0 on an Android phone and it works. Still to look at there: frame rate, tilt direction, the on-screen keyboard and other phone models. `mobile/blackbox.gd` reports where a crashed game stopped.
1. The owner plays the same build on the Fedora laptop: frame rates (`python3 scripts/benchmark.py`), Wayland, controller, sound, and a game between two computers.
3. Fix what that finds. Likely candidates are listed under "Known gaps" in `PROGRESS.md`: balance of heat 4 and 5, volumes, quality presets.
3. After every change to the Android version, put the label `android-drive` (first drive) or `android` (whole tour by touch) on the pull request. After every larger change, put the label `long-run` on the pull request for the 64-minute stress run and the package check.
4. Sign Android updates with the key made for 2.2.0 (certificate SHA-256 starting `5366e4a5`). Only the owner has it, never the repository. Never upload a throwaway-key build or a private vehicle trial. A licence for the game itself still has to be chosen.

## Instructions for the next session

1. Read `ARCHITECTURE.md` (rules), `PROGRESS.md`, `BUG_TRACKER.md`.
2. Run the suites your change touches with `./tests/run.sh NAME`; GitHub runs all of them on every push to the pull request.
3. Check visuals with `python3 scripts/check-render.py /tmp/shots --backend xvfb --size 640x360 --shots day night rain menus`.
4. Do not merge to `main`, force-push, delete branches or publish a release without the owner's approval.
5. Never run the game against the real profile; the scripts above isolate it.
6. After each milestone: test, commit, push, update these documents.

## Not tested

Real GPU performance, Fedora, physical controllers, audible sound and online play between separate computers. See the end of `TEST_RESULTS.md`.
