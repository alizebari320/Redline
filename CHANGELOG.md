# Changelog

## 3.0.1

**Installs over 3.0.0 on Android and keeps your progress** (same signing key, version code 30001). Versions before 3.0.0 have another key: see [ANDROID.md](ANDROID.md#moving-from-an-older-version).

### Touch screen and cockpits
- The speedometer stands beside the pedals, and messages appear at the bottom, so that neither covers your car. On a 16:9 screen with manual gears or large text it sits higher.
- All 18 cockpits were checked in rain by day and night, in a tunnel, uphill and downhill. Your own tail light no longer glows red inside the cabin.
- In English, figures beside a Kurdish place name are in the right order.

### Less work for the phone
- In a race, the words and boxes over the picture are redrawn a few times a second instead of thirty.
- The map, pause and result pages are prepared behind the loading screen, so that opening one takes no long step.

### Badini
- All texts were read a second time: 166 texts and three signs corrected. This was not a review by a native speaker.
- `scripts/badini-sheet.py` writes all texts to a spreadsheet for a reviewer and brings the corrections back: [how to review](docs/badini-review.md).

### Handling
- Every car is now set up for the body it has: driven wheels, mass, balance, height, gears and engine. The Cheetah, Tozzo and Saba drive the rear wheels, the Sigil the front wheels, and the JDM Sport and the Lightbody pickup all four. The Model 3 has one gear and the BMW M4 eight. All figures are estimates: [table](docs/fleet.md#handling-data).
- With the driving aids off, cars let go gradually and can be caught. Before, pulling the handbrake or braking in a corner often ended in a full spin.
- Rear-drive cars can be steered with the throttle, also a little with the aids on. Front-drive cars tuck in when you lift. Electric power arrives at once, old turbo engines take a moment.
- Vans, trucks and off-roaders lean further, answer the wheel later and are slower.
- Setting off, backing up and the last metre of braking are gentler.
- Rivals are matched to your car by power, and heat 3 pursuits are adjusted to the new handling.
- Online play needs this version on every device and server: 3.0.0 is turned away.

### Other drivers
- Rivals keep a distance they can stop in, pass a slower car at arm's length and no longer ram a stopped one. In 164 crowded test starts there was no hard hit (7 before).
- Less skilled rivals make different mistakes in every corner: they brake early or late, run wide, and sometimes misjudge one.
- Traffic drives round you when you park in a lane, gives way when you come the wrong way, and waits for a clear junction. Civilian cars run into each other far less often.
- Traffic and rivals take a little less processor time.

## 3.0.0 — Alpha Go

**Android needs a fresh installation** (new signing key). Removing an older version deletes its progress: see [ANDROID.md](ANDROID.md#moving-from-an-older-version). Version code 30000.

### Cars
- 15 new cars by the artist Daniel Zhabotinsky replace every car that was drawn by code and the three older imported hypercar and off-road models: Asti Stradale '89, Phoenix 455 '71, JDM Sport '99, Cheetah '84, Lasley '67, Duke '69, Sigil '07, Bokaroo '67, Lightbody Lifted '85, Tozzo '98, Shvan '92, Roadster '00, Saba V12 '95, Urban '10 and Hazer Turbo '81. With the BMW M4, BMW M3 E30 and Tesla Model 3 there are 18. [Fleet table](docs/fleet.md)
- Saved garages keep working: each new car takes the place of one old car and keeps its ID.
- The BMW M4 and BMW M3 E30 have their real mass and number of cylinders. Engine power is scaled to keep their pace.

### Cockpits
- BMW M4, BMW M3 E30 and Tesla Model 3: the driver's view is now cut from the car's own body, with pillars, roof lining, doors and mirrors in place. The earlier cabins had missing parts, and the E30 used a shared dashboard.
- Eye, steering axis, instruments, screen and mirrors were measured on each model. The steering wheel turns on its own column.
- New setting **Seat height**: Low, Normal, High, Highest. Long phone screens no longer narrow the cockpit view.

### Smoothness
- Regular saves are written on another thread. Leaving the game still waits until the save is on the disk.
- Shop signs stay in place while you are near them.
- Touch reaches the car in the same step.
- The cockpit has a lighter shader and is prepared behind the loading screen.
- A phone that is clearly too slow settles on a steady 30 frames per second sooner.
- New **Performance test** under Settings > Display. Its report stays on the phone until you share it.

### Badinan Coast
- New eastern loop: the avenue of Nizarke with towers, galleries and corner flats, the garden quarter of Malta, and the road over Mount Gara with a viewpoint, joined to the coast road and the dam road.
- New race **Gara Run**, two new sights, four more hidden tags, and street signs in Badini.

### City, sound and controls
- Shops have awnings, doors, window displays and painted upper floors; terraces have bay windows.
- You hear the nearest car go by.
- On a phone, **Return to road** and **Repair** act when the finger lifts, so an accidental touch can slide away.

### Name and logo
- The game is called **Alpha Go** everywhere you can see it, with the A7 logo on the icon, splash, loading screen and main menu. App ID, save folder and command names are unchanged.

### Online
- All players and servers need 3.0.0. Older versions cannot join.

### Not finished
- A native speaker has still not reviewed the Badini texts. The open questions are in [docs/badini-review.md](docs/badini-review.md).
- Frame rates on real phones are not known yet.

## 2.3.0 — Real-car model update (Android)

- Replaced three catalog models with downloaded BMW M4 Competition, BMW M3 E30, and Tesla Model 3 meshes, with real wheel meshes, animated steering, four graphics levels, and a low-poly traffic version. Existing profile IDs and gameplay tuning are retained.
- The BMW M4 and Tesla use imported interior/steering wheel geometry; the E30 source has no modeled dashboard, so it retains the game cockpit approximation.
- Updated the garage thumbnails and car names. No new cars were modeled from scratch. Source attribution in ASSET_CREDITS.md.
- Android version code 20300. Signed with a new key at the owner’s request: a fresh installation is required even over 2.2.0. Removing an installed copy deletes local saves.

## 2.2.0 — Badinan Coast grows

- **Races:** computer drivers hold their line at speed, keep a safe distance and brake in time. Crowded races no longer end in big pile-ups.
- **Handling:** smoother pedals and gear changes, calmer braking in corners, and clearer front-, rear- and all-wheel-drive character. Cars built for dirt grip there. Holding the brake no longer slips into reverse straight after a stop. Driving with the aids off asks more of you.
- **Badinan Coast:** a full second destination with 18.8 km of road: bazaar streets, old castle quarter, stone bridge, dam, harbour, lighthouse and mountain road, with Badini signs, five events, nine sights and twelve hidden tags. The original map is unchanged.
- **Cars:** new licensed 3D models for the Kairo S1 (with its own cabin), Solstice R, Auriga Nocturne and Terrax Bastion. Smoother bodies for the Tempest RS, Vanta GT, Mistral X and the patrol car. All 18 cars and saved garages stay.
- **Phones:** far fewer drawing steps for touch buttons, lighter traffic, crowds and police, and a steady 30 frames per second when a phone cannot hold more.
- **Driving view:** a round speedometer with each car's own redline, clearer transparent touch controls and a button for the cockpit.
- **Settings:** an Essentials page, larger text, tap instead of hold, steering on either side and reduced shake.
- **Sound:** every engine has its own voice, with overrun, tyre spray, rain and harbour sounds.
- **کوردی (بادینی):** every text in the game is translated and its pages read from right to left. A native speaker has not reviewed it yet.

Online play needs 2.2.0 on every device and server. The Android app is signed with a new key; see [ANDROID.md](ANDROID.md#moving-from-201).

## 2.1.0 — Badinan Coast

- Start at Badinan Coast from the main menu. Follow the bazaar and coastal roads, or drive back to Port Azure through the airport junction.
- Select **کوردی (بادینی)** for Badini Kurdish menus, settings, event briefings, story dialogue and driving guidance. The game remembers your selection. Some live and online messages still appear in English.
- Try transparent touch buttons, a circular speed and RPM display and gentler assisted steering at speed.
- Lower mobile graphics presets stream fewer distant map sections. The public garage retains all 18 cars.

## 2.0.1 — Free driving and one-tap Garage

- Tap or click a Garage picture to equip and save the car immediately. Swiping scrolls through the pictures. Dealership pictures still preview cars.
- Drive all 18 cars on new and existing profiles. Upgrades, styling, services and property claims are free. Driver XP replaces the balance; races, challenges and police encounters no longer exchange money.
- Hold nitro while accelerating for unlimited boost. Use **G** or tap the wrench for instant repairs, including online. The wrench inherits the old Map button's layout.
- Tap or click the minimap to open the map and select **X** to return. **M** and gamepad **View** still open it.
- Career chapters still award XP, reputation and medals. The two collection achievements now count driving 3 and 10 different cars. Previously earned achievements stay earned.

## 2.0.0 — Garage and mobile update

- Browse 18 car pictures horizontally in the Garage and Dealership. Dragging scrolls through the lineup. Selecting a picture previews the car without buying or equipping it.
- Listen to the selected engine with the Engine button, V or right stick press. Engine sound now follows throttle, load, gear changes and lift-off.
- Choose presets directly and adjust seven live audio sliders. Each setting has its own reset.
- Fit the preview camera to the car and the available screen space, including display cutouts. Cancel interrupted gestures and audio previews on focus loss.
- Adjust resolution during sustained slow frames, respect the display refresh rate and apply battery saver immediately on mobile.

The public game includes the original 18-car catalog. Optional local vehicle trials use a separate build and do not count towards parking or collection rewards.

## 1.10.0, test build for 2.0

### Added
- Android version for 64-bit ARM phones and tablets, from the same project as the Linux version.
- Touch controls with any number of fingers: steering, gas, brake and reverse, drift, nitro, look back, camera, map, reset, pause and a panel with everything else. Each button can be moved, resized and faded.
- Steering by tilting the phone, with calibration and sensitivity; automatic accelerator.
- Every menu, the map, garage, dealership, photo mode, replays and online play by touch, with dragging, pinching and the phone's own keyboard.
- Instruments and menus that keep clear of camera cutouts and the driving buttons.
- Graphics presets for phones, 30 or 60 frames per second, battery saver.
- The game pauses, saves and goes quiet when it leaves the screen, and continues where it was even if Android has removed it from memory.
- After a crash, the next start says where the game stopped and drives on with light graphics.

### Fixed
- Android closed the game when a drive began: repeating sounds were played one sample past the end of their data.

## 1.9.0, test build (not released)

### Added
- Deterministic 120 Hz vehicle simulation: torque curves, six gears, load transfer, tyre slip, drag, slope gravity, body roll.
- Automatic, manual and manual-with-clutch transmissions; damage off, arcade or full; optional fuel use.
- Anti-lock brakes, traction control, stability control and steering assist, each switchable.
- Rebindable keyboard and gamepad controls, stick dead zone.
- Settings grouped into categories; separate volumes for engine, effects, environment, music, interface and voice.
- Instrument size and mph options.
- Four driver profiles with a menu to switch between them.
- Visible damage in stages, fuel stations, repair shops, roadside help, wear that stays with each car.
- Headlights, high beams, signals, hazards, horn, wipers; seven cameras, free look and a measured cockpit for every car.
- 13 new cars, 18 in total, with paint finishes, liveries, body parts, wheels, tuning, a dealership and test drives.
- 60 km of new roads around the original city: motorway ring, interchanges, bridges, a tunnel, a mountain pass, a circuit, gravel tracks and ten districts, streamed while driving.
- Traffic on the whole network with vans, lorries, buses and taxis.
- Redrock Canyon, a desert district with cliffs and rock arches.
- People on pavements and crossings who step away from cars.
- A train across the bay, ships, sailing boats, airliners that land and take off, a working crane and flags.
- A multi-storey car park with four floors and ramps.
- Ambulances and fire engines on call; drivers make way for every siren. Stop signs.
- Speed cameras with personal records, roadworks with a closed lane, breakdowns and small crashes at the roadside.
- Tunnel echo and other drivers' horns.
- Garages, businesses, sights, districts and hidden tags to find.
- Career of 49 events in eight chapters, 20 modes, medals, levels, reputation, achievements, daily and weekly challenges.
- Police with five heat levels, roadblocks, spike strips, a helicopter and search areas. They drive by the same physics as the player.
- Weather from clear to storms, a full day cycle, wet reflections, street lighting, four quality presets with single overrides, and a choice of renderer.
- Engine voices for each car, surroundings, and four radio stations with generated music.
- Watch the last drive from the pause and result screens.
- Replays with six cameras and files, ghosts, and a photo studio.
- Online play over a local network or direct connection for 2 to 16 players, and a dedicated server.
- Route guidance, speed limits, colour-blind palettes, reduced motion and flashing, captions.

### Changed
- Save format 2. A 1.0 save is converted automatically and the original is kept as `driver.json.v1`.
- Car ratings come from measured simulation runs.
- Photo mode opens with P while driving as well as from the pause menu.

### Development
- Test suites run in parallel, each with its own isolated profile. Any file in `tests/suites/` is a suite.
- Render checks and the benchmark can run on Xvfb and include project subfolders.
