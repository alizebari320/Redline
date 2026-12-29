# Changelog

## Unreleased

### Added
- Deterministic 120 Hz vehicle simulation: torque curves, six gears, load transfer, tyre slip, drag, slope gravity, body roll.
- Automatic, manual and manual-with-clutch transmissions; damage off, arcade or full; optional fuel use.
- Anti-lock brakes, traction control, stability control and steering assist, each switchable.
- Rebindable keyboard and gamepad controls, stick dead zone.
- Settings grouped into categories; separate volumes for engine, effects, environment, music, interface and voice.
- Instrument size and mph options.
- Four save slots in the save code (no slot menu yet).

### Changed
- Save format 2. A 1.0 save is converted automatically and the original is kept as `driver.json.v1`.
- Car ratings come from measured simulation runs.
- Photo mode opens with P while driving as well as from the pause menu. The turn signal, horn and radio keys are reserved but do nothing yet.

### Development
- Test suites run in parallel, each with its own isolated profile. Any file in `tests/suites/` is a suite.
- Render checks and the benchmark can run on Xvfb and include project subfolders.
