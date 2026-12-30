shader_type spatial;
// Smoke, dust and spray: a camera-facing puff with a ragged edge, lit by the sky and
// the street lamps instead of glowing in the dark.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
#include "res://rendering/surface.gdshaderinc"
#include "res://rendering/sky_globals.gdshaderinc"
uniform float ragged = .55;
varying vec3 light;
varying float seed;
varying float near;

void vertex() {
    vec3 at = MODEL_MATRIX[3].xyz;
    float size = length(MODEL_MATRIX[0].xyz);
    seed = float(INSTANCE_ID) * .37;
    float turn = seed * 9.0 + INSTANCE_CUSTOM.y * 1.1;
    vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xy * size;
    // Puffs that reach the lens would cover the whole screen and cost the most.
    near = smoothstep(.8, 3.2, distance(at, CAMERA_POSITION_WORLD));
    vec3 world = at + INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y;
    VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
    light = sky_light * .26 + sky_zenith * .26 + sky_horizon * .34 + vec3(.012, .015, .024) * world_night
        + LAMP_TINT * lamp_light(at) * .10;
}

void fragment() {
    vec2 q = UV - .5;
    float body = max(1.0 - length(q) * 2.0, 0.0);
    float cloud = texture(detail_noise, UV * .34 + seed).r * .65 + texture(detail_noise, UV * .8 + seed * 1.7).a * .35;
    float density = smoothstep(0.0, .75, body - (1.0 - cloud) * ragged * (1.0 - body * .6));
    ALBEDO = to_output(to_linear(COLOR.rgb) * light * (.80 + .4 * cloud - .25 * q.y));
    ALPHA = COLOR.a * density * near;
}
