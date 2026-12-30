# Development plan

Phases follow the V1.1 to V2.0 specification. A phase is done only when its tests pass and it is pushed.

| # | Phase | State |
|---|---|---|
| 0 | Audit, baseline, shared architecture | Done |
| 1 | Vehicle physics and collisions | Player and rivals done; police still on their original movement |
| 2 | Interiors, damage, transmission, cameras | Started: gearbox, damage and fuel exist in the simulation |
| 3 | Renderer, materials, weather, lighting | In progress on an agent branch or not started |
| 4 | World expansion, road segments with height, streaming | In progress on an agent branch or not started |
| 5 | Traffic AI, pedestrians, city activity | In progress on an agent branch or not started |
| 6 | Police, five heat levels | In progress on an agent branch or not started |
| 7 | 15+ vehicles, customisation, dealerships | In progress on an agent branch or not started |
| 8 | Career (40+ events), economy, 20 modes | Logic and tests merged; menus missing |
| 9 | Interface, HUD, controls, audio | Started: rebinding, setting categories, mixer buses |
| 10 | GPS, replay, photo mode | Replays and ghosts merged |
| 11 | Multiplayer and dedicated server | In progress on an agent branch or not started |
| 12 | Optimisation and stress testing | In progress on an agent branch or not started |
| 13 | Linux packages and guides | In progress on an agent branch or not started |

## Order constraints

- Roads need segment identity and height before bridges over roads or tunnels (phase 4) and before traffic is generalised (phase 5).
- Rivals and police move onto `VehicleSim` before the police and career phases tune difficulty.
- The save format is already keyed by car id, so adding cars needs no migration.
- Forward+ becomes the default only after both renderers have been checked; Compatibility stays as a fallback.
