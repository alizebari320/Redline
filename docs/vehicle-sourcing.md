# Finding existing cars for Alpha Go

Copy one prompt at a time into the same conversation. Replace `[car]` with the exact model and year. Stop at each approval step.

## What’s already in the private preview

The local `CREDITS.txt` records these sources for the prepared Godot scenes. Recheck the original terms before reuse; a cached scene does not establish access to an editable file.

- [Toyota GR86 ZN8 2023](https://sketchfab.com/3d-models/toyota-gr86-zn8-4919d14eba9640599e838230e8e5ed74) — Mona x Supercars (Car2022), CC BY 4.0.
- [Lamborghini Revuelto](https://sketchfab.com/3d-models/lamborghini-revuelto-099b60042519463ead19ce054d479724) — Anatolian Studios; adaptation by Sait5/velocity-atelier. CC BY 4.0 per the adaptation.
- [Bugatti Chiron 2017](https://blendswap.com/blend/32484) — Bob Kimani (Kimz Auto); shared by apexmesh; web adaptation by 1337Impact. CC BY-NC 4.0. **Private, non-commercial preview only:** keep this car, its thumbnails and builds containing it out of public distribution.

**Bugatti Tourbillon** is a future search. It’s absent from this set. Keep the Chiron identified separately.

## 1. Check the local library

> Find an existing [car] in my approved local library first. Never generate, model from scratch or substitute another car. List matching `.blend`, `.glb`, `.gltf`, `.fbx` or `.obj` files, dependencies, source notes and licenses. Distinguish editable sources from previews and packed scenes. Report filenames only. Stay offline and upload nothing. Tell me what’s missing.

## 2. Shortlist only if needed

> With my permission to search, look for “[car] Blender download” and “[car] glTF game ready” on creator pages, Blend Swap, Sketchfab or reputable marketplaces. Return up to three exact matches with creator, original URL, offered files, price, license link and evidence of a downloadable mesh. Flag login requirements and unverified details. Reject viewer-only listings, renders and game rips. If none qualify, say so. Wait for my selection before downloading and explicit approval before any payment or subscription.

## 3. Check the selected asset

> Compare the creator’s terms with the included notices for [car], its adaptations and textures. Quote evidence for modification, game embedding, redistribution and commercial use. Flag unresolved brand or logo permissions. Draft credit with title, creator, adapters, source, license/version/link and changes. Pause on unclear rights. Open the approved file locally in Blender and report the actual format, missing assets, dimensions, triangle count, materials and whether all four wheels can be separated. Wait for approval to prepare a copy.

## 4. Prepare the five parts

> Preserve the original. On a copy, export an uncompressed GLB 2.0 in metres, Y up, −Z forward, centred at ground level. Use exactly five mesh nodes in order: `Chassis_0`, front left, front right, rear left, rear right. Apply rotation and scale; store explicit translations, indexed triangles and tightly packed positions. Centre wheel pivots on hubs. Keep calipers fixed. Check each tyre’s Y and Z diameters are strictly between 0.5 and 0.8 m. Verify tyre names and paint, glass, rim and light mappings against `read_glb`, `write_part` and `finish` in `scripts/trial-meshes.py`. Report mismatches before conversion.

## 5. Accept or return for fixes

> Check the private trial against the mobile triangle targets below. Report actual counts at each level and inspect the packed scenes: one surface each for `Coachwork` and `Wheel0`–`Wheel3`. In the garage and on the road, check silhouette, paint, lights, grounded tyres, spin and front steering. Verify thumbnails and in-game credits. Report measured mobile performance or mark it untested. List blockers; publish nothing.

Levels 0–3 target **body + each wheel**: `4600 + 4×475`, `10500 + 4×1100`, `18500 + 4×1900`, `28000 + 4×2700` triangles. Simplification can vary.

[trial.py](../scripts/trial.py) expects all three configured `<id>.glb` and `<id>.json` pairs (`key`, `name`, `author`, `source`, `license`). It runs [Blender conversion](../scripts/trial-meshes.py) and [Godot packing](../scripts/trial-pack.gd) on prepared inputs. A new car needs a catalog entry and material review. The scripts neither source models nor verify rights.
