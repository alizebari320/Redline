# Asset credits

| Asset | Author | Licence | Location |
|---|---|---|---|
| Barlow typeface | The Barlow Project Authors | SIL Open Font License 1.1 | `fonts/barlow/` |
| Barlow Condensed typeface | The Barlow Project Authors | SIL Open Font License 1.1 | `fonts/barlowcondensed/` |
| Noto Sans Arabic typeface | The Noto Project Authors | SIL Open Font License 1.1 | `fonts/badini/` |
| [Car Concept](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/main/Models/CarConcept) | Eric Chadwick, (c) 2024 Darmstadt Graphics Group GmbH | [CC BY 4.0](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/6927e3f720516e33929f0361d564a2c075f4b3d2/Models/CarConcept/LICENSE.md) | `vehicles/models/kairo_s1/` |
| [Collect Cars: Hypercar](https://github.com/drcollect/collect-cars) | drcollect, (c) 2026 drcollect | [CC BY 4.0](https://github.com/drcollect/collect-cars/blob/9b8eb87431d86cc9c9b4a8c89c1d402d978e337c/LICENSE) | `vehicles/models/solstice_r/` |
| [Collect Cars: Endurance](https://github.com/drcollect/collect-cars) | drcollect, (c) 2026 drcollect | [CC BY 4.0](https://github.com/drcollect/collect-cars/blob/9b8eb87431d86cc9c9b4a8c89c1d402d978e337c/LICENSE) | `vehicles/models/auriga_nocturne/` |
| [Collect Cars: Rally-Raid](https://github.com/drcollect/collect-cars) | drcollect, (c) 2026 drcollect | [CC BY 4.0](https://github.com/drcollect/collect-cars/blob/9b8eb87431d86cc9c9b4a8c89c1d402d978e337c/LICENSE) | `vehicles/models/terrax_bastion/` |

## Vehicle models

The game uses adapted third-party models; previous model credits are retained below. Each licence was read at the source, for mesh and textures, at the commit linked above. `docs/assets.json` holds the full records: source files with their sha256, the wording of each licence, changes, and the sha256 of every file made from them. `python3 scripts/check-assets.py` compares the records with the tree.

**Former Kairo S1** — Car Concept by Eric Chadwick, (c) 2024 Darmstadt Graphics Group GmbH, CC BY 4.0. Based on Free Concept Car 004 by Unity Fan (CC0). Changes: Warped to the wheelbase, track, length and wheel radius of the game's car, turned to face -Z, hidden surfaces removed, simplified to five levels of detail, all materials and textures replaced by vertex colours and the game's own paint, glass, lamp and metal finishes; number plates, lettering and exhausts added. The cabin is split off for the driver's view, the steering wheel turns on its own pivot, instruments and mirrors are the game's own. The middle seat, recoloured, also furnishes the three cars below.

**Solstice R** — Hypercar from Collect Cars by drcollect, https://github.com/drcollect/collect-cars, CC BY 4.0. Changes: Warped to the wheelbase, track, length and wheel radius of the game's car, turned to face -Z, hidden surfaces removed, simplified to five levels of detail, all materials and textures replaced by vertex colours and the game's own paint, glass, lamp and metal finishes; number plates, lettering and exhausts added. The body under the canopy is opened up and furnished.

**Auriga Nocturne** — Endurance from Collect Cars by drcollect, https://github.com/drcollect/collect-cars, CC BY 4.0. Changes: Warped to the wheelbase, track, length and wheel radius of the game's car, turned to face -Z, hidden surfaces removed, simplified to five levels of detail, all materials and textures replaced by vertex colours and the game's own paint, glass, lamp and metal finishes; number plates, lettering and exhausts added. The canopy ends where the spine begins; a seat was added.

**Terrax Bastion** — Rally-Raid from Collect Cars by drcollect, https://github.com/drcollect/collect-cars, CC BY 4.0. Changes: Warped to the wheelbase, track, length and wheel radius of the game's car, turned to face -Z, hidden surfaces removed, simplified to five levels of detail, all materials and textures replaced by vertex colours and the game's own paint, glass, lamp and metal finishes; number plates, lettering and exhausts added. Tyres and brakes are the game's own; seats were added.

No textures, logos or maker's names from these sources are used or distributed. The seat seen through the glass of the Solstice R, Auriga Nocturne and Terrax Bastion comes from Car Concept.

To rebuild them, download the files named in `docs/assets.json` and run `scripts/import-cars.py`, then `scripts/pack-cars.gd`.

### Considered and not used

| Model | Licence | Why not |
|---|---|---|
| [Collect Cars: 80s Wedge](https://github.com/drcollect/collect-cars) | CC-BY-4.0 | Licence is fine. Tried for cinder_vesper and dropped: flatter and more faceted than the game's own body. |
| [Collect Cars: Streamliner](https://github.com/drcollect/collect-cars) | CC-BY-4.0 | Licence is fine. Three-wheeled teardrop; fits no car of the game. |
| [open-cars (14 everyday cars)](https://github.com/qfennessy/open-cars) | CC0-1.0 | Licence is fine. Softer shapes and less detail than the game's own bodies. |
| [free-game-assets-cars (six cars)](https://github.com/zuujis-cc0/free-game-assets-cars) | CC0-1.0 | Licence is fine. Toy-like proportions; not better than the game's own bodies. |
| [carKit](https://github.com/octopodas/carKit) | MIT | Not examined in detail. |
| [tata-altroz-3d](https://github.com/anjalafghan/tata-altroz-3d) | CC-BY-4.0 | Reproduces a production car and its trade dress. |
| [Muscle car (Dodge Challenger Hellcat)](https://github.com/Cryptopiy) | CC-BY-4.0 | Reproduces a production car and its trade dress. |
| [model_of_Bugatti_EB110](https://github.com/SDX-LV/model_of_Bugatti_EB110) | Apache-2.0 on the repository | Author of the mesh unknown ('3D model by: ???'); the licence giver cannot be shown to own it. |
| [bugatti-57g-tank](https://github.com/hoanghuycptqt/bugatti-57g-tank) | none | No licence. |
| [supra-a90-take-apart](https://github.com/Silvertec-belgium/supra-a90-take-apart) | non-commercial | Non-commercial terms. |
| [aventador-3d-configurator](https://github.com/moizahmad418/aventador-3d-configurator) | MIT on the repository | Mesh comes from tf3dm.com; no proof that the licence giver owns it. |
| [fisker-ocean-3d](https://github.com/cariacou/fisker-ocean-3d) | CC-BY-NC-SA | Non-commercial terms. |
| [my-garage-models](https://github.com/sunoj/my-garage-models) | CC-BY-SA-4.0 | Share-alike terms and production cars. |
| [free-3d-models](https://github.com/mintdotgg/free-3d-models) | CC0-1.0 | Generated models, some of them withdrawn by the publisher. |

### Open candidates

These hosts could not be reached from the build machine, so nothing about them is verified. Do not add them without proof from the original page.

| Model | Stated licence | Note |
|---|---|---|
| [Toyota GR86 ZN8 2023](https://sketchfab.com/3d-models/toyota-gr86-zn8-4919d14eba9640599e838230e8e5ed74) | CC BY 4.0 (not verified) | By Mona x Supercars (Car2022). Host blocked on the build machine. Needs proof that the uploader made the mesh, and a decision on brand and trade dress. |
| [Lamborghini Revuelto](https://sketchfab.com/3d-models/lamborghini-revuelto-099b60042519463ead19ce054d479724) | CC BY 4.0 per an adaptation (not verified) | By Anatolian Studios; adaptation by Sait5/velocity-atelier. Host blocked. Same open questions. |
| [Bugatti Chiron 2017](https://blendswap.com/blend/32484) | CC BY-NC 4.0 | Non-commercial: cannot be part of the public game. |
| Poly Pizza, OpenGameArt, Kenney, itch.io, BlendSwap | various | Hosts blocked on the build machine; not searched. |

## Everything else

All other car bodies, and all road, city and effect geometry, shaders and sounds are original and generated by code in this repository.
No assets from other games are used. Record source, author and licence here and in `docs/assets.json` before adding any external file.

## Real-car model update

The following original mesh assets were obtained from openly available GLB files. The files came from model-sharing distributions, not extracted from a proprietary game. Source model names identify the works credited; car brands and trademarks belong to their owners. The game is independent and not endorsed by the manufacturers.

**BMW M4 Competition M Package** — SRT Performance. [Original model](https://sketchfab.com/3d-models/bmw-m4-competition-m-package-5c0a2dafb1ad408d9fc9eeef9aee531b); [license evidence](https://github.com/lukaizj/car-mod-saas/blob/2a4cbf3b06769d7dff84bfdd3d1f445ef672be1a/public/models/ATTRIBUTION.md); [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Aligned to the game coordinate system and existing wheelbase, wheels isolated, mesh optimized with four near LODs and a traffic LOD, source materials replaced by game finishes and limited vertex colours, decals and badges removed. No original textures included. Cabin, bonnet and steering wheel for the driver camera cut from the artist's own body.

**[FREE] BMW M3 E30** — Martin Trafas. [Original model](https://sketchfab.com/3d-models/free-bmw-m3-e30-ac3c7013434e403e8faff87948caf422); [license evidence](https://sketchfab.com/3d-models/free-bmw-m3-e30-ac3c7013434e403e8faff87948caf422); [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Aligned to the game coordinate system and existing wheelbase, wheels isolated, mesh optimized with four near LODs and a traffic LOD, source materials replaced by game finishes and limited vertex colours, decals and badges removed. No original textures included. Cabin, bonnet and steering wheel for the driver camera cut from the artist's own body.

**Tesla 2018 Model 3** — Ameer Studio. [Original model](https://sketchfab.com/3d-models/tesla-2018-model-3-5ef9b845aaf44203b6d04e2c677e444f); [license evidence](https://sketchfab.com/3d-models/tesla-2018-model-3-5ef9b845aaf44203b6d04e2c677e444f); [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Aligned to the game coordinate system and existing wheelbase, wheels isolated, mesh optimized with four near LODs and a traffic LOD, source materials replaced by game finishes and limited vertex colours, decals and badges removed. No original textures included. Cabin, bonnet and steering wheel for the driver camera cut from the artist's own body.
