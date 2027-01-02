# Progress

## Version 3.0.1

- See [CHANGELOG.md](CHANGELOG.md) for what is new and [TEST_RESULTS.md](TEST_RESULTS.md) for what was checked.
- Known gaps: speed on real phones, a native review of the Badini texts, cars lose time to each other on the drift loop, cars wait up to 36 seconds at a busy junction, civilian cars still touch now and then.

## Version 2.2.0

- See [CHANGELOG.md](CHANGELOG.md) for what is new and [TEST_RESULTS.md](TEST_RESULTS.md) for what was checked.
- Known gaps: speed on real phones, a native review of the Badini texts, hard hits in crowded races on the drift loop, 17 cockpits on one layout, no interiors on the coast.

## Garage and driving controls

- A tap or click on a Garage picture equips and saves the car. Dragging scrolls the pictures, and the Dealership still supports previews.
- All 18 cars are available on new and restored profiles. Garage changes, fuel, repairs and property claims are free. Event results show progression and scores. Collection milestones use per-car distance.
- Unlimited nitro, instant Repair on the road and online, a clickable minimap and an X to close the map. The phone wrench takes the old Map button's layout.

## Done and verified

**Version 2.0.0**
- Horizontal browsing and independent preview, purchase and equip actions for the Garage and Dealership. Engine preview with touch, keyboard and gamepad input.
- Seven live audio sliders, individual settings resets, adaptive resolution and mobile frame pacing. Optional local cars are isolated from the 18-car release catalog.

**Phase 0: foundation**
- Baseline reproduced, architecture audited, documents created.
- `VehicleSim`: deterministic, serialisable, shared by any car. The player drives it.
- Save format 2 with migration, preserved original, four slots.
- Input map with rebinding, setting registry with categories, mixer buses.
- Contracts for game modes, modules and menu pages, each with tests.
- Parallel test runner, Xvfb render checks, benchmark for either renderer and GPU.

**Phase 1: driving**
- `AiDriver` drives any car with the player's physics. Race and drag rivals use it.
- Results are identical at 30, 60 and 144 updates per second. Braking, slopes, rain, collisions and driver aids are tested for all original cars.

**Android (1.10.0)**
- One project for both platforms; `mobile/` holds everything only a phone needs.
- Touch driving with movable buttons, tilt steering, touch in every menu, instruments clear of cutouts, phone graphics presets, battery saver, background and restore, signed ARM64 package.

**Phase 8 and 10**
- 20 modes, with career chapters, cups, levels, reputation, achievements and daily challenges in code.
- Replay recorder, viewer, saved replays and ghost laps.

**Merged since, each with its own test suite**
- Visible damage in stages, wear per car, fuel, stations, repair shops, roadside help; signals, high beams, horn, wipers.
- New lighting model, weather states, quality presets with overrides, wet roads, lens effects.
- Rebuilt menus: event browser, career, slots, statistics, achievements, dialogs.
- Police: five heat levels with real physics, roadblocks, spikes, air unit, offences.
- 60 km of new roads with bridges and a tunnel, streamed around the player.
- Network core: authoritative room, prediction, LAN discovery.

- Cockpits for every car, race HUD, online pages, dedicated server, police suite, synthesised audio and four radio stations.
- Property: five garages, three businesses, 14 sights, 16 districts and 36 hidden tags.

- 18 cars with their own bodies, interiors, handling and sound; paint, liveries, body parts, tuning, dealership, test drives.
- Districts with their own buildings: Linden Park, Eastgate, harbour, beach, airfield, farms, mountains.
- Route guidance, speed-limit sign, colour-blind palettes, dynamic resolution, screen modes that revert by themselves.
- Traffic of cars, vans, lorries, buses and taxis on the whole network; people on pavements and crossings; Redrock Canyon.
- Train, ships, boats, airliners, a working crane and flags. Tunnel echo and traffic horns.
- A multi-storey car park, stop signs, speed cameras, roadworks, breakdowns and small crashes, ambulances and fire engines.
- Installation, controls, multiplayer, server, performance and troubleshooting guides. Tests on GitHub Actions.

## Known gaps

- No spoken navigation: turns are announced by tones and text.
- Online play has been tested on one machine only.
- Frame rates on a real graphics card are unknown.
- Damaged cars bend, crack and scratch, but parts do not fall off.
- Body kits are cosmetic; only the wing changes the car's grip.
- Police at heat 4 and 5 were balanced with scripted drivers and may be too hard for people.
- The same three engine swaps fit every car, and the supercharger has no sound of its own.
- Two cars turning at a junction can still touch briefly. Roads inside tunnels look wet after rain. A game saved on an upper floor of the car park loads on the ground floor.
- Nobody has listened to the audio yet; it is checked by measurement only.

See `DEVELOPMENT_PLAN.md` for the phases and `BUG_TRACKER.md` for known problems.
