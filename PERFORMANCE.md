# Performance

The target is a laptop with an RTX 4060 at 1920x1080 and 60 frames per second. **This has not been measured yet**: development happens on machines without a graphics card, so this guide gives no frame rates. The benchmark below produces them on your computer.

## Results for 3.0.0

Version 2.3.0 and 3.0.0 are measured one after the other on the same quiet machine, without a phone and without a graphics card.

<!-- PERF-TABLE -->

**Rule: numbers from a desktop, a server or a software renderer are not phone frame rates.** They only show whether one version gives the processor more or less to do than another. A statement about a phone needs a report from that phone, made with the [performance test](ANDROID.md#performance-test). The goal for a mid-range phone on Low or Automatic is a steady 30 frames per second, 95 of 100 pictures within 36 ms, 99 of 100 within 50 ms and no repeated stops of 100 ms. It has not been confirmed on a phone.

## What caused stutter

Found by reading the code and by profiling 2.3.0 on a desktop:

| Cause | Change in 3.0.0 |
|---|---|
| Regular saves were written on the main thread | `save_soon()` in `profile.gd` writes on a worker thread. A pause still waits for the disk |
| Shop signs were dealt out again every ten metres, and shaping Arabic text is slow | `world/streamer.gd` leaves each near sign on its board |
| Touch was read after the car had moved | `mobile/touch.gd` runs before the driving step |
| The cockpit's shader was compiled at the first switch of camera | The cockpit is prepared behind the loading screen |
| The cabin, which can cover half of the picture, used the full car shader | `rendering/cabin.gdshader` does without texture lookups, mirror and clear coat |

## Measure

**Settings > Display > FPS counter** shows the current rate. For numbers you can compare, run the benchmark from a source checkout:

```bash
# Integrated card, then the discrete NVIDIA card
python3 scripts/benchmark.py --size 1920x1080 --seconds 30 --csv integrated.csv
python3 scripts/benchmark.py --size 1920x1080 --seconds 30 --csv nvidia.csv --gpu 1
# The Vulkan renderer
python3 scripts/benchmark.py --method forward_plus --size 1920x1080 --seconds 30 --csv vulkan.csv --gpu 1
```

It uses a private copy of the game, a private profile and a private Mutter session (`sudo dnf install mutter`), with V-Sync off. It measures the menu and the same stretch of free driving with each preset. Check the `BENCH adapter` line to be sure that the right card was used. Close other programs, plug the laptop in and let it cool between runs.

| Column | Meaning |
|---|---|
| `fps_average` | Frames divided by time |
| `fps_1pct_low`, `fps_01pct_low` | Average rate of the slowest 1 % and 0.1 % of frames. The second needs thousands of frames, so use `--seconds 30` or more |
| `frame_ms_average`, `_p50`, `_p99`, `_max` | Time per frame in milliseconds; 16.7 is 60 frames per second |
| `process_ms`, `physics_ms` | Game logic on the processor, per frame and per 60 Hz step |
| `render_cpu_ms`, `gpu_ms` | Preparing and drawing the picture. `gpu_ms` stays empty where the driver cannot measure it |
| `draw_calls`, `primitives`, `objects` | Work sent to the card per frame |
| `video_memory_mb`, `static_memory_mb` | Memory used by the engine |

If `gpu_ms` is close to `frame_ms_average`, the graphics card is the limit: lower the render scale, shadows or anti-aliasing. If `process_ms` is, lower the traffic.

## Settings that matter

Start with a preset under **Settings > Graphics**: Low, Medium, High or Ultra. Each single setting there follows the preset until you change it.

| If this is the limit | Try |
|---|---|
| Graphics card | Render scale, Dynamic resolution, Shadows, Anti-aliasing, Reflections, Ambient occlusion, Volumetric fog |
| Processor | Traffic, Draw distance |
| Video memory | Shadows, Window size |

- **Renderer** (under Display) chooses Forward+ (Vulkan, the default), which offers all effects, or Compatibility (OpenGL 3.3), which is lighter. It changes at the next start.
- **Dynamic resolution** (under Display) adjusts the render scale while you drive. **Particles** and **Surface detail** (under Graphics) can be lowered on their own.
- **V-Sync** avoids tearing. **Frame limit** keeps the laptop cool and quiet; choose a value below your screen's rate for a variable-rate screen.
- The driving simulation always runs at 60 steps per second, whatever the frame rate.

## Android

No Android device was available, so nothing here has been measured on one.

- The first start chooses Low (under 5.5 GB of memory, fewer than eight cores or an entry-level graphics chip) or Medium. See `mobile/budget.gd`.
- The presets draw the city with at most 720, 900, 1080 and 1440 lines. Passes that read the picture back wait for High (glow) and Ultra (mirrors in wet roads, speed blur, occlusion). The table is `PHONE` in `rendering/quality.gd`.
- Driving runs at 60 or 30 frames per second, menus at 30 until the screen is touched.
- **Battery saver** (Automatic: below 20 %, or when Android reports severe heat) limits the game to 30 frames per second, 720 lines and the plainest effects.
- With **Dynamic resolution** on, a drive that cannot stay above 50 frames per second for eight seconds, even with the smallest picture, continues at a steady 30. The next drive from the menu tries 60 again, until two drives have failed. Changing the frame limit, the preset, the render scale or dynamic resolution also tries again. See `mobile/governor.gd`.
- **Settings > Display > Performance test** drives a fixed route and writes a report. See [ANDROID.md](ANDROID.md#performance-test) and `mobile/trial.gd`.
- The first start compiles all shaders behind the loading screen and takes longer than later ones.

## For developers

```bash
python3 scripts/stress.py --minutes 30
```

plays unattended in accelerated game time: every mode with restarts, traffic, all weather, cameras, maximum police heat, garage, menus, saves, online sessions and replays. It prints memory and object counts after each round and fails on engine errors, impossible positions or steady growth. Results of the last runs are in [TEST_RESULTS.md](TEST_RESULTS.md).

```bash
python3 scripts/benchmark-routes.py --repeat 3 --stretch 0.5 --json after.json
python3 scripts/benchmark-routes.py --repeat 3 --stretch 0.5 --json before.json --root ../another-checkout
python3 scripts/benchmark-routes.py --compare before.json after.json
```

drives ten fixed routes as a phone, without a picture, and lists what the main thread does in each frame, per part of the game. `--xvfb` counts draw calls, primitives and video memory instead, `--allocations` counts memory allocations, and `--slowest` with `--also FILE:FUNCTION` shows where a spike comes from. These numbers compare two versions on the same machine, measured one after the other. They are not frame rates.

`benchmark.py --xvfb` and `stress.py --xvfb` work without a graphics card, but use a software renderer. Their frame rates say nothing about real hardware.

## Measured without a graphics card

Game code only (physics, traffic, people, police, HUD data, sound mixing decisions), averaged over 300 steps on a shared 4-core cloud machine that was busy with other work: 3.0 ms per frame in the old city with traffic and pedestrians, 2.2 ms in Linden Park, 1.7 ms in the mountains. A frame at 60 frames per second has 16.7 ms. Traffic and pedestrians are the largest parts, and both have a density setting. This says nothing about drawing the picture.
