# Review of open-source projects

Projects named in the brief for 3.0.0, looked at on 1 January 2027. "Licence" says what the project's own licence file or pages say. This is a review of documentation, fit and licence: **none of these projects was benchmarked against the game, and no speed is claimed for any of them.**

| Project | Commit seen | Licence | Decision | Used in the game |
|---|---|---|---|---|
| [Godot-Easy-Vehicle-Physics](https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics) | `c392257f54f6` | MIT, (c) 2024 David Shoemaker | Not used | nothing |
| [Godot-Advanced-Vehicle](https://github.com/Dechode/Godot-Advanced-Vehicle) | `84eaaec204a4` | MIT, (c) 2021 Dechode | Not used | nothing |
| [godot-road-generator](https://github.com/TheDuckCow/godot-road-generator) | `7cbefde04e57` | MIT, (c) 2025 Moo-Ack! Productions | Not used | nothing |
| [OpenCity](https://github.com/webgl-games/opencity) | `ba9514cdd88e` | MIT (as reported by GitHub); its README says the assets are CC0 | Not used | nothing |
| [RallyCraft](https://github.com/stranmous/RallyCraft) | `7f857f7faf2c` | MIT, (c) 2026 Waqas Zafar | Not used | nothing |
| [meshoptimizer](https://github.com/zeux/meshoptimizer) | version 0.25, as vendored in the Rust crate `meshopt` 0.6.2 | MIT, (c) 2016-2026 Arseny Kapoulkine | **Used**, on the build machine only | no code; it simplifies the car meshes |
| [glTF-Transform](https://github.com/donmccurdy/glTF-Transform) | `18cd42c548ff` | MIT, (c) 2024 Don McCurdy | **Used once, offline** for two compressed source files | no code |
| [Poly Haven](https://polyhaven.com) | — | Assets CC0, as stated in the README of its [public API](https://github.com/Poly-Haven/Public-API); the site itself could not be opened from the build machine | Not used | nothing |
| [ambientCG](https://ambientcg.com) | — | Assets CC0 1.0, as stated in its [licence page](https://docs.ambientcg.com/license/), read through a web search; the site itself could not be opened from the build machine | Not used | nothing |

## Reasons

**Vehicle physics (Easy Vehicle Physics, Advanced Vehicle).** Both move a rigid body of the engine with ray-cast wheels. Alpha Go has no physics bodies: `vehicles/vehicle_sim.gd` is a simulation of its own with a fixed step of 1/120 s that gives the same result every time. Online prediction, the server, the computer drivers and the handling tests depend on that, and every car's data is tuned for it. Many of the features these projects offer are already there: front-, rear- and all-wheel drive, gearboxes with clutch, traction control, ABS, stability help, steering help, tyre condition and fuel. Replacing it would break all of these at once without a shown gain.

**Roads (godot-road-generator).** It builds roads in the editor as scene nodes. Here the map is data (`world/plan.gd`) from which the network, traffic lanes, plots, signs, map page and streamed squares all follow. A second source for roads would have to be kept in step with it. The new eastern loop was therefore added as data.

**Whole games (OpenCity, RallyCraft).** Both are complete Godot games with their own structure, so parts cannot be taken over without also taking their assumptions about physics. They were looked at as references only. The ideas they share with this game, streaming a city and keeping phones light, already exist in `world/streamer.gd`, `mobile/budget.gd` and `mobile/governor.gd`. Nothing was copied.

**meshoptimizer.** Simplifies meshes with normals and texture coordinates in the error, and can protect chosen seams. `scripts/import-real-cars.py` and `scripts/import-series.py` call it through a library that is compiled on the build machine from the sources inside the `meshopt` crate (version 0.25). The Python package of meshoptimizer that was tried first contains version 0.22, which lacks the option to collapse across unimportant seams. The library is not part of the game, the repository or the APK.

**glTF-Transform.** `scripts/real-car-decode.mjs` uses it, together with meshoptimizer's decoder, to unpack the compressed BMW E30 and Tesla files. The fifteen new cars are not compressed and do not need it.

**Textures (Poly Haven, ambientCG).** The roads, buildings and ground use small shared noise and code, which keeps the download and the memory of phones small. Photo textures would add both. The sites could also not be reached from the build machine. They remain good candidates, since CC0 needs no credit.

## Cost for the player

None of the projects adds code, memory or download size to the game. meshoptimizer and glTF-Transform only run when a car is imported again.
