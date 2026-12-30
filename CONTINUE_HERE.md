# Continue here

- **Branch:** `development/redline-next-generation` (from `8347aa5`, the head of the unmerged PR #1). Draft pull request #2.
- **Verified state:** the newest commit with a green "Tests" run on GitHub Actions. `TEST_RESULTS.md` records what else was checked.
- **Phase:** 5, 10, 12 and 13 are being finished; see the table in `DEVELOPMENT_PLAN.md`.
- **Dependencies:** Godot 4.8 stable only. Xvfb and Mesa for render checks. No addons.

## Next steps, in order

1. Merge open work from the local `agent/*` branches, if this container still has them (`git branch --list 'agent/*'`). They are not on GitHub until merged.
2. Close the gaps listed at the end of `PROGRESS.md`.
3. Put the label `long-run` on the pull request for the 64-minute stress run and the package check, and fix what they find.
4. Set the version in `project.godot` once the owner agrees to a release.

## Instructions for the next session

1. Read `ARCHITECTURE.md` (rules), `PROGRESS.md`, `BUG_TRACKER.md`.
2. Run the suites your change touches with `./tests/run.sh NAME`; GitHub runs all of them on every push to the pull request.
3. Check visuals with `python3 scripts/check-render.py /tmp/shots --backend xvfb --size 640x360 --shots day night rain menus`.
4. Do not merge to `main`, force-push, delete branches or publish a release without the owner's approval.
5. Never run the game against the real profile; the scripts above isolate it.
6. After each milestone: test, commit, push, update these documents.

## Not tested

Real GPU performance, Fedora, physical controllers, audible sound and online play between separate computers. See the end of `TEST_RESULTS.md`.
