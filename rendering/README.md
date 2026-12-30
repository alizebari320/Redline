# Rendering

Everything that decides how the game looks lives here, plus the sky and weather clock in
`climate.gd` and the particles in `effects.gd`. There are no image files: every texture is
computed at start-up by `textures.gd`.

## Two renderers

| | Forward+ (Vulkan) | Compatibility (OpenGL 3.3) |
|---|---|---|
| Fragment output | linear light | sRGB encoded |
| Screen-space reflections, indirect light, volumetric fog, FSR, SMAA, TAA | yes | no |
| Ambient occlusion, bloom, MSAA, shadows, wet-road reflections, lens effects | yes | yes |

- Shaders work in linear light and pass ALBEDO, EMISSION and sky COLOR through `to_output()`
  (`output.gdshaderinc`). Forgetting it is the usual reason for a surface that looks right in
  only one renderer.
- In Compatibility a post pass without glow clips at white, so `quality.gd` turns the colour
  grade, occlusion and glow on together. The Low preset has no post pass at all.
- `renderer.gd` stores the player's choice in `user://renderer.cfg`, which Godot reads before
  it starts the renderer (Settings, Display, Renderer).

If Forward+ does not work:

1. Without a Vulkan driver, Godot starts OpenGL by itself.
2. If the driver starts but the game never gets to draw two seconds of the city, twice in a
   row, `renderer.gd` selects Compatibility and restarts the game.
3. By hand: `--rendering-method gl_compatibility`, or put these lines in `renderer.cfg` in the
   save folder:

       [rendering]
       renderer/rendering_method="gl_compatibility"

## Materials

`surface.gd` wraps a world shader: `asphalt`, `stone` (kerbs, barriers, rock), `ground`
(grass, crops, sand, snow), `marking`. `city.gdshader` draws buildings and plants from vertex
colour and UV2, `car.gdshader` the cars. Colours in meshes are sRGB; use `to_linear()`.

Car paint, through `paint.gd`: `Paint.apply(material, colour, finish, pearl)` with
`GLOSS, METALLIC, PEARL, SATIN, MATTE, CHROME, CARBON`. `pearl` is the second colour at the
edges. `dirt` (0..1) is a separate uniform.

Time and weather reach every shader through global parameters declared in `project.godot`
(`sky_*`, `world_*`, `lamp_*`), written only by `climate.gd`, `roads.gd`, `quality.gd` and
`street_lamps.gd`. Never read them back: outside the editor that is an error.

## Street lamps

`street_lamps.gd` draws a top-down map of light around the player, one texture lookup per
pixel for any number of lamps, and a small halo at each lamp. To add lamps, put the node in
the group `street_lamps` with the meta `posts` (see the file).

## Weather

`climate.set_weather(i)` jumps, `climate.change_weather(i, seconds)` blends. The road gets wet
and dries on its own clock; `climate.wet` is what the tyres feel. The signal `lightning(delay)`
says when thunder should be heard.

## Quality

`quality.gd` has one table, `PRESETS`, with a value per preset for each option. An option set
to "Preset" follows it, anything else overrides it.
