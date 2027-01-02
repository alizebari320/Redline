# Performance

The target is a laptop with an RTX 4060 at 1920x1080 and 60 frames per second. **This has not been measured yet**: development happens on machines without a graphics card, so this guide gives no frame rates. The benchmark below produces them on your computer.

## Results for 3.0.1

Work of the main thread per picture in milliseconds, phone settings on Low, without drawing, 3.0.0 (`f558bd3`) → 3.0.1 (`e222d9e`). Linux server with 4 cores, no graphics card. **Not a phone.** Two runs of each in turn, nothing else running:

| Route | Average | 99 of 100 below (p99) | Slowest picture, run 1 and 2 |
|---|---|---|---|
| Old city, busiest traffic | 1.70 → 1.66 (-3 %) | 2.7 → 2.8 | 6.3, 3.4 → 3.3, 3.3 |
| Bazaar | 2.00 → 2.12 (+6 %) | 3.0 → 3.4 | 4.8, 3.6 → 4.2, 4.2 |
| Coast road | 1.43 → 1.51 (+6 %) | 2.4 → 2.7 | 5.5, 3.0 → 3.3, 4.9 |
| Race | 1.23 → 1.22 (-1 %) | 1.8 → 1.8 | 2.6, 2.4 → 2.4, 2.5 |
| Police chase | 1.84 → 1.83 (-0 %) | 3.1 → 3.1 | 3.8, 3.8 → 4.5, 3.8 |
| Night and rain | 1.35 → 1.51 (+12 %) | 2.4 → 2.7 | 2.9, 3.7 → 4.0, 5.8 |
| 342 km/h | 1.69 → 1.76 (+4 %) | 3.5 → 3.6 | 13.1, 4.6 → 3.9, 4.5 |
| Cockpit | 1.38 → 1.33 (-4 %) | 2.2 → 2.0 | 3.2, 2.7 → 2.1, 2.2 |
| Map opened and closed | 1.22 → 1.14 (-7 %) | 3.2 → 3.0 | 21.0, 22.1 → 6.7, 6.6 |

How to read it: the usual work did **not** get smaller. The two runs of 3.0.1 differ from each other by as much as the two versions do. What changed are single long pictures: opening the map takes 7 ms instead of 21 ms, and no picture of 3.0.1 took longer than 7 ms. The part that moves the traffic got about 3 to 11 % shorter.

Not in the table, because nothing is drawn there: in a race the words and boxes over the picture were drawn anew for every second picture, now two to three times a second.

## Results for 3.0.0

Version 2.3.0 and 3.0.0 are measured one after the other on the same quiet machine, without a phone and without a graphics card.

Work of the main thread per picture in milliseconds, phone settings on Low, without drawing, 2.3.0 → 3.0.0 (commit `5f2da4e`, later changes do not touch this work). Platform: Linux server with 4 cores, no graphics card. **Not a phone.** Two runs of each, one after the other:

| Route | Usual picture (p50) | 99 of 100 below (p99) | Slowest picture, run 1 and 2 |
|---|---|---|---|
| Old city, busiest traffic | 2.9 → 3.2 | 5.2 → 5.6 | 6.0, 39.3 → 7.8, 7.1 |
| Bazaar | 3.3 → 3.5 | 5.6 → 6.2 | 7.1, 13.0 → 8.9, 20.5 |
| Coast road | 2.5 → 2.5 | 5.1 → 4.7 | 6.9, 11.2 → 6.7, 6.8 |
| Race | 2.1 → 2.2 | 3.7 → 3.8 | 5.1, 5.9 → 6.7, 5.9 |
| Police chase | 3.0 → 3.2 | 5.3 → 5.7 | 44.4, 8.2 → 7.2, 9.3 |
| Night and rain | 2.5 → 2.5 | 5.0 → 4.7 | 8.9, 5.7 → 5.7, 7.6 |
| 342 km/h | 2.7 → 3.0 | 5.7 → 7.2 | 10.2, 7.5 → 14.9, 12.0 |
| Cockpit | 2.5 → 2.6 | 4.8 → 4.7 | 6.9, 8.5 → 8.8, 5.7 |
| Map opened and closed | 1.8 → 1.8 | 5.0 → 4.6 | 30.1, 32.9 → 42.3, 27.2 |

How to read it: the usual work did not get smaller. It rose by a few per cent on most routes, and by about the same in parts that did not change, so most of that is the machine and not the game. 2.3.0 stopped for about 40 ms twice while driving (once in the old city, once in the chase, each in one of the two runs); the longest stop of 3.0.0 was 21 ms. Two runs are too few to prove that such stops are gone. Opening the map still takes one long step of 27 to 42 ms.

| Other measurements, same machine | 2.3.0 | 3.0.0 |
|---|---|---|
| Time a regular save takes from the picture | 1.2 ms, worst 2.5 ms | 0.2 ms, worst 0.3 ms |
| Drawing steps, old city / coast / chase / cockpit | 282 / 178 / 282 / 292 | 282 / 177 / 284 / 284 |
| Triangles in thousands, same routes | 155 / 95 / 129 / 143 | 158 / 97 / 132 / 137 |
| Video memory, same routes | 43 / 48 / 42 / 47 MB | 47 / 53 / 47 / 52 MB |

The save times are from a fast disk; the storage of a phone is slower, which makes the difference larger. The extra video memory is the picture with the surfaces of the 15 new cars.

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
