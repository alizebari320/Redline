# Alpha Go 3.0 ledger

Short working record. No secrets here. Newest facts win over older documents.

## Baseline

- Start commit `e3d5a5a` (`main`, version 2.3.0, code 20300, `io.redline.midnightrush`). Nothing was unpushed. That commit is the rollback point; `main` and the tags are untouched until a reviewed merge.
- Godot 4.8 stable `6b1d9928d`. 4 cores, 15 GB, no graphics card, no phone, no `/dev/kvm` (so no Android emulator here).
- Suites `vehicles cockpit graphics budgets badini touch_ui world_stream`: 2209 checks passed **while the BMW cockpit was visibly wrong**. Geometry checks do not replace looking at frames.

## Who owns what

```
input_actions / mobile/touch ─► main.gd 60 Hz step ─► vehicles/vehicle_sim.gd (only vehicle state, fixed 1/120 s)
                                     │                        │ drive.gd: interpolated pose, presentation only
                                     ├─► traffic.gd, police/ (AI)   └─► cars.gd / bodies, cockpit.gd, camera_rig.gd
                                     ├─► missions/ (modes)
                                     └─► modules: world/streamer (workers build, main thread uploads within a budget),
                                         rendering/graphics + mobile/governor (quality), audio/, net/ (room decides, client predicts)
persistence/ + profile.gd: saves      hud.gd, interface.gd, ui/: pictures only, never simulation
```

## Work

| Part | Files | State |
|---|---|---|
| BMW M4, BMW E30, Tesla cockpits | `vehicles/cockpit.gd`, `vehicles/cabin.gd`, `camera_rig.gd`, `vehicles/bodies/imported.gd`, models | in progress |
| Frame time and stalls | `world/`, `traffic.gd`, `rendering/`, `hud.gd`, `mobile/` | agent perf (xhigh), worktree |
| Name and icon | visible texts, `mobile/icons`, packaging scripts, guides | agent brand (high), worktree |
| Map loop | `world/plan.gd`, `world/lots.gd` | agent map (xhigh), worktree |
| Handling | `vehicles/vehicle_sim.gd`, `vehicles/catalog.gd` | agent handling (xhigh), worktree |
| 15 artist-made cars | `scripts/import-*`, `docs/assets.json` | needs source hosts |
| Signing and release | `scripts/build-android.py`, `.github/workflows/publish.yml` | open |

## Commands

See "For developers" in `PERFORMANCE.md`; cockpit frames: `SHOT_CARS=0,7,12 python3 scripts/check-render.py DEST --backend xvfb --size 1280x720 --shots fpp`.
