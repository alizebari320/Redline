shader_type spatial;
// Rubber laid on the road. It darkens what is below, so it works at any hour.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://rendering/surface.gdshaderinc"
varying vec3 pos;

void vertex() { pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
    float x = abs(UV.x - .5) * 2.0;
    // Shoulders of the tyre press hardest; coarse tarmac takes less rubber.
    float tread = falloff(.80, 1.0, x) * (.72 + .28 * smoothstep(.35, .75, x));
    float grain = texture(detail_noise, pos.xz / 1.9).g;
    ALBEDO = vec3(0.0);
    ALPHA = COLOR.a * tread * (.55 + .6 * grain) * (1.0 - .45 * world_wet);
}
