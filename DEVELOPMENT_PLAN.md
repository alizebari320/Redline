# Development plan

Phases follow the V1.1 to V2.0 specification. A phase is done only when its tests pass and it is pushed.

| # | Phase | State |
|---|---|---|
| 0 | Audit, baseline, shared architecture | Done |
| 1 | Vehicle physics and collisions | Done |
| 2 | Interiors, damage, transmission, cameras | Done; last polish on an agent branch |
| 3 | Renderer, materials, weather, lighting | Done; Forward+ still to be judged on a real card |
| 4 | World expansion, road segments with height, streaming | Done |
| 5 | Traffic AI, pedestrians, city activity | Traffic done; pedestrians and city activity on an agent branch |
| 6 | Police, five heat levels | Done |
| 7 | 15+ vehicles, customisation, dealerships | Done, 18 cars |
| 8 | Career (40+ events), economy, 20 modes | Done, 49 events |
| 9 | Interface, HUD, controls, audio | Done; audio never heard, only analysed |
| 10 | GPS, replay, photo mode | Replay and photo done; route options and map extras on an agent branch |
| 11 | Multiplayer and dedicated server | Done; tested on one machine only |
| 12 | Optimisation and stress testing | Tools done; long run and real-card benchmark open |
| 13 | Linux packages and guides | Built and checked automatically; not released |

## Order constraints

- Roads need segment identity and height before bridges over roads or tunnels (phase 4) and before traffic is generalised (phase 5).
- Rivals and police move onto `VehicleSim` before the police and career phases tune difficulty.
- The save format is already keyed by car id, so adding cars needs no migration.
- Forward+ becomes the default only after both renderers have been checked; Compatibility stays as a fallback.
